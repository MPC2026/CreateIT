import Foundation
import SwiftUI

/// Syncs local projects with the CreateIT API.
///
/// Each local `SavedTemplate` maps to an API project:
/// - `sync.remoteID` (UserDefaults) links local UUID ↔ API id.
/// - `sync.lastPulledAt` records when the remote payload was last pulled,
///   so a pull that differs from the local baseline is attributed to the
///   collaborator in the change tracker.
///
/// Push sends the full project (title, logline, plot, structure, medium,
/// runtime, genres + the complete `payload` blob with beats, scenes and
/// entities). Pull replaces the local project with the remote payload and
/// records a COLLABORATOR change when content differs.
@MainActor
final class ProjectSyncStore: ObservableObject {
    @Published private(set) var remoteProjects: [APIProject] = []
    @Published var isSyncing = false
    @Published var statusMessage: String?
    @Published var errorMessage: String?

    /// True when the signed-in user has online storage enabled.
    @AppStorage("storage.mode") var storageMode: StorageMode = .local

    /// Remote project ids whose server copy is newer than the local copy
    /// ("red light"). Empty = everything in sync ("green light").
    @Published var projectsNeedingPull: Set<Int> = []

    /// The collaborator's remote content for each flagged project, keyed by
    /// API project id. Fetched during the poll so the review UI can show
    /// the incoming edits inline (red strikethrough) without a second fetch.
    @Published var pendingRemoteContent: [Int: APIProject] = [:]

    /// Whether a background poll is currently running.
    @Published private(set) var isPolling = false

    weak var library: TemplateLibraryStore?
    weak var account: AccountStore?
    weak var changeTracker: ChangeTracker?
    /// The live wizard, so a pull can reload the currently-open project.
    weak var wizard: WizardState?

    private var pollTimer: Timer?

    let defaults = UserDefaults.standard
    let client = APIClient.shared

    // MARK: - Mapping keys

    private func remoteIDKey(_ localID: UUID) -> String { "sync.remoteID.\(localID.uuidString)" }
    private func lastPulledKey(_ localID: UUID) -> String { "sync.lastPulledAt.\(localID.uuidString)" }

    /// The API id linked to a local project, if any.
    func remoteID(for localID: UUID) -> Int? {
        defaults.object(forKey: remoteIDKey(localID)) as? Int
    }

    /// The local project id linked to a remote API id, if any.
    func localID(forRemote remoteID: Int) -> UUID? {
        localIDForRemote(remoteID)
    }

    /// Whether a local project is synced to the API.
    func isSynced(_ localID: UUID) -> Bool {
        remoteID(for: localID) != nil
    }

    /// Clears the "red light" for a project without pulling — records the
    /// current time as seen so the change stops being flagged. Used by
    /// "Keep Mine" in the diff view.
    func markSeen(localID: UUID) {
        defaults.set(Date().timeIntervalSince1970, forKey: lastPulledKey(localID))
        if let remoteID = remoteID(for: localID) {
            projectsNeedingPull.remove(remoteID)
            pendingRemoteContent[remoteID] = nil
        }
        Task { await checkForRemoteChanges() }
    }

    // MARK: - List remote projects

    func refreshRemoteList() async {
        guard account?.isSignedIn == true, let token = account?.token else { return }
        do {
            remoteProjects = try await client.projects(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Invitations

    /// Projects the signed-in user has been invited to collaborate on
    /// (pending). Used to show the "you've been invited" notice.
    @Published private(set) var invitations: [APIProject] = []

    func refreshInvitations() async {
        guard account?.isSignedIn == true, let token = account?.token else {
            invitations = []
            return
        }
        do {
            invitations = try await client.invitations(token: token)
        } catch {
            // Non-fatal — the notice just stays empty.
        }
    }

    /// Accept an invitation: pulls the project into the local library and
    /// links it, so it appears under both users' project lists.
    ///
    /// Every step is guarded and reported — a silent failure here used to
    /// look like "Accept does nothing".
    func acceptInvitation(_ project: APIProject) async {
        guard let token = account?.token else {
            errorMessage = "Not signed in."
            return
        }
        guard let library else {
            errorMessage = "Project library unavailable."
            return
        }
        isSyncing = true
        errorMessage = nil
        statusMessage = nil
        defer { isSyncing = false }
        do {
            // 1. Mark the invitation accepted on the server FIRST. The
            //    project `show` endpoint requires status=accepted, so
            //    fetching before accepting failed with "Not a
            //    collaborator on this project."
            _ = try await client.acceptInvitation(
                token: token, projectID: project.id, userID: account?.user?.id ?? 0)

            // 2. Now fetch the full project (with payload) — allowed.
            let full = try await client.project(token: token, id: project.id)

            // 3. Reuse the existing link if we already have one; otherwise
            //    create a fresh local id.
            let localID = localIDForRemote(project.id) ?? UUID()
            link(localID: localID, remoteID: project.id)

            // 4. Apply the remote content into the local library.
            if let payload = full.payload {
                let data = try JSONEncoder().encode(payload)
                if var decoded = decodePayload(data) {
                    decoded.template = withLocalID(decoded.template, localID)
                    applyPayload(decoded, remote: full)
                } else {
                    applyFlatColumns(full, localID: localID)
                }
            } else {
                applyFlatColumns(full, localID: localID)
            }

            // 5. Make sure the project is actually visible in My Projects
            //    and selected, so the writer sees it immediately.
            if library.template(withID: localID) == nil {
                library.replaceTemplate(SavedTemplate(
                    id: localID,
                    projectTitle: full.title,
                    logline: full.logline ?? "",
                    plot: full.plot ?? "",
                    structure: full.structure.flatMap(ScriptStructure.init(rawValue:)),
                    medium: full.medium.flatMap(Medium.init(rawValue:)),
                    runtime: full.runtime.flatMap { Int($0) }.flatMap(Runtime.init(rawValue:)),
                    selectedGenres: full.genres ?? [],
                    entries: [:],
                    scenes: []))
            }
            // Open it into the wizard so the content is actually visible —
            // setting selectedTemplateID alone left the wizard showing the
            // previous project.
            if let joined = library.template(withID: localID), let wizard {
                library.open(joined, into: wizard)
            } else {
                library.selectedTemplateID = localID
            }

            await refreshInvitations()
            statusMessage = "Joined \"\(project.title)\"."
        } catch {
            errorMessage = "Accept failed: \(error.localizedDescription)"
        }
    }

    /// Decline an invitation (removes the pending pivot row).
    func declineInvitation(_ project: APIProject) async {
        guard let token = account?.token else {
            errorMessage = "Not signed in."
            return
        }
        errorMessage = nil
        statusMessage = nil
        do {
            _ = try await client.declineInvitation(
                token: token, projectID: project.id, userID: account?.user?.id ?? 0)
            await refreshInvitations()
            statusMessage = "Declined \"\(project.title)\"."
        } catch {
            errorMessage = "Decline failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Push

    /// Pushes a local project to the API. Creates it when unlinked,
    /// updates when linked. Returns the API project.
    @discardableResult
    func push(_ template: SavedTemplate) async throws -> APIProject {
        guard let token = account?.token else { throw APIError.badURL }

        let body = pushBody(for: template)

        let result: APIProject
        if let remoteID = remoteID(for: template.id) {
            result = try await client.updateProject(token: token, id: remoteID, body: body)
        } else {
            result = try await client.createProject(token: token, body: body)
            defaults.set(result.id, forKey: remoteIDKey(template.id))
        }
        defaults.set(Date().timeIntervalSince1970, forKey: lastPulledKey(template.id))
        // Record what we pushed so the poll can detect the OTHER user's
        // changes by content hash even when updated_at comparisons fail.
        recordContentHash(localContentHash(template), remoteID: result.id)
        // Also record the pushed content as the last-seen remote hash so
        // the next poll doesn't re-flag OUR OWN push as a collaborator
        // change.
        recordLastSeenHash(localContentHash(template), remoteID: result.id)
        // Bump the build number on every save of a collaborated project —
        // v1 b1, v1 b2, … Only the owner bumps the VERSION (which
        // archives builds); the build counter always advances.
        //
        // NOTE: bump BEFORE encoding the body so the pushed payload
        // carries the NEW build number — bumping after meant the server
        // copy always showed the PREVIOUS build ("no build bump").
        bumpBuildNumber(remoteID: result.id)
        let bumpedBody = pushBody(for: template)
        if let remoteID = remoteID(for: template.id) {
            _ = try? await client.updateProject(token: token, id: remoteID, body: bumpedBody)
        }
        // Re-record the hashes against the bumped body so the next poll
        // doesn't see the second push as a remote change.
        recordContentHash(localContentHash(template), remoteID: result.id)
        recordLastSeenHash(localContentHash(template), remoteID: result.id)
        return result
    }

    /// Pushes the currently selected project. The caller should have saved
    /// the wizard first (views call `library.saveCurrent` before this).
    func pushSelected() async {
        guard let library, let template = library.selectedTemplate else { return }
        isSyncing = true
        errorMessage = nil
        statusMessage = nil
        defer { isSyncing = false }
        do {
            let remote = try await push(template)
            statusMessage = "Pushed \"\(remote.title)\" to CreateIT."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Auto-pushes the selected project when it is already linked to the
    /// API (collaborated). Called after saves so collaborators never have
    /// to press Push manually. Debounced by the caller's save cadence.
    func autoPushSelectedIfLinked() {
        guard let library, let template = library.selectedTemplate,
              remoteID(for: template.id) != nil else { return }
        autoPushTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self,
                      let current = self.library?.selectedTemplate,
                      self.remoteID(for: current.id) != nil else { return }
                do {
                    _ = try await self.push(current)
                    self.lastPushError = nil
                } catch {
                    // Surface push failures — silent `try?` meant the user
                    // saw "Synced" while nothing ever reached the server.
                    self.lastPushError = error.localizedDescription
                }
            }
        }
        autoPushTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    /// Debounced auto-push timer + last push error (shown in the sidebar).
    private var autoPushTimer: DispatchWorkItem?
    @Published var lastPushError: String?

    /// Per-page "Refresh" buttons call this: fetches the remote project
    /// list + full content for linked projects and updates the red-light
    /// set immediately, without waiting for the 30s poll.
    @Published private(set) var isRefreshing = false

    func refreshNow() async {
        isRefreshing = true
        defer { isRefreshing = false }
        await checkForRemoteChanges()
    }

    // MARK: - Content-hash fallback detection

    /// A short hash of a project's content, stored per remote id so the
    /// poll can detect changes even when `updated_at` is missing or the
    /// clock comparison fails (timezone/clock skew between Macs).
    private func contentHashKey(_ remoteID: Int) -> String { "sync.contentHash.\(remoteID)" }

    /// Hash of the last-seen REMOTE payload per remote id — the poll
    /// compares the freshly fetched remote content against this.
    func lastSeenHashKey(_ remoteID: Int) -> String { "sync.lastSeenHash.\(remoteID)" }

    /// Computes a stable hash of the local project's content.
    func localContentHash(_ template: SavedTemplate) -> String {
        var hasher = Hasher()
        hasher.combine(template.projectTitle)
        hasher.combine(template.logline)
        hasher.combine(template.plot)
        for (k, v) in template.entries.sorted(by: { $0.key < $1.key }) {
            hasher.combine(k); hasher.combine(v)
        }
        for s in template.scenes {
            hasher.combine(s.id); hasher.combine(s.title); hasher.combine(s.summary)
        }
        return String(hasher.finalize())
    }

    /// Computes a stable hash of a fetched REMOTE project's payload —
    /// same shape as `localContentHash` so the two are comparable.
    func remotePayloadHash(_ remote: APIProject) -> String {
        guard let templateObj = remote.payload?["template"]?.objectValue else {
            // No payload — hash the flat columns instead.
            var hasher = Hasher()
            hasher.combine(remote.title)
            hasher.combine(remote.logline ?? "")
            hasher.combine(remote.plot ?? "")
            return String(hasher.finalize())
        }
        var hasher = Hasher()
        let str: (AnyJSON?) -> String = { $0?.stringValue ?? "" }
        hasher.combine(str(templateObj["projectTitle"]))
        hasher.combine(str(templateObj["logline"]))
        hasher.combine(str(templateObj["plot"]))
        if let entries = templateObj["entries"]?.objectValue {
            for (k, v) in entries.sorted(by: { $0.key < $1.key }) {
                hasher.combine(k); hasher.combine(str(v))
            }
        }
        if let scenes = templateObj["scenes"]?.arrayValue {
            for case .object(let scene) in scenes {
                hasher.combine(str(scene["id"]))
                hasher.combine(str(scene["title"]))
                hasher.combine(str(scene["summary"]))
            }
        }
        return String(hasher.finalize())
    }

    /// Records the current local content hash for a remote id.
    func recordContentHash(_ hash: String, remoteID: Int) {
        defaults.set(hash, forKey: contentHashKey(remoteID))
    }

    func storedContentHash(remoteID: Int) -> String? {
        defaults.string(forKey: contentHashKey(remoteID))
    }

    /// Records the last-seen remote payload hash (called after a poll
    /// fetches content, and after accept/decline so the next poll doesn't
    /// re-flag the same content).
    func recordLastSeenHash(_ hash: String, remoteID: Int) {
        defaults.set(hash, forKey: lastSeenHashKey(remoteID))
    }

    /// Builds the API request body: flat columns + full payload blob.
    private func pushBody(for template: SavedTemplate) -> [String: Any] {
        var body: [String: Any] = [
            "title": template.displayTitle,
            "logline": template.logline,
            "plot": template.plot,
            "structure": template.structure?.rawValue ?? "",
            "medium": template.medium?.rawValue ?? "",
            "runtime": template.runtime.map { String($0.rawValue) } ?? "",
            "genres": template.selectedGenres,
        ]
        if let payload = encodePayload(template) {
            body["payload"] = payload
        }
        return body
    }

    /// Encodes the full project (template + entities) into a JSON dict for
    /// the API `payload` column. Also embeds any UNRESOLVED declines so the
    /// originator of an edit sees "declined" notices and can Force/Remove.
    func encodePayload(_ template: SavedTemplate) -> [String: Any]? {
        let entities = library?.entities.filter { $0.projectID == template.id } ?? []
        guard let data = try? encoder.encode(PullPayload(template: template, entities: entities)),
              var dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let remoteID = remoteID(for: template.id) {
            // ALWAYS ship the keys — even when EMPTY. Omitting them meant
            // a cleared/reset state never reached the server, so the other
            // user's merge kept the old entries forever ("history never
            // leaves user B's computer"). Empty arrays now OVERWRITE the
            // server copy, making the push authoritative.
            let declines = pendingDeclines(remoteID: remoteID)
            if let declineData = try? declineEncoder.encode(declines),
               let declineArray = try? JSONSerialization.jsonObject(with: declineData) as? [[String: Any]] {
                dict["declines"] = declineArray
            }
            let history = loadItemHistory(remoteID: remoteID)
            if let historyData = try? declineEncoder.encode(history),
               let historyArray = try? JSONSerialization.jsonObject(with: historyData) as? [[String: Any]] {
                dict["itemHistory"] = historyArray
            }
            // Notes ride online too — user B attaches notes to items
            // instead of editing; user A reads them and decides.
            let notes = loadNotes(remoteID: remoteID)
            if let notesData = try? declineEncoder.encode(notes),
               let notesArray = try? JSONSerialization.jsonObject(with: notesData) as? [[String: Any]] {
                dict["notes"] = notesArray
            }
            // Version/build info + edit lock ride online too.
            let versionInfo = loadVersionInfo(remoteID: remoteID)
            if let versionData = try? declineEncoder.encode(versionInfo),
               let versionDict = try? JSONSerialization.jsonObject(with: versionData) as? [String: Any] {
                dict["versionInfo"] = versionDict
            }
        }
        return dict
    }

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: - Pull

    /// Pulls a remote project and replaces the local copy. When the remote
    /// content differs from the local baseline, a COLLABORATOR change is
    /// recorded so the writer sees the update in Change History.
    func pull(remoteID: Int) async {
        guard let token = account?.token, let library else { return }
        isSyncing = true
        errorMessage = nil
        statusMessage = nil
        defer { isSyncing = false }
        do {
            let remote = try await client.project(token: token, id: remoteID)
            guard let payload = remote.payload else {
                // No payload (legacy row) — fall back to flat columns.
                applyFlatColumns(remote, localID: localIDForRemote(remoteID))
                statusMessage = "Pulled \"\(remote.title)\" (no payload on server)."
                return
            }
            // Re-encode the AnyJSON payload back to Data, then decode.
            let data = try JSONEncoder().encode(payload)
            guard var decoded = decodePayload(data) else {
                errorMessage = "Server payload could not be decoded."
                return
            }
            // Keep the LOCAL id so the link survives the pull.
            if let localID = localIDForRemote(remoteID) {
                decoded.template = withLocalID(decoded.template, localID)
            }
            applyPayload(decoded, remote: remote)
            statusMessage = "Pulled \"\(remote.title)\" from CreateIT."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private struct PullPayload: Codable {
        var template: SavedTemplate
        var entities: [StoryEntity]
    }

    private func decodePayload(_ data: Data) -> PullPayload? {
        try? decoder.decode(PullPayload.self, from: data)
    }

    func localIDForRemote(_ remoteID: Int) -> UUID? {
        // Scan UserDefaults for the matching link.
        var found: UUID?
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix("sync.remoteID.") {
            if value as? Int == remoteID {
                let uuidString = key.dropFirst("sync.remoteID.".count)
                found = UUID(uuidString: String(uuidString))
                break
            }
        }
        return found
    }

    /// Applies a freshly fetched remote project into the local library +
    /// wizard. Used by the poll's auto-pull path.
    private func applyRemoteContent(_ remote: APIProject) {
        guard let payload = remote.payload else {
            applyFlatColumns(remote, localID: localIDForRemote(remote.id))
            return
        }
        let data = try? JSONEncoder().encode(payload)
        guard let data else { return }
        guard var decoded = decodePayload(data) else { return }
        if let localID = localIDForRemote(remote.id) {
            decoded.template = withLocalID(decoded.template, localID)
        }
        applyPayload(decoded, remote: remote)
    }

    private func applyPayload(_ payload: PullPayload, remote: APIProject) {
        guard let library else { return }
        let localID = payload.template.id

        library.replaceTemplate(payload.template)

        // Replace entities for this project.
        library.replaceEntities(payload.entities, forProject: localID)

        // Clear the project's STALE change records first. The collaborator's
        // change records live in THIS user's local UserDefaults — when the
        // other user resets and pushes, the old records lingered forever
        // ("all the changes still show on user B's history"). Clearing here
        // means the history reflects only the incoming change.
        changeTracker?.clearChanges(projectID: localID)

        // Attribute the change to a collaborator — the tracker diffs
        // against the baseline and only records when content differs.
        changeTracker?.recordCollaboratorUpdate(for: payload.template)

        // If this project is currently OPEN in the wizard, reload it into
        // the wizard too — otherwise the writer keeps looking at the old
        // content and the collaborator's edit "doesn't come through".
        if library.selectedTemplateID == localID, let wizard {
            library.open(payload.template, into: wizard)
        }

        defaults.set(Date().timeIntervalSince1970, forKey: lastPulledKey(localID))

        // Re-anchor the baseline to the pulled content so the NEXT save
        // diffs against the fresh state — otherwise the pre-pull baseline
        // re-records everything on the next save.
        changeTracker?.reanchorBaseline(localID, to: payload.template)

        // Clear the notification for this project.
        if let remoteID = remoteID(for: localID) {
            projectsNeedingPull.remove(remoteID)
            pendingRemoteContent[remoteID] = nil
            recordContentHash(localContentHash(payload.template), remoteID: remoteID)
            recordLastSeenHash(localContentHash(payload.template), remoteID: remoteID)
        }
    }

    private func applyFlatColumns(_ remote: APIProject, localID: UUID?) {
        guard let library, let localID else { return }
        var template = library.template(withID: localID) ?? SavedTemplate(
            id: localID,
            projectTitle: remote.title,
            logline: remote.logline ?? "",
            plot: remote.plot ?? "",
            structure: remote.structure.flatMap(ScriptStructure.init(rawValue:)),
            medium: remote.medium.flatMap(Medium.init(rawValue:)),
            runtime: remote.runtime.flatMap { Int($0) }.flatMap(Runtime.init(rawValue:)),
            selectedGenres: remote.genres ?? [],
            entries: [:],
            scenes: [])
        template.projectTitle = remote.title
        template.logline = remote.logline ?? template.logline
        template.plot = remote.plot ?? template.plot
        if let s = remote.structure { template.structure = ScriptStructure(rawValue: s) }
        if let m = remote.medium { template.medium = Medium(rawValue: m) }
        if let r = remote.runtime { template.runtime = Runtime(rawValue: Int(r) ?? 0) }
        if let g = remote.genres { template.selectedGenres = g }
        library.replaceTemplate(template)
        // Reload the open wizard so the change is visible immediately.
        if library.selectedTemplateID == localID, let wizard {
            library.open(template, into: wizard)
        }
        if let remoteID = remoteID(for: localID) {
            projectsNeedingPull.remove(remoteID)
            pendingRemoteContent[remoteID] = nil
        }
    }

    // MARK: - Link / unlink

    /// Links an existing local project to a remote one (or relinks).
    func link(localID: UUID, remoteID: Int) {
        defaults.set(remoteID, forKey: remoteIDKey(localID))
    }

    /// Unlinks a local project from the API (remote copy stays).
    func unlink(localID: UUID) {
        defaults.removeObject(forKey: remoteIDKey(localID))
    }

    /// Pushes every local project that has content, creating/updating
    /// remote rows. Used by "Sync All".
    func pushAll() async {
        guard let library else { return }
        isSyncing = true
        errorMessage = nil
        statusMessage = nil
        defer { isSyncing = false }
        var pushed = 0
        do {
            for template in library.templates {
                _ = try await push(template)
                pushed += 1
            }
            statusMessage = "Pushed \(pushed) project\(pushed == 1 ? "" : "s") to CreateIT."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Lightweight background check: fetches the remote project list and
    /// compares each linked project's `updated_at` against the last time we
    /// saw it. Updates `projectsNeedingPull` (the "red light" set) and
    /// refreshes invitations. No payload is downloaded, so this is cheap
    /// enough to poll on a timer.
    @discardableResult
    func checkForRemoteChanges() async -> [Int] {
        guard account?.isSignedIn == true, let token = account?.token else {
            projectsNeedingPull = []
            return []
        }
        isPolling = true
        defer { isPolling = false }
        do {
            async let remotesTask = client.projects(token: token)
            async let invitesTask = client.invitations(token: token)
            let remotes = try await remotesTask
            remoteProjects = remotes
            invitations = (try? await invitesTask) ?? []

            var changed: Set<Int> = []
            var contents: [Int: APIProject] = [:]
            for remote in remotes {
                guard let localID = localIDForRemote(remote.id),
                      let local = library?.template(withID: localID) else { continue }

                // ALWAYS fetch the full remote content for linked projects
                // and compare CONTENT — the updated_at vs lastPulled check
                // proved unreliable (clock skew, +1s window, and the
                // content-hash fallback only ran when updated_at was
                // missing). Content comparison is the ground truth: if the
                // remote payload differs from what we last saw, the
                // collaborator changed something.
                guard let full = try? await client.project(token: token, id: remote.id) else { continue }

                // Sync declines + item history + notes EVERY cycle, not
                // just when the content hash changes. The hash only
                // covers title/logline/plot/entries/scenes — a note or
                // history-only change never altered the hash, so the
                // stale state was never re-synced.
                mergeServerDeclines(remoteID: remote.id, payload: full.payload)
                mergeServerItemHistory(remoteID: remote.id, payload: full.payload)
                mergeServerNotes(remoteID: remote.id, payload: full.payload)
                mergeServerVersionInfo(remoteID: remote.id, payload: full.payload)

                let remoteHash = remotePayloadHash(full)
                let lastSeenHash = defaults.string(forKey: lastSeenHashKey(remote.id))
                if remoteHash != lastSeenHash {
                    // Remote content differs from what we last saw.
                    changed.insert(remote.id)
                    contents[remote.id] = full
                    defaults.set(remoteHash, forKey: lastSeenHashKey(remote.id))

                    // AUTO-PULL: apply the remote content into the local
                    // library + wizard immediately. Without this, the
                    // banner kept showing the diff forever (the local copy
                    // never caught up) AND the user's own edits echoed back
                    // as "collaborator changes" — the back-and-forth loop.
                    // The hash is already recorded, so this runs once per
                    // genuine remote change.
                    applyRemoteContent(full)
                }
            }
            projectsNeedingPull = changed
            pendingRemoteContent = contents
            return Array(changed)
        } catch {
            return []
        }
    }

    /// Starts a repeating background poll (every `interval` seconds) that
    /// checks for collaborator changes and new invitations. Call once from
    /// the app; stops automatically when the store is deinited or signed out.
    /// 10s interval — collaborated projects are fully online, so changes
    /// should appear quickly (dynamic notifications).
    func startPolling(interval: TimeInterval = 10) {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.checkForRemoteChanges()
            }
        }
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    /// Parses an ISO-8601 timestamp like "2026-12-17T19:31:07.000000Z".
    private func isoDate(_ string: String?) -> Date? {
        guard let string else { return nil }
        let withFractional = string
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let d = formatter.date(from: withFractional) { return d }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: withFractional)
    }

    /// Pulls every remote project that is linked to a local one. Unlinked
    /// remote projects are pulled into new local projects. Used by
    /// "Pull All" — this is how collaborator updates arrive.
    func pullAll() async {
        guard let token = account?.token, let library else { return }
        isSyncing = true
        errorMessage = nil
        statusMessage = nil
        defer { isSyncing = false }
        do {
            let remotes = try await client.projects(token: token)
            remoteProjects = remotes
            var pulled = 0
            for remote in remotes {
                let localID = localIDForRemote(remote.id)
                guard let localID else {
                    // Unlinked remote project — pull it into a new local one.
                    try await pullUnlinked(remote)
                    pulled += 1
                    continue
                }
                try await pullInto(localID: localID, remoteID: remote.id)
                pulled += 1
            }
            statusMessage = "Pulled \(pulled) project\(pulled == 1 ? "" : "s") from CreateIT."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Pulls a single remote project into an existing local project.
    private func pullInto(localID: UUID, remoteID: Int) async throws {
        guard let token = account?.token else { return }
        let remote = try await client.project(token: token, id: remoteID)
        guard let payload = remote.payload else {
            applyFlatColumns(remote, localID: localID)
            return
        }
        let data = try JSONEncoder().encode(payload)
        guard var decoded = decodePayload(data) else { return }
        // Keep the LOCAL id so the link survives the pull.
        decoded.template = withLocalID(decoded.template, localID)
        applyPayload(decoded, remote: remote)
    }

    /// Re-keys a decoded template (and its entities) to the local id.
    private func withLocalID(_ template: SavedTemplate, _ localID: UUID) -> SavedTemplate {
        var t = template
        if t.id != localID {
            t = SavedTemplate(
                id: localID,
                projectTitle: t.projectTitle,
                logline: t.logline,
                plot: t.plot,
                structure: t.structure,
                medium: t.medium,
                runtime: t.runtime,
                selectedGenres: t.selectedGenres,
                entries: t.entries,
                scenes: t.scenes,
                createdAt: t.createdAt,
                updatedAt: t.updatedAt)
        }
        return t
    }

    /// Pulls an unlinked remote project into a brand-new local project.
    private func pullUnlinked(_ remote: APIProject) async throws {
        guard let token = account?.token, let library else { return }
        let localID = UUID()
        link(localID: localID, remoteID: remote.id)
        guard let payload = remote.payload else {
            applyFlatColumns(remote, localID: localID)
            return
        }
        let full = try await client.project(token: token, id: remote.id)
        let data = try JSONEncoder().encode(full.payload ?? payload)
        guard var decoded = decodePayload(data) else { return }
        // Re-key the template to the new local id.
        decoded.template = SavedTemplate(
            id: localID,
            projectTitle: full.title,
            logline: full.logline ?? "",
            plot: full.plot ?? "",
            structure: decoded.template.structure,
            medium: decoded.template.medium,
            runtime: decoded.template.runtime,
            selectedGenres: full.genres ?? decoded.template.selectedGenres,
            entries: decoded.template.entries,
            scenes: decoded.template.scenes,
            createdAt: decoded.template.createdAt,
            updatedAt: decoded.template.updatedAt)
        applyPayload(decoded, remote: full)
    }
}
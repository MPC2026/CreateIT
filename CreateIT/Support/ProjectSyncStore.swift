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

    weak var library: TemplateLibraryStore?
    weak var account: AccountStore?
    weak var changeTracker: ChangeTracker?

    private let defaults = UserDefaults.standard
    private let client = APIClient.shared

    // MARK: - Mapping keys

    private func remoteIDKey(_ localID: UUID) -> String { "sync.remoteID.\(localID.uuidString)" }
    private func lastPulledKey(_ localID: UUID) -> String { "sync.lastPulledAt.\(localID.uuidString)" }

    /// The API id linked to a local project, if any.
    func remoteID(for localID: UUID) -> Int? {
        defaults.object(forKey: remoteIDKey(localID)) as? Int
    }

    /// Whether a local project is synced to the API.
    func isSynced(_ localID: UUID) -> Bool {
        remoteID(for: localID) != nil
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
    /// the API `payload` column.
    func encodePayload(_ template: SavedTemplate) -> [String: Any]? {
        let entities = library?.entities.filter { $0.projectID == template.id } ?? []
        guard let data = try? encoder.encode(PullPayload(template: template, entities: entities)),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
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

    private func localIDForRemote(_ remoteID: Int) -> UUID? {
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

    private func applyPayload(_ payload: PullPayload, remote: APIProject) {
        guard let library else { return }
        let localID = payload.template.id

        library.replaceTemplate(payload.template)

        // Replace entities for this project.
        library.replaceEntities(payload.entities, forProject: localID)

        // Attribute the change to a collaborator — the tracker diffs
        // against the baseline and only records when content differs.
        changeTracker?.recordCollaboratorUpdate(for: payload.template)

        defaults.set(Date().timeIntervalSince1970, forKey: lastPulledKey(localID))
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
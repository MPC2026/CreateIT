import Foundation

/// Build/version tracking + edit lock for collaborated projects.
///
/// Model:
/// - User A CREATES the project → it starts at **v1 b1**.
/// - User B (or A) saves changes → the BUILD number bumps (v1 b2, b3…).
///   The build number lives in the payload under `buildNumber`.
/// - Only the CREATOR (owner) can bump the VERSION (v1 → v2), which
///   archives all previous builds into `archivedBuilds` and resets the
///   build counter to b1. Keeps the cache from growing crazy.
/// - EDIT LOCK: only one collaborator edits at a time. A user "Opens for
///   edit" (claims the lock); while claimed by someone else, the other
///   user is read-only. The claimer releases on close or after a
///   heartbeat timeout.
struct CollabVersionInfo: Codable, Equatable {
    var version: Int
    var build: Int
    /// Archived snapshots: version.build → full template payload.
    var archivedBuilds: [ArchivedBuild]
    /// Who currently holds the edit lock (user id + name), if anyone.
    var editLockBy: Int?
    var editLockByName: String?
    var editLockAt: Date?
    /// A pending request from another user asking to TAKE the edit lock.
    /// The current holder sees Accept/Decline; Decline can carry a note
    /// ("still working on this").
    var editRequestBy: Int?
    var editRequestByName: String?
    var editRequestAt: Date?
    var editRequestNote: String?

    struct ArchivedBuild: Codable, Equatable, Identifiable {
        var id: String { label }
        var label: String       // e.g. "v1 b3"
        var archivedAt: Date
        var template: SavedTemplate
    }

    init(version: Int = 1, build: Int = 1,
         archivedBuilds: [ArchivedBuild] = [],
         editLockBy: Int? = nil, editLockByName: String? = nil,
         editLockAt: Date? = nil,
         editRequestBy: Int? = nil, editRequestByName: String? = nil,
         editRequestAt: Date? = nil, editRequestNote: String? = nil) {
        self.version = version
        self.build = build
        self.archivedBuilds = archivedBuilds
        self.editLockBy = editLockBy
        self.editLockByName = editLockByName
        self.editLockAt = editLockAt
        self.editRequestBy = editRequestBy
        self.editRequestByName = editRequestByName
        self.editRequestAt = editRequestAt
        self.editRequestNote = editRequestNote
    }
}

extension ProjectSyncStore {
    private func versionKey(_ remoteID: Int) -> String { "sync.version.\(remoteID)" }

    /// JSON encoder/decoder for the version-info mirror (the old
    /// declineEncoder/declineDecoder lived in the deleted CollabDiff).
    private var versionEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private var versionDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// The version info for a project (local mirror of the server copy).
    func loadVersionInfo(remoteID: Int) -> CollabVersionInfo {
        guard let data = defaults.data(forKey: versionKey(remoteID)),
              let decoded = try? versionDecoder.decode(CollabVersionInfo.self, from: data) else {
            return CollabVersionInfo()
        }
        return decoded
    }

    func saveVersionInfo(_ info: CollabVersionInfo, remoteID: Int) {
        if let data = try? versionEncoder.encode(info) {
            defaults.set(data, forKey: versionKey(remoteID))
        }
    }

    /// The version info for the currently open project.
    var openProjectVersionInfo: CollabVersionInfo? {
        guard let remoteID = openProjectRemoteID else { return nil }
        return loadVersionInfo(remoteID: remoteID)
    }

    /// Display label like "v1 b3".
    func versionLabel(remoteID: Int) -> String {
        let info = loadVersionInfo(remoteID: remoteID)
        return "v\(info.version) b\(info.build)"
    }

    /// Whether the signed-in user is the project's CREATOR (owner).
    func isOwnerOfOpenProject() -> Bool {
        guard let library, let localID = library.selectedTemplateID,
              let remoteID = remoteID(for: localID),
              let remote = remoteProjects.first(where: { $0.id == remoteID }),
              let owner = remote.owner,
              let me = account?.user else { return false }
        return owner.id == me.id
    }

    /// Bump the BUILD number — called on every save of a collaborated
    /// project. The new build rides online in the payload.
    func bumpBuildNumber(remoteID: Int) {
        var info = loadVersionInfo(remoteID: remoteID)
        info.build += 1
        saveVersionInfo(info, remoteID: remoteID)
    }

    /// OWNER ONLY: bump the VERSION — archives the current build into
    /// `archivedBuilds` and resets the build counter to b1.
    func bumpVersion(remoteID: Int, template: SavedTemplate) {
        var info = loadVersionInfo(remoteID: remoteID)
        let label = "v\(info.version) b\(info.build)"
        info.archivedBuilds.append(
            CollabVersionInfo.ArchivedBuild(label: label,
                                            archivedAt: .now,
                                            template: template))
        info.version += 1
        info.build = 1
        saveVersionInfo(info, remoteID: remoteID)
        // Push so both users see the new version immediately.
        Task { _ = try? await push(template) }
    }

    /// Restore an archived build as the current content.
    func restoreArchivedBuild(_ build: CollabVersionInfo.ArchivedBuild, remoteID: Int) {
        guard let library else { return }
        var restored = build.template
        // Re-key to the local id if needed.
        if let localID = localIDForRemote(remoteID), restored.id != localID {
            restored = SavedTemplate(
                id: localID,
                projectTitle: restored.projectTitle,
                logline: restored.logline,
                plot: restored.plot,
                structure: restored.structure,
                medium: restored.medium,
                runtime: restored.runtime,
                selectedGenres: restored.selectedGenres,
                entries: restored.entries,
                scenes: restored.scenes,
                createdAt: restored.createdAt,
                updatedAt: restored.updatedAt)
        }
        library.replaceTemplate(restored)
        if library.selectedTemplateID == restored.id, let wizard {
            library.open(restored, into: wizard)
        }
        var info = loadVersionInfo(remoteID: remoteID)
        info.build += 1
        saveVersionInfo(info, remoteID: remoteID)
        Task { _ = try? await push(restored) }
    }

    // MARK: - Edit lock

    /// Whether the lock is stale (holder gone > 60s without refresh).
    private func lockIsStale(_ info: CollabVersionInfo) -> Bool {
        guard let at = info.editLockAt else { return true }
        return Date().timeIntervalSince(at) > 60
    }

    /// Whether SOMEONE ELSE currently holds the edit lock.
    func editLockedByOther(remoteID: Int) -> Bool {
        let info = loadVersionInfo(remoteID: remoteID)
        guard let holder = info.editLockBy, !lockIsStale(info),
              let me = account?.user else { return false }
        return holder != me.id
    }

    /// Whether the signed-in user HOLDS the edit lock.
    func editLockHeldByMe(remoteID: Int) -> Bool {
        let info = loadVersionInfo(remoteID: remoteID)
        guard let holder = info.editLockBy, !lockIsStale(info),
              let me = account?.user else { return false }
        return holder == me.id
    }

    /// Claim the edit lock ("Open for edit"). Returns false when someone
    /// else holds it.
    @discardableResult
    func claimEditLock(remoteID: Int) -> Bool {
        var info = loadVersionInfo(remoteID: remoteID)
        if info.editLockBy != nil, !lockIsStale(info) {
            guard let me = account?.user, info.editLockBy == me.id else { return false }
        }
        info.editLockBy = account?.user?.id
        info.editLockByName = account?.user?.name
        info.editLockAt = .now
        saveVersionInfo(info, remoteID: remoteID)
        Task {
            if let library, let localID = localIDForRemote(remoteID),
               let template = library.template(withID: localID) {
                _ = try? await push(template)
            }
        }
        return true
    }

    /// Release the edit lock ("Close for edit").
    func releaseEditLock(remoteID: Int) {
        var info = loadVersionInfo(remoteID: remoteID)
        guard let me = account?.user, info.editLockBy == me.id else { return }
        info.editLockBy = nil
        info.editLockByName = nil
        info.editLockAt = nil
        saveVersionInfo(info, remoteID: remoteID)
        Task {
            if let library, let localID = localIDForRemote(remoteID),
               let template = library.template(withID: localID) {
                _ = try? await push(template)
            }
        }
    }

    /// Refresh the lock heartbeat (call while editing).
    func refreshEditLock(remoteID: Int) {
        var info = loadVersionInfo(remoteID: remoteID)
        guard let me = account?.user, info.editLockBy == me.id else { return }
        info.editLockAt = .now
        saveVersionInfo(info, remoteID: remoteID)
    }

    // MARK: - Edit handoff (request / accept / decline)

    /// Whether a request from SOMEONE ELSE is pending for the open
    /// project (the signed-in user is the one being asked to give up or
    /// hand over the lock).
    func editRequestPendingForMe(remoteID: Int) -> Bool {
        let info = loadVersionInfo(remoteID: remoteID)
        guard let requester = info.editRequestBy, !lockIsStale(info),
              let me = account?.user else { return false }
        return requester != me.id
    }

    /// The name of the user who requested the edit lock, if any.
    func editRequesterName(remoteID: Int) -> String? {
        loadVersionInfo(remoteID: remoteID).editRequestByName
    }

    /// Request the edit lock while someone else holds it. Instead of
    /// stealing the lock, this files a request; the holder sees
    /// Accept/Decline. Returns false when the lock is free or already
    /// mine (caller should just claim it directly).
    @discardableResult
    func requestEditLock(remoteID: Int) -> Bool {
        var info = loadVersionInfo(remoteID: remoteID)
        guard let me = account?.user else { return false }
        // Lock free or mine → no request needed.
        if info.editLockBy == nil || lockIsStale(info) || info.editLockBy == me.id {
            return false
        }
        info.editRequestBy = me.id
        info.editRequestByName = me.name
        info.editRequestAt = .now
        info.editRequestNote = nil
        saveVersionInfo(info, remoteID: remoteID)
        pushVersionInfo(remoteID: remoteID)
        return true
    }

    /// Holder ACCEPTS the handoff: the requester takes the lock, the
    /// current holder releases and drops into read-only.
    func acceptEditRequest(remoteID: Int) {
        var info = loadVersionInfo(remoteID: remoteID)
        guard let requester = info.editRequestBy else { return }
        info.editLockBy = requester
        info.editLockByName = info.editRequestByName
        info.editLockAt = .now
        info.editRequestBy = nil
        info.editRequestByName = nil
        info.editRequestAt = nil
        info.editRequestNote = nil
        saveVersionInfo(info, remoteID: remoteID)
        pushVersionInfo(remoteID: remoteID)
        // The accepting holder is no longer editing — leave edit mode.
        if editModeActive {
            editModeActive = false
        }
    }

    /// Holder DECLINES the handoff, optionally with a note ("still
    /// working on this"). The requester sees the note on their next
    /// quiet check.
    func declineEditRequest(remoteID: Int, note: String?) {
        var info = loadVersionInfo(remoteID: remoteID)
        guard let requester = info.editRequestBy else { return }
        // Keep the request fields but mark it declined by clearing the
        // requester and stashing the note for the requester to see.
        info.editRequestBy = nil
        info.editRequestByName = nil
        info.editRequestAt = nil
        info.editRequestNote = note
        saveVersionInfo(info, remoteID: remoteID)
        pushVersionInfo(remoteID: remoteID)
        _ = requester
    }

    /// Whether the signed-in user has an UNREAD decline note (someone
    /// declined their request and left a message).
    func hasDeclineNote(remoteID: Int) -> Bool {
        guard let me = account?.user else { return false }
        let info = loadVersionInfo(remoteID: remoteID)
        // A note with no pending request = a decline addressed to me.
        return info.editRequestBy == nil && !(info.editRequestNote ?? "").isEmpty
    }

    /// Clears the decline note after the requester has seen it.
    func clearDeclineNote(remoteID: Int) {
        var info = loadVersionInfo(remoteID: remoteID)
        guard info.editRequestBy == nil else { return }
        info.editRequestNote = nil
        saveVersionInfo(info, remoteID: remoteID)
        pushVersionInfo(remoteID: remoteID)
    }

    /// Pushes just the version info (lock/request state) without the full
    /// template — cheap, and the lock state must propagate fast.
    private func pushVersionInfo(remoteID: Int) {
        Task {
            guard let library, let localID = localIDForRemote(remoteID),
                  let template = library.template(withID: localID) else { return }
            _ = try? await push(template)
        }
    }

    /// Replace the local version info with the SERVER's (server is
    /// authoritative). Called every poll cycle.
    func mergeServerVersionInfo(remoteID: Int, payload: [String: AnyJSON]?) {
        guard let versionJSON = payload?["versionInfo"]?.objectValue else { return }
        let dict = decodedDict(versionJSON)
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let info = try? versionDecoder.decode(CollabVersionInfo.self, from: data) else { return }
        saveVersionInfo(info, remoteID: remoteID)
    }

    private func decodedDict(_ json: [String: AnyJSON]) -> [String: Any] {
        var result: [String: Any] = [:]
        for (key, value) in json {
            switch value {
            case .string(let s): result[key] = s
            case .number(let n): result[key] = n
            case .bool(let b): result[key] = b
            case .null: result[key] = NSNull()
            case .array(let arr):
                result[key] = arr.map { elem -> Any in
                    if case .object(let obj) = elem { return decodedDict(obj) }
                    if case .string(let s) = elem { return s }
                    if case .number(let n) = elem { return n }
                    if case .bool(let b) = elem { return b }
                    return NSNull()
                }
            case .object(let obj):
                result[key] = decodedDict(obj)
            }
        }
        return result
    }
}
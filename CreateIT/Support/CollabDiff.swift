import Foundation

/// The sections of a project that can carry pending collaborator changes.
enum CollabSection: String, CaseIterable {
    case plot
    case beats
    case scenes
    case characters
    case locations

    var label: String {
        switch self {
        case .plot: return "the plot"
        case .beats: return "the beats"
        case .scenes: return "the scenes"
        case .characters: return "the characters"
        case .locations: return "the locations"
        }
    }
}

/// A single pending collaborator change on ONE item (scene, beat, entity).
/// The review UI shows this inline on the item's card with Accept / Decline.
struct CollabItemChange: Identifiable {
    let id = UUID()
    let section: CollabSection
    /// Stable item key: scene UUID, beat key, or entity name (lowercased).
    let itemKey: String
    let itemLabel: String
    let oldText: String
    let newText: String
    var kind: CollabChangeKind

    enum CollabChangeKind {
        case modified
        case added
        case removed
    }
}

/// One old-vs-new line in a diff.
struct CollabDiffRowModel: Identifiable {
    let id = UUID()
    var oldText: String
    var newText: String
}

/// A computed diff for one section: the rows to display.
struct CollabSectionDiff {
    var rows: [CollabDiffRowModel]
}

/// Computes per-section diffs between the LOCAL project (baseline) and the
/// pending REMOTE payload, and applies/merges individual sections.
///
/// The remote payload is decoded from `APIProject.payload` into
/// `CollabRemotePayload` (template + entities), matching the shape
/// `ProjectSyncStore` pushes.
struct CollabRemotePayload: Codable {
    var template: SavedTemplate
    var entities: [StoryEntity]
}

extension ProjectSyncStore {
    // MARK: - Decode

    /// Decodes the pending remote payload for a remote project id, if present.
    func remotePayload(for remoteID: Int) -> CollabRemotePayload? {
        guard let remote = pendingRemoteContent[remoteID],
              let payload = remote.payload else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? JSONEncoder().encode(payload) else { return nil }
        return try? decoder.decode(CollabRemotePayload.self, from: data)
    }

    /// The pending remote payload for the currently OPEN project, if any.
    var pendingRemoteForOpenProject: CollabRemotePayload? {
        guard let library, let localID = library.selectedTemplateID,
              let remoteID = remoteID(for: localID) else { return nil }
        return remotePayload(for: remoteID)
    }

    /// Which wizard pages have pending collaborator changes for the OPEN
    /// project — used to badge the step indicator in the header nav.
    /// Uses the echo-filtered item changes so the user's OWN edits don't
    /// light up the page dots.
    var changedPagesForOpenProject: Set<WizardStep> {
        let changes = itemChangesForOpenProject()
        var pages: Set<WizardStep> = []
        for change in changes {
            switch change.section {
            case .plot: pages.insert(.plot)
            case .beats: pages.insert(.template)
            case .scenes, .characters, .locations: pages.insert(.outline)
            }
        }
        return pages
    }

    // MARK: - Per-item changes

    /// All pending per-item changes for the currently OPEN project:
    /// scenes keyed by scene UUID, beats keyed by beat key, characters and
    /// locations keyed by lowercased name. Used to badge individual cards.
    ///
    /// Changes the LOCAL user made since the last pull are EXCLUDED —
    /// otherwise the user's own edits (auto-pushed, then seen back from
    /// the server before the local copy catches up) flag the banner and
    /// cards "back and forth" between the two users.
    func itemChangesForOpenProject() -> [CollabItemChange] {
        guard let remote = pendingRemoteForOpenProject,
              let library, let localID = library.selectedTemplateID,
              let local = library.template(withID: localID) else { return [] }
        let all = itemChanges(section: .scenes, local: local, remote: remote, library: library, localID: localID)
            + itemChanges(section: .beats, local: local, remote: remote, library: library, localID: localID)
            + itemChanges(section: .characters, local: local, remote: remote, library: library, localID: localID)
            + itemChanges(section: .locations, local: local, remote: remote, library: library, localID: localID)
        // Drop changes where the remote text matches what the local user
        // ALREADY has pending in the wizard — those are the user's own
        // edits echoing back, not a collaborator change.
        guard let wizard else { return all }
        return all.filter { change in
            switch change.section {
            case .scenes:
                return wizard.scenes.first(where: { $0.id.uuidString == change.itemKey })?.summary
                    != change.newText
            case .beats:
                return wizard.entries[change.itemKey] != change.newText
            case .characters, .locations, .plot:
                return true
            }
        }
    }

    /// The pending change for one item, if any.
    func change(forItem key: String) -> CollabItemChange? {
        itemChangesForOpenProject().first { $0.itemKey == key }
    }

    /// Computes per-item changes for one section.
    private func itemChanges(section: CollabSection,
                             local: SavedTemplate,
                             remote: CollabRemotePayload,
                             library: TemplateLibraryStore,
                             localID: UUID) -> [CollabItemChange] {
        switch section {
        case .plot:
            return []

        case .beats:
            var result: [CollabItemChange] = []
            let allKeys = Set(local.entries.keys).union(remote.template.entries.keys)
            for key in allKeys.sorted() {
                let oldText = local.entries[key] ?? ""
                let newText = remote.template.entries[key] ?? ""
                guard oldText != newText else { continue }
                let kind: CollabItemChange.CollabChangeKind =
                    oldText.isEmpty ? .added : (newText.isEmpty ? .removed : .modified)
                // Use the beat's real title (from the wizard's beat library)
                // as the label — the raw key ("themeStated") was shown
                // before and read as a wrong location.
                let label = localBeatTitle(key, local: local) ?? key
                result.append(CollabItemChange(
                    section: .beats, itemKey: key, itemLabel: label,
                    oldText: oldText, newText: newText, kind: kind))
            }
            return result

        case .scenes:
            var result: [CollabItemChange] = []
            let localScenes = local.scenes
            let remoteScenes = remote.template.scenes
            let localIDs = Set(localScenes.map(\.id))
            let remoteIDs = Set(remoteScenes.map(\.id))
            for scene in remoteScenes {
                let oldScene = localScenes.first { $0.id == scene.id }
                let oldText = sceneText(oldScene)
                let newText = sceneText(scene)
                guard oldText != newText else { continue }
                let kind: CollabItemChange.CollabChangeKind =
                    oldScene == nil ? .added : (newText.isEmpty ? .removed : .modified)
                result.append(CollabItemChange(
                    section: .scenes, itemKey: scene.id.uuidString,
                    itemLabel: scene.title.isEmpty ? "Scene" : scene.title,
                    oldText: oldText, newText: newText, kind: kind))
            }
            for scene in localScenes where !remoteIDs.contains(scene.id) {
                result.append(CollabItemChange(
                    section: .scenes, itemKey: scene.id.uuidString,
                    itemLabel: scene.title.isEmpty ? "Scene" : scene.title,
                    oldText: sceneText(scene), newText: "", kind: .removed))
            }
            return result

        case .characters, .locations:
            let kind: StoryEntity.Kind = section == .characters ? .character : .location
            let localEntities = library.entities.filter {
                $0.projectID == localID && $0.kind == kind
            }
            let remoteEntities = remote.entities.filter { $0.kind == kind }
            var result: [CollabItemChange] = []
            let localNames = Set(localEntities.map { $0.name.lowercased() })
            let remoteNames = Set(remoteEntities.map { $0.name.lowercased() })
            for e in remoteEntities {
                let key = e.name.lowercased()
                let l = localEntities.first { $0.name.lowercased() == key }
                let oldText = l.map(entityText) ?? ""
                let newText = entityText(e)
                guard oldText != newText else { continue }
                let changeKind: CollabItemChange.CollabChangeKind =
                    l == nil ? .added : (newText.isEmpty ? .removed : .modified)
                result.append(CollabItemChange(
                    section: section, itemKey: key, itemLabel: e.name,
                    oldText: oldText, newText: newText, kind: changeKind))
            }
            for e in localEntities where !remoteNames.contains(e.name.lowercased()) {
                result.append(CollabItemChange(
                    section: section, itemKey: e.name.lowercased(),
                    itemLabel: e.name, oldText: entityText(e), newText: "", kind: .removed))
            }
            return result
        }
    }

    /// Resolves a beat key to its display title via the wizard's beat
    /// library. Returns nil when the structure/medium can't resolve beats.
    private func localBeatTitle(_ key: String, local: SavedTemplate) -> String? {
        guard let wizard, let structure = local.structure, let medium = local.medium else { return nil }
        return BeatLibrary.beats(for: structure, medium: medium)
            .first(where: { $0.key == key })?.title
    }

    private func sceneText(_ scene: SceneOutlineScene?) -> String {
        guard let scene else { return "" }
        var parts: [String] = []
        if !scene.title.isEmpty { parts.append(scene.title) }
        if !scene.summary.isEmpty { parts.append(scene.summary) }
        return parts.joined(separator: "\n")
    }

    private func entityText(_ entity: StoryEntity) -> String {
        entity.notes
    }

    // MARK: - Accept / decline ONE item

    /// Accepts ONE item's change: merges just that scene/beat/entity into
    /// the local project, reloads the wizard, and auto-pushes.
    func acceptItem(_ change: CollabItemChange, remote: CollabRemotePayload) {
        guard let library, let localID = library.selectedTemplateID,
              let remoteID = remoteID(for: localID) else { return }

        switch change.section {
        case .scenes:
            guard let remoteScene = remote.template.scenes.first(where: {
                $0.id.uuidString == change.itemKey
            }) else { return }
            var current = library.template(withID: localID)
            guard current != nil else { return }
            if let index = current!.scenes.firstIndex(where: { $0.id == remoteScene.id }) {
                current!.scenes[index] = remoteScene
            } else if !remoteIDsContain(localScenes: current!.scenes, id: remoteScene.id) {
                current!.scenes.append(remoteScene)
            }
            current!.scenes.sort { $0.beatSceneNumber < $1.beatSceneNumber }
            library.replaceTemplate(current!)

        case .beats:
            var current = library.template(withID: localID)
            guard current != nil else { return }
            if change.newText.isEmpty {
                current!.entries[change.itemKey] = nil
            } else {
                current!.entries[change.itemKey] = change.newText
            }
            library.replaceTemplate(current!)

        case .characters, .locations:
            let kind: StoryEntity.Kind = change.section == .characters ? .character : .location
            var kept = library.entities.filter {
                !($0.projectID == localID && $0.kind == kind
                  && $0.name.lowercased() == change.itemKey)
            }
            if let remoteEntity = remote.entities.first(where: {
                $0.kind == kind && $0.name.lowercased() == change.itemKey
            }) {
                var e = remoteEntity
                e.projectID = localID
                kept.append(e)
            }
            library.entities = kept
            library.persistLibrary()

        case .plot:
            break
        }

        // Archive the decision in the item's history (NOTES icon).
        recordItemHistory(change, decision: "agree",
                          changedBy: "Collaborator",
                          decidedBy: account?.user?.name ?? "You",
                          remoteID: remoteID)

        // Reload the open wizard so the change is visible.
        if let wizard, let updated = library.template(withID: localID) {
            library.open(updated, into: wizard)
        }

        // Auto-push the merged state.
        Task {
            if let updated = library.template(withID: localID) {
                _ = try? await push(updated)
            }
        }

        // Clear the notification when nothing is pending anymore.
        if let updated = library.template(withID: localID),
           remainingPendingSections(for: remoteID, local: updated, remote: remote).isEmpty {
            clearPendingNotification(remoteID)
        }
    }

    private func remoteIDsContain(localScenes: [SceneOutlineScene], id: UUID) -> Bool {
        localScenes.contains { $0.id == id }
    }

    /// Declines ONE item's change: pushes the LOCAL version of that item
    /// back up so the remote matches "keep mine", and records the decline
    /// so the originator sees it (Force / Remove).
    ///
    /// The declined item is also removed from the LOCAL pending set
    /// immediately — otherwise the card keeps showing the collaborator's
    /// version until the next poll, which looked like "the decline did
    /// nothing".
    func declineItem(_ change: CollabItemChange, remote: CollabRemotePayload) {
        guard let library, let localID = library.selectedTemplateID,
              let remoteID = remoteID(for: localID),
              let local = library.template(withID: localID) else { return }

        // Record the decline for the originator's review UI.
        recordDecline(projectID: remoteID, change: change)

        // Archive the decision in the item's history (NOTES icon).
        recordItemHistory(change, decision: "disagree",
                          changedBy: "Collaborator",
                          decidedBy: account?.user?.name ?? "You",
                          remoteID: remoteID)

        // Drop the declined item from the pending remote payload so the
        // card's badge + Accept/Decline strip disappear right away.
        var updatedRemote = remote
        switch change.section {
        case .scenes:
            updatedRemote.template.scenes.removeAll { $0.id.uuidString == change.itemKey }
        case .beats:
            updatedRemote.template.entries[change.itemKey] = local.entries[change.itemKey]
        case .characters, .locations:
            let kind: StoryEntity.Kind = change.section == .characters ? .character : .location
            updatedRemote.entities.removeAll {
                $0.kind == kind && $0.name.lowercased() == change.itemKey
            }
        case .plot:
            break
        }
        applyDeclinedItemToPending(remote: updatedRemote, remoteID: remoteID)

        // Push the local copy back so the remote matches "keep mine".
        Task {
            _ = try? await push(local)
            if let updated = library.template(withID: localID),
               remainingPendingSections(for: remoteID, local: updated, remote: remote).isEmpty {
                clearPendingNotification(remoteID)
            }
        }
    }

    /// Re-encodes the (item-removed) remote payload back into
    /// `pendingRemoteContent` so the diff recomputes without the declined
    /// item — the card's badge and review strip vanish immediately.
    private func applyDeclinedItemToPending(remote: CollabRemotePayload, remoteID: Int) {
        guard let encoder = try? JSONEncoder().encode(remote) else { return }
        // Rebuild the AnyJSON payload from the encoded data.
        guard let obj = (try? JSONSerialization.jsonObject(with: encoder)) as? [String: Any],
              let data = try? JSONSerialization.data(withJSONObject: obj),
              let payload = try? JSONDecoder().decode([String: AnyJSON].self, from: data) else { return }
        if var project = pendingRemoteContent[remoteID] {
            project.payload = payload
            pendingRemoteContent[remoteID] = project
        }
    }

    // MARK: - Diff

    /// Computes the diff for one section between the local project and the
    /// pending remote payload. Returns nil when the section is unchanged.
    func diff(for section: CollabSection, remote: CollabRemotePayload) -> CollabSectionDiff? {
        guard let library, let localID = library.selectedTemplateID,
              let local = library.template(withID: localID) else { return nil }

        switch section {
        case .plot:
            guard local.plot != remote.template.plot else { return nil }
            return CollabSectionDiff(rows: [
                CollabDiffRowModel(oldText: local.plot, newText: remote.template.plot)
            ])

        case .beats:
            var rows: [CollabDiffRowModel] = []
            let allKeys = Set(local.entries.keys).union(remote.template.entries.keys)
            for key in allKeys.sorted() {
                let oldText = local.entries[key] ?? ""
                let newText = remote.template.entries[key] ?? ""
                if oldText != newText {
                    rows.append(CollabDiffRowModel(oldText: oldText, newText: newText))
                }
            }
            return rows.isEmpty ? nil : CollabSectionDiff(rows: rows)

        case .scenes:
            var rows: [CollabDiffRowModel] = []
            let localScenes = local.scenes
            let remoteScenes = remote.template.scenes
            let count = max(localScenes.count, remoteScenes.count)
            for i in 0..<count {
                let oldScene = i < localScenes.count ? localScenes[i] : nil
                let newScene = i < remoteScenes.count ? remoteScenes[i] : nil
                if oldScene?.summary != newScene?.summary
                    || oldScene?.title != newScene?.title {
                    let oldText = oldScene.map { "\($0.title)\n\($0.summary)" } ?? "(removed)"
                    let newText = newScene.map { "\($0.title)\n\($0.summary)" } ?? "(added)"
                    if oldText != newText {
                        rows.append(CollabDiffRowModel(oldText: oldText, newText: newText))
                    }
                }
            }
            return rows.isEmpty ? nil : CollabSectionDiff(rows: rows)

        case .characters, .locations:
            let kind: StoryEntity.Kind = section == .characters ? .character : .location
            let localEntities = library.entities.filter {
                $0.projectID == localID && $0.kind == kind
            }
            let remoteEntities = remote.entities.filter { $0.kind == kind }
            var rows: [CollabDiffRowModel] = []
            let localNames = Set(localEntities.map { $0.name.lowercased() })
            let remoteNames = Set(remoteEntities.map { $0.name.lowercased() })
            for name in remoteNames.subtracting(localNames) {
                let e = remoteEntities.first { $0.name.lowercased() == name }
                rows.append(CollabDiffRowModel(oldText: "", newText: e?.name ?? ""))
            }
            for name in localNames.subtracting(remoteNames) {
                let e = localEntities.first { $0.name.lowercased() == name }
                rows.append(CollabDiffRowModel(oldText: e?.name ?? "", newText: ""))
            }
            for e in remoteEntities {
                if let l = localEntities.first(where: { $0.name.lowercased() == e.name.lowercased() }),
                   l.notes != e.notes {
                    rows.append(CollabDiffRowModel(oldText: l.notes, newText: e.notes))
                }
            }
            return rows.isEmpty ? nil : CollabSectionDiff(rows: rows)
        }
    }

    // MARK: - Accept / reject one section

    /// Accepts ONE section from the pending remote payload: merges it into
    /// the local project, reloads the wizard, and auto-pushes. Other
    /// sections keep their pending state.
    func acceptSection(_ section: CollabSection, remote: CollabRemotePayload) {
        guard let library, let localID = library.selectedTemplateID,
              let remoteID = remoteID(for: localID) else { return }

        var merged = remote.template
        // SavedTemplate.id is a `let` — re-key via a fresh copy when needed.
        if merged.id != localID {
            merged = SavedTemplate(
                id: localID,
                projectTitle: merged.projectTitle,
                logline: merged.logline,
                plot: merged.plot,
                structure: merged.structure,
                medium: merged.medium,
                runtime: merged.runtime,
                selectedGenres: merged.selectedGenres,
                entries: merged.entries,
                scenes: merged.scenes,
                createdAt: merged.createdAt,
                updatedAt: merged.updatedAt)
        }

        switch section {
        case .plot:
            merged.plot = remote.template.plot
            merged.logline = remote.template.logline
            merged.projectTitle = remote.template.projectTitle
        case .beats:
            merged.entries = remote.template.entries
        case .scenes:
            merged.scenes = remote.template.scenes
        case .characters, .locations:
            let kind: StoryEntity.Kind = section == .characters ? .character : .location
            var kept = library.entities.filter {
                !($0.projectID == localID && $0.kind == kind)
            }
            kept.append(contentsOf: remote.entities.filter { $0.kind == kind }
                .map { var e = $0; e.projectID = localID; return e })
            library.entities = kept
            library.persistLibrary()
        }

        // Merge into the stored template.
        var current = library.template(withID: localID) ?? merged
        switch section {
        case .plot:
            current.plot = merged.plot
            current.logline = merged.logline
            current.projectTitle = merged.projectTitle
        case .beats:
            current.entries = merged.entries
        case .scenes:
            current.scenes = merged.scenes
        case .characters, .locations:
            break // entities already merged above
        }
        library.replaceTemplate(current)

        // Reload the open wizard so the change is visible.
        if let wizard {
            library.open(library.template(withID: localID) ?? current, into: wizard)
        }

        // Auto-push the merged state.
        Task {
            if let updated = library.template(withID: localID) {
                _ = try? await push(updated)
            }
        }

        // If no sections remain pending, clear the notification.
        if remainingPendingSections(for: remoteID, local: library.template(withID: localID), remote: remote).isEmpty {
            clearPendingNotification(remoteID)
        }
    }

    /// Rejects ONE section: marks it seen by merging the LOCAL version over
    /// the remote copy conceptually — simplest correct behavior is to push
    /// the local section back up so the remote matches, then re-check.
    func rejectSection(_ section: CollabSection, remote: CollabRemotePayload) {
        guard let library, let localID = library.selectedTemplateID,
              let remoteID = remoteID(for: localID),
              let local = library.template(withID: localID) else { return }

        // Push the local copy back so the remote matches "keep mine".
        Task {
            _ = try? await push(local)
            if remainingPendingSections(for: remoteID, local: local, remote: remote).isEmpty {
                clearPendingNotification(remoteID)
            }
        }
    }

    /// Which sections still differ after the last accept/reject.
    private func remainingPendingSections(for remoteID: Int,
                                          local: SavedTemplate?,
                                          remote: CollabRemotePayload) -> [CollabSection] {
        guard let local else { return [] }
        return CollabSection.allCases.filter { section in
            diff(for: section, remote: remote) != nil
        }
    }
}

extension ProjectSyncStore {
    /// Clears the pending notification for a remote project.
    func clearPendingNotification(_ remoteID: Int) {
        projectsNeedingPull.remove(remoteID)
        pendingRemoteContent[remoteID] = nil
    }

    // MARK: - Declines (sent back to the originator)

    /// One declined change, stored per project in UserDefaults and pushed
    /// to the server inside the payload so the ORIGINATOR sees it and can
    /// Force (re-apply) or Remove (drop) it.
    struct DeclinedChange: Codable, Identifiable {
        var id: String { "\(section):\(itemKey)" }
        var section: String
        var itemKey: String
        var itemLabel: String
        var oldText: String
        var newText: String
        /// The collaborator who declined (filled from the account).
        var declinedBy: String
        var declinedAt: Date
        /// True once the originator forced or removed it.
        var resolved: Bool
        /// "force" or "remove" once resolved.
        var resolution: String?
    }

    private func declinesKey(_ remoteID: Int) -> String { "sync.declines.\(remoteID)" }

    var declineDecoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    var declineEncoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }

    /// Records a declined change locally (UserDefaults) so the originator
    /// can see it after their next poll.
    func recordDecline(projectID remoteID: Int, change: CollabItemChange) {
        var declines = loadDeclines(remoteID: remoteID)
        let entry = DeclinedChange(
            section: change.section.rawValue,
            itemKey: change.itemKey,
            itemLabel: change.itemLabel,
            oldText: change.oldText,
            newText: change.newText,
            declinedBy: account?.user?.name ?? "Collaborator",
            declinedAt: .now,
            resolved: false,
            resolution: nil)
        if let index = declines.firstIndex(where: { $0.id == entry.id }) {
            declines[index] = entry
        } else {
            declines.append(entry)
        }
        saveDeclines(declines, remoteID: remoteID)
    }

    func loadDeclines(remoteID: Int) -> [DeclinedChange] {
        guard let data = defaults.data(forKey: declinesKey(remoteID)),
              let decoded = try? declineDecoder.decode([DeclinedChange].self, from: data) else {
            return []
        }
        return decoded
    }

    private func saveDeclines(_ declines: [DeclinedChange], remoteID: Int) {
        if let data = try? declineEncoder.encode(declines) {
            defaults.set(data, forKey: declinesKey(remoteID))
        }
    }

    /// Unresolved declines for a project (the originator's action list).
    func pendingDeclines(remoteID: Int) -> [DeclinedChange] {
        loadDeclines(remoteID: remoteID).filter { !$0.resolved }
    }

    /// Merges declines that arrived from the SERVER payload (someone else
    /// declined MY edit) into the local store, keyed by remote id. Called
    /// from `checkForRemoteChanges` after fetching full remote content.
    ///
    /// The SERVER is authoritative: the payload's declines REPLACE the
    /// local copy. Append-only merging meant a cleared/reset decline list
    /// never went away on the other computer. An empty server array
    /// clears the local declines.
    func mergeServerDeclines(remoteID: Int, payload: [String: AnyJSON]?) {
        guard let declinesJSON = payload?["declines"]?.arrayValue else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(declinesJSON) else { return }
        var incoming: [DeclinedChange] = []
        if let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            for dict in arr {
                if let d = try? JSONDecoder().decode(DeclinedChange.self, from: JSONSerialization.data(withJSONObject: dict)) {
                    incoming.append(d)
                }
            }
        }
        // Server replaces local — empty array clears.
        saveDeclines(incoming, remoteID: remoteID)
    }

    /// The originator FORCES a declined change: re-applies the collaborator's
    /// version of the item locally and auto-pushes.
    func forceDeclinedChange(_ decline: DeclinedChange, remoteID: Int, remote: CollabRemotePayload) {
        guard let library, let localID = library.selectedTemplateID,
              let local = library.template(withID: localID) else { return }
        var current = local

        switch decline.section {
        case CollabSection.scenes.rawValue:
            if let remoteScene = remote.template.scenes.first(where: {
                $0.id.uuidString == decline.itemKey
            }) {
                if let index = current.scenes.firstIndex(where: { $0.id == remoteScene.id }) {
                    current.scenes[index] = remoteScene
                } else {
                    current.scenes.append(remoteScene)
                }
            }
        case CollabSection.beats.rawValue:
            current.entries[decline.itemKey] = decline.newText
        case CollabSection.characters.rawValue, CollabSection.locations.rawValue:
            let kind: StoryEntity.Kind =
                decline.section == CollabSection.characters.rawValue ? .character : .location
            var kept = library.entities.filter {
                !($0.projectID == localID && $0.kind == kind
                  && $0.name.lowercased() == decline.itemKey)
            }
            if let remoteEntity = remote.entities.first(where: {
                $0.kind == kind && $0.name.lowercased() == decline.itemKey
            }) {
                var e = remoteEntity
                e.projectID = localID
                kept.append(e)
            }
            library.entities = kept
            library.persistLibrary()
        default:
            break
        }

        library.replaceTemplate(current)
        if let wizard { library.open(current, into: wizard) }
        markDeclineResolved(decline, remoteID: remoteID, resolution: "force")
        Task { _ = try? await push(current) }
    }

    /// The originator REMOVES a declined change: keeps the local version
    /// (already pushed by the decline) and drops the decline entry.
    func removeDeclinedChange(_ decline: DeclinedChange, remoteID: Int) {
        markDeclineResolved(decline, remoteID: remoteID, resolution: "remove")
    }

    private func markDeclineResolved(_ decline: DeclinedChange, remoteID: Int, resolution: String) {
        var declines = loadDeclines(remoteID: remoteID)
        if let index = declines.firstIndex(where: { $0.id == decline.id }) {
            declines[index].resolved = true
            declines[index].resolution = resolution
            saveDeclines(declines, remoteID: remoteID)
        }
    }
}

// MARK: - Per-item decision history (the NOTES archive)

extension ProjectSyncStore {
    /// One resolved decision on an item — the permanent history entry
    /// shown behind the NOTES icon on each card.
    struct ItemHistoryEntry: Codable, Identifiable {
        var id: String { "\(section):\(itemKey):\(decidedAt.timeIntervalSince1970)" }
        var section: String
        var itemKey: String
        var itemLabel: String
        var oldText: String
        var newText: String
        /// "agree" or "disagree" — the decision that was made.
        var decision: String
        /// Who made the original change.
        var changedBy: String
        /// Who decided (agree/disagree).
        var decidedBy: String
        var decidedAt: Date
    }

    private func historyKey(_ remoteID: Int) -> String { "sync.history.\(remoteID)" }

    /// Appends a resolved decision to the item's history archive.
    func recordItemHistory(_ change: CollabItemChange, decision: String,
                           changedBy: String, decidedBy: String, remoteID: Int) {
        var history = loadItemHistory(remoteID: remoteID)
        let entry = ItemHistoryEntry(
            section: change.section.rawValue,
            itemKey: change.itemKey,
            itemLabel: change.itemLabel,
            oldText: change.oldText,
            newText: change.newText,
            decision: decision,
            changedBy: changedBy,
            decidedBy: decidedBy,
            decidedAt: .now)
        history.insert(entry, at: 0)
        if let data = try? declineEncoder.encode(history) {
            defaults.set(data, forKey: historyKey(remoteID))
        }
    }

    func loadItemHistory(remoteID: Int) -> [ItemHistoryEntry] {
        guard let data = defaults.data(forKey: historyKey(remoteID)),
              let decoded = try? declineDecoder.decode([ItemHistoryEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    /// History entries for ONE item (scene UUID / beat key / entity name).
    func itemHistory(forItem key: String, remoteID: Int) -> [ItemHistoryEntry] {
        loadItemHistory(remoteID: remoteID).filter { $0.itemKey == key }
    }

    /// Wipes ALL accumulated collaboration state for a project: pending
    /// declines, the item history archive, and the last-seen hash (so the
    /// next poll re-anchors). Used by the Change History "Reset" button
    /// for a true start-over.
    func wipeCollabState(remoteID: Int) {
        defaults.removeObject(forKey: declinesKey(remoteID))
        defaults.removeObject(forKey: "sync.history.\(remoteID)")
        defaults.removeObject(forKey: lastSeenHashKey(remoteID))
        projectsNeedingPull.remove(remoteID)
        pendingRemoteContent[remoteID] = nil
    }

    /// Re-anchors the last-seen hash to the CURRENT local content after a
    /// Reset/Clear, so the next poll doesn't re-flag the just-pushed
    /// content as a collaborator change (which lit the bell back up).
    func reanchorLastSeenHash(localID: UUID) {
        guard let library, let template = library.template(withID: localID),
              let remoteID = remoteID(for: localID) else { return }
        recordLastSeenHash(localContentHash(template), remoteID: remoteID)
    }

    /// Pushes the CURRENT local content up as the new authoritative copy
    /// and re-anchors the last-seen hash, so the OTHER user's next poll
    /// sees the reset content instead of the stale pre-reset payload.
    /// Used by the Change History "Reset" button — without this, user B
    /// kept seeing all the previous changes in the bell/diff view because
    /// the server still held user A's pre-reset content.
    func pushResetState(localID: UUID) async {
        guard let library, let template = library.template(withID: localID) else { return }
        _ = try? await push(template)
    }

    /// Whether an item has ANY history (drives the NOTES icon).
    func hasItemHistory(forItem key: String, remoteID: Int) -> Bool {
        !itemHistory(forItem: key, remoteID: remoteID).isEmpty
    }

    /// Merges history entries that arrived from the SERVER payload so both
    /// users keep the same archive. The SERVER is authoritative: the
    /// payload's itemHistory REPLACES the local copy (append-only merging
    /// meant cleared history never went away — "it never leaves user B's
    /// computer"). An empty server array clears the local archive.
    func mergeServerItemHistory(remoteID: Int, payload: [String: AnyJSON]?) {
        guard let historyJSON = payload?["itemHistory"]?.arrayValue else { return }
        guard let data = try? declineEncoder.encode(historyJSON),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        var merged: [ItemHistoryEntry] = []
        let existingIDs = Set<String>()
        for dict in arr {
            if let entry = try? JSONDecoder().decode(ItemHistoryEntry.self,
                                                      from: JSONSerialization.data(withJSONObject: dict)),
               !existingIDs.contains(entry.id) {
                merged.append(entry)
            }
        }
        merged.sort { $0.decidedAt > $1.decidedAt }
        if let data = try? declineEncoder.encode(merged) {
            defaults.set(data, forKey: historyKey(remoteID))
        }
    }
}
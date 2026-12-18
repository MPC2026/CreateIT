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
}
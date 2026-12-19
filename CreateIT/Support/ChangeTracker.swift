import Foundation
import SwiftUI

/// Who made a recorded change.
enum ChangeSource: String, Codable {
    /// The local user edited and saved.
    case local
    /// A collaborator's live update was pulled in.
    case collaborator
}

/// One recorded change to a project. `kind` describes what happened so the
/// UI can show the right icon and the user can decide what to do with it.
struct ChangeRecord: Identifiable, Codable, Equatable {
    enum Kind: String, Codable {
        /// The project was saved with content that differs from the last
        /// recorded change (local edits, or a collaborator's live update).
        case updated
        /// A brand-new project was created.
        case created
    }

    let id: UUID
    var projectID: UUID
    var projectTitle: String
    var kind: Kind
    var source: ChangeSource
    var date: Date
    /// Short human-readable summary of what changed, e.g.
    /// "Plot updated · 3 beats edited".
    var summary: String
    /// Full snapshot of the project at this moment — used to roll back.
    var snapshot: SavedTemplate

    init(id: UUID = UUID(), projectID: UUID, projectTitle: String, kind: Kind,
         source: ChangeSource = .local, date: Date = .now, summary: String,
         snapshot: SavedTemplate) {
        self.id = id
        self.projectID = projectID
        self.projectTitle = projectTitle
        self.kind = kind
        self.source = source
        self.date = date
        self.summary = summary
        self.snapshot = snapshot
    }
}

/// Tracks every change made to saved projects — your own edits AND live
/// updates from collaborators — against the last recorded baseline.
///
/// - Each project keeps a "baseline" snapshot (the state it was last
///   recorded/locked at).
/// - When a save produces content that differs from the baseline, a
///   `ChangeRecord` is appended and the change shows up as a badge.
/// - "Lock In" records the current state as the new baseline and clears the
///   saved change list (SAFE — the change history is what gets cleared,
///   never the project content).
/// - "Clear" empties the change list without touching the baseline.
/// - "Revert" restores any recorded snapshot back into the project.
@MainActor
final class ChangeTracker: ObservableObject {
    @Published private(set) var changes: [ChangeRecord] = []

    /// Baselines: project id → snapshot at the last lock-in (or first
    /// recording). Projects missing a baseline get one on first save.
    private(set) var baselines: [UUID: SavedTemplate] = [:]

    private let defaults = UserDefaults.standard
    private let changesKey = "changeTracker.changes"
    private let baselinesKey = "changeTracker.baselines"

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

    init() {
        load()
    }

    // MARK: - Queries

    /// Number of pending (un-locked-in) changes for a project.
    func pendingCount(for projectID: UUID) -> Int {
        changes.filter { $0.projectID == projectID }.count
    }

    /// Total pending changes across all projects.
    var totalPending: Int { changes.count }

    /// Changes for one project, newest first.
    func changes(for projectID: UUID) -> [ChangeRecord] {
        changes.filter { $0.projectID == projectID }
    }

    // MARK: - Recording

    /// Records a change for a project when its content differs from the
    /// baseline. Called on every save. Returns true when a new change was
    /// recorded.
    ///
    /// - `isNew`: the project was just created.
    /// - `source`: who made the change — the local user or a collaborator
    ///   whose live update was pulled in.
    @discardableResult
    func recordChange(for template: SavedTemplate, isNew: Bool = false,
                      source: ChangeSource = .local) -> Bool {
        let baseline = baselines[template.id]

        if isNew || baseline == nil {
            // First time we see this project: record it as created and
            // make it the baseline.
            baselines[template.id] = template
            let record = ChangeRecord(
                projectID: template.id,
                projectTitle: template.displayTitle,
                kind: .created,
                source: source,
                summary: "Project created",
                snapshot: template)
            changes.insert(record, at: 0)
            persist()
            return true
        }

        guard let baseline else { return false }

        let summary = diffSummary(from: baseline, to: template)
        guard !summary.isEmpty else { return false }

        let record = ChangeRecord(
            projectID: template.id,
            projectTitle: template.displayTitle,
            kind: .updated,
            source: source,
            summary: summary,
            snapshot: template)
        changes.insert(record, at: 0)
        baselines[template.id] = template
        persist()
        return true
    }

    /// Compares two snapshots and returns a short summary of what differs.
    private func diffSummary(from old: SavedTemplate, to new: SavedTemplate) -> String {
        var parts: [String] = []

        if old.projectTitle != new.projectTitle {
            parts.append("Title changed")
        }
        if old.logline != new.logline {
            parts.append("Logline updated")
        }
        if old.plot != new.plot {
            parts.append("Plot updated")
        }
        if old.structure != new.structure {
            parts.append("Structure changed")
        }
        if old.medium != new.medium {
            parts.append("Format changed")
        }
        if old.runtime != new.runtime {
            parts.append("Runtime changed")
        }
        if old.selectedGenres != new.selectedGenres {
            parts.append("Genres changed")
        }

        let oldBeats = old.entries.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let newBeats = new.entries.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if oldBeats != newBeats {
            let added = newBeats.keys.filter { oldBeats[$0] == nil }.count
            let removed = oldBeats.keys.filter { newBeats[$0] == nil }.count
            let edited = newBeats.filter { key, value in
                guard let oldValue = oldBeats[key] else { return false }
                return oldValue != value
            }.count
            var beatParts: [String] = []
            if added > 0 { beatParts.append("\(added) added") }
            if edited > 0 { beatParts.append("\(edited) edited") }
            if removed > 0 { beatParts.append("\(removed) removed") }
            parts.append("Beats: \(beatParts.joined(separator: ", "))")
        }

        let oldScenes = new.scenes.count
        let baseScenes = old.scenes.count
        if oldScenes != baseScenes {
            let delta = oldScenes - baseScenes
            parts.append(delta > 0 ? "\(delta) scene(s) added" : "\(-delta) scene(s) removed")
        } else if old.scenes != new.scenes {
            parts.append("Scene details updated")
        }

        return parts.joined(separator: " · ")
    }

    // MARK: - User actions

    /// Locks the current state in as the new baseline and clears the saved
    /// change list. SAFE: only the change history is cleared — project
    /// content is untouched.
    func lockInAll() {
        for record in changes {
            baselines[record.projectID] = record.snapshot
        }
        changes.removeAll()
        persist()
    }

    /// Locks one project's latest recorded state in as its baseline and
    /// removes that project's change records.
    func lockIn(projectID: UUID) {
        if let latest = changes.first(where: { $0.projectID == projectID }) {
            baselines[projectID] = latest.snapshot
        }
        changes.removeAll { $0.projectID == projectID }
        persist()
    }

    /// Re-anchors a project's baseline to the given snapshot WITHOUT
    /// recording a change. Used by the Reset flow so the next save diffs
    /// against the post-reset content instead of the old pre-reset state
    /// (which made "all the previous changes come back").
    func reanchorBaseline(_ projectID: UUID, to template: SavedTemplate) {
        baselines[projectID] = template
        persist()
    }

    /// Clears the saved change list WITHOUT changing baselines. The next
    /// save that differs from the baseline will record a new change.
    func clearChanges() {
        changes.removeAll()
        persist()
    }

    /// Clears the change list for one project only.
    func clearChanges(projectID: UUID) {
        changes.removeAll { $0.projectID == projectID }
        persist()
    }

    /// Reverts a project to a recorded snapshot. Returns the snapshot so
    /// the caller can load it into the wizard.
    func revert(to record: ChangeRecord) -> SavedTemplate {
        record.snapshot
    }

    /// Records a change attributed to a collaborator's live update. Used
    /// when a project is pulled from the API and differs from the baseline.
    @discardableResult
    func recordCollaboratorUpdate(for template: SavedTemplate) -> Bool {
        recordChange(for: template, source: .collaborator)
    }

    /// Drops baselines for projects that no longer exist.
    func pruneMissing(projectIDs: Set<UUID>) {
        let staleBaselines = baselines.keys.filter { !projectIDs.contains($0) }
        guard !staleBaselines.isEmpty else { return }
        for id in staleBaselines { baselines.removeValue(forKey: id) }
        let staleChanges = changes.filter { !projectIDs.contains($0.projectID) }
        if !staleChanges.isEmpty {
            changes.removeAll { !projectIDs.contains($0.projectID) }
        }
        persist()
    }

    // MARK: - Persistence

    private func persist() {
        if let data = try? encoder.encode(changes) {
            defaults.set(data, forKey: changesKey)
        }
        if let data = try? encoder.encode(baselines) {
            defaults.set(data, forKey: baselinesKey)
        }
    }

    private func load() {
        if let data = defaults.data(forKey: changesKey),
           let decoded = try? decoder.decode([ChangeRecord].self, from: data) {
            changes = decoded
        }
        if let data = defaults.data(forKey: baselinesKey),
           let decoded = try? decoder.decode([UUID: SavedTemplate].self, from: data) {
            baselines = decoded
        }
    }
}
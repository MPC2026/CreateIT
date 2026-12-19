import Foundation

/// A note user B attaches to an item (plot, beat, scene, character,
/// location) instead of editing it directly. User A sees the note, opens
/// it, and makes the change themselves if they choose.
///
/// Notes live ONLINE: they ride in the project payload under the `notes`
/// key, so both users always share the same list. No local-only state.
struct CollabNote: Codable, Identifiable, Equatable {
    var id: UUID
    /// Which page/section the note is attached to.
    var section: String
    /// Stable item key: scene UUID, beat key, entity name (lowercased),
    /// or "plot" for the plot page.
    var itemKey: String
    /// Display label for the item (e.g. "Scene 3", "Theme Stated").
    var itemLabel: String
    /// The note text from user B.
    var text: String
    /// Who wrote the note.
    var author: String
    var createdAt: Date
    /// Open = awaiting user A's attention; Closed = resolved/archived.
    var isClosed: Bool
    var closedAt: Date?

    init(id: UUID = UUID(),
         section: String,
         itemKey: String,
         itemLabel: String,
         text: String,
         author: String,
         createdAt: Date = .now,
         isClosed: Bool = false,
         closedAt: Date? = nil) {
        self.id = id
        self.section = section
        self.itemKey = itemKey
        self.itemLabel = itemLabel
        self.text = text
        self.author = author
        self.createdAt = createdAt
        self.isClosed = isClosed
        self.closedAt = closedAt
    }
}

extension ProjectSyncStore {
    private func notesKey(_ remoteID: Int) -> String { "sync.notes.\(remoteID)" }

    /// All notes for a project (local mirror of the server list).
    func loadNotes(remoteID: Int) -> [CollabNote] {
        guard let data = defaults.data(forKey: notesKey(remoteID)),
              let decoded = try? declineDecoder.decode([CollabNote].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveNotes(_ notes: [CollabNote], remoteID: Int) {
        if let data = try? declineEncoder.encode(notes) {
            defaults.set(data, forKey: notesKey(remoteID))
        }
    }

    /// The remote id for the currently open project.
    var openProjectRemoteID: Int? {
        guard let library, let localID = library.selectedTemplateID else { return nil }
        return remoteID(for: localID)
    }

    /// Open notes for the currently open project, newest first.
    var openNotesForOpenProject: [CollabNote] {
        guard let remoteID = openProjectRemoteID else { return [] }
        return loadNotes(remoteID: remoteID)
            .filter { !$0.isClosed }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Closed notes for the currently open project, newest first.
    var closedNotesForOpenProject: [CollabNote] {
        guard let remoteID = openProjectRemoteID else { return [] }
        return loadNotes(remoteID: remoteID)
            .filter { $0.isClosed }
            .sorted { ($0.closedAt ?? $0.createdAt) > ($1.closedAt ?? $1.createdAt) }
    }

    /// Open notes attached to ONE item (drives the note badge on cards).
    func openNotes(forItem key: String) -> [CollabNote] {
        openNotesForOpenProject.filter { $0.itemKey == key }
    }

    /// Whether an item has any open notes (drives the NOTES icon).
    func hasOpenNotes(forItem key: String) -> Bool {
        !openNotes(forItem: key).isEmpty
    }

    /// User B adds a note to an item. Saved locally AND shipped online on
    /// the next push (encodePayload embeds the notes array).
    func addNote(section: String, itemKey: String, itemLabel: String, text: String) {
        guard let remoteID = openProjectRemoteID else { return }
        var notes = loadNotes(remoteID: remoteID)
        notes.append(CollabNote(
            section: section,
            itemKey: itemKey,
            itemLabel: itemLabel,
            text: text.trimmingCharacters(in: .whitespacesAndNewlines),
            author: account?.user?.name ?? "Collaborator"))
        saveNotes(notes, remoteID: remoteID)
        // Push immediately so user A sees the note within one poll cycle.
        if let library, let localID = library.selectedTemplateID,
           let template = library.template(withID: localID) {
            Task { _ = try? await push(template) }
        }
    }

    /// User A closes (or re-opens) a note.
    func setNoteClosed(_ noteID: UUID, closed: Bool) {
        guard let remoteID = openProjectRemoteID else { return }
        var notes = loadNotes(remoteID: remoteID)
        guard let index = notes.firstIndex(where: { $0.id == noteID }) else { return }
        notes[index].isClosed = closed
        notes[index].closedAt = closed ? .now : nil
        saveNotes(notes, remoteID: remoteID)
        if let library, let localID = library.selectedTemplateID,
           let template = library.template(withID: localID) {
            Task { _ = try? await push(template) }
        }
    }

    /// Replaces the local notes with the SERVER's list (server is
    /// authoritative — same replace-not-append rule as declines/history).
    func mergeServerNotes(remoteID: Int, payload: [String: AnyJSON]?) {
        guard let notesJSON = payload?["notes"]?.arrayValue else { return }
        guard let data = try? declineEncoder.encode(notesJSON),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        var merged: [CollabNote] = []
        for dict in arr {
            if let note = try? JSONDecoder().decode(CollabNote.self,
                                                     from: JSONSerialization.data(withJSONObject: dict)) {
                merged.append(note)
            }
        }
        saveNotes(merged, remoteID: remoteID)
    }
}
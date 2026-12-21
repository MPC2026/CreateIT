import Foundation
import SwiftUI

/// Server-truth notes (Collaboration v3 — clean slate).
///
/// Notes live ONLY in MySQL. The app fetches them on open / Refresh and
/// posts additions/resolutions straight to the server. There is NO local
/// mirror, NO merging, NO hashing — the previous system's failure mode was
/// UserDefaults copies of collab state diverging from the server.
///
/// The "Notes" badge on an element is derived: unresolved notes whose
/// author is NOT the signed-in user (`isUnreadForMe` from the server).
@MainActor
final class ProjectNotesStore: ObservableObject {
    /// Notes for the currently open project (server snapshot).
    @Published private(set) var notes: [APIClient.APINote] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let client = APIClient.shared

    // Installed by the app (same pattern as ProjectSyncStore).
    weak var sync: ProjectSyncStore!
    weak var library: TemplateLibraryStore!
    weak var account: AccountStore!

    /// The remote id for the currently open project, if it's collaborated.
    private var openProjectRemoteID: Int? {
        sync?.openProjectRemoteID
    }

    // MARK: - Derived views

    /// Unresolved notes from OTHER users — drives the badges.
    var unreadNotes: [APIClient.APINote] {
        notes.filter { $0.isUnreadForMe }
    }

    /// Unread notes attached to ONE element (beat key, scene UUID, "plot").
    func unreadNotes(forElement key: String) -> [APIClient.APINote] {
        unreadNotes.filter { $0.elementKey == key }
    }

    /// Whether an element has unread notes (drives the note icon).
    func hasUnreadNotes(forElement key: String) -> Bool {
        !unreadNotes(forElement: key).isEmpty
    }

    /// All notes for one element, newest first (open + resolved).
    func notes(forElement key: String) -> [APIClient.APINote] {
        notes.filter { $0.elementKey == key }
    }

    // MARK: - Server operations

    /// Fetches the full note list for the open project. Called on project
    /// open and from the Refresh button.
    func refresh() async {
        guard let token = account?.token, let remoteID = openProjectRemoteID else {
            notes = []
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let list = try await client.notes(token: token, projectID: remoteID)
            notes = list.notes
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Posts a new note to the server, then refetches so both users and
    /// the badge stay consistent.
    func addNote(elementKey: String?, body: String) async {
        guard let token = account?.token, let remoteID = openProjectRemoteID else { return }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            _ = try await client.addNote(token: token, projectID: remoteID, elementKey: elementKey, body: trimmed)
            errorMessage = nil
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Marks a note resolved on the server (badge clears for everyone).
    func resolveNote(_ note: APIClient.APINote) async {
        guard let token = account?.token else { return }
        do {
            _ = try await client.resolveNote(token: token, noteID: note.id)
            errorMessage = nil
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Deletes one of MY OWN notes.
    func deleteNote(_ note: APIClient.APINote) async {
        guard let token = account?.token else { return }
        do {
            try await client.deleteNote(token: token, noteID: note.id)
            errorMessage = nil
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Clears the snapshot (sign-out / project close).
    func clear() {
        notes = []
        errorMessage = nil
    }
}
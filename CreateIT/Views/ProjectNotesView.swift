import SwiftUI

/// The Notes page (Collaboration v3 — server truth).
///
/// Shows every note on the open project, newest first. Unread notes
/// (written by the OTHER user, unresolved) are highlighted. Any
/// collaborator can add a note; the author (or anyone) can resolve one;
/// the author can delete their own. Everything goes straight to MySQL —
/// there is no local state to diverge.
struct ProjectNotesView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var notes: ProjectNotesStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss

    @State private var newNoteText = ""
    @State private var isSubmitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Divider()

            if let error = notes.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.orange)
            }

            if notes.isLoading && notes.notes.isEmpty {
                Spacer()
                ProgressView("Loading notes…")
                Spacer()
            } else if notes.notes.isEmpty {
                emptyState
            } else {
                noteList
            }

            Divider()

            composer
        }
        .padding(20)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 380, idealHeight: 460)
        .task { await notes.refresh() }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: "note.text")
                .font(.title3)
                .foregroundStyle(.tint)
            Text("Notes")
                .font(.title3.weight(.bold))
            if !notes.unreadNotes.isEmpty {
                Text("\(notes.unreadNotes.count) unread")
                    .font(.system(size: settings.scaled(11), weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                    .foregroundStyle(.orange)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: settings.scaled(26)))
                .foregroundStyle(.secondary)
            Text("No notes yet")
                .font(.system(size: settings.scaled(14), weight: .semibold))
            Text("Add a note below — your collaborator will see it the next time they open or refresh the project.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - List

    private var noteList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(notes.notes) { note in
                    noteRow(note)
                }
            }
        }
    }

    private func noteRow(_ note: APIClient.APINote) -> some View {
        let isMine = note.authorID == (account.user?.id ?? -1)
        let isUnread = note.isUnreadForMe
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(note.authorName ?? "Collaborator")
                    .font(.system(size: settings.scaled(11), weight: .semibold))
                    .foregroundStyle(isUnread ? .orange : .primary)
                if isMine {
                    Text("(you)")
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
                if let elementKey = note.elementKey, !elementKey.isEmpty {
                    Text("on \(elementKey)")
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if note.resolved {
                    Label("Resolved", systemImage: "checkmark.circle.fill")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.green)
                }
                if let createdAt = note.createdAt {
                    Text(formattedDate(createdAt))
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.tertiary)
                }
            }

            Text(note.body)
                .font(.system(size: settings.scaled(12)))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if !note.resolved {
                    Button {
                        Task { await notes.resolveNote(note) }
                    } label: {
                        Label("Resolve", systemImage: "checkmark.circle")
                            .font(.system(size: settings.scaled(11)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                if isMine {
                    Button(role: .destructive) {
                        Task { await notes.deleteNote(note) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                            .font(.system(size: settings.scaled(11)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isUnread ? Color.orange.opacity(0.07) : Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isUnread ? Color.orange.opacity(0.35) : Color.clear, lineWidth: 1))
    }

    // MARK: - Composer

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Add a note for your collaborator…", text: $newNoteText, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
            Button {
                submit()
            } label: {
                if isSubmitting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "paperplane.fill")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(newNoteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmitting)
        }
    }

    private func submit() {
        isSubmitting = true
        Task {
            await notes.addNote(elementKey: nil, body: newNoteText)
            newNoteText = ""
            isSubmitting = false
        }
    }

    private func formattedDate(_ iso: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: iso) {
            return date.formatted(date: .abbreviated, time: .shortened)
        }
        return iso
    }
}
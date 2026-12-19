import SwiftUI

/// The NOTES page for the open project. User B attaches notes to items
/// (plot, beats, scenes, characters, locations) instead of editing them;
/// user A reads the notes and makes the changes themselves if they choose.
///
/// Layout: NEW (open) notes on top, CLOSED notes listed at the bottom.
struct CollabNotesView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "note.text")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Notes")
                    .font(.title2.weight(.bold))
                Spacer()
                if !sync.openNotesForOpenProject.isEmpty {
                    Text("\(sync.openNotesForOpenProject.count) open")
                        .font(.system(size: settings.scaled(10), weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.orange.opacity(0.18)))
                        .foregroundStyle(.orange)
                }
            }

            Text("Notes from your collaborator appear here. Open the item, " +
                 "make the change yourself, then close the note.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // NEW notes on top.
                    if sync.openNotesForOpenProject.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle").foregroundStyle(.secondary)
                            Text("No open notes.")
                                .font(.system(size: settings.scaled(11)))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                    } else {
                        Text("NEW")
                            .font(.system(size: settings.scaled(10), weight: .heavy))
                            .foregroundStyle(.orange)
                        ForEach(sync.openNotesForOpenProject) { note in
                            NoteRow(note: note, closed: false)
                        }
                    }

                    // CLOSED notes at the bottom.
                    if !sync.closedNotesForOpenProject.isEmpty {
                        Divider().padding(.top, 8)
                        Text("CLOSED")
                            .font(.system(size: settings.scaled(10), weight: .heavy))
                            .foregroundStyle(.secondary)
                        ForEach(sync.closedNotesForOpenProject) { note in
                            NoteRow(note: note, closed: true)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 520, idealWidth: 620, minHeight: 400, idealHeight: 520)
    }
}

/// One note row: item label, author, text, and Close / Re-open button.
struct NoteRow: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore
    let note: CollabNote
    let closed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(note.itemLabel)
                    .font(.system(size: settings.scaled(12), weight: .semibold))
                Text("· \(note.section)")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(note.author)
                    .font(.system(size: settings.scaled(9), weight: .medium))
                    .foregroundStyle(.tint)
                Text(note.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.tertiary)
            }

            Text(note.text)
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(closed ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button {
                    sync.setNoteClosed(note.id, closed: !closed)
                } label: {
                    Label(closed ? "Re-open" : "Close",
                          systemImage: closed ? "arrow.counterclockwise" : "checkmark")
                        .font(.system(size: settings.scaled(9)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(closed
                      ? Color(nsColor: .controlBackgroundColor).opacity(0.6)
                      : Color.orange.opacity(0.06)))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(closed ? Color.primary.opacity(0.08) : Color.orange.opacity(0.3),
                              lineWidth: 1))
        .opacity(closed ? 0.75 : 1)
    }
}

/// Small "add note" button placed on cards/pages. Opens a composer sheet.
struct AddNoteButton: View {
    @EnvironmentObject private var settings: AppSettings
    let section: String
    let itemKey: String
    let itemLabel: String
    /// Compact icon-only style for card corners.
    var compact: Bool = false

    @State private var showComposer = false

    var body: some View {
        Button {
            showComposer = true
        } label: {
            Group {
                if compact {
                    Image(systemName: "note.text.badge.plus")
                        .font(.system(size: settings.scaled(9)))
                } else {
                    Label("Note", systemImage: "note.text.badge.plus")
                        .font(.system(size: settings.scaled(10)))
                }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("Add a note for the project owner")
        .sheet(isPresented: $showComposer) {
            NoteComposerSheet(section: section, itemKey: itemKey, itemLabel: itemLabel)
        }
    }
}

/// The note composer: type the note, send it online.
struct NoteComposerSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore
    @Environment(\.dismiss) private var dismiss

    let section: String
    let itemKey: String
    let itemLabel: String

    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "note.text.badge.plus")
                    .font(.title3)
                    .foregroundStyle(.tint)
                Text("Note for \(itemLabel)")
                    .font(.title3.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Describe the change you'd like. The owner will see it on " +
                 "their Notes page and can make the change themselves.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextEditor(text: $text)
                .font(.system(size: settings.scaled(12)))
                .scrollContentBackground(.hidden)
                .frame(minHeight: 120, idealHeight: 160)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor)))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12)))

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                Button {
                    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    sync.addNote(section: section, itemKey: itemKey,
                                 itemLabel: itemLabel, text: text)
                    dismiss()
                } label: {
                    Label("Send Note", systemImage: "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(minWidth: 440, idealWidth: 520, minHeight: 320, idealHeight: 380)
    }
}
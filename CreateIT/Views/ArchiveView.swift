import SwiftUI

/// Shared "Clear / Archive / Restore" controls for beats and scenes.
///
/// Clearing is a SAFE delete: items move to the archive (persisted on disk)
/// instead of vanishing. The archive sheet lists everything archived with the
/// option to restore each item individually or all at once, or delete
/// permanently after confirmation.
struct ClearArchiveControls: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore

    enum Target { case beats, scenes }
    let target: Target

    @State private var showArchive = false
    @State private var showClearConfirmation = false

    private var archivedItems: [ArchivedItem] {
        library.archive.filter { $0.kind == target.kind }
    }

    private var liveCount: Int {
        switch target {
        case .beats:
            return wizard.entries.values.filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }.count
        case .scenes:
            return wizard.scenes.count
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(role: .destructive) {
                showClearConfirmation = true
            } label: {
                Label("Clear \(target.title)", systemImage: "tray.and.arrow.down")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(liveCount == 0)

            // Archive link — always visible when something is archived, so the
            // writer can spot recoverable content at a glance.
            if !archivedItems.isEmpty {
                Button {
                    showArchive = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "archivebox.fill")
                            .font(.system(size: settings.scaled(10), weight: .semibold))
                        Text("\(archivedItems.count) archived \(target.title.lowercased())")
                            .font(.system(size: settings.scaled(10), weight: .medium))
                    }
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(Color.accentColor.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .help("Open the archive to restore \(target.title.lowercased())")
            }
        }
        .confirmationDialog(
            "Clear all \(target.title)?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible) {
                Button("Archive \(target.title)", role: .destructive) {
                    clearToArchive()
                }
                Button("Archive & Delete Permanently", role: .destructive) {
                    clearToArchive()
                    library.deleteAllArchived(target.kind)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Archived \(target.title.lowercased()) can be restored later from the Archive. " +
                     "Choosing delete removes them for good.")
            }
        .sheet(isPresented: $showArchive) {
            ArchiveSheet(target: target)
        }
    }

    private func clearToArchive() {
        switch target {
        case .beats: library.archiveAllBeats(from: wizard)
        case .scenes: library.archiveAllScenes(from: wizard)
        }
    }
}

extension ClearArchiveControls.Target {
    var title: String {
        switch self {
        case .beats: return "Beats"
        case .scenes: return "Scenes"
        }
    }

    var kind: ArchivedItem.Kind {
        switch self {
        case .beats: return .beat
        case .scenes: return .scene
        }
    }
}

// MARK: - Archive Sheet

/// Lists archived beats or scenes with per-item restore and permanent delete.
struct ArchiveSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @Environment(\.dismiss) private var dismiss

    let target: ClearArchiveControls.Target

    @State private var showDeleteConfirmation = false

    private var items: [ArchivedItem] {
        library.archive.filter { $0.kind == target.kind }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "archivebox")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Archived \(target.title)")
                    .font(.title2.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Restored items appear in a different color so you can see what came back. " +
                 "Restore one at a time, or all at once.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if items.isEmpty {
                Spacer()
                Text("Nothing archived yet.")
                    .font(.system(size: settings.scaled(12)))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(items) { item in
                            ArchivedItemRow(item: item) {
                                library.restoreItem(item, into: wizard)
                            } onDelete: {
                                library.deleteArchived([item.id])
                            }
                        }
                    }
                }

                Divider()

                HStack(spacing: 10) {
                    Button {
                        library.restoreAll(target.kind, into: wizard)
                    } label: {
                        Label("Restore All", systemImage: "arrow.uturn.backward.circle")
                    }
                    .buttonStyle(.borderedProminent)

                    Button(role: .destructive) {
                        showDeleteConfirmation = true
                    } label: {
                        Label("Delete All", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Text("\(items.count) archived")
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
                .confirmationDialog(
                    "Delete all \(items.count) archived \(target.title.lowercased()) permanently?",
                    isPresented: $showDeleteConfirmation,
                    titleVisibility: .visible) {
                        Button("Delete Forever", role: .destructive) {
                            library.deleteAllArchived(target.kind)
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This cannot be undone.")
                    }
            }
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 640, minHeight: 420, idealHeight: 520)
    }
}

// MARK: - Archived Item Row

private struct ArchivedItemRow: View {
    @EnvironmentObject private var settings: AppSettings
    let item: ArchivedItem
    let onRestore: () -> Void
    let onDelete: () -> Void

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayLabel)
                    .font(.system(size: settings.scaled(12), weight: .semibold))
                Text(item.text)
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Archived \(Self.dateFormatter.string(from: item.archivedAt))")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)

            Button(action: onRestore) {
                Label("Restore", systemImage: "arrow.uturn.backward")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }
}
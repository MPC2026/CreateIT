import SwiftUI

/// Inline collaborator-change review UI.
///
/// When a collaborator edits a project, the pending remote content is kept
/// in `ProjectSyncStore.pendingRemoteContent`. This banner is placed on each
/// editing page (Plot, Beats, Scenes, Characters, Locations) and shows:
///
/// - OLD content struck through in RED
/// - NEW content in GREEN
/// - an "Accept" button that merges ONLY that section into the local state
///   (then auto-pushes), leaving other sections' pending state untouched.
struct CollabReviewBanner: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore

    /// The section this banner reviews.
    let section: CollabSection

    var body: some View {
        if let remote = sync.pendingRemoteForOpenProject,
           let diff = sync.diff(for: section, remote: remote) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: settings.scaled(11)))
                        .foregroundStyle(.tint)
                    Text("Collaborator changed \(section.label)")
                        .font(.system(size: settings.scaled(12), weight: .bold))
                    Spacer()
                    Button {
                        sync.rejectSection(section, remote: remote)
                    } label: {
                        Text("Keep Mine")
                            .font(.system(size: settings.scaled(10)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        sync.acceptSection(section, remote: remote)
                    } label: {
                        Label("Accept", systemImage: "checkmark.circle.fill")
                            .font(.system(size: settings.scaled(10)))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                ForEach(diff.rows) { row in
                    CollabDiffRow(row: row)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.accentColor.opacity(0.07)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1))
        }
    }
}

/// One old-vs-new row: old struck through in red, new in green.
struct CollabDiffRow: View {
    @EnvironmentObject private var settings: AppSettings
    let row: CollabDiffRowModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !row.oldText.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.red)
                        .padding(.top, 3)
                    Text(row.oldText)
                        .font(.system(size: settings.scaled(11)))
                        .strikethrough(color: .red)
                        .foregroundStyle(.red.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.green)
                    .padding(.top, 3)
                Text(row.newText.isEmpty ? "(empty)" : row.newText)
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
    }
}
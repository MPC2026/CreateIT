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

/// Inline per-item review strip. Placed ON the item's card (scene, beat,
/// character/location). Shows the collaborator's change (old red
/// strikethrough / new green) with Agree and Disagree buttons.
struct CollabItemReviewStrip: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore

    let change: CollabItemChange

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.tint)
                Text(changeLabel)
                    .font(.system(size: settings.scaled(10), weight: .bold))
                    .foregroundStyle(.tint)
                Spacer(minLength: 0)
                Button {
                    if let remote = sync.pendingRemoteForOpenProject {
                        sync.declineItem(change, remote: remote)
                    }
                } label: {
                    Text("Disagree")
                        .font(.system(size: settings.scaled(9)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Keep mine — sends the disagreement back to the editor")

                Button {
                    if let remote = sync.pendingRemoteForOpenProject {
                        sync.acceptItem(change, remote: remote)
                    }
                } label: {
                    Text("Agree")
                        .font(.system(size: settings.scaled(9)))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .help("Agree with their change")
            }

            if !change.oldText.isEmpty {
                Text(change.oldText)
                    .font(.system(size: settings.scaled(10)))
                    .strikethrough(color: .red)
                    .foregroundStyle(.red.opacity(0.8))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(change.newText.isEmpty ? "(removed)" : change.newText)
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.green)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.accentColor.opacity(0.08)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1))
    }

    private var changeLabel: String {
        switch change.kind {
        case .added: return "New from collaborator"
        case .removed: return "Collaborator removed this"
        case .modified: return "Collaborator changed this"
        }
    }
}

/// Panel listing changes a collaborator DISAGREED with (kept mine on my
/// edit). The originator sees each item marked PENDING with Force (re-apply
/// their version) or Remove (accept the disagreement). Shown on the Scenes
/// page for the open project.
struct DeclinedChangesPanel: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore

    var body: some View {
        let remoteID = library.selectedTemplateID.flatMap { sync.remoteID(for: $0) }
        let declines = remoteID.map { sync.pendingDeclines(remoteID: $0) } ?? []

        if !declines.isEmpty, let remoteID,
           let remote = sync.pendingRemoteForOpenProject {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.system(size: settings.scaled(11)))
                        .foregroundStyle(.orange)
                    Text("Disagreed by your collaborator")
                        .font(.system(size: settings.scaled(12), weight: .bold))
                    Spacer()
                    Text("\(declines.count) pending")
                        .font(.system(size: settings.scaled(9), weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange.opacity(0.2)))
                        .foregroundStyle(.orange)
                }
                Text("They kept their version of these. Force re-applies your edit; " +
                     "Remove accepts their disagreement.")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)

                ForEach(declines) { decline in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(decline.itemLabel)
                                .font(.system(size: settings.scaled(11), weight: .semibold))
                            Text("· disagreed by \(decline.declinedBy)")
                                .font(.system(size: settings.scaled(9)))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                            Text("PENDING")
                                .font(.system(size: settings.scaled(8), weight: .heavy))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.orange.opacity(0.18)))
                                .foregroundStyle(.orange)
                        }
                        if !decline.newText.isEmpty {
                            Text("Your edit: \(decline.newText)")
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.green)
                                .lineLimit(2)
                        }
                        HStack(spacing: 6) {
                            Button {
                                sync.forceDeclinedChange(decline, remoteID: remoteID, remote: remote)
                            } label: {
                                Label("Force", systemImage: "arrow.up.circle.fill")
                                    .font(.system(size: settings.scaled(9)))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button {
                                sync.removeDeclinedChange(decline, remoteID: remoteID)
                            } label: {
                                Label("Remove", systemImage: "xmark.circle")
                                    .font(.system(size: settings.scaled(9)))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.orange.opacity(0.07)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.3), lineWidth: 1))
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.orange.opacity(0.05)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.orange.opacity(0.3), lineWidth: 1))
        }
    }
}

/// A small orange dot badge shown on a card when a collaborator changed it.
struct CollabChangeBadge: View {
    @EnvironmentObject private var settings: AppSettings
    let change: CollabItemChange

    var body: some View {
        HStack(spacing: 3) {
            Circle()
                .fill(.orange)
                .frame(width: 6, height: 6)
            Text(change.kind == .added ? "NEW" : "EDITED")
                .font(.system(size: settings.scaled(8), weight: .heavy))
                .foregroundStyle(.orange)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.orange.opacity(0.15)))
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
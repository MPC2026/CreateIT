import SwiftUI

/// The version/edit-lock bar shown at the top of collaborated projects.
///
/// Shows the current version label (v1 b3), the edit-lock state, and:
/// - "Open for Edit" / "Close for Edit" — claims/releases the lock so
///   only one collaborator edits at a time.
/// - "Bump Version" (OWNER ONLY) — archives all builds and starts v2 b1.
/// - Archived builds list — restore any previous build.
struct CollabVersionBar: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore
    @State private var showArchived = false

    var body: some View {
        guard let remoteID = sync.openProjectRemoteID else {
            return AnyView(EmptyView())
        }
        let info = sync.loadVersionInfo(remoteID: remoteID)
        let lockedByOther = sync.editLockedByOther(remoteID: remoteID)
        let heldByMe = sync.editLockHeldByMe(remoteID: remoteID)
        let isOwner = sync.isOwnerOfOpenProject()
        let editing = settings.collabEditMode

        return AnyView(
            HStack(spacing: 8) {
                // Version label.
                Image(systemName: "number")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.tint)
                Text("v\(info.version) b\(info.build)")
                    .font(.system(size: settings.scaled(11), weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                // Mode state.
                if editing {
                    Label("EDITING — changes save live", systemImage: "pencil")
                        .font(.system(size: settings.scaled(9), weight: .medium))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.green.opacity(0.14)))
                } else if lockedByOther {
                    Label("Read-only — \(info.editLockByName ?? "collaborator") is editing",
                          systemImage: "lock.fill")
                        .font(.system(size: settings.scaled(9), weight: .medium))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                } else {
                    Label("Read-only", systemImage: "lock.open")
                        .font(.system(size: settings.scaled(9)))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.secondary.opacity(0.10)))
                }

                Spacer(minLength: 4)

                // Edit toggle — the ONLY way into edit mode. Clicking Edit
                // claims the lock; Save (or Close for Edit) returns to
                // read-only and releases it.
                if editing {
                    Button {
                        settings.collabEditMode = false
                        sync.releaseEditLock(remoteID: remoteID)
                    } label: {
                        Label("Done Editing", systemImage: "checkmark.circle")
                            .font(.system(size: settings.scaled(9)))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else if lockedByOther {
                    Text("Wait for \(info.editLockByName ?? "them") to finish")
                        .font(.system(size: settings.scaled(9)))
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        settings.collabEditMode = true
                        sync.claimEditLock(remoteID: remoteID)
                    } label: {
                        Label("Edit", systemImage: "pencil.circle")
                            .font(.system(size: settings.scaled(9)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Make changes — Save returns to read-only")
                }

                // Owner-only version bump.
                if isOwner {
                    Button {
                        if let template = library.selectedTemplate {
                            sync.bumpVersion(remoteID: remoteID, template: template)
                        }
                    } label: {
                        Label("Bump Version", systemImage: "arrow.up.circle")
                            .font(.system(size: settings.scaled(9)))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .help("Archive all builds and start v\(info.version + 1) b1")
                }

                // Archived builds.
                if !info.archivedBuilds.isEmpty {
                    Button {
                        showArchived = true
                    } label: {
                        Label("Archived (\(info.archivedBuilds.count))",
                              systemImage: "archivebox")
                            .font(.system(size: settings.scaled(9)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08)))
            .sheet(isPresented: $showArchived) {
                ArchivedBuildsSheet(remoteID: remoteID)
            }
        )
    }
}

/// Lists archived builds with a Restore button on each.
struct ArchivedBuildsSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore
    @Environment(\.dismiss) private var dismiss

    let remoteID: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "archivebox")
                    .font(.title3)
                    .foregroundStyle(.tint)
                Text("Archived Builds")
                    .font(.title3.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Previous versions, archived when the owner bumped the version. " +
                 "Restore one to bring it back as the current build.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(sync.loadVersionInfo(remoteID: remoteID).archivedBuilds.reversed()) { build in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(build.label)
                                    .font(.system(size: settings.scaled(12), weight: .semibold))
                                Text(build.archivedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: settings.scaled(9)))
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Button {
                                sync.restoreArchivedBuild(build, remoteID: remoteID)
                                dismiss()
                            } label: {
                                Label("Restore", systemImage: "arrow.counterclockwise")
                                    .font(.system(size: settings.scaled(9)))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(9)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor)))
                    }
                }
            }
        }
        .padding(18)
        .frame(minWidth: 440, idealWidth: 520, minHeight: 320, idealHeight: 420)
    }
}
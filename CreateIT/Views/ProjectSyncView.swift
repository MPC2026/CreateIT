import SwiftUI

/// Full project sync UI: push local projects to CreateIT, pull remote
/// projects (including collaborator updates), and see sync status per
/// project. Only active when signed in.
struct ProjectSyncView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var sync: ProjectSyncStore
    @Environment(\.dismiss) private var dismiss

    @State private var showPullPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if !account.isSignedIn {
                signedOutState
            } else {
                statusBanner
                localSection
                remoteSection
            }

            Divider()
            footer
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 640, minHeight: 440, idealHeight: 540)
        .task {
            if account.isSignedIn {
                await sync.refreshRemoteList()
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.title2)
                .foregroundStyle(.tint)
            Text("Project Sync")
                .font(.title2.weight(.bold))
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private var signedOutState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.system(size: settings.scaled(30)))
                .foregroundStyle(.secondary)
            Text("Sign in to sync projects")
                .font(.system(size: settings.scaled(14), weight: .semibold))
            Text("Create a free account from the account button in the sidebar, " +
                 "then push your projects to CreateIT and share them with collaborators.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var statusBanner: some View {
        if sync.isSyncing {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Syncing…")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
            }
        } else if let error = sync.errorMessage {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.orange)
        } else if let status = sync.statusMessage {
            Label(status, systemImage: "checkmark.circle.fill")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.green)
        }
    }

    // MARK: - Local projects

    private var localSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("This Mac")
                    .font(.system(size: settings.scaled(12), weight: .semibold))
                Spacer()
                Button {
                    Task {
                        if library.selectedTemplate != nil {
                            library.saveCurrent(from: wizard)
                        }
                        await sync.pushSelected()
                    }
                } label: {
                    Label("Push Current", systemImage: "arrow.up.circle")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(library.selectedTemplate == nil || sync.isSyncing)

                Button {
                    Task { await sync.pushAll() }
                } label: {
                    Label("Push All", systemImage: "arrow.up.circle.fill")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(library.templates.isEmpty || sync.isSyncing)

                Button {
                    Task { await sync.pullAll() }
                } label: {
                    Label("Pull All", systemImage: "arrow.down.circle.fill")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(sync.remoteProjects.isEmpty || sync.isSyncing)
            }

            if library.templates.isEmpty {
                Text("No local projects yet.")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(library.templates) { template in
                            localRow(template)
                        }
                    }
                }
                .frame(maxHeight: 180)
            }
        }
    }

    private func localRow(_ template: SavedTemplate) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(template.displayTitle)
                    .font(.system(size: settings.scaled(12), weight: .medium))
                Text("\(template.beatCount) beats · \(template.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            if sync.isSynced(template.id) {
                Label("Synced", systemImage: "checkmark.seal.fill")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.green)
            } else {
                Text("Local only")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.secondary)
            }
            Button {
                Task {
                    library.saveCurrent(from: wizard)
                    _ = try? await sync.push(template)
                }
            } label: {
                Image(systemName: "arrow.up.circle")
            }
            .buttonStyle(.borderless)
            .help("Push this project")
            .disabled(sync.isSyncing)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
    }

    // MARK: - Remote projects

    private var remoteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("On CreateIT")
                    .font(.system(size: settings.scaled(12), weight: .semibold))
                Spacer()
                Button {
                    Task { await sync.refreshRemoteList() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.borderless)
                .help("Refresh")
                .disabled(sync.isSyncing)
            }

            if sync.remoteProjects.isEmpty {
                Text("Nothing on the server yet. Push a project to get started.")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(sync.remoteProjects, id: \.id) { remote in
                            remoteRow(remote)
                        }
                    }
                }
                .frame(maxHeight: 180)
            }
        }
    }

    private func remoteRow(_ remote: APIProject) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(remote.title)
                    .font(.system(size: settings.scaled(12), weight: .medium))
                if let updatedAt = remote.updatedAt {
                    Text("Updated \(updatedAt)")
                        .font(.system(size: settings.scaled(9)))
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Button {
                Task { await sync.pull(remoteID: remote.id) }
            } label: {
                Label("Pull", systemImage: "arrow.down.circle")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(sync.isSyncing)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Text(account.isSignedIn
                 ? "Signed in as \(account.user?.email ?? "")"
                 : "Not signed in")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(.bordered)
        }
    }
}
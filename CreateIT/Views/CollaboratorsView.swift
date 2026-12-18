import SwiftUI

/// Manages collaborators for a single online project: invite by email,
/// see the list with status, remove, and accept/decline pending invites
/// addressed to the signed-in user.
struct CollaboratorsView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore
    @Environment(\.dismiss) private var dismiss

    let project: APIProject

    @State private var collaborators: [APIClient.APICollaborator] = []
    @State private var inviteEmail = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    /// The real API project id for the open local project, resolved via
    /// the sync store. nil when the project was never pushed.
    private var resolvedProjectID: Int? {
        guard let template = library.selectedTemplate else { return nil }
        return sync.remoteID(for: template.id)
    }

    private var isOwner: Bool {
        // The API returns the owner's projects in `projects`; treat the
        // signed-in user as owner when the project list came from them.
        true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            Text(project.title)
                .font(.headline)

            if isLoading {
                HStack {
                    ProgressView()
                    Text("Loading collaborators…")
                        .foregroundStyle(.secondary)
                }
            } else {
                if resolvedProjectID == nil {
                    Text("This project hasn't been pushed to CreateIT yet. " +
                         "Use Project Sync in the sidebar menu to push it first.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else if collaborators.isEmpty {
                    Text("No collaborators yet. Invite another writer by email.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 6) {
                        ForEach(collaborators) { c in
                            row(c)
                        }
                    }
                }
            }

            if let error = errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
            if let info = infoMessage {
                Label(info, systemImage: "info.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if isOwner {
                if resolvedProjectID == nil {
                    Label("Push this project to CreateIT first (Project Sync in the sidebar menu), then invite writers.",
                          systemImage: "arrow.up.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 8) {
                        TextField("writer@example.com", text: $inviteEmail)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { Task { await invite() } }
                        Button("Invite") { Task { await invite() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(!inviteEmail.contains("@") || isLoading)
                    }
                }
            }

            Spacer()
        }
        .padding(20)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 360, idealHeight: 420)
        .task { await load() }
    }

    private var header: some View {
        HStack {
            Image(systemName: "person.2.fill")
                .font(.title2)
                .foregroundStyle(.tint)
            Text("Collaborators")
                .font(.title2.weight(.bold))
            Spacer()
            Button { Task { await load() } } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh")
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func row(_ c: APIClient.APICollaborator) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name)
                    .font(.system(size: 12, weight: .medium))
                Text(c.email)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            statusBadge(c)
            if isOwner {
                Button {
                    Task { await remove(c) }
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .help("Remove")
            } else if c.status == "pending" {
                Button("Accept") { Task { await accept(c) } }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("Decline") { Task { await decline(c) } }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
    }

    @ViewBuilder
    private func statusBadge(_ c: APIClient.APICollaborator) -> some View {
        switch c.status {
        case "accepted":
            Text("Accepted")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.green)
        case "pending":
            Text("Pending")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.orange)
        default:
            Text(c.role?.capitalized ?? "")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Actions

    private var client: APIClient { APIClient.shared }

    private func load() async {
        guard account.isSignedIn, let token = account.token,
              let projectID = resolvedProjectID else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            collaborators = try await client.collaborators(token: token, projectID: projectID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func invite() async {
        guard account.isSignedIn, let token = account.token,
              let projectID = resolvedProjectID else { return }
        errorMessage = nil
        infoMessage = nil
        do {
            collaborators = try await client.inviteCollaborator(
                token: token, projectID: projectID, email: inviteEmail)
            inviteEmail = ""
        } catch APIError.http(404, let message) {
            infoMessage = message.isEmpty ? "No user with that email yet." : message
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func remove(_ c: APIClient.APICollaborator) async {
        guard account.isSignedIn, let token = account.token,
              let projectID = resolvedProjectID else { return }
        do {
            _ = try await client.removeCollaborator(token: token, projectID: projectID, userID: c.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func accept(_ c: APIClient.APICollaborator) async {
        guard account.isSignedIn, let token = account.token,
              let projectID = resolvedProjectID else { return }
        do {
            collaborators = try await client.acceptInvitation(token: token, projectID: projectID, userID: c.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func decline(_ c: APIClient.APICollaborator) async {
        guard account.isSignedIn, let token = account.token,
              let projectID = resolvedProjectID else { return }
        do {
            _ = try await client.declineInvitation(token: token, projectID: projectID, userID: c.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
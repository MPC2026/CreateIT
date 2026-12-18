import SwiftUI

/// The "Collaborate" sheet for ONE project: enter a collaborator's email to
/// invite them to that project. Shows pending invitations addressed to the
/// signed-in user with Accept / Decline, and lists that project's current
/// collaborators. Each project has its own collaborator list.
struct CollaborateView: View {
    /// The local project this sheet manages collaborators for.
    let template: SavedTemplate

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var sync: ProjectSyncStore
    @EnvironmentObject private var wizard: WizardState
    @Environment(\.dismiss) private var dismiss

    @State private var inviteEmail = ""
    @State private var isInviting = false
    @State private var isPushing = false
    @State private var pushError: String?
    @State private var errorMessage: String?
    @State private var infoMessage: String?
    /// Collaborator awaiting Un-Collaborate confirmation.
    @State private var removeCandidate: APICollaborator?

    /// The remote project id for THIS project.
    private var remoteID: Int? {
        sync.remoteID(for: template.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if remoteID == nil {
                notPushedState
            } else {
                inviteSection
                Divider()
                collaboratorsSection
                Divider()
                invitationsSection
            }

            Divider()
            footer
        }
        .padding(20)
        .frame(minWidth: 520, idealWidth: 580, minHeight: 440, idealHeight: 520)
        .task {
            await sync.refreshRemoteList()
            await sync.refreshInvitations()
        }
        .confirmationDialog(
            "Remove collaborator?",
            isPresented: Binding(
                get: { removeCandidate != nil },
                set: { if !$0 { removeCandidate = nil } }
            ),
            presenting: removeCandidate
        ) { c in
            Button("Un-Collaborate \(c.name)", role: .destructive) {
                let target = c
                removeCandidate = nil
                Task { await removeCollaborator(target) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { c in
            Text("\(c.name) will lose access to \"\(template.displayTitle)\". You can invite them again later.")
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "person.2.fill")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Collaborate")
                    .font(.title2.weight(.bold))
                Text(template.displayTitle)
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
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

    private var notPushedState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "arrow.up.circle")
                .font(.system(size: settings.scaled(28)))
                .foregroundStyle(.secondary)
            Text("Push this project first")
                .font(.system(size: settings.scaled(14), weight: .semibold))
            Text("Collaborators can only be invited once the project exists on CreateIT. Push it now and the invite form appears right here.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                Task { await pushProject() }
            } label: {
                if isPushing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Pushing…")
                    }
                } else {
                    Label("Push to CreateIT Now", systemImage: "arrow.up.circle.fill")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isPushing)
            .padding(.top, 4)

            if let pushError {
                Label(pushError, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Invite

    private var inviteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Invite a writer")
                .font(.system(size: settings.scaled(12), weight: .semibold))
            HStack(spacing: 8) {
                TextField("writer@example.com", text: $inviteEmail)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await invite() } }
                Button {
                    Task { await invite() }
                } label: {
                    Label("Invite", systemImage: "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!inviteEmail.contains("@") || isInviting)
            }
            if let error = errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
            }
            if let info = infoMessage {
                Label(info, systemImage: "info.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Current collaborators

    private var collaboratorsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Collaborators")
                .font(.system(size: settings.scaled(12), weight: .semibold))
            let collaborators = remoteProject?.collaboratedBy ?? []
            if collaborators.isEmpty {
                Text("No collaborators yet.")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(collaborators) { c in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.name)
                                .font(.system(size: settings.scaled(12), weight: .medium))
                            Text(c.email)
                                .font(.system(size: settings.scaled(9)))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(c.status?.capitalized ?? c.role?.capitalized ?? "")
                            .font(.system(size: settings.scaled(9)))
                            .foregroundStyle(c.status == "accepted" ? .green : .orange)

                        // Un-Collaborate — remove this collaborator from the
                        // project. Confirmation first since it's destructive.
                        Button(role: .destructive) {
                            removeCandidate = c
                        } label: {
                            Image(systemName: "person.crop.circle.badge.minus")
                                .font(.system(size: settings.scaled(12)))
                        }
                        .buttonStyle(.borderless)
                        .help("Remove \(c.name) from this project")
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor)))
                }
            }
        }
    }

    private var remoteProject: APIProject? {
        guard let remoteID else { return nil }
        return sync.remoteProjects.first(where: { $0.id == remoteID })
    }

    // MARK: - Invitations addressed to me

    private var invitationsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Invitations for you")
                .font(.system(size: settings.scaled(12), weight: .semibold))
            if sync.invitations.isEmpty {
                Text("No pending invitations.")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(sync.invitations, id: \.id) { project in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(project.title)
                                .font(.system(size: settings.scaled(12), weight: .medium))
                            if let owner = project.owner {
                                Text("from \(owner.name)")
                                    .font(.system(size: settings.scaled(9)))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button("Decline") {
                            Task { await sync.declineInvitation(project) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Button("Accept") {
                            Task { await sync.acceptInvitation(project) }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor)))
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Text("Signed in as \(account.user?.email ?? "")")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(.bordered)
        }
    }

    // MARK: - Actions

    /// Pushes THIS project to CreateIT so collaborators can be invited.
    /// Saves the wizard first so the pushed copy is current.
    private func pushProject() async {
        isPushing = true
        pushError = nil
        defer { isPushing = false }
        do {
            library.saveCurrent(from: wizard)
            _ = try await sync.push(template)
            await sync.refreshRemoteList()
        } catch {
            pushError = error.localizedDescription
        }
    }

    private func invite() async {
        guard let token = account.token, let remoteID else { return }
        isInviting = true
        errorMessage = nil
        infoMessage = nil
        defer { isInviting = false }
        do {
            _ = try await APIClient.shared.inviteCollaborator(
                token: token, projectID: remoteID, email: inviteEmail)
            inviteEmail = ""
            infoMessage = "Invitation sent."
            await sync.refreshRemoteList()
        } catch APIError.http(404, let message) {
            infoMessage = message.isEmpty ? "No user with that email yet." : message
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Removes a collaborator from this project (Un-Collaborate).
    private func removeCollaborator(_ collaborator: APICollaborator) async {
        guard let token = account.token, let remoteID else { return }
        errorMessage = nil
        infoMessage = nil
        do {
            try await APIClient.shared.removeCollaborator(
                token: token, projectID: remoteID, userID: collaborator.id)
            infoMessage = "\(collaborator.name) removed from this project."
            await sync.refreshRemoteList()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
import SwiftUI

struct TemplateLibrarySidebarView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var changeTracker: ChangeTracker
    @EnvironmentObject private var sync: ProjectSyncStore
    @State private var deleteCandidate: SavedTemplate?
    @State private var recentlyLoadedTemplateID: UUID?
    @State private var showLoadedToast = false
    @State private var loadedToastTitle = ""
    @State private var isProcessingBackup = false
    @State private var showRestoreAlert = false
    @State private var showProjectArchive = false
    @State private var showCollaborators = false
    @State private var collaborateTemplate: SavedTemplate?
    @State private var showChangeHistory = false
    @State private var showNotes = false
    @State private var changeHistoryProjectID: UUID?
    @State private var showSync = false
    @State private var syncProject: SavedTemplate?
    @State private var showDiff: APIProject?
    @State private var archivedDeleteCandidate: ArchivedProject?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            // Collaboration invitations banner — shown when someone has
            // invited the signed-in user to collaborate on a project.
            if !sync.invitations.isEmpty {
                invitationBanner
            }

            // New Project and Save buttons
            HStack(spacing: 8) {
                Button(action: { library.startNewDraft(with: wizard) }) {
                    Label("New Project", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                
                Button(action: { library.saveCurrent(from: wizard) }) {
                    Label("Save Project", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.bordered)
            }

            // Push failure indicator — auto-push used to fail silently
            // (try?) so the user saw "Synced" while nothing reached the
            // server. Surface it here.
            if let pushError = sync.lastPushError {
                Label(pushError, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.orange)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let selected = library.selectedTemplate {
                Text("Current draft: \(selected.displayTitle)")
                    .font(.system(size: settings.scaled(10), weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)
            }

            Divider()

            if library.templates.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(library.templates) { template in
                            templateRow(template)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(minWidth: 240, idealWidth: 260, maxWidth: 280)
        .confirmationDialog(
            "Delete this project?",
            isPresented: Binding(
                get: { deleteCandidate != nil },
                set: { if !$0 { deleteCandidate = nil } }
            ),
            presenting: deleteCandidate
        ) { template in
            Button("Archive (safe delete)") {
                library.archiveProject(template)
                deleteCandidate = nil
            }
            Button("Delete Permanently", role: .destructive) {
                library.delete(template)
                deleteCandidate = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { template in
            Text("Archive keeps \"\(template.displayTitle)\" and its characters/locations " +
                 "so you can restore it later. Delete Permanently removes it for good. " +
                 "Your current draft stays open.")
        }
        .confirmationDialog(
            "Delete permanently?",
            isPresented: Binding(
                get: { archivedDeleteCandidate != nil },
                set: { if !$0 { archivedDeleteCandidate = nil } }
            ),
            presenting: archivedDeleteCandidate
        ) { archived in
            Button("Delete Forever", role: .destructive) {
                library.deleteArchivedProject(archived)
                archivedDeleteCandidate = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { archived in
            Text("\"\(archived.displayTitle)\" and its characters/locations are removed for good.")
        }
        .sheet(isPresented: $showProjectArchive) {
            ProjectArchiveSheet()
        }
        .sheet(isPresented: $showChangeHistory) {
            ChangeHistoryView(projectID: changeHistoryProjectID)
        }
        .sheet(isPresented: $showNotes) {
            CollabNotesView()
        }
        .sheet(isPresented: $showSync) {
            ProjectSyncView()
        }
        .sheet(item: $collaborateTemplate) { template in
            CollaborateView(template: template)
        }
        .sheet(item: $showDiff) { remote in
            ChangeDiffView(remote: remote)
                .environmentObject(settings)
                .environmentObject(library)
                .environmentObject(sync)
        }
        .sheet(isPresented: $showCollaborators) {
            if let template = library.selectedTemplate {
                CollaboratorsView(project: APIProject(
                    id: 0,
                    title: template.displayTitle,
                    logline: nil,
                    plot: nil,
                    structure: nil,
                    medium: nil,
                    runtime: nil,
                    genres: nil,
                    updatedAt: nil
                ))
            } else {
                CollaboratorsView(project: APIProject(
                    id: 0, title: "", logline: nil, plot: nil,
                    structure: nil, medium: nil, runtime: nil,
                    genres: nil, updatedAt: nil
                ))
            }
        }
        .overlay(alignment: .bottom) {
            if showLoadedToast {
                Text("Loaded \(loadedToastTitle)")
                    .font(.system(size: settings.scaled(12), weight: .medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(.black.opacity(0.82)))
                    .foregroundStyle(.white)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 8)
            }
        }
        .onChange(of: library.projectOpenToken) { _, _ in
            guard let template = library.selectedTemplate else { return }
            loadedToastTitle = template.displayTitle
            recentlyLoadedTemplateID = template.id
            withAnimation(.easeInOut(duration: 0.2)) {
                showLoadedToast = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showLoadedToast = false
                    recentlyLoadedTemplateID = nil
                }
            }
        }
        .confirmationDialog(
            "Restore from backup?",
            isPresented: $showRestoreAlert
        ) {
            Button("Restore", role: .destructive) {
                Task { await library.restoreBackup(into: wizard) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will restore your project from a backup file. Current unsaved changes may be lost.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("My Projects")
                    .font(.system(size: settings.scaled(18), weight: .bold, design: .rounded))
                
                Spacer()
                
                Text("\(library.templates.count)")
                    .font(.system(size: settings.scaled(10), weight: .bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                    .foregroundStyle(.tint)

                // Backup/Restore/Archive dropdown
                Menu {
                    Button(action: { Task { await performBackup() } }) {
                        Label("Save Backup", systemImage: "archivebox.fill")
                    }
                    Button(action: { showRestoreAlert = true }) {
                        Label("Restore from Backup", systemImage: "tray.and.arrow.up")
                    }
                    Divider()
                    Button {
                        showProjectArchive = true
                    } label: {
                        Label("Archived Projects…", systemImage: "archivebox")
                    }
                    .disabled(library.projectArchive.isEmpty)
                    Divider()
                    Button {
                        showCollaborators = true
                    } label: {
                        Label("Collaborators…", systemImage: "person.2")
                    }
                    .disabled(!account.isSignedIn || library.selectedTemplate == nil)
                    Divider()
                    Button {
                        collaborateTemplate = library.selectedTemplate
                    } label: {
                        Label("Collaborate…", systemImage: "person.2.fill")
                    }
                    .disabled(!account.isSignedIn || library.selectedTemplate == nil)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: settings.scaled(14)))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
            }
            Text("Save projects here, reopen them later, and remove them only when you're sure.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
        }
    }

    /// Banner shown at the top of My Projects when there are pending
    /// collaboration invitations. Lists each inviter + project with
    /// Accept / Decline buttons right in the sidebar.
    private var invitationBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: settings.scaled(11)))
                    .foregroundStyle(.tint)
                Text("Collaboration invitations")
                    .font(.system(size: settings.scaled(11), weight: .bold))
                Spacer()
                Text("\(sync.invitations.count)")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(.tint))
                    .foregroundStyle(.white)
            }

            // Surface accept/decline results right in the banner — the
            // store sets these and they were previously only visible in
            // the Project Sync sheet.
            if let error = sync.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let status = sync.statusMessage {
                Label(status, systemImage: "checkmark.circle.fill")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ForEach(sync.invitations, id: \.id) { project in
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.title)
                        .font(.system(size: settings.scaled(11), weight: .semibold))
                    if let owner = project.owner {
                        Text("\(owner.name) wants to collaborate")
                            .font(.system(size: settings.scaled(9)))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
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
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.08)))
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1))
    }

    /// Collaboration notification bell. Red badge when a collaborator
    /// changed something; tapping opens the review of the first changed
    /// project. No push/pull UI — collaborated projects sync automatically.
    private var syncStatusLight: some View {
        let needsPull = sync.projectsNeedingPull
        let firstChanged = sync.remoteProjects.first(where: { needsPull.contains($0.id) })

        return Button {
            if let firstChanged {
                let remote = sync.pendingRemoteContent[firstChanged.id] ?? firstChanged
                showDiff = remote
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: needsPull.isEmpty ? "bell" : "bell.fill")
                    .font(.system(size: settings.scaled(12)))
                    .foregroundStyle(needsPull.isEmpty ? Color.secondary : Color.red)
                if !needsPull.isEmpty {
                    Text("\(needsPull.count)")
                        .font(.system(size: 7, weight: .bold))
                        .padding(2.5)
                        .background(Circle().fill(.red))
                        .foregroundStyle(.white)
                        .offset(x: 5, y: -4)
                }
            }
        }
        .buttonStyle(.plain)
        .help(needsPull.isEmpty
              ? "No collaborator changes"
              : "\(needsPull.count) project(s) have collaborator changes — click to review")
    }

    /// NOTES badge — opens the project's Notes page. Badges with the
    /// count of OPEN notes from the collaborator.
    private var notesBadgeButton: some View {
        let openCount = sync.openNotesForOpenProject.count
        return Button {
            showNotes = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "note.text")
                    .font(.system(size: settings.scaled(12)))
                    .foregroundStyle(openCount > 0 ? .orange : .secondary)
                if openCount > 0 {
                    Text("\(openCount)")
                        .font(.system(size: 8, weight: .bold))
                        .padding(3)
                        .background(Circle().fill(.orange))
                        .foregroundStyle(.white)
                        .offset(x: 6, y: -5)
                }
            }
        }
        .buttonStyle(.plain)
        .help(openCount > 0
              ? "\(openCount) open note(s) from your collaborator"
              : "Notes")
    }

    private func performBackup() async {
        isProcessingBackup = true
        defer { isProcessingBackup = false }
        
        let (success, message) = await library.saveBackup(from: wizard)
        
        // Show alert on main actor
        await MainActor.run {
            // For now, just log the result - could add an alert if needed
            print("Backup result: \(message)")
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "tray")
                .font(.system(size: settings.scaled(17)))
                .foregroundStyle(.secondary)
            Text("No saved projects yet")
                .font(.system(size: settings.scaled(13)))
            Text("Work on a story, then save it here to keep it handy for later.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BrandPalette.surface(settings.nightMode)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(BrandPalette.softBorder(settings.nightMode)))
    }

    private func templateRow(_ template: SavedTemplate) -> some View {
        Button {
            library.open(template, into: wizard)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(template.displayTitle)
                        .font(.system(size: settings.scaled(13)))
                        .foregroundStyle(.primary)
                    Spacer()
                    // Per-project action icons on the far right of the name.
                    // Notes badge for collaborated (API-linked) projects —
                    // local-only projects stay local.
                    if sync.remoteID(for: template.id) != nil {
                        rowNotesButton(template)
                    }
                    if library.selectedTemplateID == template.id {
                        Text("Open")
                            .font(.system(size: settings.scaled(10), weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                            .foregroundStyle(.tint)
                    }
                }

                Text(template.subtitle)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)

                HStack {
                    Text(template.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    Spacer()
                    // Collaborate icon — bottom right of the card. Opens the
                    // Collaborate sheet for THIS project (invite or manage).
                    Button {
                        collaborateTemplate = template
                    } label: {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: settings.scaled(11)))
                            .foregroundStyle(.secondary)
                            .padding(4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Collaborate on this project")
                }
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.tertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(library.selectedTemplateID == template.id ? BrandPalette.sidebarAccent.opacity(0.12) : BrandPalette.surface(settings.nightMode))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        library.selectedTemplateID == template.id
                        ? BrandPalette.sidebarAccent.opacity(recentlyLoadedTemplateID == template.id ? 0.38 : 0.18)
                        : BrandPalette.softBorder(settings.nightMode)
                    )
            )
            .scaleEffect(recentlyLoadedTemplateID == template.id ? 1.01 : 1.0)
            .shadow(color: recentlyLoadedTemplateID == template.id ? BrandPalette.sidebarAccent.opacity(0.14) : .clear, radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open") {
                library.open(template, into: wizard)
            }
            Divider()
            Button {
                library.archiveProject(template)
            } label: {
                Label("Archive (safe delete)", systemImage: "archivebox")
            }
            Button(role: .destructive) {
                deleteCandidate = template
            } label: {
                Label("Delete…", systemImage: "trash")
            }
        }
    }

    /// Per-project NOTES icon — opens the project's Notes page. Badges
    /// with the count of open notes from the collaborator.
    private func rowNotesButton(_ template: SavedTemplate) -> some View {
        let remoteID = sync.remoteID(for: template.id)
        let openCount = remoteID.map { sync.loadNotes(remoteID: $0).filter { !$0.isClosed }.count } ?? 0
        return Button {
            // Open the project first so the Notes page scopes to it.
            if library.selectedTemplateID != template.id {
                library.open(template, into: wizard)
            }
            showNotes = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "note.text")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(openCount > 0 ? .orange : .secondary)
                if openCount > 0 {
                    Text("\(openCount)")
                        .font(.system(size: 7, weight: .bold))
                        .padding(2.5)
                        .background(Circle().fill(.orange))
                        .foregroundStyle(.white)
                        .offset(x: 5, y: -4)
                }
            }
            .frame(width: 16, height: 16)
        }
        .buttonStyle(.plain)
        .help(openCount > 0
              ? "\(openCount) open note(s) on this project"
              : "Notes for this project")
    }

    /// Per-project NOTIFICATION icon — a bell that lights up red when a
    /// collaborator changed something. Tapping opens the review sheet
    /// showing the edits in red with a Confirm button. No push/pull UI:
    /// collaborated projects sync automatically.
    private func rowSyncButton(_ template: SavedTemplate) -> some View {
        let remoteID = sync.remoteID(for: template.id)
        let needsPull = remoteID.map { sync.projectsNeedingPull.contains($0) } ?? false

        return Button {
            if let remoteID,
               let remote = sync.pendingRemoteContent[remoteID]
                    ?? sync.remoteProjects.first(where: { $0.id == remoteID }) {
                showDiff = remote
            } else if let remoteID {
                // Content not fetched yet — fetch on demand.
                syncProject = template
                showSync = true
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: needsPull ? "bell.fill" : "bell")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(needsPull ? .red : .secondary)
                if needsPull {
                    Circle()
                        .fill(.red)
                        .frame(width: 6, height: 6)
                        .offset(x: 3, y: -3)
                }
            }
            .frame(width: 16, height: 16)
        }
        .buttonStyle(.plain)
        .help(needsPull
              ? "Collaborator made changes — click to review"
              : "Collaboration notifications")
    }
}

// MARK: - Project Archive Sheet

/// Lists archived projects with restore and permanent-delete options.
struct ProjectArchiveSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var deleteCandidate: ArchivedProject?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "archivebox")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Archived Projects")
                    .font(.title2.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Archived projects keep their content and characters/locations. " +
                 "Restore one to bring it back, or delete it permanently. " +
                 "Archiving is the safe delete — nothing is lost until you delete forever.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if library.projectArchive.isEmpty {
                Spacer()
                Text("Nothing archived yet.")
                    .font(.system(size: settings.scaled(12)))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(library.projectArchive) { archived in
                            archivedRow(archived)
                        }
                    }
                }
            }

            Divider()

            HStack {
                Text("\(library.projectArchive.count) archived")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 640, minHeight: 420, idealHeight: 520)
        .confirmationDialog(
            "Delete permanently?",
            isPresented: Binding(
                get: { deleteCandidate != nil },
                set: { if !$0 { deleteCandidate = nil } }
            ),
            presenting: deleteCandidate
        ) { archived in
            Button("Delete Forever", role: .destructive) {
                library.deleteArchivedProject(archived)
                deleteCandidate = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { archived in
            Text("\"\(archived.displayTitle)\" and its characters/locations are removed for good.")
        }
    }

    private func archivedRow(_ archived: ArchivedProject) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(archived.displayTitle)
                    .font(.system(size: settings.scaled(13), weight: .semibold))
                Text(archived.template.subtitle)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text("\(archived.template.beatCount) beats")
                    Text("\(archived.entities.count) characters/locations")
                    Text("archived \(archived.archivedAt.formatted(date: .abbreviated, time: .shortened))")
                }
                .font(.system(size: settings.scaled(9)))
                .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)

            Button {
                library.unarchiveProject(archived)
            } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button(role: .destructive) {
                deleteCandidate = archived
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Delete permanently")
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

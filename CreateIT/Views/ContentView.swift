import SwiftUI
import AppKit

enum BrandPalette {
    // Light, warm writing palette — high contrast, easy on the eyes.
    static let sidebarBackgroundTop = Color(red: 0.96, green: 0.95, blue: 0.92)
    static let sidebarBackgroundBottom = Color(red: 0.92, green: 0.91, blue: 0.87)
    static let sidebarAccent = Color(red: 0.16, green: 0.48, blue: 0.45)

    static let headerBackgroundTop = Color(red: 0.98, green: 0.97, blue: 0.95)
    static let headerBackgroundBottom = Color(red: 0.94, green: 0.93, blue: 0.90)

    // Surfaces are dark-on-light now: subtle black tints instead of white.
    static let surface = Color.black.opacity(0.04)
    static let surfaceBorder = Color.black.opacity(0.10)
    static let softBorder = Color.black.opacity(0.07)

    // MARK: Night mode variants
    // When night mode is ON these replace the light values above so the
    // whole app reads correctly in the dark — backgrounds go dark and
    // surfaces/borders flip to white tints.

    static let sidebarBackgroundTopDark = Color(red: 0.16, green: 0.16, blue: 0.18)
    static let sidebarBackgroundBottomDark = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let headerBackgroundTopDark = Color(red: 0.18, green: 0.18, blue: 0.20)
    static let headerBackgroundBottomDark = Color(red: 0.14, green: 0.14, blue: 0.16)

    static let surfaceDark = Color.white.opacity(0.06)
    static let surfaceBorderDark = Color.white.opacity(0.14)
    static let softBorderDark = Color.white.opacity(0.10)

    /// The active palette — pass the app's nightMode flag.
    static func surface(_ night: Bool) -> Color { night ? surfaceDark : surface }
    static func surfaceBorder(_ night: Bool) -> Color { night ? surfaceBorderDark : surfaceBorder }
    static func softBorder(_ night: Bool) -> Color { night ? softBorderDark : softBorder }
    static func sidebarTop(_ night: Bool) -> Color { night ? sidebarBackgroundTopDark : sidebarBackgroundTop }
    static func sidebarBottom(_ night: Bool) -> Color { night ? sidebarBackgroundBottomDark : sidebarBackgroundBottom }
    static func headerTop(_ night: Bool) -> Color { night ? headerBackgroundTopDark : headerBackgroundTop }
    static func headerBottom(_ night: Bool) -> Color { night ? headerBackgroundBottomDark : headerBackgroundBottom }
}

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var updates: GitHubUpdateService
    @EnvironmentObject private var templateLibrary: TemplateLibraryStore
    @EnvironmentObject private var appSettings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore
    @State private var showAISettings = false
    @State private var showAppSettings = false
    @State private var showUpdates = false
    @State private var showBackupRestore = false
    @State private var showStoryEntities = false
    @State private var didBootstrapUpdates = false
    @State private var showTemplatePanel = true
    @State private var showProjectLoadedToast = false
    @State private var loadedProjectTitle = ""
    @State private var showProjectLoadedPulse = false
    @State private var outlineScrollTargetBeatKey: String?
    /// Temporarily suppresses change detection while a project is loading.
    @State private var suppressUnsavedAlert = false

    /// Animation key for the collaborator notification banner — a simple
    /// String so the compiler doesn't choke on the nested optional chain.
    private var collabBannerKey: String {
        guard let remote = sync.pendingRemoteForOpenProject else { return "none" }
        return "\(remote.template.updatedAt.timeIntervalSince1970)"
    }

    var body: some View {
        VStack(spacing: 0) {
            topNavigationHeader
                .frame(maxWidth: .infinity)

            Divider()

            HStack(spacing: 0) {
                if showTemplatePanel {
                    expandedSidebarRail
                        .frame(width: 280)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                } else {
                    collapsedSidebarRail
                        .frame(width: 64)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }

                Divider()
                    .transition(.opacity)

                mainContent
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(.easeInOut(duration: 0.24), value: showTemplatePanel)
        .sheet(isPresented: $showAISettings) {
            AISettingsView()
                .frame(minWidth: 500, minHeight: 400)
        }
        .sheet(isPresented: $showAppSettings) {
            AppSettingsView()
                .environmentObject(appSettings)
        }
        .sheet(isPresented: $showUpdates) {
            UpdateCenterView()
        }
        .sheet(isPresented: $showBackupRestore) {
            BackupRestoreView()
                .frame(minWidth: 450, minHeight: 350)
        }
        .sheet(isPresented: $showStoryEntities) {
            StoryEntitiesView()
        }
        .overlay(alignment: .bottom) {
            bottomOverlayContent
        }
        .animation(.easeInOut(duration: 0.24), value: updates.pendingUpdateAnnouncement?.tagName)
        // Apple-style notification banner — slides in at the top-right
        // when a collaborator changes something on the open project.
        .overlay(alignment: .topTrailing) {
            CollabNotificationBanner()
        }
        .animation(.easeInOut(duration: 0.25), value: collabBannerKey)
        .onChange(of: templateLibrary.projectOpenToken) { _, _ in
            guard let template = templateLibrary.selectedTemplate else { return }
            loadedProjectTitle = template.displayTitle
            // Suppress the unsaved-changes alert briefly while a project loads.
            suppressUnsavedAlert = true
            withAnimation(.easeInOut(duration: 0.2)) {
                showProjectLoadedToast = true
                showProjectLoadedPulse = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showProjectLoadedToast = false
                    showProjectLoadedPulse = false
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                suppressUnsavedAlert = false
            }
        }
        // Watch ALL wizard content fields for changes and trigger auto-save.
        // Previously only scenes.count was watched — editing a scene's
        // summary/title/scriptText (the most common edit!) never triggered a
        // save, so collaborated projects never auto-pushed the change.
        .onChange(of: wizard.projectTitle) { _, _ in if !suppressUnsavedAlert { wizard.scheduleChangeDetection() } }
        .onChange(of: wizard.logline) { _, _ in if !suppressUnsavedAlert { wizard.scheduleChangeDetection() } }
        .onChange(of: wizard.plot) { _, _ in if !suppressUnsavedAlert { wizard.scheduleChangeDetection() } }
        .onChange(of: wizard.entries) { _, _ in if !suppressUnsavedAlert { wizard.scheduleChangeDetection() } }
        .onChange(of: wizard.scenes) { _, _ in if !suppressUnsavedAlert { wizard.scheduleChangeDetection() } }
        .onChange(of: wizard.selectedGenres) { _, _ in if !suppressUnsavedAlert { wizard.scheduleChangeDetection() } }
        .task {
            guard !didBootstrapUpdates else { return }
            didBootstrapUpdates = true
            await updates.refresh()
        }
        // Auto-save covers persistence; flush any pending changes when the
        // window closes or the step changes instead of prompting.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
            if wizard.hasUnsavedChanges {
                templateLibrary.saveCurrent(from: wizard)
            }
        }
        .onChange(of: wizard.step) { _, _ in
            if wizard.hasUnsavedChanges {
                templateLibrary.saveCurrent(from: wizard)
            }
        }
    }

    private var topNavigationHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 10) {
                Image("CreateITLogoV2")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.20), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text("CreateIT")
                        .font(.system(size: settings.scaled(24), weight: .heavy, design: .rounded))
                    Text("Story Workspace by MPC")
                        .font(.system(size: settings.scaled(8), weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .frame(width: 200, alignment: .leading)

            Spacer(minLength: 10)

            StepIndicator()

            Spacer(minLength: 8)

            HStack(spacing: 10) {
                // Refresh — MANUAL sync. No background polling anymore;
                // collaborator changes only arrive when this is pressed.
                CollabRefreshButton()

                // AI — icon button, green tint when connected.
                Button {
                    showAISettings = true
                } label: {
                    Image(systemName: aiSymbol)
                        .font(.system(size: settings.scaled(14), weight: .medium))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(aiHelp)
                .foregroundStyle(aiConnected ? .green : .secondary)

                // Account — icon button (matches the others).
                AccountStatusIconButton()

                // Settings gear — icon button, last.
                Button {
                    showAppSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: settings.scaled(14), weight: .medium))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Settings — text size and more")
            }
            .padding(.top, 1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            LinearGradient(
                colors: [
                    BrandPalette.headerTop(settings.nightMode),
                    BrandPalette.headerBottom(settings.nightMode)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing)
        )
        .overlay(
            Divider()
                .opacity(0.0)
        )
        .overlay(
            Rectangle()
                .fill(BrandPalette.softBorder(settings.nightMode))
                .frame(height: 1),
            alignment: .bottom
        )
    }

    private var expandedSidebarRail: some View {
        VStack(alignment: .leading, spacing: 10) {
            sidebarHeader(expanded: true)

            TemplateLibrarySidebarView()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    BrandPalette.sidebarTop(settings.nightMode),
                                    BrandPalette.sidebarBottom(settings.nightMode)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(BrandPalette.surfaceBorder(settings.nightMode))
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.10), radius: 12, x: 0, y: 6)

            sidebarUpdatesCard(expanded: true)

            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var collapsedSidebarRail: some View {
        VStack(spacing: 8) {
            sidebarHeader(expanded: false)

            VStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.24)) {
                        showTemplatePanel = true
                    }
                } label: {
                        sidebarIconTile(
                            systemImage: "sidebar.left",
                            title: "Open",
                            subtitle: "Projects",
                            compact: true,
                            isSelected: false)
                }
                .buttonStyle(.plain)

                Button {
                    templateLibrary.startNewDraft(with: wizard)
                } label: {
                    sidebarIconTile(
                        systemImage: "plus",
                        title: "New",
                        subtitle: "Draft",
                        compact: true,
                        isSelected: false)
                }
                .buttonStyle(.plain)
            }

            Divider()

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(templateLibrary.templates) { template in
                        Button {
                            templateLibrary.open(template, into: wizard)
                        } label: {
                            sidebarIconTile(
                                systemImage: "doc.text",
                                title: template.initials,
                                subtitle: template.displayTitle,
                                compact: true,
                                isSelected: templateLibrary.selectedTemplateID == template.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }

            Divider()

            VStack(spacing: 8) {
                Button {
                    showUpdates = true
                } label: {
                    sidebarIconTile(
                        systemImage: "clock.arrow.circlepath",
                        title: "Updates",
                        subtitle: updates.isUpdateAvailable ? "New available" : "Release notes",
                        compact: true,
                        isSelected: updates.isUpdateAvailable)
                }
                .buttonStyle(.plain)

                Text("Version \(AppInfo.displayVersion)")
                    .font(.system(size: settings.scaled(10), weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .padding(.horizontal, 6)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            LinearGradient(
                colors: [
                    BrandPalette.sidebarTop(settings.nightMode),
                    BrandPalette.sidebarBottom(settings.nightMode)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing)
        )
        .overlay(
            Rectangle()
                .fill(BrandPalette.surfaceBorder(settings.nightMode))
                .frame(width: 1),
            alignment: .trailing
        )
    }

    private func sidebarHeader(expanded: Bool) -> some View {
        HStack {
            if !expanded {
                Image(systemName: "sidebar.left")
                    .font(.system(size: settings.scaled(10), weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
            }
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.24)) {
                    showTemplatePanel.toggle()
                }
            } label: {
                Image(systemName: expanded ? "chevron.left" : "chevron.right")
                    .font(.system(size: settings.scaled(10), weight: .bold))
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, expanded ? 4 : 2)
        .padding(.top, expanded ? 2 : 0)
        .padding(.bottom, expanded ? 4 : 0)
    }

    /// The bottom overlay: update announcement + project-loaded toast.
    /// Extracted into its own computed property so the compiler can
    /// type-check the body in reasonable time.
    @ViewBuilder
    private var bottomOverlayContent: some View {
        VStack(spacing: 8) {
            // Update announcement — shown automatically when a background
            // check finds a newer release.
            if let announcement = updates.pendingUpdateAnnouncement {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: settings.scaled(14), weight: .semibold))
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update available: \(announcement.tagName)")
                            .font(.system(size: settings.scaled(12), weight: .semibold))
                        Text("You're on \(AppInfo.displayVersion). Open Updates to install.")
                            .font(.system(size: settings.scaled(10)))
                            .foregroundStyle(.secondary)
                    }
                    Button("View") {
                        updates.consumeUpdateAnnouncement()
                        showUpdates = true
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Button {
                        updates.consumeUpdateAnnouncement()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: settings.scaled(10), weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.black.opacity(0.88)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.4)))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if showProjectLoadedToast {
                Text("Loaded \(loadedProjectTitle)")
                    .font(.system(size: settings.scaled(12), weight: .medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.black.opacity(0.84)))
                    .foregroundStyle(.white)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 14)
    }

    private var mainContent: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        stepContent
                            .padding(.horizontal, 20)
                            .padding(.vertical, 16)
                            // Scenes step fills the container width; other steps stay at 800pt.
                            // Overflowing scene lanes scroll horizontally inside the lane itself.
                            .frame(maxWidth: wizard.step == .outline ? .infinity : 800)
                            .frame(maxWidth: .infinity)
                    }
                    .onChange(of: outlineScrollTargetBeatKey) { _, value in
                        guard let value else { return }
                        withAnimation(.easeInOut(duration: 0.22)) {
                            proxy.scrollTo(value, anchor: .top)
                        }
                        DispatchQueue.main.async {
                            outlineScrollTargetBeatKey = nil
                        }
                    }
                }
                Divider()
                footer
            }
            if showProjectLoadedPulse {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                BrandPalette.sidebarAccent.opacity(0.10),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .center))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(BrandPalette.sidebarAccent.opacity(0.28), lineWidth: 1.5)
                    )
                    .padding(12)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showProjectLoadedPulse)
    }

    private func sidebarIconTile(systemImage: String, title: String, subtitle: String, compact: Bool, isSelected: Bool) -> some View {
        VStack(spacing: compact ? 5 : 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? BrandPalette.sidebarAccent.opacity(0.22) : BrandPalette.surface(settings.nightMode))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isSelected ? BrandPalette.sidebarAccent.opacity(0.55) : BrandPalette.surfaceBorder(settings.nightMode))
                    )

                Image(systemName: systemImage)
                    .font(.system(size: compact ? 15 : 18, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .frame(width: compact ? 34 : 40, height: compact ? 34 : 40)

            if compact {
                Text(title)
                    .font(.system(size: settings.scaled(10), weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            } else {
                Text(title)
                    .font(.system(size: settings.scaled(10), weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)

                Text(subtitle)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, compact ? 6 : 8)
        .padding(.horizontal, compact ? 4 : 6)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: compact ? 16 : 18, style: .continuous)
                .fill(isSelected ? BrandPalette.sidebarAccent.opacity(0.10) : Color.clear)
        )
    }

    private func sidebarUpdatesCard(expanded: Bool) -> some View {
        Button {
            showUpdates = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(updates.isUpdateAvailable ? BrandPalette.sidebarAccent.opacity(0.20) : BrandPalette.surface(settings.nightMode))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(updates.isUpdateAvailable ? BrandPalette.sidebarAccent.opacity(0.55) : BrandPalette.surfaceBorder(settings.nightMode))
                            )

                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: settings.scaled(16), weight: .semibold))
                            .foregroundStyle(updates.isUpdateAvailable ? Color.accentColor : Color.secondary)
                    }
                    .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("Updates")
                                .font(.system(size: settings.scaled(11), weight: .semibold))
                                .foregroundStyle(.primary)
                            if updates.isUpdateAvailable {
                                Text("NEW")
                                    .font(.system(size: settings.scaled(10), weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                                    .foregroundStyle(.orange)
                            }
                        }

                        Text("See recent changes and release notes")
                            .font(.system(size: settings.scaled(10)))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.system(size: settings.scaled(10), weight: .bold))
                        .foregroundStyle(.secondary)
                }

                Text("Version \(AppInfo.displayVersion)")
                    .font(.system(size: settings.scaled(10), weight: .regular))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, expanded ? 14 : 10)
            .padding(.vertical, expanded ? 12 : 10)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(BrandPalette.surface(settings.nightMode))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(BrandPalette.surfaceBorder(settings.nightMode))
            )
        }
        .buttonStyle(.plain)
    }

    private var aiConnected: Bool { ai.isConfigured }

    private var aiSymbol: String {
        if aiConnected, !ai.model.isEmpty {
            return "brain.head.profile"
        }
        return "brain"
    }

    private var aiHelp: String {
        if aiConnected, !ai.model.isEmpty {
            return "\(ai.baseURL) - \(ai.model)"
        }
        return "Connect a local LLM server"
    }

    // MARK: Step content

    /// Whether the read-only lock applies to the open project.
    /// The ORIGINATOR (owner) of a collaborated project is NEVER locked —
    /// they can edit freely. Local-only projects are also unlocked.
    /// Only collaborators (invitees) get the read-only + Edit gate.
    ///
    /// IMPORTANT: the owner check is INLINE, not `isOwnerOfOpenProject()`.
    /// That helper silently returned false whenever the remote list hadn't
    /// loaded yet (owner is nil on a stale/empty list), which locked the
    /// OWNER out of their own project — "can't make changes as the
    /// creator". We only lock when we can positively identify the owner
    /// as SOMEONE ELSE; unknown owner = unlocked (fail open).
    private var readOnlyLocked: Bool {
        guard let remoteID = sync.openProjectRemoteID else { return false }
        guard let me = sync.account?.user else { return false }
        // Owner positively known and it's not me → collaborator → lock.
        if let owner = sync.remoteProjects.first(where: { $0.id == remoteID })?.owner {
            return owner.id != me.id
        }
        // Owner unknown (list not loaded / field missing) → fail OPEN so
        // the creator is never locked out.
        return false
    }

    @ViewBuilder
    private var stepContent: some View {
        // v3: content is READ-ONLY until the user clicks Edit — EXCEPT
        // for the project's originator, who edits freely.
        // The Edit/Save & Done controls live in the footer so they're
        // always reachable, even while the content is locked.
        stepBody
            .allowsHitTesting(!readOnlyLocked || settings.collabEditMode)
            .opacity((!readOnlyLocked || settings.collabEditMode) ? 1 : 0.85)
    }

    @ViewBuilder
    private var stepBody: some View {
        switch wizard.step {
        case .structure: StructureStepView()
        case .format:    FormatStepView()
        // Legacy saved state may land on .genreMode — show the combined page.
        case .genreMode: GenreStepView()
        case .genre:     GenreStepView()
        case .plot:      PlotStepView()
        case .template:  TemplateStepView()
        case .outline:   OutlineStepView(scrollTargetBeatKey: $outlineScrollTargetBeatKey)
        case .finalDraft: FinalDraftStepView()
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if wizard.step != .structure {
                Button {
                    wizard.back()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
            }
            Spacer()
            footerHint
                .lineLimit(1)
                .truncationMode(.tail)
                .minimumScaleFactor(0.85)
            Spacer()

            // Edit / Save & Done — the ONLY way into edit mode for
            // COLLABORATORS. The project's originator (owner) and
            // local-only projects skip the gate entirely.
            if readOnlyLocked {
                editModeControls
            }

            if wizard.step == .plot {
                Button {
                    wizard.forceNext()
                } label: {
                    Label("Generate Beats", systemImage: "chevron.right")
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            } else if wizard.step == .template {
                Button {
                    wizard.next()
                } label: {
                    Label("Continue to Scenes", systemImage: "chevron.right")
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            } else if wizard.step == .outline {
                Button {
                    wizard.forceNext()
                } label: {
                    Label("Open Final Draft", systemImage: "chevron.right")
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    /// The Edit / Save & Done controls. Shown for ALL projects.
    /// Collaborated projects also claim/release the edit lock so only
    /// one collaborator edits at a time.
    @ViewBuilder
    private var editModeControls: some View {
        let remoteID = sync.openProjectRemoteID
        let lockedByOther = remoteID.map { sync.editLockedByOther(remoteID: $0) } ?? false
        let info = remoteID.flatMap { sync.loadVersionInfo(remoteID: $0) }

        if settings.collabEditMode {
            HStack(spacing: 6) {
                if let info {
                    Text("v\(info.version) b\(info.build)")
                        .font(.system(size: settings.scaled(9), weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Label("EDITING", systemImage: "pencil")
                    .font(.system(size: settings.scaled(9), weight: .medium))
                    .foregroundStyle(.green)
                Button {
                    settings.collabEditMode = false
                    if let remoteID {
                        sync.releaseEditLock(remoteID: remoteID)
                    }
                    templateLibrary.saveCurrent(from: wizard)
                } label: {
                    Label("Save & Done", systemImage: "checkmark.circle.fill")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .help("Save your changes and return to read-only — the build bumps")
            }
        } else if let remoteID, lockedByOther, let info {
            HStack(spacing: 6) {
                Label("Read-only — \(info.editLockByName ?? "collaborator") is editing",
                      systemImage: "lock.fill")
                    .font(.system(size: settings.scaled(9), weight: .medium))
                    .foregroundStyle(.orange)
                Text("Wait for \(info.editLockByName ?? "them") to finish")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.secondary)
            }
        } else {
            HStack(spacing: 6) {
                if let info {
                    Text("v\(info.version) b\(info.build)")
                        .font(.system(size: settings.scaled(9), weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Label("Read-only", systemImage: "lock.open")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.secondary)
                Button {
                    settings.collabEditMode = true
                    if let remoteID {
                        sync.claimEditLock(remoteID: remoteID)
                    }
                } label: {
                    Label("Edit", systemImage: "pencil.circle")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Make changes — Save & Done returns to read-only")
            }
        }
    }

    @ViewBuilder
    private var footerHint: some View {
        switch wizard.step {
        case .structure where wizard.structure == nil:
            Text("Pick a structure to begin").foregroundStyle(.secondary).font(.system(size: settings.scaled(12)))
        case .format where !wizard.canAdvance:
            Text("Choose a medium and a runtime").foregroundStyle(.secondary).font(.system(size: settings.scaled(12)))
        case .template where wizard.beats.isEmpty:
            Text("Create beats before moving on").foregroundStyle(.secondary).font(.system(size: settings.scaled(12)))
        case .template:
            Text("Move into Scenes once the beats feel right").foregroundStyle(.secondary).font(.system(size: settings.scaled(12)))
        case .genre where !wizard.canAdvance:
            Text(wizard.genreMode == nil
                 ? "Pick a selection mode, then choose your genre(s)"
                 : "Select your genre(s) to continue").foregroundStyle(.secondary).font(.system(size: settings.scaled(12)))
        case .outline:
            Text("Edit scenes, add new ones, then open Final Draft when you're ready").foregroundStyle(.secondary).font(.system(size: settings.scaled(12)))
        case .finalDraft:
            Text("Export or open your Final Draft file from here").foregroundStyle(.secondary).font(.system(size: settings.scaled(12)))
        default:
            EmptyView()
        }
    }

}

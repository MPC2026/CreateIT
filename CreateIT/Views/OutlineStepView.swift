import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct OutlineStepView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var templateLibrary: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore
    @Binding private var scrollTargetBeatKey: String?
    @State private var showCopiedToast = false
    @State private var isDraftingScenes = false
    @State private var sceneDraftStatus: String?
    @State private var sceneDraftError: String?
    @State private var draggedSceneID: UUID?
    @State private var hoveredSceneID: UUID?
    @State private var activeSceneID: UUID?
    @State private var activeSceneAIDraftID: UUID?
    @State private var beatElement: BeatElement = .card
    @State private var includeGuidance = true
    @State private var collapsedBeatKeys: Set<String> = []
    @State private var editingScene: SceneOutlineScene?
    /// The standalone window presenting the scene card. A real NSWindow we
    /// own — sheets kept clipping the header/footer on small screens
    /// (MacBook Neo) no matter how the sheet was sized.
    @State private var sceneWindow: NSWindow?
    /// Scene awaiting delete confirmation.
    @State private var scenePendingDelete: SceneOutlineScene?
    @State private var showDeleteConfirmation = false
    @State private var showStoryClock = false
    @State private var showNotes = false
    @State private var showStoryEntities = false

    /// Scene board layout option. Option 1 = card board (current),
    /// Option 2 = beat-sheet infographic (compact icon tiles per beat).
    @AppStorage("scenes.boardLayoutOption") private var boardLayoutOption: Int = 1

    /// Which tab is showing on the Scenes page: the scene board, the
    /// Characters list, or the Locations list.
    private enum ScenePageTab: Hashable {
        case scenes, characters, locations
    }
    @State private var scenePageTab: ScenePageTab = .scenes

    init(scrollTargetBeatKey: Binding<String?> = .constant(nil)) {
        _scrollTargetBeatKey = scrollTargetBeatKey
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 16) {
                StepHeader(
                    eyebrow: "Step 6",
                    title: "Scenes",
                    subtitle: "Browse and edit individual scenes. Click a scene card to open it for editing.")
                Spacer(minLength: 16)
                Button {
                    showStoryClock = true
                } label: {
                    Label("Story Clock", systemImage: "clock.arrow.2.circlepath")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(wizard.scenes.isEmpty)
                .help("View all scenes on a story clock for pacing check & balance")

                ClearArchiveControls(target: .scenes)
                scenesExportMenu
            }

            sceneProgressBar

            // Declined changes sent back by a collaborator — the originator
            // can Force (re-apply their edit) or Remove (keep the decline).
            DeclinedChangesPanel()

            summaryChips

            HStack(spacing: 10) {
                Button {
                    draftScenesWithAI()
                } label: {
                    if isDraftingScenes {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(sceneButtonLabel)
                        }
                    } else {
                        Label("Draft Scene List with AI", systemImage: "sparkles")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isDraftingScenes || !ai.isConfigured || wizard.beats.isEmpty || !wizard.hasPlot)

                Button {
                    wizard.seedSceneOutlineFromBeats(replacing: true)
                    wizard.normalizeSceneOutline()
                    sceneDraftStatus = "Scene outline refreshed from beats."
                    sceneDraftError = nil
                } label: {
                    Label("Sync from Beats", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.bordered)
                .disabled(wizard.beats.isEmpty)

                Spacer()

                // Layout switcher — compact icon toggle, right-aligned with the actions.
                HStack(spacing: 0) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: settings.scaled(10), weight: .semibold))
                        .frame(width: 26, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(boardLayoutOption == 1 ? Color.accentColor : Color.clear))
                        .foregroundStyle(boardLayoutOption == 1 ? .white : .secondary)
                        .contentShape(Rectangle())
                        .onTapGesture { boardLayoutOption = 1 }
                        .help("Card layout")

                    Image(systemName: "rectangle.split.3x1")
                        .font(.system(size: settings.scaled(10), weight: .semibold))
                        .frame(width: 26, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(boardLayoutOption == 2 ? Color.accentColor : Color.clear))
                        .foregroundStyle(boardLayoutOption == 2 ? .white : .secondary)
                        .contentShape(Rectangle())
                        .onTapGesture { boardLayoutOption = 2 }
                        .help("Beat sheet layout")
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.06)))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10)))
            }

            if let sceneDraftError {
                Text(sceneDraftError)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.orange)
            } else if let sceneDraftStatus {
                Text(sceneDraftStatus)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
            }

            // The summary tiles double as the navigation: tapping the
            // Characters or Locations tile switches to that list.
            switch scenePageTab {
            case .scenes:
                if wizard.scenes.isEmpty {
                    emptyState
                } else {
                    boardSummary

                    if boardLayoutOption == 1 {
                        sceneBoard
                    } else {
                        beatSheetBoard
                    }
                }
            case .characters:
                StoryEntitiesList(kind: .character) { scenePageTab = .scenes }
            case .locations:
                StoryEntitiesList(kind: .location) { scenePageTab = .scenes }
            }
        }
        .onAppear {
            if wizard.scenes.isEmpty {
                wizard.seedSceneOutlineFromBeats()
            }
            wizard.normalizeSceneOutline()
        }
        .onChange(of: wizard.beats.map(\.key)) { _, _ in
            if wizard.scenes.isEmpty {
                wizard.seedSceneOutlineFromBeats()
            }
            wizard.normalizeSceneOutline()
        }
        .overlay(alignment: .bottom) {
            if showCopiedToast {
                Text("Outline copied to clipboard")
                    .font(.system(size: settings.scaled(12), weight: .medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.black.opacity(0.8)))
                    .foregroundStyle(.white)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 8)
            }
        }
        // The scene card is presented in a STANDALONE NSWindow (see
        // presentSceneWindow) instead of a .sheet — sheets on small screens
        // (MacBook Neo) clipped the pinned header and footer regardless of
        // sizing modifiers. A window we own is sized exactly once, up front,
        // and nothing can resize it afterwards.
        .onChange(of: editingScene?.id) { _, newID in
            guard let newID,
                  let scene = wizard.scenes.first(where: { $0.id == newID }) else { return }
            presentSceneWindow(for: scene)
        }
        .sheet(isPresented: $showNotes) {
            CollabNotesView()
        }
        .sheet(isPresented: $showStoryClock) {
            StoryClockView()
        }
        .sheet(isPresented: $showStoryEntities) {
            StoryEntitiesView()
        }
        // Safe-delete confirmation for user-added scenes.
        .alert("Delete Scene?", isPresented: $showDeleteConfirmation, presenting: scenePendingDelete) { scene in
            Button("Delete", role: .destructive) {
                if let index = wizard.scenes.firstIndex(where: { $0.id == scene.id }) {
                    removeScene(at: index)
                    // Persist immediately so the deletion survives switching projects.
                    templateLibrary.saveCurrent(from: wizard)
                }
                scenePendingDelete = nil
            }
            Button("Cancel", role: .cancel) {
                scenePendingDelete = nil
            }
        } message: { scene in
            Text("This will remove \(wizard.sceneNumberLabel(for: scene.id)) from the outline. This can't be undone.")
        }
    }

    private var summaryChips: some View {
        HStack(spacing: 8) {
            if let s = wizard.structure { chip(s.rawValue, "rectangle.split.3x1") }
            if let m = wizard.medium { chip(m.rawValue, m.symbol) }
            if let r = wizard.runtime { chip(r.label, "clock") }
            if !wizard.selectedGenres.isEmpty { let genreList = wizard.selectedGenres.joined(separator: ", "); chip(genreList, "tag") }
            Spacer()
        }
    }

    private func chip(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: settings.scaled(10), weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            .foregroundStyle(.tint)
    }

    private var scenesExportMenu: some View {
        Menu {
            Button {
                copyToClipboard()
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }

            Button {
                exportToFile()
            } label: {
                Label("Export…", systemImage: "square.and.arrow.up")
            }
        } label: {
            Label("Save / Export", systemImage: "film.stack")
        }
        .menuStyle(.borderlessButton)
        .buttonStyle(.borderedProminent)
    }

    private var sceneProgressBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(scenesWithContentCount) of \(wizard.scenes.count) scenes drafted")
                    .font(.system(size: settings.scaled(10), weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.18))
                    Capsule().fill(Color.accentColor)
                        .frame(width: geo.size.width * sceneProgressFraction)
                }
            }
            .frame(height: 8)
        }
    }

    private var scenesWithContentCount: Int {
        wizard.scenes.filter { scene in
            let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = scene.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let beatTitle = scene.beatKey.flatMap { key in wizard.beats.first(where: { $0.key == key })?.title } ?? ""
            return !summary.isEmpty || (!title.isEmpty && title != beatTitle)
        }.count
    }

    private var sceneProgressFraction: CGFloat {
        guard !wizard.scenes.isEmpty else { return 0 }
        return CGFloat(scenesWithContentCount) / CGFloat(wizard.scenes.count)
    }

    private var boardSummary: some View {
        HStack(spacing: 10) {
            summaryTile(title: "\(wizard.beats.count)", subtitle: "Beats",
                        systemImage: "square.grid.2x2",
                        tint: Color(red: 0.36, green: 0.48, blue: 0.78))   // slate blue
            summaryTile(title: "\(wizard.scenes.count)", subtitle: "Scenes",
                        systemImage: "text.badge.checkmark",
                        tint: Color(red: 0.28, green: 0.60, blue: 0.55))   // deep teal
            // Count DISTINCT acts (3-act structure = 3, even though Act II is
            // split into 2A/2B lanes for display).
            summaryTile(title: "\(distinctActCount)", subtitle: "Acts",
                        systemImage: "rectangle.split.3x1",
                        tint: Color(red: 0.78, green: 0.45, blue: 0.30))   // terracotta

            // Characters + Locations tiles — clickable, switch to the list.
            // A small arrow badge in the corner signals they're clickable.
            summaryTile(title: "\(templateLibrary.entities(of: .character).count)", subtitle: "Characters",
                        systemImage: "person.2",
                        tint: Color(red: 0.55, green: 0.40, blue: 0.70)) {  // plum
                scenePageTab = .characters
            }
            summaryTile(title: "\(templateLibrary.entities(of: .location).count)", subtitle: "Locations",
                        systemImage: "mappin.and.ellipse",
                        tint: Color(red: 0.30, green: 0.55, blue: 0.70)) {  // steel blue
                scenePageTab = .locations
            }
            Spacer(minLength: 0)
        }
    }

    /// Number of distinct story acts — the 2A/2B split is a display detail,
    /// not a separate act.
    private var distinctActCount: Int {
        Set(wizard.beats.map(\.act)).count
    }

    @ViewBuilder
    private func summaryTile(title: String, subtitle: String, systemImage: String,
                            tint: Color, action: (() -> Void)? = nil) -> some View {
        let tile = HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.14))
                    .frame(width: 28, height: 28)
                Image(systemName: systemImage)
                    .font(.system(size: settings.scaled(12), weight: .semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: settings.scaled(14), weight: .bold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)

            // Clickable indicator — a tinted circular badge with the arrow,
            // clearly visible but not overpowering the card.
            if action != nil {
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.16))
                        .frame(width: 22, height: 22)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(tint)
                }
                .alignmentGuide(.top) { _ in 0 }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 150, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.25), lineWidth: 1))

        if let action {
            Button(action: action) { tile }
                .buttonStyle(.plain)
                .help("Open \(subtitle)")
        } else {
            tile
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("No scenes yet.")
                .font(.system(size: settings.scaled(13)))
            Text("Use the beats to seed the scenes, then edit each scene line directly in the table or ask AI to draft them for you.")
                .font(.system(size: settings.scaled(12)))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("Sync from Beats") {
                    wizard.seedSceneOutlineFromBeats(replacing: true)
                    sceneDraftStatus = "Scene outline refreshed from beats."
                    sceneDraftError = nil
                }
                .buttonStyle(.borderedProminent)

                Button("Add Scene") {
                    addSceneToEnd()
                }
                .buttonStyle(.bordered)
            }
            .disabled(wizard.beats.isEmpty)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }

    private var sceneBoard: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(actSections) { section in
                    actLane(section)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Option 2: Beat-Sheet Infographic Board

    /// Compact icon-tile per scene, like the Save the Cat beat-sheet infographic.
    private struct BeatTile: Identifiable {
        let id = UUID()
        let sceneID: UUID?
        let beatTitle: String
        let act: Int
    }

    /// Option 2 board — one lane per act with a vertical act label bar on the left
    /// and compact beat tiles flowing horizontally, grouped under sequence brackets.
    private var beatSheetBoard: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(actSections) { section in
                    beatSheetLane(section)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
    }

    /// One act lane in the infographic style: horizontal act label capsule + tile strip.
    /// Uses the same readable horizontal label style as Option 1 (no rotated text).
    private func beatSheetLane(_ section: ActSection) -> some View {
        let tint = actLaneColor(for: section.act)

        return VStack(alignment: .leading, spacing: 0) {
            // Act label header — horizontal capsule, same style as Option 1.
            HStack(spacing: 10) {
                Text(section.label.uppercased())
                    .font(.system(size: settings.scaled(13), weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.8)],
                            startPoint: .leading,
                            endPoint: .trailing))
                    .clipShape(Capsule())

                Text("\(section.beats.count) beats")
                    .font(.system(size: settings.scaled(10), weight: .medium))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Tile strip — beats with their scene tiles, grouped with sequence labels.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(section.beats) { beat in
                        beatSheetBeatGroup(beat, tint: tint)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 150)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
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
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(tint.opacity(0.15)))
    }

    /// One beat group: sequence bracket label on top + row of scene tiles.
    private func beatSheetBeatGroup(_ beat: BeatTemplate, tint: Color) -> some View {
        let sceneIDs = wizard.scenes
            .filter { $0.beatKey == beat.key }
            .sorted { $0.beatSceneNumber < $1.beatSceneNumber }
            .map(\.id)

        return VStack(alignment: .leading, spacing: 6) {
            // Sequence bracket label — "── Setup ──" style.
            HStack(spacing: 6) {
                Rectangle()
                    .fill(Color.secondary.opacity(0.4))
                    .frame(width: 14, height: 1)
                Text(beat.title)
                    .font(.system(size: settings.scaled(10), weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Rectangle()
                    .fill(Color.secondary.opacity(0.4))
                    .frame(width: 14, height: 1)
            }
            .frame(maxWidth: .infinity)

            // Scene tiles for this beat — compact squares like the infographic.
            HStack(spacing: 6) {
                if sceneIDs.isEmpty {
                    beatSheetTile(placeholder: true, tint: tint) {
                        addScene(toBeat: beat)
                    }
                } else {
                    ForEach(sceneIDs, id: \.self) { sceneID in
                        if let index = sceneIndex(for: sceneID) {
                            beatSheetTile(placeholder: false, tint: tint) {
                                selectScene(sceneID)
                            }
                        }
                    }
                }
            }
        }
    }

    /// A compact square tile — icon-style placeholder or scene preview.
    private func beatSheetTile(placeholder: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(placeholder ? Color.white.opacity(0.03) : tint.opacity(0.10))
                .frame(width: 64, height: 64)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            placeholder
                                ? AnyShapeStyle(Color.secondary.opacity(0.25))
                                : AnyShapeStyle(tint.opacity(0.35)),
                            lineWidth: 1))
                .overlay(
                    placeholder
                        ? AnyView(
                            Image(systemName: "plus")
                                .font(.system(size: settings.scaled(12), weight: .medium))
                                .foregroundStyle(.secondary))
                        : AnyView(
                            Image(systemName: "film")
                                .font(.system(size: settings.scaled(14)))
                                .foregroundStyle(tint.opacity(0.8))))
        }
        .buttonStyle(.plain)
        .help(placeholder ? "Add scene" : "Open scene")
    }

    // MARK: - Act Lane (index-card board layout)

    /// Calm, readable lane colors per act lane — muted tones that read well
    /// on the light palette without shouting.
    /// Lane ids: 1 = Act 1, 2 = Act 2A, 3 = Act 2B, 4 = Act 3 (3-act structure).
    private func actLaneColor(for lane: Int) -> Color {
        switch lane {
        case 1: return Color(red: 0.36, green: 0.48, blue: 0.78)   // slate blue
        case 2: return Color(red: 0.78, green: 0.45, blue: 0.30)   // terracotta
        case 3: return Color(red: 0.28, green: 0.60, blue: 0.55)   // deep teal
        case 4: return Color(red: 0.52, green: 0.62, blue: 0.28)   // olive
        default: return Color(red: 0.50, green: 0.50, blue: 0.55)  // gray fallback
        }
    }

    /// One horizontal act lane: horizontal act label header on top, beat columns below.
    /// The label sits above the columns so it's fully readable (no rotated text).
    private func actLane(_ section: ActSection) -> some View {
        let tint = actLaneColor(for: section.act)

        return VStack(alignment: .leading, spacing: 0) {
            // Act label header — horizontal, fully readable, with an Add Scene button.
            HStack(spacing: 10) {
                Text(section.label.uppercased())
                    .font(.system(size: settings.scaled(13), weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.8)],
                            startPoint: .leading,
                            endPoint: .trailing))
                    .clipShape(Capsule())

                Text("\(section.beats.count) beats")
                    .font(.system(size: settings.scaled(10), weight: .medium))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                // Add Scene to this act — creates a free-floating scene in the act
                // that can be dragged into any beat column.
                Button {
                    addSceneToAct(section)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: settings.scaled(10), weight: .semibold))
                        Text("Add Scene")
                            .font(.system(size: settings.scaled(10), weight: .medium))
                    }
                    .foregroundStyle(tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(tint.opacity(0.15)))
                }
                .buttonStyle(.plain)
                .help("Add a scene to \(section.label) — drag it into any beat column")
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Beat columns for this act — laid out in a horizontal strip.
            // Each beat column widens when it has more than 3 scenes (multiple
            // stacked sub-columns); if the strip overflows the lane, it scrolls sideways.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(section.beats) { beat in
                        beatColumn(beat, tint: tint)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }

            // Free-floating (unassigned) scenes for this act — drag these into beat columns.
            let unassigned = wizard.scenes
                .enumerated()
                .filter { $0.element.act == section.act && $0.element.beatKey == nil }
            if !unassigned.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Unassigned — drag into a beat column")
                        .font(.system(size: settings.scaled(9), weight: .medium))
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(unassigned, id: \.element.id) { offset, scene in
                                sceneIndexCard(scene, tint: tint, index: offset)
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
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
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(tint.opacity(0.18))
        )
    }

    /// Adds a free-floating scene to the act (no beat assigned yet).
    private func addSceneToAct(_ section: ActSection) {
        let newScene = SceneOutlineScene(
            act: section.act,
            beatKey: nil,
            beatSceneNumber: 1,
            title: "New Scene",
            summary: "")
        wizard.scenes.append(newScene)
        sceneDraftStatus = "Added a scene to \(section.label). Drag it into a beat column."
        sceneDraftError = nil
    }

    /// One beat column: title header + stacked scene cards.
    /// Scenes stack up to 3 per column; overflow flows into a continuation column
    /// (same beat, no new category label).
    private func beatColumn(_ beat: BeatTemplate, tint: Color) -> some View {
        let sceneIDs = wizard.scenes
            .filter { $0.beatKey == beat.key }
            .sorted { $0.beatSceneNumber < $1.beatSceneNumber }
            .map(\.id)

        // Chunk scenes into groups of 3 for the stacking rule.
        let chunks = stride(from: 0, to: sceneIDs.count, by: 3).map {
            Array(sceneIDs[$0..<min($0 + 3, sceneIDs.count)])
        }

        // Column width: 178pt for a single stack; widen when there are more
        // than 3 scenes so each sub-column of 3 gets its own width.
        let columnWidth: CGFloat = 178
        let totalWidth = columnWidth * CGFloat(max(chunks.count, 1))
            + 8 * CGFloat(max(chunks.count - 1, 0))

        return VStack(alignment: .leading, spacing: 8) {
            // Beat title header — wraps to two lines so long titles stay readable.
            HStack(alignment: .top, spacing: 6) {
                Text(beat.title)
                    .font(.system(size: settings.scaled(12), weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(sceneIDs.count)")
                    .font(.system(size: settings.scaled(9), weight: .bold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(tint.opacity(0.18)))
            }
            .frame(width: totalWidth, alignment: .leading)
            .frame(minHeight: 32, alignment: .topLeading)

            // Scene cards — stacked in chunks of 3, overflow continues in a new column.
            if sceneIDs.isEmpty {
                Button {
                    addScene(toBeat: beat)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: settings.scaled(12), weight: .semibold))
                        Text("Add scene")
                            .font(.system(size: settings.scaled(9)))
                    }
                    .foregroundStyle(.secondary)
                    .frame(width: columnWidth)
                    .frame(height: 74)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4])))
                }
                .buttonStyle(.plain)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(chunks.enumerated()), id: \.offset) { _, chunk in
                        VStack(spacing: 8) {
                            ForEach(chunk, id: \.self) { sceneID in
                                if let index = sceneIndex(for: sceneID) {
                                    sceneIndexCard(wizard.scenes[index], tint: tint, index: index)
                                }
                            }
                        }
                        .frame(width: columnWidth)
                    }
                }
            }
        }
        .frame(width: totalWidth, alignment: .leading)
    }

    /// A scene counts as "user added" when it has no written summary and still
    /// carries the generic placeholder title — i.e. it was created via Add Scene
    /// and never written. Original seeded scenes always have summaries.
    private func isUserAddedScene(_ scene: SceneOutlineScene) -> Bool {
        let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = scene.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let beatTitle = scene.beatKey.flatMap { key in
            wizard.beats.first(where: { $0.key == key })?.title
        } ?? ""
        let genericTitle = title.isEmpty
            || title.caseInsensitiveCompare("New Scene") == .orderedSame
            || title.caseInsensitiveCompare("Scene \(scene.beatSceneNumber)") == .orderedSame
            || (!beatTitle.isEmpty
                && title.caseInsensitiveCompare("\(beatTitle), Scene \(scene.beatSceneNumber)") == .orderedSame)
        return summary.isEmpty && genericTitle
    }

    /// A compact index-card style scene tile.
    private func sceneIndexCard(_ scene: SceneOutlineScene, tint: Color, index: Int) -> some View {
        let isActive = activeSceneID == scene.id
        let summaryPreview = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let collabChange = sync.change(forItem: scene.id.uuidString)

        return VStack(alignment: .leading, spacing: 6) {
        Button {
            selectScene(scene.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(wizard.sceneNumberLabel(for: scene.id))
                        .font(.system(size: settings.scaled(9), weight: .bold))
                        .foregroundStyle(tint)
                    Spacer(minLength: 0)
                    // Corner notification dot — like an Apple badge. The
                    // actual change review lives INSIDE the scene edit
                    // window, not on the card.
                    if let collabChange {
                        Circle()
                            .fill(.orange)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
                            .help(collabChange.kind == .added
                                  ? "Collaborator added this scene"
                                  : "Collaborator changed this scene — click to review")
                    }
                    // NOTES icon — open notes on this scene, or add one.
                    if sync.hasOpenNotes(forItem: scene.id.uuidString) {
                        Button {
                            showNotes = true
                        } label: {
                            Image(systemName: "note.text")
                                .font(.system(size: settings.scaled(9)))
                                .foregroundStyle(.orange)
                                .padding(3)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("\(sync.openNotes(forItem: scene.id.uuidString).count) open note(s) on this scene")
                    }
                    AddNoteButton(section: "scenes",
                                  itemKey: scene.id.uuidString,
                                  itemLabel: wizard.sceneNumberLabel(for: scene.id),
                                  compact: true)
                    // Delete button — only for scenes the user added (empty summary
                    // and generic title), so original seeded scenes can't be deleted here.
                    // Shows a confirmation alert before removing.
                    if isUserAddedScene(scene) {
                        Button(role: .destructive) {
                            scenePendingDelete = scene
                            showDeleteConfirmation = true
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: settings.scaled(11)))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Delete this scene")
                        .opacity(hoveredSceneID == scene.id ? 1 : 0)
                    } else if !summaryPreview.isEmpty {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: settings.scaled(8)))
                            .foregroundStyle(.tertiary)
                    }
                }

                // Scene title — only shown when it differs from the generic
                // "Scene N" / "BEAT — Scene N" placeholder, so cards don't
                // repeat the scene number twice (the card header already
                // shows "Scene N"). The beat — scene title lives in the
                // EDIT window only.
                let trimmedTitle = scene.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let beatTitle = scene.beatKey.flatMap { key in
                    wizard.beats.first(where: { $0.key == key })?.title
                } ?? ""
                let displayNumber = wizard.displaySceneNumber(for: scene.id)
                let isGenericTitle = trimmedTitle.isEmpty
                    || trimmedTitle == "New Scene"
                    || trimmedTitle.range(of: "^Scene \\d+$", options: .regularExpression) != nil
                    || trimmedTitle.range(of: "^.+ — Scene \\d+$", options: .regularExpression) != nil
                    || (!beatTitle.isEmpty
                        && trimmedTitle.caseInsensitiveCompare("\(beatTitle), Scene \(scene.beatSceneNumber)") == .orderedSame)
                if !isGenericTitle {
                    Text(trimmedTitle)
                        .font(.system(size: settings.scaled(10), weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(summaryPreview.isEmpty ? "Tap to write…" : summaryPreview)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(summaryPreview.isEmpty ? .tertiary : .secondary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(minHeight: 100, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? tint.opacity(0.16) : (settings.nightMode ? Color.white.opacity(0.06) : Color.black.opacity(0.03))))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        collabChange != nil ? Color.orange : (isActive ? tint : tint.opacity(0.22)),
                        lineWidth: collabChange != nil ? 1.5 : (isActive ? 1.5 : 1)))
        }
        .buttonStyle(.plain)
        .onDrag {
            draggedSceneID = scene.id
            return NSItemProvider(object: scene.id.uuidString as NSString)
        }
        .onDrop(of: [UTType.text], delegate: SceneAssignDropDelegate(
            targetSceneID: scene.id,
            draggedSceneID: $draggedSceneID,
            scenes: $wizard.scenes,
            normalize: { wizard.normalizeSceneOutline() }
        ))
        .onHover { hovering in
            if hovering {
                hoveredSceneID = scene.id
            } else if hoveredSceneID == scene.id {
                hoveredSceneID = nil
            }
        }
        }
    }

    private var beatTableHeader: some View {
        HStack(spacing: 12) {
            Text("Scene")
                .frame(width: 64, alignment: .leading)
            Text("Beat")
                .frame(width: 220, alignment: .leading)
            Text("Description")
            Spacer(minLength: 0)
        }
        .font(.system(size: settings.scaled(10), weight: .semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.9)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }

    private func actHeader(_ section: ActSection) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(laneColor(for: section.act))
                .frame(width: 6, height: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(section.label)
                    .font(.system(size: settings.scaled(15), weight: .bold))
                Text("\(section.beats.count) beats")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(section.mediumLabel)
                .font(.system(size: settings.scaled(10), weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func beatSection(_ beat: BeatTemplate) -> some View {
        let sceneIDs = sceneIDs(for: beat)
        let current = sceneIDs.count
        let planned = plannedSceneCount(for: beat)
        let laneColor = laneColor(for: beat.act)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(beat.title)
                            .font(.system(size: settings.scaled(13), weight: .bold))
                        tinyPill(beat.actLabel, tint: laneColor)
                    }
                    Text(beat.purpose)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(current) / \(planned)")
                        .font(.system(size: settings.scaled(10), weight: .bold))
                        .foregroundStyle(laneColor)
                    Text(beat.timing(for: wizard.runtime ?? .feature))
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }

                Button {
                    addScene(toBeat: beat)
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .buttonStyle(.bordered)
            }

            if sceneIDs.isEmpty {
                emptyBeatPlaceholder(for: beat, tint: laneColor)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sceneIDs.enumerated()), id: \.element) { index, sceneID in
                        sceneLineRow(
                            sceneID: sceneID,
                            isLast: index == sceneIDs.count - 1)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(laneColor.opacity(0.10)))
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.55)))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(laneColor.opacity(0.12)))
    }

    private func emptyBeatPlaceholder(for beat: BeatTemplate, tint: Color) -> some View {
        HStack(spacing: 10) {
            Text("No scenes yet for this beat.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                addScene(toBeat: beat)
            } label: {
                Label("Add Scene", systemImage: "plus")
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.06)))
    }

    private func sceneLineRow(
        sceneID: UUID,
        isLast: Bool
    ) -> some View {
        guard let index = sceneIndex(for: sceneID) else { return AnyView(EmptyView()) }
        let scene = wizard.scenes[index]
        let laneColor = laneColor(for: scene.act)
        let isActive = activeSceneID == scene.id
        let dividerOpacity = isLast ? 0 : 0.08

        return AnyView(
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(wizard.sceneNumberLabel(for: sceneID))
                            .font(.system(size: settings.scaled(13), weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: settings.scaled(10), weight: .bold))
                                .foregroundStyle(laneColor)
                                .onDrag {
                                    draggedSceneID = scene.id
                                    return NSItemProvider(object: scene.id.uuidString as NSString)
                                }

                            Text("Drag to reorder within this beat")
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)

                            Spacer(minLength: 0)
                        }
                    }
                    .frame(width: 190, alignment: .leading)

                    VStack(alignment: .leading, spacing: 10) {
                        SceneSummaryTextEditor(text: sceneSummaryBinding(for: sceneID)) {
                            selectScene(scene.id)
                        }
                        .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(isActive ? Color.accentColor.opacity(0.06) : Color(nsColor: .textBackgroundColor)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(isActive ? Color.accentColor.opacity(0.35) : laneColor.opacity(0.12), lineWidth: isActive ? 1.5 : 1))
                        .onChange(of: sceneSummaryBinding(for: sceneID).wrappedValue) { _, _ in
                            selectScene(scene.id)
                        }

                        HStack(spacing: 10) {
                            Button {
                                draftSceneWithAI(sceneID: scene.id, index: index)
                            } label: {
                                if activeSceneAIDraftID == scene.id {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text("Draft with AI")
                                    }
                                } else {
                                    Label("Draft with AI", systemImage: "sparkles")
                                }
                            }
                            .disabled(isDraftingScenes || activeSceneAIDraftID != nil || !ai.isConfigured || !wizard.hasPlot)
                            .controlSize(.small)

                            if !ai.isConfigured {
                                Text("Connect a local LLM in the AI menu")
                                    .font(.system(size: settings.scaled(10)))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 0)
                        }
                    }

                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 6) {
                            Button {
                                moveScene(index, toward: .previous)
                            } label: {
                                Image(systemName: "chevron.up")
                            }
                            .buttonStyle(.borderless)
                            .help("Move to previous beat")
                            .disabled(!canMoveScene(index, toward: .previous))

                            Button {
                                moveScene(index, toward: .next)
                            } label: {
                                Image(systemName: "chevron.down")
                            }
                            .buttonStyle(.borderless)
                            .help("Move to next beat")
                            .disabled(!canMoveScene(index, toward: .next))
                        }

                        HStack(spacing: 6) {
                            Button {
                                insertBlankScene(after: index)
                            } label: {
                                Image(systemName: "plus")
                            }
                            .buttonStyle(.borderless)
                            .help("Add below")

                            Button(role: .destructive) {
                                removeScene(at: index)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Remove")
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                if !isLast {
                    Rectangle()
                        .fill(Color.primary.opacity(dividerOpacity))
                        .frame(height: 1)
                        .padding(.leading, 12)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? Color.accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor).opacity(0.72)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isActive ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: isActive ? 3 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .simultaneousGesture(TapGesture().onEnded {
                selectScene(scene.id)
            })
        )
    }

    private func sceneIDs(for beat: BeatTemplate) -> [UUID] {
        wizard.scenes
            .indices
            .filter { wizard.scenes[$0].beatKey == beat.key }
            .map { wizard.scenes[$0].id }
    }

    private struct ActSection: Identifiable {
        let act: Int
        let label: String
        let mediumLabel: String
        let beats: [BeatTemplate]

        var id: Int { act }
    }

    private var actSections: [ActSection] {
        // For 3-act structure, split Act II into 2A and 2B (Save the Cat convention):
        // 2A = Break Into Two → Midpoint, 2B = Bad Guys Close In → Dark Night.
        if wizard.structure == .threeAct {
            let beats = wizard.beats
            let act1 = beats.filter { $0.act == 1 }
            let act2a = beats.filter { ["breakIntoTwo", "bStory", "funAndGames", "midpoint"].contains($0.key) }
            let act2b = beats.filter { ["badGuysCloseIn", "allIsLost", "darkNight"].contains($0.key) }
            let act3 = beats.filter { $0.act == 3 }

            var sections: [ActSection] = []
            if !act1.isEmpty {
                sections.append(ActSection(act: 1, label: "Act 1", mediumLabel: wizard.structure?.title ?? "Story structure", beats: act1))
            }
            if !act2a.isEmpty {
                sections.append(ActSection(act: 2, label: "Act 2A", mediumLabel: wizard.structure?.title ?? "Story structure", beats: act2a))
            }
            if !act2b.isEmpty {
                sections.append(ActSection(act: 3, label: "Act 2B", mediumLabel: wizard.structure?.title ?? "Story structure", beats: act2b))
            }
            if !act3.isEmpty {
                sections.append(ActSection(act: 4, label: "Act 3", mediumLabel: wizard.structure?.title ?? "Story structure", beats: act3))
            }
            if !sections.isEmpty { return sections }
        }

        let grouped = Dictionary(grouping: wizard.beats, by: { $0.act })
        return grouped.keys.sorted().compactMap { act in
            guard let beats = grouped[act], let first = beats.first else { return nil }
            return ActSection(
                act: act,
                label: first.actLabel,
                mediumLabel: wizard.structure?.title ?? "Story structure",
                beats: beats)
        }
    }

    private func beatBoardSection(for group: BeatGroup) -> some View {
        let isCollapsed = collapsedBeatKeys.contains(group.beat.key)
        let planned = plannedSceneCount(for: group.beat)
        let current = group.sceneIDs.count
        let laneColor = laneColor(for: group.beat.act)

        return VStack(alignment: .leading, spacing: 12) {
            Button {
                toggleBeat(group.beat.key)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(laneColor)
                        .frame(width: 6, height: 30)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(group.beat.title)
                                .font(.system(size: settings.scaled(15), weight: .bold))
                            Text("\(group.sceneIDs.count) scenes")
                                .font(.system(size: settings.scaled(10), weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                                .foregroundStyle(.tint)
                        }
                        HStack(spacing: 8) {
                            Text("Planned \(plannedSceneCount(for: group.beat))")
                        }
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.secondary)

                        beatProgress(current: current, planned: planned, tint: laneColor)
                    }
                    Spacer()
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: settings.scaled(10), weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isCollapsed {
                VStack(alignment: .leading, spacing: 16) {
                    Text(group.beat.purpose)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)

                    ForEach(group.sceneIDs, id: \.self) { sceneID in
                        sceneRow(for: sceneID)
                    }

                    Button {
                        addScene(toBeat: group.beat)
                    } label: {
                        Label("Add Scene in \(group.beat.title)", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.leading, 10)
                .padding(.top, 2)
            } else {
                HStack(spacing: 8) {
                    Text("Scenes hidden")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text("\(current) / \(planned)")
                        .font(.system(size: settings.scaled(10), weight: .bold))
                        .foregroundStyle(laneColor)
                    GeometryReader { geo in
                        Capsule()
                            .fill(laneColor.opacity(0.12))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(laneColor)
                                    .frame(width: geo.size.width * CGFloat(min(current, planned)) / CGFloat(max(planned, 1)))
                            }
                    }
                    .frame(width: 92, height: 6)
                }
                .padding(.leading, 10)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            laneColor.opacity(0.11),
                            Color(nsColor: .controlBackgroundColor)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing)))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(laneColor.opacity(0.16)))
        .id(group.beat.key)
    }

    private struct BeatGroup {
        let beat: BeatTemplate
        let sceneIDs: [UUID]
    }

    private var beatGroups: [BeatGroup] {
        wizard.beats.compactMap { beat in
            let sceneIDs = wizard.scenes.filter { $0.beatKey == beat.key }.map(\.id)
            guard !sceneIDs.isEmpty else { return nil }
            return BeatGroup(beat: beat, sceneIDs: sceneIDs)
        }
    }

    private func plannedSceneCount(for beat: BeatTemplate) -> Int {
        switch beat.key {
        case "openingImage":   return 1
        case "themeStated":    return 1
        case "setup":          return 7
        case "catalyst":       return 2
        case "debate":         return 4
        case "breakIntoTwo":   return 1
        case "bStory":         return 2
        case "funAndGames":    return 10
        case "midpoint":       return 2
        case "badGuysCloseIn": return 8
        case "allIsLost":      return 2
        case "darkNight":      return 3
        case "breakIntoThree": return 1
        case "finale":         return 12
        case "finalImage":     return 1
        case "teaser":         return 1
        case "exposition":     return 7
        case "risingAction":   return 10
        case "climaxTurn":     return 2
        case "fallingAction":  return 8
        case "resolution":     return 12
        case "tag":            return 1
        default:               return max(1, wizard.scenes.filter { $0.beatKey == beat.key }.count)
        }
    }

    @ViewBuilder
    private func sceneRow(for sceneID: UUID) -> some View {
        if let index = sceneIndex(for: sceneID) {
            let scene = wizard.scenes[index]
            let laneColor = laneColor(for: scene.act)
            let isHovered = hoveredSceneID == scene.id
            let isDragged = draggedSceneID == scene.id
            let isActive = activeSceneID == scene.id
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(laneColor)
                        .frame(width: 6, height: 28)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(wizard.sceneNumberLabel(for: sceneID))
                            .font(.system(size: settings.scaled(13), weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        SceneTitleTextField(text: sceneTitleBinding(for: sceneID)) {
                            selectScene(scene.id)
                        }
                        .font(.system(size: settings.scaled(13)))
                        .frame(minHeight: 22)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isActive ? Color.accentColor.opacity(0.06) : Color.clear))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(isActive ? Color.accentColor : Color.primary.opacity(0.0), lineWidth: isActive ? 2 : 0))

                        HStack(spacing: 8) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: settings.scaled(10), weight: .bold))
                                .foregroundStyle(laneColor)
                                .onDrag {
                                    draggedSceneID = scene.id
                                    return NSItemProvider(object: scene.id.uuidString as NSString)
                                }

                            Text("Drag to reorder within this beat")
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)

                            Spacer()
                        }
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded {
                        selectScene(scene.id)
                    })
                }

                HStack {
                    Button {
                        draftSceneWithAI(sceneID: scene.id, index: index)
                    } label: {
                        if activeSceneAIDraftID == scene.id {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Draft with AI")
                            }
                        } else {
                            Label("Draft with AI", systemImage: "sparkles")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .disabled(isDraftingScenes || activeSceneAIDraftID != nil || !ai.isConfigured || !wizard.hasPlot)

                    Spacer()
                }

                    SceneSummaryTextEditor(text: sceneSummaryBinding(for: sceneID)) {
                        selectScene(scene.id)
                    }
                    .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isActive ? Color.accentColor.opacity(0.06) : Color(nsColor: .textBackgroundColor)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(isActive ? Color.accentColor : laneColor.opacity(0.12), lineWidth: isActive ? 2 : 1))
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .simultaneousGesture(TapGesture().onEnded {
                        selectScene(scene.id)
                    })

                HStack(spacing: 10) {
                    Button {
                        insertBlankScene(after: index)
                    } label: {
                        Label("Add Below", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        removeScene(at: index)
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Text(sceneActLabel(for: scene))
                        .font(.system(size: settings.scaled(10), weight: .bold))
                        .foregroundStyle(laneColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(laneColor.opacity(0.12)))

                    Button {
                        moveScene(index, toward: .previous)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .buttonStyle(.borderless)
                    .help("Move to previous beat")
                    .disabled(!canMoveScene(index, toward: .previous))

                    Button {
                        moveScene(index, toward: .next)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .help("Move to next beat")
                    .disabled(!canMoveScene(index, toward: .next))
                }
            }
            .padding(16)
            .scaleEffect(isHovered && draggedSceneID != nil ? 1.008 : 1.0)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                (isActive ? Color.accentColor.opacity(0.18) : (isHovered || isDragged ? laneColor.opacity(0.18) : laneColor.opacity(0.10))),
                                Color(nsColor: .controlBackgroundColor)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing)))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder((isActive ? Color.accentColor : (isHovered || isDragged ? laneColor.opacity(0.38) : laneColor.opacity(0.18))), lineWidth: isActive ? 4 : (isHovered || isDragged ? 1.5 : 1)))
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [laneColor.opacity(0.22), laneColor.opacity(0.08), .clear],
                            startPoint: .top,
                            endPoint: .bottom))
                    .frame(width: 6)
                    .padding(.vertical, 8)
                    .padding(.leading, 4)
            }
            .shadow(color: isActive ? Color.accentColor.opacity(0.22) : (isHovered ? laneColor.opacity(0.14) : .clear), radius: isActive ? 14 : 10, x: 0, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .simultaneousGesture(TapGesture().onEnded {
                selectScene(scene.id)
            })
            .onHover { hovering in
                if hovering {
                    hoveredSceneID = scene.id
                } else if hoveredSceneID == scene.id {
                    hoveredSceneID = nil
                }
            }
            .onDrop(of: [UTType.text], delegate: SceneReorderDropDelegate(
                beatKey: scene.beatKey,
                targetSceneID: scene.id,
                draggedSceneID: $draggedSceneID,
                scrollTargetBeatKey: $scrollTargetBeatKey,
                scenes: $wizard.scenes,
                normalize: { wizard.normalizeSceneOutline() }
            ))
        }
    }

    private func sceneTitleBinding(for sceneID: UUID) -> Binding<String> {
        Binding(
            get: {
                guard let index = sceneIndex(for: sceneID) else { return "" }
                return wizard.scenes[index].title
            },
            set: { newValue in
                guard let index = sceneIndex(for: sceneID), wizard.scenes.indices.contains(index) else { return }
                wizard.scenes[index].title = newValue
                wizard.normalizeSceneOutline()
            }
        )
    }

    private func sceneSummaryBinding(for sceneID: UUID) -> Binding<String> {
        Binding(
            get: {
                guard let index = sceneIndex(for: sceneID) else { return "" }
                return wizard.scenes[index].summary
            },
            set: { newValue in
                guard let index = sceneIndex(for: sceneID), wizard.scenes.indices.contains(index) else { return }
                wizard.scenes[index].summary = newValue
            }
        )
    }

    private func selectScene(_ sceneID: UUID) {
        if let scene = wizard.scenes.first(where: { $0.id == sceneID }) {
            editingScene = scene
        }
    }

    /// Presents the scene card in a standalone NSWindow sized to the screen's
    /// visible area. The window is created fresh for each scene and closed
    /// when the view dismisses or the window closes.
    private func presentSceneWindow(for scene: SceneOutlineScene) {
        // Close any previous scene window.
        sceneWindow?.close()

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let margin: CGFloat = 40
        let width = min(1000, visible.width - margin)
        let height = min(820, visible.height - margin)
        let origin = NSPoint(x: visible.midX - width / 2, y: visible.midY - height / 2)

        let window = NSWindow(
            contentRect: NSRect(x: origin.x, y: origin.y, width: width, height: height),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false)
        // Match the board card's display number (orderedScenes index + 1),
        // not the per-beat beatSceneNumber which restarts at 1 each beat.
        window.title = "Scene \(wizard.displaySceneNumber(for: scene.id))"
        window.isReleasedWhenClosed = false
        window.level = .normal
        window.collectionBehavior = [.moveToActiveSpace]
        // Follow the APP's night-mode setting, not the system appearance —
        // the standalone NSWindow inherited the system dark mode and stayed
        // dark even when the user chose Day in Settings.
        window.appearance = NSAppearance(named: settings.nightMode ? .darkAqua : .aqua)

        let hosting = NSHostingController(rootView:
            EditSceneView(scene: scene) { updatedScene in
                if let index = wizard.scenes.firstIndex(where: { $0.id == updatedScene.id }) {
                    wizard.scenes[index] = updatedScene
                }
                // Persist + auto-push immediately. Previously the save only
                // updated the in-memory wizard; the debounced auto-save
                // could miss it (or fire before the change landed), so the
                // edit never reached the server — "no change was saved".
                templateLibrary.saveCurrent(from: wizard)
            }
            .environmentObject(settings)
            .environmentObject(wizard)
            .environmentObject(ai)
            .environmentObject(templateLibrary)
            .environmentObject(sync)
        )
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: width, height: height))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // When the window closes (Save/Cancel/X button), clear editingScene
        // so a re-open of the same scene re-presents correctly.
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { _ in
            editingScene = nil
            sceneWindow = nil
        }

        sceneWindow = window
    }

    private func draftScenesWithAI() {
        isDraftingScenes = true
        sceneDraftError = nil
        sceneDraftStatus = "Drafting scenes from beats..."
        Task { @MainActor in
            defer { isDraftingScenes = false }

            do {
                guard !wizard.beats.isEmpty else { return }

                if wizard.scenes.isEmpty {
                    wizard.seedSceneOutlineFromBeats(replacing: true)
                }

                for (beatIndex, beat) in wizard.beats.enumerated() {
                    let beatScenes = wizard.scenes.indices.filter { wizard.scenes[$0].beatKey == beat.key }
                    guard !beatScenes.isEmpty else { continue }

                    for (scenePosition, sceneIndex) in beatScenes.enumerated() {
                        if Task.isCancelled { throw CancellationError() }
                        let scene = wizard.scenes[sceneIndex]
                        sceneDraftStatus = "Drafting \(beat.title) scene \(scenePosition + 1) of \(beatScenes.count)"
                        let seed = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
                        let input = seed.isEmpty ? beat.purpose : seed
                        // Sibling scenes in this beat that already have content —
                        // passed to the AI so each scene covers new ground instead
                        // of repeating the same summary.
                        let siblings = beatScenes
                            .filter { $0 != sceneIndex }
                            .map { wizard.scenes[$0].summary }
                        let summary = await ai.draftSceneOutline(
                            for: beat,
                            sceneID: scene.id,
                            sceneIndex: scene.beatSceneNumber,
                            sceneCount: beatScenes.count,
                            seedText: input,
                            siblingSummaries: siblings,
                            wizard: wizard)
                        applySceneDraft(summary ?? input, fallback: input, to: sceneIndex)
                        if wizard.scenes[sceneIndex].title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || wizard.scenes[sceneIndex].title == "New Scene" {
                            wizard.scenes[sceneIndex].title = "Scene \(scenePosition + 1)"
                        }
                    }

                    if beatIndex < wizard.beats.count - 1 {
                        sceneDraftStatus = "Finished \(beat.title). Moving to the next beat..."
                    }
                }

                wizard.normalizeSceneOutline()
                sceneDraftStatus = "Finished drafting scene lists from beats."
            } catch is CancellationError {
                sceneDraftStatus = nil
            } catch {
                sceneDraftError = error.localizedDescription
                sceneDraftStatus = nil
            }
        }
    }

    private func addSceneToEnd() {
        guard let beat = wizard.beats.last else { return }
        addScene(toBeat: beat)
    }

    private func addScene(toBeat beat: BeatTemplate) {
        let insertIndex = insertionIndex(for: beat.key)
        let newScene = SceneOutlineScene(
            act: beat.act,
            beatKey: beat.key,
            beatSceneNumber: wizard.nextSceneNumber(for: beat.key),
            title: "Scene \(wizard.nextSceneNumber(for: beat.key))",
            summary: "")
        wizard.scenes.insert(newScene, at: insertIndex)
        wizard.normalizeSceneOutline()
        sceneDraftStatus = "Added a new scene."
        sceneDraftError = nil
    }

    private func draftSceneWithAI(sceneID: UUID, index: Int) {
        guard wizard.scenes.indices.contains(index) else { return }
        guard let beatKey = wizard.scenes[index].beatKey,
              let beat = wizard.beats.first(where: { $0.key == beatKey }) else { return }

        activeSceneAIDraftID = sceneID
        sceneDraftError = nil
        sceneDraftStatus = "Drafting \(wizard.sceneNumberLabel(for: sceneID))..."

        Task { @MainActor in
            defer { activeSceneAIDraftID = nil }

            let scene = wizard.scenes[index]
            let seed = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            let input = seed.isEmpty ? beat.purpose : seed

            let siblings = wizard.scenes.enumerated()
                .filter { $0.element.beatKey == beat.key && $0.offset != index }
                .map { $0.element.summary }
            guard let summary = await ai.draftSceneOutline(
                for: beat,
                sceneID: sceneID,
                sceneIndex: scene.beatSceneNumber,
                sceneCount: wizard.scenes.filter { $0.beatKey == beat.key }.count,
                seedText: input,
                siblingSummaries: siblings,
                wizard: wizard)
            else {
                return
            }

            let cleaned = summary.trimmingCharacters(in: .whitespacesAndNewlines)
            if let updateIndex = sceneIndex(for: sceneID), wizard.scenes.indices.contains(updateIndex) {
                applySceneDraft(cleaned, fallback: cleaned, to: updateIndex)
                if wizard.scenes[updateIndex].title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || wizard.scenes[updateIndex].title == "New Scene" {
                    wizard.scenes[updateIndex].title = "Scene \(wizard.scenes[updateIndex].beatSceneNumber)"
                }
                sceneDraftStatus = "Finished drafting \(wizard.sceneNumberLabel(for: sceneID))."
                sceneDraftError = nil
            }
        }
    }

    /// Applies an AI scene draft, splitting structured fields when present.
    /// Falls back to storing the raw text as the summary for unstructured (guide/coach) responses.
    private func applySceneDraft(_ draft: String, fallback: String, to index: Int) {
        guard wizard.scenes.indices.contains(index) else { return }
        let parsed = AIAssistant.parseSceneDraft(draft)
        if parsed.summary != nil || parsed.action != nil || parsed.conflict != nil {
            let summary = parsed.summary ?? wizard.scenes[index].summary
            wizard.scenes[index].summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
            if let pov = parsed.pov { wizard.scenes[index].povCharacter = pov }
            if let loc = parsed.location { wizard.scenes[index].locationTime = loc }
            if let action = parsed.action { wizard.scenes[index].action = action }
            if let conflict = parsed.conflict { wizard.scenes[index].conflict = conflict }
            if let start = parsed.emotionStart { wizard.scenes[index].emotionalChangeStart = start }
            if let end = parsed.emotionEnd { wizard.scenes[index].emotionalChangeEnd = end }
            if let outcome = parsed.outcome { wizard.scenes[index].outcome = outcome }
        } else {
            let cleaned = (draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : draft)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            wizard.scenes[index].summary = cleaned
        }
    }

    private func insertionIndex(for beatKey: String) -> Int {
        let indices = wizard.scenes.indices.filter { wizard.scenes[$0].beatKey == beatKey }
        return (indices.last.map { $0 + 1 }) ?? wizard.scenes.count
    }

    private func insertBlankScene(after index: Int) {
        guard wizard.scenes.indices.contains(index) else { return }
        let beatKey = wizard.scenes[index].beatKey
        let act = wizard.scenes[index].act
        let scene = SceneOutlineScene(
            act: act,
            beatKey: beatKey,
            beatSceneNumber: beatKey.map { wizard.nextSceneNumber(for: $0) } ?? 1,
            title: "Scene \(beatKey.map { wizard.nextSceneNumber(for: $0) } ?? 1)",
            summary: "")
        wizard.scenes.insert(scene, at: index + 1)
        wizard.normalizeSceneOutline()
        sceneDraftStatus = "Inserted a new scene."
        sceneDraftError = nil
    }

    private func removeScene(at index: Int) {
        guard wizard.scenes.indices.contains(index) else { return }
        wizard.scenes.remove(at: index)
        wizard.normalizeSceneOutline()
        sceneDraftStatus = "Removed the scene."
        sceneDraftError = nil
    }

    private enum SceneMoveDirection {
        case previous
        case next
    }

    private func canMoveScene(_ index: Int, toward direction: SceneMoveDirection) -> Bool {
        guard wizard.scenes.indices.contains(index) else { return false }
        guard let beatKey = wizard.scenes[index].beatKey,
              let beatIndex = wizard.beats.firstIndex(where: { $0.key == beatKey }) else { return false }
        switch direction {
        case .previous:
            return beatIndex > 0
        case .next:
            return beatIndex < wizard.beats.count - 1
        }
    }

    private func moveScene(_ index: Int, toward direction: SceneMoveDirection) {
        guard wizard.scenes.indices.contains(index) else { return }
        guard let beatKey = wizard.scenes[index].beatKey,
              let beatIndex = wizard.beats.firstIndex(where: { $0.key == beatKey }) else { return }

        let targetBeatIndex: Int
        switch direction {
        case .previous:
            guard beatIndex > 0 else { return }
            targetBeatIndex = beatIndex - 1
        case .next:
            guard beatIndex < wizard.beats.count - 1 else { return }
            targetBeatIndex = beatIndex + 1
        }

        let targetBeat = wizard.beats[targetBeatIndex]
        withAnimation(.easeInOut(duration: 0.22)) {
            let scene = wizard.scenes.remove(at: index)
            let insertIndex = insertionIndex(for: targetBeat.key)
            let movedScene = SceneOutlineScene(
                id: scene.id,
                act: targetBeat.act,
                beatKey: targetBeat.key,
                beatSceneNumber: wizard.nextSceneNumber(for: targetBeat.key),
                title: scene.title,
                summary: scene.summary
            )
            wizard.scenes.insert(movedScene, at: insertIndex)
            wizard.normalizeSceneOutline()
        }
        sceneDraftStatus = "Moved the scene to \(targetBeat.title)."
        sceneDraftError = nil
        draggedSceneID = nil
        hoveredSceneID = nil
        scrollTargetBeatKey = targetBeat.key
    }

    private func copyToClipboard() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(wizard.exportText(), forType: .string)
        withAnimation { showCopiedToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { showCopiedToast = false }
        }
    }

    private func exportToFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        let safeTitle = wizard.projectTitle.isEmpty ? "CreateIT Outline" : wizard.projectTitle
        panel.nameFieldStringValue = "\(safeTitle).txt"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            try? wizard.exportText().write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// Exports ONLY the beat sheet — beats on the Beat Board + outline, with
    /// the script side left completely empty.
    ///
    /// - Parameter framework: `.saveTheCat` uses the native template's beats
    ///   (page goals, positions, connections); `.custom` exports the user's
    ///   own beats exactly as organized in the app.
    private func exportBeatSheetOnlyFDX(framework: FDTemplateExporter.Options.Framework) {
        let panel = NSSavePanel()
        if let fdxType = UTType(filenameExtension: "fdx") {
            panel.allowedContentTypes = [fdxType]
        }
        let safeTitle = wizard.projectTitle.isEmpty ? "CreateIT" : wizard.projectTitle
        let suffix = framework == .saveTheCat ? " Beat Sheet (Save the Cat)" : " Beat Sheet (My Beats)"
        panel.nameFieldStringValue = "\(safeTitle)\(suffix).fdx"
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let url = panel.url {
            var options = FDTemplateExporter.Options()
            options.includeScreenplay = false
            options.framework = framework
            do {
                let data = try FDTemplateExporter.export(wizard: wizard, options: options)
                try data.write(to: url, options: .atomic)
                NSWorkspace.shared.open(url)
                sceneDraftStatus = "Exported beat sheet to \(url.lastPathComponent)."
                sceneDraftError = nil
            } catch {
                sceneDraftError = error.localizedDescription
            }
        }
    }

    /// Exports BOTH the beat sheet (Beat Board cards + outline) AND the script
    /// (scenes as script pages) into one Final Draft file using the native
    /// template exporter.
    ///
    /// - Parameter framework: `.saveTheCat` uses the native template's beats
    ///   (page goals, positions, connections); `.custom` exports the user's
    ///   own beats exactly as organized in the app.
    private func exportBeatSheetAndScriptFDX(framework: FDTemplateExporter.Options.Framework) {
        let panel = NSSavePanel()
        if let fdxType = UTType(filenameExtension: "fdx") {
            panel.allowedContentTypes = [fdxType]
        }
        let safeTitle = wizard.projectTitle.isEmpty ? "CreateIT" : wizard.projectTitle
        let suffix = framework == .saveTheCat
            ? " Beat Sheet + Script (Save the Cat)"
            : " Beat Sheet + Script (My Beats)"
        panel.nameFieldStringValue = "\(safeTitle)\(suffix).fdx"
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let url = panel.url {
            var options = FDTemplateExporter.Options()
            options.framework = framework
            do {
                let data = try FDTemplateExporter.export(wizard: wizard, options: options)
                try data.write(to: url, options: .atomic)
                NSWorkspace.shared.open(url)
                sceneDraftStatus = "Exported beat sheet + script to \(url.lastPathComponent)."
                sceneDraftError = nil
            } catch {
                sceneDraftError = error.localizedDescription
            }
        }
    }

    private var sceneButtonLabel: String {
        sceneDraftStatus ?? "Creating..."
    }

    private func sceneIndex(for sceneID: UUID) -> Int? {
        wizard.scenes.firstIndex(where: { $0.id == sceneID })
    }

    private func tinyPill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: settings.scaled(10), weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(0.12)))
    }

    private func beatProgress(current: Int, planned: Int, tint: Color) -> some View {
        HStack(spacing: 8) {
            Text("\(current)/\(planned)")
                .font(.system(size: settings.scaled(10), weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(tint.opacity(0.12))
                    Capsule().fill(tint)
                        .frame(width: geo.size.width * CGFloat(min(current, planned)) / CGFloat(max(planned, 1)))
                }
            }
            .frame(height: 5)
            .frame(maxWidth: 72)
        }
        .padding(.top, 2)
    }

    private func sceneActLabel(for scene: SceneOutlineScene) -> String {
        if let beatKey = scene.beatKey,
           let beat = wizard.beats.first(where: { $0.key == beatKey }) {
            return beat.actLabel
        }
        return "Act \(scene.act)"
    }

    private func laneColor(for act: Int) -> Color {
        switch act {
        case 1: return Color(red: 0.36, green: 0.48, blue: 0.78)   // slate blue
        case 2: return Color(red: 0.78, green: 0.45, blue: 0.30)   // terracotta
        case 3: return Color(red: 0.28, green: 0.60, blue: 0.55)   // deep teal
        default: return Color(red: 0.52, green: 0.62, blue: 0.28)  // olive
        }
    }

    private func toggleBeat(_ beatKey: String) {
        if collapsedBeatKeys.contains(beatKey) {
            collapsedBeatKeys.remove(beatKey)
        } else {
            collapsedBeatKeys.insert(beatKey)
        }
    }
}

// MARK: - Characters / Locations tab list

/// An inline list of one entity kind (characters OR locations) for the
/// Scenes page tabs. Add by hand, scan the scenes, or find with AI —
/// same capabilities as the old Characters & Locations sheet, but split
/// into two tabs on the Scenes page itself.
private struct StoryEntitiesList: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore

    let kind: StoryEntity.Kind
    /// Called when the user taps "Back to Scenes" — returns to the board.
    var onBack: () -> Void = {}

    @State private var newName = ""
    @State private var newNotes = ""
    @State private var isExtracting = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var editingEntity: StoryEntity?
    @State private var showClearConfirmation = false

    private var title: String {
        kind == .character ? "Characters" : "Locations"
    }

    private var items: [StoryEntity] {
        library.entities(of: kind)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Action row.
            HStack(spacing: 10) {
                Button {
                    onBack()
                } label: {
                    Label("Back to Scenes", systemImage: "chevron.left")
                }
                .buttonStyle(.bordered)

                Button {
                    scanScenes()
                } label: {
                    Label("Scan Scenes", systemImage: "text.magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .disabled(wizard.scenes.isEmpty)
                .help("Find \(title.lowercased()) in your scenes — no AI required")

                Button {
                    extractWithAI()
                } label: {
                    if isExtracting {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Reading…")
                        }
                    } else {
                        Label("Find with AI", systemImage: "sparkles")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isExtracting || !ai.isConfigured)

                Button(role: .destructive) {
                    showClearConfirmation = true
                } label: {
                    Label("Clear \(title)", systemImage: "trash")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(items.isEmpty)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.orange)
                }

                Spacer()
            }

            // Add-new row.
            HStack(spacing: 8) {
                TextField("New \(kind == .character ? "character" : "location") name", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                TextField("Notes (role, traits, what it is…)", text: $newNotes)
                    .textFieldStyle(.roundedBorder)
                Button {
                    addNew()
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Divider()

            if items.isEmpty {
                Spacer()
                Text("No \(title.lowercased()) yet. Add one above, or scan your scenes to find them.")
                    .font(.system(size: settings.scaled(12)))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(items) { entity in
                            entityRow(entity)
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            "Clear all \(title.lowercased())?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible) {
                Button("Clear \(title)", role: .destructive) {
                    library.clearEntities(of: kind)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removes the \(title.lowercased()) listed here from this project. " +
                     "Other projects keep theirs.")
            }
        .sheet(item: $editingEntity) { entity in
            EntityEditorSheet(entity: entity) { updated in
                library.updateEntity(updated)
            }
        }
    }

    // MARK: - Rows

    private func entityRow(_ entity: StoryEntity) -> some View {
        let collabChange = sync.change(forItem: entity.name.lowercased())
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(entity.name)
                            .font(.system(size: settings.scaled(13), weight: .semibold))
                        if let collabChange {
                            Circle()
                                .fill(.orange)
                                .frame(width: 8, height: 8)
                                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
                                .help("Collaborator changed this \(kind == .character ? "character" : "location")")
                        }
                        if sync.hasOpenNotes(forItem: entity.name.lowercased()) {
                            Image(systemName: "note.text")
                                .font(.system(size: settings.scaled(9)))
                                .foregroundStyle(.orange)
                                .help("\(sync.openNotes(forItem: entity.name.lowercased()).count) open note(s)")
                        }
                        AddNoteButton(section: kind == .character ? "characters" : "locations",
                                      itemKey: entity.name.lowercased(),
                                      itemLabel: entity.name,
                                      compact: true)
                    }
                    if !entity.notes.isEmpty {
                        Text(entity.notes)
                            .font(.system(size: settings.scaled(11)))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("from \(entity.source)")
                        .font(.system(size: settings.scaled(9)))
                        .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 0)

                Button {
                    editingEntity = entity
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Edit")

                Button(role: .destructive) {
                    library.deleteEntity(entity)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Delete")
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(collabChange != nil ? Color.orange : Color.primary.opacity(0.08),
                                  lineWidth: collabChange != nil ? 1.5 : 1))
        }
    }

    // MARK: - Actions

    private func addNew() {
        let entity = StoryEntity(
            kind: kind,
            name: newName.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: newNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            source: "manual")
        if library.addEntity(entity) {
            newName = ""
            newNotes = ""
            statusMessage = nil
        } else {
            errorMessage = "That \(kind == .character ? "character" : "location") already exists."
        }
    }

    private func extractWithAI() {
        isExtracting = true
        errorMessage = nil
        statusMessage = nil

        Task { @MainActor in
            defer { isExtracting = false }
            let result = await ai.extractStoryEntities(wizard: wizard)
            let entities = kind == .character ? result.characters : result.locations
            var added = 0
            for entity in entities where library.addEntity(entity) { added += 1 }

            if added == 0 {
                statusMessage = "Nothing new found."
            } else {
                statusMessage = "Added \(added) new \(added == 1 ? "entry" : "entries")."
            }
            if case .failed(let msg) = ai.connection {
                errorMessage = msg
            }
        }
    }

    /// Scan the scenes for this kind using FINAL DRAFT formatting rules:
    ///
    /// - CHARACTERS: names in ALL CAPS (the screenplay convention for
    ///   character cues above dialogue), plus the structured POV field.
    /// - LOCATIONS: scene headings — lines starting with INT./EXT./INT./EXT.
    ///   (I/E) — the location is the text after the heading marker, before
    ///   the comma/dash that precedes DAY/NIGHT/etc. Plus the structured
    ///   location field.
    ///
    /// No AI needed; reads the script text of every scene.
    private func scanScenes() {
        errorMessage = nil
        statusMessage = nil

        var found: [StoryEntity] = []

        for scene in wizard.scenes {
            // Structured fields first.
            if kind == .character,
               let pov = scene.povCharacter?.trimmingCharacters(in: .whitespacesAndNewlines),
               !pov.isEmpty {
                found.append(StoryEntity(
                    kind: .character, name: pov,
                    notes: "POV in \"\(scene.title)\"",
                    source: "scene: \(scene.title)", isAIFound: false))
            }
            if kind == .location,
               let loc = scene.locationTime?.trimmingCharacters(in: .whitespacesAndNewlines),
               !loc.isEmpty {
                found.append(StoryEntity(
                    kind: .location, name: loc,
                    notes: "Location in \"\(scene.title)\"",
                    source: "scene: \(scene.title)", isAIFound: false))
            }

            // Script-text pass using Final Draft conventions.
            let script = scene.scriptText ?? ""
            guard !script.isEmpty else { continue }

            if kind == .character {
                // ALL-CAPS names: a line (or line fragment) that is entirely
                // uppercase letters (with optional spaces/apostrophes/periods
                // for names like "DR. SMITH" or "MR. GREEN"). Typically these
                // appear alone on a line as dialogue cues.
                let pattern = #"^\s*([A-Z][A-Z'’.\-]*(?:\s+[A-Z][A-Z'’.\-]*)*)\s*$"#
                guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { continue }
                let ns = script as NSString
                let matches = regex.matches(in: script, options: [], range: NSRange(location: 0, length: ns.length))
                for match in matches {
                    var name = ns.substring(with: match.range).trimmingCharacters(in: .whitespaces)
                    // Strip dialogue parentheticals and extensions like (V.O.) / (CONT'D) / (O.S.)
                    name = name.replacingOccurrences(of: #" \((V\.O\.|CONT'D|O\.S\.|PRE-LAP|FLASH)\)"#,
                                                     with: "", options: .regularExpression)
                    name = name.trimmingCharacters(in: .whitespaces)
                    guard name.count >= 2 else { continue }
                    // Skip common all-caps words that aren't names.
                    let upper = name.uppercased()
                    let skipWords: Set<String> = [
                        "CUT TO:", "SMASH CUT:", "FADE IN:", "FADE OUT:", "DISSOLVE TO:",
                        "THE END", "CONTINUED:", "MORE", "INTERCUT", "QUICK CUT:",
                        "MATCH CUT:", "JUMP CUT:", "TIME CUT:", "MAIN TITLE", "END TITLE",
                        "OPENING", "CLOSED", "LATER", "MOMENTS LATER", "CONTINUOUS",
                        "SAME TIME", "LATER THAT NIGHT", "THE NEXT DAY", "THE NEXT MORNING",
                        "DAY", "NIGHT", "MORNING", "EVENING", "AFTERNOON", "DAWN", "DUSK",
                    ]
                    guard !skipWords.contains(upper) else { continue }
                    found.append(StoryEntity(
                        kind: .character, name: name,
                        notes: "Character cue in \"\(scene.title)\"",
                        source: "scene: \(scene.title)", isAIFound: false))
                }
            }

            if kind == .location {
                // Scene headings. They USUALLY start with INT. or EXT. (or
                // INT./EXT., I/E., EST.) but don't have to — any ALL-CAPS
                // line that reads like a scene heading counts. The location
                // is the text after the marker, before the first comma or
                // dash (which precedes DAY/NIGHT/etc.).
                let pattern = #"^\s*(?:(INT\.|EXT\.|INT\./EXT\.|INT/EXT\.|I/E\.|EST\.)\s*)?([A-Z0-9][A-Z0-9 ,'’\-]*?)(?:\s*[-,]|\s*$)"#
                guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { continue }
                let ns = script as NSString
                let matches = regex.matches(in: script, options: [], range: NSRange(location: 0, length: ns.length))

                // Words that look like headings but aren't locations.
                let nonLocationWords: Set<String> = [
                    "DAY", "NIGHT", "MORNING", "EVENING", "AFTERNOON", "DAWN", "DUSK",
                    "CONTINUOUS", "LATER", "MOMENTS LATER", "SAME TIME", "THE NEXT DAY",
                    "THE NEXT MORNING", "THE NEXT NIGHT", "LATER THAT DAY", "LATER THAT NIGHT",
                    "CUT TO:", "SMASH CUT:", "FADE IN:", "FADE OUT:", "DISSOLVE TO:",
                    "QUICK CUT:", "MATCH CUT:", "JUMP CUT:", "TIME CUT:", "INTERCUT",
                    "MAIN TITLE", "END TITLE", "THE END", "CONTINUED:", "MORE",
                ]

                for match in matches where match.numberOfRanges >= 3 {
                    let marker = ns.substring(with: match.range(at: 1))
                    var location = ns.substring(with: match.range(at: 2))
                        .trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: " -"))
                    guard location.count >= 2 else { continue }

                    // Without an INT/EXT marker, require the line to be
                    // ALL-CAPS and not a known non-location word.
                    if marker.isEmpty {
                        let upper = location.uppercased()
                        guard upper == location else { continue }   // must be all caps
                        guard !nonLocationWords.contains(upper) else { continue }
                        // Require at least 2 words OR a single distinctive word
                        // (e.g. "KITCHEN", "PARKING LOT") — skip lone short words.
                        let wordCount = location.split(separator: " ").count
                        guard wordCount >= 2 || location.count >= 5 else { continue }
                    }

                    found.append(StoryEntity(
                        kind: .location, name: location,
                        notes: "Scene heading in \"\(scene.title)\"",
                        source: "scene: \(scene.title)", isAIFound: false))
                }
            }
        }

        var seenNames = Set<String>()
        var added = 0
        for entity in found {
            let key = entity.name.lowercased()
            guard seenNames.insert(key).inserted else { continue }
            if library.addEntity(entity) { added += 1 }
        }

        if added == 0 {
            statusMessage = kind == .character
                ? "No ALL-CAPS character cues found in the scripts."
                : "No scene headings found in the scripts."
        } else {
            statusMessage = "Added \(added) new \(added == 1 ? "entry" : "entries") from your scripts."
        }
    }
}

private struct SceneSummaryTextEditor: NSViewRepresentable {
    @Binding var text: String
    var onActivate: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onActivate: onActivate)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = SceneSummaryEditorScrollView()
        scrollView.onActivate = onActivate
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.backgroundColor = .clear
        scrollView.focusRingType = .none

        let textView = SceneSummaryEditorTextView()
        textView.onActivate = onActivate
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.font = NSFont.preferredFont(forTextStyle: .body)
        textView.isContinuousSpellCheckingEnabled = true
        textView.isGrammarCheckingEnabled = true
        
        // Set left alignment
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        textView.defaultParagraphStyle = paragraphStyle
        
        textView.string = text

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        if textView.string != text {
            textView.string = text
        }
        textView.backgroundColor = .textBackgroundColor
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String
        var onActivate: () -> Void
        weak var textView: SceneSummaryEditorTextView?

        init(text: Binding<String>, onActivate: @escaping () -> Void) {
            _text = text
            self.onActivate = onActivate
        }

        func textDidBeginEditing(_ notification: Notification) {
            onActivate()
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            text = textView.string
            onActivate()
        }
    }
}

private struct SceneTitleTextField: NSViewRepresentable {
    @Binding var text: String
    var onActivate: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onActivate: onActivate)
    }

    func makeNSView(context: Context) -> SceneTitleField {
        let field = SceneTitleField()
        field.onActivate = onActivate
        field.delegate = context.coordinator
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.lineBreakMode = .byTruncatingTail
        field.maximumNumberOfLines = 1
        field.font = NSFont.preferredFont(forTextStyle: .headline)
        field.stringValue = text
        return field
    }

    func updateNSView(_ nsView: SceneTitleField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        @Binding var text: String
        var onActivate: () -> Void

        init(text: Binding<String>, onActivate: @escaping () -> Void) {
            _text = text
            self.onActivate = onActivate
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            onActivate()
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            text = field.stringValue
            onActivate()
        }
    }
}

private final class SceneSummaryEditorScrollView: NSScrollView {
    var onActivate: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        onActivate?()
        super.mouseDown(with: event)
    }
}

private final class SceneSummaryEditorTextView: NSTextView {
    var onActivate: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result { onActivate?() }
        return result
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
        super.mouseDown(with: event)
    }
}

private final class SceneTitleField: NSTextField {
    var onActivate: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        onActivate?()
        super.mouseDown(with: event)
    }

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result { onActivate?() }
        return result
    }
}

private struct SceneReorderDropDelegate: DropDelegate {
    let beatKey: String?
    let targetSceneID: UUID
    @Binding var draggedSceneID: UUID?
    @Binding var scrollTargetBeatKey: String?
    @Binding var scenes: [SceneOutlineScene]
    let normalize: () -> Void

    func dropEntered(info: DropInfo) {
        guard let draggedSceneID, draggedSceneID != targetSceneID else { return }
        guard let fromIndex = scenes.firstIndex(where: { $0.id == draggedSceneID }),
              let toIndex = scenes.firstIndex(where: { $0.id == targetSceneID }) else { return }
        guard scenes[fromIndex].beatKey == beatKey, scenes[toIndex].beatKey == beatKey else { return }

        scrollTargetBeatKey = beatKey

        withAnimation(.easeInOut(duration: 0.18)) {
            let item = scenes.remove(at: fromIndex)
            let adjustedIndex = fromIndex < toIndex ? max(0, toIndex - 1) : toIndex
            scenes.insert(item, at: adjustedIndex)
            normalize()
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedSceneID = nil
        scrollTargetBeatKey = nil
        normalize()
        return true
    }
}

/// Drop delegate for assigning a dragged scene to the beat of the target card.
/// Dropping a scene onto another scene's card moves it into that scene's beat
/// (or from "unassigned" into a beat column).
private struct SceneAssignDropDelegate: DropDelegate {
    let targetSceneID: UUID
    @Binding var draggedSceneID: UUID?
    @Binding var scenes: [SceneOutlineScene]
    let normalize: () -> Void

    func dropEntered(info: DropInfo) {
        guard let draggedSceneID, draggedSceneID != targetSceneID else { return }
        guard let fromIndex = scenes.firstIndex(where: { $0.id == draggedSceneID }),
              let toIndex = scenes.firstIndex(where: { $0.id == targetSceneID }) else { return }

        let targetBeatKey = scenes[toIndex].beatKey
        let targetAct = scenes[toIndex].act

        // Only move if the target belongs to a beat (assigning into a column).
        guard let targetBeatKey else { return }

        withAnimation(.easeInOut(duration: 0.18)) {
            scenes[fromIndex].beatKey = targetBeatKey
            scenes[fromIndex].act = targetAct
            // Move the dragged scene next to the target scene.
            let item = scenes.remove(at: fromIndex)
            let adjustedIndex = fromIndex < toIndex ? max(0, toIndex - 1) : toIndex
            scenes.insert(item, at: adjustedIndex)
            normalize()
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedSceneID = nil
        normalize()
        return true
    }
}

/// Applies `.presentationSizing(.page)` to the scene-edit sheet on macOS 15+,
/// so the sheet presents at a fixed page size on every Mac instead of
/// shrinking to fit smaller screens (e.g. the MacBook Neo) where its rounded
/// corners clipped the pinned header and footer. No-op on macOS 14.
private struct SceneSheetSizingModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.presentationSizing(.page)
        } else {
            content
        }
    }
}

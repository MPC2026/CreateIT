import SwiftUI

struct EditSceneView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore
    
    let scene: SceneOutlineScene
    let onSave: (SceneOutlineScene) -> Void

    /// When false the scene card is VIEW-ONLY (collaborator read-only
    /// mode): every field is disabled, the AI draft button and Save are
    /// hidden, and the footer shows a "Read-only" hint instead. The user
    /// can still open, read, scroll, and close the card.
    var isReadOnly: Bool = false

    @State private var title: String
    @State private var summary: String
    @State private var storyBeat: String
    @State private var povCharacter: String
    /// Comma-separated list of characters in this scene. Feeds the
    /// Characters card automatically on save.
    @State private var charactersInScene: String
    @State private var locationTime: String
    @State private var action: String
    @State private var conflict: String
    @State private var emotionalChangeStart: String
    @State private var emotionalChangeEnd: String
    @State private var outcome: String
    @State private var scriptText: String
    @State private var isDraftingWithAI = false
    @State private var draftStatus: String?
    /// Suppresses the onChange unmark while we programmatically set AI-generated text.
    @State private var suppressUnmark = false
    /// Shows the unsaved-changes confirmation when closing with edits.
    @State private var showUnsavedAlert = false
    /// The screen's visible area (minus menu bar / Dock), used to cap the
    /// sheet size so it fits on smaller screens like the MacBook Neo.
    @State private var screenVisibleSize: CGSize = NSScreen.main?.visibleFrame.size ?? .init(width: 1200, height: 800)
    /// The sheet's own window, found by walking the view hierarchy. Used to
    /// force a real title bar + traffic-light buttons so the sheet is a
    /// proper window on every Mac — sheets on smaller screens (MacBook Neo)
    /// clipped the pinned header and footer with no way to move or resize.
    @State private var sheetWindow: NSWindow?
    
    init(scene: SceneOutlineScene, isReadOnly: Bool = false, onSave: @escaping (SceneOutlineScene) -> Void) {
        self.scene = scene
        self.isReadOnly = isReadOnly
        self.onSave = onSave
        _title = State(initialValue: scene.title)
        _summary = State(initialValue: scene.summary)
        _storyBeat = State(initialValue: scene.storyBeat ?? "")
        _povCharacter = State(initialValue: scene.povCharacter ?? "")
        // Seed the characters field from the POV field if present.
        _charactersInScene = State(initialValue: scene.povCharacter ?? "")
        _locationTime = State(initialValue: scene.locationTime ?? "")
        _action = State(initialValue: scene.action ?? "")
        _conflict = State(initialValue: scene.conflict ?? "")
        _emotionalChangeStart = State(initialValue: scene.emotionalChangeStart ?? "")
        _emotionalChangeEnd = State(initialValue: scene.emotionalChangeEnd ?? "")
        _outcome = State(initialValue: scene.outcome ?? "")
        _scriptText = State(initialValue: scene.scriptText ?? "")
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // PINNED HEADER — "SCENE CARD" + scene # + close button stay
            // visible at the top, outside the ScrollView. On smaller screens
            // (e.g. the MacBook Neo) the sheet's rounded corners used to
            // cover this header when it scrolled with the content.
            HStack(alignment: .firstTextBaseline) {
                Text("SCENE CARD")
                    .font(.system(size: settings.scaled(16), weight: .heavy, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                HStack(spacing: 6) {
                    Text("SCENE #")
                        .font(.system(size: settings.scaled(10), weight: .bold))
                        .foregroundStyle(.secondary)
                    // Use the SAME display number as the scene card on the
                    // board (orderedScenes index + 1) — beatSceneNumber
                    // restarts per beat, so the edit window used to show a
                    // different number than the card ("card 3, window 1").
                    Text("\(wizard.displaySceneNumber(for: scene.id))")
                        .font(.system(size: settings.scaled(13), weight: .semibold))
                        .foregroundStyle(.primary)
                }

                // Explicit close button — the sheet had no obvious way out
                // besides Cancel at the bottom.
                Button {
                    attemptClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: settings.scaled(18)))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Close")
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {

                // Title field — the placeholder shows the SAME display
                // number as the header ("SCENE # 7"), so an empty title
                // no longer reads as a different scene ("Scene 5" while
                // the header says 7).
                VStack(alignment: .leading, spacing: 6) {
                    Text("Title")
                        .font(.system(size: settings.scaled(11), weight: .semibold))
                        .foregroundStyle(.primary)

                    TextField("Scene \(wizard.displaySceneNumber(for: scene.id))", text: $title)
                        .textFieldStyle(.roundedBorder)
                        .disabled(isReadOnly)
                        .padding(.vertical, 8)
                }

                // Scene card fields: Act/Beat + Characters, Location/Time
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ACT / BEAT")
                                .font(.system(size: settings.scaled(10), weight: .bold))
                                .foregroundStyle(.secondary)
                            TextField("e.g. Act 2 — Catalyst", text: $storyBeat)
                                .textFieldStyle(.roundedBorder)
                                .disabled(isReadOnly)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CHARACTERS IN THIS SCENE")
                                .font(.system(size: settings.scaled(10), weight: .bold))
                                .foregroundStyle(.secondary)
                            TextField("e.g. Michael, Lacy, Ryan", text: $charactersInScene)
                                .textFieldStyle(.roundedBorder)
                                .disabled(isReadOnly)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("LOCATION / TIME")
                            .font(.system(size: settings.scaled(10), weight: .bold))
                            .foregroundStyle(.secondary)
                        TextField("e.g. Kitchen — night", text: $locationTime)
                            .textFieldStyle(.roundedBorder)
                            .disabled(isReadOnly)
                    }

                    Text("Characters and locations entered here feed the Characters and Locations cards automatically — no scanning needed.")
                        .font(.system(size: settings.scaled(9)))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Action / Conflict / Emotional change / Outcome — card order
                VStack(alignment: .leading, spacing: 10) {
                    compactField("ACTION", hint: "What happens?", placeholder: "What happens in this scene?", text: $action)
                    compactField("⚔ CONFLICT", hint: "What does the character want? What stands in the way?", placeholder: "Want vs. obstacle", text: $conflict)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("+/− EMOTIONAL CHANGE")
                            .font(.system(size: settings.scaled(10), weight: .bold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("START")
                                    .font(.system(size: settings.scaled(9), weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                TextField("Starting state", text: $emotionalChangeStart)
                                    .textFieldStyle(.roundedBorder)
                                    .disabled(isReadOnly)
                            }
                            Image(systemName: "arrow.right")
                                .foregroundStyle(.secondary)
                                .padding(.top, 14)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("END")
                                    .font(.system(size: settings.scaled(9), weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                TextField("Ending state", text: $emotionalChangeEnd)
                                    .textFieldStyle(.roundedBorder)
                                    .disabled(isReadOnly)
                            }
                        }
                    }

                    compactField("OUTCOME", hint: "What changes as a result of the scene?", placeholder: "What shifts by the end?", text: $outcome)
                }

            // Summary field
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Summary")
                        .font(.system(size: settings.scaled(11), weight: .semibold))
                        .foregroundStyle(.primary)

                    if ai.isAIWritten("scene:\(scene.id.uuidString)") {
                        Label("AI-written", systemImage: "sparkles")
                            .font(.system(size: settings.scaled(9), weight: .semibold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.purple.opacity(0.15)))

                        // Show "User" label alongside when content is mixed (AI + user edits).
                        if hasUserEdits("scene:\(scene.id.uuidString)") {
                            Label("User", systemImage: "pencil")
                                .font(.system(size: settings.scaled(9), weight: .semibold))
                                .foregroundStyle(.blue)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.blue.opacity(0.15)))
                        }
                    }

                    Spacer()
                }

                // Summary editor with a visible scroll affordance:
                // gradient fade at the bottom + "scrollable" hint when content overflows.
                VStack(spacing: 0) {
                    LeftAlignedTextEditor(text: $summary, minHeight: 320, isEditable: !isReadOnly)
                        .frame(minHeight: 320)
                        // AI-written content is visually distinct when marking is on.
                        .font(ai.isAIWritten("scene:\(scene.id.uuidString)")
                            ? .system(size: settings.scaled(13)).italic()
                            : .system(size: settings.scaled(13)))
                        .foregroundStyle(ai.isAIWritten("scene:\(scene.id.uuidString)") ? Color.purple.opacity(0.85) : Color.primary)
                        .onChange(of: summary) { _, newText in
                            // Only update the AI mark on MANUAL edits, not when we set it programmatically.
                            guard !suppressUnmark else { return }
                            ai.updateAIMark("scene:\(scene.id.uuidString)", currentText: newText)
                        }

                    // Bottom fade + scroll hint — signals the summary can scroll.
                    ZStack(alignment: .bottomTrailing) {
                        LinearGradient(
                            colors: [Color.clear, Color(nsColor: .textBackgroundColor).opacity(0.9)],
                            startPoint: .top,
                            endPoint: .bottom)
                            .frame(height: 22)
                            .allowsHitTesting(false)

                        Label("scrollable", systemImage: "arrow.up.and.down.text.horizontal")
                            .font(.system(size: settings.scaled(9), weight: .medium))
                            .foregroundStyle(.tertiary)
                            .padding(.trailing, 10)
                            .padding(.bottom, 4)
                            .allowsHitTesting(false)
                    }
                    .frame(height: 0, alignment: .bottom)
                    .clipped()
                }
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12)))
            }
            
                // AI Assistant section
                if ai.isConfigured {
                    VStack(alignment: .leading, spacing: 8) {
                        Divider()

                        HStack(spacing: 10) {
                            Button {
                                draftSceneWithAI()
                            } label: {
                                if isDraftingWithAI {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text("Drafting with AI...")
                                    }
                                } else {
                                    Label("Draft Scene with AI", systemImage: "sparkles")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isDraftingWithAI || !ai.isConfigured || !wizard.hasPlot || isReadOnly)

                            Spacer()
                        }

                        if let draftStatus {
                            Text(draftStatus)
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Divider()

                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                            Text("Connect a local LLM in the AI menu to use AI assistance")
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                }
                .padding(24)
            }

            // Pinned footer — Save / Cancel always visible at the bottom.
            Divider()

            HStack {
                Button(isReadOnly ? "Close" : "Cancel") {
                    attemptClose()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Spacer()

                if isReadOnly {
                    Label("Read-only — the owner presses Edit to make changes",
                          systemImage: "lock.open")
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                } else {
                    Button("Save Scene") {
                        save()
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(.bar)
        }
        // Size to the ACTUAL screen, not a fixed minimum. The old fixed
        // minHeight of 760 was taller than the visible area on smaller
        // screens (e.g. the MacBook Neo), so the sheet overflowed and its
        // rounded corners clipped the header and the Save/Cancel footer.
        // Now the frame caps at the screen's visibleFrame so the whole card
        // — header, content, and footer — always fits.
        .frame(
            minWidth: min(860, screenVisibleSize.width - 40),
            idealWidth: 960,
            maxWidth: .infinity,
            minHeight: min(760, screenVisibleSize.height - 40),
            idealHeight: 860,
            maxHeight: .infinity)
        // Warn on window close (red button / Cmd+W) if there are unsaved
        // edits. In READ-ONLY mode there is nothing to save, so the alert
        // must NOT fire — otherwise the "Save Changes" button calls save()
        // on a read-only card and the window can never be exited ("can't
        // save or exit out of element").
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            guard let window = notification.object as? NSWindow,
                  window.isKeyWindow,
                  !isReadOnly,
                  hasChanges else { return }
            showUnsavedAlert = true
        }
        // Unsaved-changes confirmation: Save, Discard, or keep editing.
        .alert("Unsaved Scene Changes", isPresented: $showUnsavedAlert) {
            Button("Save Changes") {
                save()
            }
            Button("Discard Changes", role: .destructive) {
                dismiss()
            }
            Button("Keep Editing", role: .cancel) { }
        } message: {
            Text("You have unsaved changes to this scene. What would you like to do?")
        }
        .onAppear {
            // Refresh the screen size in case the sheet opened on a
            // different display than the one that was main at launch.
            if let screen = NSScreen.main {
                screenVisibleSize = screen.visibleFrame.size
            }
            // Force the sheet's NSWindow to fit the screen. The sheet
            // presents at its IDEAL size (960×860), which is TALLER than
            // the Neo's screen — so it overflowed top and bottom and the
            // rounded corners hid the header and footer. We now:
            //  1. Find the sheet window (retry until it exists — sheets
            //     attach a beat after onAppear).
            //  2. Detach it from the parent sheet animation by resizing it
            //     to the screen's visible area (minus a small margin).
            //  3. Square off the corners and add a title bar so the user
            //     can always move/resize/close it.
            fitSheetWindowToScreen()
        }
    }

    /// Locates the sheet's NSWindow and forces it to fit the screen.
    /// Retries for up to ~2 seconds because the sheet window may not exist
    /// yet when onAppear fires, and re-applies on every retry so a late
    /// sheet-animation resize can't undo the fit.
    private func fitSheetWindowToScreen(attempt: Int = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1 * Double(attempt)) {
            guard let window = Self.findSheetWindow() else {
                if attempt < 20 {
                    self.fitSheetWindowToScreen(attempt: attempt + 1)
                }
                return
            }
            sheetWindow = window

            // Square corners + title bar so it reads as a real window.
            // Match the board card's display number (orderedScenes index).
            window.title = "Scene \(wizard.displaySceneNumber(for: scene.id))"
            window.titlebarAppearsTransparent = false
            window.styleMask.insert([.titled, .closable, .miniaturizable, .resizable])
            window.isMovableByWindowBackground = true
            // Remove the sheet's rounded-corner mask if present.
            if let contentView = window.contentView {
                contentView.wantsLayer = true
                contentView.layer?.cornerRadius = 0
                contentView.layer?.masksToBounds = true
            }

            // Size to the screen's visible area (minus menu bar/Dock),
            // leaving a 24pt margin. Never larger than the screen.
            let screen = window.screen ?? NSScreen.main ?? NSScreen.screens.first
            guard let visible = screen?.visibleFrame else { return }
            let margin: CGFloat = 24
            let maxW = visible.width - margin * 2
            let maxH = visible.height - margin * 2
            let w = min(max(window.frame.width, 700), maxW)
            let h = min(max(window.frame.height, 500), maxH)
            let x = visible.midX - w / 2
            let y = visible.midY - h / 2
            let target = NSRect(x: x, y: y, width: w, height: h)
            if window.frame != target {
                window.setFrame(target, display: true)
            }

            // Keep re-applying for ~2s: the sheet's own presentation
            // animation may resize the window AFTER our first fit.
            if attempt < 20 {
                self.fitSheetWindowToScreen(attempt: attempt + 1)
            }
        }
    }

    /// Finds the sheet window. Tries, in order:
    ///  1. Any visible window that IS a sheet.
    ///  2. Any visible sheet attached to a parent window.
    ///  3. The largest visible non-main window (the sheet is usually the
    ///     biggest floating window while it's open).
    ///  4. The key window.
    private static func findSheetWindow() -> NSWindow? {
        let visible = NSApp.windows.filter { $0.isVisible && $0.contentView != nil }
        if let sheet = visible.first(where: { $0.isSheet }) { return sheet }
        if let attached = visible.first(where: { w in
            NSApp.windows.contains { !$0.isSheet && $0.isVisible && w.frame.intersects($0.frame) && w != $0 }
        }) { return attached }
        if let biggest = visible
            .filter({ $0.styleMask.contains(.titled) })
            .max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) {
            return biggest
        }
        return NSApp.keyWindow
    }

    /// Whether any field differs from the original scene values.
    private var hasChanges: Bool {
        func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        func optionalEqual(_ a: String?, _ b: String) -> Bool {
            (a ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == trimmed(b)
        }
        let firstCharacter = charactersInScene
            .split(separator: ",")
            .first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        return trimmed(title) != trimmed(scene.title)
            || trimmed(summary) != trimmed(scene.summary)
            || !optionalEqual(scene.storyBeat, storyBeat)
            || !optionalEqual(scene.povCharacter, povCharacter)
            || !optionalEqual(scene.povCharacter, firstCharacter)
            || !optionalEqual(scene.locationTime, locationTime)
            || !optionalEqual(scene.action, action)
            || !optionalEqual(scene.conflict, conflict)
            || !optionalEqual(scene.emotionalChangeStart, emotionalChangeStart)
            || !optionalEqual(scene.emotionalChangeEnd, emotionalChangeEnd)
            || !optionalEqual(scene.outcome, outcome)
            || !optionalEqual(scene.scriptText, scriptText)
    }

    /// Cancel/close path: save alert if changed, otherwise close
    /// immediately. Read-only cards ALWAYS close immediately — there is
    /// nothing to save, and showing the alert here trapped the user in
    /// the window ("can't exit out of element").
    private func attemptClose() {
        if !isReadOnly, hasChanges {
            showUnsavedAlert = true
        } else {
            dismiss()
        }
    }
    
    /// A labeled multi-line text field for the compact scene card fields.
    @ViewBuilder
    private func compactField(_ label: String, hint: String? = nil, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: settings.scaled(10), weight: .bold))
                    .foregroundStyle(.secondary)
                if let hint {
                    Text(hint)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.tertiary)
                }
            }
            TextEditor(text: text)
                .font(.system(size: settings.scaled(12)))
                .disabled(isReadOnly)
                .frame(minHeight: 48, maxHeight: 72)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12))
                )
                .overlay(alignment: .topLeading) {
                    if text.wrappedValue.isEmpty {
                        Text(placeholder)
                            .font(.system(size: settings.scaled(12)))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 13)
                            .allowsHitTesting(false)
                    }
                }
        }
    }

    private func save() {
        var updatedScene = scene
        updatedScene.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        updatedScene.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)

        func optionalTrim(_ value: String) -> String? {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        updatedScene.storyBeat = optionalTrim(storyBeat)
        // The characters field is the source of truth for POV now: first
        // name in the list becomes the POV character.
        let characterList = charactersInScene
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        updatedScene.povCharacter = characterList.first
        updatedScene.locationTime = optionalTrim(locationTime)
        updatedScene.action = optionalTrim(action)
        updatedScene.conflict = optionalTrim(conflict)
        updatedScene.emotionalChangeStart = optionalTrim(emotionalChangeStart)
        updatedScene.emotionalChangeEnd = optionalTrim(emotionalChangeEnd)
        updatedScene.outcome = optionalTrim(outcome)
        updatedScene.scriptText = optionalTrim(scriptText)
        onSave(updatedScene)

        // Feed the Characters and Locations cards from this scene's fields —
        // no scanning needed. Characters come from the comma-separated list;
        // the location comes from the LOCATION / TIME field (text before the
        // dash/comma, e.g. "Kitchen — night" → "Kitchen").
        syncEntitiesFromScene()

        dismiss()
    }

    /// Adds the scene's characters and location to the project's entity
    /// lists (deduped by name). Called on every save.
    private func syncEntitiesFromScene() {
        let sceneTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        // Characters — each comma-separated name.
        for name in charactersInScene
            .split(separator: ",")
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .filter({ !$0.isEmpty }) {
            library.addEntity(StoryEntity(
                kind: .character, name: name,
                notes: "In \"\(sceneTitle)\"",
                source: "scene: \(sceneTitle)", isAIFound: false))
        }

        // Location — text before the first dash or comma in LOCATION / TIME.
        let locRaw = locationTime.trimmingCharacters(in: .whitespacesAndNewlines)
        if !locRaw.isEmpty {
            let location = locRaw
                .components(separatedBy: CharacterSet(charactersIn: "—-,"))
                .first?
                .trimmingCharacters(in: .whitespaces) ?? ""
            if location.count >= 2 {
                library.addEntity(StoryEntity(
                    kind: .location, name: location,
                    notes: "In \"\(sceneTitle)\"",
                    source: "scene: \(sceneTitle)", isAIFound: false))
            }
        }
    }
    
    private func draftSceneWithAI() {
        isDraftingWithAI = true
        draftStatus = "Drafting scene with AI..."
        
        Task { @MainActor in
            defer { isDraftingWithAI = false }
            
            do {
                // Get the beat for this scene to provide context
                let beatKey = scene.beatKey ?? ""
                let beat = wizard.beats.first(where: { $0.key == beatKey })
                
                guard let beat else {
                    draftStatus = "No beat found for this scene"
                    return
                }
                
                // Draft the scene summary using AI. Pass sibling scenes in the
                // same beat so the draft doesn't repeat their content.
                let siblings = wizard.scenes
                    .filter { $0.id != scene.id && $0.beatKey == scene.beatKey }
                    .map { $0.summary }
                let draft = await ai.draftSceneOutline(
                    for: beat,
                    sceneID: scene.id,
                    sceneIndex: scene.beatSceneNumber,
                    sceneCount: 1,
                    seedText: summary.trimmingCharacters(in: .whitespacesAndNewlines),
                    siblingSummaries: siblings,
                    wizard: wizard
                )
                
                if let cleaned = draft?.trimmingCharacters(in: .whitespacesAndNewlines), !cleaned.isEmpty {
                    let parsed = AIAssistant.parseSceneDraft(cleaned)
                    suppressUnmark = true

                    if let newSummary = parsed.summary {
                        summary = newSummary
                    } else {
                        summary = cleaned
                    }
                    if let pov = parsed.pov { povCharacter = pov }
                    if let loc = parsed.location { locationTime = loc }
                    if let action = parsed.action { self.action = action }
                    if let conflict = parsed.conflict { self.conflict = conflict }
                    if let start = parsed.emotionStart { emotionalChangeStart = start }
                    if let end = parsed.emotionEnd { emotionalChangeEnd = end }
                    if let outcome = parsed.outcome { self.outcome = outcome }

                    // Re-apply the mark after onChange has had a chance to fire.
                    DispatchQueue.main.async {
                        ai.markAIWritten("scene:\(scene.id.uuidString)", text: self.summary)
                        suppressUnmark = false
                    }
                    draftStatus = "Scene updated with AI assistance"
                } else {
                    draftStatus = "AI could not generate scene content"
                }
            } catch {
                draftStatus = "Error drafting with AI: \(error.localizedDescription)"
            }
        }
    }

    /// Checks whether the user has added their own text on top of AI content.
    private func hasUserEdits(_ key: String) -> Bool {
        guard ai.isAIWritten(key), let original = ai.originalAIText[key] else { return false }
        // If current text differs from original AI text, user has edited it.
        return summary.trimmingCharacters(in: .whitespacesAndNewlines) != original.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct LeftAlignedTextEditor: NSViewRepresentable {
    @Binding var text: String
    var minHeight: CGFloat = 120
    /// When false the editor is VIEW-ONLY (selectable, not editable).
    var isEditable: Bool = true

    init(text: Binding<String>, minHeight: CGFloat = 120, isEditable: Bool = true) {
        _text = text
        self.minHeight = minHeight
        self.isEditable = isEditable
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }
        
        textView.isEditable = isEditable
        textView.isSelectable = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.lineFragmentPadding = 8
        textView.backgroundColor = .textBackgroundColor
        textView.font = NSFont.preferredFont(forTextStyle: .callout)
        textView.string = text
        textView.delegate = context.coordinator
        textView.isContinuousSpellCheckingEnabled = true
        textView.isGrammarCheckingEnabled = true
        textView.allowsUndo = true

        // Set left alignment
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        textView.defaultParagraphStyle = paragraphStyle
        
        return scrollView
    }
    
    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = nsView.documentView as? NSTextView else { return }
        textView.isEditable = isEditable
        // Only update if the external value differs from what's displayed,
        // and avoid clobbering while the user is actively typing.
        if textView.string != text, !context.coordinator.isEditing {
            textView.string = text
        }
    }
    
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: LeftAlignedTextEditor
        /// Tracks whether the user is currently editing to prevent updateNSView from clobbering.
        var isEditing = false

        init(_ parent: LeftAlignedTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            isEditing = true
            parent.text = textView.string
        }

        func textDidEndEditing(_ notification: Notification) {
            isEditing = false
        }
    }
}

#Preview {
    EditSceneView(
        scene: SceneOutlineScene(act: 1, beatKey: "catalyst", beatSceneNumber: 1, title: "", summary: ""),
        onSave: { _ in }
    )
}

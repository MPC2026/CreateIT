import SwiftUI

/// Characters & Locations manager — lists the story entities tracked for the
/// project, lets the writer add/edit/delete them by hand, and extracts them
/// from the beats and scene scripts with AI.
struct StoryEntitiesView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var library: TemplateLibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var section: Section = .characters
    @State private var isExtracting = false
    @State private var extractStatus: String?
    @State private var extractError: String?

    /// Entity being edited — the sheet is presented from this directly so
    /// the editor always has a valid entity (no stale showEditor flag).
    @State private var editingEntity: StoryEntity?

    /// AI interview state — character being interviewed and the Q&A thread.
    @State private var interviewEntity: StoryEntity?
    @State private var interviewThread: [(question: String, answer: String)] = []
    @State private var interviewAnswer = ""
    @State private var isInterviewing = false
    @State private var interviewError: String?

    /// Arc review state.
    @State private var arcReviewEntity: StoryEntity?
    @State private var isReviewingArc = false

    /// New-entity form fields.
    @State private var newName = ""
    @State private var newNotes = ""

    /// Confirmation for clearing the current section.
    @State private var showClearConfirmation = false

    enum Section: String, CaseIterable, Identifiable {
        case characters, locations
        var id: String { rawValue }
        var title: String {
            switch self {
            case .characters: return "Characters"
            case .locations: return "Locations"
            }
        }
        var symbol: String {
            switch self {
            case .characters: return "person.2"
            case .locations: return "mappin.and.ellipse"
            }
        }
        var kind: StoryEntity.Kind {
            switch self {
            case .characters: return .character
            case .locations: return .location
            }
        }
    }

    private var items: [StoryEntity] {
        library.entities(of: section.kind)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "person.2.circlepath")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Characters & Locations")
                    .font(.title2.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Track the people and places in your story. Add them by hand, " +
                 "scan your scenes to find them automatically, or let AI dig deeper.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            // Section picker + extract button.
            HStack(spacing: 10) {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases) { s in
                        Label(s.title, systemImage: s.symbol).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)

                // Scan the scenes — no AI needed, instant.
                Button {
                    scanScenesForEntities()
                } label: {
                    Label("Scan Scenes", systemImage: "text.magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .disabled(wizard.scenes.isEmpty)
                .help("Find characters and locations in your scenes — no AI required")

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

                // Clear the current section's entries for THIS project only.
                Button(role: .destructive) {
                    showClearConfirmation = true
                } label: {
                    Label("Clear \(section.title)", systemImage: "trash")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(items.isEmpty)

                if let extractStatus {
                    Text(extractStatus)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
                if let extractError {
                    Text(extractError)
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.orange)
                }

                Spacer()
            }

            // Add-new row.
            HStack(spacing: 8) {
                TextField("New \(section.title.lowercased().dropLast()) name", text: $newName)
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
                Text("No \(section.title.lowercased()) yet. Add one above or use Find with AI.")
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

            Divider()

            HStack {
                Text("\(library.entities(of: .character).count) characters · \(library.entities(of: .location).count) locations")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(minWidth: 680, idealWidth: 780, minHeight: 520, idealHeight: 640)
        .confirmationDialog(
            "Clear all \(section.title.lowercased())?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible) {
                Button("Clear \(section.title)", role: .destructive) {
                    library.clearEntities(of: section.kind)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removes the \(section.title.lowercased()) listed here from this project. " +
                     "Other projects keep theirs.")
            }
        .sheet(item: $editingEntity) { entity in
            EntityEditorSheet(entity: entity) { updated in
                library.updateEntity(updated)
            }
        }
        .sheet(item: $interviewEntity) { entity in
            CharacterInterviewSheet(entity: entity) {
                interviewThread = []
                interviewAnswer = ""
                interviewError = nil
            }
        }
        .sheet(item: $arcReviewEntity) { entity in
            ArcReviewSheet(entity: entity)
        }
    }

    // MARK: - Interview / arc actions

    private func startInterview(for entity: StoryEntity) {
        interviewThread = []
        interviewAnswer = ""
        interviewError = nil
        interviewEntity = entity
    }

    private func reviewArc(for entity: StoryEntity) {
        arcReviewEntity = entity
        isReviewingArc = true

        Task { @MainActor in
            defer { isReviewingArc = false }
            if let result = await ai.reviewCharacterArc(entity, wizard: wizard) {
                var updated = entity
                updated.arcReviewResult = result
                library.updateEntity(updated)
            }
        }
    }

    // MARK: - Rows

    private func entityRow(_ entity: StoryEntity) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entity.name)
                        .font(.system(size: settings.scaled(13), weight: .semibold))
                }
                if !entity.notes.isEmpty {
                    Text(entity.notes)
                        .font(.system(size: settings.scaled(11)))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Character development summary chips.
                if entity.kind == .character {
                    HStack(spacing: 6) {
                        if let arc = entity.emotionalArcLine {
                            chip("arc", arc, symbol: "arrow.right")
                        }
                        if !entity.want.isEmpty {
                            chip("want", entity.want, symbol: "target")
                        }
                        if !entity.flaw.isEmpty {
                            chip("flaw", entity.flaw, symbol: "bolt")
                        }
                    }
                    if entity.hasDevelopment {
                        Text("developed")
                            .font(.system(size: settings.scaled(8), weight: .semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.green.opacity(0.15)))
                    }
                }
                Text("from \(entity.source)")
                    .font(.system(size: settings.scaled(9)))
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)

            // Character-only AI actions.
            if entity.kind == .character {
                Button {
                    startInterview(for: entity)
                } label: {
                    Label("Interview", systemImage: "bubble.left.and.bubble.right")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isInterviewing || !ai.isConfigured)
                .help("AI interview — answer one question at a time to develop this character")

                Button {
                    reviewArc(for: entity)
                } label: {
                    if arcReviewEntity?.id == entity.id && isReviewingArc {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Check Arc", systemImage: "chart.line.uptrend.xyaxis")
                            .font(.system(size: settings.scaled(10)))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isReviewingArc || !ai.isConfigured)
                .help("Check the arc for stalled movement and want-vs-goal tension")
            }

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
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }

    private func chip(_ label: String, _ value: String, symbol: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: settings.scaled(7)))
            Text("\(label): \(value.count > 30 ? String(value.prefix(27)) + "…" : value)")
                .font(.system(size: settings.scaled(9)))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.accentColor.opacity(0.10)))
        .foregroundStyle(.tint)
    }

    // MARK: - Actions

    private func addNew() {
        let entity = StoryEntity(
            kind: section.kind,
            name: newName.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: newNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            source: "manual")
        if library.addEntity(entity) {
            newName = ""
            newNotes = ""
            extractError = nil
        } else {
            extractError = "That \(section.title.lowercased().dropLast()) already exists."
        }
    }

    private func extractWithAI() {
        isExtracting = true
        extractError = nil
        extractStatus = nil

        Task { @MainActor in
            defer { isExtracting = false }
            let result = await ai.extractStoryEntities(wizard: wizard)
            var added = 0
            for entity in result.characters where library.addEntity(entity) { added += 1 }
            for entity in result.locations where library.addEntity(entity) { added += 1 }

            if added == 0 {
                extractStatus = "Nothing new found."
            } else {
                extractStatus = "Added \(added) new \(added == 1 ? "entry" : "entries")."
            }
            if case .failed(let msg) = ai.connection {
                extractError = msg
            }
        }
    }

    /// Scan the beats and scenes for character/location names WITHOUT AI —
    /// uses the structured scene fields (POV character, location) plus a
    /// capitalized-name pass over the written text. Runs instantly, offline.
    private func scanScenesForEntities() {
        extractError = nil
        extractStatus = nil

        var characters: [StoryEntity] = []
        var locations: [StoryEntity] = []

        // 1. Structured fields — the most reliable source.
        for scene in wizard.scenes {
            if let pov = scene.povCharacter?.trimmingCharacters(in: .whitespacesAndNewlines),
               !pov.isEmpty {
                characters.append(StoryEntity(
                    kind: .character, name: pov,
                    notes: "POV in \"\(scene.title)\"",
                    source: "scene: \(scene.title)", isAIFound: false))
            }
            if let loc = scene.locationTime?.trimmingCharacters(in: .whitespacesAndNewlines),
               !loc.isEmpty {
                locations.append(StoryEntity(
                    kind: .location, name: loc,
                    notes: "Location in \"\(scene.title)\"",
                    source: "scene: \(scene.title)", isAIFound: false))
            }
        }

        // 2. Capitalized-name pass over scene summaries + script text.
        //    Looks for runs of 1-3 capitalized words that aren't sentence
        //    starts or common words — a cheap heuristic that catches most
        //    proper names without an LLM.
        let commonWords: Set<String> = [
            "The", "A", "An", "My", "His", "Her", "Their", "Its", "Our",
            "Then", "Now", "After", "Before", "Later", "Meanwhile", "Finally",
            "But", "And", "So", "Yet", "However", "Suddenly", "Eventually",
            "Act", "Scene", "Beat", "INT", "EXT", "INT.", "EXT.", "DAY", "NIGHT",
            "Morning", "Evening", "Afternoon", "Continued", "Moments", "Later",
        ]

        func extractNames(from text: String) -> [String] {
            var found: [String] = []
            // Match runs of capitalized words (allowing apostrophes/hyphens).
            let pattern = #"\b([A-Z][a-z'’]+(?:\s+[A-Z][a-z'’]+){0,2})\b"#
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return found }
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for match in matches {
                let name = ns.substring(with: match.range)
                let firstWord = name.split(separator: " ").first.map(String.init) ?? name
                guard !commonWords.contains(firstWord) else { continue }
                // Skip single common-ish words and very short names.
                guard name.count >= 3 else { continue }
                found.append(name)
            }
            return found
        }

        for scene in wizard.scenes {
            let text = [scene.summary, scene.scriptText ?? "", scene.action ?? "",
                        scene.conflict ?? "", scene.outcome ?? ""]
                .joined(separator: "\n")
            for name in extractNames(from: text) {
                characters.append(StoryEntity(
                    kind: .character, name: name,
                    notes: "Mentioned in \"\(scene.title)\"",
                    source: "scene: \(scene.title)", isAIFound: false))
            }
        }

        // 3. Dedupe by name (case-insensitive) and add.
        var seenNames = Set<String>()
        var added = 0
        for entity in characters + locations {
            let key = entity.name.lowercased()
            guard seenNames.insert(key).inserted else { continue }
            if library.addEntity(entity) { added += 1 }
        }

        if added == 0 {
            extractStatus = "Nothing new found in the scenes."
        } else {
            extractStatus = "Added \(added) new \(added == 1 ? "entry" : "entries") from your scenes."
        }
    }
}

// MARK: - Edit sheet

private struct EntityEditorSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let entity: StoryEntity
    let onSave: (StoryEntity) -> Void

    @State private var name: String
    @State private var notes: String
    @State private var want: String
    @State private var goal: String
    @State private var flaw: String
    @State private var emotionStart: String
    @State private var emotionEnd: String
    @State private var change: String

    init(entity: StoryEntity, onSave: @escaping (StoryEntity) -> Void) {
        self.entity = entity
        self.onSave = onSave
        _name = State(initialValue: entity.name)
        _notes = State(initialValue: entity.notes)
        _want = State(initialValue: entity.want)
        _goal = State(initialValue: entity.goal)
        _flaw = State(initialValue: entity.flaw)
        _emotionStart = State(initialValue: entity.emotionStart)
        _emotionEnd = State(initialValue: entity.emotionEnd)
        _change = State(initialValue: entity.change)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit \(entity.kind == .character ? "Character" : "Location")")
                .font(.title3.weight(.bold))

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    field("Name", text: $name, placeholder: "Character name")

                    field("Notes", text: $notes, placeholder: "Role, traits, what the place is…", minHeight: 70)

                    if entity.kind == .character {
                        Divider()
                        Text("Character Development")
                            .font(.system(size: settings.scaled(12), weight: .semibold))
                            .foregroundStyle(.tint)

                        field("Want — what makes us care (the hook, wound, or contradiction)",
                              text: $want,
                              placeholder: "e.g. a boy who talks to trees because his father taught them to listen…",
                              minHeight: 56)
                        field("Goal — the concrete external goal",
                              text: $goal,
                              placeholder: "e.g. keep the tree standing before the cutter comes…",
                              minHeight: 56)
                        field("Flaw — the internal lack or lie they believe",
                              text: $flaw,
                              placeholder: "e.g. believes he must face everything alone…",
                              minHeight: 56)

                        HStack(spacing: 10) {
                            field("Emotion Start", text: $emotionStart,
                                  placeholder: "e.g. numb", minHeight: 44)
                            field("Emotion End", text: $emotionEnd,
                                  placeholder: "e.g. defiant", minHeight: 44)
                        }

                        field("Change — what changes them by the end (the lesson paid off)",
                              text: $change,
                              placeholder: "e.g. learns to ask for help — the tree becomes a bridge, not a wall…",
                              minHeight: 56)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                Button("Save") {
                    var updated = entity
                    updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.want = want.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.goal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.flaw = flaw.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.emotionStart = emotionStart.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.emotionEnd = emotionEnd.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.change = change.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSave(updated)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 420, idealHeight: 560)
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String, minHeight: CGFloat = 44) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: settings.scaled(11), weight: .medium))
                .foregroundStyle(.secondary)
            TextEditor(text: text)
                .font(.system(size: settings.scaled(12)))
                .frame(minHeight: minHeight)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: .textBackgroundColor)))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.primary.opacity(0.1)))
                .overlay(alignment: .topLeading) {
                    if text.wrappedValue.isEmpty {
                        Text(placeholder)
                            .font(.system(size: settings.scaled(11)))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }
                }
        }
    }
}

// MARK: - Character Interview Sheet

/// AI interview — asks the writer ONE question at a time to develop the
/// character's want, goal, flaw, emotional arc, and change. Answers are
/// mapped into the character's fields as the interview progresses.
private struct CharacterInterviewSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var library: TemplateLibraryStore
    @Environment(\.dismiss) private var dismiss

    let entity: StoryEntity
    /// Called when the sheet closes so the parent can reset its state.
    let onClose: () -> Void

    @State private var thread: [(question: String, answer: String)] = []
    @State private var currentQuestion: String?
    @State private var answerText = ""
    @State private var isAsking = false
    @State private var errorMessage: String?

    /// The live character copy that accumulates answers.
    @State private var working: StoryEntity

    init(entity: StoryEntity, onClose: @escaping () -> Void) {
        self.entity = entity
        self.onClose = onClose
        _working = State(initialValue: entity)
    }

    private var allFieldsDone: Bool {
        !working.want.isEmpty && !working.goal.isEmpty && !working.flaw.isEmpty &&
        !working.emotionStart.isEmpty && !working.emotionEnd.isEmpty && !working.change.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Interview: \(entity.name)")
                    .font(.title2.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Answer one question at a time. Each answer fills in the character's development — you can edit everything afterward.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // Q&A thread.
                    ForEach(Array(thread.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.question)
                                .font(.system(size: settings.scaled(11), weight: .semibold))
                                .foregroundStyle(.tint)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(item.answer)
                                .font(.system(size: settings.scaled(12)))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor)))
                    }

                    // Current question.
                    if let currentQuestion {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(currentQuestion)
                                .font(.system(size: settings.scaled(12), weight: .semibold))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)

                            TextEditor(text: $answerText)
                                .font(.system(size: settings.scaled(12)))
                                .frame(minHeight: 70)
                                .padding(6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color(nsColor: .textBackgroundColor)))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(Color.primary.opacity(0.1)))

                            HStack {
                                Button {
                                    submitAnswer()
                                } label: {
                                    if isAsking {
                                        HStack(spacing: 6) {
                                            ProgressView().controlSize(.small)
                                            Text("Asking…")
                                        }
                                    } else {
                                        Label(allFieldsDone ? "Finish" : "Answer",
                                              systemImage: "arrow.up.circle")
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(isAsking || answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                                if let errorMessage {
                                    Text(errorMessage)
                                        .font(.system(size: settings.scaled(10)))
                                        .foregroundStyle(.orange)
                                }

                                Spacer()
                            }
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor.opacity(0.06)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.25)))
                    } else if allFieldsDone {
                        Text("Interview complete — all fields are filled. Close to save, or keep editing in the editor.")
                            .font(.system(size: settings.scaled(12)))
                            .foregroundStyle(.green)
                    }
                }
            }

            Divider()

            HStack {
                Button("Save & Close") {
                    library.updateEntity(working)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 640, minHeight: 480, idealHeight: 600)
        .onAppear {
            guard currentQuestion == nil, thread.isEmpty else { return }
            askNextQuestion()
        }
        .onDisappear { onClose() }
    }

    // MARK: - Actions

    private func askNextQuestion() {
        isAsking = true
        errorMessage = nil

        Task { @MainActor in
            defer { isAsking = false }
            if let question = await ai.nextCharacterInterviewQuestion(for: working, wizard: wizard) {
                currentQuestion = question
            } else if case .failed(let msg) = ai.connection {
                errorMessage = msg
            }
        }
    }

    private func submitAnswer() {
        let answer = answerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty, let question = currentQuestion else { return }

        thread.append((question: question, answer: answer))
        answerText = ""
        currentQuestion = nil

        // Map the answer into the next empty field, in interview order.
        if working.want.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            working.want = answer
        } else if working.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            working.goal = answer
        } else if working.flaw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            working.flaw = answer
        } else if working.emotionStart.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            working.emotionStart = answer
        } else if working.emotionEnd.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            working.emotionEnd = answer
        } else if working.change.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            working.change = answer
        }

        library.updateEntity(working)

        // Ask the next question unless everything is filled.
        let done = !working.want.isEmpty && !working.goal.isEmpty &&
                   !working.flaw.isEmpty && !working.emotionStart.isEmpty &&
                   !working.emotionEnd.isEmpty && !working.change.isEmpty
        if !done {
            askNextQuestion()
        }
    }
}

// MARK: - Arc Review Sheet

/// Shows the AI's arc review for a character: verdict, want-vs-goal
/// tension, and flags for stalled arcs or un-answered flaws.
private struct ArcReviewSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let entity: StoryEntity

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Arc Check: \(entity.name)")
                    .font(.title2.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            if let result = entity.arcReviewResult {
                ScrollView {
                    Text(result)
                        .font(.system(size: settings.scaled(12)))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.purple.opacity(0.08)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.purple.opacity(0.2)))
                }
            } else {
                Spacer()
                Text("No review yet.")
                    .font(.system(size: settings.scaled(12)))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            }

            Divider()

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 340, idealHeight: 440)
    }
}
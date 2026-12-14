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

    /// Entity being edited, or nil when adding a new one.
    @State private var editingEntity: StoryEntity?
    @State private var showEditor = false

    /// New-entity form fields.
    @State private var newName = ""
    @State private var newNotes = ""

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

            Text("Track the people and places in your story. Add them by hand, or let AI read your beats and scene scripts to find them.")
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
                .buttonStyle(.borderedProminent)
                .disabled(isExtracting || !ai.isConfigured)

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
        .sheet(isPresented: $showEditor) {
            if let entity = editingEntity {
                EntityEditorSheet(entity: entity) { updated in
                    library.updateEntity(updated)
                }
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
                    if entity.isAIFound {
                        Label("AI", systemImage: "sparkles")
                            .font(.system(size: settings.scaled(8), weight: .semibold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.purple.opacity(0.15)))
                    }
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

            Button {
                editingEntity = entity
                showEditor = true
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
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct SavedTemplate: Identifiable, Codable, Equatable {
    let id: UUID
    var projectTitle: String
    var logline: String
    var plot: String
    var structure: ScriptStructure?
    var medium: Medium?
    var runtime: Runtime?
    var selectedGenres: [String]
    var entries: [String: String]
    var scenes: [SceneOutlineScene]
    var createdAt: Date
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, projectTitle, logline, plot, structure, medium, runtime, selectedGenres, entries, scenes, createdAt, updatedAt
    }

    init(
        id: UUID = UUID(),
        projectTitle: String,
        logline: String,
        plot: String,
        structure: ScriptStructure?,
        medium: Medium?,
        runtime: Runtime?,
        selectedGenres: [String],
        entries: [String: String],
        scenes: [SceneOutlineScene] = [],
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.projectTitle = projectTitle
        self.logline = logline
        self.plot = plot
        self.structure = structure
        self.medium = medium
        self.runtime = runtime
        self.selectedGenres = selectedGenres
        self.entries = entries
        self.scenes = scenes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        projectTitle = try container.decode(String.self, forKey: .projectTitle)
        logline = try container.decode(String.self, forKey: .logline)
        plot = try container.decode(String.self, forKey: .plot)
        structure = try container.decodeIfPresent(ScriptStructure.self, forKey: .structure)
        medium = try container.decodeIfPresent(Medium.self, forKey: .medium)
        runtime = try container.decodeIfPresent(Runtime.self, forKey: .runtime)
        selectedGenres = try container.decodeIfPresent([String].self, forKey: .selectedGenres) ?? []
        entries = try container.decodeIfPresent([String: String].self, forKey: .entries) ?? [:]
        scenes = try container.decodeIfPresent([SceneOutlineScene].self, forKey: .scenes) ?? []
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(projectTitle, forKey: .projectTitle)
        try container.encode(logline, forKey: .logline)
        try container.encode(plot, forKey: .plot)
        try container.encodeIfPresent(structure, forKey: .structure)
        try container.encodeIfPresent(medium, forKey: .medium)
        try container.encodeIfPresent(runtime, forKey: .runtime)
        try container.encode(selectedGenres, forKey: .selectedGenres)
        try container.encode(entries, forKey: .entries)
        try container.encode(scenes, forKey: .scenes)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    @MainActor
    init(from wizard: WizardState) {
        self.init(
            projectTitle: wizard.projectTitle,
            logline: wizard.logline,
            plot: wizard.plot,
            structure: wizard.structure,
            medium: wizard.medium,
            runtime: wizard.runtime,
            selectedGenres: wizard.selectedGenres,
            entries: wizard.entries,
            scenes: wizard.scenes
        )
    }

    @MainActor
    mutating func update(from wizard: WizardState) {
        projectTitle = wizard.projectTitle
        logline = wizard.logline
        plot = wizard.plot
        structure = wizard.structure
        medium = wizard.medium
        runtime = wizard.runtime
        selectedGenres = wizard.selectedGenres
        entries = wizard.entries
        scenes = wizard.scenes
        updatedAt = .now
    }

    var displayTitle: String {
        let trimmed = projectTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled Beat" : trimmed
    }

    var initials: String {
        let words = displayTitle
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
            .prefix(2)

        let letters = words.compactMap { $0.first }.map(String.init)
        let joined = letters.joined()
        return joined.isEmpty ? "UT" : joined.uppercased()
    }

    var subtitle: String {
        var parts: [String] = []
        if let structure { parts.append(structure.rawValue) }
        if let medium { parts.append(medium.rawValue) }
        if let runtime { parts.append(runtime.label) }
        if !selectedGenres.isEmpty { parts.append(selectedGenres.joined(separator: ", ")) }
        if parts.isEmpty { parts.append("No selections yet") }
        return parts.joined(separator: " · ")
    }

    var beatCount: Int {
        entries.values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }
}

/// A character or location tracked for the project. Entries can come from
/// AI extraction over beats/scripts or be added by hand.
///
/// Characters carry development fields a writer needs: what drives them,
/// what they want, the arc they travel, and the emotional change across
/// the story.
struct StoryEntity: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case character, location }

    let id: UUID
    var kind: Kind
    var name: String
    /// Short description — role, traits, or what the place is.
    var notes: String
    /// Where it was found: beat title, scene title, or "manual".
    var source: String
    /// True when AI extracted it (vs typed by the user).
    var isAIFound: Bool
    var createdAt: Date

    // MARK: Character development fields (characters only)

    /// What makes the audience care — the hook, wound, or contradiction.
    var want: String
    /// The external/concrete goal driving the story.
    var goal: String
    /// The internal lack or lie the character believes.
    var flaw: String
    /// Emotional state at the start of the story.
    var emotionStart: String
    /// Emotional state at the end — the arc's destination.
    var emotionEnd: String
    /// What changes them by the end (the lesson paid off).
    var change: String

    /// The last AI arc review result, shown in the Arc Check sheet.
    var arcReviewResult: String?

    /// The project (template) this entity belongs to. nil = legacy entity
    /// saved before per-project scoping; shown in every project until the
    /// user re-assigns it.
    var projectID: UUID?

    init(id: UUID = UUID(), kind: Kind, name: String, notes: String = "",
         source: String = "manual", isAIFound: Bool = false, createdAt: Date = .now,
         want: String = "", goal: String = "", flaw: String = "",
         emotionStart: String = "", emotionEnd: String = "", change: String = "",
         projectID: UUID? = nil) {
        self.id = id
        self.kind = kind
        self.name = name
        self.notes = notes
        self.source = source
        self.isAIFound = isAIFound
        self.createdAt = createdAt
        self.want = want
        self.goal = goal
        self.flaw = flaw
        self.emotionStart = emotionStart
        self.emotionEnd = emotionEnd
        self.change = change
        self.projectID = projectID
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, name, notes, source, isAIFound, createdAt
        case want, goal, flaw, emotionStart, emotionEnd, change, arcReviewResult
        case projectID
    }

    /// Lenient decoder: the development fields (want/goal/flaw/…) were added
    /// AFTER entities were first saved, so older files lack those keys.
    /// Without this, one missing key fails the ENTIRE templates.json decode
    /// and every project appears lost.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(Kind.self, forKey: .kind)
        name = try c.decode(String.self, forKey: .name)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "manual"
        isAIFound = try c.decodeIfPresent(Bool.self, forKey: .isAIFound) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        want = try c.decodeIfPresent(String.self, forKey: .want) ?? ""
        goal = try c.decodeIfPresent(String.self, forKey: .goal) ?? ""
        flaw = try c.decodeIfPresent(String.self, forKey: .flaw) ?? ""
        emotionStart = try c.decodeIfPresent(String.self, forKey: .emotionStart) ?? ""
        emotionEnd = try c.decodeIfPresent(String.self, forKey: .emotionEnd) ?? ""
        change = try c.decodeIfPresent(String.self, forKey: .change) ?? ""
        arcReviewResult = try c.decodeIfPresent(String.self, forKey: .arcReviewResult)
        projectID = try c.decodeIfPresent(UUID.self, forKey: .projectID)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(name, forKey: .name)
        try c.encode(notes, forKey: .notes)
        try c.encode(source, forKey: .source)
        try c.encode(isAIFound, forKey: .isAIFound)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(want, forKey: .want)
        try c.encode(goal, forKey: .goal)
        try c.encode(flaw, forKey: .flaw)
        try c.encode(emotionStart, forKey: .emotionStart)
        try c.encode(emotionEnd, forKey: .emotionEnd)
        try c.encode(change, forKey: .change)
        try c.encodeIfPresent(arcReviewResult, forKey: .arcReviewResult)
        try c.encodeIfPresent(projectID, forKey: .projectID)
    }

    /// True when any character development field has content.
    var hasDevelopment: Bool {
        kind == .character &&
        [want, goal, flaw, emotionStart, emotionEnd, change]
            .contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// A one-line emotional arc summary, e.g. "afraid → defiant".
    var emotionalArcLine: String? {
        guard kind == .character else { return nil }
        let start = emotionStart.trimmingCharacters(in: .whitespacesAndNewlines)
        let end = emotionEnd.trimmingCharacters(in: .whitespacesAndNewlines)
        if start.isEmpty && end.isEmpty { return nil }
        if start.isEmpty { return "→ \(end)" }
        if end.isEmpty { return "\(start) → ?" }
        return "\(start) → \(end)"
    }
}

/// An archived project — the saved template plus its characters/locations,
/// kept on disk so the project can be restored or permanently deleted later.
struct ArchivedProject: Identifiable, Codable, Equatable {
    let id: UUID
    var template: SavedTemplate
    var entities: [StoryEntity]
    var archivedAt: Date

    init(id: UUID = UUID(), template: SavedTemplate, entities: [StoryEntity] = [],
         archivedAt: Date = .now) {
        self.id = id
        self.template = template
        self.entities = entities
        self.archivedAt = archivedAt
    }

    var displayTitle: String { template.displayTitle }
}

/// A cleared beat or scene kept in the archive so it can be restored later.
struct ArchivedItem: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case beat, scene }

    let id: UUID
    var kind: Kind
    /// Beat key (for beats) or scene title (for scenes).
    var label: String
    /// Human-readable name shown in the archive UI (beat title or scene title).
    var displayLabel: String
    var text: String
    var archivedAt: Date

    init(id: UUID = UUID(), kind: Kind, label: String, text: String,
         displayLabel: String? = nil, archivedAt: Date = .now) {
        self.id = id
        self.kind = kind
        self.label = label
        self.displayLabel = displayLabel ?? label
        self.text = text
        self.archivedAt = archivedAt
    }
}

@MainActor
final class TemplateLibraryStore: ObservableObject {
    @Published private(set) var templates: [SavedTemplate] = []
    @Published var selectedTemplateID: UUID?
    @Published var projectOpenToken = UUID()
    /// Cleared beats/scenes awaiting possible restore.
    @Published private(set) var archive: [ArchivedItem] = []
    /// Characters and locations tracked for the project. Settable so the
    /// collaborator review can merge entity sections.
    @Published var entities: [StoryEntity] = []
    /// Archived projects awaiting possible restore or permanent delete.
    @Published private(set) var projectArchive: [ArchivedProject] = []

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    init() {
        load()
    }

    var selectedTemplate: SavedTemplate? {
        guard let selectedTemplateID else { return nil }
        return templates.first(where: { $0.id == selectedTemplateID })
    }

    /// Change tracker installed by the app. When set, every save records a
    /// change against the project's baseline so the writer can see what
    /// changed, revert, or lock it in.
    weak var changeTracker: ChangeTracker?

    /// Sync store installed by the app. Used to decide whether a project is
    /// part of a collaboration (linked to the API) — only those record
    /// change history. Pure-local projects stay local and record nothing.
    weak var syncStore: ProjectSyncStore?

    func saveCurrent(from wizard: WizardState, source: ChangeSource = .local) {
        var isNew = false
        if let selectedTemplateID, let index = templates.firstIndex(where: { $0.id == selectedTemplateID }) {
            templates[index].update(from: wizard)
        } else {
            let saved = SavedTemplate(from: wizard)
            templates.insert(saved, at: 0)
            selectedTemplateID = saved.id
            isNew = true
        }
        // Adopt any entities that were added before the project existed
        // (projectID == nil) so they belong to this project, not all of them.
        adoptUnscopedEntities()
        sortTemplates()
        persist()
        wizard.markSaved()  // Mark state as saved after successful persistence.

        // Record the change ONLY for collaborated (API-linked) projects.
        // Local-only projects stay local — no history, no badges.
        if let tracker = changeTracker, let selectedTemplate,
           syncStore?.remoteID(for: selectedTemplate.id) != nil {
            tracker.recordChange(for: selectedTemplate, isNew: isNew, source: source)
            // Collaborated projects push automatically — no manual Push.
            syncStore?.autoPushSelectedIfLinked()
        }
    }

    /// Assigns the current project to every entity that has no project yet.
    /// Called when the project is first saved so AI-found and hand-added
    /// entities stop leaking into other projects.
    private func adoptUnscopedEntities() {
        guard let selectedTemplateID else { return }
        var changed = false
        for index in entities.indices where entities[index].projectID == nil {
            entities[index].projectID = selectedTemplateID
            changed = true
        }
        if changed { persist() }
    }

    func open(_ template: SavedTemplate, into wizard: WizardState) {
        selectedTemplateID = template.id
        projectOpenToken = UUID()
        wizard.step = template.scenes.isEmpty ? .template : .outline
        wizard.structure = template.structure
        wizard.medium = template.medium
        wizard.runtime = template.runtime
        wizard.selectedGenres = template.selectedGenres
        // Update primary/secondary from selected genres
        if template.selectedGenres.count >= 1 {
            wizard.primaryGenreTitle = template.selectedGenres[0]
        }
        if template.selectedGenres.count >= 2 {
            wizard.secondaryGenreTitle = template.selectedGenres[1]
        }
        wizard.projectTitle = template.projectTitle
        wizard.logline = template.logline
        wizard.plot = template.plot
        wizard.entries = template.entries
        wizard.scenes = template.scenes
        wizard.markSaved()  // Opening a template sets the baseline for unsaved-changes tracking.
    }

    func startNewDraft(with wizard: WizardState) {
        // Flush the outgoing project's changes first so its content stays
        // attached to it, not the new draft.
        if selectedTemplateID != nil, wizard.hasUnsavedChanges {
            saveCurrent(from: wizard)
        }
        // Drop a placeholder project that only exists because entities were
        // added to it before any content was written.
        if let selectedTemplate,
           selectedTemplate.projectTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           selectedTemplate.logline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           selectedTemplate.plot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           selectedTemplate.entries.isEmpty,
           selectedTemplate.scenes.isEmpty {
            let placeholderID = selectedTemplate.id
            templates.removeAll { $0.id == placeholderID }
            entities.removeAll { $0.projectID == placeholderID }
        }
        selectedTemplateID = nil
        // Suppress the unsaved-changes alert while the new draft resets state,
        // so switching to a fresh project never prompts to save.
        projectOpenToken = UUID()
        wizard.reset()
        wizard.markSaved()
    }

    func delete(_ template: SavedTemplate) {
        templates.removeAll { $0.id == template.id }
        // Remove the project's characters/locations too — they belong to it.
        entities.removeAll { $0.projectID == template.id }
        if selectedTemplateID == template.id {
            selectedTemplateID = nil
        }
        persist()
    }

    func deleteSelected() {
        guard let selectedTemplate else { return }
        delete(selectedTemplate)
    }

    // MARK: - Project archive (safe delete)

    /// Moves a project into the archive instead of deleting it. The project
    /// and its characters/locations are kept on disk and can be restored.
    func archiveProject(_ template: SavedTemplate) {
        guard let index = templates.firstIndex(where: { $0.id == template.id }) else { return }
        let archived = ArchivedProject(
            template: templates[index],
            entities: entities.filter { $0.projectID == template.id })
        projectArchive.insert(archived, at: 0)
        templates.remove(at: index)
        entities.removeAll { $0.projectID == template.id }
        if selectedTemplateID == template.id {
            selectedTemplateID = nil
        }
        persist()
    }

    /// Restores an archived project back into the library.
    func unarchiveProject(_ archived: ArchivedProject) {
        guard let index = projectArchive.firstIndex(where: { $0.id == archived.id }) else { return }
        templates.insert(archived.template, at: 0)
        entities.append(contentsOf: archived.entities)
        projectArchive.remove(at: index)
        sortTemplates()
        persist()
    }

    /// Permanently deletes an archived project.
    func deleteArchivedProject(_ archived: ArchivedProject) {
        projectArchive.removeAll { $0.id == archived.id }
        persist()
    }

    private func load() {
        guard let url = storageURL, let data = try? Data(contentsOf: url) else {
            templates = []
            archive = []
            entities = []
            projectArchive = []
            return
        }

        do {
            let payload = try decoder.decode(StorePayload.self, from: data)
            templates = payload.templates
            archive = payload.archive
            entities = payload.entities ?? []
            projectArchive = payload.projectArchive ?? []
            sortTemplates()
        } catch {
            // Fall back to the legacy plain-array format.
            if let legacy = try? decoder.decode([SavedTemplate].self, from: data) {
                templates = legacy
                archive = []
                entities = []
                projectArchive = []
                sortTemplates()
            } else {
                // Last resort: decode templates and archive individually so a
                // single bad section (e.g. entities with unknown fields) can
                // never wipe the whole library.
                templates = (try? decoder.decode([SavedTemplate].self, from: data)) ?? []
                archive = (try? decoder.decode([ArchivedItem].self, from: data)) ?? []
                entities = (try? decoder.decode([StoryEntity].self, from: data)) ?? []
                projectArchive = (try? decoder.decode([ArchivedProject].self, from: data)) ?? []
                sortTemplates()
            }
        }
    }

    /// Persists the library to disk. Exposed so views (e.g. the change
    /// history revert flow) can save after mutating templates directly.
    func persistLibrary() {
        persist()
    }

    /// Replaces the stored copy of a project (used by the revert flow).
    func replaceTemplate(_ template: SavedTemplate) {
        guard let index = templates.firstIndex(where: { $0.id == template.id }) else {
            templates.insert(template, at: 0)
            sortTemplates()
            persist()
            return
        }
        templates[index] = template
        persist()
    }

    /// Returns the stored copy of a project, if present.
    func template(withID id: UUID) -> SavedTemplate? {
        templates.first(where: { $0.id == id })
    }

    /// Replaces all entities scoped to a project (used by the sync pull).
    func replaceEntities(_ newEntities: [StoryEntity], forProject projectID: UUID) {
        entities.removeAll { $0.projectID == projectID }
        entities.append(contentsOf: newEntities)
        persist()
    }

    private func persist() {
        guard let url = storageURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try encoder.encode(
                StorePayload(templates: templates, archive: archive,
                             entities: entities, projectArchive: projectArchive))
            try data.write(to: url, options: [.atomic])
        } catch {
            // Intentionally ignore persistence failures for local drafts.
        }
    }

    /// On-disk shape: templates, the beat/scene archive, story entities,
    /// and archived projects.
    private struct StorePayload: Codable {
        var templates: [SavedTemplate]
        var archive: [ArchivedItem]
        var entities: [StoryEntity]?
        var projectArchive: [ArchivedProject]?
    }

    // MARK: - Story entities (characters & locations)

    /// The project entities belong to — the currently selected template.
    /// nil when no project is open (entities then show unscoped).
    var currentProjectID: UUID? { selectedTemplateID }

    /// Adds an entity scoped to the current project, skipping duplicates
    /// (case-insensitive name match within the same kind, same project).
    /// Returns true when newly added.
    @discardableResult
    func addEntity(_ entity: StoryEntity) -> Bool {
        var scoped = entity
        if scoped.projectID == nil {
            // Scope to the open project; if none is open yet, create a
            // placeholder project so the entity is never shared by all
            // projects. It gets adopted properly on first save.
            scoped.projectID = selectedTemplateID ?? ensurePlaceholderProject()
        }
        let isDuplicate = entities.contains {
            $0.kind == scoped.kind &&
            $0.projectID == scoped.projectID &&
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(scoped.name.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        }
        guard !isDuplicate,
              !scoped.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        entities.append(scoped)
        persist()
        return true
    }

    func updateEntity(_ entity: StoryEntity) {
        guard let index = entities.firstIndex(where: { $0.id == entity.id }) else { return }
        entities[index] = entity
        persist()
    }

    /// Creates an empty placeholder project so entities added before the
    /// first save still get a project scope. Returns its id.
    private func ensurePlaceholderProject() -> UUID {
        let placeholder = SavedTemplate(
            projectTitle: "Untitled Beat",
            logline: "",
            plot: "",
            structure: nil,
            medium: nil,
            runtime: nil,
            selectedGenres: [],
            entries: [:],
            scenes: [])
        templates.insert(placeholder, at: 0)
        selectedTemplateID = placeholder.id
        return placeholder.id
    }

    func deleteEntity(_ entity: StoryEntity) {
        entities.removeAll { $0.id == entity.id }
        persist()
    }

    /// Deletes every entity of the given kind scoped to the CURRENT project.
    /// Entities belonging to other projects are untouched.
    func clearEntities(of kind: StoryEntity.Kind) {
        let projectID = selectedTemplateID
        entities.removeAll { entity in
            entity.kind == kind &&
            (projectID != nil ? entity.projectID == projectID : entity.projectID == nil)
        }
        persist()
    }

    /// Entities for the current project. When a project is open, ONLY its
    /// entities show — unscoped (projectID == nil) entities are adopted into
    /// the project on first save instead of appearing everywhere. With no
    /// project open, unscoped entities show so nothing is lost.
    func entities(of kind: StoryEntity.Kind) -> [StoryEntity] {
        let projectID = selectedTemplateID
        return entities
            .filter { entity in
                entity.kind == kind &&
                (projectID != nil ? entity.projectID == projectID : entity.projectID == nil)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func sortTemplates() {
        templates.sort { $0.updatedAt > $1.updatedAt }
    }

    // MARK: - Archive (safe clear for beats & scenes)

    /// Archives the given items and removes them from the wizard.
    /// For beats, `label` holds the beat key and `displayLabel` the beat title.
    func archiveItems(_ items: [ArchivedItem], from wizard: WizardState) {
        archive.insert(contentsOf: items, at: 0)
        for item in items {
            switch item.kind {
            case .beat:
                wizard.entries.removeValue(forKey: item.label)
            case .scene:
                wizard.scenes.removeAll { $0.id == item.id }
            }
        }
        wizard.normalizeSceneOutline()
        wizard.scheduleChangeDetection()
        persist()
    }

    /// Clears all beats (entries) into the archive.
    func archiveAllBeats(from wizard: WizardState) {
        let items = wizard.entries
            .filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { key, value in
                let title = wizard.beats.first(where: { $0.key == key })?.title ?? key
                return ArchivedItem(kind: .beat, label: key, text: value, displayLabel: title)
            }
        guard !items.isEmpty else { return }
        archiveItems(items, from: wizard)
    }

    /// Clears scene DETAILS into the archive but keeps the default scene
    /// shells. A scene is "default" when it has no written summary and still
    /// carries the generic placeholder title ("Scene N" / "New Scene") — those
    /// come from seeding and should survive a clear. Scenes with written
    /// content are archived and reset back to their empty default shell.
    func archiveAllScenes(from wizard: WizardState) {
        var items: [ArchivedItem] = []
        var resetIDs: Set<UUID> = []

        for scene in wizard.scenes {
            let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = scene.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let isGenericTitle = title.isEmpty
                || title.caseInsensitiveCompare("New Scene") == .orderedSame
                || title.caseInsensitiveCompare("Scene \(scene.beatSceneNumber)") == .orderedSame

            // Only archive scenes that actually have entered details.
            guard !summary.isEmpty || !isGenericTitle else { continue }

            items.append(ArchivedItem(id: scene.id, kind: .scene, label: scene.title,
                                      text: scene.summary, displayLabel: scene.title))
            resetIDs.insert(scene.id)
        }
        guard !items.isEmpty else { return }

        archive.insert(contentsOf: items, at: 0)
        for id in resetIDs {
            guard let index = wizard.scenes.firstIndex(where: { $0.id == id }) else { continue }
            // Keep the scene shell, wipe the entered details.
            wizard.scenes[index].summary = ""
            wizard.scenes[index].title = "Scene \(wizard.scenes[index].beatSceneNumber)"
            wizard.scenes[index].storyBeat = nil
            wizard.scenes[index].povCharacter = nil
            wizard.scenes[index].locationTime = nil
            wizard.scenes[index].action = nil
            wizard.scenes[index].conflict = nil
            wizard.scenes[index].emotionalChangeStart = nil
            wizard.scenes[index].emotionalChangeEnd = nil
            wizard.scenes[index].outcome = nil
            wizard.scenes[index].scriptText = nil
        }
        wizard.normalizeSceneOutline()
        wizard.scheduleChangeDetection()
        persist()
    }

    /// Restores one archived item back into the wizard. When a beat already
    /// has content, the restored text is appended so nothing is lost.
    @discardableResult
    func restoreItem(_ item: ArchivedItem, into wizard: WizardState) -> Bool {
        switch item.kind {
        case .beat:
            let existing = wizard.entries[item.label]?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if existing.isEmpty {
                wizard.entries[item.label] = item.text
            } else {
                wizard.entries[item.label] = existing + "\n\n" + item.text
            }
        case .scene:
            let scene = SceneOutlineScene(
                id: item.id,
                act: wizard.scenes.last?.act ?? 1,
                beatKey: wizard.scenes.last?.beatKey,
                beatSceneNumber: wizard.nextSceneNumber(for: wizard.scenes.last?.beatKey ?? ""),
                title: item.displayLabel.isEmpty ? "Restored Scene" : item.displayLabel,
                summary: item.text)
            wizard.scenes.append(scene)
            wizard.normalizeSceneOutline()
        }
        archive.removeAll { $0.id == item.id }
        wizard.scheduleChangeDetection()
        persist()
        return true
    }

    /// Restores every archived item of one kind.
    func restoreAll(_ kind: ArchivedItem.Kind, into wizard: WizardState) {
        for item in archive.filter({ $0.kind == kind }) {
            restoreItem(item, into: wizard)
        }
    }

    /// Permanently deletes archived items.
    func deleteArchived(_ ids: [UUID]) {
        archive.removeAll { ids.contains($0.id) }
        persist()
    }

    func deleteAllArchived(_ kind: ArchivedItem.Kind) {
        archive.removeAll { $0.kind == kind }
        persist()
    }

    private var storageURL: URL? {
        let fm = FileManager.default
        guard let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("CreateIT", isDirectory: true)
            .appendingPathComponent("templates.json")
    }

    /// Saves the current wizard state to a backup file selected by the user
    @MainActor
    func saveBackup(from wizard: WizardState) async -> (success: Bool, message: String) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(wizard.snapshot())

            // Show save panel
            let panel = NSSavePanel()
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = "project.createit-backup"

            if let backupType = UTType(filenameExtension: "createit-backup") {
                panel.allowedContentTypes = [backupType]
            }

            let result = panel.runModal()
            switch result {
            case .OK:
                guard let url = panel.url else {
                    return (false, "Save cancelled")
                }
                do {
                    try data.write(to: url, options: .atomic)
                    return (true, "Project state saved successfully to:\n\(url.path)")
                } catch {
                    return (false, "Save failed: \(error.localizedDescription)")
                }
            default:
                // User cancelled
                return (false, "Save cancelled")
            }
        } catch {
            return (false, "Encoding failed: \(error.localizedDescription)")
        }
    }

    /// Restores wizard state from a backup file selected by the user
    @MainActor
    func restoreBackup(into wizard: WizardState) async -> (success: Bool, message: String) {
        do {
            // Show open panel
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false

            if let backupType = UTType(filenameExtension: "createit-backup") {
                panel.allowedContentTypes = [backupType]
            }

            let result = panel.runModal()
            switch result {
            case .OK:
                guard let selectedURL = panel.url else {
                    return (false, "No file selected")
                }
                do {
                    let data = try Data(contentsOf: selectedURL)
                    let decoder = JSONDecoder()
                    let stateData = try decoder.decode(
                        WizardState.StateData.self, from: data)
                    wizard.apply(data: stateData)
                    return (true, "Project state restored successfully!")
                } catch {
                    return (false, "Restore failed: \(error.localizedDescription)")
                }
            default:
                // User cancelled
                return (false, "No file selected")
            }
        } catch {
            return (false, "Error: \(error.localizedDescription)")
        }
    }
}

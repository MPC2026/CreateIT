import Foundation
import SwiftUI

enum WizardStep: Int, CaseIterable, Codable {
    case structure
    case format
    case genreMode  // Legacy: kept for saved-state decoding; merged into .genre
    case genre      // Combined: pick mode + genres on one page
    case plot
    case template  // Note: .sample step was removed in v3.0b24 — no sample selection step
    case outline
    case finalDraft

    var title: String {
        switch self {
        case .structure: return "Structure"
        case .format:    return "Format"
        case .genreMode: return "Genre Mode"
        case .genre:     return "Genre"
        case .plot:      return "Plot"
        case .template:  return "Beats"
        case .outline:   return "Scenes"
        case .finalDraft:return "Final Draft"
        }
    }

    /// Steps shown in the indicator — genreMode is merged into genre.
    static var visibleCases: [WizardStep] {
        allCases.filter { $0 != .genreMode }
    }
}

@MainActor
final class WizardState: ObservableObject {
    // MARK: - State Data Struct
    struct StateData: Codable {
        var step: WizardStep
        var structure: ScriptStructure?
        var medium: Medium?
        var runtime: Runtime?
        var genreMode: GenreSelectionMode?
        var primaryGenreTitle: String?
        var secondaryGenreTitle: String?
        var selectedGenres: [String]  // All selected genres (for Primary & Secondary mode)
        var projectTitle: String
        var logline: String
        var plot: String
        var scenes: [SceneOutlineScene]
        var entries: [String: String]
    }

    @Published var step: WizardStep = .structure

    // Selections
    @Published var structure: ScriptStructure?
    @Published var medium: Medium?
    @Published var runtime: Runtime?
    @Published var genreMode: GenreSelectionMode?  // New: Primary Only or Primary & Secondary
    
    // Genre tracking (for Primary & Secondary mode)
    @Published var primaryGenreTitle: String?       // The first selected genre becomes primary
    @Published var secondaryGenreTitle: String?     // The second selected genre becomes secondary
    @Published var selectedGenres: [String] = []    // All genres selected by user

    // Project details
    @Published var projectTitle: String = ""
    @Published var logline: String = ""
    @Published var plot: String = ""
    @Published var scenes: [SceneOutlineScene] = []

    /// Writer's fill-in text, keyed by beat key.
    @Published var entries: [String: String] = [:]

    // MARK: - Unsaved Changes Tracking

    /// Snapshot of the last saved state, used to detect unsaved changes.
    @Published private var lastSavedSnapshot: StateData?

    /// Whether there are unsaved changes compared to the last saved state.
    @Published var hasUnsavedChanges: Bool = false

    /// Timer for debounced change detection.
    private var changeDetectionTimer: DispatchWorkItem?

    /// Optional auto-save hook, installed by the app. When set, change
    /// detection persists the project automatically instead of prompting.
    var onAutoSave: (() -> Void)?

    /// Marks the current state as saved (call after save operations).
    func markSaved() {
        lastSavedSnapshot = snapshot()
        hasUnsavedChanges = false
    }

    /// Schedules a debounced check for unsaved changes. Call this from any @Published setter or onChange.
    /// When an auto-save hook is installed, changed content is persisted
    /// automatically (debounced) instead of prompting the user.
    func scheduleChangeDetection() {
        changeDetectionTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if let onAutoSave = self.onAutoSave, self.hasUserContent() {
                    onAutoSave()
                } else {
                    self.checkForUnsavedChanges()
                }
            }
        }
        changeDetectionTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    /// Checks if current state differs from last saved snapshot.
    /// Only USER INPUT counts: wizard selections made by clicking through steps
    /// (structure, format, genre mode, genres) are navigation, not content.
    /// Real unsaved content = title, logline, plot, beat entries, or scenes.
    private func checkForUnsavedChanges() {
        guard let saved = lastSavedSnapshot else {
            // Never saved: only flag as unsaved if there's actual written content.
            hasUnsavedChanges = hasUserContent()
            return
        }

        let current = snapshot()
        hasUnsavedChanges = !statesEqual(current, saved)
    }

    /// Whether the project contains user-written content worth saving:
    /// title, logline, plot, beat entries, or scenes. Wizard selections alone
    /// (structure/format/genre) do NOT count — those are just navigation.
    private func hasUserContent() -> Bool {
        !projectTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !logline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !plot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !scenes.isEmpty ||
        entries.values.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }

    /// Whether the current state is effectively empty (no meaningful content).
    private func isEffectivelyEmpty() -> Bool {
        structure == nil && medium == nil && runtime == nil && genreMode == nil &&
        selectedGenres.isEmpty && projectTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        logline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        plot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        scenes.isEmpty && entries.values.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Compares two state snapshots for equality — deep comparison of USER CONTENT only.
    /// Wizard selections (structure, format, genre mode, genres) are excluded:
    /// clicking through steps is navigation, not content worth saving.
    private func statesEqual(_ a: StateData, _ b: StateData) -> Bool {
        // Compare user-written content fields only.
        guard a.projectTitle == b.projectTitle,
              a.logline == b.logline,
              a.plot == b.plot else { return false }

        // Deep-compare scenes (content, not just count).
        guard a.scenes.count == b.scenes.count else { return false }
        for (s1, s2) in zip(a.scenes, b.scenes) {
            guard s1.id == s2.id,
                  s1.act == s2.act,
                  s1.beatKey == s2.beatKey,
                  s1.beatSceneNumber == s2.beatSceneNumber,
                  s1.title == s2.title,
                  s1.summary == s2.summary else { return false }
        }

        // Deep-compare entries dictionary.
        guard a.entries.count == b.entries.count else { return false }
        for (key, value) in a.entries {
            guard b.entries[key] == value else { return false }
        }

        return true
    }

    // MARK: Derived

    var beats: [BeatTemplate] {
        guard let structure, let medium else { return [] }
        return BeatLibrary.beats(for: structure, medium: medium)
    }

    /// Whether the user can advance from the current step.
    var canAdvance: Bool {
        switch step {
        case .structure: return structure != nil
        case .format:    return medium != nil && runtime != nil
        case .genreMode: return genreMode != nil
        case .genre:
            // Combined step: mode must be chosen AND enough genres selected.
            guard genreMode != nil else { return false }
            // For Primary Only mode, need at least 1 genre
            // For Primary & Secondary mode, need exactly 2 genres
            if genreMode == .primarySecondary {
                return selectedGenres.count == 2
            } else {
                return selectedGenres.count >= 1
            }
        case .plot:      return true
        case .template:  return !beats.isEmpty
        case .outline:   return false
        case .finalDraft:return false
        }
    }

    // MARK: Navigation

    func next() {
        guard canAdvance else { return }
        if let nextStep = WizardStep(rawValue: step.rawValue + 1) {
            withAnimation(.easeInOut(duration: 0.25)) { step = nextStep }
        }
        scheduleChangeDetection()
    }

    func forceNext() {
        if let nextStep = WizardStep(rawValue: step.rawValue + 1) {
            withAnimation(.easeInOut(duration: 0.25)) { step = nextStep }
        }
        scheduleChangeDetection()
    }

    func back() {
        if let prevStep = WizardStep(rawValue: step.rawValue - 1) {
            withAnimation(.easeInOut(duration: 0.25)) { step = prevStep }
        }
        scheduleChangeDetection()
    }

    func go(to target: WizardStep) {
        let isCurrentOrEarlier = target.rawValue <= step.rawValue
        let isNextStep = target.rawValue == step.rawValue + 1 && canAdvance
        guard isCurrentOrEarlier || isNextStep else { return }
        withAnimation(.easeInOut(duration: 0.25)) { step = target }
        scheduleChangeDetection()
    }

    func reset() {
        withAnimation(.easeInOut(duration: 0.25)) {
            step = .structure
            structure = nil
            medium = nil
            runtime = nil
            genreMode = nil
            primaryGenreTitle = nil
            secondaryGenreTitle = nil
            selectedGenres = []
            projectTitle = ""
            logline = ""
            plot = ""
            scenes = []
            entries = [:]
        }
        lastSavedSnapshot = nil
        hasUnsavedChanges = false
    }

    // MARK: - Backup / Restore

    func snapshot() -> StateData {
        StateData(
            step: step,
            structure: structure,
            medium: medium,
            runtime: runtime,
            genreMode: genreMode,
            primaryGenreTitle: primaryGenreTitle,
            secondaryGenreTitle: secondaryGenreTitle,
            selectedGenres: selectedGenres,
            projectTitle: projectTitle,
            logline: logline,
            plot: plot,
            scenes: scenes,
            entries: entries
        )
    }

    func apply(data: StateData) {
        withAnimation(.easeInOut(duration: 0.25)) {
            self.step = data.step
            self.structure = data.structure
            self.medium = data.medium
            self.runtime = data.runtime
            self.genreMode = data.genreMode
            self.primaryGenreTitle = data.primaryGenreTitle
            self.secondaryGenreTitle = data.secondaryGenreTitle
            self.selectedGenres = data.selectedGenres
            self.projectTitle = data.projectTitle
            self.logline = data.logline
            self.plot = data.plot
            self.scenes = data.scenes
            self.entries = data.entries
        }
        markSaved()  // Loading a backup counts as "saved" state.
    }

    // MARK: - Genre Selection Methods

    /// Select genre mode (Primary Only or Primary & Secondary)
    func selectGenreMode(_ mode: GenreSelectionMode) {
        genreMode = mode
        selectedGenres = []
        primaryGenreTitle = nil
        secondaryGenreTitle = nil
        scheduleChangeDetection()
    }

    /// Add a genre to the selection list
    /// For Primary Only mode, only one genre allowed
    /// For Primary & Secondary mode, up to two genres allowed
    func addSelectedGenre(_ genreTitle: String) {
        guard let mode = genreMode else { return }
        
        if mode == .primaryOnly {
            // Only allow one genre for Primary Only mode
            selectedGenres = [genreTitle]
        } else if mode == .primarySecondary {
            // Allow up to two genres for Primary & Secondary mode
            if !selectedGenres.contains(genreTitle) {
                selectedGenres.append(genreTitle)
            }
        }
        
        // Update primary and secondary based on selection order
        if selectedGenres.count >= 1 {
            primaryGenreTitle = selectedGenres[0]
        }
        if selectedGenres.count >= 2 {
            secondaryGenreTitle = selectedGenres[1]
        }
        scheduleChangeDetection()
    }

    /// Clear genre selections
    func clearSelectedGenres() {
        selectedGenres = []
        primaryGenreTitle = nil
        secondaryGenreTitle = nil
        scheduleChangeDetection()
    }

    // When medium changes, keep the runtime valid for that medium.
    // Movies always use the standard feature length.
    func selectMedium(_ newMedium: Medium) {
        medium = newMedium
        let options = Runtime.options(for: newMedium)
        if newMedium == .movie {
            runtime = .feature
        } else if let current = runtime, !options.contains(current) {
            runtime = nil
        }
        scheduleChangeDetection()
    }

    /// Seeds a scene outline from the current beats and any beat drafts.
    func seedSceneOutlineFromBeats(replacing existing: Bool = false) {
        guard !beats.isEmpty else {
            scenes = []
            return
        }

        if !existing, !scenes.isEmpty {
            return
        }

        scenes = beats.flatMap { beat in
            let count = defaultSceneCount(for: beat)
            return (1...count).map { index in
                SceneOutlineScene(
                    act: beat.act,
                    beatKey: beat.key,
                    beatSceneNumber: index,
                    title: defaultSceneTitle(for: beat, sceneNumber: index, sceneCount: count),
                    summary: sceneSeedText(for: beat, sceneNumber: index, sceneCount: count))
            }
        }

        normalizeSceneOutline()
        // Re-title the generic "Scene N" placeholders with the GLOBAL
        // display number (orderedScenes position + 1) so the title matches
        // the number on the card and in the edit window. The per-beat
        // beatSceneNumber restarts at 1 each beat, which made "Scene 5"
        // appear on a card numbered 7.
        retitleGenericScenes()
    }

    /// Replaces generic "Scene N" titles with "BEAT TITLE — Scene N"
    /// where N is the GLOBAL display number (continuous 1..50+ across all
    /// beats). Only touches titles that are still generic — user-written
    /// titles are left alone.
    func retitleGenericScenes() {
        for index in scenes.indices {
            let trimmed = scenes[index].title.trimmingCharacters(in: .whitespacesAndNewlines)
            let isGeneric = trimmed.isEmpty
                || trimmed == "New Scene"
                || trimmed.range(of: "^Scene \\d+$", options: .regularExpression) != nil
                || trimmed.range(of: "^.+ — Scene \\d+$", options: .regularExpression) != nil
            guard isGeneric else { continue }
            let displayNumber = displaySceneNumber(for: scenes[index].id)
            let beatTitle = scenes[index].beatKey.flatMap { key in
                beats.first(where: { $0.key == key })?.title
            } ?? "Scene"
            scenes[index].title = "\(beatTitle) — Scene \(displayNumber)"
        }
    }

    func normalizeSceneOutline() {
        var counters: [String: Int] = [:]
        for index in scenes.indices {
            if let beatKey = scenes[index].beatKey {
                counters[beatKey, default: 0] += 1
                scenes[index].beatSceneNumber = counters[beatKey] ?? 1
            }
        }
        // Keep generic "Scene N" titles in sync with the global display
        // number — normalize runs on every board interaction (drag, add,
        // delete), so titles stay correct without a separate renumber pass.
        retitleGenericScenes()
    }

    func nextSceneNumber(for beatKey: String) -> Int {
        (scenes.filter { $0.beatKey == beatKey }.count) + 1
    }

    /// True when the plot has been written. AI beat/scene assistance requires
    /// this — beats and scenes are derived from the plot, so drafting them
    /// without one produces generic filler.
    var hasPlot: Bool {
        !plot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var orderedScenes: [SceneOutlineScene] {
        let beatOrder = Dictionary(uniqueKeysWithValues: beats.enumerated().map { ($1.key, $0) })
        return scenes.sorted {
            let lhsBeatIndex = beatOrder[$0.beatKey ?? ""] ?? Int.max
            let rhsBeatIndex = beatOrder[$1.beatKey ?? ""] ?? Int.max
            if lhsBeatIndex != rhsBeatIndex { return lhsBeatIndex < rhsBeatIndex }
            if $0.act != $1.act { return $0.act < $1.act }
            if $0.beatSceneNumber != $1.beatSceneNumber { return $0.beatSceneNumber < $1.beatSceneNumber }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    func displaySceneNumber(for sceneID: UUID) -> Int {
        orderedScenes.firstIndex(where: { $0.id == sceneID }).map { $0 + 1 } ?? 0
    }

    func sceneNumberLabel(for sceneID: UUID) -> String {
        guard let scene = scene(for: sceneID) else { return "Scene" }
        return "Scene \(displaySceneNumber(for: sceneID))"
    }

    func sceneDisplayHeading(for sceneID: UUID) -> String {
        guard let beatKey = scene(for: sceneID)?.beatKey,
              let beat = beats.first(where: { $0.key == beatKey }) else {
            return "Scene"
        }
        
        // Format: ACT X - BEAT NAME - SCENE Y
        guard let scene = scene(for: sceneID) else { return "Scene" }
        return "ACT \(scene.act) - \(beat.title.uppercased()) - SCENE \(scene.beatSceneNumber)"
    }

    func sceneTitleText(for sceneID: UUID) -> String {
        guard let scene = scene(for: sceneID) else { return "Scene" }
        let trimmed = scene.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let beat = beat(for: scene.beatKey) {
            return beat.title
        }
        return "Scene"
    }

    private func scene(for sceneID: UUID) -> SceneOutlineScene? {
        scenes.first(where: { $0.id == sceneID })
    }

    func beat(for beatKey: String?) -> BeatTemplate? {
        guard let beatKey else { return nil }
        return beats.first(where: { $0.key == beatKey })
    }

    private func defaultSceneCount(for beat: BeatTemplate) -> Int {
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
        default:
            let span = beat.endPct - beat.startPct
            switch span {
            case ..<7:  return 1
            case ..<16: return 2
            case ..<32: return 3
            default:    return 4
            }
        }
    }

    private func defaultSceneTitle(for beat: BeatTemplate, sceneNumber: Int, sceneCount: Int) -> String {
        // Just "Scene N" — the card header already shows the beat title and
        // scene number, so repeating them in the title was duplicate info.
        "Scene \(sceneNumber)"
    }

    private func sceneSeedText(for beat: BeatTemplate, sceneNumber: Int, sceneCount: Int) -> String {
        let draft = entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !draft.isEmpty {
            return draft
        }

        if sceneCount == 1 {
            return "Create a complete scene outline that covers the entire beat: \(beat.purpose)"
        }

        let positionDescription: String
        switch sceneNumber {
        case 1:
            positionDescription = "Start the beat by establishing the key situation and direction"
        case sceneCount:
            positionDescription = "Conclude this section of the beat to prepare for the next beat"
        default:
            positionDescription = "Develop the beat further by escalating tension and advancing the conflict"
        }
        
        return "\(positionDescription). Create a complete, self-contained scene outline that contributes to \(beat.purpose.lowercased())."
    }

    // MARK: Export

    /// Builds a plain-text outline of the whole project.
    func exportText() -> String {
        var lines: [String] = []
        let title = projectTitle.isEmpty ? "Untitled" : projectTitle
        lines.append("CREATEIT OUTLINE")
        lines.append("================")
        lines.append("")
        lines.append("TITLE: \(title)")
        if let structure { lines.append("STRUCTURE: \(structure.title)") }
        if let medium, let runtime { lines.append("FORMAT: \(medium.rawValue) · \(runtime.label)") }
        if !selectedGenres.isEmpty { let genreList = selectedGenres.joined(separator: ", "); lines.append("GENRE: \(genreList)") }
        if !logline.isEmpty {
            lines.append("")
            lines.append("LOGLINE: \(logline)")
        }
        if !plot.isEmpty {
            lines.append("")
            lines.append("PLOT:")
            lines.append(plot)
        }

        if !scenes.isEmpty {
            lines.append("")
            lines.append("SCENE OUTLINE:")
            lines.append("")
            for beat in beats {
                let beatScenes = scenes.filter { $0.beatKey == beat.key }
                guard !beatScenes.isEmpty else { continue }

                lines.append("")
                lines.append("\(beat.title)".uppercased())
                lines.append(String(repeating: "-", count: beat.title.count))
                for scene in beatScenes.sorted(by: { $0.beatSceneNumber < $1.beatSceneNumber }) {
                    lines.append("")
                    lines.append("• \(scene.title) [\(scene.beatSceneNumber)]")

                    func detailLine(_ label: String, _ value: String?) -> String? {
                        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
                        return "  \(label): \(value)"
                    }

                    if let pov = detailLine("POV", scene.povCharacter) { lines.append(pov) }
                    if let loc = detailLine("Location/Time", scene.locationTime) { lines.append(loc) }
                    if let storyBeat = detailLine("Story beat", scene.storyBeat) { lines.append(storyBeat) }

                    let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
                    if summary.isEmpty {
                        lines.append("  (No scene summary yet)")
                    } else {
                        lines.append("  \(summary)")
                    }

                    if let action = detailLine("Action", scene.action) { lines.append(action) }
                    if let conflict = detailLine("Conflict", scene.conflict) { lines.append(conflict) }
                    if let arc = scene.emotionalArcLine { lines.append("  Emotional change: \(arc)") }
                    if let outcome = detailLine("Outcome", scene.outcome) { lines.append(outcome) }
                }
            }
        }

        lines.append("")
        lines.append("----------------------------------------")
        lines.append("")

        var currentAct = -99
        for beat in beats {
            if beat.act != currentAct {
                currentAct = beat.act
                lines.append(beat.actLabel.uppercased())
                lines.append(String(repeating: "-", count: beat.actLabel.count))
            }
            let runtimeLabel = runtime.map { beat.timing(for: $0) } ?? ""
            lines.append("")
            lines.append("• \(beat.title)  [\(runtimeLabel)]")
            let written = entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if written.isEmpty {
                lines.append("  (\(beat.placeholder))")
            } else {
                lines.append("  \(written)")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private func sceneActLabel(for scene: SceneOutlineScene) -> String {
        beats.first(where: { $0.act == scene.act })?.actLabel ?? "Act \(scene.act)"
    }
}

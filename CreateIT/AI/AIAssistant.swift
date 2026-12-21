import Foundation
import SwiftUI

/// How the AI assistant helps: coach the writer, give directions, or write for them.
enum AIAssistMode: String, CaseIterable, Identifiable {
    /// Structured coaching notes: purpose, direction bullets, and a trap to avoid. (default)
    case coach = "Coach"
    /// Directional guidance only — never writes finished prose.
    case guide = "Guide"
    /// Writes complete beat/scene prose for the writer. AI-written text is styled distinctly.
    case write = "Write"

    var id: String { rawValue }

    /// Order shown in the settings picker.
    static var orderedCases: [AIAssistMode] { [.coach, .guide, .write] }

    var description: String {
        switch self {
        case .coach: return "Returns structured notes: purpose, direction ideas, and traps to avoid."
        case .guide: return "Suggests directions and questions — you write the words."
        case .write: return "Writes complete beat and scene prose for you. AI-written text is shown in italics."
        }
    }

    var symbol: String {
        switch self {
        case .coach: return "list.bullet.rectangle"
        case .guide: return "lightbulb"
        case .write: return "pencil.and.outline"
        }
    }

    // MARK: System prompts per task

    /// System prompt for drafting a single beat.
    func systemPrompt(forBeatDrafting beat: BeatTemplate) -> String {
        switch self {
        case .guide:
            return """
                You are a screenwriting MENTOR helping a writer develop the "\
                \(beat.title)" beat. NEVER write the scene or finished prose for \
                the writer. Instead give 2–4 short directional notes: what dramatic \
                question this beat must answer, one or two concrete image or action \
                suggestions, and a trap to avoid. Address the writer directly \
                ("Consider opening on…", "Ask yourself what she's hiding"). Plain text, \
                no headings.
                """
        case .write:
            return """
                You are a professional screenwriting assistant helping a writer outline a \
                script. You write concise, vivid beat descriptions in present tense. You \
                follow the writer's plot and the structural purpose of the requested beat. \
                Use the provided reference film only as a structural guide for pacing and \
                function — never copy its plot, characters, or lines. Respond with 2–4 \
                sentences of outline prose only, no headings or preamble.
                """
        case .coach:
            return """
                You are a screenwriting COACH giving structured notes for the "\
                \(beat.title)" beat. Respond in exactly this format, plain text:

                PURPOSE: one line on what this beat must accomplish dramatically.
                DIRECTION: 2–3 short bullets, each a question or concrete image prompt \
                the writer can act on. Never write finished scene prose.
                AVOID: one line naming a common trap for this beat.

                Output ONLY the final PURPOSE/DIRECTION/AVOID block. Do not show your \
                reasoning, planning, deliberation, or self-talk. No preamble, no \
                commentary, no restating these instructions.
                """
        }
    }

    /// System prompt for expanding a quick outline into fuller material.
    func systemPrompt(forOutlineExpansion beat: BeatTemplate) -> String {
        switch self {
        case .guide:
            return """
                You are a screenwriting MENTOR. The writer has a quick outline line for \
                the "\(beat.title)" beat and wants to develop it. NEVER write finished \
                prose. Give 2–4 short directional notes: what to emphasize, concrete \
                image or action ideas, and a question that sharpens the beat. Address \
                the writer directly. Plain text, no headings.
                """
        case .write:
            return """
                You are a professional screenwriting assistant helping a writer turn a quick \
                beat outline into fuller beat prose. Expand the provided outline into 2–4 \
                present-tense sentences that feel concrete, cinematic, and specific to the \
                beat's dramatic purpose. Keep the writer's intent intact. Return prose only \
                with no heading, label, or commentary.
                """
        case .coach:
            return """
                You are a screenwriting COACH reviewing the writer's outline line for the \
                "\(beat.title)" beat. Respond in exactly this format, plain text:

                PURPOSE: one line on the dramatic job of this beat.
                DIRECTION: 2–3 short bullets expanding their outline with questions or \
                concrete suggestions. Never write finished prose for them.
                AVOID: one line on a trap specific to their current approach.

                Output ONLY the final PURPOSE/DIRECTION/AVOID block. Do not show your \
                reasoning, planning, deliberation, or self-talk. No preamble, no \
                commentary, no restating these instructions.
                """
        }
    }

    /// System prompt for drafting a scene outline entry.
    func systemPrompt(forSceneDrafting beat: BeatTemplate, sceneIndex: Int, sceneCount: Int) -> String {
        let position = "Scene \(sceneIndex) of \(sceneCount) in the \"\(beat.title)\" beat."
        switch self {
        case .guide:
            return """
                You are a screenwriting MENTOR. \(position) NEVER write the scene for \
                the writer. Give 2–3 short directional notes: what this specific scene \
                must add to the beat's progression, one concrete staging or action idea, \
                and how it should differ from the surrounding scenes. Address the writer \
                directly. Plain text, no headings. Each scene must feel distinct within \
                the beat's sequence.
                """
        case .write:
            return """
                You are a professional screenwriting assistant helping a writer build a scene \
                outline from story beats. \(position) Turn the provided beat material into a concise scene \
                outline entry for one scene within the beat. Keep it specific, cinematic, and \
                easy to edit by hand.

                Respond in exactly this plain-text format, one field per line, no commentary:
                SUMMARY: 1–3 present-tense sentences describing the scene.
                POV: the character whose scene this is.
                LOCATION: setting and time of day.
                ACTION: what happens, in one or two sentences.
                CONFLICT: what the character wants and what stands in the way.
                EMOTION_START: the character's emotional state at the start of the scene.
                EMOTION_END: the character's emotional state at the end of the scene.
                OUTCOME: what changes as a result of this scene.

                IMPORTANT: Each scene must be unique and distinct from other scenes in the same beat. 
                Focus on creating a progressive sequence where each scene builds on the previous one.
                """
        case .coach:
            return """
                You are a screenwriting COACH. \(position) Respond in exactly this format, \
                plain text:

                PURPOSE: one line on what this scene must contribute to the beat.
                DIRECTION: 2 short bullets — a concrete idea and how it differs from \
                neighboring scenes. Never write the scene itself.
                AVOID: one line on a repetition or pacing trap here.

                Output ONLY the final PURPOSE/DIRECTION/AVOID block. Do not show your \
                reasoning, planning, deliberation, or self-talk. No preamble, no \
                commentary, no restating these instructions.
                """
        }
    }

    /// System prompt for the full story-outline pass. The outline format must stay
    /// parseable, so guidance modes still return one short line per beat.
    func systemPrompt(forStoryOutline beats: [BeatTemplate]) -> String {
        switch self {
        case .guide, .coach:
            return """
                You are a screenwriting MENTOR helping a writer plan their story outline. \
                Return only the final outline, not reasoning or commentary. Use the exact beat ids \
                provided by the app. For each beat give ONE short directional prompt — a question \
                or suggestion that guides the writer, NOT finished prose (e.g. "What does she \
                stand to lose here?"). Keep it under 15 words per beat. The writer will do the \
                actual writing from your prompts.
                """
        case .write:
            return """
                You are a professional screenwriting assistant helping a writer build a story \
                outline. Return only the final outline, not reasoning, analysis, or commentary. \
                Use the exact beat ids or exact beat titles provided by the app. Keep each beat \
                very short: one quick outline sentence, or at most two very short sentences. \
                The goal is to produce a compact beat-by-beat pass that can be expanded into full \
                beat prose later.
                """
        }
    }

    /// System prompt for free-form Q&A.
    func systemPrompt(forAnswering beat: BeatTemplate?) -> String {
        let focus = beat != nil ? "If a target beat is provided, focus on that beat." : ""
        switch self {
        case .guide:
            return """
                You are a screenwriting MENTOR. Answer the writer's prompt with directional \
                guidance only — questions, options, and concrete suggestions they can act on. \
                NEVER write finished scene prose or dialogue for them, even if asked to \
                continue a passage; instead describe the direction it should take. \(focus) \
                Keep the tone concise and practical. Plain text, no headings unless asked.
                """
        case .write:
            return """
                You are a professional screenwriting assistant helping a writer shape an \
                outline. Use the provided project context and target beat to answer the \
                writer's prompt with practical, specific guidance. Keep the tone concise \
                and useful. \(focus) If a target beat is provided, focus on that beat and write in \
                outline prose. Do not add headings unless the user explicitly asks for them.
                """
        case .coach:
            return """
                You are a screenwriting COACH. Answer the writer's prompt with structured, \
                practical notes — short bullets and questions rather than finished prose. \(focus) \
                Be specific to their project context. Keep it concise. Plain text, no headings \
                unless asked.
                """
        }
    }
}

/// Holds local-LLM connection settings and drives AI writing requests.
/// Settings persist in `UserDefaults` so the chosen endpoint and model
/// survive relaunches.
@MainActor
final class AIAssistant: ObservableObject {

    enum ConnectionState: Equatable {
        case unknown
        case connecting
        case connected(modelCount: Int)
        case failed(String)
    }

    @AppStorage("ai.baseURL") var baseURL: String = "http://127.0.0.1:1234"
    /// Optional API key for the server (Bearer token). Blank is fine for
    /// servers that don't require one (LM Studio, Ollama, etc.).
    @AppStorage("ai.apiKey") var apiKey: String = ""
    @AppStorage("ai.model") var model: String = ""
    @AppStorage("ai.temperature") var temperature: Double = 0.8
    /// How the AI helps: guide, write for me, or structured coaching notes.
    /// How the AI helps: coach, guide, or write. Defaults to Coach.
    @AppStorage("ai.assistMode") var assistMode: AIAssistMode = .coach
    /// When ON, text generated in Write mode is marked (italic + distinct font) so writers know it's AI-written.
    @AppStorage("ai.markAIContent") var markAIContent: Bool = true

    /// Keys of beats/scenes whose current text was generated by AI in Write mode.
    @Published var aiWrittenKeys: Set<String> = []

    /// Original AI-generated text per key, used to detect when user removes ALL ai content.
    @Published var originalAIText: [String: String] = [:]

    /// Records that a beat/scene key holds AI-written content (Write mode + marking ON).
    func markAIWritten(_ key: String, text: String) {
        guard assistMode == .write, markAIContent else { return }
        aiWrittenKeys.insert(key)
        originalAIText[key] = text
    }

    /// Updates the AI mark based on current text vs original. Clears only when ALL ai content is gone.
    func updateAIMark(_ key: String, currentText: String) {
        guard let original = originalAIText[key] else { return }
        // Check if any significant portion of the original AI text remains.
        let originalWords = Set(original.lowercased().split(separator: " ").map(String.init))
        let currentWords = Set(currentText.lowercased().split(separator: " ").map(String.init))
        let remainingWords = originalWords.intersection(currentWords)
        
        // If less than 30% of original words remain, consider it "all gone".
        let threshold = max(3, Int(Double(originalWords.count) * 0.3))
        if remainingWords.count < threshold {
            unmarkAIWritten(key)
        }
    }

    /// Clears the AI-written mark for a key (e.g. when ALL ai content is removed).
    func unmarkAIWritten(_ key: String) {
        aiWrittenKeys.remove(key)
        originalAIText.removeValue(forKey: key)
    }

    /// Whether a given key's content should be displayed as AI-written.
    func isAIWritten(_ key: String) -> Bool {
        markAIContent && aiWrittenKeys.contains(key)
    }

    /// Whether a key has BOTH AI and user-written content (mixed).
    func isMixedContent(_ key: String) -> Bool {
        guard let original = originalAIText[key], isAIWritten(key) else { return false }
        // This would need current text passed in; handled at view level instead.
        return false
    }

    /// Default server URL used by the "Auto" button in settings.
    static let defaultBaseURL = "http://127.0.0.1:1234"

    /// Builds a client with the current base URL + API key.
    private var client: LMStudioClient {
        var c = LMStudioClient(baseURL: baseURL)
        c.apiKey = apiKey
        return c
    }

    @Published var availableModels: [LMStudioClient.Model] = []
    
    // Persisted models for UI display when not connected
    private let persistedModelsKey = "ai.availableModels"
    
    @Published var connection: ConnectionState = .unknown
    /// Beat keys currently generating, so the UI can show per-beat spinners.
    @Published var generating: Set<String> = []
    @Published private(set) var lastOutlineResponse: String?

    enum OutlineError: LocalizedError {
        case noModelSelected
        case noBeatsAvailable
        case unparseableResponse(String)

        var errorDescription: String? {
            switch self {
            case .noModelSelected:
                return "Choose a model first."
            case .noBeatsAvailable:
                return "No beats are available for the current wizard selections."
            case .unparseableResponse(let preview):
                return
                    "LM Studio returned text the app could not parse as a story outline: \(preview)"
            }
        }
    }

    var isConfigured: Bool {
        if case .connected = connection { return !model.isEmpty }
        return false
    }

    // MARK: Connection

    func testConnection() async {
        connection = .connecting
        do {
            let models = try await client.listModels()
            availableModels = models
            model = models.first?.id ?? ""
            connection = .connected(modelCount: availableModels.count)
            // Persist models for future use
            savePersistedModels()
        } catch {
            availableModels = []
            model = ""
            connection = .failed(error.localizedDescription)
        }
    }
    
    /// Load persisted models from UserDefaults
    func loadPersistedModels() {
        guard let data = UserDefaults.standard.data(forKey: persistedModelsKey),
              let models = try? JSONDecoder().decode([LMStudioClient.Model].self, from: data) else {
            return
        }
        availableModels = models
    }
    
    /// Save current models to UserDefaults
    func savePersistedModels() {
        guard let data = try? JSONEncoder().encode(availableModels) else { return }
        UserDefaults.standard.set(data, forKey: persistedModelsKey)
    }

    // Ollama now uses OpenAI-compatible API, so no conversion needed

    // MARK: Generation

    /// Generates beat prose using the project context as guidance.
    func draftBeat(_ beat: BeatTemplate, wizard: WizardState) async -> String? {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }
        generating.insert(beat.key)
        defer { generating.remove(beat.key) }

        let system = assistMode.systemPrompt(forBeatDrafting: beat)

        var context = ""
        if let s = wizard.structure { context += "Structure: \(s.title)\n" }
        if let m = wizard.medium, let r = wizard.runtime {
            context += "Format: \(m.rawValue), \(r.label)\n"
        }
        if !wizard.selectedGenres.isEmpty { let genreList = wizard.selectedGenres.joined(separator: ", "); context += "Genre: (genreList)\n" }
        if !wizard.projectTitle.isEmpty { context += "Title: \(wizard.projectTitle)\n" }
        if !wizard.logline.isEmpty { context += "Logline: \(wizard.logline)\n" }
        if !wizard.plot.isEmpty { context += "Plot:\n\(wizard.plot)\n" }

        // Include any text the writer already started, to continue their voice.
        let existing =
            wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let existingBlock =
            existing.isEmpty
            ? "" : "The writer's draft so far (build on this, keep their intent):\n\(existing)\n"

        let user = """
            \(context)
            Write the "\(beat.title)" beat.
            Purpose of this beat: \(beat.purpose)
            \(existingBlock)
            Return only the beat description.
            """

        // Use the unified OpenAI-compatible client.
         do {
             let result = try await client.complete(
                 model: model,
                 system: system,
                 user: user,
                 temperature: temperature)
             markAIWritten(beat.key, text: result)
             return result
         } catch {
             if Self.isCancellation(error) { return nil }
             connection = .failed(error.localizedDescription)
             return nil
         }
    }

    /// Expands a quick outline line into fuller beat prose.
    func expandBeatOutline(_ outline: String, beat: BeatTemplate, wizard: WizardState) async
        -> String?
    {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }

        let trimmedOutline = outline.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedOutline.isEmpty else { return nil }

        generating.insert(beat.key)
        defer { generating.remove(beat.key) }

        let system = assistMode.systemPrompt(forOutlineExpansion: beat)

        let context = projectContext(for: wizard)
        let reference = referenceContext(for: wizard, beatKey: beat.key)

        let user = """
            Project context:
            \(context)

            \(reference)
            Beat:
            - Title: \(beat.title)
            - Purpose: \(beat.purpose)
            - Timing: \(beat.timing(for: wizard.runtime ?? .feature))

            Quick outline:
            \(trimmedOutline)

            Expand this into full beat prose.
            """

        // Use the unified OpenAI-compatible client.
         do {
             let result = try await client.complete(
                 model: model,
                 system: system,
                 user: user,
                 temperature: temperature,
                 maxTokens: 900)
             markAIWritten(beat.key, text: result)
             return result
         } catch {
             if Self.isCancellation(error) { return nil }
             connection = .failed(error.localizedDescription)
             return nil
         }
    }

    /// Drafts a scene outline row from a beat's existing material.
    ///
    /// The model is told to REVIEW three layers before writing: (1) the beat
    /// this scene belongs to, (2) the scene's own current details, and (3)
    /// the ENTIRE beats + scenes layout of the project — so the drafted
    /// scene follows the plot, fits its beat's progression, and slots
    /// correctly between the scenes before and after it.
    func draftSceneOutline(
        for beat: BeatTemplate,
        sceneID: UUID,
        sceneIndex: Int,
        sceneCount: Int,
        seedText: String,
        siblingSummaries: [String] = [],
        wizard: WizardState
    ) async -> String? {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }

        let trimmedSeed = seedText.trimmingCharacters(in: .whitespacesAndNewlines)

        let sceneKey = "scene:\(sceneID.uuidString)"
        generating.insert(sceneKey)
        defer { generating.remove(sceneKey) }

        let system = assistMode.systemPrompt(forSceneDrafting: beat, sceneIndex: sceneIndex, sceneCount: sceneCount)

        let context = projectContext(for: wizard)

        // The scene being edited, with whatever details the writer has
        // already entered — the model reviews these before drafting.
        let currentScene = wizard.scenes.first(where: { $0.id == sceneID })

        var user = """
            Project context:
            \(context)

            STEP 1 — REVIEW THE BEAT THIS SCENE BELONGS TO:
            - Title: \(beat.title)
            - Purpose: \(beat.purpose)
            - Timing: \(beat.timing(for: wizard.runtime ?? .feature))
            - Scene position: \(sceneIndex) of \(sceneCount)

            STEP 2 — REVIEW THE SCENE'S CURRENT DETAILS (the writer may have
            entered some or all of these; respect them and build on what's there):
            \(sceneDetailsContext(currentScene))

            STEP 3 — REVIEW THE ENTIRE BEATS + SCENES LAYOUT so this scene
            follows the plot and fits between its neighbors:
            \(fullLayoutContext(wizard, currentSceneID: sceneID))
            """

        // Seed text (the scene's summary field) if the writer typed anything.
        if !trimmedSeed.isEmpty {
            user += """


            The writer's current summary for this scene (seed — refine, don't discard):
            \(trimmedSeed)
            """
        }

        // Include sibling scenes so the model can differentiate instead of
        // repeating the same summary for every scene in the beat.
        let uniqueSiblings = siblingSummaries
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !uniqueSiblings.isEmpty {
            let siblingList = uniqueSiblings.enumerated().map { idx, text in
                "  \(idx + 1). \(text)"
            }.joined(separator: "\n")
            user += """


            Other scenes in this beat (ALREADY WRITTEN — do NOT repeat their content):
            \(siblingList)
            """
        }

        user += """


        Now decide what THIS scene should be: it must (a) serve the beat's
        purpose, (b) follow the plot established above, (c) advance the story
        from the scene before it, and (d) set up the scene after it. Write a
        unique scene outline entry for this scene that covers NEW story ground
        not present in any sibling scene. Never restate the same events,
        action, or outcome as a sibling scene.
        """

        // Use the unified OpenAI-compatible client.
         do {
             let result = try await client.complete(
                 model: model,
                 system: system,
                 user: user,
                 temperature: temperature,
                 maxTokens: 800)
             markAIWritten("scene:\(sceneID.uuidString)", text: result)
             return result
         } catch {
             if Self.isCancellation(error) { return nil }
             connection = .failed(error.localizedDescription)
             return nil
         }
    }

    /// Parses the structured scene draft response into a SceneOutlineScene patch.
    /// Returns nil when the response has no recognizable SUMMARY field (e.g. guide/coach modes).
    static func parseSceneDraft(_ response: String) -> (
        summary: String?, pov: String?, location: String?, action: String?,
        conflict: String?, emotionStart: String?, emotionEnd: String?, outcome: String?
    ) {
        let labels = ["SUMMARY", "POV", "LOCATION", "ACTION", "CONFLICT",
                      "EMOTION_START", "EMOTION_END", "OUTCOME"]
        var fields: [String: String] = [:]
        var currentLabel: String? = nil
        var buffer: [String] = []

        func flush() {
            if let label = currentLabel {
                let value = buffer.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { fields[label] = value }
            }
        }

        for rawLine in response.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            var matchedLabel: String? = nil
            for label in labels {
                if line.uppercased().hasPrefix(label + ":") || line.uppercased().hasPrefix(label + " -") {
                    matchedLabel = label
                    break
                }
            }
            if let matchedLabel {
                flush()
                currentLabel = matchedLabel
                let value = line.dropFirst(matchedLabel.count).trimmingCharacters(
                    in: CharacterSet(charactersIn: " :-"))
                buffer = value.isEmpty ? [] : [value]
            } else if currentLabel != nil {
                buffer.append(line)
            }
        }
        flush()

        guard fields["SUMMARY"] != nil || !fields.isEmpty else { return (nil, nil, nil, nil, nil, nil, nil, nil) }
        func clean(_ key: String) -> String? {
            guard let value = fields[key] else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return (clean("SUMMARY"), clean("POV"), clean("LOCATION"), clean("ACTION"),
                clean("CONFLICT"), clean("EMOTION_START"), clean("EMOTION_END"), clean("OUTCOME"))
    }

    /// Generates a beat-by-beat story outline keyed by beat id.
    func createStoryOutline(wizard: WizardState) async throws -> [String: String] {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            throw OutlineError.noModelSelected
        }

        let beats = wizard.beats
        guard !beats.isEmpty else {
            throw OutlineError.noBeatsAvailable
        }

        let system = assistMode.systemPrompt(forStoryOutline: beats)

        var context = ""
        if let s = wizard.structure { context += "Structure: \(s.title)\n" }
        if let m = wizard.medium, let r = wizard.runtime {
            context += "Format: \(m.rawValue), \(r.label)\n"
        }
        if !wizard.selectedGenres.isEmpty { let genreList = wizard.selectedGenres.joined(separator: ", "); context += "Genre: (genreList)\n" }
        if !wizard.projectTitle.isEmpty { context += "Title: \(wizard.projectTitle)\n" }
        if !wizard.logline.isEmpty { context += "Logline: \(wizard.logline)\n" }
        if !wizard.plot.isEmpty { context += "Plot:\n\(wizard.plot)\n" }

        var beatList = ""
        for beat in beats {
            beatList += """
                - \(beat.key): \(beat.title)
                  Purpose: \(beat.purpose)
                  Timing: \(beat.timing(for: wizard.runtime ?? .feature))
                """
            beatList += "\n"
        }

        let user = """
            Project context:
            \(context)

            Beat map:
            \(beatList)

            Existing beat drafts:
            \(existingDraftsContext(for: wizard))

            Return exactly one entry for each of these exact beats, in order.
            Keep each entry to a quick outline sentence.
            Do not skip any beats. Do not add preamble, explanation, or extra notes.
            \(beats.map { "- \($0.key): \($0.title)" }.joined(separator: "\n"))
            """

        // Use the unified OpenAI-compatible client.
         do {
             let response = try await client.complete(
                 model: model,
                 system: system,
                 user: user,
                 temperature: min(temperature, 0.2),
                 maxTokens: 4096)
             lastOutlineResponse = response
             if let outline = Self.parseOutlineResponse(
                 response,
                 beats: beats)
             {
                 return outline
             }

             return Self.fallbackOutline(from: response, beats: beats)
         } catch {
             if Self.isCancellation(error) { throw CancellationError() }
             connection = .failed(error.localizedDescription)
             throw error
         }
    }

    /// Answers a free-form prompt using the current project as context.
    /// When a beat is provided, the answer is tailored to that beat.
    func answerPrompt(_ prompt: String, beat: BeatTemplate?, wizard: WizardState) async -> String? {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }

        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { return nil }

        let context = projectContext(for: wizard)
        let reference = referenceContext(for: wizard, beatKey: beat?.key)
        let beatInstructions: String
        if let beat {
            beatInstructions = """
                Target beat:
                - Title: \(beat.title)
                - Purpose: \(beat.purpose)
                - Timing: \(beat.timing(for: wizard.runtime ?? .feature))
                """
        } else {
            beatInstructions = "Target beat: none specified."
        }

        // Use the unified OpenAI-compatible client.
         do {
             return try await client.complete(
                 model: model,
                 system: assistMode.systemPrompt(forAnswering: beat),
                 user: """
                     Project context:
                     \(context)

                     \(reference)
                     \(beatInstructions)

                     Writer prompt:
                     \(trimmedPrompt)

                     Respond directly to the prompt.
                     """,
                 temperature: temperature,
                 maxTokens: 600)
         } catch {
             if Self.isCancellation(error) { return nil }
             connection = .failed(error.localizedDescription)
             return nil
         }
    }

    /// Analyzes the user's plot and returns structured feedback: organized sections, missing details, suggestions.
    func analyzePlot(wizard: WizardState) async -> PlotAnalysisResult {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return PlotAnalysisResult()
        }

        let plotText = wizard.plot.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plotText.isEmpty else { return PlotAnalysisResult() }

        let context = projectContext(for: wizard)

        let system = """
            You are a screenwriting ANALYST reviewing a writer's plot. Your job:

            1. ORGANIZE the plot into clear sections (e.g., Setup, Inciting Incident, Rising Action, Midpoint, Crisis, Climax, Resolution). Use the writer's own words where possible — do NOT rewrite or embellish. Label each section as "user" if it comes directly from their text, or "ai" only if you had to infer/add structure.

            2. IDENTIFY MISSING DETAILS — plot holes, unexplained motivations, missing character arcs, unclear stakes, gaps between acts. Be specific and actionable.

            3. SUGGEST IMPROVEMENTS — concrete next steps to bring the plot home or advance it.

            Return your response in this EXACT format (plain text, no markdown):

            SECTIONS:
            [Section Title]|user or ai|Content from writer's plot...

            MISSING:
            - Specific missing detail #1
            - Specific missing detail #2

            SUGGESTIONS:
            - Concrete suggestion #1
            - Concrete suggestion #2

            If a category has no items, write "NONE" after the header.
            """

        let user = """
            Project context:
            \(context)

            Writer's plot:
            \(plotText)

            Analyze this plot according to the instructions. Use the writer's own words for sections marked "user".
            """

        do {
            let response = try await client.complete(
                model: model,
                system: system,
                user: user,
                temperature: min(temperature, 0.4),
                maxTokens: 2000)

            return Self.parsePlotAnalysis(response)
        } catch {
            if Self.isCancellation(error) { return PlotAnalysisResult() }
            connection = .failed(error.localizedDescription)
            return PlotAnalysisResult()
        }
    }

    /// Parses the structured plot analysis response into a PlotAnalysisResult.
    private static func parsePlotAnalysis(_ text: String) -> PlotAnalysisResult {
        var result = PlotAnalysisResult()

        let lines = text.components(separatedBy: .newlines)
        var currentSection = ""

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            if line.hasPrefix("SECTIONS:") { currentSection = "sections"; continue }
            if line.hasPrefix("MISSING:") { currentSection = "missing"; continue }
            if line.hasPrefix("SUGGESTIONS:") { currentSection = "suggestions"; continue }

            switch currentSection {
            case "sections":
                // Format: Title|user/ai|Content...
                let parts = line.split(separator: "|", maxSplits: 2).map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count >= 3 {
                    let isAI = parts[1].lowercased().hasPrefix("ai")
                    result.organizedPlot.append(PlotAnalysisSection(
                        title: parts[0],
                        content: parts[2],
                        isAIWritten: isAI
                    ))
                } else if line != "NONE" {
                    // Fallback: treat as a single section without explicit labeling
                    result.organizedPlot.append(PlotAnalysisSection(
                        title: "Plot",
                        content: line,
                        isAIWritten: false
                    ))
                }

            case "missing":
                let cleaned = line.hasPrefix("-") ? String(line.dropFirst()).trimmingCharacters(in: .whitespaces) : line
                if cleaned != "NONE" && !cleaned.isEmpty {
                    result.missingDetails.append(cleaned)
                }

            case "suggestions":
                let cleaned = line.hasPrefix("-") ? String(line.dropFirst()).trimmingCharacters(in: .whitespaces) : line
                if cleaned != "NONE" && !cleaned.isEmpty {
                    result.suggestions.append(cleaned)
                }

            default:
                break
            }
        }

        return result
    }

    /// Renders the scene being edited (its rich card fields) for the AI to
    /// review before drafting. Returns a short "nothing entered yet" line
    /// when the scene is empty.
    private func sceneDetailsContext(_ scene: SceneOutlineScene?) -> String {
        guard let scene else { return "  (scene not found in the outline)" }
        var lines: [String] = []
        func add(_ label: String, _ value: String?) {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { lines.append("  \(label): \(trimmed)") }
        }
        add("Title", scene.title)
        add("Summary", scene.summary)
        add("Act/Beat", scene.storyBeat)
        add("Characters", scene.povCharacter)
        add("Location/Time", scene.locationTime)
        add("Action", scene.action)
        add("Conflict", scene.conflict)
        add("Emotional change", scene.emotionalChangeStart.map { start in
            let end = scene.emotionalChangeEnd?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return end.isEmpty ? start : "\(start) → \(end)"
        })
        add("Outcome", scene.outcome)
        return lines.isEmpty ? "  (no details entered yet — the writer wants you to propose them)" : lines.joined(separator: "\n")
    }

    /// Renders the ENTIRE beats + scenes layout: every beat with its purpose
    /// and draft, and every scene in story order with its position, so the
    /// model can see where this scene sits in the whole story.
    private func fullLayoutContext(_ wizard: WizardState, currentSceneID: UUID) -> String {
        var lines: [String] = []

        // Beats in order, with purpose + any drafted prose.
        lines.append("BEATS (in order):")
        for (i, beat) in wizard.beats.enumerated() {
            let draft = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let draftNote = draft.isEmpty ? "" : " — draft: \(draft)"
            lines.append("  \(i + 1). [Act \(beat.act)] \(beat.title): \(beat.purpose)\(draftNote)")
        }

        // Scenes in story order, grouped by beat, marking the current one.
        lines.append("")
        lines.append("SCENES (in story order — the current scene is marked <<<):")
        for scene in wizard.scenes {
            let beatTitle = wizard.beats.first(where: { $0.key == scene.beatKey })?.title ?? "Act \(scene.act)"
            let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            let summaryNote = summary.isEmpty ? "(empty)" : summary
            let marker = scene.id == currentSceneID ? " <<<" : ""
            lines.append("  [\(beatTitle)] Scene \(scene.beatSceneNumber) — \(scene.title)\(marker): \(summaryNote)")
        }

        return lines.joined(separator: "\n")
    }

    private func projectContext(for wizard: WizardState) -> String {
        var context = ""
        if let s = wizard.structure { context += "Structure: \(s.title)\n" }
        if let m = wizard.medium, let r = wizard.runtime {
            context += "Format: \(m.rawValue), \(r.label)\n"
        }
        if !wizard.selectedGenres.isEmpty { let genreList = wizard.selectedGenres.joined(separator: ", "); context += "Genre: (genreList)\n" }
        if !wizard.projectTitle.isEmpty { context += "Title: \(wizard.projectTitle)\n" }
        if !wizard.logline.isEmpty { context += "Logline: \(wizard.logline)\n" }
        if !wizard.plot.isEmpty { context += "Plot:\n\(wizard.plot)\n" }
        if !wizard.scenes.isEmpty {
            context += "Scene outline:\n"
            for scene in wizard.scenes {
                let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !summary.isEmpty else { continue }
                context += "- \(scene.title): \(summary)\n"
            }
        }
        if !wizard.entries.isEmpty {
            context += "Beat draft notes:\n"
            for beat in wizard.beats {
                let written =
                    wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !written.isEmpty else { continue }
                context += "- \(beat.title): \(written)\n"
            }
        }
        return context.isEmpty ? "No project details have been entered yet." : context
    }

    // Note: referenceContext removed in v3.0b24 - no sample selection step
    private func referenceContext(for wizard: WizardState, beatKey: String?) -> String {
        ""  // No sample movie reference available
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return Task.isCancelled
    }

    private func existingDraftsContext(for wizard: WizardState) -> String {
        guard !wizard.entries.isEmpty else { return "No beat drafts yet." }

        var context = ""
        for beat in wizard.beats {
            let written =
                wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !written.isEmpty else { continue }
            context += "- \(beat.key): \(written)\n"
        }
        return context.isEmpty ? "No beat drafts yet." : context
    }

    private static func parseOutlineResponse(_ text: String, beats: [BeatTemplate]) -> [String:
        String]?
    {
        let aliases = outlineAliases(for: beats)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = stripMarkdownFences(from: trimmed)

        let objectCandidates = jsonObjectCandidates(from: stripped)
        for candidate in objectCandidates {
            if let result = parseOutlineJSONObject(candidate, aliases: aliases), !result.isEmpty {
                return result
            }
        }

        if let result = parseOutlineKeyValueLines(stripped, aliases: aliases), !result.isEmpty {
            return result
        }

        if let result = parseOutlineHeadingSections(stripped, aliases: aliases), !result.isEmpty {
            return result
        }

        if let result = parseOutlineSequentially(stripped, beats: beats), !result.isEmpty {
            return result
        }

        return nil
    }

    private static func responsePreview(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 120 { return "\"\(trimmed)\"" }
        let index = trimmed.index(trimmed.startIndex, offsetBy: 120)
        return "\"\(trimmed[..<index])…\""
    }

    private static func parseOutlineJSONObject(_ text: String, aliases: [String: String])
        -> [String: String]?
    {
        guard let data = text.data(using: .utf8) else { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        var result: [String: String] = [:]
        for (key, value) in object {
            guard let canonicalKey = canonicalBeatKey(from: key, aliases: aliases) else { continue }
            if let string = value as? String {
                let cleaned = string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty { result[canonicalKey] = cleaned }
                continue
            }
            if let nested = value as? [String: Any] {
                if let string = nested["text"] as? String ?? nested["outline"] as? String ?? nested[
                    "content"] as? String
                {
                    let cleaned = string.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleaned.isEmpty { result[canonicalKey] = cleaned }
                }
            }
        }
        return result
    }

    private static func parseOutlineKeyValueLines(_ text: String, aliases: [String: String])
        -> [String: String]?
    {
        let lines = text.components(separatedBy: .newlines)
        var result: [String: String] = [:]
        var currentKey: String?

        for rawLine in lines {
            let line = stripBulletPrefix(rawLine.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !line.isEmpty else { continue }

            if let colonIndex = line.firstIndex(of: ":") {
                let key = String(line[..<colonIndex]).trimmingCharacters(
                    in: .whitespacesAndNewlines)
                let value = String(line[line.index(after: colonIndex)...]).trimmingCharacters(
                    in: .whitespacesAndNewlines)
                if let canonicalKey = canonicalBeatKey(from: key, aliases: aliases), !value.isEmpty
                {
                    currentKey = canonicalKey
                    result[canonicalKey] = value
                    continue
                }
            }

            if let key = currentKey {
                let existing = result[key, default: ""]
                result[key] = existing.isEmpty ? line : "\(existing) \(line)"
            }
        }

        return result.isEmpty ? nil : result
    }

    private static func parseOutlineHeadingSections(_ text: String, aliases: [String: String])
        -> [String: String]?
    {
        let lines = text.components(separatedBy: .newlines)
        var result: [String: String] = [:]
        var currentKey: String?

        for rawLine in lines {
            let line = stripBulletPrefix(rawLine.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !line.isEmpty else { continue }

            let heading = stripHeadingPrefix(line)
            if let canonicalKey = canonicalBeatKey(from: heading, aliases: aliases) {
                currentKey = canonicalKey
                if let colonIndex = line.firstIndex(of: ":") {
                    let value = String(line[line.index(after: colonIndex)...]).trimmingCharacters(
                        in: .whitespacesAndNewlines)
                    if !value.isEmpty {
                        result[canonicalKey] = value
                    }
                }
                continue
            }

            if let key = currentKey {
                let existing = result[key, default: ""]
                result[key] = existing.isEmpty ? line : "\(existing) \(line)"
            }
        }

        return result.isEmpty ? nil : result
    }

    private static func outlineAliases(for beats: [BeatTemplate]) -> [String: String] {
        var aliases: [String: String] = [:]
        for beat in beats {
            aliases[normalizeBeatLabel(beat.key)] = beat.key
            aliases[normalizeBeatLabel(beat.title)] = beat.key
        }
        return aliases
    }

    private static func canonicalBeatKey(from label: String, aliases: [String: String]) -> String? {
        aliases[normalizeBeatLabel(label)]
    }

    private static func normalizeBeatLabel(_ label: String) -> String {
        let lowered = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return lowered.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(
            String.init
        ).joined()
    }

    private static func stripMarkdownFences(from text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            cleaned = cleaned.replacingOccurrences(of: "```json", with: "")
            cleaned = cleaned.replacingOccurrences(of: "```JSON", with: "")
            cleaned = cleaned.replacingOccurrences(of: "```", with: "")
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func jsonObjectCandidates(from text: String) -> [String] {
        var candidates: [String] = []
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") {
            candidates.append(String(trimmed[start...end]))
        }
        if let start = trimmed.firstIndex(of: "["), let end = trimmed.lastIndex(of: "]") {
            candidates.append(String(trimmed[start...end]))
        }
        candidates.append(trimmed)
        candidates.append(trimmed.replacingOccurrences(of: ",\n}", with: "\n}"))
        candidates.append(trimmed.replacingOccurrences(of: ",}", with: "}"))
        return candidates
    }

    private static func stripBulletPrefix(_ line: String) -> String {
        var cleaned = line
        while cleaned.hasPrefix("-") || cleaned.hasPrefix("•") || cleaned.hasPrefix("–")
            || cleaned.hasPrefix("*")
        {
            cleaned.removeFirst()
            cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        }

        if let dotIndex = cleaned.firstIndex(where: { $0 == "." }),
            cleaned[..<dotIndex].allSatisfy({ $0.isNumber })
        {
            cleaned = String(cleaned[cleaned.index(after: dotIndex)...]).trimmingCharacters(
                in: .whitespaces)
        }

        return cleaned
    }

    private static func stripHeadingPrefix(_ line: String) -> String {
        var cleaned = line.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix("#") {
            cleaned.removeFirst()
            cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        }

        if let colonIndex = cleaned.firstIndex(of: ":") {
            return String(cleaned[..<colonIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return cleaned
    }

    private static func parseOutlineSequentially(_ text: String, beats: [BeatTemplate]) -> [String:
        String]?
    {
        let paragraphs =
            text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { !isGenericOutlineNoise($0) }

        guard !paragraphs.isEmpty else { return nil }

        var result: [String: String] = [:]
        var paragraphIndex = 0

        for beat in beats {
            guard paragraphIndex < paragraphs.count else { break }
            let collected = collectParagraphs(from: paragraphs, startingAt: &paragraphIndex)
            if !collected.isEmpty {
                result[beat.key] = collected
            }
        }

        return result.isEmpty ? nil : result
    }

    private static func fallbackOutline(from text: String, beats: [BeatTemplate]) -> [String:
        String]
    {
        let paragraphs =
            text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let chunks: [String]
        if paragraphs.count > 1 {
            chunks = paragraphs
        } else {
            chunks = splitIntoSentences(text)
        }

        guard !beats.isEmpty else { return [:] }

        let usableChunks =
            chunks.isEmpty ? [text.trimmingCharacters(in: .whitespacesAndNewlines)] : chunks
        var result: [String: String] = [:]

        for (index, beat) in beats.enumerated() {
            let chunkIndex = min(index, usableChunks.count - 1)
            let chunk = usableChunks[chunkIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !chunk.isEmpty else { continue }
            result[beat.key] = chunk
        }

        return result
    }

    private static func splitIntoSentences(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let nsText = trimmed as NSString
        var sentences: [String] = []
        nsText.enumerateSubstrings(
            in: NSRange(location: 0, length: nsText.length),
            options: [.bySentences, .substringNotRequired]
        ) { _, range, _, _ in
            let sentence = nsText.substring(with: range).trimmingCharacters(
                in: .whitespacesAndNewlines)
            if !sentence.isEmpty {
                sentences.append(sentence)
            }
        }
        return sentences.isEmpty ? [trimmed] : sentences
    }

    private static func collectParagraphs(from paragraphs: [String], startingAt index: inout Int)
        -> String
    {
        guard index < paragraphs.count else { return "" }

        var pieces: [String] = []
        let first = paragraphs[index]
        pieces.append(first)
        index += 1

        while index < paragraphs.count {
            let paragraph = paragraphs[index]
            if looksLikeNewBeatHeading(paragraph) && !pieces.isEmpty {
                break
            }
            if paragraph.lowercased().hasPrefix("act ") || paragraph.lowercased().hasPrefix("beat ")
            {
                break
            }
            if paragraph.count > 220 && pieces.count > 0 {
                break
            }
            pieces.append(paragraph)
            index += 1
            if pieces.joined(separator: " ").count > 260 {
                break
            }
        }

        return pieces.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func looksLikeNewBeatHeading(_ line: String) -> Bool {
        let stripped = stripHeadingPrefix(stripBulletPrefix(line))
        return stripped.lowercased().hasPrefix("act ") || stripped.lowercased().hasPrefix("beat ")
    }

    private static func isGenericOutlineNoise(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.hasPrefix("here is") || lower.hasPrefix("here's")
            || lower.hasPrefix("below is") || lower.hasPrefix("outline:")
            || lower.hasPrefix("story outline") || lower == "json" || lower == "markdown"
    }

    // MARK: - Logline Generation

    /// Generates a logline using the structured parts and optional description.
    /// All four core fields (character, goal, conflict, stakes) must be non-empty.
    func generateLogline(
        character: String,
        goal: String,
        conflict: String,
        stakes: String,
        description: String,
        wizard: WizardState
    ) async -> String? {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }

        // Require all four core fields to be filled in.
        let trimmedCharacter = character.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedGoal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedConflict = conflict.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedStakes = stakes.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedCharacter.isEmpty,
              !trimmedGoal.isEmpty,
              !trimmedConflict.isEmpty,
              !trimmedStakes.isEmpty else {
            connection = .failed("Please fill in all four fields: Protagonist, Goal, Conflict, and Stakes.")
            return nil
        }

        let context = projectContext(for: wizard)

        let user = """
            Project context:
            \(context)

            Logline components (all provided by the writer):
            - Protagonist: \(trimmedCharacter)
            - Goal: \(trimmedGoal)
            - Conflict/Antagonist: \(trimmedConflict)
            - Stakes: \(trimmedStakes)

            Additional description from writer:
            \(description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "None" : description)

            Using ONLY the writer's provided components above, write a compelling logline (1-2 sentences, max 35 words).
            Do not invent new characters, goals, or conflicts — use what the writer gave you.
            Return only the logline text. No preamble or explanation.
            """

        let system = """
            You are a screenwriting assistant helping craft loglines from the writer's own story elements. \
            A logline is 1-2 sentences that capture the essence of a story: who wants what, and what's in the way. \
            Use ONLY the components provided by the writer — do not invent new plot elements, characters, or conflicts. \
            Be concise (max 35 words), specific, and compelling. Use present tense. \
            Return only the logline text with no preamble or explanation.

            INDUSTRY LOGLINE RULES (follow these strictly):
            1. NEVER use proper names — replace them with descriptive traits \
               (e.g., "a grumpy widower" not "Frank Malone", "his estranged daughter" not "Sarah"). \
               Names waste word count and don't tell a reader WHO the character is comedically or dramatically.
            2. Give the protagonist a specific personality flaw or comedic trait that drives their reactions \
               (e.g., "painfully polite", "conflict-avoidant curmudgeon", "blunt idealist"). \
               This shows HOW they generate conflict and laughs — not just WHAT happens to them.
            3. For series loglines, clarify the ongoing engine — why can't the protagonist just leave? \
               What forces them back into the same situation episode after episode?
            4. Show irony or tension — the best loglines contain a central contradiction \
               (e.g., "a hitman who must protect the witness he was hired to kill").
            5. Use present tense, active voice. No "will be" or passive constructions.
            """

        do {
            let result = try await client.complete(
                model: model,
                system: system,
                user: user,
                temperature: min(temperature, 0.7),
                maxTokens: 200)

            let cleaned = Self.extractLogline(from: result)
            return cleaned.isEmpty ? nil : cleaned
        } catch {
            if Self.isCancellation(error) { return nil }
            connection = .failed(error.localizedDescription)
            return nil
        }
    }

    /// Pulls just the logline sentence out of a model response. Some models
    /// wrap the logline in commentary ("Count: A(1) stubborn(2)…", "Maybe
    /// tighten: …", word-count notes). Strategy:
    /// 1. Take the first non-empty line that looks like a sentence (starts
    ///    with a capital letter, ends with . ! or ?).
    /// 2. Strip common prefixes like "Logline:" or "Maybe tighten:".
    /// 3. If the line contains word-count annotations like "A(1) word(2)",
    ///    strip the parenthetical numbers.
    static func extractLogline(from response: String) -> String {
        let lines = response.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // Prefixes models commonly attach before the actual logline.
        let prefixes = ["logline:", "logline -", "maybe tighten:", "tighten:",
                        "here's the logline:", "here is the logline:",
                        "final logline:", "result:"]

        for line in lines {
            var candidate = line

            // Strip a leading prefix (case-insensitive).
            for prefix in prefixes where candidate.lowercased().hasPrefix(prefix) {
                candidate = String(candidate.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }

            // Strip word-count annotations: "A(1) stubborn(2) young(3)…"
            if candidate.range(of: #"\(\d+\)"#, options: .regularExpression) != nil {
                candidate = candidate.replacingOccurrences(
                    of: #"\s*\(\d+\)"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            }

            candidate = candidate.replacingOccurrences(of: "\"", with: "")
                .trimmingCharacters(in: .whitespaces)

            // Must look like a sentence to be the logline.
            guard let first = candidate.first, first.isUppercase,
                  candidate.count > 15 else { continue }
            if candidate.hasSuffix(".") || candidate.hasSuffix("!") || candidate.hasSuffix("?") {
                return candidate
            }
        }

        // Fallback: first line, quotes stripped.
        return lines.first?.replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespaces) ?? ""
    }

    /// Generates multiple logline variations for the writer to choose from.
    /// All four core fields (character, goal, conflict, stakes) must be non-empty.
    func generateLoglineVariations(
        character: String,
        goal: String,
        conflict: String,
        stakes: String,
        description: String,
        wizard: WizardState,
        count: Int = 3
    ) async -> [String] {
        guard !model.isEmpty else { return [] }

        // Require all four core fields to be filled in.
        let trimmedCharacter = character.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedGoal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedConflict = conflict.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedStakes = stakes.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedCharacter.isEmpty,
              !trimmedGoal.isEmpty,
              !trimmedConflict.isEmpty,
              !trimmedStakes.isEmpty else {
            connection = .failed("Please fill in all four fields: Protagonist, Goal, Conflict, and Stakes.")
            return []
        }

        let context = projectContext(for: wizard)

        let user = """
            Project context:
            \(context)

            Logline components (all provided by the writer):
            - Protagonist: \(trimmedCharacter)
            - Goal: \(trimmedGoal)
            - Conflict/Antagonist: \(trimmedConflict)
            - Stakes: \(trimmedStakes)

            Additional description from writer:
            \(description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "None" : description)

            Using ONLY the writer's provided components above, write exactly \(count) different logline variations.
            Each should take a different angle or emphasis but use the same story elements — do not invent new ones.
            Each should be 1-2 sentences, max 35 words.
            Return each on a new line starting with "1.", "2.", etc. No other text.
            """

        let system = """
            You are a screenwriting assistant generating logline options from the writer's own story elements. \
            Use ONLY the components provided by the writer — do not invent new characters, goals, or conflicts. \
            Each variation should take a different angle or emphasis while staying true to the writer's elements. \
            Be concise (max 35 words each), specific, and compelling. Use present tense. \
            Return exactly \(count) numbered variations with no other text.

            INDUSTRY LOGLINE RULES (follow these strictly for every variation):
            1. NEVER use proper names — replace them with descriptive traits \
               (e.g., "a grumpy widower" not "Frank Malone", "his estranged daughter" not "Sarah").
            2. Give the protagonist a specific personality flaw or comedic/dramatic trait that drives their reactions \
               (e.g., "painfully polite", "conflict-avoidant curmudgeon", "blunt idealist").
            3. For series loglines, clarify the ongoing engine — why can't the protagonist just leave?
            4. Show irony or tension — the best loglines contain a central contradiction.
            5. Use present tense, active voice. No "will be" or passive constructions.
            """

        do {
            let result = try await client.complete(
                model: model,
                system: system,
                user: user,
                temperature: min(temperature + 0.2, 1.0),
                maxTokens: 400)

            let lines = result.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && ($0.hasPrefix("1.") || $0.hasPrefix("2.") || $0.hasPrefix("3.")) }
                .map { line -> String in
                    var cleaned = line
                    if let dotIndex = cleaned.firstIndex(of: ".") {
                        cleaned = String(cleaned[cleaned.index(after: dotIndex)...]).trimmingCharacters(in: .whitespaces)
                    }
                    // Strip word-count annotations the model may have appended.
                    if cleaned.range(of: #"\(\d+\)"#, options: .regularExpression) != nil {
                        cleaned = cleaned.replacingOccurrences(
                            of: #"\s*\(\d+\)"#, with: "", options: .regularExpression)
                            .trimmingCharacters(in: .whitespaces)
                    }
                    return cleaned.replacingOccurrences(of: "\"", with: "")
                }

            return Array(lines.prefix(count))
        } catch {
            if Self.isCancellation(error) { return [] }
            connection = .failed(error.localizedDescription)
            return []
        }
    }

    /// Reviews the writer's plot-helper answers for completeness against what
    /// the beat sheet will need. The AI only REPORTS gaps — it never writes
    /// or rewrites the plot itself.
    func reviewPlotCompleteness(
        setup: String,
        incitingIncident: String,
        protagonistWant: String,
        antagonistForce: String,
        risingObstacles: String,
        midpointReversal: String,
        darkestMoment: String,
        climax: String,
        payoff: String,
        resolution: String,
        wizard: WizardState
    ) async -> String? {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }

        func clean(_ text: String) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let answers: [(String, String)] = [
            ("Setup", clean(setup)),
            ("Inciting Incident", clean(incitingIncident)),
            ("Protagonist's Want", clean(protagonistWant)),
            ("Opposing Force", clean(antagonistForce)),
            ("Rising Obstacles", clean(risingObstacles)),
            ("Midpoint Reversal", clean(midpointReversal)),
            ("Darkest Moment", clean(darkestMoment)),
            ("Climax", clean(climax)),
            ("Payoff", clean(payoff)),
            ("Resolution", clean(resolution))
        ]
        let answered = answers.filter { !$0.1.isEmpty }
        guard !answered.isEmpty else {
            connection = .failed("Answer at least one story question first.")
            return nil
        }

        let context = projectContext(for: wizard)

        // The beats are the source of truth for what the plot must supply.
        let beatNeeds = wizard.beats.map { "  - \($0.title): \($0.purpose)" }.joined(separator: "\n")

        let answerList = answered.map { "- \($0.0): \($0.1)" }.joined(separator: "\n")
        let unanswered = answers.filter { $0.1.isEmpty }.map { $0.0 }
        let unansweredList = unanswered.isEmpty
            ? "None — all questions answered."
            : unanswered.joined(separator: ", ")

        let user = """
            Project context:
            \(context)

            Writer's answers (their own words):
            \(answerList)

            Questions still unanswered:
            \(unansweredList)

            The beats this plot must support:
            \(beatNeeds.isEmpty ? "(beat sheet not built yet)" : beatNeeds)

            Review the writer's answers for completeness.
            """

        let system = """
            You are a screenwriting STORY ANALYST checking whether a writer's plot \
            is complete enough to support a beat sheet. The beats need: a clear \
            setup, an inciting incident, a concrete want, an opposing force, \
            escalating obstacles, a midpoint reversal, a low point, a climax, a \
            payoff that answers the setup, and a resolution showing change.

            RULES:
            1. Do NOT write or rewrite the plot. Use the writer's own words.
            2. Do NOT invent story content — only point at gaps.
            3. For each gap, ask a short specific QUESTION the writer can answer \
               (e.g., "What does the protagonist lose at the low point?").
            4. Note any CONTRADICTIONS between answers (e.g., a goal that changes \
               without explanation, an antagonist who disappears mid-story).

            Respond in this exact plain-text format:

            VERDICT: one of READY / ALMOST / GAPS

            STRENGTHS:
            - one line per thing the plot already covers well

            GAPS:
            - A specific question the writer should answer (or "NONE")

            CONTRADICTIONS:
            - one line per inconsistency (or "NONE")

            Keep the whole response under 200 words.
            """

        do {
            let result = try await client.complete(
                model: model,
                system: system,
                user: user,
                temperature: min(temperature, 0.4),
                maxTokens: 600)
            let cleaned = result.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : cleaned
        } catch {
            if Self.isCancellation(error) { return nil }
            connection = .failed(error.localizedDescription)
            return nil
        }
    }

    // MARK: - Character & location extraction

    /// Reads the beats and scene scripts and extracts the characters and
    /// locations mentioned, with a one-line note for each.
    func extractStoryEntities(wizard: WizardState) async -> (characters: [StoryEntity], locations: [StoryEntity]) {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return ([], [])
        }

        // Gather all written material: beat drafts + scene summaries + scripts.
        var material = ""
        for beat in wizard.beats {
            let written = wizard.entries[beat.key]?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !written.isEmpty {
                material += "BEAT — \(beat.title):\n\(written)\n\n"
            }
        }
        for scene in wizard.scenes {
            let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            let script = scene.scriptText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !summary.isEmpty || !script.isEmpty {
                material += "SCENE — \(scene.title):\n"
                if !summary.isEmpty { material += "\(summary)\n" }
                if !script.isEmpty { material += "\(script)\n" }
                material += "\n"
            }
        }

        guard !material.isEmpty else {
            connection = .failed("Write some beats or scenes first — there's nothing to read.")
            return ([], [])
        }

        let context = projectContext(for: wizard)

        let user = """
            Project context:
            \(context)

            Story material:
            \(material)

            List every CHARACTER and every LOCATION that appears in the material above.
            """

        let system = """
            You are a story analyst. Read the beat drafts and scene material and \
            extract the CHARACTERS and LOCATIONS that appear in them.

            RULES:
            1. Only include names actually present in the material — do not invent.
            2. For each entry give a ONE-LINE note: for characters, who they are \
            and their role; for locations, what the place is.
            3. Use the name as written (capitalize proper nouns).
            4. Skip generic references ("the boy", "a man") unless no name exists — \
            then use the descriptor as the name.

            Respond in this EXACT plain-text format:

            CHARACTERS:
            - Name | one-line note
            - Name | one-line note

            LOCATIONS:
            - Name | one-line note

            If a category has no entries, write "NONE" after the header.
            """

        do {
            let result = try await client.complete(
                model: model,
                system: system,
                user: user,
                temperature: min(temperature, 0.3),
                maxTokens: 1200)

            return Self.parseEntityList(result)
        } catch {
            if Self.isCancellation(error) { return ([], []) }
            connection = .failed(error.localizedDescription)
            return ([], [])
        }
    }

    /// Parses the CHARACTERS:/LOCATIONS: response into StoryEntity arrays.
    static func parseEntityList(_ text: String) -> (characters: [StoryEntity], locations: [StoryEntity]) {
        var characters: [StoryEntity] = []
        var locations: [StoryEntity] = []
        var section: StoryEntity.Kind? = nil

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            let upper = line.uppercased()
            if upper.hasPrefix("CHARACTERS:") { section = .character; continue }
            if upper.hasPrefix("LOCATIONS:") { section = .location; continue }

            guard let kind = section else { continue }
            guard line.hasPrefix("-") || line.hasPrefix("•") else { continue }

            let body = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            guard !body.isEmpty, body.uppercased() != "NONE" else { continue }

            let parts = body.split(separator: "|", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            let name = parts[0]
            let notes = parts.count > 1 ? parts[1] : ""
            guard !name.isEmpty else { continue }

            let entity = StoryEntity(kind: kind, name: name, notes: notes,
                                     source: "AI extraction", isAIFound: true)
            if kind == .character {
                characters.append(entity)
            } else {
                locations.append(entity)
            }
        }

        return (characters, locations)
    }

    // MARK: - Character interview

    /// The next interview question for a character, given what's already
    /// filled in. The AI asks ONE question at a time, in story-developer
    /// order: want → goal → flaw → emotion start → emotion end → change.
    /// When all fields are filled it returns a final synthesis prompt.
    func nextCharacterInterviewQuestion(for character: StoryEntity,
                                        wizard: WizardState) async -> String? {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }

        func filled(_ text: String) -> Bool {
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        // Determine which field comes next.
        let nextField: String
        let answered: [String]
        var answeredList: [String] = []
        if !filled(character.want) {
            nextField = "WANT — what makes the audience care: the hook, wound, or contradiction that draws us into this character"
        } else if !filled(character.goal) {
            nextField = "GOAL — the concrete external goal driving the story"
            answeredList.append("Want: \(character.want)")
        } else if !filled(character.flaw) {
            nextField = "FLAW — the internal lack or lie the character believes about themselves or the world"
            answeredList.append("Want: \(character.want)")
            answeredList.append("Goal: \(character.goal)")
        } else if !filled(character.emotionStart) {
            nextField = "EMOTION START — their emotional state at the top of the story (one or two words)"
            answeredList.append("Want: \(character.want)")
            answeredList.append("Goal: \(character.goal)")
            answeredList.append("Flaw: \(character.flaw)")
        } else if !filled(character.emotionEnd) {
            nextField = "EMOTION END — where their emotions land by the end (one or two words)"
            answeredList.append("Want: \(character.want)")
            answeredList.append("Goal: \(character.goal)")
            answeredList.append("Flaw: \(character.flaw)")
            answeredList.append("Emotion start: \(character.emotionStart)")
        } else if !filled(character.change) {
            nextField = "CHANGE — what changes them by the end; how the lesson gets paid off"
            answeredList.append("Want: \(character.want)")
            answeredList.append("Goal: \(character.goal)")
            answeredList.append("Flaw: \(character.flaw)")
            answeredList.append("Emotion start: \(character.emotionStart)")
            answeredList.append("Emotion end: \(character.emotionEnd)")
        } else {
            nextField = "DONE"
        }

        let context = projectContext(for: wizard)
        let answeredText = answeredList.isEmpty
            ? "Nothing yet."
            : answeredList.joined(separator: "\n")

        let user = """
            Project context:
            \(context)

            Character: \(character.name)
            Notes: \(character.notes.isEmpty ? "None" : character.notes)

            Already answered:
            \(answeredText)

            Ask the next question for the field: \(nextField)
            """

        let system = """
            You are a screenwriting INTERVIEWER developing a character. Ask the \
            writer ONE short, specific question that draws out the next piece of \
            information. Reference what they've already said when it helps. \
            Plain text, one or two sentences, no headings, no preamble. \
            If the field to ask about is marked DONE, instead write a single \
            sentence summarizing the character in one line.
            """

        do {
            let result = try await client.complete(
                model: model,
                system: system,
                user: user,
                temperature: min(temperature + 0.1, 0.9),
                maxTokens: 150)
            let cleaned = result.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : cleaned
        } catch {
            if Self.isCancellation(error) { return nil }
            connection = .failed(error.localizedDescription)
            return nil
        }
    }

    // MARK: - Character arc review

    /// Reviews a character's development fields against the story material:
    /// flags a stalled arc (emotion start == end, or no change noted) and
    /// want-vs-goal tension. Reports only — never writes the character.
    func reviewCharacterArc(_ character: StoryEntity,
                            wizard: WizardState) async -> String? {
        guard !model.isEmpty else {
            connection = .failed("Choose a model first.")
            return nil
        }

        let context = projectContext(for: wizard)

        let fields = """
            Name: \(character.name)
            Notes: \(character.notes.isEmpty ? "—" : character.notes)
            Want: \(character.want.isEmpty ? "—" : character.want)
            Goal: \(character.goal.isEmpty ? "—" : character.goal)
            Flaw: \(character.flaw.isEmpty ? "—" : character.flaw)
            Emotion start: \(character.emotionStart.isEmpty ? "—" : character.emotionStart)
            Emotion end: \(character.emotionEnd.isEmpty ? "—" : character.emotionEnd)
            Change: \(character.change.isEmpty ? "—" : character.change)
            """

        let user = """
            Project context:
            \(context)

            Character development:
            \(fields)

            Review this character's arc.
            """

        let system = """
            You are a story analyst reviewing a character's development. Check:

            1. ARC MOVEMENT — does the emotional state actually change between \
            start and end? Flag a STALLED ARC when they're the same, missing, \
            or the change field doesn't explain HOW the change happens.
            2. WANT vs GOAL TENSION — do the want (the hook) and goal (the \
            external drive) point in different directions? That tension is \
            usually where the drama lives — note it, or flag when one is missing.
            3. FLAW → CHANGE LINK — does the change actually answer the flaw? \
            Flag when the character never confronts it.

            Respond in this EXACT plain-text format:

            VERDICT: STRONG / USABLE / NEEDS WORK

            TENSION: one line on the want-vs-goal dynamic (or "NONE")

            FLAGS:
            - one line per problem (or "NONE")

            Keep it under 120 words. Do NOT rewrite the character.
            """

        do {
            let result = try await client.complete(
                model: model,
                system: system,
                user: user,
                temperature: min(temperature, 0.4),
                maxTokens: 400)
            let cleaned = result.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : cleaned
        } catch {
            if Self.isCancellation(error) { return nil }
            connection = .failed(error.localizedDescription)
            return nil
        }
    }
}

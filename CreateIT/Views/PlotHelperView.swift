import SwiftUI

/// A structured interview form that helps the writer make sure their PLOT is
/// complete enough to support the beat sheet — without the AI writing the plot.
///
/// The questions are derived from what the beats actually need: every beat in
/// the wizard's structure asks for story information (setup, inciting
/// incident, midpoint reversal, climax, payoff…). The form asks the writer for
/// exactly those pieces, then the AI reviews the assembled answers against the
/// plot and reports what's still missing or under-developed.
struct PlotHelperView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var ai: AIAssistant
    @Environment(\.dismiss) private var dismiss

    // Story elements — the information the beats need.
    @State private var setup = ""
    @State private var incitingIncident = ""
    @State private var protagonistWant = ""
    @State private var antagonistForce = ""
    @State private var risingObstacles = ""
    @State private var midpointReversal = ""
    @State private var darkestMoment = ""
    @State private var climax = ""
    @State private var payoff = ""
    @State private var resolution = ""

    // AI completeness review.
    @State private var isReviewing = false
    @State private var reviewResult: String?
    @State private var errorMessage: String?

    // Save state.
    @State private var saveStatus: String?
    @State private var didLoadSaved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Image(systemName: "checklist")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Plot Helper")
                    .font(.title2.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Answer these story questions to guide your plot from first idea to full story. Save anytime — come back whenever you're ready.")
                .font(.system(size: settings.scaled(12)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sectionLabel("The World & The Spark")
                    field("Setup", text: $setup,
                          placeholder: "Where does the story open? Who is the protagonist and what does ordinary life look like before everything changes?")
                    field("Inciting Incident", text: $incitingIncident,
                          placeholder: "What event knocks the story off balance and sets the chase in motion?")

                    sectionLabel("The Chase")
                    field("What the Protagonist Wants", text: $protagonistWant,
                          placeholder: "What is the concrete external goal? What would success look like?")
                    field("The Opposing Force", text: $antagonistForce,
                          placeholder: "Who or what stands in the way — and why are they stronger or more persistent?")
                    field("Rising Obstacles", text: $risingObstacles,
                          placeholder: "List 2–3 escalating problems or complications. Each should be harder than the last.")

                    sectionLabel("The Turn")
                    field("Midpoint Reversal", text: $midpointReversal,
                          placeholder: "What changes everything at the midpoint? A revelation, a false victory, a defeat?")
                    field("The Darkest Moment", text: $darkestMoment,
                          placeholder: "What is the lowest point before the climax? What does the protagonist lose?")

                    sectionLabel("The Payoff")
                    field("Climax", text: $climax,
                          placeholder: "How does the central confrontation play out? What choice decides it?")
                    field("Payoff", text: $payoff,
                          placeholder: "How are the setup, the goal, and the theme paid off? What did we earn?")
                    field("Resolution / Final Image", text: $resolution,
                          placeholder: "What does the new normal look like? How has the protagonist changed?")

                    // Progress
                    HStack {
                        Text("\(answeredCount) of \(totalFields) answered")
                            .font(.system(size: settings.scaled(11), weight: .medium))
                            .foregroundStyle(.secondary)
                        ProgressView(value: Double(answeredCount), total: Double(totalFields))
                            .frame(maxWidth: 160)
                        Spacer()
                    }

                    // Actions
                    HStack(spacing: 12) {
                        Button {
                            reviewCompleteness()
                        } label: {
                            if isReviewing {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Checking…")
                                }
                            } else {
                                Label("Check Plot Completeness", systemImage: "sparkles")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isReviewing || !ai.isConfigured || answeredCount == 0)

                        Button {
                            saveAnswers()
                        } label: {
                            Label("Save", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.bordered)
                        .disabled(answeredCount == 0)

                        if let saveStatus {
                            Text(saveStatus)
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)
                        }

                        if !ai.isConfigured {
                            Text("Connect a local LLM in the AI menu")
                                .font(.system(size: settings.scaled(10)))
                                .foregroundStyle(.secondary)
                        }

                        if reviewResult != nil {
                            Button {
                                reviewResult = nil
                                errorMessage = nil
                            } label: {
                                Label("Clear", systemImage: "trash")
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: settings.scaled(10)))
                            .foregroundStyle(.orange)
                    }

                    // AI review result
                    if let reviewResult {
                        Divider()
                        HStack {
                            Text("Completeness Review")
                                .font(.system(size: settings.scaled(13), weight: .semibold))
                            Spacer()
                            Button {
                                let pb = NSPasteboard.general
                                pb.clearContents()
                                pb.setString(reviewResult, forType: .string)
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                                    .font(.system(size: settings.scaled(10)))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        Text(reviewResult)
                            .font(.system(size: settings.scaled(12)))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.purple.opacity(0.08)))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.purple.opacity(0.2)))
                    }
                }
            }

            Divider()

            HStack {
                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
                Spacer()
            }
        }
        .padding(20)
        .frame(minWidth: 680, idealWidth: 780, minHeight: 560, idealHeight: 680)
        .onAppear {
            guard !didLoadSaved else { return }
            didLoadSaved = true
            if restoreAnswers() {
                // Saved answers exist — use them instead of the plot prefill.
            } else {
                prefillFromPlot()
            }
        }
    }

    // MARK: - Computed

    private var totalFields: Int { 10 }

    private var answeredCount: Int {
        [setup, incitingIncident, protagonistWant, antagonistForce, risingObstacles,
         midpointReversal, darkestMoment, climax, payoff, resolution]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .count
    }

    // MARK: - Helper Views

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: settings.scaled(12), weight: .semibold))
            .foregroundStyle(.tint)
            .padding(.top, 4)
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: settings.scaled(11), weight: .medium))
                .foregroundStyle(.secondary)
            TextEditor(text: text)
                .font(.system(size: settings.scaled(12)))
                .frame(minHeight: 52)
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

    // MARK: - Persistence

    /// Where the in-progress answers live between sessions.
    private static var storageURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                                  in: .userDomainMask).first else { return nil }
        return base.appendingPathComponent("CreateIT", isDirectory: true)
            .appendingPathComponent("plotHelper.json")
    }

    private struct Answers: Codable {
        var setup: String
        var incitingIncident: String
        var protagonistWant: String
        var antagonistForce: String
        var risingObstacles: String
        var midpointReversal: String
        var darkestMoment: String
        var climax: String
        var payoff: String
        var resolution: String
        var savedAt: Date
    }

    private var currentAnswers: Answers {
        Answers(setup: setup, incitingIncident: incitingIncident,
                protagonistWant: protagonistWant, antagonistForce: antagonistForce,
                risingObstacles: risingObstacles, midpointReversal: midpointReversal,
                darkestMoment: darkestMoment, climax: climax, payoff: payoff,
                resolution: resolution, savedAt: .now)
    }

    private func apply(_ answers: Answers) {
        setup = answers.setup
        incitingIncident = answers.incitingIncident
        protagonistWant = answers.protagonistWant
        antagonistForce = answers.antagonistForce
        risingObstacles = answers.risingObstacles
        midpointReversal = answers.midpointReversal
        darkestMoment = answers.darkestMoment
        climax = answers.climax
        payoff = answers.payoff
        resolution = answers.resolution
    }

    /// Saves the current answers so the writer can come back later.
    private func saveAnswers() {
        guard let url = Self.storageURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(currentAnswers)
            try data.write(to: url, options: [.atomic])
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            saveStatus = "Saved \(formatter.string(from: .now))"
        } catch {
            saveStatus = "Save failed"
        }
    }

    /// Restores previously saved answers. Returns true when something was loaded.
    @discardableResult
    private func restoreAnswers() -> Bool {
        guard let url = Self.storageURL, let data = try? Data(contentsOf: url) else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let answers = try? decoder.decode(Answers.self, from: data) else { return false }
        apply(answers)
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        saveStatus = "Restored from \(formatter.string(from: answers.savedAt))"
        return true
    }

    // MARK: - Actions

    /// Pre-fills fields from the existing plot text when it's short enough to
    /// map onto the questions (best effort — the writer edits from there).
    private func prefillFromPlot() {
        // Only pre-fill empty fields; keep it simple — the plot is the source
        // of truth and the writer refines each answer.
        let plot = wizard.plot.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plot.isEmpty else { return }
        // Split the plot into paragraphs and distribute across unanswered fields
        // only when the paragraph count roughly matches the question count.
        let paragraphs = plot.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard paragraphs.count >= 5, paragraphs.count <= 12 else { return }

        let fields: [Binding<String>] = [
            $setup, $incitingIncident, $protagonistWant, $antagonistForce,
            $risingObstacles, $midpointReversal, $darkestMoment, $climax,
            $payoff, $resolution
        ]
        // Map paragraphs evenly onto the 10 questions.
        let perField = max(1, paragraphs.count / fields.count)
        for (index, fieldBinding) in fields.enumerated() {
            guard fieldBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let start = index * perField
            guard start < paragraphs.count else { break }
            let end = min(start + perField, paragraphs.count)
            fieldBinding.wrappedValue = paragraphs[start..<end].joined(separator: "\n")
        }
    }

    private func reviewCompleteness() {
        isReviewing = true
        errorMessage = nil
        reviewResult = nil

        Task { @MainActor in
            defer { isReviewing = false }
            if let result = await ai.reviewPlotCompleteness(
                setup: setup,
                incitingIncident: incitingIncident,
                protagonistWant: protagonistWant,
                antagonistForce: antagonistForce,
                risingObstacles: risingObstacles,
                midpointReversal: midpointReversal,
                darkestMoment: darkestMoment,
                climax: climax,
                payoff: payoff,
                resolution: resolution,
                wizard: wizard
            ) {
                reviewResult = result
            } else if case .failed(let msg) = ai.connection {
                errorMessage = msg
            }
        }
    }
}
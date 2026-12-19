import SwiftUI

struct PlotStepView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var templateLibrary: TemplateLibraryStore
    @EnvironmentObject private var sync: ProjectSyncStore
    @State private var isDraftingStoryline = false
    @State private var storylineError: String?
    @State private var isAnalyzingPlot = false
    @State private var plotAnalysisResult: PlotAnalysisResult?
    @State private var showPlotAnalysis = false
    @State private var showLoglineAssistant = false
    @State private var showPlotHelper = false
    @State private var showPlotChangeReview = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(
                eyebrow: "Step 5",
                title: "Describe your story",
                subtitle: "Give us a title and your plot. Then choose whether to draft the storyline with AI or move ahead manually.")

            ViewThatFits(in: .horizontal) {
                twoColumnLayout
                oneColumnLayout
            }
        }
        .sheet(isPresented: $showPlotAnalysis) {
            if let result = plotAnalysisResult {
                PlotAnalysisView(analysis: result) { insertedText in
                    insertIntoPlot(insertedText)
                }
            }
        }
        .sheet(isPresented: $showLoglineAssistant) {
            LoglineAssistantView(onAccept: { logline in
                wizard.logline = logline
                // Mark saved after AI writes the logline so it doesn't trigger unsaved alert.
                wizard.markSaved()
            })
        }
        .sheet(isPresented: $showPlotHelper) {
            PlotHelperView()
        }
        .sheet(isPresented: $showPlotChangeReview) {
            PlotChangeReviewSheet()
        }
    }

    private var twoColumnLayout: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 18) {
                primaryColumn
            }
            secondaryColumn
                .frame(width: 300, alignment: .topLeading)
        }
    }

    private var oneColumnLayout: some View {
        VStack(alignment: .leading, spacing: 20) {
            summaryChips
            primaryColumn
            secondaryColumn
        }
    }

    private var primaryColumn: some View {
        VStack(alignment: .leading, spacing: 18) {

            // Note for the plot — user B attaches suggestions here; user A
            // reads them on the Notes page.
            HStack {
                Spacer()
                AddNoteButton(section: "plot", itemKey: "plot", itemLabel: "Plot")
            }

            // Collaborator changed the plot/logline/title — a small notice
            // that opens the review sheet (the plot has no card to click).
            if let remote = sync.pendingRemoteForOpenProject,
               sync.diff(for: .plot, remote: remote) != nil {
                Button {
                    showPlotChangeReview = true
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(.orange)
                            .frame(width: 8, height: 8)
                        Text("Collaborator changed the plot — review")
                            .font(.system(size: settings.scaled(11), weight: .semibold))
                            .foregroundStyle(.orange)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: settings.scaled(9)))
                            .foregroundStyle(.orange)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.orange.opacity(0.08)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Title")
                    .font(.system(size: settings.scaled(13)))
                TextField("Working title", text: $wizard.projectTitle)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: settings.scaled(15)))
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Logline")
                        .font(.system(size: settings.scaled(13)))
                    Text("optional")
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        showLoglineAssistant = true
                    } label: {
                        Label("AI Assist", systemImage: "sparkles")
                            .font(.system(size: settings.scaled(10)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!ai.isConfigured)
                }
                TextEditor(text: $wizard.logline)
                    .font(.system(size: settings.scaled(13)))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 110, idealHeight: 140, maxHeight: 170)
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12)))
                    .overlay(alignment: .topLeading) {
                        if wizard.logline.isEmpty {
                            Text("Who wants what, and what's in the way? A few lines is fine.")
                                .font(.system(size: settings.scaled(13)))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 13)
                                .allowsHitTesting(false)
                        }
                    }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Plot")
                        .font(.system(size: settings.scaled(13)))
                    Spacer()
                    Button {
                        showPlotHelper = true
                    } label: {
                        Label("Plot Helper", systemImage: "checklist")
                            .font(.system(size: settings.scaled(10)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Text("This seeds the guidance for each beat.")
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
                TextEditor(text: $wizard.plot)
                    .font(.system(size: settings.scaled(13)))
                    .frame(minHeight: 260)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.primary.opacity(0.1)))
                    .overlay(alignment: .topLeading) {
                        if wizard.plot.isEmpty {
                            Text("Type out your story in a few sentences or paragraphs…")
                                .foregroundStyle(.secondary)
                                .padding(16)
                                .allowsHitTesting(false)
                        }
                    }
            }
        }
    }



    private var secondaryColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            summaryPanel
            actionPanel
        }
    }

    private var summaryPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Project")
                .font(.system(size: settings.scaled(13)))
            summaryChips
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }

    private var actionPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Next")
                .font(.system(size: settings.scaled(13)))
            Text("When the plot feels ready, draft the storyline with AI or jump into beats.")
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)

            // Safe-clear controls for downstream content built from this plot.
            HStack(spacing: 8) {
                ClearArchiveControls(target: .beats)
                ClearArchiveControls(target: .scenes)
            }

            Button {
                analyzePlotWithAI()
            } label: {
                if isAnalyzingPlot {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Analyzing…")
                    }
                } else {
                    Label("Analyze Plot", systemImage: "chart.bar.doc.horizontal")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isAnalyzingPlot || !ai.isConfigured || wizard.plot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button {
                draftStorylineWithAI()
            } label: {
                if isDraftingStoryline {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Drafting…")
                    }
                } else {
                    Label("Draft Storyline with AI", systemImage: "sparkles")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isDraftingStoryline || !ai.isConfigured || !wizard.hasPlot)

            Button {
                wizard.forceNext()
            } label: {
                Label("Continue to Beats", systemImage: "arrow.right")
            }
            .buttonStyle(.borderedProminent)

            if let storylineError {
                Text(storylineError)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }

    private var summaryChips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                if let s = wizard.structure { chip(s.rawValue, "rectangle.split.3x1") }
                if let m = wizard.medium { chip(m.rawValue, m.symbol) }
                if let r = wizard.runtime { chip(r.label, "clock") }
                if !wizard.selectedGenres.isEmpty { let genreList = wizard.selectedGenres.joined(separator: ", "); chip(genreList, "tag") }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                if let s = wizard.structure { chip(s.rawValue, "rectangle.split.3x1") }
                if let m = wizard.medium { chip(m.rawValue, m.symbol) }
                if let r = wizard.runtime { chip(r.label, "clock") }
                if !wizard.selectedGenres.isEmpty { let genreList = wizard.selectedGenres.joined(separator: ", "); chip(genreList, "tag") }
            }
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

    private func draftStorylineWithAI() {
        isDraftingStoryline = true
        storylineError = nil
        Task { @MainActor in
            defer { isDraftingStoryline = false }
            do {
                let outline = try await ai.createStoryOutline(wizard: wizard)

                for (beatKey, text) in outline {
                    wizard.entries[beatKey] = text
                }
                wizard.forceNext()
            } catch is CancellationError {
                return
            }
            catch {
                storylineError = error.localizedDescription
            }
        }
    }

    private func analyzePlotWithAI() {
        isAnalyzingPlot = true
        Task { @MainActor in
            defer { isAnalyzingPlot = false }
            let result = await ai.analyzePlot(wizard: wizard)
            plotAnalysisResult = result
            showPlotAnalysis = true
        }
    }

    private func insertIntoPlot(_ text: String) {
        if wizard.plot.isEmpty {
            wizard.plot = text
        } else {
            wizard.plot += "\n\n" + text
        }
    }
}

// MARK: - Plot Analysis Sheet Wrapper

extension PlotStepView {
    /// The sheet content for displaying plot analysis results.
    @ViewBuilder
    private var plotAnalysisSheet: some View {
        if let result = plotAnalysisResult {
            PlotAnalysisView(analysis: result) { insertedText in
                insertIntoPlot(insertedText)
            }
        }
    }
}

// MARK: - Plot Change Review Sheet

/// Shows the collaborator's pending change to the plot/logline/title with
/// old (red strikethrough) vs new (green) and Agree / Disagree buttons.
/// The plot has no card to click, so this sheet is the review surface.
struct PlotChangeReviewSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sync: ProjectSyncStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "person.2.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
                Text("Collaborator changed the plot")
                    .font(.title3.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let remote = sync.pendingRemoteForOpenProject,
                       let diff = sync.diff(for: .plot, remote: remote) {
                        ForEach(diff.rows) { row in
                            VStack(alignment: .leading, spacing: 4) {
                                if !row.oldText.isEmpty {
                                    Text(row.oldText)
                                        .font(.system(size: settings.scaled(11)))
                                        .strikethrough(color: .red)
                                        .foregroundStyle(.red.opacity(0.8))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Text(row.newText.isEmpty ? "(empty)" : row.newText)
                                    .font(.system(size: settings.scaled(11)))
                                    .foregroundStyle(.green)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor)))
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button("Disagree") {
                    if let remote = sync.pendingRemoteForOpenProject,
                       let change = plotChange {
                        sync.declineItem(change, remote: remote)
                    }
                    dismiss()
                }
                .buttonStyle(.bordered)

                Spacer()

                Button {
                    if let remote = sync.pendingRemoteForOpenProject,
                       let change = plotChange {
                        sync.acceptItem(change, remote: remote)
                    }
                    dismiss()
                } label: {
                    Label("Agree", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 520, idealWidth: 620, minHeight: 380, idealHeight: 480)
    }

    /// The pending plot change as a single item (title/logline/plot are
    /// merged together by acceptSection).
    private var plotChange: CollabItemChange? {
        guard let remote = sync.pendingRemoteForOpenProject,
              let diff = sync.diff(for: .plot, remote: remote),
              let row = diff.rows.first else { return nil }
        return CollabItemChange(
            section: .plot, itemKey: "plot", itemLabel: "Plot",
            oldText: row.oldText, newText: row.newText, kind: .modified)
    }
}

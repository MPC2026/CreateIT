import SwiftUI

/// A single section in the plot analysis result.
struct PlotAnalysisSection: Identifiable {
    let id = UUID()
    let title: String
    let content: String
    let isAIWritten: Bool
}

/// Full plot analysis result shown in the popup.
struct PlotAnalysisResult {
    var organizedPlot: [PlotAnalysisSection] = []
    var missingDetails: [String] = []
    var suggestions: [String] = []
}

/// Popup that displays AI plot analysis with organized template and missing details.
struct PlotAnalysisView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var wizard: WizardState

    let analysis: PlotAnalysisResult
    /// Callback when user inserts a section into the plot.
    let onInsert: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Plot Analysis")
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

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Organized plot sections
                    if !analysis.organizedPlot.isEmpty {
                        Text("Organized Plot")
                            .font(.system(size: settings.scaled(13), weight: .semibold))

                        ForEach(analysis.organizedPlot) { section in
                            PlotSectionCard(section: section) {
                                onInsert(section.content)
                            }
                        }
                    }

                    // Missing details
                    if !analysis.missingDetails.isEmpty {
                        Text("Missing Details")
                            .font(.system(size: settings.scaled(13), weight: .semibold))
                            .foregroundStyle(.orange)

                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(analysis.missingDetails, id: \.self) { detail in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: settings.scaled(10)))
                                        .foregroundStyle(.orange)
                                    Text(detail)
                                        .font(.system(size: settings.scaled(12)))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.orange.opacity(0.08)))
                    }

                    // Suggestions
                    if !analysis.suggestions.isEmpty {
                        Text("Suggestions")
                            .font(.system(size: settings.scaled(13), weight: .semibold))
                            .foregroundStyle(.blue)

                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(analysis.suggestions, id: \.self) { suggestion in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "lightbulb.fill")
                                        .font(.system(size: settings.scaled(10)))
                                        .foregroundStyle(.blue)
                                    Text(suggestion)
                                        .font(.system(size: settings.scaled(12)))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.blue.opacity(0.08)))
                    }

                    if analysis.organizedPlot.isEmpty && analysis.missingDetails.isEmpty && analysis.suggestions.isEmpty {
                        Text("No analysis results yet. Click 'Analyze Plot' to get started.")
                            .font(.system(size: settings.scaled(12)))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()

            HStack {
                Button("Close") { dismiss() }
                    .buttonStyle(.bordered)
                Spacer()
            }
        }
        .padding(20)
        .frame(minWidth: 700, idealWidth: 800, minHeight: 500, idealHeight: 600)
    }
}

/// A single card showing one organized plot section with AI/User labels and insert button.
struct PlotSectionCard: View {
    @EnvironmentObject private var settings: AppSettings
    let section: PlotAnalysisSection
    let onInsert: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(section.title)
                    .font(.system(size: settings.scaled(12), weight: .semibold))

                if section.isAIWritten {
                    Label("AI-written", systemImage: "sparkles")
                        .font(.system(size: settings.scaled(9), weight: .semibold))
                        .foregroundStyle(.purple)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.purple.opacity(0.15)))
                } else {
                    Label("User", systemImage: "pencil")
                        .font(.system(size: settings.scaled(9), weight: .semibold))
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.blue.opacity(0.15)))
                }

                Spacer()

                Button {
                    onInsert()
                } label: {
                    Label("Insert", systemImage: "arrow.down.doc")
                        .font(.system(size: settings.scaled(10)))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Text(section.content)
                .font(.system(size: settings.scaled(12)))
                .foregroundStyle(section.isAIWritten ? Color.purple.opacity(0.85) : Color.primary)
                .italic(section.isAIWritten)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(section.isAIWritten ? Color.purple.opacity(0.2) : Color.blue.opacity(0.2)))
    }
}

#Preview {
    PlotAnalysisView(
        analysis: PlotAnalysisResult(
            organizedPlot: [
                PlotAnalysisSection(title: "Setup", content: "Hero lives in small town...", isAIWritten: true),
                PlotAnalysisSection(title: "Conflict", content: "Something happens...", isAIWritten: false),
            ],
            missingDetails: ["What is the hero's motivation?", "Who is the antagonist?"],
            suggestions: ["Consider adding a subplot for character B"]
        ),
        onInsert: { _ in }
    )
    .environmentObject(AppSettings())
    .environmentObject(AIAssistant())
    .environmentObject(WizardState())
}
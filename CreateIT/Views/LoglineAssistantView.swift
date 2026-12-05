import SwiftUI

/// Popup view for AI-assisted logline generation with structured parts.
struct LoglineAssistantView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var wizard: WizardState

    /// Callback when user accepts a logline.
    let onAccept: (String) -> Void

    // Structured parts input
    @State private var character = ""
    @State private var goal = ""
    @State private var conflict = ""
    @State private var stakes = ""

    // Optional description for context
    @State private var storyDescription = ""

    // Generation state
    @State private var isGeneratingSingle = false
    @State private var isGeneratingVariations = false
    @State private var generatedLogline: String?
    @State private var loglineVariations: [String] = []
    @State private var errorMessage: String?

    // Selection state for variations
    @State private var selectedVariationIndex: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Image(systemName: "text.quote")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Logline Assistant")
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
                    // Structured parts section
                    Text("Story Elements")
                        .font(.system(size: settings.scaled(13), weight: .semibold))

                    VStack(alignment: .leading, spacing: 12) {
                        partField("Protagonist", text: $character, placeholder: "Who is your main character?")
                        partField("Goal", text: $goal, placeholder: "What do they want?")
                        partField("Conflict", text: $conflict, placeholder: "What or who stands in their way?")
                        partField("Stakes", text: $stakes, placeholder: "What happens if they fail?")
                    }

                    // Optional description section
                    Text("Additional Context (optional)")
                        .font(.system(size: settings.scaled(13), weight: .semibold))

                    TextEditor(text: $storyDescription)
                        .font(.system(size: settings.scaled(12)))
                        .frame(minHeight: 60)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(nsColor: .textBackgroundColor)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(Color.primary.opacity(0.1)))

                    // Generation buttons — disabled until all four fields are filled.
                    HStack(spacing: 12) {
                        Button {
                            generateSingleLogline()
                        } label: {
                            if isGeneratingSingle {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Generating…")
                                }
                            } else {
                                Label("Generate Logline", systemImage: "sparkles")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isGeneratingSingle || isGeneratingVariations || !ai.isConfigured || !allFieldsComplete)

                        Button {
                            generateLoglineVariations()
                        } label: {
                            if isGeneratingVariations {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Generating…")
                                }
                            } else {
                                Label("Get 3 Options", systemImage: "square.grid.3x1")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(isGeneratingSingle || isGeneratingVariations || !ai.isConfigured || !allFieldsComplete)

                        if generatedLogline != nil || !loglineVariations.isEmpty {
                            Button {
                                clearResults()
                            } label: {
                                Label("Clear", systemImage: "trash")
                            }
                            .buttonStyle(.bordered)
                        }

                        Spacer()
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: settings.scaled(10)))
                            .foregroundStyle(.orange)
                    }

                    // Single logline result
                    if let generatedLogline {
                        Divider()

                        Text("Generated Logline")
                            .font(.system(size: settings.scaled(13), weight: .semibold))

                        VStack(alignment: .leading, spacing: 8) {
                            Text(generatedLogline)
                                .font(.system(size: settings.scaled(13)))
                                .italic()
                                .foregroundStyle(.purple)

                            Button {
                                onAccept(generatedLogline)
                                dismiss()
                            } label: {
                                Label("Use This Logline", systemImage: "checkmark.circle")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.purple.opacity(0.08)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.purple.opacity(0.2)))
                    }

                    // Variations results
                    if !loglineVariations.isEmpty {
                        Divider()

                        Text("Logline Options")
                            .font(.system(size: settings.scaled(13), weight: .semibold))

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(loglineVariations.enumerated()), id: \.offset) { index, variation in
                                VariationCard(
                                    text: variation,
                                    isSelected: selectedVariationIndex == index,
                                    onSelect: { selectedVariationIndex = index },
                                    onUse: {
                                        onAccept(variation)
                                        dismiss()
                                    }
                                )
                            }

                            if selectedVariationIndex != nil {
                                Button {
                                    onAccept(loglineVariations[selectedVariationIndex!])
                                    dismiss()
                                } label: {
                                    Label("Use Selected Logline", systemImage: "checkmark.circle")
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }

                    // Empty state hint
                    if generatedLogline == nil && loglineVariations.isEmpty {
                        Text("Fill in the story elements above, then generate a logline or get multiple options to choose from.")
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
        .frame(minWidth: 650, idealWidth: 750, minHeight: 550, idealHeight: 650)
    }

    // MARK: - Computed

    /// All four core fields must have non-whitespace content before generation is allowed.
    private var allFieldsComplete: Bool {
        !character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !conflict.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !stakes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Helper Views

    private func partField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: settings.scaled(11), weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: settings.scaled(12)))
        }
    }

    // MARK: - Actions

    private func generateSingleLogline() {
        isGeneratingSingle = true
        errorMessage = nil
        loglineVariations = []

        Task { @MainActor in
            defer { isGeneratingSingle = false }
            if let result = await ai.generateLogline(
                character: character,
                goal: goal,
                conflict: conflict,
                stakes: stakes,
                description: storyDescription,
                wizard: wizard
            ) {
                generatedLogline = result
            } else if case .failed(let msg) = ai.connection {
                errorMessage = msg
            }
        }
    }

    private func generateLoglineVariations() {
        isGeneratingVariations = true
        errorMessage = nil
        generatedLogline = nil

        Task { @MainActor in
            defer { isGeneratingVariations = false }
            let results = await ai.generateLoglineVariations(
                character: character,
                goal: goal,
                conflict: conflict,
                stakes: stakes,
                description: storyDescription,
                wizard: wizard,
                count: 3
            )
            if results.isEmpty {
                errorMessage = "No variations generated. Try filling in more story elements."
            } else {
                loglineVariations = results
            }
        }
    }

    private func clearResults() {
        generatedLogline = nil
        loglineVariations = []
        selectedVariationIndex = nil
    }
}

// MARK: - Variation Card

struct VariationCard: View {
    @EnvironmentObject private var settings: AppSettings
    let text: String
    let isSelected: Bool
    let onSelect: () -> Void
    let onUse: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onSelect) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)

            Text(text)
                .font(.system(size: settings.scaled(12)))
                .italic()
                .foregroundStyle(.purple.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button(action: onUse) {
                Label("Use", systemImage: "arrow.down.doc")
                    .font(.system(size: settings.scaled(10)))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color(nsColor: .controlBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.3) : Color.primary.opacity(0.1)))
    }
}

#Preview {
    LoglineAssistantView(onAccept: { _ in })
        .environmentObject(AppSettings())
        .environmentObject(AIAssistant())
        .environmentObject(WizardState())
}
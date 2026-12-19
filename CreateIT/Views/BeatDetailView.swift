import SwiftUI

struct BeatDetailView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var sync: ProjectSyncStore
    
    let beat: BeatTemplate
    @Binding var beatText: String
    let onSave: () -> Void
    
    @State private var isDraftingWithAI = false
    @State private var draftStatus: String?
    /// Suppresses the onChange unmark while we programmatically set AI-generated text.
    @State private var suppressUnmark = false
    
    init(beat: BeatTemplate, beatText: Binding<String>, onSave: @escaping () -> Void) {
        self.beat = beat
        _beatText = beatText
        self.onSave = onSave
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Beat header
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(laneColor(for: beat.act))
                    .frame(width: 6, height: 48)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(beat.title)
                        .font(.system(size: settings.scaled(15), weight: .bold))
                    
                    if let runtime = wizard.runtime {
                        Text(beat.timing(for: runtime))
                            .font(.system(size: settings.scaled(10), weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    
                    Text("Act \(beat.act)")
                        .font(.system(size: settings.scaled(10), weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            
            Divider()

            // Collaborator change review for THIS beat — shown only when
            // the collaborator changed this beat, with old (red
            // strikethrough) vs new (green) and Agree / Disagree buttons.
            if let change = sync.change(forItem: beat.key),
               let remote = sync.pendingRemoteForOpenProject {
                CollabItemReviewStrip(change: change)
            }

            // Beat text field
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Beat Content")
                        .font(.system(size: settings.scaled(11), weight: .semibold))
                        .foregroundStyle(.primary)

                    if ai.isAIWritten(beat.key) {
                        Label("AI-written", systemImage: "sparkles")
                            .font(.system(size: settings.scaled(9), weight: .semibold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.purple.opacity(0.15)))

                        // Show "User" label alongside when content is mixed (AI + user edits).
                        if hasUserEdits(beat.key) {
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

                LeftAlignedTextEditor(text: $beatText, minHeight: 320)
                    .frame(minHeight: 320)
                    // AI-written content is visually distinct when marking is on.
                    .font(ai.isAIWritten(beat.key)
                        ? .system(size: settings.scaled(13)).italic()
                        : .system(size: settings.scaled(13)))
                    .foregroundStyle(ai.isAIWritten(beat.key) ? Color.purple.opacity(0.85) : Color.primary)
                    .onChange(of: beatText) { _, newText in
                        // Only update the AI mark on MANUAL edits, not when we set it programmatically.
                        guard !suppressUnmark else { return }
                        ai.updateAIMark(beat.key, currentText: newText)
                    }
            }
            
            // Beat purpose/guidance
            if !beat.purpose.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                    
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.tint)
                        Text(beat.purpose)
                            .font(.system(size: settings.scaled(12)))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            
            // AI Assistant section
            if ai.isConfigured {
                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    
                    HStack(spacing: 10) {
                        Button {
                            draftBeatWithAI()
                        } label: {
                            if isDraftingWithAI {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Drafting with AI...")
                                }
                            } else {
                                Label("Draft Beat with AI", systemImage: "sparkles")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isDraftingWithAI || !ai.isConfigured || !wizard.hasPlot)
                        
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
            
            Spacer()
            
            // Action buttons
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                
                Spacer()
                
                Button("Save Beat") {
                    save()
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(24)
        .frame(minWidth: 860, idealWidth: 960, minHeight: 640, idealHeight: 710)
    }
    
    private func laneColor(for act: Int) -> Color {
        switch act {
        case 1: return .blue
        case 2: return .orange
        case 3: return .green
        default: return .purple
        }
    }
    
    private func save() {
        // Trim whitespace and newlines
        beatText = beatText.trimmingCharacters(in: .whitespacesAndNewlines)
        onSave()
        dismiss()
    }
    
    private func draftBeatWithAI() {
        isDraftingWithAI = true
        draftStatus = "Drafting beat with AI..."
        
        Task { @MainActor in
            defer { isDraftingWithAI = false }
            
            do {
                let draft = await ai.draftBeat(beat, wizard: wizard)
                
                if let cleaned = draft?.trimmingCharacters(in: .whitespacesAndNewlines), !cleaned.isEmpty {
                    suppressUnmark = true
                    beatText = cleaned
                    // Re-apply the mark after onChange has had a chance to fire.
                    DispatchQueue.main.async {
                        ai.markAIWritten(beat.key, text: cleaned)
                        suppressUnmark = false
                    }
                    draftStatus = "Beat content updated with AI assistance"
                } else {
                    draftStatus = "AI could not generate beat content"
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
        return beatText.trimmingCharacters(in: .whitespacesAndNewlines) != original.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

#Preview {
    BeatDetailView(
        beat: BeatTemplate(key: "test", act: 1, actLabel: "Act I", title: "Test Beat", purpose: "Test purpose", placeholder: "Type here...", startPct: 0, endPct: 30),
        beatText: .constant(""),
        onSave: {}
    )
}

import SwiftUI

struct EditSceneView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var ai: AIAssistant
    @EnvironmentObject private var wizard: WizardState
    
    let scene: SceneOutlineScene
    let onSave: (SceneOutlineScene) -> Void
    
    @State private var title: String
    @State private var summary: String
    @State private var isDraftingWithAI = false
    @State private var draftStatus: String?
    /// Suppresses the onChange unmark while we programmatically set AI-generated text.
    @State private var suppressUnmark = false
    
    init(scene: SceneOutlineScene, onSave: @escaping (SceneOutlineScene) -> Void) {
        self.scene = scene
        self.onSave = onSave
        _title = State(initialValue: scene.title)
        _summary = State(initialValue: scene.summary)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Scene header
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(laneColor(for: scene.act))
                    .frame(width: 6, height: 48)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Scene \(scene.beatSceneNumber)")
                        .font(.system(size: settings.scaled(10), weight: .semibold))
                        .foregroundStyle(.secondary)
                    
                    if let beatKey = scene.beatKey {
                        HStack(spacing: 4) {
                            Text("Beat:")
                                .font(.system(size: settings.scaled(10), weight: .medium))
                                .foregroundStyle(.primary)
                            Text(beatKey)
                                .font(.system(size: settings.scaled(10), weight: .regular))
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    Text("Act \(scene.act)")
                        .font(.system(size: settings.scaled(10), weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            
            Divider()
            
            // Title field
            VStack(alignment: .leading, spacing: 6) {
                Text("Title")
                    .font(.system(size: settings.scaled(11), weight: .semibold))
                    .foregroundStyle(.primary)
                
                TextField("Scene title", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .padding(.vertical, 8)
            }
            
            // Summary field
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Summary")
                        .font(.system(size: settings.scaled(11), weight: .semibold))
                        .foregroundStyle(.primary)

                    if ai.isAIWritten("scene:\(scene.id.uuidString)") {
                        Label("AI-written", systemImage: "sparkles")
                            .font(.system(size: settings.scaled(9), weight: .semibold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.purple.opacity(0.15)))

                        // Show "User" label alongside when content is mixed (AI + user edits).
                        if hasUserEdits("scene:\(scene.id.uuidString)") {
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

                LeftAlignedTextEditor(text: $summary, minHeight: 320)
                    .frame(minHeight: 320)
                    // AI-written content is visually distinct when marking is on.
                    .font(ai.isAIWritten("scene:\(scene.id.uuidString)")
                        ? .system(size: settings.scaled(13)).italic()
                        : .system(size: settings.scaled(13)))
                    .foregroundStyle(ai.isAIWritten("scene:\(scene.id.uuidString)") ? Color.purple.opacity(0.85) : Color.primary)
                    .onChange(of: summary) { _, newText in
                        // Only update the AI mark on MANUAL edits, not when we set it programmatically.
                        guard !suppressUnmark else { return }
                        ai.updateAIMark("scene:\(scene.id.uuidString)", currentText: newText)
                    }
            }
            
            // AI Assistant section
            if ai.isConfigured {
                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    
                    HStack(spacing: 10) {
                        Button {
                            draftSceneWithAI()
                        } label: {
                            if isDraftingWithAI {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Drafting with AI...")
                                }
                            } else {
                                Label("Draft Scene with AI", systemImage: "sparkles")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isDraftingWithAI || !ai.isConfigured)
                        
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
                
                Button("Save Scene") {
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
        var updatedScene = scene
        updatedScene.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        updatedScene.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        onSave(updatedScene)
        dismiss()
    }
    
    private func draftSceneWithAI() {
        isDraftingWithAI = true
        draftStatus = "Drafting scene with AI..."
        
        Task { @MainActor in
            defer { isDraftingWithAI = false }
            
            do {
                // Get the beat for this scene to provide context
                let beatKey = scene.beatKey ?? ""
                let beat = wizard.beats.first(where: { $0.key == beatKey })
                
                guard let beat else {
                    draftStatus = "No beat found for this scene"
                    return
                }
                
                // Draft the scene summary using AI
                let draft = await ai.draftSceneOutline(
                    for: beat,
                    sceneID: scene.id,
                    sceneIndex: scene.beatSceneNumber,
                    sceneCount: 1,
                    seedText: summary.trimmingCharacters(in: .whitespacesAndNewlines),
                    wizard: wizard
                )
                
                if let cleaned = draft?.trimmingCharacters(in: .whitespacesAndNewlines), !cleaned.isEmpty {
                    suppressUnmark = true
                    summary = cleaned
                    // Re-apply the mark after onChange has had a chance to fire.
                    DispatchQueue.main.async {
                        ai.markAIWritten("scene:\(scene.id.uuidString)", text: cleaned)
                        suppressUnmark = false
                    }
                    draftStatus = "Scene summary updated with AI assistance"
                } else {
                    draftStatus = "AI could not generate scene content"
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
        return summary.trimmingCharacters(in: .whitespacesAndNewlines) != original.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct LeftAlignedTextEditor: NSViewRepresentable {
    @Binding var text: String
    var minHeight: CGFloat
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }
        
        textView.isEditable = true
        textView.isSelectable = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.lineFragmentPadding = 8
        textView.backgroundColor = .textBackgroundColor
        textView.font = NSFont.preferredFont(forTextStyle: .callout)
        textView.string = text
        textView.delegate = context.coordinator

        // Set left alignment
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        textView.defaultParagraphStyle = paragraphStyle
        
        return scrollView
    }
    
    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = nsView.documentView as? NSTextView else { return }
        // Only update if the external value differs from what's displayed,
        // and avoid clobbering while the user is actively typing.
        if textView.string != text, !context.coordinator.isEditing {
            textView.string = text
        }
    }
    
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: LeftAlignedTextEditor
        /// Tracks whether the user is currently editing to prevent updateNSView from clobbering.
        var isEditing = false

        init(_ parent: LeftAlignedTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            isEditing = true
            parent.text = textView.string
        }

        func textDidEndEditing(_ notification: Notification) {
            isEditing = false
        }
    }
}

#Preview {
    EditSceneView(
        scene: SceneOutlineScene(act: 1, beatKey: "catalyst", beatSceneNumber: 1, title: "", summary: ""),
        onSave: { _ in }
    )
}

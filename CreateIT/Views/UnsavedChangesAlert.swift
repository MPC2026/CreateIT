import SwiftUI

/// Alert shown when the user tries to close/quit with unsaved changes.
struct UnsavedChangesAlert: View {
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var templateLibrary: TemplateLibraryStore
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Unsaved Changes")
                        .font(.headline)

                    Text("You have unsaved changes to your script. What would you like to do?")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                Button {
                    templateLibrary.saveCurrent(from: wizard)
                    isPresented = false
                } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)

                Button(role: .destructive) {
                    wizard.reset()
                    isPresented = false
                } label: {
                    Label("Discard", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    isPresented = false
                } label: {
                    Label("Cancel", systemImage: "xmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(24)
        .frame(minWidth: 380)
    }
}

/// Wrapper view that presents the unsaved changes alert.
struct UnsavedChangesAlertModifier: ViewModifier {
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content
            .alert("Unsaved Changes", isPresented: $isPresented) {
                Button("Save") {
                    // Handled by the custom alert view below.
                }
                Button("Discard", role: .destructive) {
                    // Handled by the custom alert view below.
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("You have unsaved changes to your script.")
            }
    }
}

/// A sheet-based version of the unsaved changes dialog for more control.
struct UnsavedChangesSheet: View {
    @EnvironmentObject private var wizard: WizardState
    @EnvironmentObject private var templateLibrary: TemplateLibraryStore
    @Binding var isPresented: Bool

    /// Builds a short preview of what content exists in the current wizard state.
    private var unsavedPreview: String {
        var parts: [String] = []

        if !wizard.projectTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("Title: \(wizard.projectTitle)")
        }
        if !wizard.logline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let logline = wizard.logline.trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = logline.count > 80 ? String(logline.prefix(77)) + "…" : logline
            parts.append("Logline: \(preview)")
        }
        if !wizard.plot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let wordCount = wizard.plot.split(separator: " ").count
            parts.append("Plot: \(wordCount) words")
        }

        let filledBeats = wizard.entries.values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        if filledBeats > 0 {
            parts.append("Beat drafts: \(filledBeats)")
        }

        let filledScenes = wizard.scenes.filter { !$0.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        if filledScenes > 0 {
            parts.append("Scene outlines: \(filledScenes)")
        }

        if let structure = wizard.structure {
            parts.append("Structure: \(structure.title)")
        }

        return parts.isEmpty ? "No content detected." : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Unsaved Changes")
                        .font(.title2.weight(.semibold))

                    Text("You have unsaved changes to your script.")
                        .font(.body)
                        .foregroundStyle(.secondary)

                    Text("Would you like to save before continuing?")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            // Preview of unsaved content.
            VStack(alignment: .leading, spacing: 6) {
                Text("Current content:")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                Text(unsavedPreview)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08)))
            }

            Divider()

            HStack(spacing: 12) {
                Button {
                    templateLibrary.saveCurrent(from: wizard)
                    isPresented = false
                } label: {
                    Label("Save Changes", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button(role: .destructive) {
                    wizard.reset()
                    isPresented = false
                } label: {
                    Label("Discard Changes", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button {
                    isPresented = false
                } label: {
                    Label("Cancel", systemImage: "xmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .padding(28)
        .frame(minWidth: 460, minHeight: 240)
    }
}
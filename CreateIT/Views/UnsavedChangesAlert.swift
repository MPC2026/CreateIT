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
        .frame(minWidth: 420, minHeight: 200)
    }
}
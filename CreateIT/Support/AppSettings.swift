import SwiftUI

/// Where the writer's projects live.
enum StorageMode: String, Codable, CaseIterable {
    case local
    case online

    var label: String {
        switch self {
        case .local: return "On This Mac"
        case .online: return "Online (CreateIT)"
        }
    }
}

/// App-wide appearance settings. Persisted in UserDefaults so the chosen
/// text scale survives relaunches.
@MainActor
final class AppSettings: ObservableObject {

    /// Multiplier applied to all app text. 1.0 = default size.
    @AppStorage("app.textScale") var textScale: Double = 1.0

    /// Where projects are stored. `.local` = on this Mac only (v3 behavior,
    /// the default). `.online` = synced to the CreateIT API.
    @AppStorage("storage.mode") var storageMode: StorageMode = .local

    /// When online storage is on, also keep a local copy as backup.
    @AppStorage("storage.backupLocally") var backupLocally: Bool = true

    /// Night mode — dark appearance for the ENTIRE app. Persisted so the
    /// choice survives relaunches. Default: light.
    @AppStorage("app.nightMode") var nightMode: Bool = false

    /// EDIT MODE for collaborated projects. Collaborated projects open
    /// READ-ONLY by default; the user clicks "Edit" to make changes, and
    /// clicking Save returns to read-only. Local-only projects are always
    /// editable (this flag is ignored for them).
    @AppStorage("collab.editMode") var collabEditMode: Bool = false

    static let minScale = 0.85
    static let maxScale = 1.6

    /// Scales a fixed font size by the current text scale, clamped to sane bounds.
    func scaled(_ size: CGFloat) -> CGFloat {
        max(9, (size * textScale).rounded())
    }

    func reset() {
        textScale = 1.0
    }
}

// MARK: - Settings sheet

/// General app settings, including text size.
struct AppSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Image(systemName: "gearshape.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Settings")
                    .font(.title2.weight(.bold))
                Spacer()
            }

            // Text size section
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Text Size").font(.headline)
                    Spacer()
                    Button("Reset") { settings.reset() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }

                Text("Adjust the size of text throughout the app.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    Image(systemName: "textformat.size.smaller")
                        .foregroundStyle(.secondary)
                    Slider(
                        value: $settings.textScale,
                        in: AppSettings.minScale...AppSettings.maxScale,
                        step: 0.05
                    ) {
                        Text("Text Size")
                    } minimumValueLabel: {
                        Text("A").font(.caption)
                    } maximumValueLabel: {
                        Text("A").font(.title2)
                    }
                    Image(systemName: "textformat.size.larger")
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Spacer()
                    Text("\(Int((settings.textScale * 100).rounded()))%")
                        .font(.callout.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                // Live preview at the chosen scale.
                VStack(alignment: .leading, spacing: 4) {
                    Text("Preview")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("The quick brown fox jumps over the lazy dog.")
                        .font(.system(size: 14 * settings.textScale))
                    Text("Beat descriptions and scene outlines appear here.")
                        .font(.system(size: 12 * settings.textScale))
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor)))
            }

            // Appearance section — night mode toggle for the whole app.
            VStack(alignment: .leading, spacing: 10) {
                Text("Appearance").font(.headline)
                Text("Night mode switches the entire app to a dark theme.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Toggle(isOn: $settings.nightMode) {
                    HStack(spacing: 6) {
                        Image(systemName: settings.nightMode ? "moon.fill" : "sun.max.fill")
                            .foregroundStyle(settings.nightMode ? .indigo : .orange)
                        Text(settings.nightMode ? "Night Mode — ON" : "Night Mode — OFF")
                            .font(.callout)
                    }
                }
                .toggleStyle(.switch)
            }

            // Storage section — only meaningful when signed in.
            VStack(alignment: .leading, spacing: 10) {
                Text("Storage").font(.headline)
                Text("Choose where your projects are kept. Local is the default " +
                     "and works without an account.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Picker("", selection: $settings.storageMode) {
                    ForEach(StorageMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if settings.storageMode == .online {
                    Toggle("Also back up locally", isOn: $settings.backupLocally)
                        .font(.callout)
                }
            }

            Spacer()

            // Footer — Cancel (left) and Done/Confirm (right). Settings
            // save live, so Done simply closes the sheet; the buttons give
            // the sense of completion the old top-right X lacked.
            Divider()
            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Label("Done", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(minWidth: 460, minHeight: 380)
    }
}

#Preview {
    AppSettingsView()
        .environmentObject(AppSettings())
}
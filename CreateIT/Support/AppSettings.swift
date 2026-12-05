import SwiftUI

/// App-wide appearance settings. Persisted in UserDefaults so the chosen
/// text scale survives relaunches.
@MainActor
final class AppSettings: ObservableObject {

    /// Multiplier applied to all app text. 1.0 = default size.
    @AppStorage("app.textScale") var textScale: Double = 1.0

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
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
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

            Spacer()
        }
        .padding(24)
        .frame(minWidth: 460, minHeight: 380)
    }
}

#Preview {
    AppSettingsView()
        .environmentObject(AppSettings())
}
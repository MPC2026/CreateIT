import SwiftUI

/// A "story clock" — all scenes arranged around a circle in story order,
/// colored by act, for checking and balancing pacing (Seth Worley-style
/// scene-by-scene rhythm review). Opened from a link on the Scenes page.
struct StoryClockView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @Environment(\.dismiss) private var dismiss

    private var scenes: [SceneOutlineScene] { wizard.orderedScenes }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "clock.arrow.2.circlepath")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Story Clock")
                    .font(.title2.weight(.bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("Every scene in story order, around the clock. Use it to check rhythm and balance — look for stretches of the same energy, missing reversals, or scenes that repeat each other's beat.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if scenes.isEmpty {
                Spacer()
                Text("No scenes yet. Build the scene list first.")
                    .font(.system(size: settings.scaled(12)))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                clockBody
            }

            Divider()

            HStack(spacing: 14) {
                legendDot(actColor(1), "Act 1")
                legendDot(actColor(2), "Act 2A")
                legendDot(actColor(3), "Act 2B")
                legendDot(actColor(4), "Act 3")
                Spacer()
                Text("\(scenes.count) scenes")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(minWidth: 720, idealWidth: 820, minHeight: 640, idealHeight: 760)
    }

    // MARK: - Clock

    private var clockBody: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height - 4)
            let center = CGPoint(x: geo.size.width / 2, y: (geo.size.height - 4) / 2)
            let radius = side / 2 - 46

            ZStack {
                // Clock face rings.
                Circle()
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                Circle()
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                    .scaleEffect(0.72)
                Circle()
                    .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
                    .scaleEffect(0.44)

                // Act arc bands behind the scene dots.
                ForEach(actArcs, id: \.act) { arc in
                    arcPath(arc: arc, center: center, radius: radius)
                        .stroke(actColor(arc.act), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .opacity(0.25)
                }

                // Scene dots + labels.
                ForEach(Array(scenes.enumerated()), id: \.element.id) { index, scene in
                    let angle = angle(for: index, count: scenes.count)
                    let point = CGPoint(
                        x: center.x + radius * cos(angle),
                        y: center.y + radius * sin(angle))

                    sceneDot(index: index + 1, scene: scene, at: point, center: center, radius: radius)
                }

                // Center summary.
                VStack(spacing: 2) {
                    Text("\(scenes.count)")
                        .font(.system(size: settings.scaled(26), weight: .heavy, design: .rounded))
                    Text("scenes")
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// Angle for scene `index` (0-based) of `count`, starting at 12 o'clock,
    /// going clockwise.
    private func angle(for index: Int, count: Int) -> CGFloat {
        let step = (2 * CGFloat.pi) / CGFloat(max(count, 1))
        return -CGFloat.pi / 2 + CGFloat(index) * step
    }

    private func actColor(_ act: Int) -> Color {
        switch act {
        case 1: return Color(red: 0.48, green: 0.35, blue: 0.95)   // violet
        case 2: return Color(red: 0.95, green: 0.20, blue: 0.55)   // magenta
        case 3: return Color(red: 0.10, green: 0.85, blue: 0.85)   // teal
        case 4: return Color(red: 0.62, green: 0.85, blue: 0.20)   // lime
        default: return Color(red: 0.55, green: 0.55, blue: 0.60)
        }
    }

    // MARK: - Act arcs

    private struct ActArc {
        let act: Int
        let startIndex: Int
        let endIndex: Int
    }

    private var actArcs: [ActArc] {
        var arcs: [ActArc] = []
        var currentAct: Int? = nil
        var start = 0
        for (index, scene) in scenes.enumerated() {
            if scene.act != currentAct {
                if let act = currentAct {
                    arcs.append(ActArc(act: act, startIndex: start, endIndex: index - 1))
                }
                currentAct = scene.act
                start = index
            }
        }
        if let act = currentAct {
            arcs.append(ActArc(act: act, startIndex: start, endIndex: scenes.count - 1))
        }
        return arcs
    }

    private func arcPath(arc: ActArc, center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        let startAngle = angle(for: arc.startIndex, count: scenes.count) - 0.02
        let endAngle = angle(for: arc.endIndex, count: scenes.count) + 0.02
        path.addArc(center: center, radius: radius,
                    startAngle: .radians(startAngle), endAngle: .radians(endAngle), clockwise: false)
        return path
    }

    // MARK: - Scene dot

    private func sceneDot(index: Int, scene: SceneOutlineScene, at point: CGPoint,
                         center: CGPoint, radius: CGFloat) -> some View {
        let hasContent = !scene.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let tint = actColor(scene.act)

        return ZStack {
            Circle()
                .fill(hasContent ? tint : tint.opacity(0.35))
                .frame(width: 18, height: 18)
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
            Text("\(index)")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white)
        }
        .position(point)
        .help("\(index). \(scene.title)\n\(scene.summary)")
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
        }
    }
}
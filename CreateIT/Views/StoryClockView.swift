import SwiftUI

/// A "story clock" — all scenes arranged around a circle in story order,
/// colored by act, for checking and balancing pacing (Seth Worley-style
/// scene-by-scene rhythm review). Opened from a link on the Scenes page.
struct StoryClockView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState
    @Environment(\.dismiss) private var dismiss

    /// Zoom level for the clock face. 1.0 = fit; larger = zoom in.
    @State private var zoom: CGFloat = 1.0
    /// Pan offset while zoomed in.
    @State private var panOffset: CGSize = .zero
    /// Accumulated magnification during an in-flight magnify gesture.
    @State private var gestureZoomBase: CGFloat = 1.0

    /// Display filters — which closure statuses are shown on the clock.
    @State private var showClosed = true
    @State private var showOpen = true
    @State private var showNoOpposite = true
    /// Whether act arc bands are drawn.
    @State private var showActBands = true

    private static let minZoom: CGFloat = 0.5
    private static let maxZoom: CGFloat = 6.0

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

            // Zoom controls.
            if !scenes.isEmpty {
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { zoom = max(Self.minZoom, zoom / 1.3) }
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(zoom <= Self.minZoom)

                    Text("\(Int(zoom * 100))%")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 44)

                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { zoom = min(Self.maxZoom, zoom * 1.3) }
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(zoom >= Self.maxZoom)

                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            zoom = 1.0
                            panOffset = .zero
                        }
                    } label: {
                        Label("Fit", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: settings.scaled(10)))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(zoom == 1.0 && panOffset == .zero)

                    Spacer()

                    Text("Scroll to zoom · drag to pan")
                        .font(.system(size: settings.scaled(9)))
                        .foregroundStyle(.tertiary)
                }
            }

            Divider()

            // Display filter checkboxes — toggle what shows on the clock.
            HStack(spacing: 14) {
                Toggle(isOn: $showClosed) {
                    Label("closed", systemImage: "arrow.left.arrow.right")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.green)
                }
                .toggleStyle(.checkbox)

                Toggle(isOn: $showOpen) {
                    Label("open", systemImage: "circle.dashed")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .toggleStyle(.checkbox)

                Toggle(isOn: $showNoOpposite) {
                    Label("no opposite", systemImage: "exclamationmark.triangle")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.orange)
                }
                .toggleStyle(.checkbox)

                Toggle(isOn: $showActBands) {
                    Label("act bands", systemImage: "circle.dotted")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .toggleStyle(.checkbox)

                Spacer()

                Text("\(visibleSceneCount) of \(scenes.count) shown")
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
            let radius = side / 2 - 120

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
                if showActBands {
                    ForEach(actArcs, id: \.act) { arc in
                        arcPath(arc: arc, center: center, radius: radius)
                            .stroke(actColor(arc.act), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .opacity(0.25)
                    }
                }

                // Scene marks: dot + short description + closure badge,
                // arranged radially like the reference PDFs. Hidden marks
                // still occupy their angle so positions stay stable.
                ForEach(Array(scenes.enumerated()), id: \.element.id) { index, scene in
                    let angle = angle(for: index, count: scenes.count)
                    let point = CGPoint(
                        x: center.x + radius * cos(angle),
                        y: center.y + radius * sin(angle))

                    if isMarkVisible(closureStatus(for: scene)) {
                        sceneMark(index: index + 1, scene: scene, angle: angle,
                                  point: point, center: center, radius: radius)
                    } else {
                        // Faint placeholder dot so the rhythm stays readable.
                        Circle()
                            .fill(Color.primary.opacity(0.08))
                            .frame(width: 8, height: 8)
                            .position(point)
                    }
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
            // Apply zoom + pan to the whole clock face.
            .scaleEffect(zoom)
            .offset(panOffset)
            .clipped()
            // Pinch zoom — anchored on the gesture so the point under the
            // fingers stays put while zooming.
            .gesture(
                MagnifyGesture()
                    .onChanged { value in
                        if value.magnification == 1 { gestureZoomBase = zoom }
                        let newZoom = gestureZoomBase * value.magnification
                        zoom = min(max(newZoom, Self.minZoom), Self.maxZoom)
                    }
                    .onEnded { _ in
                        gestureZoomBase = zoom
                    }
            )
            // Drag to pan when zoomed in.
            .simultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        guard zoom > 1.0 else { return }
                        panOffset = value.translation
                    }
                    .onEnded { value in
                        panOffset = value.translation
                    }
            )
        }
    }

    /// Angle for scene `index` (0-based) of `count`, starting at 12 o'clock,
    /// going clockwise.
    private func angle(for index: Int, count: Int) -> CGFloat {
        let step = (2 * CGFloat.pi) / CGFloat(max(count, 1))
        return -CGFloat.pi / 2 + CGFloat(index) * step
    }

    /// Whether a scene's mark is visible under the current filter checkboxes.
    private func isMarkVisible(_ status: ClosureStatus) -> Bool {
        switch status {
        case .closed: return showClosed
        case .open: return showOpen
        case .pending: return showNoOpposite
        }
    }

    /// Number of scene marks currently visible.
    private var visibleSceneCount: Int {
        scenes.filter { isMarkVisible(closureStatus(for: $0)) }.count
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

    // MARK: - Scene mark (dot + description + closure badge)

    /// A scene's mark on the clock: the numbered dot on the ring, a short
    /// description label outside it, and a closure badge showing whether the
    /// scene has an opposite/closure scene later in the story.
    private func sceneMark(index: Int, scene: SceneOutlineScene, angle: CGFloat,
                          point: CGPoint, center: CGPoint, radius: CGFloat) -> some View {
        let hasContent = !scene.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let tint = actColor(scene.act)
        let closure = closureStatus(for: scene)

        // Description label sits just outside the dot, radially aligned.
        let labelRadius = radius + 34
        let labelPoint = CGPoint(
            x: center.x + labelRadius * cos(angle),
            y: center.y + labelRadius * sin(angle))

        // Keep the label upright but nudge its alignment by which side of the
        // clock it's on so text doesn't run into the ring.
        let normalized = (angle + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
        let isRightSide = normalized < .pi / 2 || normalized > 3 * .pi / 2
        let isTop = normalized > 1.25 * .pi && normalized < 1.75 * .pi

        return ZStack {
            // Connector line from dot toward the label.
            Path { path in
                path.move(to: point)
                path.addLine(to: labelPoint)
            }
            .stroke(tint.opacity(0.35), lineWidth: 1)

            // The dot itself.
            ZStack {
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

            // Short description + closure badge.
            VStack(alignment: isRightSide ? .leading : .trailing, spacing: 2) {
                Text(shortDescription(for: scene))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(isRightSide ? .leading : .trailing)

                closureBadge(closure, tint: tint)
            }
            .frame(width: 110, alignment: isRightSide ? .leading : .trailing)
            .position(labelPoint)
        }
        .help("\(index). \(scene.title)\n\(scene.summary)")
    }

    /// A compact one-line description of the scene for the clock label.
    private func shortDescription(for scene: SceneOutlineScene) -> String {
        let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !summary.isEmpty {
            // First sentence, capped.
            let firstSentence = summary.components(separatedBy: CharacterSet(charactersIn: ".!?"))
                .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? summary
            let trimmed = firstSentence.trimmingCharacters(in: .whitespaces)
            return trimmed.count > 80 ? String(trimmed.prefix(77)) + "…" : trimmed
        }
        let title = scene.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? "Untitled scene" : title
    }

    /// Whether this scene has an opposite/closure later in the story.
    /// Heuristic: a scene "closes" when a LATER scene in the same beat or a
    /// later act reverses its emotional direction (emotionalChangeEnd of the
    /// earlier scene vs emotionalChangeStart of the later one), or when the
    /// later scene's outcome references the earlier scene's outcome.
    private enum ClosureStatus {
        case closed        // an opposite/closure scene exists later
        case open          // no closure needed (e.g. setup, connector scenes)
        case pending       // content exists but no opposite found yet
    }

    private func closureStatus(for scene: SceneOutlineScene) -> ClosureStatus {
        guard let index = scenes.firstIndex(where: { $0.id == scene.id }) else { return .open }
        let hasContent = !scene.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasContent else { return .open }

        let laterScenes = Array(scenes[(index + 1)...])
        guard !laterScenes.isEmpty else { return .pending }

        let startEmotion = scene.emotionalChangeStart?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let endEmotion = scene.emotionalChangeEnd?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""

        // Look for a later scene whose opening emotion opposes this scene's
        // ending emotion (e.g. "hopeful" → later "desperate"), or whose
        // outcome explicitly reverses this scene's outcome.
        for later in laterScenes {
            let laterStart = later.emotionalChangeStart?
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            let laterOutcome = later.outcome?
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            let thisOutcome = scene.outcome?
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""

            // Direct emotional opposition: this scene ends on X, a later scene
            // opens on a different state and the story moved on.
            if !endEmotion.isEmpty && !laterStart.isEmpty && endEmotion != laterStart {
                return .closed
            }
            // Outcome reversal: later outcome mentions this scene's outcome.
            if !thisOutcome.isEmpty && !laterOutcome.isEmpty
                && laterOutcome.contains(thisOutcome) {
                return .closed
            }
        }

        // Final scene of the story never needs a closure.
        if index == scenes.count - 1 { return .open }

        return .pending
    }

    @ViewBuilder
    private func closureBadge(_ status: ClosureStatus, tint: Color) -> some View {
        switch status {
        case .closed:
            Label("closed", systemImage: "arrow.left.arrow.right")
                .font(.system(size: 7.5, weight: .semibold))
                .foregroundStyle(.green)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(Color.green.opacity(0.15)))
        case .open:
            Label("open", systemImage: "circle.dashed")
                .font(.system(size: 7.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(Color.secondary.opacity(0.12)))
        case .pending:
            Label("no opposite", systemImage: "exclamationmark.triangle")
                .font(.system(size: 7.5, weight: .semibold))
                .foregroundStyle(.orange)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(Color.orange.opacity(0.15)))
        }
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
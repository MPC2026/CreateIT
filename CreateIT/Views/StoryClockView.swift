import SwiftUI

/// A "story clock" — BEATS arranged around a circle in story order, with
/// their scenes summarized or detailed, for checking and balancing pacing
/// (Seth Worley-style rhythm review). Opened from a link on the Scenes page.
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

    /// Which beats are hidden from the clock, keyed by beat key.
    @State private var hiddenBeatKeys: Set<String> = []
    /// Summarized (one mark per beat) vs detailed (one mark per scene).
    @State private var detailedMode = false
    /// Whether act arc bands are drawn.
    @State private var showActBands = true

    private static let minZoom: CGFloat = 0.5
    private static let maxZoom: CGFloat = 6.0

    /// Beats in story order that have at least one scene.
    private var beatsWithScenes: [BeatTemplate] {
        wizard.beats.filter { beat in
            wizard.scenes.contains { $0.beatKey == beat.key }
        }
    }

    /// Visible beats after the show/hide filter.
    private var visibleBeats: [BeatTemplate] {
        beatsWithScenes.filter { !hiddenBeatKeys.contains($0.key) }
    }

    /// The marks placed on the clock: one per beat in summarized mode,
    /// one per scene in detailed mode.
    private enum ClockMark: Identifiable {
        case beat(BeatTemplate, sceneCount: Int)
        case scene(SceneOutlineScene, beatTitle: String)

        var id: String {
            switch self {
            case .beat(let beat, _): return "beat:\(beat.key)"
            case .scene(let scene, _): return "scene:\(scene.id.uuidString)"
            }
        }

        var act: Int {
            switch self {
            case .beat(let beat, _): return beat.act
            case .scene(let scene, _): return scene.act
            }
        }

        var hasContent: Bool {
            switch self {
            case .beat(_, let sceneCount): return sceneCount > 0
            case .scene(let scene, _):
                return !scene.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
    }

    private var clockMarks: [ClockMark] {
        if detailedMode {
            return visibleBeats.flatMap { beat in
                wizard.scenes
                    .filter { $0.beatKey == beat.key }
                    .sorted { $0.beatSceneNumber < $1.beatSceneNumber }
                    .map { ClockMark.scene($0, beatTitle: beat.title) }
            }
        } else {
            return visibleBeats.map { beat in
                let count = wizard.scenes.filter { $0.beatKey == beat.key }.count
                return ClockMark.beat(beat, sceneCount: count)
            }
        }
    }

    private var totalSceneCount: Int {
        visibleBeats.reduce(0) { total, beat in
            total + wizard.scenes.filter { $0.beatKey == beat.key }.count
        }
    }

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

            Text("Beats around the clock in story order. Use it to check rhythm and balance — look for stretches of the same energy, missing reversals, or beats that repeat each other.")
                .font(.system(size: settings.scaled(11)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if beatsWithScenes.isEmpty {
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
            if !beatsWithScenes.isEmpty {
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

            // Mode + act-band toggles.
            HStack(spacing: 14) {
                Picker("Detail", selection: $detailedMode) {
                    Text("Summarized").tag(false)
                    Text("Detailed").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 220)

                Toggle(isOn: $showActBands) {
                    Label("act bands", systemImage: "circle.dotted")
                        .font(.system(size: settings.scaled(10), weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .toggleStyle(.checkbox)

                Spacer()

                Text("\(clockMarks.count) of \(detailedMode ? totalSceneCount : beatsWithScenes.count) shown")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
            }

            // Beat show/hide chips.
            if !beatsWithScenes.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(beatsWithScenes) { beat in
                            let isHidden = hiddenBeatKeys.contains(beat.key)
                            Button {
                                if isHidden {
                                    hiddenBeatKeys.remove(beat.key)
                                } else {
                                    hiddenBeatKeys.insert(beat.key)
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(actColor(beat.act))
                                        .frame(width: 7, height: 7)
                                    Text(beat.title)
                                        .font(.system(size: settings.scaled(10), weight: .medium))
                                        .lineLimit(1)
                                    Image(systemName: isHidden ? "eye.slash" : "eye")
                                        .font(.system(size: settings.scaled(8)))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(isHidden
                                                   ? Color.primary.opacity(0.06)
                                                   : actColor(beat.act).opacity(0.14)))
                                .foregroundStyle(isHidden ? Color.secondary : .primary)
                            }
                            .buttonStyle(.plain)
                            .help(isHidden ? "Show \(beat.title)" : "Hide \(beat.title)")
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(20)
        .frame(minWidth: 980, idealWidth: 1100, minHeight: 780, idealHeight: 900)
    }

    // MARK: - Clock

    private var clockBody: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height - 4)
            let center = CGPoint(x: geo.size.width / 2, y: (geo.size.height - 4) / 2)
            let radius = side / 2 - 150
            let marks = clockMarks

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

                // Act arc bands behind the marks.
                if showActBands {
                    ForEach(actArcs(marks: marks), id: \.act) { arc in
                        arcPath(arc: arc, count: marks.count, center: center, radius: radius)
                            .stroke(actColor(arc.act), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .opacity(0.25)
                    }
                }

                // Marks: dot + label, arranged radially.
                ForEach(Array(marks.enumerated()), id: \.element.id) { index, mark in
                    let angle = angle(for: index, count: marks.count)
                    let point = CGPoint(
                        x: center.x + radius * cos(angle),
                        y: center.y + radius * sin(angle))

                    markView(mark: mark, index: index + 1, angle: angle,
                             point: point, center: center, radius: radius)
                }

                // Center summary.
                VStack(spacing: 2) {
                    Text("\(marks.count)")
                        .font(.system(size: settings.scaled(26), weight: .heavy, design: .rounded))
                    Text(detailedMode ? "scenes" : "beats")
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

    /// Angle for mark `index` (0-based) of `count`, starting at 12 o'clock,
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

    private func actArcs(marks: [ClockMark]) -> [ActArc] {
        var arcs: [ActArc] = []
        var currentAct: Int? = nil
        var start = 0
        for (index, mark) in marks.enumerated() {
            if mark.act != currentAct {
                if let act = currentAct {
                    arcs.append(ActArc(act: act, startIndex: start, endIndex: index - 1))
                }
                currentAct = mark.act
                start = index
            }
        }
        if let act = currentAct {
            arcs.append(ActArc(act: act, startIndex: start, endIndex: marks.count - 1))
        }
        return arcs
    }

    private func arcPath(arc: ActArc, count: Int, center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        let startAngle = angle(for: arc.startIndex, count: count) - 0.02
        let endAngle = angle(for: arc.endIndex, count: count) + 0.02
        path.addArc(center: center, radius: radius,
                    startAngle: .radians(startAngle), endAngle: .radians(endAngle), clockwise: false)
        return path
    }

    // MARK: - Marks

    @ViewBuilder
    private func markView(mark: ClockMark, index: Int, angle: CGFloat,
                          point: CGPoint, center: CGPoint, radius: CGFloat) -> some View {
        let tint = actColor(mark.act)

        // Label sits just outside the dot, radially aligned.
        let labelRadius = radius + 48
        let labelPoint = CGPoint(
            x: center.x + labelRadius * cos(angle),
            y: center.y + labelRadius * sin(angle))

        let normalized = (angle + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
        let isRightSide = normalized < .pi / 2 || normalized > 3 * .pi / 2

        ZStack {
            // Connector line from dot toward the label.
            Path { path in
                path.move(to: point)
                path.addLine(to: labelPoint)
            }
            .stroke(tint.opacity(0.35), lineWidth: 1)

            // The dot itself.
            ZStack {
                Circle()
                    .fill(mark.hasContent ? tint : tint.opacity(0.35))
                    .frame(width: 24, height: 24)
                    .overlay(
                        Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 1.5))
                Text("\(index)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            }
            .position(point)

            // Label: beat title (+ scene count) or scene description.
            VStack(alignment: isRightSide ? .leading : .trailing, spacing: 2) {
                Text(labelText(for: mark))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(isRightSide ? .leading : .trailing)
            }
            .frame(width: 150, alignment: isRightSide ? .leading : .trailing)
            .position(labelPoint)
        }
        .help(helpText(for: mark))
    }

    private func labelText(for mark: ClockMark) -> String {
        switch mark {
        case .beat(let beat, let sceneCount):
            let plural = sceneCount == 1 ? "scene" : "scenes"
            return "\(beat.title) · \(sceneCount) \(plural)"
        case .scene(let scene, _):
            return shortDescription(for: scene)
        }
    }

    private func helpText(for mark: ClockMark) -> String {
        switch mark {
        case .beat(let beat, _):
            let scenes = wizard.scenes
                .filter { $0.beatKey == beat.key }
                .sorted { $0.beatSceneNumber < $1.beatSceneNumber }
            let lines = scenes.map { scene in
                "  • \(scene.title): \(scene.summary.trimmingCharacters(in: .whitespacesAndNewlines))"
            }.joined(separator: "\n")
            return "\(beat.title)\n\(lines.isEmpty ? "(no scenes)" : lines)"
        case .scene(let scene, let beatTitle):
            return "\(beatTitle) — \(scene.title)\n\(scene.summary)"
        }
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
}
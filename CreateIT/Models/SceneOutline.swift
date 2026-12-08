import Foundation

struct SceneOutlineScene: Identifiable, Codable, Equatable {
    var id: UUID
    var act: Int
    var beatKey: String?
    var beatSceneNumber: Int
    var title: String
    var summary: String

    // Rich scene card fields
    var storyBeat: String?
    var povCharacter: String?
    var locationTime: String?
    var action: String?
    var conflict: String?
    var emotionalChangeStart: String?
    var emotionalChangeEnd: String?
    var outcome: String?

    /// Full script pages written in the in-app Final Draft editor.
    /// Separate from `summary` (the outline blurb) — this is the actual screenplay text.
    var scriptText: String?

    init(
        id: UUID = UUID(),
        act: Int,
        beatKey: String? = nil,
        beatSceneNumber: Int = 1,
        title: String,
        summary: String,
        storyBeat: String? = nil,
        povCharacter: String? = nil,
        locationTime: String? = nil,
        action: String? = nil,
        conflict: String? = nil,
        emotionalChangeStart: String? = nil,
        emotionalChangeEnd: String? = nil,
        outcome: String? = nil,
        scriptText: String? = nil
    ) {
        self.id = id
        self.act = act
        self.beatKey = beatKey
        self.beatSceneNumber = beatSceneNumber
        self.title = title
        self.summary = summary
        self.storyBeat = storyBeat
        self.povCharacter = povCharacter
        self.locationTime = locationTime
        self.action = action
        self.conflict = conflict
        self.emotionalChangeStart = emotionalChangeStart
        self.emotionalChangeEnd = emotionalChangeEnd
        self.outcome = outcome
        self.scriptText = scriptText
    }

    enum CodingKeys: String, CodingKey {
        case id, act, beatKey, beatSceneNumber, title, summary
        case storyBeat, povCharacter, locationTime, action, conflict
        case emotionalChangeStart, emotionalChangeEnd, outcome
        case scriptText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        act = try container.decode(Int.self, forKey: .act)
        beatKey = try container.decodeIfPresent(String.self, forKey: .beatKey)
        beatSceneNumber = try container.decodeIfPresent(Int.self, forKey: .beatSceneNumber) ?? 1
        title = try container.decode(String.self, forKey: .title)
        summary = try container.decode(String.self, forKey: .summary)
        storyBeat = try container.decodeIfPresent(String.self, forKey: .storyBeat)
        povCharacter = try container.decodeIfPresent(String.self, forKey: .povCharacter)
        locationTime = try container.decodeIfPresent(String.self, forKey: .locationTime)
        action = try container.decodeIfPresent(String.self, forKey: .action)
        conflict = try container.decodeIfPresent(String.self, forKey: .conflict)
        emotionalChangeStart = try container.decodeIfPresent(String.self, forKey: .emotionalChangeStart)
        emotionalChangeEnd = try container.decodeIfPresent(String.self, forKey: .emotionalChangeEnd)
        outcome = try container.decodeIfPresent(String.self, forKey: .outcome)
        scriptText = try container.decodeIfPresent(String.self, forKey: .scriptText)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(act, forKey: .act)
        try container.encodeIfPresent(beatKey, forKey: .beatKey)
        try container.encode(beatSceneNumber, forKey: .beatSceneNumber)
        try container.encode(title, forKey: .title)
        try container.encode(summary, forKey: .summary)
        try container.encodeIfPresent(storyBeat, forKey: .storyBeat)
        try container.encodeIfPresent(povCharacter, forKey: .povCharacter)
        try container.encodeIfPresent(locationTime, forKey: .locationTime)
        try container.encodeIfPresent(action, forKey: .action)
        try container.encodeIfPresent(conflict, forKey: .conflict)
        try container.encodeIfPresent(emotionalChangeStart, forKey: .emotionalChangeStart)
        try container.encodeIfPresent(emotionalChangeEnd, forKey: .emotionalChangeEnd)
        try container.encodeIfPresent(outcome, forKey: .outcome)
        try container.encodeIfPresent(scriptText, forKey: .scriptText)
    }

    /// True when any of the rich card fields contain user text.
    var hasRichDetails: Bool {
        [storyBeat, povCharacter, locationTime, action, conflict,
         emotionalChangeStart, emotionalChangeEnd, outcome]
            .contains { !($0?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
    }

    /// A compact one-line rendering of the emotional arc, e.g. "afraid → defiant".
    var emotionalArcLine: String? {
        let start = emotionalChangeStart?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let end = emotionalChangeEnd?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if start.isEmpty && end.isEmpty { return nil }
        if start.isEmpty { return "→ \(end)" }
        if end.isEmpty { return "\(start) → ?" }
        return "\(start) → \(end)"
    }
}

import Foundation

/// The canonical Save the Cat framework extracted from the native
/// `SaveTheCatNative.fdxt` template (Blake Snyder's official Final Draft
/// template). This is the authoritative reference for Save the Cat beats,
/// page goals, colors, board positions, and connections.
///
/// Source of truth: CreateIT/Resources/SaveTheCatNative.fdxt
/// - 15 primary beats with native PageGoal values (SubordinateTo elements)
/// - 14 PeerLink connections between beats
/// - Native Beat Board positions (Left/Top/Width/Height per card)
/// - Act organization cards (Act 1 Thesis, Act 2 Antithesis, Act 3 Synthesis)
/// - 110-page screenplay target
enum SaveTheCatFramework {

    // MARK: - Beat definition

    /// A single Save the Cat beat with its native Final Draft metadata.
    struct Beat {
        let title: String
        /// Native 12-digit hex color from the template.
        let color: String
        /// Native PageGoal values (SubordinateTo element attributes).
        let pageGoalNumber: String
        let pageGoalLength: String
        let pageGoalLevel: String
        /// Framework description (instructional text from Blake Snyder).
        let description: String
        /// Native Beat Board position.
        let left: Int
        let top: Int
        let width: Int
        let height: Int
    }

    /// A native PeerLink connection between two beats.
    struct Connection {
        let from: String
        let to: String
        let color: String
        let endCap: String
        /// Native geometry for the connection's board Item.
        let left: Int
        let top: Int
        let width: Int
        let height: Int
    }

    // MARK: - The 15 primary beats (chronological order)

    /// All values extracted verbatim from SaveTheCatNative.fdxt.
    static let beats: [Beat] = [
        Beat(title: "Opening Image",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "0.000", pageGoalLength: "1.000", pageGoalLevel: "Outline 2",
             description: "The scene in the movie that sets up the tone, type, and initial salvo of a film, a \"before\" snapshot — and the opposite of the Final Image.",
             left: 700, top: 240, width: 320, height: 100),
        Beat(title: "Theme Stated",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "4.000", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "Usually found in the first ten pages, the theme stated is often placed in the mouth of a secondary character — but the hero never has a clue what it means… yet.",
             left: 700, top: 400, width: 320, height: 100),
        Beat(title: "Setup",
             color: "#EFEFA4A46262",
             pageGoalNumber: "0.000", pageGoalLength: "9.000", pageGoalLevel: "Outline 1",
             description: "Brushstrokes of the hero's world, introducing the supporting characters, setting up the six things that need fixing, and planting the seed of the theme.",
             left: 240, top: 320, width: 360, height: 100),
        Beat(title: "Catalyst",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "11.000", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "The telegram, the knock at the door, the act of catching a significant other — an event in the hero's life that is anything but ordinary, and that makes the old world impossible to return to.",
             left: 240, top: 500, width: 320, height: 100),
        Beat(title: "Debate",
             color: "#EFEFA4A46262",
             pageGoalNumber: "11.000", pageGoalLength: "13.000", pageGoalLevel: "Outline 1",
             description: "The hero hesitates, wavers, and tries to figure out what to do next. This is the last chance to back out — the hero's refusal of the call.",
             left: 240, top: 680, width: 360, height: 100),
        Beat(title: "Break into Two",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "24.000", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "The hero makes a proactive choice and steps into an upside-down version of their everyday world. The adventure begins — and the old world is left behind.",
             left: 240, top: 860, width: 320, height: 100),
        Beat(title: "B Story",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "29.000", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "A love story or mentor relationship that carries the theme of the script. The B Story is where the hero learns what they need, not just what they want.",
             left: 700, top: 1040, width: 320, height: 100),
        Beat(title: "Fun and Games",
             color: "#EFEFA4A46262",
             pageGoalNumber: "29.000", pageGoalLength: "25.000", pageGoalLevel: "Outline 1",
             description: "The 'promise of the premise' — the top of the poster, the trailer moments. The hero explores the new world, upside-down and full of promise.",
             left: 240, top: 1040, width: 360, height: 100),
        Beat(title: "Midpoint",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "54.000", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "A false victory or a false defeat at the dead center of the story. Stakes are raised, and the hero's goal shifts from passive to active.",
             left: 240, top: 1220, width: 320, height: 100),
        Beat(title: "Bad Guys Close In",
             color: "#EFEFA4A46262",
             pageGoalNumber: "54.000", pageGoalLength: "20.000", pageGoalLevel: "Outline 1",
             description: "External enemies close in while internal enemies — doubt, dissenion, and the hero's own flaws — tear the team apart. Everything that was working starts to break.",
             left: 240, top: 1400, width: 360, height: 100),
        Beat(title: "All Is Lost",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "74.000", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "The opposite of the Midpoint — a false defeat where the hero loses everything, often accompanied by the 'whiff of death' (something or someone dies).",
             left: 240, top: 1580, width: 340, height: 100),
        Beat(title: "Dark Night of the Soul",
             color: "#EFEFA4A46262",
             pageGoalNumber: "74.000", pageGoalLength: "10.000", pageGoalLevel: "Outline 1",
             description: "The hero wallows in the darkness, mourning the loss. But from this deepest point, the hero begins to find the answer — the synthesis of A and B stories.",
             left: 240, top: 1760, width: 380, height: 100),
        Beat(title: "Break into Three",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "84.000", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "The hero finds the solution, synthesizing the lesson of the B Story with the goal of the A Story, and finds the courage to act.",
             left: 240, top: 1940, width: 340, height: 100),
        Beat(title: "Finale",
             color: "#EFEFA4A46262",
             pageGoalNumber: "84.000", pageGoalLength: "25.000", pageGoalLevel: "Outline 1",
             description: "The hero executes the new plan, storms the castle, and defeats the enemy — proving the lesson has been learned and the world is changed.",
             left: 240, top: 2120, width: 380, height: 100),
        Beat(title: "Final Image",
             color: "#FFFFFFFFFFFF",
             pageGoalNumber: "108.500", pageGoalLength: "0.500", pageGoalLevel: "Outline 2",
             description: "The opposite of the Opening Image, proving a change has occurred. A 'after' snapshot that shows how far the hero has come.",
             left: 720, top: 2140, width: 320, height: 100),
    ]

    // MARK: - The 14 native connections

    /// PeerLink connections extracted verbatim from the template.
    static let connections: [Connection] = [
        Connection(from: "Setup", to: "Catalyst", color: "#EFEFA4A46262", endCap: "Arrow", left: 395, top: 410, width: 30, height: 100),
        Connection(from: "Catalyst", to: "Debate", color: "#EFEFA4A46262", endCap: "Arrow", left: 395, top: 590, width: 30, height: 100),
        Connection(from: "Debate", to: "Break into Two", color: "#EFEFA4A46262", endCap: "Arrow", left: 395, top: 770, width: 30, height: 100),
        Connection(from: "Break into Two", to: "Fun and Games", color: "#EFEFA4A46262", endCap: "Arrow", left: 395, top: 950, width: 30, height: 100),
        Connection(from: "B Story", to: "Fun and Games", color: "#EFEFA4A46262", endCap: "None", left: 590, top: 1080, width: 120, height: 20),
        Connection(from: "Fun and Games", to: "Midpoint", color: "#EFEFA4A46262", endCap: "Arrow", left: 395, top: 1130, width: 30, height: 100),
        Connection(from: "Midpoint", to: "Bad Guys Close In", color: "#EFEFA4A46262", endCap: "Arrow", left: 395, top: 1310, width: 30, height: 100),
        Connection(from: "Bad Guys Close In", to: "All Is Lost", color: "#EFEFA4A46262", endCap: "Arrow", left: 402, top: 1490, width: 26, height: 100),
        Connection(from: "All Is Lost", to: "Dark Night of the Soul", color: "#EFEFA4A46262", endCap: "Arrow", left: 405, top: 1670, width: 30, height: 100),
        Connection(from: "Dark Night of the Soul", to: "Break into Three", color: "#EFEFA4A46262", endCap: "Arrow", left: 405, top: 1850, width: 30, height: 100),
        Connection(from: "Break into Three", to: "Finale", color: "#EFEFA4A46262", endCap: "Arrow", left: 405, top: 2030, width: 30, height: 100),
        Connection(from: "Final Image", to: "Finale", color: "#EFEFA4A46262", endCap: "None", left: 610, top: 2168, width: 120, height: 25),
        Connection(from: "Setup", to: "Opening Image", color: "#EFEFA4A46262", endCap: "None", left: 590, top: 309, width: 120, height: 39),
        Connection(from: "Setup", to: "Theme Stated", color: "#EFEFA4A46262", endCap: "None", left: 590, top: 392, width: 120, height: 39),
    ]

    // MARK: - Act organization cards (not primary beats)

    /// Act organization cards from the template — kept separate from primary beats.
    static let actCards: [(title: String, color: String, description: String)] = [
        ("Act 1 (Thesis)", "#EFEFA4A46262", "World before the story."),
        ("Act 2 (Antithesis)", "#EFEFA4A46262", "The upside-down world."),
        ("Act 3 (Synthesis)", "#EFEFA4A46262", "Life in the new world."),
    ]

    /// The instructional card title from the template.
    static let instructionalCardTitle = "ABOUT BLAKE SNYDER'S BEATS"

    /// Native screenplay target length from the template.
    static let targetScriptLength = 110

    // MARK: - Lookup

    /// Finds a framework beat by title (trimmed, case-insensitive).
    static func beat(named title: String) -> Beat? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return beats.first { $0.title.lowercased() == trimmed }
    }
}
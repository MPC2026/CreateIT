import Foundation

/// Exports a CreateIT project into a native Final Draft 13 document by
/// CLONING the bundled native template (SaveTheCatNative.fdxt — Blake Snyder's
/// official Save the Cat template) and modifying it with a real XML parser.
///
/// The native template provides:
/// - 15 primary Save the Cat beats with native PageGoal (SubordinateTo) values
/// - 14 PeerLink connections between beats
/// - Native Beat Board positions and dimensions per card
/// - Story Map board with Item references to each beat
/// - 110-page screenplay target
///
/// What gets replaced on export:
/// - Content: the template's 252 instructional paragraphs are removed and
///   replaced with the user's screenplay + outline (Outline 1 / Outline Body)
/// - ListItems: beat cards rebuilt from the user's project beats, cloning the
///   native card structure (SubordinateTo PageGoal + Arial Content paragraph)
/// - DisplayBoards: Beat canvas Items repositioned (native positions preserved
///   for Save the Cat beats; grid layout for other frameworks)
/// - Story Map: Item references rebuilt to match exported beat UUIDs
/// - TargetScriptLength: from the project runtime
/// - TitlePage: project title
@MainActor
enum FDTemplateExporter {

    enum ExportError: LocalizedError {
        case templateNotFound
        case parseFailed(String)

        var errorDescription: String? {
            switch self {
            case .templateNotFound:
                return "The bundled Final Draft template could not be found."
            case .parseFailed(let reason):
                return "Could not process the Final Draft template: \(reason)"
            }
        }
    }

    /// Options controlling what goes into the exported document.
    struct Options {
        /// Include the screenplay (script pages) in Content.
        var includeScreenplay = true
        /// Include the Beat Board cards + canvas.
        var includeBeatBoard = true
        /// Include Outline 1 + Summary beat outline paragraphs in Content.
        var includeOutline = true
        /// Include beat description text on cards (otherwise framework purpose).
        var includeBeatDescriptions = true
        /// Include page targets in beat titles, e.g. "Midpoint (p. 55)".
        var includePageTargets = true
        /// Number of Beat Board columns.
        var boardColumns = 3
        /// Card geometry.
        var cardWidth = 240
        var cardHeight = 140
        var gapX = 40
        var gapY = 20
        var marginX = 20
        var marginY = 20

        /// Which beat framework the export follows.
        enum Framework {
            /// Export using the native Save the Cat template: beats match the
            /// 15 STC beats with native page goals, positions, and connections.
            case saveTheCat
            /// Export the user's OWN beats and scenes exactly as organized in
            /// the app — no Save the Cat matching, no template page goals.
            case custom
        }

        /// Framework selection. Default: Save the Cat (native template behavior).
        var framework: Framework = .saveTheCat
    }

    // MARK: - Act colors (12-digit hex, matching Final Draft's palette)

    private static func actColor(for act: Int) -> String {
        switch act {
        case 1: return "#8F8FC3C36A6A"   // Act I green
        case 2: return "#E5E5CBCB6C6C"   // Act II-A purple
        case 3: return "#EBEB62627B7B"   // Act II-B red
        default: return "#6363A7A7EFEF"  // Act III blue
        }
    }

    // MARK: - Main export

    static func export(wizard: WizardState, options: Options = Options()) throws -> Data {
        // Prefer the authoritative native Save the Cat template (Version 5,
        // Blake Snyder's official file); fall back to the older generated one.
        guard let templateURL = Bundle.main.url(forResource: "SaveTheCatNative", withExtension: "fdxt")
                ?? Bundle.main.url(forResource: "Save_The_Cat", withExtension: "fdxt")
                ?? Bundle.main.url(forResource: "Save_The_Cat", withExtension: "fdx") else {
            throw ExportError.templateNotFound
        }

        let templateData: Data
        do {
            templateData = try Data(contentsOf: templateURL)
        } catch {
            throw ExportError.parseFailed(error.localizedDescription)
        }

        let document: XMLDocument
        do {
            document = try XMLDocument(data: templateData,
                                       options: [.nodePreserveWhitespace, .nodePreserveCDATA])
        } catch {
            throw ExportError.parseFailed(error.localizedDescription)
        }

        guard let root = document.rootElement() else {
            throw ExportError.parseFailed("Template has no root element.")
        }

        // Detect the template's XML version for version-aware handling.
        let templateVersion = root.attribute(forName: "Version")?.stringValue ?? "5"

        // 1. Replace Content with screenplay + outline (removes all 252
        //    instructional template paragraphs).
        try replaceContent(root: root, wizard: wizard, options: options)

        // 2. Replace ListItems beat cards + PeerLinks with the user's beats.
        var beatIdMap: [String: String] = [:]  // framework title -> new UUID
        if options.includeBeatBoard {
            beatIdMap = try replaceListItems(root: root, wizard: wizard, options: options)
        }

        // 3. Replace Beat canvas items + Story Map references.
        if options.includeBeatBoard {
            try replaceBeatBoardItems(root: root, wizard: wizard, options: options, beatIdMap: beatIdMap)
        }

        // 4. Target script length from runtime.
        if let runtime = wizard.runtime,
           let lengthElement = childElement(named: "TargetScriptLength", in: root) {
            lengthElement.stringValue = String(runtime.rawValue)
        }

        // 5. Title page: replace template placeholder text.
        if let titlePage = childElement(named: "TitlePage", in: root) {
            updateTitlePage(titlePage: titlePage, wizard: wizard)
        }

        // 6. DocumentRef timestamp (Version 6 templates only).
        if templateVersion != "5",
           let docRef = childElement(named: "DocumentRef", in: root) {
            addAttr(docRef, "DateTime", Self.timestampString())
        }

        let output = document.xmlData(options: [.nodePrettyPrint])
        return output
    }

    private static func timestampString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        return formatter.string(from: Date())
    }

    // MARK: - Content (screenplay + outline)

    private static func replaceContent(root: XMLElement, wizard: WizardState, options: Options) throws {
        guard let content = childElement(named: "Content", in: root) else {
            throw ExportError.parseFailed("Template has no Content element.")
        }

        // Remove ALL existing template paragraphs — including any template
        // script text — so the exported script side contains ONLY the app's
        // scene text, never a mix of template + app content.
        while let child = content.children?.first {
            content.removeChild(at: 0)
        }

        // Beat-sheet-only export: outline paragraphs only, no script.
        if !options.includeScreenplay {
            if options.includeOutline {
                for beat in wizard.beats {
                    appendOutlineParagraphs(for: beat, wizard: wizard, options: options, to: content)
                }
            }
            return
        }

        // Full export: outline + script interleaved by beat.
        var scenesByBeat: [String: [SceneOutlineScene]] = [:]
        for scene in wizard.orderedScenes {
            guard let beatKey = scene.beatKey else { continue }
            scenesByBeat[beatKey, default: []].append(scene)
        }

        for beat in wizard.beats {
            // The beat's outline text (written entry or framework purpose).
            // Scenes seeded from this beat carry the SAME text as their
            // summary — we pass it down so scene paragraphs can skip the
            // duplicated summary and only show genuinely new content.
            let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let beatOutlineText = written.isEmpty ? beat.purpose : written

            if options.includeOutline {
                appendOutlineParagraphs(for: beat, wizard: wizard, options: options, to: content)
            }

            // Screenplay scenes for this beat — deduplicated:
            // - Scenes whose summary/script text merely repeats the beat's
            //   outline text (or another already-exported scene) are skipped.
            // - Each unique scene is exported exactly once, in order.
            if let scenes = scenesByBeat[beat.key] {
                var seenTexts: Set<String> = [normalizeForDedup(beatOutlineText)]
                for scene in scenes {
                    appendSceneParagraphs(for: scene,
                                          seenTexts: &seenTexts,
                                          to: content)
                }
            }
        }
    }

    /// Normalizes text for duplicate detection: lowercase, collapse whitespace.
    private static func normalizeForDedup(_ text: String) -> String {
        text.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Appends the native outline paragraphs for one beat.
    ///
    /// The native Save the Cat template (Version 5) uses:
    /// - `Outline 1` for beat headings (plain Text child)
    /// - `Outline Body` for beat descriptions (with indent attributes)
    ///
    /// The user's written beat text takes priority; the framework description
    /// is only used as a fallback when the user hasn't written anything.
    private static func appendOutlineParagraphs(for beat: BeatTemplate,
                                                wizard: WizardState,
                                                options: Options,
                                                to content: XMLElement) {
        let title = beatTitleWithTarget(beat, wizard: wizard, options: options)
        content.addChild(makeParagraph(type: "Outline 1", text: title))

        let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let body = written.isEmpty ? beat.purpose : written

        // Outline Body with the native template's indent attributes.
        let bodyParagraph = XMLElement(name: "Paragraph")
        addAttr(bodyParagraph, "Alignment", "Left")
        addAttr(bodyParagraph, "FirstIndent", "0.00")
        addAttr(bodyParagraph, "Leading", "Regular")
        addAttr(bodyParagraph, "LeftIndent", "1.38")
        addAttr(bodyParagraph, "RightIndent", "7.50")
        addAttr(bodyParagraph, "SpaceBefore", "0")
        addAttr(bodyParagraph, "Spacing", "1")
        addAttr(bodyParagraph, "StartsNewPage", "No")
        addAttr(bodyParagraph, "Type", "Outline Body")
        let textEl = XMLElement(name: "Text")
        addAttr(textEl, "Color", "#000000000000")
        textEl.stringValue = body
        bodyParagraph.addChild(textEl)
        content.addChild(bodyParagraph)
    }

    /// Appends native screenplay paragraphs for one scene.
    ///
    /// Priority order — the script side shows the USER'S actual content, never
    /// template or duplicated text:
    /// 1. If the scene has script editor text (written in the app), use it as
    ///    the scene's pages (with a Scene Heading from the scene title).
    /// 2. Otherwise fall back to the scene summary as Action text.
    ///
    /// Deduplication: `seenTexts` tracks the beat outline text plus every
    /// scene text already exported for this beat. A scene whose summary (or
    /// script text) merely repeats something already exported is skipped
    /// entirely — no heading, no body — so seeded scenes that copy the beat
    /// text never appear twice.
    ///
    /// Structured card fields (POV, location, conflict, etc.) are only included
    /// when the scene has NO script text, so written pages stay clean.
    private static func appendSceneParagraphs(for scene: SceneOutlineScene,
                                              seenTexts: inout Set<String>,
                                              to content: XMLElement) {
        let script = scene.scriptText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)

        // Determine the scene's primary text (script pages win over summary).
        let primaryText = script.isEmpty ? summary : script
        let normalized = normalizeForDedup(primaryText)

        // Skip scenes that repeat the beat outline or an earlier scene.
        if !normalized.isEmpty && seenTexts.contains(normalized) {
            return
        }
        if !normalized.isEmpty {
            seenTexts.insert(normalized)
        }

        // Scene heading from the user's scene title (skip generic placeholders
        // like "Scene 1" / "New Scene" which add no information).
        let heading = scene.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let isGenericHeading = heading.isEmpty
            || heading.caseInsensitiveCompare("New Scene") == .orderedSame
            || heading.range(of: "^Scene \\d+$", options: .regularExpression) != nil
        if !isGenericHeading {
            content.addChild(makeParagraph(type: "Scene Heading", text: heading))
        }

        if !script.isEmpty {
            // The user wrote real script pages — use them verbatim.
            for raw in script.components(separatedBy: "\n") {
                let line = raw.trimmingCharacters(in: .whitespaces)
                guard !line.isEmpty else { continue }
                let type = guessParagraphType(for: line)
                content.addChild(makeParagraph(type: type, text: line))
            }
            return
        }

        // No script text: the scene summary becomes Action text.
        if !summary.isEmpty {
            content.addChild(makeParagraph(type: "Action", text: summary))
        }

        // Structured scene card fields as readable Parenthetical text.
        func detail(_ value: String?) -> String {
            value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        let pov = detail(scene.povCharacter)
        if !pov.isEmpty {
            content.addChild(makeParagraph(type: "Parenthetical", text: "POV: \(pov)"))
        }
        let loc = detail(scene.locationTime)
        if !loc.isEmpty {
            content.addChild(makeParagraph(type: "Parenthetical", text: "Location/Time: \(loc)"))
        }
        let conflict = detail(scene.conflict)
        if !conflict.isEmpty {
            content.addChild(makeParagraph(type: "Parenthetical", text: "Conflict: \(conflict)"))
        }
        if let arc = scene.emotionalArcLine {
            content.addChild(makeParagraph(type: "Parenthetical", text: "Emotional change: \(arc)"))
        }
        let outcome = detail(scene.outcome)
        if !outcome.isEmpty {
            content.addChild(makeParagraph(type: "Parenthetical", text: "Outcome: \(outcome)"))
        }
    }

    /// Best-effort element type detection for freeform script text lines.
    private static func guessParagraphType(for line: String) -> String {
        let upper = line.uppercased()
        if upper.hasPrefix("INT.") || upper.hasPrefix("EXT.") || upper.hasPrefix("I/E") {
            return "Scene Heading"
        }
        if upper.hasSuffix("CUT TO:") || upper.hasSuffix("FADE OUT.") || upper.hasSuffix("FADE IN:")
            || upper.hasSuffix("DISSOLVE TO:") || upper.hasSuffix("SMASH CUT TO:") {
            return "Transition"
        }
        if line.hasPrefix("(") && line.hasSuffix(")") {
            return "Parenthetical"
        }
        // Short all-caps line with no punctuation is likely a character cue.
        if line.count <= 30, line == line.uppercased(),
           line.allSatisfy({ $0.isLetter || $0.isWhitespace || $0 == "'" || $0 == "-" || $0 == "." }) {
            return "Character"
        }
        return "Action"
    }

    // MARK: - ListItems (beat cards + PeerLinks)

    /// Rebuilds the ListItems element with the user's beats.
    ///
    /// Returns a map of framework beat title (trimmed) → new card UUID so the
    /// Beat Board and Story Map can reference the correct cards.
    ///
    /// Native structure cloned from SaveTheCatNative.fdxt (Version 5):
    /// - ListItem Type="Beat" with Color, Id, Title
    /// - SubordinateTo Type="PageGoal" with native Number/Length/Level values
    ///   (preserved exactly for Save the Cat beats; computed for others)
    /// - Content > Paragraph (Arial 12pt, no id attribute in V5) > Text
    /// - PeerLink connections between beats, with matching board Items
    @discardableResult
    private static func replaceListItems(root: XMLElement,
                                         wizard: WizardState,
                                         options: Options) throws -> [String: String] {
        guard let listItems = childElement(named: "ListItems", in: root) else {
            throw ExportError.parseFailed("Template has no ListItems element.")
        }

        // Remove existing beat cards and PeerLinks (nothing stale remains).
        while let _ = listItems.children?.first {
            listItems.removeChild(at: 0)
        }

        var beatIdMap: [String: String] = [:]

        for beat in wizard.beats {
            let cardId = UUID().uuidString.lowercased()
            let trimmedTitle = beat.title.trimmingCharacters(in: .whitespacesAndNewlines)
            beatIdMap[trimmedTitle.lowercased()] = cardId

            // Save the Cat framework matching only applies in .saveTheCat mode.
            // In .custom mode the user's beats export exactly as organized.
            let frameworkBeat: SaveTheCatFramework.Beat?
            if options.framework == .saveTheCat {
                frameworkBeat = SaveTheCatFramework.beat(named: trimmedTitle)
            } else {
                frameworkBeat = nil
            }
            let color = frameworkBeat?.color ?? actColor(for: beat.act)
            let title = beatTitleWithTarget(beat, wizard: wizard, options: options)
            let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let body = written.isEmpty ? beat.purpose : written

            let item = XMLElement(name: "ListItem")
            addAttr(item, "Color", color)
            addAttr(item, "Id", cardId)
            addAttr(item, "Title", title)
            addAttr(item, "Type", "Beat")

            // Native Story Map page goal (SubordinateTo) — preserved exactly
            // from the template for Save the Cat beats. Custom framework beats
            // get no page goal (the user organizes their own structure).
            if let fw = frameworkBeat {
                let pageGoal = XMLElement(name: "SubordinateTo")
                addAttr(pageGoal, "Length", fw.pageGoalLength)
                addAttr(pageGoal, "Level", fw.pageGoalLevel)
                addAttr(pageGoal, "Number", fw.pageGoalNumber)
                addAttr(pageGoal, "Order", "0")
                addAttr(pageGoal, "Type", "PageGoal")
                item.addChild(pageGoal)
            }

            // Card body — native V5 structure (no paragraph id attribute).
            let contentEl = XMLElement(name: "Content")
            let paragraph = XMLElement(name: "Paragraph")
            addAttr(paragraph, "Alignment", "Left")
            addAttr(paragraph, "FirstIndent", "0.00")
            addAttr(paragraph, "Leading", "Regular")
            addAttr(paragraph, "LeftIndent", "0.00")
            addAttr(paragraph, "RightIndent", "4.12")
            addAttr(paragraph, "SpaceBefore", "0")
            addAttr(paragraph, "Spacing", "1")
            addAttr(paragraph, "StartsNewPage", "No")

            let text = XMLElement(name: "Text")
            addAttr(text, "AdornmentStyle", "0")
            addAttr(text, "Background", "#FFFFFFFFFFFF")
            addAttr(text, "Color", "#000000000000")
            addAttr(text, "Font", "Arial")
            addAttr(text, "RevisionID", "0")
            addAttr(text, "Size", "12")
            addAttr(text, "Style", "")
            text.stringValue = body
            paragraph.addChild(text)
            contentEl.addChild(paragraph)
            item.addChild(contentEl)
            listItems.addChild(item)
        }

        // Native PeerLink connections between Save the Cat beats.
        // Only emitted in .saveTheCat mode, and only when both endpoints exist
        // in the exported beat set.
        if options.framework == .saveTheCat {
            let exportedTitles = Set(wizard.beats.map {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            })
            for connection in SaveTheCatFramework.connections {
                guard exportedTitles.contains(connection.from.lowercased()),
                      exportedTitles.contains(connection.to.lowercased()),
                      let startId = beatIdMap[connection.from.lowercased()],
                      let endId = beatIdMap[connection.to.lowercased()] else { continue }

                let linkId = UUID().uuidString.lowercased()
                let link = XMLElement(name: "ListItem")
                addAttr(link, "Color", connection.color)
                addAttr(link, "EndCap", connection.endCap)
                addAttr(link, "EndPoint", endId)
                addAttr(link, "FrontCap", "None")
                addAttr(link, "Id", linkId)
                addAttr(link, "StartPoint", startId)
                addAttr(link, "Type", "PeerLink")
                listItems.addChild(link)
            }
        }

        return beatIdMap
    }

    // MARK: - DisplayBoards (beat canvas + Story Map)

    /// Rebuilds the Beat Board canvas Items and Story Map references.
    ///
    /// - Save the Cat beats keep their NATIVE positions/dimensions from the
    ///   template (preserved via SaveTheCatFramework).
    /// - Other frameworks get automatic grid placement.
    /// - PeerLink connections get their native geometry Items.
    /// - The Story Map board gets one Item per exported beat (matching UUIDs).
    private static func replaceBeatBoardItems(root: XMLElement,
                                              wizard: WizardState,
                                              options: Options,
                                              beatIdMap: [String: String]) throws {
        guard let boards = childElement(named: "DisplayBoards", in: root) else {
            throw ExportError.parseFailed("Template has no DisplayBoards element.")
        }

        guard let beatBoard = boards.elements(forName: "DisplayBoard").first(where: {
            $0.attribute(forName: "Type")?.stringValue == "Beat"
        }) else {
            throw ExportError.parseFailed("Template has no Beat DisplayBoard.")
        }

        // Remove existing Items.
        while let _ = beatBoard.children?.first {
            beatBoard.removeChild(at: 0)
        }

        // Beat cards: native positions for Save the Cat beats (saveTheCat mode
        // only), grid placement otherwise (custom mode = user's own beats).
        let columns = max(1, options.boardColumns)
        var gridIndex = 0

        for beat in wizard.beats {
            let trimmedTitle = beat.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let cardId = beatIdMap[trimmedTitle.lowercased()] else { continue }

            let item = XMLElement(name: "Item")
            addAttr(item, "Id", cardId)

            let frameworkBeat: SaveTheCatFramework.Beat?
            if options.framework == .saveTheCat {
                frameworkBeat = SaveTheCatFramework.beat(named: trimmedTitle)
            } else {
                frameworkBeat = nil
            }

            if let fw = frameworkBeat {
                // Preserve the native template position and dimensions.
                addAttr(item, "Left", String(fw.left))
                addAttr(item, "Top", String(fw.top))
                addAttr(item, "Width", String(fw.width))
                addAttr(item, "Height", String(fw.height))
            } else {
                // Automatic grid placement for custom frameworks.
                let column = gridIndex % columns
                let row = gridIndex / columns
                let left = options.marginX + column * (options.cardWidth + options.gapX)
                let top = options.marginY + row * (options.cardHeight + options.gapY)
                addAttr(item, "Left", String(left))
                addAttr(item, "Top", String(top))
                addAttr(item, "Width", String(options.cardWidth))
                addAttr(item, "Height", String(options.cardHeight))
                gridIndex += 1
            }

            beatBoard.addChild(item)
        }

        // PeerLink connection geometry Items (native positions, saveTheCat only).
        if options.framework == .saveTheCat {
            let exportedTitles = Set(wizard.beats.map {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            })
            for connection in SaveTheCatFramework.connections {
                guard exportedTitles.contains(connection.from.lowercased()),
                      exportedTitles.contains(connection.to.lowercased()) else { continue }

                let item = XMLElement(name: "Item")
                addAttr(item, "Height", String(connection.height))
                addAttr(item, "Id", UUID().uuidString.lowercased())
                addAttr(item, "Left", String(connection.left))
                addAttr(item, "Top", String(connection.top))
                addAttr(item, "Width", String(connection.width))
                beatBoard.addChild(item)
            }
        }

        // Story Map: one Item per exported beat, referencing the new UUIDs.
        if let storyMap = boards.elements(forName: "DisplayBoard").first(where: {
            $0.attribute(forName: "Type")?.stringValue == "StoryMap"
        }) {
            while let _ = storyMap.children?.first {
                storyMap.removeChild(at: 0)
            }
            for (_, cardId) in beatIdMap {
                let item = XMLElement(name: "Item")
                addAttr(item, "Id", cardId)
                storyMap.addChild(item)
            }
        }
    }

    // MARK: - Title page

    private static func updateTitlePage(titlePage: XMLElement, wizard: WizardState) {
        let title = wizard.projectTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        // Replace the "Script Title" placeholder text.
        if let content = childElement(named: "Content", in: titlePage) {
            for paragraph in content.elements(forName: "Paragraph") {
                for text in paragraph.elements(forName: "Text") {
                    if text.stringValue?.contains("Script Title") == true {
                        text.stringValue = title
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private static func beatTitleWithTarget(_ beat: BeatTemplate, wizard: WizardState, options: Options) -> String {
        guard options.includePageTargets, let runtime = wizard.runtime else { return beat.title }
        return "\(beat.title) (\(beat.timing(for: runtime)))"
    }

    private static func makeParagraph(type: String, text: String, color: String? = nil) -> XMLElement {
        let paragraph = XMLElement(name: "Paragraph")
        addAttr(paragraph, "Type", type)
        if let color {
            addAttr(paragraph, "Color", color)
        }
        addAttr(paragraph, "id", UUID().uuidString.lowercased())
        let textEl = XMLElement(name: "Text")
        textEl.stringValue = text
        paragraph.addChild(textEl)
        return paragraph
    }

    /// Adds an attribute to an XML element (Swift's XMLNode.attribute returns Any,
    /// so we cast once here instead of at every call site).
    private static func addAttr(_ element: XMLElement, _ name: String, _ value: String) {
        if let attr = XMLNode.attribute(withName: name, stringValue: value) as? XMLNode {
            element.addAttribute(attr)
        }
    }

    private static func childElement(named name: String, in parent: XMLElement) -> XMLElement? {
        parent.elements(forName: name).first
    }
}
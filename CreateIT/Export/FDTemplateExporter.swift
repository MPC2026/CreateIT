import Foundation

/// Exports a CreateIT project into a native Final Draft 13 document by
/// CLONING the bundled native template (Save_The_Cat.fdxt) and modifying it
/// with a real XML parser — preserving all native settings, ElementSettings,
/// macros, Story Map lanes, and undocumented elements.
///
/// What gets replaced:
/// - Content: screenplay paragraphs (Scene Heading / Action / Character /
///   Dialogue / Parenthetical / Transition) with Outline 1 + Summary beat
///   headings interleaved at each beat's scenes
/// - ListItems: one Type="Beat" card per project beat (title, body, color)
/// - DisplayBoards: Beat canvas Items positioned in a 3-column grid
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
        guard let templateURL = Bundle.main.url(forResource: "Save_The_Cat", withExtension: "fdxt")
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

        // 1. Replace Content with screenplay + outline.
        try replaceContent(root: root, wizard: wizard, options: options)

        // 2. Replace ListItems beat cards.
        if options.includeBeatBoard {
            try replaceListItems(root: root, wizard: wizard, options: options)
        }

        // 3. Replace Beat canvas items (keep StoryMap board untouched).
        if options.includeBeatBoard {
            try replaceBeatBoardItems(root: root, options: options)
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

        // 6. DocumentRef timestamp.
        if let docRef = childElement(named: "DocumentRef", in: root) {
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
                    let title = beatTitleWithTarget(beat, wizard: wizard, options: options)
                    content.addChild(makeParagraph(type: "Outline 1",
                                                   text: title,
                                                   color: actColor(for: beat.act)))

                    let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let body = written.isEmpty ? beat.purpose : written
                    content.addChild(makeParagraph(type: "Summary", text: body))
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
            // Outline heading for the beat (native Outline 1 element).
            if options.includeOutline {
                let title = beatTitleWithTarget(beat, wizard: wizard, options: options)
                content.addChild(makeParagraph(type: "Outline 1",
                                               text: title,
                                               color: actColor(for: beat.act)))

                let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let body = written.isEmpty ? beat.purpose : written
                content.addChild(makeParagraph(type: "Summary", text: body))
            }

            // Screenplay scenes for this beat.
            if let scenes = scenesByBeat[beat.key] {
                for scene in scenes {
                    appendSceneParagraphs(for: scene, to: content)
                }
            }
        }
    }

    /// Appends native screenplay paragraphs for one scene.
    ///
    /// Priority order — the script side shows the USER'S actual content, never
    /// template or duplicated text:
    /// 1. If the scene has script editor text (written in the app), use it as
    ///    the scene's pages (with a Scene Heading from the scene title).
    /// 2. Otherwise fall back to the scene summary as Action text.
    ///
    /// Structured card fields (POV, location, conflict, etc.) are only included
    /// when the scene has NO script text, so written pages stay clean.
    private static func appendSceneParagraphs(for scene: SceneOutlineScene, to content: XMLElement) {
        let script = scene.scriptText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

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

        // No script text: fall back to the scene summary as Action.
        let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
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

    // MARK: - ListItems (beat cards)

    private static func replaceListItems(root: XMLElement, wizard: WizardState, options: Options) throws {
        guard let listItems = childElement(named: "ListItems", in: root) else {
            throw ExportError.parseFailed("Template has no ListItems element.")
        }

        // Remove existing beat cards and PeerLinks (nothing stale remains).
        while let _ = listItems.children?.first {
            listItems.removeChild(at: 0)
        }

        for beat in wizard.beats {
            let cardId = UUID().uuidString.lowercased()
            let color = actColor(for: beat.act)
            let title = beatTitleWithTarget(beat, wizard: wizard, options: options)
            let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let body = written.isEmpty ? beat.purpose : written

            let item = XMLElement(name: "ListItem")
            addAttr(item, "Color", color)
            addAttr(item, "Id", cardId)
            addAttr(item, "Title", title)
            addAttr(item, "Type", "Beat")

            let contentEl = XMLElement(name: "Content")
            let paragraph = XMLElement(name: "Paragraph")
            addAttr(paragraph, "Alignment", "Left")
            addAttr(paragraph, "FirstIndent", "0.00")
            addAttr(paragraph, "Leading", "Regular")
            addAttr(paragraph, "LeftIndent", "0.00")
            addAttr(paragraph, "OutlineLevel", "1")
            addAttr(paragraph, "RightIndent", "3.01")
            addAttr(paragraph, "SpaceBefore", "0")
            addAttr(paragraph, "Spacing", "1")
            addAttr(paragraph, "StartsNewPage", "No")
            addAttr(paragraph, "id", UUID().uuidString.lowercased())

            let text = XMLElement(name: "Text")
            addAttr(text, "AdornmentStyle", "0")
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
    }

    // MARK: - DisplayBoards (beat canvas)

    private static func replaceBeatBoardItems(root: XMLElement, options: Options) throws {
        guard let boards = childElement(named: "DisplayBoards", in: root) else {
            throw ExportError.parseFailed("Template has no DisplayBoards element.")
        }

        // Find the Beat board (keep StoryMap board untouched).
        guard let beatBoard = boards.elements(forName: "DisplayBoard").first(where: {
            $0.attribute(forName: "Type")?.stringValue == "Beat"
        }) else {
            throw ExportError.parseFailed("Template has no Beat DisplayBoard.")
        }

        // Remove existing Items.
        while let _ = beatBoard.children?.first {
            beatBoard.removeChild(at: 0)
        }

        // Read back the card Ids from ListItems so canvas Items match exactly.
        guard let listItems = childElement(named: "ListItems", in: root) else {
            throw ExportError.parseFailed("Template has no ListItems element.")
        }
        let cardIds = listItems.elements(forName: "ListItem").compactMap {
            $0.attribute(forName: "Id")?.stringValue
        }

        let columns = max(1, options.boardColumns)
        for (index, cardId) in cardIds.enumerated() {
            let column = index % columns
            let row = index / columns
            let left = options.marginX + column * (options.cardWidth + options.gapX)
            let top = options.marginY + row * (options.cardHeight + options.gapY)

            let item = XMLElement(name: "Item")
            addAttr(item, "Height", String(options.cardHeight))
            addAttr(item, "Id", cardId)
            addAttr(item, "Left", String(left))
            addAttr(item, "Top", String(top))
            addAttr(item, "Width", String(options.cardWidth))
            beatBoard.addChild(item)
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
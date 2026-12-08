import Foundation

/// How each beat should appear in the exported Final Draft document.
public enum BeatElement: String, CaseIterable, Identifiable {
    /// Beats import as outline rows (Navigator / Beat Board friendly).
    case section = "Section Heading"
    /// Beats import as Beat Board cards with synopsis text.
    case card = "Synopsis"
    /// Beats import as scenes (each becomes a slug line on the page).
    case scene = "Scene Heading"

    public var id: String { rawValue }

    var label: String {
        switch self {
        case .section: return "Beat Board Sections"
        case .card:    return "Beat Board Cards"
        case .scene:   return "Scene Script Pages"
        }
    }
}

/// Exports a CreateIT project to Final Draft's `.fdx` (Final Draft XML) format.
///
/// Each act and beat becomes a heading paragraph. In beat-board mode, beats are
/// exported as `Scene Heading` paragraphs followed by `Synopsis` paragraphs so
/// Final Draft can treat them as cards with card text. The writer's text (plus
/// optional guidance and sample) becomes `Action` paragraphs in the other modes.
enum FDXExporter {

    @MainActor
    static func export(
        from wizard: WizardState,
        beatElement: BeatElement = .section,
        includeGuidance: Bool = true,
        includeSceneScript: Bool = false,
        beatsOnly: Bool = false
    ) -> String {
        var body = ""

        func paragraph(_ type: String, _ text: String, style: String? = nil) {
            let textTag: String
            if let style {
                textTag = "<Text Style=\"\(style)\">\(escape(text))</Text>"
            } else {
                textTag = "<Text>\(escape(text))</Text>"
            }
            body += """
                <Paragraph Type="\(type)">
                  \(textTag)
                </Paragraph>

            """
        }

        // Optional logline up top.
        if !wizard.logline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            paragraph("Action", "LOGLINE: \(wizard.logline)", style: "Italic")
        }

        var currentAct = Int.min
        for beat in wizard.beats {
            // Act divider as its own section heading.
            if beat.act != currentAct {
                currentAct = beat.act
                paragraph("Section Heading", beat.actLabel.uppercased())
            }

            // Beat heading with timing.
            let timing = wizard.runtime.map { " — \(beat.timing(for: $0))" } ?? ""
            let headingText = beatElement == .section
                ? beat.title
                : beat.title.uppercased()
            paragraph(beatElement == .card ? "Scene Heading" : beatElement.rawValue, "\(headingText)\(timing)")

            let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if beatElement == .card {
                let cardText = written.isEmpty ? beat.purpose : written
                paragraph("Synopsis", cardText)
            } else {
                if includeGuidance {
                    paragraph("Action", "GUIDANCE: \(beat.purpose)", style: "Italic")
                }

                if written.isEmpty {
                    paragraph("Action", "[\(beat.placeholder)]")
                } else {
                    paragraph("Action", written)
                }
            }
        }

        if beatsOnly {
            // Beat-sheet-only export: stop here, no scene script section.
        } else if includeSceneScript, !wizard.scenes.isEmpty {
            paragraph("Section Heading", "SCENE SCRIPT")

            var currentSceneAct = Int.min
            for scene in wizard.orderedScenes {
                guard let beatKey = scene.beatKey,
                      let beat = wizard.beats.first(where: { $0.key == beatKey }) else {
                    continue
                }

                if beat.act != currentSceneAct {
                    currentSceneAct = beat.act
                    paragraph("Section Heading", beat.actLabel.uppercased())
                }

                paragraph("Scene Heading", wizard.sceneDisplayHeading(for: scene.id))

                let summary = scene.summary.trimmingCharacters(in: .whitespacesAndNewlines)
                if !summary.isEmpty {
                    paragraph("Action", summary)
                }

                // Rich scene card details, when present.
                func trimmedDetail(_ value: String?) -> String? {
                    guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
                    return value
                }
                if let pov = trimmedDetail(scene.povCharacter) {
                    paragraph("Parenthetical", "POV: \(pov)")
                }
                if let loc = trimmedDetail(scene.locationTime) {
                    paragraph("Parenthetical", "Location/Time: \(loc)")
                }
                if let conflict = trimmedDetail(scene.conflict) {
                    paragraph("Parenthetical", "Conflict: \(conflict)")
                }
                if let arc = scene.emotionalArcLine {
                    paragraph("Parenthetical", "Emotional change: \(arc)")
                }
                if let outcome = trimmedDetail(scene.outcome) {
                    paragraph("Parenthetical", "Outcome: \(outcome)")
                }
            }
        }

        let title = wizard.projectTitle.isEmpty ? "Untitled" : wizard.projectTitle
        let credit = creditLine(for: wizard)

        // Beat-sheet-only export: mirror Final Draft's own beat-sheet template
        // (Save_The_Cat.fdxt) exactly — Outline 1 + Summary paragraphs in
        // Content, ListItems Type="Beat" cards, and a DisplayBoards canvas
        // laid out in a 3-column grid.
        if beatsOnly {
            let beatSheetContent = beatSheetContentParagraphs(for: wizard)
            let beatBoardXML = beatBoardSection(for: wizard)

            return """
            <?xml version="1.0" encoding="UTF-8" standalone="no"?>
            <FinalDraft DocumentType="Script" Template="No" Version="6">
              <Content>
            \(beatSheetContent)  </Content>
              <TitlePage>
                <Content>
                  <Paragraph Alignment="Center">
                    <Text></Text>
                  </Paragraph>
                  <Paragraph Alignment="Center">
                    <Text Style="Bold">\(escape(title))</Text>
                  </Paragraph>
                  <Paragraph Alignment="Center">
                    <Text></Text>
                  </Paragraph>
                  <Paragraph Alignment="Center">
                    <Text>\(escape(credit))</Text>
                  </Paragraph>
                </Content>
              </TitlePage>
            \(beatBoardXML)</FinalDraft>
            """
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="no"?>
        <FinalDraft DocumentType="Script" Template="No" Version="5">
          <Content>
        \(body)  </Content>
          <TitlePage>
            <Content>
              <Paragraph Alignment="Center">
                <Text></Text>
              </Paragraph>
              <Paragraph Alignment="Center">
                <Text Style="Bold">\(escape(title))</Text>
              </Paragraph>
              <Paragraph Alignment="Center">
                <Text></Text>
              </Paragraph>
              <Paragraph Alignment="Center">
                <Text>\(escape(credit))</Text>
              </Paragraph>
            </Content>
          </TitlePage>
        </FinalDraft>
        """
    }

    /// Act color mapping matching Final Draft's beat-sheet template:
    /// Act 1 = green-ish, Act 2A = purple-ish, Act 2B = red-ish, Act 3 = blue-ish.
    private static func actColor(for act: Int) -> String {
        switch act {
        case 1: return "#8F8FC3C36A6A"   // green
        case 2: return "#E5E5CBCB6C6C"   // purple (2A)
        case 3: return "#EBEB62627B7B"   // red (2B)
        default: return "#6363A7A7EFEF"  // blue (Act 3+)
        }
    }

    /// Builds the Content section for a beat-sheet export: each beat becomes
    /// an "Outline 1" heading (with page range) followed by a "Summary"
    /// paragraph — exactly like Final Draft's own beat-sheet template.
    @MainActor
    private static func beatSheetContentParagraphs(for wizard: WizardState) -> String {
        var content = ""
        for beat in wizard.beats {
            let color = actColor(for: beat.act)
            let timing = beat.timing(for: wizard.runtime ?? .feature)
            let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let body = written.isEmpty ? beat.purpose : written

            content += """
                <Paragraph Color="\(color)" Type="Outline 1">
                  <Text>\(escape(beat.title)) (\(timing))</Text>
                </Paragraph>
                <Paragraph Type="Summary">
                  <Text>\(escape(body))</Text>
                </Paragraph>

            """
        }
        return content
    }

    /// Builds the Final Draft Beat Board XML (ListItems + DisplayBoards)
    /// matching Final Draft's beat-sheet template exactly:
    /// - ListItems Type="Beat" with Title + Arial body text, color per act
    /// - DisplayBoard Type="Beat" canvas with a 3-column grid:
    ///   Left = 20 / 300 / 580, Top steps of 160, cards 240×140
    @MainActor
    private static func beatBoardSection(for wizard: WizardState) -> String {
        // Grid geometry from Final Draft's beat-sheet template.
        let columns = [20, 300, 580]
        let cardWidth = 240
        let cardHeight = 140
        let rowHeight = 160

        let beats = wizard.beats
        var listItems = ""
        var boardItems = ""

        for (index, beat) in beats.enumerated() {
            let id = UUID().uuidString.lowercased()
            let color = actColor(for: beat.act)
            let timing = beat.timing(for: wizard.runtime ?? .feature)
            let written = wizard.entries[beat.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let body = written.isEmpty ? beat.purpose : written
            let title = "\(beat.title) (\(timing))"

            let left = columns[index % columns.count]
            let top = rowHeight * (index / columns.count)

            // Card text (Title + Arial body), matched to canvas item by Id.
            listItems += """
              <ListItem Color="\(color)" Id="\(id)" Title="\(escape(title))" Type="Beat">
                <Content>
                  <Paragraph Alignment="Left" FirstIndent="0.00" Leading="Regular" LeftIndent="0.00" OutlineLevel="1" RightIndent="3.01" SpaceBefore="0" Spacing="1" StartsNewPage="No">
                    <Text AdornmentStyle="0" Font="Arial" RevisionID="0" Size="12" Style="">\(escape(body))</Text>
                  </Paragraph>
                </Content>
              </ListItem>

            """

            // Canvas position item.
            boardItems += """
              <Item Height="\(cardHeight)" Id="\(id)" Left="\(left)" Top="\(top)" Width="\(cardWidth)" />

            """
        }

        return """
          <ListItems>
        \(listItems)  </ListItems>
          <DisplayBoards>
            <DisplayBoard Height="10000" Id="\(UUID().uuidString.lowercased())" ScrollOrigin="0,0" Type="Beat" Width="24000" ZoomLevel="100.000">
        \(boardItems)    </DisplayBoard>
          </DisplayBoards>

        """
    }

    @MainActor
    private static func creditLine(for wizard: WizardState) -> String {
        var parts: [String] = []
        if let s = wizard.structure { parts.append(s.title) }
        if let m = wizard.medium, let r = wizard.runtime { parts.append("\(m.rawValue) · \(r.label)") }
        if !wizard.selectedGenres.isEmpty { let genreList = wizard.selectedGenres.joined(separator: ", "); parts.append(genreList) }
        return parts.joined(separator: "  ·  ")
    }

    /// Escapes characters that are illegal in XML text nodes.
    private static func escape(_ s: String) -> String {
        var out = s
        out = out.replacingOccurrences(of: "&", with: "&amp;")
        out = out.replacingOccurrences(of: "<", with: "&lt;")
        out = out.replacingOccurrences(of: ">", with: "&gt;")
        out = out.replacingOccurrences(of: "\"", with: "&quot;")
        out = out.replacingOccurrences(of: "'", with: "&apos;")
        return out
    }
}

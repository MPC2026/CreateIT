# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 73)**
>
> *Published December 8, 2026*
>
> > ## ✅ v3.3b73 shipped
> 
> ### What changed
> 
> ### 🎯 Native Final Draft Template-Based Export
> Completely rebuilt the beat sheet export using the approach from your spec:
> 
> - **Bundled native template** — `Save_The_Cat.fdxt` is now bundled as an app resource
> - **Real XML parser** — the exporter loads the native template with `XMLDocument`, clones it, and modifies it in place (no more hand-concatenated XML strings)
> - **Preserves ALL native settings** — ElementSettings, macros, Story Map lanes, PageLayout, Revisions, SmartType, and every undocumented element from the template survive untouched
> - **Content**: Outline 1 + Summary beat paragraphs (color-coded per act) interleaved with screenplay scenes (Scene Heading / Action / Parenthetical)
> - **ListItems**: native `Type="Beat"` cards with Arial body text and act colors
> - **DisplayBoards**: Beat canvas Items in a 3-column grid (240×140, 40/20 gaps), Ids matched to cards
> - **TargetScriptLength** set from project runtime; title page placeholder replaced with project title
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b72...v3.3b73
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b73)
<!-- RELEASE_PREVIEW_END -->














































## What it does
- Guides you through structure, format, genre, sample-film reference, plot, beat template, and scene outline steps.
- Follows the beat you are actively working on and tailors AI prompts to that beat.
- Shows inline AI suggestions with a sentence-by-sentence merge preview.
- Keeps a GitHub-backed update center inside the app for version history and recent commits.

## Update flow
1. Publish a GitHub release.
2. The README preview updates automatically from that release.
3. The app update center reads the same GitHub release data.

## Repository
- [GitHub repo](https://github.com/MPC2026/CreateIT)

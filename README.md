# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 79)**
>
> *Published December 10, 2026*
>
> > ## ✅ v3.3b79 shipped
> 
> ### What changed
> 
> ### 🐛 Fixed: Beat Text No Longer Duplicated in Script Export
> The exported script side was showing each beat's text twice — once as the beat outline (Outline Body) and again as the scene's Action text, because scenes seeded from a beat carry the same text as their summary.
> 
> - **Deduplication** — the exporter now compares each scene's summary against its beat's outline text; when they match, the scene summary is skipped
> - Scene headings and script editor text still export normally
> - Genuinely different scene summaries still appear as Action text
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b78...v3.3b79
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b79)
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

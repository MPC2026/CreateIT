# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 80)**
>
> *Published December 10, 2026*
>
> > ## ✅ v3.3b80 shipped
> 
> ### What changed
> 
> ### 🐛 Fixed: Scene Deduplication — No More Repeated Scenes
> The script export was still showing duplicated scenes (e.g. "OPENING SCENE" and "TURN SCENE" both carrying the same beat text).
> 
> - **Robust deduplication** — the exporter now tracks every text already exported for a beat (the beat outline + each scene's text). A scene whose summary or script text merely repeats something already exported is skipped entirely — no heading, no body
> - **Normalized comparison** — case-insensitive, whitespace-collapsed matching catches near-duplicates
> - **Beats match exactly** — each beat appears once in the outline with its written text; scenes appear once each, in order, with only genuinely unique content
> 
> **Full Changelog**: https://github.com/MPC206/CreateIT/compare/v3.3b79...v3.3b80
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b80)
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

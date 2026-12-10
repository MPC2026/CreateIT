# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 78)**
>
> *Published December 10, 2026*
>
> > ## ✅ v3.3b78 shipped
> 
> ### What changed
> 
> ### 🎯 Native Save the Cat Template Integration
> Switched to the authoritative Blake Snyder `Save The Cat.fdxt` (Version 5) as the export template, with full native structure support:
> 
> - **Native PageGoals** — each Save the Cat beat card now carries its exact `SubordinateTo Type="PageGoal"` values from the template (e.g. Midpoint Number=54.000, Final Image Number=108.500) — these drive the native Story Map page goals
> - **Native PeerLink connections** — all 14 beat-to-beat connections (Setup→Catalyst, Catalyst→Debate, etc.) are exported with their native geometry Items
> - **Native Beat Board positions** — Save the Cat beats keep their exact template coordinates and dimensions; other frameworks get automatic grid placement
> - **Story Map references** — the Story Map board now references the exported beat UUIDs (one Item per beat), matching the native structure
> - **Outline Body paragraphs** — beat descriptions now use the Version 5 native `Outline Body` element (with proper indent attributes) instead of Summary
> - **Version-aware handling** — the exporter detects the template's XML version and adapts (V5 vs V6 attribute differences)
> - **Instructional content removed** — all 252 template paragraphs are replaced with the user's actual screenplay and outline
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b77...v3.3b78
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b78)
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

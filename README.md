# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 52)**
>
> *Published December 8, 2026*
>
> > ## ✅ v3.3b52 shipped
> 
> ### What changed
> 
> ### 🐛 Fixed: Deleted Scenes Stay Deleted
> Deleting a scene now saves the project immediately:
> 
> - **Root cause** — the deletion only updated in-memory state; switching to another project and back reloaded the old saved copy with the scene still in it
> - **Fix** — confirming a delete now calls `saveCurrent()` so the change is persisted to disk right away
> - Deleted scenes stay gone across project switches and relaunches
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b51...v3.3b52
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b52)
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

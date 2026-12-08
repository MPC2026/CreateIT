# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 61)**
>
> *Published December 8, 2026*
>
> > ## ✅ v3.3b61 shipped
> 
> ### What changed
> 
> ### 🔄 Update Terminal — Closes via Window ID (env var)
> The update installer's Terminal window now closes reliably:
> 
> - **Window ID capture** — when the installer launches, the app captures the Terminal window id and passes it to the script via a `launchctl` environment variable
> - **Targeted close** — at the end, the script closes that exact window by id (with retries), no prompts, no guessing
> - Fixes the window staying open after "[Process completed]"
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b60...v3.3b61
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b61)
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

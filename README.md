# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 56)**
>
> *Published December 8, 2026*
>
> > ## ✅ v3.3b56 shipped
> 
> ### What changed
> 
> ### 🔄 Update Terminal — Closes by Window ID
> The update installer's Terminal window now closes reliably every time:
> 
> - **Window ID capture** — when the installer launches, the app records the exact Terminal window id to a temp file
> - **Targeted close** — at the end, the script closes that specific window by id (with retries), instead of guessing by TTY
> - No more windows hiding behind the relaunched app or lingering after install
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b55...v3.3b56
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b56)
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

# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 70)**
>
> *Published December 8, 2026*
>
> > ## ✅ v3.3b70 shipped
> 
> ### What changed
> 
> ### 🐛 Fixed: Update Script Was Dying Mid-Install
> Found the real bug — the update script was crashing at "Installing update...":
> 
> - **Root cause**: an invalid `-noopen` flag was added to `hdiutil attach` in build 62. That flag doesn't exist, so hdiutil errored and `set -e` killed the script instantly — the update never installed and the terminal just showed "[Process completed]"
> - **Fix**: removed the invalid flag (hdiutil doesn't open Finder windows by default anyway)
> - The full flow now works: close app → install → relaunch → Terminate prompt → window closes
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b69...v3.3b70
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b70)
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

# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 55)**
>
> *Published December 8, 2026*
>
> > ## ✅ v3.3b55 shipped
> 
> ### What changed
> 
> ### 🐛 Fixed: New Project No Longer Prompts to Save
> Clicking "New Project" (or New Draft) no longer triggers the unsaved-changes alert:
> 
> - **Root cause** — resetting the wizard changed the step and cleared content, which the change detector saw as "unsaved edits"
> - **Fix** — starting a new draft now bumps the project-open token (activating the alert suppression window) and marks the fresh state as the saved baseline
> - Selecting 3-Act or 5-Act after New Project goes straight through
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b54...v3.3b55
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b55)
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

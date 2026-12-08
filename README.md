# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v3.3 (build 74)**
>
> *Published December 8, 2026*
>
> > ## ✅ v3.3b74 shipped
> 
> ### What changed
> 
> ### 🐛 Fixed: Update Download Stuck at 0.0%
> The Update Center download was hanging with no progress:
> 
> - **Root cause** — the download used `URLSession.shared.download`, which reports no progress at all (stuck at 0.0% / 0 B) and could hang on larger assets
> - **Fix** — replaced with a streaming download using a URLSession delegate that reports real-time progress (bytes + percentage) back to the Update Center
> - Added request/resource timeouts so a stalled connection fails fast instead of hanging forever
> 
> **Full Changelog**: https://github.com/MPC2026/CreateIT/compare/v3.3b73...v3.3b74
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v3.3b74)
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

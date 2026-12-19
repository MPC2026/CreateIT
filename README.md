# CreateIT
Create your story with templates.

## Latest Release
<!-- RELEASE_PREVIEW_START -->
> **CreateIT v4.0b71**
>
> *Published December 19, 2026*
>
> > Change detection rewritten: the 30s poll now fetches each linked project's full remote content EVERY cycle and compares a content hash against the last-seen hash. The old updated_at vs lastPulled timestamp check proved unreliable (clock skew, timing windows) and silently missed collaborator edits. Own pushes record the hash too, so they don't re-flag.
>
> [View the full release on GitHub Releases](https://github.com/MPC2026/CreateIT/releases/tag/v4.0b71)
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

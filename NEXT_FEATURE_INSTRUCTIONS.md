# CreateIT Next Feature Instructions

## Project Context
- **App**: CreateIT - macOS screenwriting app in SwiftUI
- **Location**: `/Users/michael/Documents/Michael/My Apps/Projects/MacOS/CreateIT`
- **Current Version**: v3.3b27 (latest GitHub release)
- **Build System**: XcodeGen → xcodegen generate → xcodebuild Release → scripts/create_dmg.sh
- **Versioning**: MARKETING_VERSION stays "3.3", bump CURRENT_PROJECT_VERSION per release (b28, b29…)
- **Tag Format**: v{ver}b{build}, e.g. v3.3b28
- **GitHub Publish**: Use gh CLI with keychain token (Actions workflow is fixed but use manual for now):
  ```bash
  export GH_TOKEN=$(security find-internet-password -s github.com -w)
  git tag v3.3bXX && git push origin main --tags
  gh release create "v3.3bXX" dist/CreateIT-v3.3bXX.dmg --title "..." --notes "..."
  ```

## Architecture (Key Files)
- `CreateITApp.swift` — injects 5 environment objects: WizardState, AIAssistant, GitHubUpdateService, TemplateLibraryStore, AppSettings
- `Views/` — all UI (ContentView is the main shell with sidebar + step content)
- `AI/AIAssistant.swift` — LLM client (unified OpenAI-compatible, any local server via URL)
- `AI/LMStudioClient.swift` — HTTP client for /v1/models + /v1/chat/completions
- `ViewModels/WizardState.swift` — wizard step state (structure→format→genre→plot→beats→scenes→final draft)
- `Support/GitHubUpdateService.swift` — update checker/downloader/installer (Terminal-window based)
- `Support/AppSettings.swift` — text scale setting

## Recent Features Shipped (v3.3b1–b27)
- Unified AI client (removed LM Studio/Ollama provider picker, single URL field)
- Settings gear + text size slider (85%–160%)
- AI Assist Modes: Coach (default) / Guide / Write — persisted toggle
- AI content marking: italics + purple for Write-mode text, auto-clears on manual edit
- Mixed-content labels: both "AI-written" and "User" badges when content is partially edited
- Plot Analysis popup: organized sections + missing details + suggestions with insert-to-plot
- Update installer rewritten to use visible Terminal window (no more stuck updates)
- **AI Logline Assistant** — structured parts builder with industry-grade prompts (no names, flaw-driven, irony-focused)
- **Unsaved Changes Protection** — tracks all content edits, prompts to save on step navigation/close/quit
- **GitHub Actions fixed** — removed broken publish-release workflow, updated update-readme to push correctly

## Known Gotchas
- Swift compiler crashes on `$dict[key] ?? ""` style invalid bindings — no error message, just assertion failure
- Update version compare only looks at first TWO components + build number — keep marketing version at 2 parts
- DMG packaging: ALWAYS `rm -rf dmg_staging` before running create_dmg.sh (stale staging bug keeps recurring)
- Always verify DMG contains correct build number before publishing: mount it, check Info.plist CFBundleVersion
- App is ad-hoc signed (no notarization) → Gatekeeper dialog on first launch; installer script clears quarantine
- Unsaved changes detection: step navigation is EXCLUDED from comparison (only content fields trigger alerts)

## Next Feature to Build
**[DESCRIBE YOUR NEXT FEATURE HERE]**

Example format:
> I want to add [feature description]. It should [specific requirements]. The user flow is: [step-by-step interaction].

## Build & Release Process
1. Make code changes
2. Bump `CURRENT_PROJECT_VERSION` in `project.yml` (e.g., 27 → 28)
3. Run: `xcodegen generate`
4. Build Release: `xcodebuild -project CreateIT.xcodeproj -scheme CreateIT -configuration Release build`
5. Clean staging: `rm -rf dmg_staging`
6. Create DMG: `bash scripts/create_dmg.sh`
7. Verify build number in DMG (mount, check CFBundleVersion)
8. Commit: `git add -A && git commit -m "v3.3bXX: [description]"`
9. Tag & push: `git tag v3.3bXX && git push origin main --tags`
10. Publish: `gh release create "v3.3bXX" dist/CreateIT-v3.3bXX.dmg --title "CreateIT v3.3 (build XX)" --notes "[release notes]"`

## Memory Notes
- User prefers concise, action-oriented responses
- Always bump build number and publish after every change
- Verify DMG before publishing (mount, check CFBundleVersion)
- Use `rm -rf dmg_staging` before create_dmg.sh to avoid stale staging bugs
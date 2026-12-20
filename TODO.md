# CreateIT TODO — Collaboration v3 (clean slate)

## Current state
- App: **v4.0b99 published**. Repo: MPC2026/CreateIT.
- Laravel API live at https://createit.nitws.com (Laravel 13, Sanctum, MySQL on StackCP).
- Server root = Laravel root. SFTP: `api@michaelpcox.com@ftp.michaelpcox.com`, pw `P@33w0rd`.
  Auth flaky — retry 2-3× on "Permission denied". Use `-o PreferredAuthentications=password -o PubkeyAuthentication=no` and pipe commands via `<<< $'...'` (batch `-b -` fails).
- Local API dev copy: `/Users/michael/Documents/Michael/My Apps/Projects/Laguna-test/API` (sqlite locally).
- Server CLI php = 8.0 (web = 8.3): `php artisan` over SSH fails; use `public/*.php?key=1776` helpers or SFTP.

## NEW GOAL (v3 — start over)
The whole change-review/notes system below is NOT working. Strip it back:
1. **Both users can SEE the project** — that's it. Owner pushes, collaborator sees the content.
2. **Everything is READ-ONLY** for now. No editing by the collaborator, no change review, no per-element notes.
3. Keep: sign-in, invite/accept, auto-push on save, auto-pull on poll, version bar.
4. Remove: per-element AddNoteButton/icons (done b100), and stop shipping notes/declines/itemHistory in the payload so stale state can't come back.

## TASKS

### R22. Strip per-element notes — b100
- [x] Removed AddNoteButton + note icons from scene cards, beat cards,
      character/location rows, and the plot page.
- [ ] Remove notes/declines/itemHistory from the push payload + poll merge
      so old state never reappears.
- [ ] Verify: open a collaborated project on both Macs — content matches,
      no note buttons anywhere, everything read-only until Edit is clicked.

### R24. Read-only everywhere + Edit/Save gate — b102
- [x] ALL step content is read-only by default (allowsHitTesting off,
      dimmed 0.85) — the ONLY way in is the Edit button.
- [x] Edit / Save & Done controls moved into the FOOTER (always visible,
      even while content is locked). Old CollabVersionBar was orphaned
      (nothing rendered it) — its Edit/Save/lock logic now lives in
      ContentView.editModeControls.
- [x] Save & Done: releases edit lock, saves wizard → auto-push bumps the
      build number (bumpBuildNumber runs inside push()).
- [x] Collaborated projects still claim/release the edit lock; the other
      user sees "Wait for X to finish" while locked.
- [ ] Verify on both Macs: read-only everywhere, Edit unlocks, Save & Done
      re-locks and bumps build.

### R25. Kill auto-poll — MANUAL sync only — b103
- [x] `sync.startPolling()` DISABLED in CreateITApp.swift — the 20s poll
      auto-pulled remote content into the open wizard mid-edit, which
      reloaded the page ("goes to scene page while I'm on beats").
- [x] Refresh button (CollabRefreshButton, was orphaned) added to the
      top header — the ONLY way collaborator changes arrive now.
- [x] Push side unchanged: saves still auto-push (debounced 1.5s).
- [ ] Verify: work on beats for 2+ minutes — no reloads, no page jumps.
      Press Refresh — collaborator content arrives.

### R26. Owner skips the read-only gate — b104
- [x] `readOnlyLocked` in ContentView: true only for COLLABORATED
      projects where the signed-in user is NOT the owner.
- [x] Originator (owner) + local-only projects: content always editable,
      no Edit/Save & Done controls shown.
- [x] Collaborators keep the full gate: Read-only → Edit → Save & Done.
- [ ] Verify: owner edits freely; invitee still gated.

### R27. Owner locked out — FAIL OPEN — b105
- [x] BUG: `isOwnerOfOpenProject()` returned false whenever the remote
      project list hadn't loaded (owner nil) → the OWNER was treated as a
      collaborator and locked read-only. Save & Done was unreachable on
      the beats page, and edits vanished (locked content never saved).
- [x] FIX: `readOnlyLocked` in ContentView now checks the owner INLINE
      and FAILS OPEN — lock only when the owner is positively known and
      is someone else. Unknown owner = unlocked.
- [ ] Verify: creator edits freely right after launch (before the remote
      list loads); invitee still gated.

### R23. Live two-user verification (THE gate)
- [ ] Install b100 on both Macs (Mike + Lacy).
- [ ] A edits (Edit mode) → saves → B sees the updated content within 20s.
- [ ] B stays read-only (no Edit needed to view).
- [ ] No banners, dots, badges, or notes lighting up from stale state.

## ARCHIVE — what we tried and what didn't work (b55–b99)

### Change review / Agree-Disagree (b55–b67) — FAILED
- Per-item review with Agree/Disagree buttons, orange dots on changed
  cards, PENDING badges, Force/Remove for the originator.
- Didn't work: changes kept re-flagging (echo of own pushes), history
  never cleared, both users saw different states. Too many moving parts.

### Item history archive (b70) — FAILED
- ItemHistoryEntry per item, shipped in payload under `itemHistory`.
- Didn't work: stale entries survived Reset/Clear because the content
  hash didn't cover the history arrays (b80 root cause). Never fully fixed.

### Notes system (b83) — REMOVED b100
- CollabNote model, Notes page, AddNoteButton on every element, sidebar
  badges. Notes rode online under `notes` key.
- Didn't work: user B couldn't get changes across reliably anyway, so the
  notes layer added noise without solving the core sync.

### Reset / Clear (b73–b77) — patched 4×, still flaky
- Reset to baseline, re-anchor baseline (b74), push reset up (b75),
  re-anchor last-seen hash (b76), clear stale records on pull (b77).
- Each fix exposed another stale-state path. Root problem: local
  UserDefaults copies of collab state diverged from the server.

### Change detection (b63, b71, b80) — patched 3×
- updated_at vs lastPulled → content hash → hash + unconditional
  declines/itemHistory sync every poll. Kept breaking because the hash
  didn't cover all synced keys.

### Auto-pull (b95) — WORKS (keep)
- Poll detects remote content differs → auto-pull into local library +
  reload open wizard. This is the piece that actually syncs content.

### Version bar + edit lock (b84) — WORKS (keep)
- Version/build labels, owner-only Bump Version, edit lock with 60s
  heartbeat. Read-only by default (b97/b99) — the model we're keeping.

### Scene numbering/titles (b81, b86–b89) — DONE (keep)
- Continuous global numbering; card header shows "Scene N"; edit window
  title matches.

### Night mode (b90–b93) — DONE (keep)
- App-wide dark mode incl. the scene edit NSWindow.

## Notes
- Eventually online storage + collaboration become fee'd options; free for now.
- Release flow: `xcodegen generate` → sed pbxproj versions → `xcodebuild clean build` → `bash scripts/create_dmg.sh` → commit/tag → `git pull --rebase` → push → `gh release create` (GH_TOKEN from `security find-internet-password -s github.com -w`).
- SFTP auth flakiness: retry each command 2-3× on "Permission denied".
- Server has no composer/ssh shell — deploy by SFTP `put` + a `public/*.php?key=1776` helper for artisan commands.
- Gotcha: SMTP mailer writes NOTHING to laravel.log on success — absence of log entries ≠ failure.
- Gotcha: `register/confirm` requires `password_confirmation` field (Laravel confirmed rule).
- Gotcha: new files need `xcodegen generate` BEFORE build (XcodeGen-managed project).
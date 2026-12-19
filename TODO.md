# CreateIT TODO — Collaboration v2

## Current state
- App: **v4.0b67 published**. Repo: MPC2026/CreateIT.
- Laravel API live at https://createit.nitws.com (Laravel 13, Sanctum, MySQL on StackCP).
- Server root = Laravel root. SFTP: `api@michaelpcox.com@ftp.michaelpcox.com`, pw `P@33w0rd`.
  Auth flaky — retry 2-3× on "Permission denied". Use `-o PreferredAuthentications=password -o PubkeyAuthentication=no` and pipe commands via `<<< $'...'` (batch `-b -` fails).
- Local API dev copy: `/Users/michael/Documents/Michael/My Apps/Projects/Laguna-test/API` (sqlite locally).
- Server CLI php = 8.0 (web = 8.3): `php artisan` over SSH fails; use `public/*.php?key=1776` helpers or SFTP.
- users table has profile columns (phone, address1/2, city, state, postal_code, country, pen_name, website, bio, agency, credits, wga_status) + PUT /api/auth/me.

## DONE (all cleared 2026-12-18)
- Pending-first registration (code-based) — live.
- Local-only default, account sheet, storage picker.
- Full project sync (push/pull), collaborators UI, invitations.
- ChangeTracker + ChangeHistoryView (b64: records expand to show the actual changed fields/beats/scenes).
- b55–b59: accept-before-fetch, pull reloads wizard, account page, notification bell + auto-push, Update Center frame.
- b61: online-first — manual Push/Pull UI removed from Project Sync sheet.
- b62: per-item review + decline round-trip (declines travel in the payload `declines` key).
- b63: sync root-cause fixes — watch full scenes array for auto-save; debounced auto-push with visible errors; content-hash fallback for change detection.
- b65: refresh buttons (superseded by b66 simplification).
- b66: decline removes item from pending IMMEDIATELY; orange dot on header step indicator for changed pages.
- b67: notification-style review — corner dot on changed cards only; change revealed INSIDE the scene/beat edit window; Agree/Disagree buttons; PENDING badge + Force/Remove for the originator.

## REMAINING TASKS

### R1. Live two-user verification (THE gate)
- [ ] Install b67 on both Macs (Mike + Lacy).
- [ ] B edits scene 3 → A sees orange dot on scene 3 card + dot on the
      Scenes step in the header.
- [ ] A clicks scene 3 → edit window shows old/new + Agree/Disagree.
- [ ] A Disagrees → card dot clears instantly → B sees "Disagreed by your
      collaborator" panel with PENDING + Force/Remove.
- [ ] B Forces → A's version returns; or B Removes → decline accepted.
- [ ] If anything fails: check both signed in + project shows Synced badge;
      check sidebar for orange push-error warning; check
      `defaults read com.createit.app | grep sync.` for link + hash keys.

### R2. Plot-page change review — DONE b68
- [x] Orange "Collaborator changed the plot — review" notice on the Plot
      page opens `PlotChangeReviewSheet` with old/new diff + Agree/Disagree.

### R3. Server cleanup — DONE b68
- [x] Deleted routecheck.php, dbcheck.php, mkuser.php, pendingcheck.php
      from public/ (only favicon/index/robots remain).

### R4. Release hygiene — DONE b68
- [x] v4.0b68 published.

### R5. Save + notification-location fixes — DONE b69
- [x] Scene edit window + beat detail sheet now call
      `templateLibrary.saveCurrent(from: wizard)` on Save → immediate
      persist + auto-push. Previously memory-only; the debounced
      auto-save could miss the edit ("no change was saved").
- [x] Beat change notifications use the beat's real title (via
      `localBeatTitle` from BeatLibrary) instead of the raw key
      ("themeStated" → "Theme Stated") — notification points at the
      right place.

### R6. Simplified flow: banner + NOTES history — DONE b70
- [x] `CollabNotificationBanner`: Apple-style banner top-right when a
      collaborator changes the open project; "Review" jumps to the
      first changed page.
- [x] `ItemHistoryEntry` archive per item ("sync.history.<remoteID>"):
      every Agree/Disagree decision recorded with old/new + who decided.
- [x] `CollabNotesButton` + `ItemHistorySheet`: NOTES icon on cards with
      history (scene/beat/entity); no history → no icon.
- [x] History ships in the payload (`itemHistory` key) and merges on
      poll (`mergeServerItemHistory`) so both users share the archive.

### R7. Reliable change detection — DONE b71
- [x] Poll rewritten: fetches each linked project's FULL remote content
      EVERY cycle and compares a content hash (`remotePayloadHash`)
      against `sync.lastSeenHash.<remoteID>`. The old updated_at vs
      lastPulled check was the silent failure point.
- [x] Own pushes record the last-seen hash so they don't re-flag.
- [ ] VERIFY live: A edits → within 30s B gets the banner + card dot.

### R8. Online-first + Download — DONE b72
- [x] Collaborated projects live ONLINE: every save auto-pushes; the
      local copy is the working cache only (no separate local store).
- [x] Download button on each collaborated project in the Project Sync
      sheet — fetches the full remote payload and writes a JSON copy via
      a save panel (creator can keep a local archive).
- [ ] VERIFY live: download a project → JSON file matches the online copy.

### R9. Reset (true start-over) — DONE b73, fixed b74 + b75
- [x] "Reset" button in Change History footer: restores the project to
      its ORIGINAL baseline snapshot, wipes change records, collaborator
      declines, and the item history archive (`wipeCollabState`).
- [x] b74 FIX: re-anchor the baseline to the post-reset content
      (`reanchorBaseline`) — previously the baseline still held the
      pre-reset state, so the next save diffed against it and re-recorded
      ALL the previous changes ("they all came back").
- [x] b75 FIX: push the reset content UP (`pushResetState`) so user B's
      poll sees it — previously the server still held user A's pre-reset
      payload, so B's bell/diff view kept showing all the previous
      changes.
- [x] b76 FIX: re-anchor the last-seen hash after the reset push
      (`reanchorLastSeenHash`) — previously the next poll compared the
      freshly pushed content against the OLD hash, re-flagged it as a
      collaborator change, and lit the bell back up after Reset/Clear.
- [x] b77 FIX: `applyPayload` now clears the project's stale change
      records + re-anchors the baseline on every pull — user B's history
      no longer keeps showing user A's pre-reset changes (the records
      lived only in each user's local UserDefaults).

### R10. Online-first spec confirmation — b78
- [x] All fields/notes go online on every save (payload blob = template +
      entities + declines + itemHistory). Local copy = working cache only.
- [x] Changes show red until Agree/Disagree; disagreeing creates history
      notes for that element and notifies the originator (PENDING +
      Force/Remove).
- [x] All history/changes saved ONLINE in the project payload (server DB).
- [x] Dynamic: poll interval cut 30s → 10s so notifications appear fast.

### R11. History-never-clears fix — DONE b79 + b80
- [x] b79: pushes ALWAYS ship declines/itemHistory keys (empty arrays
      overwrite the server copy); merges REPLACE local (server is
      authoritative).
- [x] b80 ROOT CAUSE (the real one): the poll's content hash only covers
      title/logline/plot/entries/scenes — a Clear/Reset that only changed
      the declines/itemHistory arrays never altered the hash, so the
      merge never ran and stale history was never re-synced.
- [x] b80 FIX: declines + itemHistory are synced EVERY poll cycle
      (10s), unconditionally — not gated on the content hash.
- [ ] VERIFY live: A clears → B's history empties within 10s; B clears →
      A's history empties within 10s.

### R12. Scene numbering mismatch — DONE b81
- [x] Edit window SCENE # + window title now use
      `wizard.displaySceneNumber(for:)` (orderedScenes index + 1) — the
      same number as the board card. Previously they showed the per-beat
      `beatSceneNumber`, which restarts at 1 for each beat ("card 3,
      window 1").

### R13. NOTES replace Agree/Disagree — DONE b83
- [x] `CollabNote` model (Support/CollabNote.swift): section, itemKey,
      itemLabel, text, author, isClosed. Rides online in the payload
      under `notes`; merged (replace) every poll cycle.
- [x] `CollabNotesView`: NEW (open) notes on top, CLOSED at the bottom;
      Close / Re-open buttons. Opened from the sidebar notes badge.
- [x] `AddNoteButton` + `NoteComposerSheet` on every scene card, beat
      card, character/location row, and the plot page.
- [x] Sidebar per-project notes badge (orange count) replaces the
      history/sync icons.
- [ ] VERIFY live: B adds a note → A's badge lights within 10s → A
      opens Notes page → reads → makes change → closes note.

### R14. Version/build model + edit lock — DONE b84
- [x] `CollabVersionInfo` (Support/CollabVersion.swift): version, build,
      archivedBuilds, edit lock (holder + 60s heartbeat). Rides online
      in the payload under `versionInfo`; merged every poll cycle.
- [x] Every save bumps the BUILD (v1 b1 → b2 → b3…).
- [x] OWNER-ONLY "Bump Version": archives all builds (restorable via
      ArchivedBuildsSheet) and resets to v(n+1) b1.
- [x] Edit lock: "Open for Edit" claims it; while held by someone else
      the other user is read-only; stale locks (>60s) auto-release.
- [x] `CollabVersionBar` at the top of every collaborated project page.
- [ ] VERIFY live: A creates → v1 b1; B saves → v1 b2; A bumps → v2 b1
      with b1 archived; B tries to edit while A holds the lock →
      read-only.

### R15. Banner echo fix — DONE b85
- [x] ROOT CAUSE of the bouncing banner: each user's OWN auto-pushed
      edits echoed back from the server and were flagged as a
      "collaborator change" (the local copy hadn't caught up yet).
- [x] FIX: `itemChangesForOpenProject` now excludes any change whose
      remote text matches what the local user ALREADY has pending in the
      wizard — only genuine collaborator edits light the banner, cards,
      and page dots.
- [x] Version bar shows "Open for edit to make changes" when nobody
      holds the lock.
- [ ] VERIFY live: A edits a scene → B sees the banner ONCE (not
      bouncing); B's own edits don't light A's banner.

### R16. Scene title/number match — DONE b86 + b87
- [x] Seeded generic "Scene N" titles used the PER-BEAT number (restarts
      at 1 each beat) — a card numbered 7 could be titled "Scene 5".
- [x] `retitleGenericScenes()` renumbers generic titles to the global
      display number; user-written titles untouched.
- [x] Edit window title placeholder now shows the same number as the
      SCENE # header.
- [x] b87: b86 only renumbered at SEED time — existing projects kept
      stale titles. Now `normalizeSceneOutline()` (runs on every board
      interaction) also renumbers, so titles stay in sync everywhere.
- [x] b88: titles now read "BEAT TITLE — Scene N" with CONTINUOUS global
      numbering (1..50+) across all beats, per the user's request.
- [x] b89: board cards hide the "BEAT — Scene N" title (the card header
      already shows "Scene N") — no duplicate numbering. The beat-scene
      title appears only in the scene EDIT window.

### R17. Night mode toggle — DONE b90 + b91
- [x] `app.nightMode` @AppStorage in AppSettings; Settings → Appearance
      toggle (sun/moon switch).
- [x] CreateITApp applies `.preferredColorScheme(nightMode ? .dark : .light)`
      app-wide — the scene edit window follows the whole-app theme.
- [x] Persists across relaunches; default light.
- [x] b91: BrandPalette dark variants (dark backgrounds, white-tint
      surfaces/borders) applied across header, sidebar, scene lanes, and
      cards — text readable in night mode; scene edit window matches the
      app scheme.
- [x] b92: the scene edit NSWindow inherited the SYSTEM dark mode and
      stayed dark regardless of the Settings choice. Its `appearance` now
      follows `settings.nightMode` (.aqua / .darkAqua).
- [x] b93: Settings footer — Cancel (left) + Done ✓ (right) replaces the
      top-right X. Settings still save live.

### R18. Update terminal close — DONE b94
- [x] The installer script now closes the Terminal window by NAME via
      AppleScript, retries once, then QUITS Terminal entirely as a last
      resort — no more stuck window after the update completes.

### R19. Auto-pull closes the sync loop — DONE b95
- [x] ROOT CAUSE of the bouncing banner + "B never sees A's changes":
      the poll only FLAGGED remote changes — the local copy never caught
      up, so own edits echoed back as "collaborator changes" AND the
      content never actually updated on the other user.
- [x] FIX: when the poll detects remote content differs, it now
      AUTO-PULLS it into the local library + reloads the open wizard
      immediately (`applyRemoteContent`). Both users see each other's
      edits within one 10s poll cycle.
- [ ] VERIFY live: A edits → B sees the change in the content within
      10s; banner appears once and clears.

### R20. Build bump fix — DONE b96
- [x] ROOT CAUSE: `bumpBuildNumber` ran AFTER the push body was encoded,
      so the server payload always carried the PREVIOUS build — "no
      build bump" on every save.
- [x] FIX: bump BEFORE encoding, push the new body, re-record the hashes
      so the poll doesn't re-flag it. Every save now visibly bumps the
      build (v1 b1 → b2 → b3…).

### R21. Edit mode (read-only by default) — DONE b97, extended b99
- [x] `collab.editMode` @AppStorage. Collaborated projects open
      READ-ONLY (dimmed, hit-testing off). Click EDIT in the version bar
      to make changes (saves live); Done Editing / Save returns to
      read-only and releases the lock.
- [x] b99: extended to ALL projects — local-only projects are also
      read-only until Edit is clicked. The bar shows for every project.
- [x] b99: "Save & Done" saves + returns to read-only (build bumps).
- [x] b99: single-request push (was two) + 20s poll — kills the
      "constantly loading" feel.

## Notes
- Eventually online storage + collaboration become fee'd options; free for now.
- Release flow: `xcodegen generate` → sed pbxproj versions → `xcodebuild clean build` → `bash scripts/create_dmg.sh` → commit/tag → `git pull --rebase` → push → `gh release create` (GH_TOKEN from `security find-internet-password -s github.com -w`).
- SFTP auth flakiness: retry each command 2-3× on "Permission denied".
- Server has no composer/ssh shell — deploy by SFTP `put` + a `public/*.php?key=1776` helper for artisan commands.
- Gotcha: SMTP mailer writes NOTHING to laravel.log on success — absence of log entries ≠ failure.
- Gotcha: `register/confirm` requires `password_confirmation` field (Laravel confirmed rule).
- Gotcha: new files need `xcodegen generate` BEFORE build (XcodeGen-managed project).

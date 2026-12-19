# CreateIT TODO — Collaboration v2 (b60+)

## Current state
- Laravel API live at https://createit.nitws.com (Laravel 13, Sanctum, MySQL on StackCP).
- Server root = Laravel root. SFTP: `api@michaelpcox.com@ftp.michaelpcox.com`, pw `P@33w0rd`.
  Auth flaky — retry 2-3× on "Permission denied". Use `-o PreferredAuthentications=password -o PubkeyAuthentication=no` and pipe commands via `<<< $'...'` (batch `-b -` fails).
- Local API dev copy: `/Users/michael/Documents/Michael/My Apps/Projects/Laguna-test/API` (sqlite locally).
- Server CLI php = 8.0 (web = 8.3): `php artisan` over SSH fails; use `public/*.php?key=1776` helpers or SFTP.
- App: v4.0b59 published. Repo: MPC2026/CreateIT.
- users table has profile columns (phone, address1/2, city, state, postal_code, country, pen_name, website, bio, agency, credits, wga_status) + PUT /api/auth/me.

## DONE (cleared 2026-12-18)
- Pending-first registration (code-based) — live.
- Local-only default, account sheet, storage picker.
- Full project sync (push/pull), collaborators UI, invitations.
- ChangeTracker + ChangeHistoryView.
- b55: accept-before-fetch fix. b56: pull reloads open wizard.
- b57: account page contact + writing credits (PUT /auth/me).
- b58: notification bell replaces push/pull UI; auto-push on save; poll fetches full remote content.
- b59: Update Center fixed 560×640 frame.

## ACTIVE TASKS

### T1. Collaborated project = ONLINE-FIRST (no local-only mode) — DONE b61
- [x] When a project is linked to the API (collaborated), it LIVES online:
      every save auto-pushes (done in b58) and the local copy is just a cache.
- [x] Remove/hide manual Push/Pull UI remnants (ProjectSyncView push/pull
      buttons) for linked projects — keep only what's needed to LINK. (b61:
      Push Current/Push All/Pull All + per-row push/pull buttons removed;
      rows show Synced/Local only + Linked badges.)
- [ ] Verify: create → collaborate → edit on B → edit appears on A with no
      button presses. (needs two live users — T3)

### T2. Inline per-edit review: green = new, red strikethrough = removed,
      "Accept" button ON EACH changed section — DONE (code)
- [x] ProjectSyncStore keeps pending remote payload (`pendingRemoteContent`,
      fetched during poll) alongside the local baseline.
- [x] `CollabDiff.swift`: per-section diff (plot/beats/scenes/characters/
      locations) + `acceptSection`/`rejectSection` merging ONLY that section
      and auto-pushing; notification clears when no sections remain.
- [x] `CollabReviewBanner` placed on PlotStepView, TemplateStepView,
      OutlineStepView (scenes + characters/locations).
- [x] Bell notification still lights while ANY section is unaccepted.

### T3. Release + verify live with two users
- [x] Bump build, build, DMG, tag, publish. (v4.0b62 published)
- [ ] User A + User B live test: B edits → A sees per-card EDITED/NEW
      badges → A accepts/declines per item → B sees declined panel with
      Force/Remove.

### T4. Per-item review + decline round-trip — DONE b62
- [x] `CollabItemChange` model + `itemChangesForOpenProject()` /
      `change(forItem:)` in CollabDiff.swift (scenes by UUID, beats by key,
      entities by lowercased name).
- [x] `CollabChangeBadge` (EDITED/NEW pill) + orange border on scene cards,
      beat cards, entity rows.
- [x] `CollabItemReviewStrip`: inline old(red)/new(green) + Accept /
      Decline per item; acceptItem/declineItem merge ONLY that item and
      auto-push.
- [x] Decline round-trip: `DeclinedChange` stored in UserDefaults
      ("sync.declines.<remoteID>"), embedded in the pushed payload under
      `declines`, merged back on poll (`mergeServerDeclines`).
- [x] `DeclinedChangesPanel` on the Scenes page: originator sees each
      declined item with Force (re-apply + push) or Remove (accept decline).
- [ ] NOTE: if changes still don't appear between users, check that BOTH
      users are signed in and the project is LINKED (Synced badge) — the
      poll only fetches payload for linked projects newer than last pull.

### T5. Sync root-cause fixes — DONE b63
- [x] ROOT CAUSE #1: ContentView watched `wizard.scenes.count` only —
      editing a scene's summary/title/scriptText never triggered
      auto-save → never auto-pushed. Now watches the full `scenes` array
      (+ selectedGenres).
- [x] ROOT CAUSE #2: auto-push used `try?` — failures were invisible.
      Now debounced (1.5s) and `lastPushError` shows in the sidebar.
- [x] ROOT CAUSE #3: change detection relied solely on updated_at vs
      lastPulled (clock skew between Macs breaks it). Added content-hash
      fallback: push/pull record a hash; poll compares when updated_at
      is missing or stale.
- [ ] VERIFY live: both users on b63, edit on B → badge appears on A.

### T6. Change History shows the actual changes — DONE b64
- [x] Each ChangeRecord row now expands via `ChangeDetailList`: diffs the
      record's snapshot against the previous snapshot (older record for the
      same project) and lists every changed field/beat/scene with old
      (red strikethrough) vs new (green).
- [x] "1 pending" is no longer a bare count — the items are visible.

### T7. Refresh buttons — DONE b65 (removed in b66 per simplification)
- [x] `CollabRefreshButton` (full + compact styles) calls
      `sync.refreshNow()` → immediate `checkForRemoteChanges()`.
- [x] Placed on: Plot page, Beats page, Scenes page, Characters/Locations
      list, every beat card, every scene card.

### T8. Simplify collab UI — DONE b66
- [x] Decline removes the item from the pending remote payload
      IMMEDIATELY (`applyDeclinedItemToPending`) — card badge + strip
      vanish at once; previously lingered until next poll.
- [x] Orange notification dot on the header StepIndicator for pages with
      pending changes (`changedPagesForOpenProject`).
- [x] Removed top-of-page CollabReviewBanner + per-card refresh icons —
      review appears ONLY on the affected card.

### T9. Notification-style review — DONE b67
- [x] Cards show ONLY a small orange corner dot (Apple badge style) —
      no inline diff on scene/beat/entity cards.
- [x] Clicking the card opens the edit window (scene window / beat sheet)
      which reveals the collaborator's change INSIDE with Agree/Disagree.
- [x] Accept/Decline renamed to AGREE/DISAGREE everywhere.
- [x] Originator of a disagreed edit sees PENDING badge + Force/Remove.
- [ ] VERIFY live: B edits scene 3 → A sees dot on scene 3 card → A
      clicks → edit window shows change → Agree/Disagree → B sees
      PENDING + Force/Remove.

## Remaining tasks (archive)

### 1. API: finish pending-first registration deploy + test live — DONE 2026-12-17
- [x] Verify live `POST /api/auth/register` returns "Confirmation code sent" (HTTP 201, retested)
- [x] Verify live `POST /api/auth/register/confirm` creates the user with the code (user id 18 created + token)
- [x] Confirm the confirmation EMAIL actually arrives (SMTP test mail to mike@nitws.com sent OK via smtp.nitws.com:587)
- [x] Remove `public/migrate2.php` helper from the server when done (also removed readcode.php + sendtest.php)

### 2. App: local-only default (v3 behavior) — DONE 2026-12-17
- [x] No account required — everything stores locally exactly as v3 did (StorageMode default `.local`)
- [x] Account is optional; app fully usable signed-out

### 3. App: account sheet with pending flow — DONE 2026-12-17
- [x] Register step 1: Name + Email → "check your email for the code" (AccountView `.confirmCode` mode)
- [x] Register step 2: enter 6-digit code + choose password → account created
- [x] Resend code button
- [x] Sign in / sign out / account menu (AccountStore: startRegistration/confirmRegistration/resendCode)

### 4. App: local vs online storage choice — DONE 2026-12-17
- [x] Signed-in users choose: store projects locally OR online (Settings → Storage picker)
- [x] If online → offer "also backup locally" (Toggle)
- [x] Persist the choice; default to local (@AppStorage "storage.mode")

### 5. App: project sync + collaborators UI — DONE 2026-12-17 (UI layer)
- [x] Owner invites other writers (CollaboratorsView invite-by-email)
- [x] Refresh button when a project has collaborators
- [x] Show collaborator list + accept/decline invitations
- [x] APIClient: collaborators/invite/remove/accept/decline endpoints
- [x] NOTE: full project sync LANDED 2026-12-17 — see task 8.

### 8. App: full project sync (push/pull) — DONE 2026-12-17
- [x] `ProjectSyncStore` (Support/ProjectSyncStore.swift): links local
      UUID ↔ API id in UserDefaults ("sync.remoteID.<uuid>"); push sends
      flat columns + full `payload` blob (template + entities as JSON);
      pull replaces local project + entities and records a COLLABORATOR
      change in the ChangeTracker when content differs.
- [x] `ProjectSyncView` (Views/ProjectSyncView.swift): "Project Sync…" in
      the sidebar ellipsis menu. Push Current / Push All / Pull All,
      per-project push + pull buttons, synced/local-only badges, remote
      list with refresh.
- [x] APIClient: `project(token:id:)` single fetch (includes payload);
      `APIProject.payload` decoded via type-erased `AnyJSON`.
- [x] CollaboratorsView now resolves the REAL project id via the sync
      store (was hardcoded id 0); shows "push first" hint when unlinked.
- [x] Sidebar menu: "Push to CreateIT" appears for linked projects.
- [x] Auto-poll: `ProjectSyncStore.startPolling()` checks every 30s for
      remote changes + invitations (cheap — list only, no payload).
- [x] Green/red sync light in the sidebar header (green = in sync, red =
      collaborator changed something; tap opens the diff review).

### 9. App: collaborate flow + live diff — DONE 2026-12-17
- [x] API: `GET /api/invitations` (pending invites for the signed-in user);
      `projects` index now eager-loads `owner` + `collaborated_by`.
      DEPLOYED + verified live (401 unauth, 200 + data with token).
- [x] API fix: unauthenticated /api/* calls returned 500 "Route [login] not
      defined" — added `redirectGuestsTo(null for api/*)` + a renderable
      401 in bootstrap/app.php. (Server CLI php is 8.0 but web is 8.3;
      caches cleared by deleting bootstrap/cache/{services,packages}.php.)
- [x] `CollaborateView`: invite by email, list collaborators w/ status,
      accept/decline invitations addressed to me. "Collaborate…" in the
      sidebar ellipsis menu.
- [x] `ChangeDiffView`: old content struck through in RED, new in GREEN —
      title/logline/plot/genres/beats. "Keep Mine" (mark seen) or
      "Accept Their Changes" (pull). Opens from the red sync light.
- [x] `ProjectSyncStore`: invitations list, accept/decline, checkForRemote-
      Changes() (red-light set), startPolling/stopPolling, markSeen.
- [x] APIClient: `invitations(token:)`, `APIProject.owner` + `.collaboratedBy`,
      `APIOwner`, top-level `APICollaborator` (+ typealias for back-compat).
- [ ] NOTE: server deploy helpers left in public/ (routecheck.php, dbcheck.php,
      mkuser.php) — delete when done. Server CLI php = 8.0 (web = 8.3), so
      `php artisan` over SSH fails; use the web helpers or SFTP rm instead.

### 6. Build, bump, upload — DONE 2026-12-17
- [x] xcodegen generate → bump build (3) → clean build → create_dmg.sh (v4.0b3)
- [x] git commit/tag/push → gh release create (v4.0b3 published)

### 7. App: change tracking (local + collaborator updates) — BUILT 2026-12-17
- [x] `ChangeTracker` (Support/ChangeTracker.swift): per-project baseline
      snapshots; every save that differs records a `ChangeRecord` with a
      diff summary ("Plot updated · 3 beats edited"); persisted in UserDefaults.
- [x] `ChangeHistoryView` (Views/ChangeHistoryView.swift): list of all
      pending changes with Revert (current state saved first so revert is
      undoable), "Clear Changes" (empties list, keeps baseline), and
      "Lock In" (current state becomes baseline + clears list — SAFE).
- [x] Sidebar: clock badge with pending count + per-project pencil badge;
      "Change History…" in the ellipsis menu.
- [x] Collaborator-sourced changes tagged `COLLABORATOR` (purple badge);
      `recordCollaboratorUpdate()` ready for when live project sync lands.
- [ ] NOTE: collaborator detection is wired but full project sync (pull
      from API) is still stubbed — task 5's open item. When sync lands,
      call `changeTracker.recordCollaboratorUpdate(for:)` after pulling.

## Notes
- Eventually online storage + collaboration become fee'd options; free for now.
- Release flow: `xcodegen generate` → sed pbxproj versions → `xcodebuild clean build` → `bash scripts/create_dmg.sh` → commit/tag → `git pull --rebase` → push → `gh release create` (GH_TOKEN from `security find-internet-password -s github.com -w`).
- SFTP auth flakiness: retry each command 2-3× on "Permission denied".
- Server has no composer/ssh shell — deploy by SFTP `put` + a `public/*.php?key=1776` helper for artisan commands.
- Gotcha: SMTP mailer writes NOTHING to laravel.log on success — absence of log entries ≠ failure. Use a sendtest.php helper to verify.
- Gotcha: `register/confirm` requires `password_confirmation` field (Laravel confirmed rule).

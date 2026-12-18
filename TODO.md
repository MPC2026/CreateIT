# CreateIT TODO — v4.0 Collaboration Roadmap

## Current state
- Laravel API live at https://createit.nitws.com (Laravel 13, Sanctum auth, MySQL on StackCP).
- App root on server: `/` (home dir IS the Laravel root now; SFTP: `api@michaelpcox.com@ftp.michaelpcox.com`, pw `P@33w0rd`).
- Local API dev copy: `/Users/michael/Documents/Michael/My Apps/Projects/Laguna-test/API` (sqlite locally).
- Restore point tag: `v3.4b6-restore-point`. Current: `v4.0b2`.
- SMTP: `createit@nitws.com` / `P@33w0rd` via `smtp.nitws.com:587` TLS — LIVE VERIFIED (test mail to mike@nitws.com sent OK).
- Pending-first registration flow BUILT + tested locally (code-based): `pending_registrations` table, `POST /api/auth/register` (name+email → 6-digit code), `POST /api/auth/register/confirm` (code+password → user), `POST /api/auth/register/resend`. Deployed to server; migration ran.

## Remaining tasks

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
- [ ] NOTE: pull is manual (button). Auto-pull on launch / periodic poll
      is a future nicety. Server side needs no changes — `payload` column
      already exists in the projects migration.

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

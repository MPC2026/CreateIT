# CreateIT server files (Laravel API — collaboration v3)

Everything the macOS app's collaboration backend needs lives in this folder.
The local mirror of the full Laravel app is at
`~/Documents/Michael/My Apps/Projects/Laguna-test/API` — this folder holds
only the files that change for the Collaboration v3 (server-truth notes) work.

## Server layout (CONFIRMED, 2026-12-21)

https://createit.nitws.com is served from `/createitAPI` (document root =
`/createitAPI/public`). The Laravel folders at the SFTP home root are NOT
the live site. `.vscode/sftp.json` remotePath is `/createitAPI`, so
uploading `server/` maps directly into the live install.

## Files here → where they go on the server (remotePath `/createitAPI`)

| Local (this folder)              | Server path                                  |
|----------------------------------|----------------------------------------------|
| `app/Models/ProjectNote.php`     | `app/Models/ProjectNote.php`                 |
| `app/Models/Project.php`         | `app/Models/Project.php` (overwrites)        |
| `app/Http/Controllers/Api/ProjectNoteController.php` | `app/Http/Controllers/Api/ProjectNoteController.php` |
| `database/migrations/2026_12_21_000001_create_project_notes_table.php` | `database/migrations/` |
| `routes/api.php`                 | `routes/api.php` (overwrites)                |
| `migratepanel.php`               | `public/migratepanel.php` (NOTE: public/ on server) |

## Deploy (VS Code SFTP extension)

`.vscode/sftp.json` in the project root is configured for host
`ftp.michaelpcox.com`, user `api@michaelpcox.com`, remotePath `/` (home =
Laravel root). Use "SFTP: Upload Folder" on `server/` — but remember
`migratepanel.php` must land in the server's `public/` directory, not the root.

## After upload

1. Clear caches: delete `bootstrap/cache/services.php` and
   `bootstrap/cache/packages.php` on the server (server CLI php is 8.0,
   web is 8.3 — `php artisan` over SSH fails).
2. Open `https://createit.nitws.com/migratepanel.php`, passcode `5150`,
   click **Run Migrations**, confirm `project_notes ✔ exists`.
3. Delete `migratepanel.php` from the server when done.
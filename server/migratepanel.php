<?php
// CreateIT migration helper panel.
// Access: https://createit.nitws.com/migratepanel.php  (passcode required)
//
// Actions: run pending migrations, show applied/pending status, verify the
// project_notes table exists.

const PASSCODE = '5150';

$unlocked = false;
$error = null;
$output = null;      // ['exit' => int, 'log' => string]
$status = null;      // project_notes table check
$migList = null;     // ['applied' => [...], 'pending' => [...]]

if ($_SERVER['REQUEST_METHOD'] === 'POST' && ($_POST['passcode'] ?? '') !== '') {
    if (hash_equals(PASSCODE, (string) $_POST['passcode'])) {
        $unlocked = true;
        $action = $_POST['action'] ?? '';

        // Every Laravel interaction is wrapped so a bootstrap/DB failure
        // shows a readable message instead of a bare 500.
        try {
            require __DIR__ . '/../vendor/autoload.php';
            $app = require_once __DIR__ . '/../bootstrap/app.php';
            $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

            if ($action === 'migrate') {
                $exitCode = Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]);
                $output = ['exit' => $exitCode, 'log' => Illuminate\Support\Facades\Artisan::output()];
            } elseif ($action === 'migrate-fresh-rollback') {
                // Roll back the last batch, then migrate again.
                $rollback = Illuminate\Support\Facades\Artisan::call('migrate:rollback', ['--force' => true]);
                $log = Illuminate\Support\Facades\Artisan::output();
                $migrate = Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]);
                $output = ['exit' => $migrate, 'log' => $log . "\n" . Illuminate\Support\Facades\Artisan::output(), 'rollback_exit' => $rollback];
            }

            // Applied vs pending migration lists (ground truth from the DB).
            $appliedRows = Illuminate\Support\Facades\DB::table('migrations')->orderBy('id')->get(['migration', 'batch']);
            $appliedNames = $appliedRows->pluck('migration')->all();
            $applied = $appliedRows->map(fn ($m) => $m->migration . '  (batch ' . $m->batch . ')')->all();

            $files = glob(__DIR__ . '/../database/migrations/*.php') ?: [];
            $pending = [];
            foreach ($files as $file) {
                $name = basename($file, '.php');
                if (! in_array($name, $appliedNames)) {
                    $pending[] = $name;
                }
            }
            $migList = ['applied' => $applied, 'pending' => $pending];

            // project_notes table check.
            try {
                $columns = Illuminate\Support\Facades\Schema::getColumnListing('project_notes');
                $status = ['table' => 'project_notes', 'exists' => true, 'columns' => $columns];
            } catch (\Throwable $e) {
                $status = ['table' => 'project_notes', 'exists' => false, 'error' => $e->getMessage()];
            }
        } catch (\Throwable $e) {
            $error = 'Laravel bootstrap failed: ' . get_class($e) . ': ' . $e->getMessage()
                   . ' @ ' . basename($e->getFile()) . ':' . $e->getLine();
        }
    } else {
        $error = 'Wrong passcode.';
    }
}
?>
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<title>CreateIT Migration Panel</title>
<style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
           background: #111418; color: #e8eaed; max-width: 760px; margin: 40px auto; padding: 0 16px; }
    h1 { font-size: 20px; }
    .card { background: #1b2027; border: 1px solid #2c333d; border-radius: 12px; padding: 18px; margin: 14px 0; }
    input[type=password] { padding: 8px 10px; border-radius: 8px; border: 1px solid #3a424d;
                           background: #12161b; color: #e8eaed; font-size: 15px; }
    button { padding: 8px 14px; border-radius: 8px; border: 0; background: #2f6feb; color: #fff;
             font-size: 14px; font-weight: 600; cursor: pointer; }
    button.warn { background: #b3541e; }
    button.ghost { background: #333b46; }
    pre { background: #0c0f13; border: 1px solid #2c333d; border-radius: 8px; padding: 12px;
          overflow-x: auto; font-size: 12px; line-height: 1.5; white-space: pre-wrap; }
    .err { color: #ff8080; }
    .ok { color: #6fdb8f; }
    .warn { color: #ffb454; }
    .muted { color: #8b94a1; font-size: 13px; }
    form { display: inline-block; margin-right: 8px; }
    ul { margin: 6px 0; padding-left: 20px; }
    li { font-size: 13px; margin: 2px 0; }
</style>
</head>
<body>
<h1>CreateIT — Migration Panel</h1>

<?php if (! $unlocked): ?>
    <div class="card">
        <form method="post">
            <input type="hidden" name="action" value="status">
            <input type="password" name="passcode" placeholder="Passcode" autofocus>
            <button type="submit">Unlock</button>
        </form>
        <?php if ($error): ?><p class="err"><?= htmlspecialchars($error) ?></p><?php endif; ?>
    </div>
<?php else: ?>

    <div class="card">
        <form method="post">
            <input type="hidden" name="passcode" value="<?= htmlspecialchars(PASSCODE) ?>">
            <input type="hidden" name="action" value="migrate">
            <button type="submit">▶ Run Migrations</button>
        </form>
        <form method="post">
            <input type="hidden" name="passcode" value="<?= htmlspecialchars(PASSCODE) ?>">
            <input type="hidden" name="action" value="status">
            <button type="submit" class="ghost">Status Only</button>
        </form>
        <form method="post" onsubmit="return confirm('Roll back the last batch and re-migrate?');">
            <input type="hidden" name="passcode" value="<?= htmlspecialchars(PASSCODE) ?>">
            <input type="hidden" name="action" value="migrate-fresh-rollback">
            <button type="submit" class="warn">Rollback + Re-migrate</button>
        </form>
    </div>

    <?php if ($migList): ?>
        <div class="card">
            <b>Migrations</b>
            <?php if (empty($migList['pending'])): ?>
                <p class="ok">✔ All migrations applied — nothing pending.</p>
            <?php else: ?>
                <p class="warn">⚠ <?= count($migList['pending']) ?> pending — click "Run Migrations".</p>
                <ul><?php foreach ($migList['pending'] as $p): ?><li class="warn"><?= htmlspecialchars($p) ?></li><?php endforeach; ?></ul>
            <?php endif; ?>
            <p class="muted" style="margin-top:10px;">Applied (<?= count($migList['applied']) ?>):</p>
            <ul><?php foreach ($migList['applied'] as $a): ?><li class="muted"><?= htmlspecialchars($a) ?></li><?php endforeach; ?></ul>
        </div>
    <?php endif; ?>

    <?php if ($status): ?>
        <div class="card">
            <b>Table check: <?= htmlspecialchars($status['table']) ?></b>
            <?php if ($status['exists']): ?>
                <p class="ok">✔ exists</p>
                <pre><?= htmlspecialchars(implode(', ', $status['columns'])) ?></pre>
            <?php else: ?>
                <p class="err">✘ missing — run migrations</p>
            <?php endif; ?>
        </div>
    <?php endif; ?>

    <?php if ($output): ?>
        <div class="card">
            <b>Migration output</b>
            <p class="muted">exit code:
                <span class="<?= $output['exit'] === 0 ? 'ok' : 'err' ?>"><?= (int) $output['exit'] ?></span>
                <?php if (isset($output['rollback_exit'])): ?>
                    · rollback exit: <?= (int) $output['rollback_exit'] ?>
                <?php endif; ?>
            </p>
            <pre><?= htmlspecialchars($output['log'] !== '' ? $output['log'] : '(no output — command ran silently)') ?></pre>
        </div>
    <?php endif; ?>

    <p class="muted"><a href="migratepanel.php" style="color:#8b94a1;">Reset panel</a> · Delete this file from the server when done.</p>
<?php endif; ?>
</body>
</html>
# deploy — bring the live characters up to date (stage 1: brains)

`deploy.py` reloads the brains of the live characters whenever `origin/main` moves,
so a merge reaches the characters without anyone hand-running `wb ctl` per name.
Stage 1 reloads brains only. Building and restarting clients is stage 2 and is not
part of this program.

Python 3, standard library only. Nothing realm-specific is in the committed files:
the live checkout, the `wb` binary, the open-world map ids, the rosters, the
characters this must never touch, and the log/result/hold/state paths all come from
a config file. Copy `config.example.json` somewhere uncommitted, fill it in, and run:

    python3 tools/deploy/deploy.py --config /path/to/your-config.json          # real run
    python3 tools/deploy/deploy.py --config /path/to/your-config.json --dry-run # report only

## What one run does

1. **Hold file.** While the hold file exists, the program does nothing at all.
2. **Fetch and compare.** `git fetch origin`; read where `origin/main` is and where
   the live checkout is.
3. **Rolled-back guard.** If `origin/main` is still the commit a previous run rolled
   back, the program does not redeploy it — it reports and waits for a fix.
4. **Fast-forward.** If the checkout is behind, `git merge --ff-only origin/main`.
   If it cannot fast-forward (diverged or dirty), the program stops and reports.
5. **Who is out of date.** `wb discover` lists the characters; each open-world,
   non-excluded character is asked for `files_changed_on_disk`. If the brains did not
   change and nobody is out of date, there is nothing to load and the run ends.
6. **Check suite.** `dev/brain-checks/run.sh examples/brains` runs in the checkout.
   If it fails, nothing is loaded and the run reports it.
7. **Errors before.** Each character about to be reloaded has its `lua_errors` read.
8. **Reload.** The out-of-date open-world characters are reloaded with
   `wb ctl <name> brain reload`, a few at a time (`parallel`), each with a timeout
   (`reload_timeout`). `brain use` is never used — it wipes the character's memory.
   Anyone inside a dungeon, raid or battleground (a map outside `open_world_maps`)
   is **deferred**: a later round retries them until everyone has the change.
9. **Errors after, maybe roll back.** `lua_errors` and `files_changed_on_disk` are
   read again. If more than `error_threshold` characters gained new errors, the
   checkout is reset to the commit before and the characters are reloaded; the run
   reports which commit was rolled back and one example error.
10. **Log and result.** One line is appended to the log, and the result file Maiev
    reads is written: commit, how many loaded, how many still waiting, how many
    deferred, new errors, and whether it rolled back.

## Characters this never touches

`excluded_characters` (names) and `excluded_groups` (every member of
`local/roster-<group>.json`) are never reloaded, whatever map they are on. Keep the
frozen experiment, the raid roster, dungeon parties and the owner's own companions in
that list in your uncommitted config.

## Config keys

| key | meaning |
|-----|---------|
| `live_checkout` | the checkout the characters run from (required) |
| `wb` | the `wb` binary, relative to `live_checkout` or absolute (required) |
| `brains_prefix` | paths that count as a brains change (default `examples/brains/`) |
| `check_suite` | command run before loading (default the brain-checks runner) |
| `open_world_maps` | map ids that mean "outside"; anyone else is deferred |
| `roster_dir` | where `roster-<group>.json` live (default `local`) |
| `excluded_characters` | names never touched |
| `excluded_groups` | groups whose members are never touched |
| `parallel` | how many reloads run at once |
| `reload_timeout` | seconds each reload may take |
| `error_threshold` | roll back when more than this many gain new errors |
| `log` / `result` / `hold` / `state` | where the log, result, hold and state files are |

## Checks

The decisions that do not need `wb`, git or the realm — what counts as a brains
change, who may be loaded, how errors are compared, when to roll back, who is still
waiting — are tested by `check.py`:

    python3 tools/deploy/check.py

Exit code 0 means all passed.

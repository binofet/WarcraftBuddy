#!/usr/bin/env python3
"""deploy.py — bring the live characters up to date with origin/main.

Stage 1 of the deploy program (job 9): brain reload only. Building and restarting
clients is stage 2 and is not here. Python 3, standard library only.

Nothing realm-specific is hardcoded so this file can live in a public repository:
the live checkout path, the wb binary, the brains prefix, the open-world map ids,
the rosters, the characters and groups this program must never touch, the log and
result files and the hold file all come from a config file. See config.example.json.

One run does, in order:

  1. honour the hold file — while it exists, do nothing at all;
  2. fetch origin and read where origin/main is and where the live checkout is;
  3. if a rolled-back commit is still where origin/main is, do not redeploy it;
  4. fast-forward the live checkout — if it cannot fast-forward, stop and report;
  5. work out who is out of date with the checkout (files_changed_on_disk != 0);
     if the brains did not change and nobody is out of date, there is nothing to load;
  6. run the check suite — if it fails, load nothing and report;
  7. read each character's lua_errors before loading;
  8. reload the open-world characters that are out of date, a few at a time, each
     with a timeout, never `brain use` (it wipes memory); anyone inside an instance
     or battleground is deferred to a later round;
  9. read lua_errors and files_changed_on_disk again; if more than a few characters
     gained new errors, put the checkout back to the commit before and reload;
 10. append one line to the log and write the result file Maiev reads.

Run it with --dry-run to report what it would do without changing anything.
"""

import argparse
import json
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

# --------------------------------------------------------------------------
# Pure helpers. No I/O, no wb, no git — check.py exercises these directly.
# --------------------------------------------------------------------------

def brains_changed(changed_paths, prefix):
    """True when any path a commit touched is under the brains prefix.

    changed_paths is the list of paths git reported (already filtered to the
    commit range); prefix is e.g. "examples/brains/".
    """
    return any(str(p).startswith(prefix) for p in changed_paths)


def classify(records, open_world_maps, excluded):
    """Split wb discover records into (loadable, deferred, skipped).

    loadable — on an open-world map and not excluded: reload now.
    deferred — not excluded but on some other map (a dungeon, raid or battleground):
               cannot be reloaded while inside, so a later round retries them.
    skipped  — excluded (never touched) or carrying no name.

    open_world_maps is a set/collection of map ids; excluded is a set of names.
    """
    open_maps = set(open_world_maps)
    loadable, deferred, skipped = [], [], []
    for rec in records:
        name = rec.get("character") or rec.get("name")
        if not name:
            continue
        if name in excluded:
            skipped.append(name)
        elif rec.get("map") in open_maps:
            loadable.append(name)
        else:
            deferred.append(name)
    return loadable, deferred, skipped


def new_errors(before, after):
    """Characters whose lua_errors count grew between two readings.

    before and after are dicts mapping name -> int. Returns a list of
    (name, before, after) tuples, only for characters that gained at least one
    new error. A character missing from `after` is not counted (it was not read).
    """
    out = []
    for name, b in before.items():
        a = after.get(name)
        if a is not None and a > b:
            out.append((name, b, a))
    return out


def should_rollback(gained, threshold):
    """Roll back when more than `threshold` characters gained new errors.

    `gained` is the list from new_errors(). The owner said "more than a few";
    the number itself lives in the config (error_threshold), not in this code.
    """
    return len(gained) > threshold


def still_waiting(loadable_after, deferred):
    """How many characters do not have the new code yet.

    loadable_after maps name -> files_changed_on_disk for the characters we tried
    to reload; those still != 0 are waiting, and everyone deferred (inside an
    instance) is waiting too. Returns (waiting_names, waiting_count).
    """
    waiting = [n for n, changed in loadable_after.items() if changed != 0]
    waiting.extend(deferred)
    return waiting, len(waiting)


# --------------------------------------------------------------------------
# Config
# --------------------------------------------------------------------------

DEFAULTS = {
    "brains_prefix": "examples/brains/",
    "check_suite": ["dev/brain-checks/run.sh", "examples/brains"],
    "open_world_maps": [0, 1, 530, 571],
    "roster_dir": "local",
    "excluded_characters": [],
    "excluded_groups": [],
    "parallel": 6,
    "reload_timeout": 20,
    "error_threshold": 3,
    "log": "local/ops/deploy.log",
    "result": "local/ops/deploy-result.json",
    "hold": "local/ops/HOLD",
    "state": "local/ops/deploy-state.json",
}


def load_config(path):
    """Read the config file and fill in defaults. Raises if it cannot be read."""
    with open(path) as fh:
        cfg = json.load(fh)
    merged = dict(DEFAULTS)
    merged.update(cfg)
    for key in ("live_checkout", "wb"):
        if not merged.get(key):
            raise SystemExit("config: missing required key %r" % key)
    return merged


def abspath(live, path):
    """Resolve a config path against the live checkout when it is relative."""
    if os.path.isabs(path):
        return path
    return os.path.join(live, path)


# --------------------------------------------------------------------------
# git
# --------------------------------------------------------------------------

def git(live, *args, **kw):
    """Run a git command in the live checkout; return (returncode, stdout)."""
    proc = subprocess.run(["git", "-C", live] + list(args),
                          capture_output=True, text=True, **kw)
    return proc.returncode, proc.stdout.strip()


def git_head(live):
    return git(live, "rev-parse", "HEAD")[1]


def git_origin_main(live):
    return git(live, "rev-parse", "origin/main")[1]


def git_diff_names(live, old, new):
    rc, out = git(live, "diff", "--name-only", old, new)
    return [p for p in out.splitlines() if p] if rc == 0 else []


def git_fast_forward(live):
    """Fast-forward the live checkout to origin/main. True when it moved or was
    already there; False when it cannot fast-forward (diverged or dirty)."""
    rc, _ = git(live, "merge", "--ff-only", "origin/main")
    return rc == 0


def git_reset_hard(live, sha):
    rc, _ = git(live, "reset", "--hard", sha)
    return rc == 0


# --------------------------------------------------------------------------
# wb (read-only discovery and reload; never `brain use`)
# --------------------------------------------------------------------------

def wb_discover(live, wb, timeout=30):
    """Run `wb discover`; return a list of record dicts. Empty when wb cannot run."""
    try:
        proc = subprocess.run([wb, "discover"], cwd=live,
                              capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if proc.returncode != 0:
        return None
    records = []
    for line in proc.stdout.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            records.append(json.loads(line))
        except json.JSONDecodeError:
            continue
    return records


def _parse_kv(text):
    """Parse `key=value` lines into a dict of strings."""
    out = {}
    for line in text.splitlines():
        if "=" in line:
            k, _, v = line.partition("=")
            out[k.strip()] = v.strip()
    return out


def wb_brain(live, wb, name, timeout=20):
    """Read `wb ctl <name> brain`; return a dict of its key=value fields, or None."""
    try:
        proc = subprocess.run([wb, "ctl", name, "brain"], cwd=live,
                              capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if proc.returncode != 0:
        return None
    return _parse_kv(proc.stdout)


def wb_reload(live, wb, name, timeout):
    """Reload one character's brain. Returns (ok, detail)."""
    try:
        proc = subprocess.run([wb, "ctl", name, "brain", "reload"], cwd=live,
                              capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return False, "timeout after %ss" % timeout
    except OSError as exc:
        return False, str(exc)
    if proc.returncode != 0:
        return False, (proc.stderr or proc.stdout).strip()[:200]
    return True, "reloaded"


def read_lua_errors(live, wb, names):
    """Map name -> int lua_errors for the given characters. Missing reads are 0."""
    out = {}
    for name in names:
        fields = wb_brain(live, wb, name)
        val = 0
        if fields:
            try:
                val = int(fields.get("lua_errors", "0"))
            except ValueError:
                val = 0
        out[name] = val
    return out


def read_changed_on_disk(live, wb, names):
    """Map name -> int files_changed_on_disk for the given characters."""
    out = {}
    for name in names:
        fields = wb_brain(live, wb, name)
        val = -1
        if fields:
            try:
                val = int(fields.get("files_changed_on_disk", "-1"))
            except ValueError:
                val = -1
        out[name] = val
    return out


# --------------------------------------------------------------------------
# rosters and exclusions
# --------------------------------------------------------------------------

def roster_names(live, cfg, group):
    """Names in local/roster-<group>.json, or [] when the file is absent."""
    path = abspath(live, cfg["roster_dir"])
    path = os.path.join(path, "roster-%s.json" % group)
    try:
        with open(path) as fh:
            data = json.load(fh)
    except (OSError, json.JSONDecodeError):
        return []
    names = []
    for entry in data if isinstance(data, list) else []:
        if isinstance(entry, dict):
            nm = entry.get("name")
            if nm:
                names.append(nm)
    return names


def excluded_set(live, cfg):
    """The set of characters this program must never touch: the listed names plus
    every member of the listed groups."""
    excluded = set(cfg.get("excluded_characters") or [])
    for group in cfg.get("excluded_groups") or []:
        excluded.update(roster_names(live, cfg, group))
    return excluded


# --------------------------------------------------------------------------
# check suite
# --------------------------------------------------------------------------

def run_check_suite(live, cfg, timeout=1800):
    """Run the check suite in the live checkout. Returns (passed, tail)."""
    cmd = cfg["check_suite"]
    if isinstance(cmd, str):
        cmd = cmd.split()
    try:
        proc = subprocess.run(cmd, cwd=live, capture_output=True,
                              text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return False, "could not run suite: %s" % exc
    tail = (proc.stdout or "").strip().splitlines()[-1:] or [""]
    return proc.returncode == 0, tail[0]


# --------------------------------------------------------------------------
# state (so a rolled-back commit is not redeployed while it sits at origin/main)
# --------------------------------------------------------------------------

def read_state(live, cfg):
    path = abspath(live, cfg["state"])
    try:
        with open(path) as fh:
            return json.load(fh)
    except (OSError, json.JSONDecodeError):
        return {}


def write_state(live, cfg, state):
    path = abspath(live, cfg["state"])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        json.dump(state, fh, indent=2, sort_keys=True)


# --------------------------------------------------------------------------
# reporting
# --------------------------------------------------------------------------

def append_log(live, cfg, line):
    path = abspath(live, cfg["log"])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "a") as fh:
        fh.write(line.rstrip("\n") + "\n")


def write_result(live, cfg, result):
    path = abspath(live, cfg["result"])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        json.dump(result, fh, indent=2, sort_keys=True)


# --------------------------------------------------------------------------
# main
# --------------------------------------------------------------------------

def main(argv=None):
    ap = argparse.ArgumentParser(description="deploy brains to the live characters")
    ap.add_argument("--config", required=True, help="path to the config file (JSON)")
    ap.add_argument("--dry-run", action="store_true",
                    help="report what would happen; change nothing")
    args = ap.parse_args(argv)

    cfg = load_config(args.config)
    live = cfg["live_checkout"]
    wb = abspath(live, cfg["wb"])
    dry = args.dry_run

    # 1. hold file
    hold = abspath(live, cfg["hold"])
    if os.path.exists(hold):
        report = {"action": "held", "hold": hold, "ts": int(time.time())}
        if not dry:
            write_result(live, cfg, report)
        print("held: %s exists; doing nothing" % hold)
        return 0

    # 2. where is origin/main, where is the checkout
    git(live, "fetch", "origin", "--quiet")
    old = git_head(live)
    new = git_origin_main(live)
    behind = old != new

    # 3. do not redeploy a commit we rolled back
    state = read_state(live, cfg)
    rolled_back = state.get("rolled_back")
    if rolled_back and new == rolled_back:
        msg = ("origin/main is %s, the commit this program rolled back; not "
               "redeploying it — fix the commit or clear the state file" % new[:9])
        print(msg)
        if not dry:
            write_result(live, cfg, {"action": "rolled-back-guard", "commit": new,
                                     "ts": int(time.time()), "note": msg})
        return 0

    changed = git_diff_names(live, old, new) if behind else []
    brains = brains_changed(changed, cfg["brains_prefix"])

    print("live=%s origin/main=%s%s" % (old[:9], new[:9],
          "" if behind else " (up to date)"))
    if behind:
        print("commits behind: yes; brains changed: %s" % brains)

    # 4. fast-forward (only when not dry)
    if behind and not dry:
        if not git_fast_forward(live):
            msg = "cannot fast-forward the live checkout to origin/main; stopped"
            print(msg)
            write_result(live, cfg, {"action": "ff-failed", "commit": new,
                                     "ts": int(time.time()), "note": msg})
            return 1
    elif behind and dry:
        print("would fast-forward the live checkout to %s" % new[:9])

    # 5. who is out of date
    records = wb_discover(live, wb)
    if records is None:
        msg = ("wb did not run or the realm is unreachable; cannot enumerate "
               "characters")
        print(msg)
        if dry:
            print("would run the check suite and reload the open-world, non-excluded "
                  "characters that are out of date; cannot list them while wb is "
                  "unreachable")
            return 0
        write_result(live, cfg, {"action": "discover-failed", "commit": new,
                                 "ts": int(time.time()), "note": msg})
        return 1

    excluded = excluded_set(live, cfg)
    loadable, deferred, skipped = classify(records, cfg["open_world_maps"], excluded)

    changed_now = read_changed_on_disk(live, wb, loadable)
    waiting = [n for n in loadable if changed_now.get(n, -1) != 0]

    if not brains and not waiting:
        msg = "no brains change and every open-world character is in sync; nothing to load"
        print(msg)
        if not dry:
            write_result(live, cfg, {"action": "nothing-to-load", "commit": new,
                                     "ts": int(time.time()), "note": msg})
        return 0

    print("loadable(open-world, not excluded)=%d deferred(inside)=%d skipped(excluded)=%d"
          % (len(loadable), len(deferred), len(skipped)))
    print("out of date and loadable now: %d" % len(waiting))

    if dry:
        print("would run the check suite, then reload %d character(s): %s"
              % (len(waiting), ", ".join(waiting[:12]) + ("..." if len(waiting) > 12 else "")))
        print("would defer %d inside-instance character(s) to a later round" % len(deferred))
        return 0

    # 6. check suite — load nothing if it fails
    passed, tail = run_check_suite(live, cfg)
    if not passed:
        msg = "check suite failed; loaded nothing: %s" % tail
        print(msg)
        write_result(live, cfg, {"action": "suite-failed", "commit": new,
                                 "ts": int(time.time()), "note": msg})
        return 1
    print("check suite passed: %s" % tail)

    # 7. lua_errors before
    before = read_lua_errors(live, wb, waiting)

    # 8. reload, a few at a time, each with a timeout
    parallel = max(1, int(cfg["parallel"]))
    timeout = int(cfg["reload_timeout"])
    reload_results = {}
    with ThreadPoolExecutor(max_workers=parallel) as pool:
        futures = {pool.submit(wb_reload, live, wb, name, timeout): name for name in waiting}
        for fut, name in futures.items():
            reload_results[name] = fut.result()
    ok = sum(1 for _, (good, _) in reload_results.items() if good)
    print("reloaded %d/%d" % (ok, len(waiting)))

    # 9. read after; compare errors; maybe roll back
    after_errors = read_lua_errors(live, wb, waiting)
    after_changed = read_changed_on_disk(live, wb, waiting)
    gained = new_errors(before, after_errors)
    waiting_names, waiting_count = still_waiting(after_changed, deferred)

    rolled_back_to = None
    example_error = None
    if should_rollback(gained, int(cfg["error_threshold"])):
        example_error = "%s: lua_errors %d -> %d" % gained[0]
        msg = ("%d characters gained new errors; rolling the checkout back to %s and "
               "reloading. example: %s" % (len(gained), old[:9], example_error))
        print(msg)
        if git_reset_hard(live, old):
            before2 = read_lua_errors(live, wb, waiting)
            with ThreadPoolExecutor(max_workers=parallel) as pool:
                list(pool.map(lambda n: wb_reload(live, wb, n, timeout), waiting))
            after2 = read_lua_errors(live, wb, waiting)
            still2, count2 = still_waiting(read_changed_on_disk(live, wb, waiting), deferred)
            write_state(live, cfg, {"rolled_back": new, "ts": int(time.time())})
            rolled_back_to = old
            result = {"action": "rolled-back", "commit": new, "rolled_back_to": old,
                      "example_error": example_error, "loaded": ok, "still_waiting": count2,
                      "deferred": len(deferred), "new_errors": len(gained),
                      "ts": int(time.time())}
        else:
            msg = "rollback failed: could not reset the checkout to %s" % old[:9]
            print(msg)
            result = {"action": "rollback-failed", "commit": new, "ts": int(time.time()),
                      "note": msg}
    else:
        write_state(live, cfg, {"rolled_back": None, "ts": int(time.time())})
        result = {"action": "deployed", "commit": new, "loaded": ok,
                  "still_waiting": waiting_count, "deferred": len(deferred),
                  "skipped": len(skipped), "new_errors": len(gained),
                  "rolled_back": False, "ts": int(time.time())}

    # 10. log + result
    line = "%s commit=%s brains=%s loaded=%d still_waiting=%d deferred=%d new_errors=%d rolled_back=%s" % (
        time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime()), new[:9], brains,
        result.get("loaded", 0), result.get("still_waiting", 0),
        result.get("deferred", 0), result.get("new_errors", 0),
        result.get("rolled_back", False))
    append_log(live, cfg, line)
    write_result(live, cfg, result)
    print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())

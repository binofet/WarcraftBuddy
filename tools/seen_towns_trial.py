#!/usr/bin/env python3
"""The trial of "seen towns last" (examples/brains/world/life.lua): a town by which one of ours saw an enemy player this
hour is never ridden to; on trial it comes last instead. By the newcomers' group names: odd numbers (born3a, born5h ...)
have it on, even numbers have it off.

  seen_towns_trial.py start [--dry-run]                 tells every newcomer its half's word, and prints the time
  seen_towns_trial.py start --swap                      the second day: even numbers have it on, odd numbers off
  seen_towns_trial.py stop [--dry-run]                  all back to the rule
  seen_towns_trial.py measure --start "2026-12-30 09:00"   the figures, once the day is over
  seen_towns_trial.py measure --swap --start "..."       the second day's

The measure, fixed before the trial:
  From whom      each character from its first refusal of the day on. A refusal is the line "no ride to X", which both halves
                 write at the same moment by the same rule (the trial's half with "but for the trial").
  Until when     24 hours after the start: no window of our own choosing.
  What           experience an hour and deaths an hour, a group's sum over its characters' hours in the world.
  Against what   the same groups' same figures in the 24 hours before the start, so that what differed before is taken off.
                 change = (day of the trial) - (day before), one number a group.
  How sure       the groups are shuffled between the halves 10,000 times, Alliance and Horde each by itself: in how many
                 shuffles is the difference of the halves' middle changes at least as large as the one found.
  The verdict    the trial's way is better if its experience rose more than the other half's in all but one in twenty shuffles
                 and its deaths did not rise more in all but one in twenty. Anything else is no verdict, and is said so.
  The second day Run after a "better", right after the first day: its day before is then the first day of the trial, where the
                 halves stood the other way round, so a true gain shows about twice over, and what is one half's own way does not.

Tried on days without a trial (26 to 29 December 2026, 14 starts three hours apart, so days that overlap): never "better";
"worse" twice, for the starts of 26 December at 20:00 and 23:00; else no verdict. The halves' middle
experience then differed by up to 508 an hour, of about 7,000: a smaller gain than that may well go unseen."""
import argparse, collections, datetime as dt, glob, json, os, random, re, statistics, subprocess, sys, time

LINE = re.compile(r"^(\d\d):(\d\d):(\d\d)\.\d+ INF ([A-Z][a-z]+): lua: (.*)")
STAT = re.compile(r"stat level=(\d+) xp=(\d+) .*?deaths=(\d+) .*?ticks=(\d+)")
GROUP = re.compile(r"^born(\d+)([ah])$")
TICKS_AN_HOUR = 14400        # four a second


def half(group, swap=False):
    m = GROUP.match(group)
    return m and ("on" if (int(m[1]) % 2 == 1) != swap else "off")


def dated(lines, last):
    """(time, name, text) of undated log lines, oldest first; `last` is the day of the last one. A clock that falls by over
    half a day has passed midnight; one that falls by less is two threads' lines out of order."""
    rows, day, before = [], 0, None
    for line in lines:
        m = LINE.match(line)
        if not m:
            continue
        s = int(m[1]) * 3600 + int(m[2]) * 60 + int(m[3])
        if before is not None and s < before - 43200:
            day += 1
        elif before is not None and s > before + 43200:      # a line from before midnight, just after it
            day -= 1
        before = s
        rows.append((day, s, m[4], m[5]))
    end = dt.datetime.combine(last, dt.time())
    return [(end - dt.timedelta(days=(rows[-1][0] - d)) + dt.timedelta(seconds=s), n, t) for d, s, n, t in rows]


def rates(rows, start, end):
    """What a group gained and lost an hour from each one's first refusal in [start, end) on, or None with no refusal."""
    since, prev = {}, {}
    xp = deaths = ticks = 0
    for at, name, text in rows:
        if not start <= at < end:
            continue
        if text.startswith("no ride to "):
            since.setdefault(name, at)
            continue
        m = STAT.search(text)
        if not m or name not in since:
            continue
        now = [int(m[i]) for i in (2, 3, 4)]
        old = prev.get(name)
        prev[name] = now
        if old and now[2] >= old[2] and now[0] >= old[0] and now[1] >= old[1]:      # else a restart: counters begin anew
            xp, deaths, ticks = xp + now[0] - old[0], deaths + now[1] - old[1], ticks + now[2] - old[2]
    if not ticks:
        return None
    hours = ticks / TICKS_AN_HOUR
    return {"xp": xp / hours, "deaths": deaths / hours, "who": len(since), "hours": hours}


def shuffled(change, tries=10000, seed=1, swap=False):
    """change: {group: number}. The halves' difference (on - off, of the middle ones), and the share of shuffles in which it is
    at least as large, and at least as small."""
    def diff(on):
        return statistics.median(v for g, v in change.items() if g in on) - statistics.median(v for g, v in change.items() if g not in on)
    on = {g for g in change if half(g, swap) == "on"}
    found, rnd, high, low = diff(on), random.Random(seed), 0, 0
    sides = [[g for g in change if g.endswith(s)] for s in "ah"]
    for _ in range(tries):
        pick = set()
        for side in sides:
            pick |= set(rnd.sample(sorted(side), sum(g in on for g in side)))
        d = diff(pick)
        high, low = high + (d >= found), low + (d <= found)
    return found, high / tries, low / tries


def verdict(xp, deaths):
    """xp, deaths: what shuffled() gave."""
    if xp[0] > 0 and xp[1] <= 0.05 and not (deaths[0] > 0 and deaths[1] <= 0.05):
        return "better: seen towns last"
    if xp[0] < 0 and xp[2] <= 0.05 or deaths[0] > 0 and deaths[1] <= 0.05:
        return "worse: the rule stays"
    return "no verdict: the halves do not differ by more than chance"


def newcomers(root):
    for path in sorted(glob.glob(os.path.join(root, "local", "roster-born*.json"))):
        group = os.path.basename(path)[len("roster-"):-len(".json")]
        if half(group):
            yield group, [row["name"] for row in json.load(open(path))]


def tell(root, word, dry, swap=False):
    told, failed = collections.Counter(), []
    for group, names in newcomers(root):
        say = word or half(group, swap)
        for name in names:
            if not dry and subprocess.run(["timeout", "20", "build/wb", "ctl", name.lower(), "brain", "input", "seen towns last " + say],
                                          cwd=root, capture_output=True).returncode:
                failed.append(name)
            else:
                told[say] += 1
    print(f"{time.strftime('%F %H:%M')} {'would tell' if dry else 'told'} {dict(told)}, no answer {len(failed)}: {' '.join(failed[:20])}")


def measure(root, start, swap=False):
    end, day = start + dt.timedelta(days=1), dt.timedelta(days=1)
    if dt.datetime.now() < end:
        sys.exit(f"The day ends at {end}. Not before: half a day held against a whole one called the halves different with no trial on.")
    change = {"xp": {}, "deaths": {}}
    for group, _ in newcomers(root):
        side = {"a": "alliance", "h": "horde"}[group[-1]]
        path = os.path.join(root, "local", "run", f"{group}-{side}.log")
        if not os.path.exists(path):
            print(f"{group}: no log")
            continue
        found = subprocess.run(["nice", "-n", "19", "grep", "-aE", "stat level=|lua: no ride to ", path], capture_output=True, text=True, errors="replace")
        rows = dated(found.stdout.splitlines(), dt.date.fromtimestamp(os.path.getmtime(path)))
        before, after = rates(rows, start - day, start), rates(rows, start, end)
        if not (before and after):
            print(f"{group}: no refusal in one of the two days: left out")
            continue
        for k in change:
            change[k][group] = after[k] - before[k]
        print(f"{group:8} {half(group, swap):3} refused {before['who']:3} then {after['who']:3}, hours {before['hours']:6.0f} then {after['hours']:6.0f}, "
              f"xp an hour {before['xp']:6.0f} then {after['xp']:6.0f}, deaths an hour {before['deaths']:.2f} then {after['deaths']:.2f}")
    xp, deaths = shuffled(change["xp"], swap=swap), shuffled(change["deaths"], swap=swap)
    print(f"experience an hour: on less off {xp[0]:+.0f}; as large in {xp[1]:.1%} of shuffles, as small in {xp[2]:.1%}")
    print(f"deaths an hour: on less off {deaths[0]:+.3f}; as large in {deaths[1]:.1%} of shuffles, as small in {deaths[2]:.1%}")
    print(verdict(xp, deaths))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("what", choices=("start", "stop", "measure"))
    p.add_argument("--start", type=dt.datetime.fromisoformat)
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--swap", action="store_true", help="the second day: the halves changed over")
    p.add_argument("--root", default=os.getcwd(), help="the live checkout (default: here)")
    a = p.parse_args()
    if a.what == "measure":
        if not a.start:
            sys.exit("measure needs --start, the time that start printed")
        measure(a.root, a.start, a.swap)
    else:
        tell(a.root, None if a.what == "start" else "off", a.dry_run, a.swap)


if __name__ == "__main__":
    main()

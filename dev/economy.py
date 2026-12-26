#!/usr/bin/env python3
"""The artisans' economy, hour by hour, from the clients' logs: the same rows each time.

    dev/economy.py LOGDIR 14 15 [--now]     # one column for 14:00-15:00 and one for 15:00-16:00, today
    dev/economy.py LOGDIR 14:21 15:21       # hours may start at any minute
    dev/economy.py LOGDIR 22 23 --yesterday # after midnight: the hours of the day before

--now adds what only the present shows: goods on offer and the artisans' purses (needs the wb binary in
WB, default build/wb, and the boards under ~/.local/state/wb/kept/board-sellers).
A sale counts when the buyer has the goods and the money is paid (a parcel taken, a trade by hand, a lot bought).
"""
import collections, glob, os, re, statistics, subprocess, sys

LINE = re.compile(rb"^(\d\d):(\d\d):(\d\d)\.\d+ \w+ (\w+): lua: ((?:supply|artisan|market): .*)")
STAMP = re.compile(rb"^(\d\d):(\d\d):(\d\d)\.")
RULES = {
    "ordered": re.compile(r"supply: ordered (?:(\d+) )?(.+?) of (\w+) at (\d+)c"),
    "got": re.compile(r"supply: got (\d+) (.+?) from (\w+) (?:by hand )?for (\d+)c, (-?\d+) minutes"),
    "won": re.compile(r"market: bought (\d+) (.+?) for (\d+)c"),
    "up": re.compile(r"market: put up (\d+) (.+?) for (\d+)c"),
    "gone": re.compile(r"market: sold (\d+) (.+?) for (\d+)c"),
    "back": re.compile(r"market: nobody bought (\d+) (.+?) for"),
    "house": re.compile(r"market: (\d+) lots at the (\w+) house"),
    "no": re.compile(r"supply: \w+ asked for (\d+) (.+?): no, (.+)"),
    "lost": re.compile(r"supply: order of (\d+) (.+?) from (\w+) never came"),
    "posted": re.compile(r"supply: posted (\d+) (.+?) to (\w+) for (\d+)c, (-?\d+) minutes"),
    "made": re.compile(r"artisan: made (?:(\d+) )?(.+?), (\d+) of our own"),
    "node": re.compile(r"artisan: node (.+?): .*taken=([1-9]\d*)"),
    "look": re.compile(r"supply: board (\d+) sellers"),
    "hour": re.compile(r"artisan: hour .*money=(\d+)"),
}


def today(path, back=0):
    """The lines of ours since the last midnight in the file; back=1: those of the day before it."""
    out, before, last = [], [], 0
    with open(path, "rb") as f:
        for raw in f:
            m = STAMP.match(raw)
            if not m:
                continue
            t = int(m[1]) * 3600 + int(m[2]) * 60 + int(m[3])
            if t < last - 6 * 3600:
                out, before = [], out
            last = t
            if b": lua: " in raw:
                m = LINE.match(raw)
                if m:
                    out.append((t, m[4].decode(), m[5].decode(errors="replace")))
    return before if back else out


def count(lines, start):
    h = collections.defaultdict(collections.Counter)
    waits, purse, buyers, sellers = [], {}, set(), collections.Counter()
    for t, who, text in lines:
        if not start <= t < start + 3600:
            continue
        for kind, rule in RULES.items():
            m = rule.match(text)
            if not m:
                continue
            if kind == "got":
                h["sold"][m[2]] += int(m[1])
                h["n"]["copper"] += int(m[4])
                h["n"]["filled"] += 1
                waits.append(int(m[5]))
                buyers.add(who)
                sellers[m[3].capitalize()] += int(m[1])
            elif kind == "won":
                h["sold"][m[2]] += int(m[1])
                h["n"]["copper"] += int(m[3])
                buyers.add(who)
            elif kind in ("up", "gone"):
                h[kind][m[2]] += 1
                h["n"][kind + " copper"] += int(m[3])
            elif kind == "house":
                h["house"][m[2]] = int(m[1])                 # the last word of the hour
            elif kind == "ordered":
                h["asked"][m[2]] += int(m[1] or 1)
                h["n"]["asked"] += 1
            elif kind == "made":
                h["made"][m[2]] += int(m[1] or 1)
            elif kind == "node":
                h["gathered"][m[1]] += 1
            elif kind == "look":
                h["n"]["looks"] += 1
                h["n"]["no seller"] += m[1] == "0"
            elif kind == "hour":
                purse[who] = int(m[1])
            else:
                h["n"][kind] += 1
    return h, waits, purse, buyers, sellers


def few(c, n=4):
    if not c:
        return "0"
    top = ", ".join(f"{k} {v}" for k, v in c.most_common(n))
    return f"{sum(c.values())} ({top}{', ...' if len(c) > n else ''})"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) < 2:
        sys.exit(__doc__)
    starts = [int(a.split(":")[0]) * 3600 + int((a.split(":") + ["0"])[1]) * 60 for a in args[1:]]
    lines = []
    for path in sorted(glob.glob(os.path.join(args[0], "*.log"))):
        if subprocess.run(["grep", "-qam1", ": lua: supply: ", path]).returncode == 0:
            lines += today(path, 1 if "--yesterday" in sys.argv else 0)
    rows = collections.OrderedDict()
    for s in starts:
        h, waits, purse, buyers, sellers = count(lines, s)
        n = h["n"]
        for name, value in (
            ("Made", few(h["made"])), ("Sold and paid", few(h["sold"])), ("Copper between characters", str(n["copper"])),
            ("Orders asked", str(n["asked"])), ("Orders filled", str(n["filled"])), ("Orders refused", str(n["no"])),
            ("Orders never come", str(n["lost"])), ("Parcels posted", str(n["posted"])),
            ("Wait, median (longest)", f"{statistics.median(waits):.0f} min ({max(waits)})" if waits else "-"),
            ("Buyers", str(len(buyers))), ("Sellers", few(sellers)), ("Looked, found no seller", f"{n['no seller']} of {n['looks']}"),
            ("Artisans' purses, median", f"{statistics.median(purse.values()):.0f}c of {len(purse)}" if purse else "-"),
            ("Lots put up at auction", few(h["up"])), ("Lots sold", f"{few(h['gone'])}, {n['gone copper']}c"), ("Lots come back", str(n["back"])),
            ("Lots standing at the house", ", ".join(f"{k} {v}" for k, v in sorted(h["house"].items())) or "not seen"),
            ("Plants and veins", few(h["gathered"])),
        ):
            rows.setdefault(name, []).append(value)
    head = [f"{s // 3600:02d}:{s % 3600 // 60:02d}" for s in starts]
    print("| Hour from | " + " | ".join(head) + " |\n|---" + "|---" * len(head) + "|")
    for name, values in rows.items():
        print(f"| {name} | " + " | ".join(values) + " |")
    if "--now" in sys.argv:
        offer = collections.Counter()
        for path in glob.glob(os.path.expanduser("~/.local/state/wb/kept/board-sellers/*.pub")):
            # One good is one innermost {...}; its fields come in any order (the name was added on 24 Dec,
            # and this line then read nothing for a night).
            for good in re.findall(r"\{([^{}]*)\}", open(path).read()):
                e, n = re.search(r'\["entry"\]=(\d+)', good), re.search(r'\["stock"\]=(\d+)', good)
                name = re.search(r'\["name"\]="([^"]*)"', good)
                if e and n:
                    offer[name[1] if name else "item " + e[1]] += int(n[1])
        print("\nOn offer now:", few(offer, 12))


main()

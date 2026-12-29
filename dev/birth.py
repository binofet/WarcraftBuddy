#!/usr/bin/env python3
"""A child's birth, from the realm's answer to its creation to its first lines in the log.

  dev/birth.py prepare ANSWER alliance|horde [small|strong]
        ANSWER: a file with what `wb create` printed. Draws parents and numbers, keeps the
        draft in BIRTHS and prints both for people to read. Nothing is born yet.
  dev/birth.py place NAME
        At the birth, right before the login: sets the time, puts the draft where the client
        looks for it (KEPT) and reads it back. Never over a file that is there.
  dev/birth.py watch NAME LOG
        Follows the client's log until the child has said whose it is, or that something is wrong;
        then asks the client for its presses until the first spell of its class has gone off.
        None in the first five minutes: STOP, and `wb ctl NAME presses` says what it did instead.

It starts and stops no client and touches no other file. Anything odd ends it with a line
that begins with "STOP" and exit code 1: then do not log in (prepare, place), or take the
child out again (watch). The guid is never typed: it comes from the realm's answer alone
(the second child lived four minutes without its genes for a guid in capitals, 26 Dec).
A child whose client has no game data is not born either: `place` wants nav_dir in its config,
`watch` the client's word that the spells are loaded. Four children had neither spells nor
paths for up to three and a half hours, and nothing said so (26 Dec).
Environment: KEPT, BIRTHS, CONFIGS (folders), WB (the client, for `wb ps` and `wb ctl`), RUNNER (see dev/lives.sh).
"""
import os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
STATE = os.path.expanduser("~/.local/state/wb")
KEPT = os.environ.get("KEPT", STATE + "/kept")
BIRTHS = os.environ.get("BIRTHS", STATE + "/births")
CONFIGS = os.environ.get("CONFIGS", os.path.join(HERE, "..", "local", "accounts"))
WB = os.environ.get("WB", os.path.join(HERE, "..", "build", "wb"))


def stop(why):
    print("STOP: " + why)
    sys.exit(1)


def answered(path):
    """Name and guid from the realm's answer: `created Narmik, guid 2251`, once, and no failure beside it."""
    said = [l.strip() for l in open(path, errors="replace") if l.strip()]
    made = [m for m in (re.fullmatch(r"created ([A-Za-z]+), guid ([0-9]+)", l) for l in said) if m]
    if len(made) != 1:
        stop("%s has %d lines \"created NAME, guid N\", not one" % (path, len(made)))
    for l in said:
        if re.search(r"UNKNOWN|rejected|already exists|could not", l):
            stop("the realm's answer says more than that: " + l)
    guid = int(made[0][2])
    if not 0 < guid < 2 ** 64:
        stop("no guid: " + made[0][2])
    return made[0][1], "%016x" % guid


def files(name):
    return tuple(os.path.join(BIRTHS, name.lower() + e) for e in (".lua", ".answer")) + (os.path.join(KEPT, name.lower() + ".lua"),)


def checked(name, guid, draft):
    """What must hold of a draft, when it is made and once more before it is placed."""
    if not draft.startswith("-- %s, generation " % name):
        stop("the draft is not %s's: %s" % (name, draft.split("\n")[0]))
    own = re.findall(r'\["guid"\]="([^"]*)",\["lineage"\]', draft)
    if own != [guid]:
        stop("the draft is for guid %s, the realm said %s" % (", ".join(own) or "none", guid))
    if len(re.findall(r'\["at"\]=\d+', draft)) != 1:
        stop("the draft has not one time of birth")
    parents = re.findall(r'\["guid"\]="([^"]*)",\["name"\]="([^"]*)"', draft)
    if len(parents) != 2 or parents[0] == parents[1] or guid in [g for g, _ in parents]:
        stop("the draft has not two parents: %s" % parents)
    if os.path.exists(files(name)[2]):
        stop("%s has a kept file already: it has been in the world" % name)
    for f in sorted(os.listdir(KEPT)):
        if f.endswith(".lua") and guid in open(os.path.join(KEPT, f), errors="replace").read():
            stop("guid %s stands in %s already" % (guid, f))
    return parents


def prepare(answer, side, steps="strong"):
    if side not in ("alliance", "horde") or steps not in ("small", "strong"):
        stop("alliance or horde, and small or strong")
    name, guid = answered(answer)
    draft, copy, _ = files(name)
    if os.path.exists(draft):
        stop("%s is drawn already (%s): a child is not drawn twice" % (name, draft))
    made = subprocess.run(["bash", HERE + "/lives.sh", "child", guid, name, side, steps], capture_output=True, text=True, env=dict(os.environ, KEPT=KEPT))
    if made.returncode:
        stop("dev/lives.sh: " + (made.stderr or made.stdout).strip())
    parents = checked(name, guid, made.stdout)
    os.makedirs(BIRTHS, exist_ok=True)
    with open(copy, "w") as f:
        f.write(open(answer, errors="replace").read())
    with open(draft, "x") as f:
        f.write(made.stdout)
    print("%s, guid %d (%s), %s: child of %s and %s" % (name, int(guid, 16), guid, side, parents[0][1], parents[1][1]))
    today = {}
    for m in re.finditer(r'^  \{ "(\w+)", ([\w.]+), .*?-- (.*)$', open(HERE + "/../examples/brains/world/genes.lua").read(), re.M):
        today[m[1]] = ("differs" if m[2] == "nil" else m[2], m[3])
    own = dict(re.findall(r'\["(\w+)"\]=(-?[\d.e-]+)', re.search(r'\["genes"\]=\{(.*?)\}', made.stdout)[1]))
    for gene in list(today) + sorted(set(own) - set(today)):
        now, what = today.get(gene, ("-", "how far its own children stand from it"))
        print("  %-10s %8s  today %-8s %s" % (gene, "%.3g" % float(own[gene]) if gene in own else "none", now, what))
    print("drawn, not born: %s" % draft)


def equipped(name):
    """The client finds its maps by nav_dir, and the spells beside them (src/game/character.cpp)."""
    path = os.path.join(CONFIGS, name.lower() + ".conf")
    if not os.path.exists(path):
        stop("no config %s" % path)
    # Only this one line is looked at: the file holds a password.
    line = re.search(r"^[ \t]*nav_dir[ \t]*=[ \t]*(.*?)[ \t]*$", open(path).read(), re.M)
    if not line or not line[1]:
        stop("%s has no nav_dir: the child would know no spell and no way" % path)
    if not os.path.isdir(line[1]) or not os.path.isdir(os.path.join(line[1], "..", "dbc")):
        stop("nav_dir in %s: no maps there, or no dbc folder beside them" % path)


def place(name):
    draft, copy, kept = files(name)
    if not os.path.exists(draft) or not os.path.exists(copy):
        stop("no draft of %s in %s" % (name, BIRTHS))
    said, guid = answered(copy)
    if said != name:
        stop("the realm called it %s, not %s" % (said, name))
    text = open(draft).read()
    checked(name, guid, text)
    equipped(name)
    here = subprocess.run([WB, "ps"], capture_output=True, text=True)
    if here.returncode or not here.stdout.startswith("CHARACTER"):
        stop("cannot tell who is logged in: " + (here.stderr or here.stdout).strip())
    if name.lower() in [l.split()[0].lower() for l in here.stdout.splitlines()[1:] if l.split()]:
        stop("%s is logged in already" % name)
    text = re.sub(r'\["at"\]=\d+', '["at"]=%d' % time.time(), text)
    # Written whole under another name first; a link never replaces a file that is there.
    new = kept + ".new"
    with open(new, "w") as f:
        f.write(text)
    try:
        os.link(new, kept)
    except FileExistsError:
        stop("%s has a kept file already" % name)
    finally:
        os.unlink(new)
    if open(kept).read() != text:
        stop("%s does not read as it was written" % kept)
    print("placed: %s. Log %s in now, then: dev/birth.py watch %s LOG" % (kept, name, name))


SPELLS = re.compile(r" data: [1-9]\d* spells from ")
TROUBLE = re.compile(r"set aside|could not be written|cannot count|lua error| ERR ")


def verdict(lines, name, parents):
    """What the log says since the policy was last loaded: (True or False, line), or None for not yet."""
    mine = [l.rstrip("\n") for l in lines if " %s: " % name in l]
    starts = [i for i, l in enumerate(mine) if " brain: lua:" in l]
    if not starts:
        return None
    begun = False
    for l in mine[starts[-1]:]:
        if TROUBLE.search(l):
            return False, l
        if "lineage: born to " in l:
            return "born to %s and %s, " % tuple(n for _, n in parents) in l, l
        if begun and " lua: " in l:
            return False, "a record begins, but not whose child it is; then: " + l
        begun = begun or "lineage: a record begins" in l
    return None


# Class spells have ranks from the first level on; food, drink, opening and the hearthstone have none. One of the ten children
# of 29 Dec cast nothing but a class spell without a rank: 21084, Seal of Righteousness (Maerwyn, a paladin, stopped though well).
CAST = re.compile(r"^press \d+ (?:\d+ (.* \(Rank \d+\))|21084 (.*)) on [0-9a-f]+: launched", re.M)
FIRST_SPELL = 300      # seconds from the birth's first line, its two quiet minutes among them: the lead's order of 26 Dec, not measured


def casts(name, wait=FIRST_SPELL):
    """The first spell of its class, or STOP. Says the seconds it took, so that the five minutes can be measured."""
    begun = time.time()
    while True:
        said = subprocess.run([WB, "ctl", name, "presses", "200"], capture_output=True, text=True).stdout
        found = CAST.search(said)
        if found:
            print("casts: %s, seen %d s after the birth" % (found[1] or found[2], time.time() - begun))
            return
        if time.time() - begun >= wait:
            stop("born, but no spell of its class in %d s; its last presses: %s" % (wait, " | ".join(said.split("\n")[-4:]).strip(" |") or "none"))
        time.sleep(1)


def watch(name, log):
    draft = files(name)[0]
    if not os.path.exists(draft):
        stop("no draft of %s in %s" % (name, BIRTHS))
    parents = re.findall(r'\["guid"\]="([^"]*)",\["name"\]="([^"]*)"', open(draft).read())
    while True:
        lines = open(log, errors="replace").readlines() if os.path.exists(log) else []
        found = verdict(lines, name, parents)
        if found:
            if not found[0]:
                stop(found[1])
            if not any(SPELLS.search(l) for l in lines):      # said at the login, before the policy starts
                stop("born, but its client has loaded no spells: it cannot cast")
            print("born: " + found[1], flush=True)
            casts(name)
            return
        time.sleep(1)


if __name__ == "__main__":
    do = {"prepare": (prepare, 2, 3), "place": (place, 1, 1), "watch": (watch, 2, 2)}.get(sys.argv[1] if len(sys.argv) > 1 else "")
    if not do or not do[1] <= len(sys.argv) - 2 <= do[2]:
        print(__doc__)
        sys.exit(2)
    do[0](*sys.argv[2:])

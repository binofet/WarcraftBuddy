#!/usr/bin/env python3
"""check.py — tests for the pure parts of the deploy program (job 9, stage 1).

Run it with:  python3 tools/deploy/check.py

It exercises the decisions that do not need wb, git or the realm — what counts as
a brains change, who may be loaded, how errors are compared, when to roll back and
who is still waiting — using synthetic data only. Exit code 0 means all passed.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import deploy  # noqa: E402  (pure helpers live in deploy.py)

PASS = 0
FAIL = 0


def check(name, cond):
    global PASS, FAIL
    if cond:
        PASS += 1
        print("ok   %s" % name)
    else:
        FAIL += 1
        print("FAIL %s" % name)


# ---- brains_changed -------------------------------------------------------

check("brains change is seen",
      deploy.brains_changed(["examples/brains/dungeon/camp.lua", "README.md"],
                            "examples/brains/"))
check("non-brains change is not a brains change",
      not deploy.brains_changed(["src/brain/contract.h", "CMakeLists.txt"],
                                "examples/brains/"))
check("empty change list is not a brains change",
      not deploy.brains_changed([], "examples/brains/"))


# ---- classify -------------------------------------------------------------

OPEN = {0, 1, 530, 571}
records = [
    {"character": "outdoor1", "map": 0},
    {"character": "outdoor2", "map": 571},
    {"character": "in_dungeon", "map": 36},      # a dungeon map, not open-world
    {"character": "in_bg", "map": 52},           # a battleground map
    {"character": "excluded_one", "map": 0},     # excluded even though outdoors
    {"map": 0},                                   # no name at all
    {"character": "", "map": 1},                  # empty name
]
excluded = {"excluded_one"}
loadable, deferred, skipped = deploy.classify(records, OPEN, excluded)

check("open-world characters are loadable",
      sorted(loadable) == ["outdoor1", "outdoor2"])
check("inside-instance characters are deferred",
      sorted(deferred) == ["in_bg", "in_dungeon"])
check("excluded characters are skipped, never loaded or deferred",
      skipped == ["excluded_one"])
check("records with no name are dropped",
      len(loadable) + len(deferred) + len(skipped) == 5)
check("an excluded character is not also deferred",
      "excluded_one" not in deferred)


# ---- new_errors -----------------------------------------------------------

before = {"a": 0, "b": 2, "c": 5}
after = {"a": 0, "b": 3, "c": 5, "d": 1}
gained = deploy.new_errors(before, after)
gained_map = {name: (b, a) for name, b, a in gained}
check("a character whose errors grew is reported", gained_map.get("b") == (2, 3))
check("a character whose errors stayed is not reported", "a" not in gained_map and "c" not in gained_map)
check("a character with no prior reading is not compared", "d" not in gained_map)


# ---- should_rollback ------------------------------------------------------

check("one new error does not roll back", not deploy.should_rollback([("x", 0, 1)], 3))
check("exactly the threshold does not roll back",
      not deploy.should_rollback([("x", 0, 1), ("y", 0, 1), ("z", 0, 1)], 3))
check("more than the threshold rolls back",
      deploy.should_rollback([("x", 0, 1), ("y", 0, 1), ("z", 0, 1), ("w", 0, 1)], 3))
check("no new errors never rolls back", not deploy.should_rollback([], 3))


# ---- still_waiting --------------------------------------------------------

after_changed = {"p": 0, "q": 0, "r": 2}   # r did not pick up the change
deferred_names = ["in_dungeon", "in_bg"]
waiting, count = deploy.still_waiting(after_changed, deferred_names)
check("characters still changed on disk are waiting", "r" in waiting)
check("characters at 0 are not waiting", "p" not in waiting and "q" not in waiting)
check("deferred inside-instance characters are waiting",
      "in_dungeon" in waiting and "in_bg" in waiting)
check("waiting count matches the waiting list", count == len(waiting) == 3)

waiting0, count0 = deploy.still_waiting({"p": 0, "q": 0}, [])
check("everyone in sync means nobody waiting", count0 == 0 and waiting0 == [])


# ---- summary --------------------------------------------------------------

print("\n%d passed, %d failed" % (PASS, FAIL))
sys.exit(1 if FAIL else 0)

# Working on Lua behavior

How the behavior leads work on the policies in `examples/brains/` without
colliding with each other or with the live stream.

## Who owns what

| Lead | Files | Test group |
|---|---|---|
| Saurfang (Warsong tactics) | `warsong.lua` | `lab1` (10v10, level 30) |
| Cairne (Arathi tactics) | `arathi.lua` | `ab` (15v15, level 20) |
| Vanndar (Alterac tactics) | `alterac.lua` | `av` (40v40, level 60) |
| Varian (melee classes) | `classes/{warrior,rogue,paladin,hunter}.lua` | `lab2` (10v10, level 40) |
| Jaina (caster classes) | `classes/{priest,shaman,mage,warlock,druid}.lua` | `lab3` (10v10, level 50) |
| Thrall | `class.lua`, `combat.lua`, `talents.lua`, everything in `src/` | |

Change only your own files on your own branch. A change to a file you do not
own goes in a pull request for Thrall, with the reason. So does a request for
something the harness cannot do yet (a missing observation or `wb.*` call):
open an issue or a PR description that says what the policy needs to know or
do, not how to build it.

The `wsg` group is on a live stream. Never point it at your files, send it
commands or restart it. It runs what is merged to main, reloaded by Thrall.

## The loop

Each lead has a git worktree of this repository on its own branch. The
running characters, the binary and the scripts live in the main checkout:

    WB=/home/jmax/dev/WarcraftBuddy
    $WB/local/run/knob.sh <group> brain use lua:<your worktree>/examples/brains/<policy>.lua
    $WB/local/run/knob.sh <group> brain reload      # after each edit; memory survives
    $WB/local/run/knob.sh <group> brain | grep -c 'lua_errors=0'

`echo <path to your policy> > $WB/local/run/policy-<group>` makes a restart
of the group come back on your files. A file that fails to compile leaves the
running policy in place and counts a `lua_errors`, so always check after a
reload. `include("name")` resolves beside the policy file, so your worktree's
`class.lua` and `classes/` are the ones loaded.

Measure before and after, on the same group, over the same length of time:

    $WB/build/wb ctl <name> bg score        # the server's scoreboard
    $WB/local/run/presses.sh $WB/local/roster-<group>.json   # press outcomes by spell
    $WB/build/wb discover                   # per-character counters, one JSON line each
    $WB/build/wb ctl <name> obs | presses | auras | near | status

Say what you measured in the pull request. "No Lua errors" is not a result.

## Rules

- A press is a command. Policies decide; the harness never refuses a press.
  Do not ask for harness vetoes.
- Characters never stand idle: every branch of `decide` ends in doing
  something or going somewhere.
- Spells by name through `class.lua` (`c.cast("Mortal Strike")`), never by
  rank id, so one file works at every level.
- No instance-specific coordinates in class files; tactics files own places.
- Be gentle on the machine: no busy loops in `decide`, no polling scripts
  faster than once a second, and stop any watcher you start.
- Do not build C++, restart processes, create accounts or characters, or use
  the server console. Ask Thrall.
- Merge your own pull request once it touches only your files and you have
  measured it live. Thrall reloads the stream group from main.

# Recording for training

`wb ctl <name> record <file> [minutes] [megabytes]` writes what a character's
brain sees, what it asks for and what comes of it to a new file. It works the
same for a Lua policy and an inference service, needs no restart, and costs
nothing while off.

    wb ctl morbel record /path/morbel.wbrec 45 200   # at most 45 minutes, 200 MB
    wb ctl morbel record                             # size, ticks, cost so far
    wb ctl morbel record stop

The defaults are 30 minutes and 256 MB; the most is 360 minutes and 4096 MB.
A recording ends by itself at whichever comes first, and at logout. The path is absolute and must
not exist yet. Keep recordings outside the repository: they name characters.

## Reading one

    import wbrec                        # tools/record/wbrec.py; needs numpy
    rec = wbrec.load("/path/morbel.wbrec")
    rec.obs["units"]["distance"]        # (ticks, 24)
    casts = rec.actions[rec.actions["kind"] == wbrec.CAST]
    rec.obs[casts["tick"]]              # what the brain was shown when it pressed

`wbrec.py <file>` prints a summary. A file still being written, or cut off by a
crash, loads up to its last whole chunk (some seconds are lost).

Files are written by a thread of their own, so the last bytes may follow the
answer to `record stop`: the file is whole once `wb ctl <name> record` says
`waiting_bytes=0`. The same holds for `spectate stop`, whose `spectate` answer
shows `recording_closing=` until the file is closed.

## What is in it

The layout of the file is at the top of `src/brain/recorder.h`, and the
structs are in `src/brain/contract.h`. The header is text; a reader must check
its contract version and sizes, and `wbrec.py` refuses what it does not know.

| Record | When | What |
|---|---|---|
| tick | every brain tick, before the brain decides | `Observation`, then `Senses` |
| action | every action asked for | the `Action`, its result, whether it was asked in the tick, between ticks or by hand, and why it was not carried out |
| press | whenever more is known of a press | stage, the server's reason, times, hits, facing and distance |
| combat | damage or healing we or our pet dealt or took | source, target, spell, amount, overkill or overheal |
| death | a unit in view died | who |
| score | our scoreboard row changed; the match ended | our row; at the end every row and the winner |
| policy | at the start, on a change of brain or advice, on a reload, when the script loads another file | which brain, with the hash of the script and of every file it has included |

Times are the machine's monotonic clock, the same for every character on it,
so recordings of one match line up. The header has one wall-clock reading.

Actions with a tick of -1 came before the first tick. An action made between
ticks (an inference service's answer, a teammate's message) carries the
number of the last tick before it.

## What Lua knows that the Observation does not say

`Senses` holds what the class files read through `wb.*` calls: the
spellbook with cooldowns (one button a spell, its highest rank), when each was
last pressed, launched and refused, up to 12 auras a unit instead of 4, combo
points, the channelled spell, mounts, the pet, and world states. An inference
service (`external:<socket>`) is sent the same block behind each Observation.

Not recorded, so a net cannot learn what depends on it: the policy's own
memory (`memory.*`), what teammates tell each other over the bus, routes
planned with `wb.path`, circles set with `wb.avoid`, and raid members out of
view beyond the four in `party`. The script hash covers the entry file only,
not what it includes: note the commit a dataset was recorded from.

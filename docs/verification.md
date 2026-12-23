# Verification

[Back to the front page](../README.md)

What has been tried against a running AzerothCore realm, what it cost, and what
has not been tried. Unless another date is given, the live checks are from 20
December 2026.

## Seen working on a live realm

| Area | What was seen |
| --- | --- |
| Session | Login, realm list, world authentication, character creation with readback, chat, clean logout |
| World model | 90 objects and 216 movement updates tracked in a minute with no decode errors |
| Movement | A 123-yard, 12-waypoint route walked. A second character watched it recede through the server, later walked to its saved position and measured the expected 20.7 yards |
| Spells | Three Holy Light presses from behind a wall came back as three separate line-of-sight refusals. From 4 yards the cast started, launched and healed |
| External brain | Five wolves killed in about two minutes; 84 Heroic Strike presses, each with its own result; 3 to 8 ms from observation to action |
| Lua brain | Seven wolves in about 80 seconds; an edited file reloaded with its kill count intact |
| Spectator | A 103-entity snapshot and 375 live records in 30 seconds with no lost batches; a 65 KB recording replayed without gaps |
| Party | Two characters grouped, shared a target over the bus, healed each other and survived both relogging |
| Loot and spell data | Nine corpses looted between fights; Holy Light's computed cost matched what the server charged |
| Quests and vendors | One policy finished a kill quest, handed in three and took five more, with no quest named in the policy |
| Death and trainers | Released, ran back and reclaimed the body; learned one spell and was refused one it could not afford |
| Objects | A crate opened with the spell its lock calls for |
| Battlegrounds | Warsong Gulch, Arathi Basin and Alterac Valley at the same time, 130 characters. The first two played to a result and queued again; Alterac Valley had not finished when this was recorded |

## Costs

| Measured | Value |
| --- | --- |
| 344 characters, all activities, 23 December 2026 | 2.03 cores over 5 seconds |
| 130 characters in three battlegrounds, six processes | About 116 ms of CPU per second, 147 ms later with trained spells |
| Private memory, one character walking about | About 1.5 MB |
| Private memory per character in those battlegrounds | 0.7 MB |
| One Lua tick in a tight loop | 0.06 ms |
| The same work with cold caches | About 2.5 ms |
| One character under heavy load, 4 decisions a second | About 28 ms of CPU per second, against 8 ms with no brain |
| A route over mapped tiles | About 0.15 ms |
| The first route in an area | 30 to 116 ms |

The two battleground figures are older and the policies were simpler then, so
they do not scale to the first row. `WB_BENCH=1 build/wb_selftest` repeats the
tight-loop figure.

## Tested offline only

- Acknowledging forced speed changes, roots and knockbacks, and teleports.
- Name queries and automatic reconnect.
- Warden: the handshake and the checks the test realm asks for. Anything else is
  logged. It has not been tried against a realm that asks for more.
- The addon has not been tested in a game client.

This list is from 20 December. Characters have played for days since, but no dated
check of these items was written down.

## Not built

- Jumping.
- General falling. Only the landing of a knockback is worked out.
- Chat in the spectator stream.
- Water inside buildings and caves.
- Doors and gates as obstacles to sight.
- A rotation for death knights.

## Automatic checks

GitHub Actions runs these on every pull request: the offline policy checks, a
build, the client's self-tests and the instance tests. The mesh, building and
transport tests need the realm's data files and are skipped when these are absent.

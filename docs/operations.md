# Operations

[Back to the front page](../README.md)

## Configuration

One plain `key = value` file per character. Start from
[`examples/character.conf`](../examples/character.conf). Real ones match `*.conf`,
which Git ignores.

| Key | Meaning | Default |
| --- | --- | --- |
| `character`, `account`, `password` | Who to play | required |
| `credentials` | A JSON file with `username` and `password`, instead of the two lines | |
| `realm` | Realm name | the first online realm |
| `auth_host`, `auth_port` | The authserver | this machine, 3724 |
| `brain` | `none`, `lua:<file>` or `external:<socket>` | `none` |
| `brain_interval_ms` | Time between decisions, at least 20 | 250 |
| `heartbeat_ms` | Position reports while moving, 50 to 2000 | 100 |
| `bar` | Spell ids to watch, up to 12 | empty |
| `nav_dir` | The server's `mmaps` directory | `WB_NAV_DIR` |
| `dbc_dir` | The client's DBC files | `WB_DBC_DIR`, else `dbc` beside `nav_dir` |
| `runtime_dir` | Where the sockets go | `WB_RUNTIME_DIR`, else the user's runtime directory |

`maps/` and `vmaps/` are looked for beside `mmaps/`. Without navigation data
`goto` walks a straight line. Without DBC files spells are numbers and the brain
is told no costs.

## Commands

Run these from the repository root, with your own character's name for `thrall`.

```sh
build/wb run "$cfg"                 # play one
build/wb ps                              # every running character
build/wb ctl thrall status
build/wb ctl thrall world                # what the character knows about
build/wb ctl thrall near 30              # units within 30 yards, nearest first
build/wb ctl thrall path -8854 -193 82   # plan a route without moving
build/wb ctl thrall goto -8854 -193 82   # run it; `stop` halts
build/wb ctl thrall approach <guid> 3    # walk to 3 yards from a unit
build/wb ctl thrall attack <guid>        # auto-attack; `stopattack` ends it
build/wb ctl thrall cast 635 <guid>      # press a spell (id) on a unit, or `self`
build/wb ctl thrall presses              # each press and what the server said
build/wb ctl thrall auras [guid]         # auras on self or a unit
build/wb ctl thrall combat               # recent damage and healing in view
build/wb ctl thrall obs                  # what the brain is shown this tick
build/wb ctl thrall brain                # which brain, its counters, route-planning cost
build/wb ctl thrall brain use external:/path/to/hunter.sock
build/wb ctl thrall brain use lua:/path/to/hunter.lua
build/wb ctl thrall brain reload         # re-run the edited Lua file; globals survive
build/wb ctl thrall brain input rest     # structured input to the policy's on_input
build/wb ctl thrall brain input advice /path/service.sock   # ask an inference service what to press; `advice off` ends it
build/wb ctl thrall spell 635            # what the client data says about a spell
build/wb ctl thrall loot <guid>          # open a corpse, take everything, close it
build/wb ctl thrall loots                # each loot attempt and what came of it
build/wb ctl thrall inventory            # money and items, with what each is worth and does
build/wb ctl thrall use 4540             # use an item (by item id held, or by guid)
build/wb ctl thrall equip <item>
build/wb ctl thrall vendor <guid>        # ask a vendor for its list; `vendor` alone shows it
build/wb ctl thrall sell <item> [count]  # to the vendor last listed
build/wb ctl thrall buy 4540 2
build/wb ctl thrall repair <guid>
build/wb ctl thrall quests               # the quest log with progress
build/wb ctl thrall quest hello <guid>   # then `dialog` shows what the giver said
build/wb ctl thrall quest accept <guid> <quest id>
build/wb ctl thrall quest turnin <guid> <quest id> [reward]
build/wb ctl thrall objects [yards]      # game objects nearby, by name, with the server's quest mark
build/wb ctl thrall open <guid>          # open or click one; what it holds is taken
build/wb ctl thrall use <item> <guid>    # an item used on a unit or an object
build/wb ctl thrall bg join 2            # queue: 1 Alterac Valley, 2 Warsong Gulch, 3 Arathi Basin, 32 random
build/wb ctl thrall bg                   # queue slots: queued, invited, in progress
build/wb ctl thrall bg enter             # take the invitation
build/wb ctl thrall bg leave             # decline, drop the queue, or leave the battle
build/wb ctl thrall bg score             # the scoreboard
build/wb ctl thrall bg states            # what the map publishes: scores, who holds what
build/wb ctl thrall trainer <guid>       # ask a trainer for its list; `trainer` alone shows it
build/wb ctl thrall learn 6673
build/wb ctl thrall release              # dead: leave the body for the graveyard
build/wb ctl thrall corpse               # where the body lies and how long until it can be taken back
build/wb ctl thrall reclaim              # take the body back when near it
build/wb ctl thrall spirit <guid>        # or have a spirit healer do it
build/wb ctl thrall errands              # each of the above and what came of it
build/wb ctl thrall invite Jaina         # group up; jaina: `accept`, `decline`, `leave`
build/wb ctl thrall group                # who is in the group and how they are
build/wb watch thrall 30                 # print thrall's spectator stream for 30 s
build/wb ctl thrall spectate record /path/run.wbspec   # record it; `spectate stop` ends
build/wb dump /path/run.wbspec           # print a recording
build/wb ctl thrall record /path/run.wbrec 30 256   # observations, actions and outcomes for training (recording.md)
build/wb ctl thrall brain off            # human pause: halts and ignores the brain; `on` resumes
build/wb ctl thrall say hello
build/wb ctl thrall quit                 # clean logout
```

Without a character: `wb route`, `wb outdoors`, `wb sight` and `wb transport`
answer questions from the data files. Run `wb` alone for their arguments.

`wb ctl` is a request and a reply on the character's socket
([`src/bus/bus.h`](../src/bus/bus.h)), so a script can use it as easily as a
person.

## Pausing and stopping

| You want | Do |
| --- | --- |
| The brain to stop, the character to stay | `wb ctl <name> brain off` |
| It to carry on | `wb ctl <name> brain on` |
| A clean logout | `wb ctl <name> quit`, or SIGTERM to the process |
| Everything to end now | A second SIGTERM |

A paused character halts, stops attacking and drops whatever an outside brain
sends until it is resumed. A dropped connection is retried by itself.

## Finding out why

| Question | Look at |
| --- | --- |
| Is it in the world? | `status`: state, last error, latency |
| What does the brain see? | `obs` |
| Why did a spell not go off? | `presses`: stage, server reason, facing and distance |
| Why was an action not carried out? | `brain`: `not_carried_out` and `last_not_carried_out` |
| Is the policy failing? | `brain`: `lua_errors`, `last_error` |
| Is the policy slow? | `brain`: `decide_mean_us`, `decide_max_us` |
| Is planning slow? | `brain`: `path_max_us`, `path_answered_late` |
| Did a sale or quest step work? | `errands` |

`brain` also shows the short hash of the script and of every file it included,
which tells you what is really loaded.

## Reference data

Policies can ask where a creature stands or who sells an item. The answers come
from indexes built once from AzerothCore's public SQL files. They describe the
stock world, and a realm may differ. Each tool's opening comment gives its
arguments. Output goes to `~/.local/share/wb/` by default.

| Tool | Answers | Lua call |
| --- | --- | --- |
| `tools/spawns.py` | Where creatures stand; with `--objects`, game objects | `wb.spawns`, `wb.object_spawns` |
| `tools/quests.py` | Who starts and ends a quest | `wb.quest_givers`, `wb.quests_of` |
| `tools/services.py` | The nearest vendor, trainer, innkeeper | `wb.services` |
| `tools/vendors.py` | What is sold where | `wb.vendor_stock`, `wb.sellers` |
| `tools/loot.py` | What drops an item | `wb.item_sources` |
| `tools/levels.py` | How strong the creatures of an area are | `wb.ground_levels` |
| `tools/transports.py` | Boats and zeppelins | `wb.transports` |

A call whose index is not installed returns nothing.

## Characters that talk

[`tools/wb_agent.py`](../tools/wb_agent.py) connects characters to any
OpenAI-compatible chat endpoint. When someone whispers to a character or says its
name, the model can look at the game, answer in chat, keep notes, message the
policy and edit its own copy of the policy. An edit that does not load is undone.
Only people listed as owners can have it change policy or notes. It cannot run
commands.

## Checks

```sh
dev/brain-checks/run.sh                                        # policies, no server needed
ctest --test-dir build --output-on-failure --no-tests=error    # the client's own tests
```

`run.sh` puts every class file through random fights, looks for undeclared names
and runs a script for each behaviour that has gone wrong before. GitHub Actions
runs both on every pull request.

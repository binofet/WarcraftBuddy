# WarcraftBuddy

`wb` is a World of Warcraft 3.3.5a (build 12340) character as a small native
process, for AI companions and whole AI populations on an AzerothCore realm.
It replaces agent-wow.

One character is one single-threaded C++ process that sleeps in `epoll_wait`
until a packet or a timer is due. There are no containers, no per-packet RPC
and no garbage collector. An in-world character is one thread and 10 to 15 MB
resident; an idle one uses no CPU.

## Status

Verified against a live AzerothCore realm (20 Dec 2026):

- SRP6 authserver login, realm list, world authentication and header
  encryption, character list, character creation with readback, world entry,
  ping and time-sync keepalive, chat, clean logout, the peer bus and the
  control commands.
- The world model: in Northshire it tracked 90 objects and 216 movement
  updates in a minute with no decode errors.
- Movement and navigation: a character planned a 123-yard, 12-waypoint route
  over the realm's own navigation mesh and ran it. A second `wb` character
  watched it recede through the server (28, 54, 82 yards, then out of view),
  the server saved the new position across a relog, and the second character
  then walked to it and measured the expected 20.7 yards.

- Spells, auras and melee: a paladin cast Seal of Righteousness and saw the
  aura appear with its 30-minute timer; three rapid Holy Light presses from
  behind a wall came back as three separate line-of-sight rejections; from
  4 yards the cast started (2.5 s), launched, and both characters logged the
  heal. A warrior walked to a wolf, auto-attacked it to death, and on a second
  wolf landed Heroic Strike on the next swing. Presses made too early came
  back with the server's own reasons (not enough power, bad target).

An in-world character is one thread and about 10 MB resident, about 15 MB once
it has planned routes, with no measurable CPU time while standing or walking.

Covered only by offline self-tests so far: speed-change, root and knockback
acknowledgements, the Warden exchange beyond what the realm asked during those
sessions, teleport acknowledgements, name queries and reconnect after a
server-side drop. The addon is untested in a client.

Not built yet: swimming, jumping and falling, transports, following a moving
target, ground-targeted and channelled spells beyond the wire encoding, item
use, loot, creature, item and spell names, and the brain interface.

## Build and run

Needs a C++20 compiler, CMake, Ninja, and OpenSSL and zlib headers. Detour is
vendored under `third_party`.

```sh
cmake -S . -B build -G Ninja
ninja -C build
build/wb_selftest
```

```sh
cp examples/character.conf thrall.conf   # edit it; *.conf is git-ignored
build/wb chars thrall.conf               # list the account's characters
build/wb create thrall.conf Thrall orc shaman male
build/wb run thrall.conf                 # play one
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
build/wb ctl thrall say hello
build/wb ctl thrall quit                 # clean logout
```

Navigation needs the realm's `mmaps` directory (the files AzerothCore itself
uses): set `nav_dir` in the config or `WB_NAV_DIR`. Without it `goto` walks a
straight line. `WB_NAV_DIR=... build/wb_selftest` also checks the meshes.

`wb run a.conf b.conf ...` hosts several characters on one loop in one
process. Companions you care about get a process each; a background
population can be packed many to a process.

## Design

```
            +--------------------------- wb process ---------------------------+
 authserver |  AuthClient ─┐                                                    |
 worldserver|  WorldSocket ┼─ Character ── world model ── Brain (Lua | NN | …)  |
            |  Warden ─────┘       │                                            |
            +----------------------┼--------------------------------------------+
                                   │ Unix datagrams, <runtime>/<name>.sock
                     other wb processes · wb ctl · tools · the WoW addon (in game)
```

- **One loop.** `src/base/loop` is an epoll reactor with timers. Sockets, the
  bus and (later) the brain tick all run on it. No locks anywhere.
- **Decode once.** Packets are parsed in-process into the character's own
  state. Nothing is re-serialised and forwarded to another process.
- **One world model, three readers.** `src/game/world` keeps every object the
  server has described in a flat store with its raw update fields, position
  and server-driven path. The brain's observations, the action layer and a
  spectator stream all read that store; `WorldListener` reports each create,
  field change, move and removal in order, so a renderer can replay a fight
  without a game client per participant.
- **Peer bus.** Each character binds one Unix datagram socket. Discovery is a
  directory listing; a message is one `sendto`. There is no broker and no
  heartbeat, because all-to-all presence grows with the square of the
  population. Messages are a 20-byte header plus body (`src/bus/bus.h`).
- **Shared read-only data.** Navigation tiles are mapped copy-on-write from
  the server's own files and loaded on demand. Detour rewrites only the link
  tables, so the geometry stays in the page cache, shared by every `wb`
  process. Spell and map tables will follow the same pattern.
- **A press is a command.** `src/game/caster` sends every spell press exactly
  as asked and never refuses, delays or merges one for cooldown, range,
  resources, movement or a cast already in flight. Each press keeps its own
  identity and an outcome built only from what the server said: sent,
  started, launched, failed with the server's reason, or unknown when no
  answer came. A launch is not proof of effect; effects are read from the
  combat log and auras. Cooldowns are recorded as observations for the brain.
- **The body is event-driven too.** `src/game/mover` walks a path at the
  current speed and wakes only when there is something to tell the server: a
  heartbeat every 500 ms, a turn at a waypoint, the stop on arrival. It
  answers forced speed changes, roots and knockbacks.
- **The harness presses buttons, the brain decides.** The harness transmits
  every press the brain makes and reports what the server did. It does not
  veto presses for cooldown, range, mana or anything else.
- **Brains are pluggable.** The harness will hand a brain a fixed, flat
  observation and take back actions, without knowing what produced them. Lua
  policies are the first brain. Neural nets are the intended successor, so
  observations and actions are laid out as tensors from the start, and one
  inference process can batch many characters over the bus instead of loading
  a model per character.
- **Characters do not stop.** Any failure short of a wrong password leads to a
  retry with capped backoff.

## The addon

`addon/WarcraftBuddy` is a 3.3.5a client addon for the human player. It talks
to companions over the hidden addon channel (prefix `WB`), so nothing shows in
chat. Copy the folder into `Interface/AddOns`. `/wb ping` finds the companions
in your group; `/wb list` shows them.

## Layout

| Path | What |
| --- | --- |
| `src/base` | Byte reader/writer, logging, the event loop |
| `src/crypto` | SHA-1, HMAC, RC4, SRP6 |
| `src/net` | TCP stream, authserver client, world framing, Warden, opcodes |
| `src/bus` | The peer bus and `wb ctl` client |
| `src/game` | Config, the character state machine, the world model, the mover, the spell-press ledger |
| `src/nav` | Detour navigation over AzerothCore mmaps |
| `third_party` | Vendored Detour |
| `addon/WarcraftBuddy` | The in-game addon |

## Next

1. Creature, item and spell names; loot, item use, vendors and quests.
2. Following and approaching moving targets; swimming, falling, transports.
3. The observation, action and spectator interfaces as stable contracts.
4. The brain interface, with Lua as the first implementation.

# WarcraftBuddy

`wb` is a World of Warcraft 3.3.5a (build 12340) character as a small native
process, for AI companions and whole AI populations on an AzerothCore realm.
It replaces agent-wow.

One character is one single-threaded C++ process that sleeps in `epoll_wait`
until a packet or a timer is due. There are no containers, no per-packet RPC
and no garbage collector. An in-world character is one thread and about 9 MB
resident; an idle one uses no CPU.

## Status

Verified against a live AzerothCore realm (20 Dec 2026): SRP6 authserver
login, realm list, world authentication and header encryption, character
list, character creation with readback, world entry, ping and time-sync
keepalive, chat send and receive, clean logout, the peer bus and the control
commands, and the world model: in Northshire it tracked 90 objects (45 units,
39 game objects, the player and its items) and 216 movement updates in a
minute with no decode errors, on one thread, 9.6 MB resident, with no
measurable CPU time.

Covered only by offline self-tests so far: the Warden exchange beyond what the
realm asked during those sessions, teleport acknowledgements, name queries and
reconnect after a server-side drop. The addon is untested in a client.

Not built yet: own movement and navigation, spells, auras, creature and item
names, and the brain interface described below.

## Build and run

Needs a C++20 compiler, CMake, Ninja and OpenSSL headers. Nothing else.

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
build/wb ctl thrall say hello
build/wb ctl thrall quit                 # clean logout
```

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
- **Shared read-only data.** Navigation meshes, spell and map tables will be
  `mmap`ed, so a thousand characters share one copy in the page cache.
  Recast/Detour link directly; they are already C++.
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
| `src/game` | Config, the character state machine, the world model |
| `addon/WarcraftBuddy` | The in-game addon |

## Next

1. Own movement and Detour navigation over shared meshes.
2. Spell casting with per-press custody and outcomes; auras and combat log.
3. The observation, action and spectator interfaces as stable contracts.
4. The brain interface, with Lua as the first implementation.

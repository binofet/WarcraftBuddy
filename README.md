# WarcraftBuddy

`wb` is a World of Warcraft 3.3.5a (build 12340) character as a small native
process, for AI companions and whole AI populations on an AzerothCore realm.
It replaces agent-wow.

One character is one single-threaded C++ process that sleeps in `epoll_wait`
until a packet or a timer is due. There are no containers, no per-packet RPC
and no garbage collector. Today a logged-out `wb` is about 6 MB resident and
one thread; an idle character uses no CPU.

## Status

Working and covered by offline self-tests: SRP6 authserver login, realm list,
world authentication and header encryption, the stock Warden exchange,
character list and world entry, ping/time-sync keepalive, teleport
acknowledgements, chat send/receive, name queries, reconnect with backoff,
clean logout, the peer bus and the control commands.

Not yet verified against a live realm: everything after the authserver
connect. Not built yet: the world model, movement and navigation, spells, and
the brain interface described below.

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
build/wb run thrall.conf                 # play one
build/wb ps                              # every running character
build/wb ctl thrall status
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
| `src/game` | Config and the character state machine |
| `addon/WarcraftBuddy` | The in-game addon |

## Next

1. Live verification against the realm with a dedicated test account.
2. World model: update-object decoding into a flat entity store.
3. Movement and Detour navigation over shared meshes.
4. Spell casting with per-press custody and outcomes.
5. The brain interface, with Lua as the first implementation.

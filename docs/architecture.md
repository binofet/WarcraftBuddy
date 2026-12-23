# Architecture

[Back to the front page](../README.md)

A `wb` process is one event loop hosting one or more characters. Each character
owns its connection, its world model, its body and its brain. Processes share no
memory they write to. They talk over Unix datagram sockets.

![Overview of a wb process, the realm, the sockets around it and the shared files below it.](img/overview.svg)

## From a packet to a decision and back

```mermaid
flowchart LR
  S[worldserver] -->|TCP, encrypted headers| WS[WorldSocket]
  WS -->|opcode, body| OP["Character::on_packet"]
  OP -->|objects, moves, auras, combat| W[World]
  OP -->|cast replies| C[Caster]
  OP -->|speed, root, knockback| M[Mover]
  OP -->|vendors, quests, mail| E[Errands]
  W --> BO[build_observation]
  C --> BO
  M --> BO
  E --> BO
  BO -->|Observation| B[Brain]
  B -->|Action| ACT["Character::act"]
  ACT --> C
  ACT --> M
  ACT --> E
  C -->|opcodes| WS
  M -->|opcodes| WS
  E -->|opcodes| WS
  WS --> S
```

1. `WorldSocket` ([`src/net/world_socket.h`](../src/net/world_socket.h)) splits
   the TCP stream into packets. Headers are RC4-encrypted after the session is
   authenticated; bodies are plain.
2. `Character::on_packet`
   ([`src/game/character.cpp`](../src/game/character.cpp)) sends each opcode to
   the part that owns it.
3. `World` ([`src/game/world.h`](../src/game/world.h)) keeps every object the
   server has described: raw update fields, position, current path, auras and
   active cast. A unit on a path is somewhere along it, so readers ask for
   `position_at(now)`.
4. On a timer, 250 ms by default, `Character::brain_tick` builds an observation
   and calls the brain.
5. The brain's actions pass through `Character::act`, which calls the part that
   writes the packets.

Packets do not trigger decisions. They update state, and the next tick reads it.

## One loop

[`src/base/loop.h`](../src/base/loop.h) is an epoll reactor with timers. Sockets,
the bus, heartbeats and brain ticks run on it one at a time, so character state
needs no locks. `Loop::post` is the one call another thread may make: it queues
a function for the loop's own thread.

The second thread is the route planner, described in
[Navigation and movement](navigation-and-movement.md#planning-off-the-loop).

```mermaid
sequenceDiagram
  participant L as Loop thread
  participant R as Router thread
  L->>R: plan(from, goal)
  alt answered within 1 ms
    R-->>L: route, inside the same call
  else slower, such as unmapped tiles
    L->>L: other sockets and timers keep running
    R-->>L: Loop::post(route)
  end
  L->>L: Mover::follow(route)
```

## How characters are packed

`wb run a.conf b.conf ...` puts several characters on one loop. A companion you
care about can have a process of its own. A background population can share one.

```mermaid
flowchart TB
  subgraph P1["wb process"]
    L1[Loop] --- A1[Character A]
    R1[Router thread] -.-> L1
  end
  subgraph P2["wb process"]
    L2[Loop] --- B1[Character B]
    L2 --- B2[Character C]
    L2 --- B3[Character D]
    R2[Router thread] -.-> L2
  end
  subgraph RT["runtime directory"]
    SA([a.sock])
    SB([b.sock])
    SC([c.sock])
    SD([d.sock])
  end
  A1 --- SA
  B1 --- SB
  B2 --- SC
  B3 --- SD
  CTL[wb ctl, wb ps, wb discover] --> RT
  F[("mmaps, maps, vmaps, dbc")] --- P1
  F --- P2
```

A character has a socket of its own wherever it runs, so tools and teammates do
not need to know which process hosts it. A brain that blocks would stall every
character on its loop. The [Lua limits](brains.md#limits) exist for that reason.

## The bus

Each character binds `<runtime directory>/<name>.sock`. Listing the directory
finds everyone, and one `sendto` delivers a message. There is no broker and no
presence broadcast: heartbeats from everyone to everyone grow with the square of
the population. The header is 20 bytes ([`src/bus/bus.h`](../src/bus/bus.h)):

```
u32 magic 'WBB1' | u16 kind | u16 flags | u32 seq | u64 sender_guid | body
```

| Kind | Name | Body |
| --- | --- | --- |
| 1, 2 | `kCtlRequest`, `kCtlReply` | A `wb ctl` command line and its text reply |
| 32 | `kPolicy` | Text from one policy to another (`wb.tell`) |
| 40 | `kObservation` | `Observation` then `Senses`, to an inference service |
| 41 | `kActions` | `ActionsHeader` then actions, from that service |
| 42 | `kAdvice` | One `Advice`, from an advising service |
| 48 | `kSpectate` | One spectator batch |

Binding also stops one character from being logged in twice: opening a socket
that a live process already owns fails.

## Who listens to the world

`World` reports each change through `WorldListener`, in the order the server
caused it. The listeners are chained:

```mermaid
flowchart LR
  W[World] --> T["ActivityTee: counters for wb discover"]
  T --> R["TrainingRecorder, while recording"]
  R --> S["Spectator: encodes only when watched"]
```

Without a recording, `ActivityTee` calls `Spectator` directly.

## Shared data

| Files | Used for | Mapping |
| --- | --- | --- |
| `mmaps/` | Routes | Copy-on-write: Detour rewrites the link tables, the geometry stays shared |
| `maps/` | Terrain height, area ids, open water | Read-only |
| `vmaps/` | Indoors or outdoors, line of sight | Read-only |
| DBC files | Spells, talents, locks, area triggers | `Spell.dbc` is read in place |
| `spawns.bin` and others | Where creatures, vendors and quest givers stand | Read-only |

These are the server's or client's own formats, except for the last row, which
[`tools/`](operations.md#reference-data) builds from AzerothCore's public SQL.
Because the pages belong to files, the kernel keeps one copy for all processes.
A process's resident size counts them anyway, so adding up resident sizes
overstates the total.

## Connection states

```mermaid
stateDiagram-v2
  [*] --> authenticating
  authenticating --> connecting: realm chosen
  connecting --> world_auth
  world_auth --> selecting
  selecting --> entering
  entering --> in_world
  in_world --> logging_out: quit or SIGTERM
  logging_out --> stopped
  authenticating --> waiting_retry: dropped
  connecting --> waiting_retry: dropped
  in_world --> waiting_retry: dropped
  waiting_retry --> authenticating: after a delay
```

Any state before `in_world` can also be dropped. Every failure goes through
`Character::drop`. The delay doubles up to a cap, with random jitter so that a
realm restart does not bring everyone back at once. A wrong password, a ban or a
missing character stops the character instead of retrying.

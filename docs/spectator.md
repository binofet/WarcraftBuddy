# Spectator stream

[Back to the front page](../README.md)

A character can tell another program everything its world model learns: who is in
view, how they move, their auras, casts and combat. The watcher needs no game
connection and cannot affect play. A separate video system uses this stream to
draw the action. That renderer is not part of this repository.

```mermaid
sequenceDiagram
  participant C as Consumer
  participant W as Character
  C->>W: spectate on <socket path>
  W-->>C: snapshot batches: every entity in view
  loop while something changes, at most every 50 ms
    W-->>C: live batch, numbered
  end
  Note over C: a number is missing
  C->>W: spectate on <socket path>
  W-->>C: a fresh snapshot
  C->>W: spectate off <socket path>
```

![Byte layout of the 40-byte batch header and 24-byte record header, and a run of batches in which one is lost and the consumer subscribes again.](img/spectator-batch.svg)

## Records

| Type | Name | Contents |
| --- | --- | --- |
| 1, 2 | `kSnapshotBegin`, `kSnapshotEnd` | Entity count |
| 3 | `kEntity` | A whole entity: position, speeds, cast, path, auras, non-zero fields |
| 4 | `kMove` | Position, flags and the path if there is one |
| 5 | `kValues` | The raw update fields that changed |
| 6 | `kAuras` | A unit's full aura set |
| 7 | `kCast` | A cast started, launched or failed |
| 8 | `kCombat` | Damage or healing: source, target, spell, amount, overkill |
| 9, 10 | `kDestroy`, `kClear` | An entity left; everything is stale |

The byte-by-byte format is at the top of
[`src/spectator/spectator.h`](../src/spectator/spectator.h). Chat is not in the
stream.

## What it guarantees

- **It matches the world model.** A snapshot plus the records after it rebuild the
  same entities. `SpectatorMirror` is that rebuild, and the self-tests compare
  the two for a live stream and a replayed recording.
- **Loss is visible.** Batches are numbered. If a consumer's queue is full, the
  batch is dropped for that consumer, which sees a gap and subscribes again.
- **It never holds up play.** Sending does not block. A consumer that has gone
  away is removed.
- **It costs nothing unwatched.** Each handler starts with
  `if (!active()) return;`.

Each batch carries the same instant on the machine's monotonic clock and on the
wall clock, so views from several characters on one machine can be lined up.

## Using it

```sh
build/wb watch thrall 30                               # print the stream for 30 s
build/wb ctl thrall spectate                           # subscribers and losses
build/wb ctl thrall spectate record /path/run.wbspec   # never overwrites a file
build/wb ctl thrall spectate stop
build/wb dump /path/run.wbspec                         # print a recording; -q for a summary
```

`watch` in [`src/main.cpp`](../src/main.cpp) is the smallest consumer. Its core
is one call per datagram:

```cpp
if (m.kind != bus::kSpectate) return;
std::string text;
if (!mirror.apply(m.body, &text)) text = "malformed batch\n";
```

## Choosing whom to watch

`wb discover` prints one JSON line per running character. It is cheap enough to
poll, so a director can pick a camera without subscribing to everyone.

| Field | Use |
| --- | --- |
| `scene`, `scene_kind` | The same id for everyone in one battleground instance or group |
| `session` | Changes when the character reconnects |
| `spectate_socket` | Where to subscribe |
| `combat_events`, `damage_done`, `healing_done`, `deaths` | Counters that only grow: poll and subtract |
| `combat_ago_ms`, `death_ago_ms`, `objective_ago_ms` | How long since each last happened |
| `players_in_view`, `units_in_view` | How busy the view is |

If the `owners` file lists a human player's characters, a character that can see
one adds `owner_yards` and related fields. The counters need no brain.

This stream is for watching. To train a model, use
[Recording for training](recording.md), which stores decisions and their outcomes.

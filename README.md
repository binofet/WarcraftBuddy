# WarcraftBuddy

WarcraftBuddy is a headless client for a WoW 3.3.5a private server (AzerothCore).
It plays characters: it logs in, keeps a model of the world the server describes,
asks a policy what to do, sends the button presses and records what the server
said about each one. The program is a C++20 Linux binary called `wb`. Policies
are Lua files that can be edited while the character plays, or an outside
process such as a neural-net service.

![A realm on the left sends packets to a wb process. Each character decodes them into a world model, builds an observation for its brain and turns the actions into packets. Unix sockets connect tools, other characters, an inference service and spectators.](docs/img/overview.svg)

One process can host one character or many. Characters follow a person, quest,
run dungeons as a party of five, or fill both sides of a battleground.

## Numbers

A snapshot of one desktop computer on 23 December 2026, from the
[public statistics page](https://goobwerx.com/warcraft/stats/):

| Measured | Value |
| --- | --- |
| Characters in the world | 344, in 22 `wb` processes |
| CPU for all of them | 2.03 cores over a 5 second sample |
| Resident memory, summed over processes | 3.2 GB; shared file pages are counted once per process |
| Median latency to the realm | 89 ms |

![344 dots, one per character: 100 residents, 100 in Warsong Gulch groups, 80 in Alterac Valley, 30 in Arathi Basin, 20 questers and 14 in dungeon parties.](docs/img/population.svg)

These cover the clients only, not the game server, the video system or model
inference. [Verification](docs/verification.md) lists what has been tried, when,
and what has not.

## Read more

| Page | What it explains |
| --- | --- |
| [Architecture](docs/architecture.md) | The loop, the world model, the bus, threads and shared data |
| [Observation and actions](docs/observation-and-actions.md) | What a brain sees, what it can ask for, and the life of a press |
| [Brains](docs/brains.md) | Writing a Lua policy, the class library, party talk, neural advice, the `wb.*` reference |
| [Navigation and movement](docs/navigation-and-movement.md) | Routes, lanes, water, heights, line of sight, movement packets |
| [Spectator stream](docs/spectator.md) | Following a character from another program |
| [Operations](docs/operations.md) | Configuration, every common command, reference data, troubleshooting |
| [Recording for training](docs/recording.md) | Writing observations, actions and outcomes to a file |
| [Neural brains, stage 3](docs/neural-stage3.md) | Results so far and the plan for going past imitation |
| [Verification](docs/verification.md) | Dated checks, costs and known gaps |

## A policy in fifteen lines

A policy defines `decide(obs)`. The harness calls it four times a second by
default. This one is adapted from
[`examples/brains/hunter.lua`](examples/brains/hunter.lua):

```lua
memory = memory or { prey = { [299] = true } }    -- survives a reload

function decide(obs)
  if obs.dead then return end
  for _, unit in ipairs(obs.units) do             -- nearest first
    if memory.prey[unit.entry] and not unit.dead then
      if unit.distance > 4 then
        if not obs.moving then wb.approach(unit.guid, 2.5) end
      elseif not obs.attacking then
        wb.face_unit(unit.guid)
        wb.attack(unit.guid)
      end
      return
    end
  end
end
```

Edit the file, then `wb ctl thrall brain reload`. The character stays connected
and `memory` keeps its contents. A file that does not compile changes nothing.

## Build and run

You supply the realm, an account and the game data. The repository contains
neither a realm nor a graphical client. Use a realm you operate or have
permission to use, and a separate test account.

On Ubuntu:

```sh
sudo apt install build-essential cmake ninja-build libssl-dev zlib1g-dev
cmake -S . -B build -G Ninja
cmake --build build
ctest --test-dir build --output-on-failure --no-tests=error
```

Copy the [example configuration](examples/character.conf) and set the realm
host, account, password and character name in the private copy:

```sh
mkdir -p "$HOME/.config/warcraftbuddy"
cfg="$HOME/.config/warcraftbuddy/thrall.conf"
(umask 077 && set -C && cat examples/character.conf > "$cfg")
${EDITOR:-vi} "$cfg"
build/wb chars "$cfg"                          # characters on the account
build/wb create "$cfg" Thrall orc shaman male  # only if you need a new one
build/wb run "$cfg"
```

From a second terminal:

```sh
build/wb ps                                    # every running character
build/wb ctl thrall status
build/wb ctl thrall near 30                    # units within 30 yards
build/wb ctl thrall brain use lua:$PWD/examples/brains/hunter.lua
build/wb ctl thrall brain off                  # a human pause; `on` resumes
build/wb ctl thrall quit                       # clean logout
```

Navigation needs the server's `mmaps` directory (`nav_dir` or `WB_NAV_DIR`), and
spell data the client's DBC files (`dbc_dir` or `WB_DBC_DIR`).
[Operations](docs/operations.md) has the rest. Keep credentials and recordings
outside the checkout.

## Design

- **The brain decides, the harness presses.** The harness does not veto a spell
  press for cooldown, range, mana or movement. It sends the press and reports
  the server's answer.
- **Every request has an outcome.** Presses, loot attempts and errands end as
  done, failed with the server's code, or unknown. Silence is never counted as
  success.
- **Decode once.** A packet is parsed into one world model. The brain, the
  action layer and spectators all read that model.
- **One contract for every brain.** Lua, an inference service and the training
  recorder get the same fixed 8400-byte observation.
- **Nothing slow on the loop.** Route planning has its own thread. Inference
  runs in another process, and the character never waits for it.
- **Share what is read-only.** Navigation, terrain and spell files are memory
  mapped, so every process uses the same pages.

[Architecture](docs/architecture.md) shows how these fit together.

## The addon

`addon/WarcraftBuddy` is a small 3.3.5a addon for the human player. Copy the
folder into `Interface/AddOns`. It talks to companions over the hidden addon
channel (prefix `WB`), so nothing shows in chat. `/wb ping` finds the companions
in your group and `/wb list` shows them.

## Layout

| Path | What |
| --- | --- |
| `src/base` | Byte reader and writer, logging, the event loop |
| `src/crypto` | SHA-1, HMAC, RC4, SRP6 |
| `src/net` | TCP stream, authserver client, world framing, Warden, opcodes |
| `src/bus` | The peer bus and the `wb ctl` client |
| `src/game` | Configuration, the character, the world model, movement, presses, errands, loot |
| `src/brain` | The contract, the Lua and external brains, advice, the training recorder |
| `src/spectator` | The spectator stream, its recorder and a reference consumer |
| `src/data` | Spell data, spawn and service indexes, transport timetables |
| `src/nav` | Routes over the server's meshes; terrain, water, indoors and line of sight |
| `examples/brains` | Policies: classes, battlegrounds, dungeons, the open world |
| `dev/brain-checks` | Offline tests that run the policies without a server |
| `tools` | Reference-data builders, recording reader, neural tools, statistics, chat agent |
| `third_party` | Vendored Detour and Lua 5.1.5 |
| `addon/WarcraftBuddy` | The in-game addon |

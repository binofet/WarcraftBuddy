# Navigation and movement

[Back to the front page](../README.md)

In this protocol the client says where its character is. `wb` therefore plans
its own routes, walks them at the speed the server allows, and reports positions
that a watching game client will draw smoothly.

```mermaid
flowchart LR
  G["wb.move_to, wb.approach"] --> R[Router thread]
  MM[("mmaps/")] --> R
  R -->|waypoints| M[Mover]
  T[("maps/: terrain, water")] --> H[ground height]
  MM --> H
  H --> M
  M -->|MSG_MOVE_*| S[worldserver]
  S -->|speed, root, knockback, fear| M
```

## Planning a route

`NavMap` ([`src/nav/nav.cpp`](../src/nav/nav.cpp)) runs Detour over the
navigation meshes AzerothCore itself uses. Tiles are mapped as routes need them.
Water costs four times as much as ground, so a ford is used when there is no dry
way. Steep ground, magma and slime are excluded.

If a goal cannot be reached, the route ends at the closest reachable point and
is marked `partial`. One call spans at most seven tiles each way, each 533
yards wide.

![Left: characters with different lanes pass a corner at different distances. Right: a route bends round an avoided circle.](img/routes.svg)

**Lanes.** The shortest route hugs corners, and a team given the same goal would
run in single file. Each character has a lane of 0.4 to 2.5 yards, to one side
or the other, worked out from its guid. Corners are pushed out by that much, and
straight legs over 16 yards get a waypoint off to the character's side. A
change is kept only if the mesh is clear along both new legs.

**Avoided circles.** `wb.avoid({{x, y, radius}, ...})` takes up to 32 circles.
Ground inside one costs eight times as much. That steers between mesh polygons.
A route that still crosses a circle inside one large polygon is then bent round
it through three extra points. With no way round, the route goes through.

[`examples/brains/world/travel.lua`](../examples/brains/world/travel.lua) uses
this to stay away from places where the character has died:

```lua
  for _, f in ipairs(closed(obs)) do add(f.x, f.y, KEEP_OFF) end
  s.foes = foes
  for _, c in ipairs(foes or {}) do add(c[1], c[2], c[3]) end
```

`add` builds the list that is then given to `wb.avoid`.

## Planning off the loop

The first query in an area maps tiles, and has measured 30 to 116 ms. A route
over tiles already mapped takes about 0.15 ms. `Router` has one worker thread
per process. When it is idle, the caller waits up to 1 ms for the answer.
Anything slower arrives later on the loop.

A policy sees this as a reason, not a failure:

```lua
local ok, why = wb.move_to(x, y, z)
-- ok == true                    the character is moving
-- ok == nil, why "planning: ..." it will move when the route is ready
-- ok == nil, why "no path: ..."  there is no route
```

`obs.moving` is true while a route is being planned. That is why the example
policies ask for a move only `if not obs.moving`.

`wb.path(x, y, z)` returns waypoints and a length without moving anyone. It
answers `nil, "planning"` until ready.

`approach` follows a unit that moves: every 400 ms it checks the target and plans
again when it has moved two yards or more from where the route was heading.

## Which height to report

![Side view: terrain height on open ground, mesh height on a bridge, the bottom in shallow water, below the surface in deep water.](img/heights.svg)

The mesh only approximates the ground. A height that is slightly off shows as a
hitch when another player watches. The ground hook in
[`src/game/character.cpp`](../src/game/character.cpp) corrects it:

```cpp
float exact;
if (terrain_height(config_.nav_dir + "/../maps", self_.map, p->x, p->y, &exact) &&
    std::fabs(exact - p->z) < 1.0f)
  p->z = exact;
```

More than a yard apart means a floor, a bridge or a cave, so the mesh height
stays. In open water the mesh is the surface. A character stands on the bottom
where the water is under 1.4 yards deep, and swims 1.2 yards below the surface
where it is deeper. Water inside buildings and caves is in other files and is
not read.

## Walking

[`Mover`](../src/game/mover.cpp) advances the position by elapsed time and speed.
It wakes only to report something: a heartbeat, a turn at a waypoint, or the
stop.

| Players in view | Interval at the default setting |
| --- | --- |
| up to 12 | 100 ms |
| 13 to 25 | 200 ms |
| more than 25 | 400 ms |

At 500 ms a game client showed a hitch on every report, and at 100 ms the run
looked smooth. The server repeats each report to everyone in view, though. On 21
December 2026 an 80-player Alterac Valley match lost 63 connections at 100 ms
and none at 400 ms, which is why the interval grows in a crowd.

The server can also move the character. `Mover` acknowledges speed changes,
roots and knockbacks. While a fear or charge carries the body along a path, it
follows that path and starts no walk of its own. Knockbacks are approximate: the
landing point assumes flat ground and stops at the edge of the walkable mesh.

## Indoors, outdoors and line of sight

[`src/nav/vmap.cpp`](../src/nav/vmap.cpp) ports two server rules over the
server's own building files:

- `wb.outdoors([x, y, z])` says whether the server would call a spot outdoors. A
  mount is refused indoors.
- `wb.sight(guid)` or `wb.sight(x, y, z)` says whether a building blocks the line
  between us and a target.

Both return `nil` when the files are missing. Only buildings block sight, as on
a server with default settings: hills and trees do not. Doors and gates are game
objects and not in these files, so a closed gate reads as clear.

## Boats and zeppelins

[`src/data/transports.cpp`](../src/data/transports.cpp) works out a transport's
timetable from the client's path data, the way the server does. `wb.transports()`
lists those in view with their stops and times, `wb.board(guid)` steps aboard and
`wb.alight()` steps off. While riding, the character reports its place on the
deck once a second.

## Try it

```sh
build/wb ctl thrall path -8854 -193 82     # plan without moving
build/wb ctl thrall goto -8854 -193 82     # go; `stop` halts
build/wb ctl thrall outdoors
build/wb ctl thrall sight <guid>
WB_NAV_DIR=/path/to/mmaps build/wb route 0 <x y z> <x y z>   # no character needed
```

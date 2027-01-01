-- No step out of the dungeon by the way. A walk of ours that would end within
-- the reach of a way out ends short of it, unless we are leaving.
-- (Ragdan's five, the Cathedral, 2026-12-27 18:49:55, and Degdan's at 18:56:46:
-- set down 13 yards from the exit, a caster went to stand behind the tank,
-- eight yards from the exit's middle, and was outside, before a locked door,
-- without its key. The four inside waited for it.)
--
-- M.OUT[map]: x, y, z, radius of a ball, or else length, width, height and
-- turn of a box: the client's own area triggers that set down on another map,
-- from AzerothCore's published SQL (dev/tools/gen_exit_reach.py).
local M = {}
local VIEW = 80   -- yards: as far as the client shows us things; so near, the way is looked at (as shut_doors.lua does)
-- generated from here
M.OUT = {
  [33] = {
    { -230.953, 2105.06, 79.7533, 5, 0, 0, 0, 0 },   -- 194
    { -287.071, 2175.64, 36.8861, 0, 98.86, 185.6, 80.58, 2.88 },   -- 2406
    { -315.991, 2179.63, 91.7542, 0, 36.06, 182.8, 212.6, 2.897 },   -- 2407
    { -232.372, 2077.1, 68.1177, 0, 44.67, 123.2, 43.31, 4.311 },   -- 2408
    { -255.273, 2035.76, 114.437, 0, 59.69, 228.5, 169.4, 4.328 },   -- 2409
    { -167.092, 2104.22, 73.4497, 0, 53, 114.7, 17.08, 6.021 },   -- 2410
    { -179.729, 2079.37, 42.6945, 0, 19.03, 162.1, 187.1, 6.091 },   -- 2411
  },
  [34] = {
    { 39.3741, 0.803469, -12.7883, 8, 0, 0, 0, 0 },   -- 503
  },
  [36] = {
    { -14.3628, -393.38, 64.5605, 6, 0, 0, 0, 0 },   -- 119
    { -110.76, -1009.19, 34.8044, 7, 0, 0, 0, 0 },   -- 121
  },
  [43] = {
    { -172.181, 138.98, -66.6471, 12, 0, 0, 0, 0 },   -- 226
  },
  [47] = {
    { 1936.39, 1534.47, 86.8769, 8, 0, 0, 0, 0 },   -- 242
  },
  [48] = {
    { -148.633, 121.08, -33.4141, 12, 0, 0, 0, 0 },   -- 259
  },
  [70] = {
    { -228.193, 34.1602, -39.2339, 10, 0, 0, 0, 0 },   -- 288
    { -213.72, 370.607, -35.3887, 10, 0, 0, 0, 0 },   -- 882
  },
  [90] = {
    { -312.205, -4.63256, -148.657, 14, 0, 0, 0, 0 },   -- 322
    { -717.868, 1.37207, -241.293, 12, 0, 0, 0, 0 },   -- 525
  },
  [129] = {
    { 2593.94, 1124.64, 56.179, 11, 0, 0, 0, 0 },   -- 444
  },
  [189] = {
    { 1687.57, 1040.09, 20.9829, 8, 0, 0, 0, 0 },   -- 602
    { 853.679, 1308.1, 19.6714, 8, 0, 0, 0, 0 },   -- 604
    { 1608.65, -308.97, 20.7824, 8, 0, 0, 0, 0 },   -- 606
    { 253.601, -196.804, 21.0385, 8, 0, 0, 0, 0 },   -- 608
  },
  [209] = {
    { 1190.35, 840.587, 13.4342, 20, 0, 0, 0, 0 },   -- 922
  },
  [229] = {
    { 73.5083, -215.044, 52.3869, 10, 0, 0, 0, 0 },   -- 1470
    { 25.9285, -299.325, 24.1095, 0, 20, 20, 20, 0 },   -- 2068
    { 178.729, -474.412, 120.565, 0, 3.806, 7.917, 7.889, 0 },   -- 3726
  },
  [230] = {
    { 456.969, 48.368, -65.2753, 12, 0, 0, 0, 0 },   -- 1472
    { 1097.99, -466.494, -96.0719, 20, 0, 0, 0, 0 },   -- 2886
  },
  [289] = {
    { 332.866, 94.3108, 92.2221, 0, 8.194, 38.44, 60.42, 0 },   -- 2547
    { 322.884, 112.137, 98.6726, 0, 11.25, 37.44, 44.03, 0.8029 },   -- 2548
    { 325.184, 75.6181, 93.8744, 0, 9.694, 31.42, 54.17, 5.236 },   -- 2549
    { 182.265, 126.45, 143.707, 0, 12.33, 8.889, 16.39, 0 },   -- 2568
  },
  [329] = {
    { 3584.78, -3632.05, 142.118, 10, 9.778, 17.94, 27.92, 0 },   -- 2221
  },
  [349] = {
    { 756.878, -633.96, -32.8191, 0, 15.94, 26.44, 44.14, 1.641 },   -- 3126
    { 1005.02, -460.539, -43.2507, 0, 10.14, 31.42, 23.42, 0.01745 },   -- 3131
  },
  [542] = {
    { 0.276847, 27.549, -44.7585, 0, 6.444, 7.361, 18.25, 1.222 },   -- 4147
  },
  [543] = {
    { -1360.18, 1631.94, 68.437, 0, 8.222, 11.78, 19.25, 4.154 },   -- 4297
    { -1070, 1732, 35, 0, 294, 292.6, 82.61, 3.211 },   -- 4304
  },
  [546] = {
    { 3.96863, -8.23096, -2.75157, 0, 22.39, 8.306, 22.75, 0.5236 },   -- 4367
  },
  [547] = {
    { 120.382, -144.004, -0.315267, 0, 29.86, 12.94, 29.42, 0 },   -- 4379
  },
  [557] = {
    { 13.0691, 1.37188, -0.954291, 0, 13.75, 22.11, 29.5, 0 },   -- 4401
  },
}
-- to here

local function within(t, x, y, z, more)
  local dx, dy, dz = x - t[1], y - t[2], z - t[3]
  if t[4] > 0 then return dx * dx + dy * dy + dz * dz <= (t[4] + more) ^ 2 end
  local c, s = math.cos(t[8]), math.sin(t[8])
  return math.abs(dx * c + dy * s) <= t[5] / 2 + more and math.abs(dy * c - dx * s) <= t[6] / 2 + more and math.abs(dz) <= t[7] / 2 + more
end

-- Where the way we would really walk first comes within `more` of `t`: the last
-- place before it. nil: it keeps clear, or is not known (yet). A place asked for in
-- a wall is walked to at the nearest ground. (Ragtok, the Cathedral, 2026-12-27
-- 21:37:23: fourteen yards from the exit, called round a corner, and out by it at
-- 855.4 1315.8, where the floor ends; outside alone before the locked door, and the
-- four inside waited until they were fetched.)
local function on_the_way(t, obs, x, y, z, more)
  if not rawget(wb, "path") then return nil end
  local way = wb.path(x, y, z)
  if type(way) ~= "table" or type(way.points) ~= "table" then return nil end
  local px, py, pz = obs.x, obs.y, obs.z
  for _, q in ipairs(way.points) do
    local n = math.max(1, math.ceil(math.sqrt((q[1] - px) ^ 2 + (q[2] - py) ^ 2)))
    local at = { x = px, y = py, z = pz }
    for i = 1, n do
      local c = { x = px + (q[1] - px) * i / n, y = py + (q[2] - py) * i / n, z = pz + (q[3] - pz) * i / n }
      if within(t, c.x, c.y, c.z, more) then return at end
      at = c
    end
    px, py, pz = q[1], q[2], q[3]
  end
end

-- Where to walk in place of `x y z`: a place on the way there, or nil where it
-- may stay as it is. As far off the exit's edge as we run in one of our ticks:
-- what we stop at is looked at that often.
function M.short(obs, x, y, z)
  if type(obs) ~= "table" or type(x) ~= "number" or type(y) ~= "number" or type(obs.x) ~= "number" or obs.dead or obs.ghost then return nil end
  local more = (obs.run_speed or 7) / 4
  z = type(z) == "number" and z or obs.z
  for _, t in ipairs(M.OUT[obs.map] or {}) do
    local fx, fy, fz = obs.x, obs.y, obs.z
    local ends = within(t, x, y, z, 0)
    if within(t, fx, fy, fz, more) then   -- we stand at its edge ourselves: we stay, or go away from it
      if ends then return { x = fx, y = fy, z = fz } end
    elseif ends or within(t, fx, fy, fz, VIEW) then
      local at = on_the_way(t, obs, x, y, z, more)
      if at then return at end
      if ends then   -- the way not known: straight there
        local n = math.max(1, math.ceil(math.sqrt((x - fx) ^ 2 + (y - fy) ^ 2)))
        at = { x = fx, y = fy, z = fz }
        for i = 1, n do
          local p = { x = fx + (x - fx) * i / n, y = fy + (y - fy) * i / n, z = fz + (z - fz) * i / n }
          if within(t, p.x, p.y, p.z, more) then return at end
          at = p
        end
        return at
      end
    end
  end
end

return M

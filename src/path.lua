-- Grid A* with 8-way movement, partial paths and line-of-sight smoothing.
local U = require("src.util")

local P = {}

local SQ2 = 1.41421356
local DIRS = {
  { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 },
  { 1, 1, SQ2 }, { 1, -1, SQ2 }, { -1, 1, SQ2 }, { -1, -1, SQ2 },
}

local function octile(ax, ay, bx, by)
  local dx, dy = math.abs(ax - bx), math.abs(ay - by)
  if dx > dy then return dx + (SQ2 - 1) * dy end
  return dy + (SQ2 - 1) * dx
end

-- Straight-line walkability between tile centers (supercover-ish sampling). Hot: called
-- thousands of times when an army moves, so no tables are made in here.
local OX = { 0, 0.3, -0.3, 0, 0 }
local OY = { 0, 0, 0, 0.3, -0.3 }
local floor = math.floor
function P.lineClear(map, layer, ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  local n = math.ceil(math.max(math.abs(dx), math.abs(dy)) * 3)
  if n == 0 then return true end
  local passable = map.passable
  for i = 1, n do
    local t = i / n
    local x, y = ax + dx * t + 0.5, ay + dy * t + 0.5
    -- check a small cross around the sample to keep away from corners
    for k = 1, 5 do
      if not passable(map, layer, floor(x + OX[k]), floor(y + OY[k])) then return false end
    end
  end
  return true
end

-- Find a path from world (sx,sy) to world (gx,gy). Returns list of {x,y} world points.
function P.find(map, layer, sx, sy, gx, gy, budget)
  budget = budget or 9000
  local T = map.T
  local w = map.w
  local stx, sty = math.floor(sx / T), math.floor(sy / T)
  local gtx, gty = math.floor(gx / T), math.floor(gy / T)
  gtx, gty = U.clamp(gtx, 0, map.w - 1), U.clamp(gty, 0, map.h - 1)

  -- If the unit stands on a blocked tile (e.g. just spawned), start from nearest free tile
  if not map:passable(layer, stx, sty) then
    local nx, ny = map:nearestTile(stx, sty, function(x, y) return map:passable(layer, x, y) end, 4)
    if not nx then return nil end
    stx, sty = nx, ny
  end
  -- If goal is impassable, aim for the nearest passable tile instead
  local replaced = false
  if not map:passable(layer, gtx, gty) then
    local nx, ny = map:nearestTile(gtx, gty, function(x, y) return map:passable(layer, x, y) end, 12)
    if nx then gtx, gty = nx, ny; replaced = true end
  end

  local start = sty * w + stx
  local goal = gty * w + gtx
  -- the search below is plain A* (8 directions, no corner cutting), written for speed: arrays
  -- reused between searches (stamped, so nothing needs clearing), passability and the heap
  -- inlined. Same tiles, same order, same result as the straightforward version.
  local ws = map._pathWork
  if not ws or ws.n ~= w * map.h then ws = { n = w * map.h, g = {}, came = {}, gs = {}, cs = {}, stamp = 0 }; map._pathWork = ws end
  ws.stamp = ws.stamp + 1
  local stamp = ws.stamp
  local G, CAME, GS, CS = ws.g, ws.came, ws.gs, ws.cs
  local terrain, blocked, H = map.terrain, map.blocked, map.h
  local pf, allyOf = map.passFor, map.allyOf
  local LAND, HILL, WATER = 1, 2, 0
  local function pass(tx, ty)
    if tx < 0 or ty < 0 or tx >= w or ty >= H then return false end
    local i = ty * w + tx
    local bl = blocked[i]
    if bl and not (pf and type(bl) == "table" and bl.team and allyOf and allyOf[bl.team] == pf) then return false end
    local t = terrain[i]
    if layer == "land" then return t == LAND or t == HILL end
    if layer == "sea" then return t == WATER end
    return true
  end
  local hk, hv, hn = {}, {}, 0
  local function push(val, key)
    hn = hn + 1
    local n = hn
    hk[n], hv[n] = key, val
    while n > 1 do
      local p = floor(n / 2)
      if hk[p] <= hk[n] then break end
      hk[p], hk[n] = hk[n], hk[p]
      hv[p], hv[n] = hv[n], hv[p]
      n = p
    end
  end
  local function pop()
    local top = hv[1]
    hk[1], hv[1] = hk[hn], hv[hn]
    hk[hn], hv[hn] = nil, nil
    hn = hn - 1
    local i, n = 1, hn
    while true do
      local l, r = i * 2, i * 2 + 1
      local m = i
      if l <= n and hk[l] < hk[m] then m = l end
      if r <= n and hk[r] < hk[m] then m = r end
      if m == i then break end
      hk[m], hk[i] = hk[i], hk[m]
      hv[m], hv[i] = hv[i], hv[m]
      i = m
    end
    return top
  end
  G[start], GS[start], CAME[start] = 0, stamp, nil
  push(start, octile(stx, sty, gtx, gty))
  local best, bestH = start, octile(stx, sty, gtx, gty)
  local expanded = 0
  local found = false
  local DX = { 1, -1, 0, 0, 1, 1, -1, -1 }
  local DY = { 0, 0, 1, -1, 1, -1, 1, -1 }
  local DC = { 1, 1, 1, 1, SQ2, SQ2, SQ2, SQ2 }

  while hn > 0 do
    local cur = pop()
    if CS[cur] ~= stamp then
      CS[cur] = stamp
      if cur == goal then found = true; break end
      expanded = expanded + 1
      if expanded > budget then break end
      local cx, cy = cur % w, floor(cur / w)
      local cg = G[cur]
      for d = 1, 8 do
        local ddx, ddy = DX[d], DY[d]
        local nx, ny = cx + ddx, cy + ddy
        if pass(nx, ny) and (d <= 4 or (pass(cx + ddx, cy) and pass(cx, cy + ddy))) then
          local ni = ny * w + nx
          if CS[ni] ~= stamp then
            local ng = cg + DC[d]
            if GS[ni] ~= stamp or ng < G[ni] then
              G[ni], GS[ni] = ng, stamp
              CAME[ni] = cur
              local hh = octile(nx, ny, gtx, gty)
              push(ni, ng + hh * 1.05)
              if hh < bestH then best, bestH = ni, hh end
            end
          end
        end
      end
    end
  end

  local endNode = found and goal or best
  local tiles = {}
  local n = endNode
  while n do
    tiles[#tiles + 1] = n
    if n == start then break end
    n = GS[n] == stamp and CAME[n] or nil
  end
  -- reverse into tile coords
  local pts = {}
  for i = #tiles, 1, -1 do
    local t = tiles[i]
    pts[#pts + 1] = { t % w, math.floor(t / w) }
  end
  -- smooth: from each waypoint, the farthest point along the route it can see. Found by
  -- looking ahead in doubling steps and then narrowing down (a handful of sight checks per
  -- waypoint, where checking every point back from the end took thousands on long routes)
  local out = {}
  local i = 1
  local np = #pts
  while i < np do
    local ax, ay = pts[i][1], pts[i][2]
    local function clear(j) return P.lineClear(map, layer, ax, ay, pts[j][1], pts[j][2]) end
    local j
    if clear(np) then j = np
    else
      local good, step = i + 1, 2
      local bad = np
      while i + step < np do
        if clear(i + step) then good = i + step; step = step * 2 else bad = i + step; break end
      end
      while bad - good > 1 do
        local mid = floor((good + bad) / 2)
        if clear(mid) then good = mid else bad = mid end
      end
      j = good
    end
    out[#out + 1] = pts[j]
    i = j
  end
  local path = {}
  for k, p in ipairs(out) do
    path[k] = { x = (p[1] + 0.5) * T, y = (p[2] + 0.5) * T }
  end
  -- final point: exact goal if reachable tile is the goal tile
  if found and not replaced then
    if #path > 0 then path[#path] = { x = gx, y = gy } else path[1] = { x = gx, y = gy } end
  end
  return path, found
end

return P

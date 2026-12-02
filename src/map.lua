-- Procedural, point-symmetric map: water, land, hills, rock, metal deposits.
local D = require("src.defs")
local U = require("src.util")

local M = {}
M.__index = M

M.WATER, M.LAND, M.HILL, M.ROCK = 0, 1, 2, 3

local function makeNoise(rng, size)
  local lat = {}
  for i = 0, (size + 2) * (size + 2) do lat[i] = rng:random() end
  local stride = size + 2
  local function smooth(t) return t * t * (3 - 2 * t) end
  return function(x, y)
    local xi, yi = math.floor(x), math.floor(y)
    local xf, yf = smooth(x - xi), smooth(y - yi)
    xi, yi = xi % size, yi % size
    local a = lat[yi * stride + xi]
    local b = lat[yi * stride + xi + 1]
    local c = lat[(yi + 1) * stride + xi]
    local d = lat[(yi + 1) * stride + xi + 1]
    return U.lerp(U.lerp(a, b, xf), U.lerp(c, d, xf), yf)
  end
end

function M.generate(opts)
  local self = setmetatable({}, M)
  local w = opts.size or 96
  local h = w
  self.w, self.h = w, h
  self.T = D.TILE
  self.seed = opts.seed or os.time()
  local rng = love.math.newRandomGenerator(self.seed)
  self.rng = rng

  local waterFrac = opts.water or 0.33
  local n1 = makeNoise(rng, 64)
  local n2 = makeNoise(rng, 64)
  local n3 = makeNoise(rng, 64)
  local ox, oy = rng:random() * 50, rng:random() * 50

  local function raw(x, y)
    local s = 1 / (w / 6)
    local v = n1(ox + x * s, oy + y * s) * 0.6
           + n2(ox + x * s * 2.1, oy + y * s * 2.1) * 0.28
           + n3(ox + x * s * 4.3, oy + y * s * 4.3) * 0.12
    return v
  end

  -- Symmetry: 2 players = 180-degree rotation; 3-4 players = 4-way rotation (a base per corner)
  -- RTS maps always have four base sites (one per corner, 4-way symmetric) so you can't
  -- know where the enemy starts; saved two-player maps from older versions keep their layout
  local np = opts.mapPlayers or 4
  local four = np > 2
  self.four = four
  local syms
  if four then
    syms = {
      function(x, y) return x, y end,
      function(x, y) return w - 1 - x, h - 1 - y end,   -- 180
      function(x, y) return w - 1 - y, x end,           -- 90
      function(x, y) return y, h - 1 - x end,           -- 270
    }
  else
    syms = {
      function(x, y) return x, y end,
      function(x, y) return w - 1 - x, h - 1 - y end,
    }
  end
  self.syms = syms

  -- Start positions: player 1 bottom-left, 2 top-right, 3 top-left, 4 bottom-right
  local sx1, sy1 = math.floor(w * 0.18), math.floor(h * 0.80)
  self.starts = {}
  for i, f in ipairs(syms) do
    local x, y = f(sx1, sy1)
    self.starts[i] = { x = x, y = y }
  end

  -- Outer ocean: most maps are ringed by sea so navies always have somewhere to fight.
  -- Wetter maps get a wider, more ragged coast. Dry maps sometimes have no ring at all.
  local ring = opts.ring
  if ring == nil then ring = waterFrac >= 0.25 or rng:random() < 0.75 end
  self.ring = ring
  local ringW = math.max(3, w * (0.02 + waterFrac * 0.1))
  local function edgeDrop(x, y)
    if not ring then return 0 end
    local e = math.min(x, y, w - 1 - x, h - 1 - y)
    if e >= ringW * 1.8 then return 0 end
    local k = 1 - e / (ringW * 1.8)
    return k * k * 0.55
  end

  -- Symmetric height field
  local height = {}
  local vals = {}
  local ns = #syms
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local v = 0
      for _, f in ipairs(syms) do v = v + raw(f(x, y)) end
      v = v / ns
      -- 4-way averaging flattens the terrain; restore some contrast
      if four then v = 0.5 + (v - 0.5) * 1.5 end
      v = v - edgeDrop(x, y)
      -- raise ground around the starts so bases sit on land
      for _, s in ipairs(self.starts) do
        local d = U.dist(x, y, s.x, s.y)
        if d < 11 then v = v + (11 - d) / 11 * 0.35 end
      end
      height[y * w + x] = v
      vals[#vals + 1] = v
    end
  end
  table.sort(vals)
  local waterLevel = vals[math.max(1, math.floor(#vals * waterFrac))]
  -- rougher maps (War is Hell): more high ground and more rock to break up lines of fire
  local hillLevel = vals[math.floor(#vals * (1 - (opts.hillFrac or 0.14) - (opts.rockFrac or 0.035)))]
  local rockLevel = vals[math.floor(#vals * (1 - (opts.rockFrac or 0.035)))]

  local terrain = {}
  for i = 0, w * h - 1 do
    local v = height[i]
    if v <= waterLevel then terrain[i] = M.WATER
    elseif v >= rockLevel then terrain[i] = M.ROCK
    elseif v >= hillLevel then terrain[i] = M.HILL
    else terrain[i] = M.LAND end
  end
  -- Keep start areas clear of rock
  for _, s in ipairs(self.starts) do
    for y = s.y - 6, s.y + 6 do
      for x = s.x - 6, s.x + 6 do
        if x >= 0 and y >= 0 and x < w and y < h and U.dist(x, y, s.x, s.y) <= 6 then
          terrain[y * w + x] = M.LAND
        end
      end
    end
  end
  self.height = height
  self.terrain = terrain
  self.waterLevel = waterLevel
  if ring then
    -- the very edge is always open sea, so the ring is one connected body of water
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        if math.min(x, y, w - 1 - x, h - 1 - y) < 2 then terrain[y * w + x] = M.WATER end
      end
    end
    -- an inlet on every side: a winding bay that brings the sea part-way inland
    local lots = waterFrac >= 0.4
    local depth = math.floor(w * (lots and 0.44 or (0.14 + waterFrac * 0.24)))
    local half = waterFrac >= 0.4 and 2.6 or (waterFrac >= 0.25 and 2.1 or 1.6)
    local function carve(cx, cy, r)
      for yy = math.floor(cy - r), math.ceil(cy + r) do
        for xx = math.floor(cx - r), math.ceil(cx + r) do
          if U.dist(xx, yy, cx, cy) <= r then
            for _, f in ipairs(self.syms) do
              local sx, sy = f(xx, yy)
              if sx >= 0 and sy >= 0 and sx < w and sy < h then
                local i = sy * w + sx
                terrain[i] = M.WATER
                height[i] = math.min(height[i], waterLevel - 0.02)
              end
            end
          end
        end
      end
    end
    local sides = four and { "left" } or { "left", "top" }
    -- wet maps get two long inlets per side, reaching deep into the map
    if lots then
      local more = {}
      for _, sd in ipairs(sides) do more[#more + 1] = { sd, 0.22 + rng:random() * 0.1 }; more[#more + 1] = { sd, 0.62 + rng:random() * 0.12 } end
      sides = more
    else
      for i, sd in ipairs(sides) do sides[i] = { sd, 0.35 + rng:random() * 0.3 } end
    end
    for _, sdef in ipairs(sides) do
      local side, along = sdef[1], sdef[2]
      local x, y, dx, dy
      if side == "left" then x, y, dx, dy = 0, along * h, 1, 0 else x, y, dx, dy = along * w, 0, 0, 1 end
      local phase = rng:random() * 6.28
      for step = 0, depth do
        local t = step / depth
        local wob = math.sin(phase + t * 5) * 0.9
        x, y = x + dx + dy * wob, y + dy + dx * wob
        local near = false
        for _, st in ipairs(self.starts) do
          for _, f in ipairs(self.syms) do
            local sx, sy = f(x, y)
            if U.dist(sx, sy, st.x, st.y) < 13 then near = true end
          end
        end
        if near then break end
        carve(x, y, half * (1 - t * 0.45))
      end
    end
  end

  -- Lakes big enough to matter get a channel cut out to the sea (symmetrically)
  self:labelComponents()
  self:channelLakes()
  self:ensureLandConnection()
  -- No dead lakes: water that can't reach the outer sea becomes land, so a shipyard
  -- is never stranded somewhere its ships can't fight
  self:labelComponents()
  self:fillLakes()
  self:placeDeposits(rng)

  self.blocked = {}     -- tile index -> entity occupying it
  self.deposit = {}     -- tile index -> true
  for _, dpos in ipairs(self.deposits) do self.deposit[dpos.y * w + dpos.x] = dpos end
  self:labelComponents()

  return self
end

-- Connected regions of land and of water (ignoring buildings), for quick reachability checks
---------------------------------------------------------------------------
-- Commander Arena map: two bases in opposite corners joined by three lanes
-- (top, middle, bottom), with rocky "jungle" between them. Point-symmetric.

local function polyLen(pts)
  local L = 0
  for i = 2, #pts do L = L + U.dist(pts[i - 1][1], pts[i - 1][2], pts[i][1], pts[i][2]) end
  return L
end

-- point (and direction) at fraction f along a polyline
local function polyAt(pts, f)
  local total = polyLen(pts)
  local want = total * f
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    local seg = U.dist(a[1], a[2], b[1], b[2])
    if want <= seg or i == #pts then
      local t = seg > 0 and math.min(1, want / seg) or 0
      local dx, dy = (b[1] - a[1]) / math.max(seg, 1e-6), (b[2] - a[2]) / math.max(seg, 1e-6)
      return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, dx, dy
    end
    want = want - seg
  end
  return pts[#pts][1], pts[#pts][2], 0, 0
end
M.polyAt = polyAt

-- Arena jungle features for the Treeline and Battlefield templates: neutral camps, capture
-- shrines, the boss pit(s) and healing relics. Placed on side 1's half and mirrored.
function M:placeJungle(rng, laneDist, corner, template)
  local w, h = self.w, self.h
  local terrain = self.terrain
  local rot = function(x, y) return self.syms[2](x, y) end
  local cx, cy = math.floor((w - 1) / 2), math.floor((h - 1) / 2)
  self.camps, self.shrines, self.pits, self.relics = {}, {}, {}, {}
  local taken = {}
  local function carve(x, y, r)
    for yy = math.floor(y - r), math.ceil(y + r) do
      for xx = math.floor(x - r), math.ceil(x + r) do
        if self:inBounds(xx, yy) and math.min(xx, yy, w - 1 - xx, h - 1 - yy) >= 2 and U.dist(xx, yy, x, y) <= r + 0.3 then
          terrain[yy * w + xx] = M.LAND
        end
      end
    end
  end
  -- a walkable path from a feature to the nearest lane point
  local function pathToLane(x, y)
    local best, bx, by
    for _, L in ipairs(self.lanes) do
      for f = 0, 1, 0.01 do
        local px, py = polyAt(L.pts, f)
        local d = U.dist(x, y, px, py)
        if not best or d < best then best, bx, by = d, px, py end
      end
    end
    if not bx then return end
    local n = math.ceil(best)
    for k = 0, n do
      carve(x + (bx - x) * k / math.max(1, n), y + (by - y) * k / math.max(1, n), 1.3)
    end
  end
  local function both(list, x, y, extra)
    local a = { x = x, y = y }
    for k, v in pairs(extra or {}) do a[k] = v end
    local rx, ry = rot(x, y)
    local b = { x = rx, y = ry }
    for k, v in pairs(extra or {}) do b[k] = v end
    a.half, b.half = 1, 2
    list[#list + 1] = a; list[#list + 1] = b
    for _, p in ipairs({ a, b }) do taken[#taken + 1] = p end
    return a, b
  end
  local function farFromTaken(x, y, minD)
    for _, p in ipairs(taken) do if U.dist(x, y, p.x, p.y) < minD then return false end end
    return true
  end
  local function inHalf1(x, y)
    return U.dist(x, y, corner[1][1], corner[1][2]) < U.dist(x, y, corner[2][1], corner[2][2]) - 4
  end
  local function riverD(x, y)
    if not self.river then return 99 end
    return math.abs(x - y) / 1.41
  end

  if template == "treeline" then
    -- boss pit in the middle of the jungle; shrines either side; relics by each lane
    self.pits[1] = { x = cx, y = cy }
    taken[#taken + 1] = self.pits[1]
    local sd = math.floor(w * (0.10 + rng:random() * 0.05))
    both(self.shrines, cx - sd, cy + rng:random(-2, 2))
    both(self.relics, cx + rng:random(-4, 4), self.laneBand[1] + 4)
  else
    -- Battlefield: two pits on the river (the Colossus alternates between them),
    -- shrines further along the river, a relic either side of mid
    local d = math.floor(w * (0.13 + rng:random() * 0.04))
    both(self.pits, cx - d, cy - d)
    local d2 = d + math.floor(w * (0.12 + rng:random() * 0.04))
    both(self.shrines, cx - d2, cy - d2)
    local d3 = math.floor(w * 0.06)
    both(self.relics, cx - d3 + 1, cy - d3 - 1)
  end
  -- camps: small ones and one big one per side, in the jungle away from lanes and bases
  local want = template == "treeline" and { "small", "small", "big", "small" } or { "small", "small", "big", "small", "big" }
  for _, kind in ipairs(want) do
    for _ = 1, 400 do
      local x, y = rng:random(4, w - 5), rng:random(4, h - 5)
      local base = math.min(U.dist(x, y, corner[1][1], corner[1][2]), U.dist(x, y, corner[2][1], corner[2][2]))
      local inJungle = true
      if template == "treeline" then
        inJungle = y > self.laneBand[1] + 4 and y < self.laneBand[2] - 4 and x > corner[1][1] + 7 and x < w - 1 - corner[1][1] - 7
      end
      if inJungle and inHalf1(x, y) and laneDist(x, y) >= 5 and base >= 12 and riverD(x, y) >= 4 and farFromTaken(x, y, 8) then
        both(self.camps, x, y, { kind = kind })
        break
      end
    end
  end
  -- clearings and paths
  for _, p in ipairs(self.pits) do carve(p.x, p.y, 4.5) end
  for _, list in ipairs({ self.shrines, self.relics, self.camps }) do
    for _, p in ipairs(list) do carve(p.x, p.y, list == self.camps and (p.kind == "big" and 3.2 or 2.6) or 2.2) end
  end
  for _, list in ipairs({ self.pits, self.shrines, self.relics, self.camps }) do
    for _, p in ipairs(list) do pathToLane(p.x, p.y) end
  end
  -- mirror the carving exactly (paths are carved per point; make the halves identical)
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local rx, ry = rot(x, y)
      if terrain[y * w + x] == M.LAND then terrain[ry * w + rx] = M.LAND end
    end
  end
end

function M.generateArena(opts)
  local self = setmetatable({}, M)
  local w = opts.size or 80
  local h = w
  self.w, self.h = w, h
  self.T = D.TILE
  self.seed = opts.seed or os.time()
  self.arena = true
  local rng = love.math.newRandomGenerator(self.seed)
  self.rng = rng

  -- sides: one per alliance, the human's alliance first
  local players = opts.players or { { ally = 1 }, { ally = 2 } }
  local sideOfAlly, nSides = {}, 0
  self.teamSide = {}
  for t, p in ipairs(players) do
    local a = p.ally or t
    if not sideOfAlly[a] then nSides = nSides + 1; sideOfAlly[a] = nSides end
    self.teamSide[t] = sideOfAlly[a]
  end
  nSides = math.max(2, math.min(4, nSides))
  self.nSides = nSides
  local ffa = nSides > 2

  if nSides == 3 then
    -- three bases on a fair triangle, mirror-symmetric left to right
    self.syms = {
      function(x, y) return x, y end,
      function(x, y) return w - 1 - x, y end,
    }
  elseif ffa then
    self.syms = {
      function(x, y) return x, y end,
      function(x, y) return w - 1 - x, h - 1 - y end,
      function(x, y) return w - 1 - y, x end,
      function(x, y) return y, h - 1 - x end,
    }
  else
    self.syms = {
      function(x, y) return x, y end,
      function(x, y) return w - 1 - x, h - 1 - y end,
    }
  end
  local n1, n2 = makeNoise(rng, 64), makeNoise(rng, 64)
  local ox, oy = rng:random() * 50, rng:random() * 50
  local function raw(x, y)
    local s = 1 / (w / 9)
    return n1(ox + x * s, oy + y * s) * 0.65 + n2(ox + x * s * 2.3, oy + y * s * 2.3) * 0.35
  end
  local lo, hi = math.floor(w * 0.11), w - 1 - math.floor(w * 0.11)
  -- corners: side 1 bottom-left, 2 top-right, 3 top-left, 4 bottom-right
  local corner = { { lo, hi }, { hi, lo }, { lo, lo }, { hi, hi } }
  if nSides == 3 then corner = { { lo, hi }, { math.floor(w / 2), lo }, { hi, hi } } end
  self.corner = corner
  -- lanes: { id, name, a, b, pts (from side a to side b) }
  local lanes = {}
  if not ffa then
    local A, B = corner[1], corner[2]
    lanes[1] = { id = "top", name = "top", a = 1, b = 2, pts = { A, corner[3], B } }
    lanes[2] = { id = "mid", name = "mid", a = 1, b = 2, pts = { A, B } }
    lanes[3] = { id = "bot", name = "bot", a = 1, b = 2, pts = { A, corner[4], B } }
  else
    -- free-for-all: a lane between every pair of bases (edges and the diagonals)
    for i = 1, nSides do
      for j = i + 1, nSides do
        lanes[#lanes + 1] = { id = i .. "-" .. j, name = i .. "-" .. j, a = i, b = j, pts = { corner[i], corner[j] } }
      end
    end
  end
  -- map templates (2-side and free-for-all alike)
  local template = opts.template or "classic"
  self.template = template
  local laneR, rockAt, hillAt = 2.6, 0.6, 0.52
  if template == "gauntlet" and not ffa then
    -- a single wide lane straight through the middle
    lanes = { { id = "mid", name = "mid", a = 1, b = 2, pts = { corner[1], corner[2] } } }
    laneR = 3.8
    rockAt, hillAt = 0.45, 0.4
  elseif template == "longroad" then
    -- winding lanes: resample each lane and swing it from side to side
    for _, L in ipairs(lanes) do
      local pts, n = {}, 26
      for k = 0, n do
        local f = k / n
        local x, y, dx, dy = polyAt(L.pts, f)
        local amp = w * 0.055 * math.sin(f * math.pi * 3) * math.min(1, math.min(f, 1 - f) * 6)
        pts[#pts + 1] = { math.floor(x - dy * amp + 0.5), math.floor(y + dx * amp + 0.5) }
      end
      pts[1], pts[#pts] = L.pts[1], L.pts[#L.pts]
      L.pts = pts
    end
    -- rock walls between the lanes, so the long way round is the only way
    rockAt, hillAt = 0.47, 0.42
  elseif template == "open" then
    rockAt, hillAt = 0.8, 0.6
  end
  -- DOTA-style templates (two sides only), randomized each match but always mirror-fair
  local rot = function(p) local x, y = self.syms[2](p[1], p[2]); return { x, y } end
  local jungleT = (template == "treeline" or template == "battlefield") and not ffa
  if template == "treeline" and not ffa then
    -- Treeline (3v3): bases left and right, a top and a bottom lane, the jungle between
    local cy = math.floor(h / 2)
    corner[1] = { lo, cy }
    corner[2] = rot(corner[1])
    local topY = math.floor(h * (0.17 + rng:random() * 0.05))
    local bump = rng:random(-2, 3)
    local top = { corner[1], { lo + 3, topY }, { math.floor(w * 0.32), topY + bump }, { math.floor((w - 1) / 2), topY }, }
    -- second half of the top lane is the mirror of the bottom lane's first half
    local botFirst = {}
    for k = #top, 1, -1 do botFirst[#botFirst + 1] = rot(top[k]) end
    -- top lane: A ... center ... B, where the right half is the rotation of the bottom's left half
    local topFull = {}
    for _, p in ipairs(top) do topFull[#topFull + 1] = p end
    -- right half of the top lane: rotate the left half of the bottom lane (built from 'top' by symmetry)
    local leftBot = { corner[1], { lo + 3, h - 1 - topY }, { math.floor(w * 0.32), h - 1 - topY - bump }, { math.floor((w - 1) / 2), h - 1 - topY } }
    for k = #leftBot - 1, 1, -1 do topFull[#topFull + 1] = rot(leftBot[k]) end
    local botFull = {}
    for k = #topFull, 1, -1 do botFull[#botFull + 1] = rot(topFull[k]) end
    lanes = { { id = "top", name = "top", a = 1, b = 2, pts = topFull }, { id = "bot", name = "bot", a = 1, b = 2, pts = botFull } }
    self.laneBand = { topY, h - 1 - topY }
    laneR, rockAt, hillAt = 2.7, 0.5, 0.43
  elseif template == "battlefield" and not ffa then
    -- Battlefield (DOTA): three lanes corner to corner, a river across the other diagonal,
    -- jungle in the four quarters
    local amp = (rng:random() < 0.5 and -1 or 1) * w * (0.02 + rng:random() * 0.025)
    for _, L in ipairs(lanes) do
      if L.id ~= "mid" then
        local pts, n = {}, 18
        for k = 0, n do
          local f = k / n
          local x, y, dx, dy = polyAt(L.pts, f)
          local a = amp * math.sin(f * math.pi) * math.min(1, math.min(f, 1 - f) * 5)
          pts[#pts + 1] = { math.floor(x - dy * a + 0.5), math.floor(y + dx * a + 0.5) }
        end
        pts[1], pts[#pts] = L.pts[1], L.pts[#L.pts]
        L.pts = pts
      end
    end
    -- keep the bottom lane the exact mirror of the top
    local botFull = {}
    for k = #lanes[1].pts, 1, -1 do botFull[#botFull + 1] = rot(lanes[1].pts[k]) end
    lanes[3].pts = botFull
    laneR, rockAt, hillAt = 2.6, 0.52, 0.44
  end
  self.jungleT = jungleT
  self.lanes = lanes
  self.lanesByName = {}
  for _, L in ipairs(lanes) do self.lanesByName[L.name] = L end

  local height, terrain = {}, {}
  local function laneDist(x, y)
    local best = math.huge
    for _, L in ipairs(lanes) do
      local pts = L.pts
      for i = 2, #pts do
        local ax, ay, bx, by = pts[i - 1][1], pts[i - 1][2], pts[i][1], pts[i][2]
        local vx, vy = bx - ax, by - ay
        local L2 = vx * vx + vy * vy
        local t = L2 > 0 and math.max(0, math.min(1, ((x - ax) * vx + (y - ay) * vy) / L2)) or 0
        best = math.min(best, U.dist(x, y, ax + vx * t, ay + vy * t))
      end
    end
    return best
  end
  local ns = #self.syms
  -- river wiggle: odd around the map center so the river stays point-symmetric
  local rA, rK = 1.2 + rng:random() * 1.6, (1.5 + rng:random() * 2) * math.pi / (w - 1)
  local function rjit(sum) return rA * math.sin(rK * (sum - (w - 1))) end
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local v = 0
      for _, f in ipairs(self.syms) do v = v + raw(f(x, y)) end
      v = v / ns
      v = 0.5 + (v - 0.5) * (ffa and 2.0 or 1.6)
      local i = y * w + x
      height[i] = v
      local edge = math.min(x, y, w - 1 - x, h - 1 - y)
      local ld = laneDist(x, y)
      local base = math.huge
      for sd = 1, nSides do base = math.min(base, U.dist(x, y, corner[sd][1], corner[sd][2])) end
      local riverHere = false
      if jungleT and template == "battlefield" then
        local d = (x - y) - rjit(x + y)
        riverHere = math.abs(d) <= 2.2 and edge >= 3
      end
      if riverHere then self.river = self.river or {}; self.river[i] = true end
      if edge < 2 then terrain[i] = M.ROCK
      elseif ld <= laneR or base <= 9 or riverHere then terrain[i] = M.LAND
      elseif jungleT and template == "treeline" and (y < self.laneBand[1] - 3 or y > self.laneBand[2] + 3) then terrain[i] = M.ROCK
      elseif v > rockAt then terrain[i] = M.ROCK
      elseif v > hillAt then terrain[i] = M.HILL
      else terrain[i] = M.LAND end
    end
  end
  self.height, self.terrain = height, terrain
  self.waterLevel = -1
  if jungleT then self:placeJungle(rng, laneDist, corner, template) end
  self.deposits, self.deposit, self.blocked = {}, {}, {}

  -- structures: on every lane, an outer and an inner tower at each end, and a Core per side
  self.towers = {}
  local tiers = { { "outer", ffa and 0.3 or 0.36 }, { "inner", ffa and 0.16 or 0.2 } }
  if template == "longroad" or template == "gauntlet" or template == "battlefield" or template == "treeline" then
    tiers = { { "outer", ffa and 0.34 or 0.42 }, { "middle", ffa and 0.24 or 0.3 }, { "inner", ffa and 0.14 or 0.17 } }
  end
  for _, L in ipairs(lanes) do
    for _, endSide in ipairs({ L.a, L.b }) do
      local pts = L.pts
      if endSide == L.b then
        pts = {}
        for k = #L.pts, 1, -1 do pts[#pts + 1] = L.pts[k] end
      end
      for _, tier in ipairs(tiers) do
        local x, y, dx, dy = polyAt(pts, tier[2])
        local px, py = math.floor(x - dy * 3 + 0.5), math.floor(y + dx * 3 + 0.5)
        self.towers[#self.towers + 1] = { side = endSide, lane = L.id, tier = tier[1], x = px, y = py }
      end
    end
  end
  for _, t in ipairs(self.towers) do
    for yy = t.y - 2, t.y + 2 do
      for xx = t.x - 2, t.x + 2 do
        if self:inBounds(xx, yy) and math.min(xx, yy, w - 1 - xx, h - 1 - yy) >= 2 then terrain[yy * w + xx] = M.LAND end
      end
    end
  end
  self.cores = {}
  for sd = 1, nSides do self.cores[sd] = { x = corner[sd][1], y = corner[sd][2] } end

  -- start spots around each Core, on the side facing the map center
  local spots = {}
  for sd = 1, nSides do
    spots[sd] = {}
    local c = self.cores[sd]
    local dx = c.x < w / 2 and 1 or -1
    local dy = c.y < h / 2 and 1 or -1
    for k, off in ipairs({ { 4, 4 }, { 6, 1 }, { 1, 6 }, { 7, 4 }, { 4, 7 } }) do
      spots[sd][k] = { x = c.x + off[1] * dx, y = c.y + off[2] * dy }
    end
  end
  self.starts = {}
  local used = {}
  for t = 1, #players do
    local sd = self.teamSide[t]
    used[sd] = (used[sd] or 0) + 1
    local sp = spots[sd][math.min(5, used[sd])]
    self.starts[t] = { x = sp.x, y = sp.y }
    self.starts[t].side = sd
  end
  self:labelComponents()
  return self
end

-- Mirror the whole map left-to-right (used to vary which corner you start in)
function M:flipX()
  local w, h = self.w, self.h
  local function flipArr(a)
    if not a then return end
    local out = {}
    for y = 0, h - 1 do
      for x = 0, w - 1 do out[y * w + (w - 1 - x)] = a[y * w + x] end
    end
    for k, v in pairs(out) do a[k] = v end
  end
  flipArr(self.terrain)
  flipArr(self.height)
  flipArr(self.shoreDist)
  for _, d in ipairs(self.deposits) do d.x = w - 1 - d.x end
  self.deposit = {}
  for _, d in ipairs(self.deposits) do self.deposit[d.y * w + d.x] = d end
  for _, st in ipairs(self.starts) do st.x = w - 1 - st.x end
  if self.syms then
    local old = self.syms
    -- symmetries conjugated by the flip still map the flipped map onto itself
    local new = {}
    for i, f in ipairs(old) do
      new[i] = function(x, y) local fx, fy = f(w - 1 - x, y); return w - 1 - fx, fy end
    end
    self.syms = new
  end
  self:labelComponents()
end

function M:labelComponents()
  local w, h = self.w, self.h
  self.comp = { land = {}, sea = {} }
  local function isLayer(layer, t)
    if layer == "land" then return t == M.LAND or t == M.HILL end
    return t == M.WATER
  end
  for _, layer in ipairs({ "land", "sea" }) do
    local lab = self.comp[layer]
    local id = 0
    for i = 0, w * h - 1 do
      if not lab[i] and isLayer(layer, self.terrain[i]) then
        id = id + 1
        lab[i] = id
        local stack = { i }
        while #stack > 0 do
          local c = table.remove(stack)
          local cx, cy = c % w, math.floor(c / w)
          -- 8-neighbour connectivity matches the pathfinder (diagonals need both sides open)
          for dy = -1, 1 do
            for dx = -1, 1 do
              if dx ~= 0 or dy ~= 0 then
                local nx, ny = cx + dx, cy + dy
                if nx >= 0 and ny >= 0 and nx < w and ny < h then
                  local j = ny * w + nx
                  if not lab[j] and isLayer(layer, self.terrain[j]) then
                    local ok = true
                    if dx ~= 0 and dy ~= 0 then
                      ok = isLayer(layer, self.terrain[cy * w + nx]) and isLayer(layer, self.terrain[ny * w + cx])
                    end
                    if ok then
                      lab[j] = id
                      stack[#stack + 1] = j
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end

function M:compAt(layer, tx, ty)
  if not self:inBounds(tx, ty) then return nil end
  return self.comp[layer][ty * self.w + tx]
end

-- Can something on `layer` at world (ax,ay) get within `reach` of world (bx,by)?
function M:canReach(layer, ax, ay, bx, by, reach)
  local T = self.T
  local atx, aty = math.floor(ax / T), math.floor(ay / T)
  local c = self:compAt(layer, atx, aty)
  if not c then
    -- standing on a blocked/odd tile: look at neighbours
    for dy = -1, 1 do for dx = -1, 1 do
      c = c or self:compAt(layer, atx + dx, aty + dy)
    end end
    if not c then return true end
  end
  local btx, bty = math.floor(bx / T), math.floor(by / T)
  if self:compAt(layer, btx, bty) == c then return true end
  local r = math.max(1, math.floor((reach or 0) / T))
  self.reachCache = self.reachCache or {}
  local key = layer .. c .. ":" .. (bty * self.w + btx) .. ":" .. r
  local cached = self.reachCache[key]
  if cached ~= nil then return cached end
  local res = false
  for dy = -r, r do
    for dx = -r, r do
      if dx * dx + dy * dy <= r * r and self:compAt(layer, btx + dx, bty + dy) == c then res = true; break end
    end
    if res then break end
  end
  self.reachCache[key] = res
  return res
end

-- walking distance (in tiles, 8 directions, diagonals ~1.4) from tile (sx, sy) to every tile a
-- `layer` unit can reach, out to maxD tiles. Buildings count as open (units of that side walk
-- through their own), so only terrain shapes the route
function M:walkDistances(layer, sx, sy, maxD)
  local w, h, terrain = self.w, self.h, self.terrain
  local function open(x, y)
    if x < 0 or y < 0 or x >= w or y >= h then return false end
    local t = terrain[y * w + x]
    if layer == "land" then return t == M.LAND or t == M.HILL end
    return t == M.WATER
  end
  local dist = {}
  -- start from the nearest open tile (a unit can stand on a building's edge)
  if not open(sx, sy) then
    local nx, ny = self:nearestTile(sx, sy, open, 4)
    if not nx then return dist end
    sx, sy = nx, ny
  end
  -- a bucketed Dijkstra: costs are 10 (straight) and 14 (diagonal)
  local buckets, cur = { [0] = { sy * w + sx } }, 0
  dist[sy * w + sx] = 0
  local limit = (maxD or 1e9) * 10
  local pending = 1
  while pending > 0 and cur <= limit do
    local b = buckets[cur]
    if b then
      buckets[cur] = nil
      for _, i in ipairs(b) do
        pending = pending - 1
        if dist[i] == cur then
          local x, y = i % w, (i - i % w) / w
          for dy = -1, 1 do
            for dx = -1, 1 do
              if (dx ~= 0 or dy ~= 0) and open(x + dx, y + dy)
                and (dx == 0 or dy == 0 or (open(x + dx, y) and open(x, y + dy))) then
                local j = (y + dy) * w + x + dx
                local nd = cur + ((dx ~= 0 and dy ~= 0) and 14 or 10)
                if not dist[j] or nd < dist[j] then
                  dist[j] = nd
                  local nb = buckets[nd]
                  if not nb then nb = {}; buckets[nd] = nb end
                  nb[#nb + 1] = j
                  pending = pending + 1
                end
              end
            end
          end
        end
      end
    end
    cur = cur + 1
  end
  for i, d in pairs(dist) do dist[i] = d / 10 end
  return dist
end

function M:idx(x, y) return y * self.w + x end
function M:inBounds(x, y) return x >= 0 and y >= 0 and x < self.w and y < self.h end
function M:tileAt(wx, wy) return math.floor(wx / self.T), math.floor(wy / self.T) end
function M:center(tx, ty) return (tx + 0.5) * self.T, (ty + 0.5) * self.T end
function M:terrainAt(tx, ty)
  if not self:inBounds(tx, ty) then return M.ROCK end
  return self.terrain[ty * self.w + tx]
end

-- passability for a movement layer ("land" or "sea")
function M:passable(layer, tx, ty)
  if not self:inBounds(tx, ty) then return false end
  local i = ty * self.w + tx
  local bl = self.blocked[i]
  if bl then
    -- (Annihilation) units move through their own side's buildings: the world sets passFor (the
    -- mover's alliance) around its path searches and steps
    local pf = self.passFor
    if not (pf and type(bl) == "table" and bl.team and self.allyOf and self.allyOf[bl.team] == pf) then return false end
  end
  local t = self.terrain[i]
  if layer == "land" then return t == M.LAND or t == M.HILL end
  if layer == "sea" then return t == M.WATER end
  return true
end

function M:landFloodFrom(x, y)
  local w, h = self.w, self.h
  local seen = {}
  local stack = { y * w + x }
  seen[y * w + x] = true
  while #stack > 0 do
    local i = table.remove(stack)
    local cx, cy = i % w, math.floor(i / w)
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = cx + d[1], cy + d[2]
      if nx >= 0 and ny >= 0 and nx < w and ny < h then
        local j = ny * w + nx
        local t = self.terrain[j]
        if not seen[j] and (t == M.LAND or t == M.HILL) then
          seen[j] = true
          stack[#stack + 1] = j
        end
      end
    end
  end
  return seen
end

-- Make sure land units can walk between the two bases
function M:ensureLandConnection()
  local a = self.starts[1]
  for k = 2, #self.starts do
    local b = self.starts[k]
    local seen = self:landFloodFrom(a.x, a.y)
    if not seen[b.y * self.w + b.x] then
      -- carve a winding bridge from start 1 to start k, copied to every symmetric position
      local steps = 200
      for i = 0, steps do
        local t = i / steps
        local x = U.lerp(a.x, b.x, t) + math.sin(t * math.pi * 2) * self.w * 0.08
        local y = U.lerp(a.y, b.y, t)
        for dy = -1, 1 do
          for dx = -1, 1 do
            local tx, ty = math.floor(x + dx), math.floor(y + dy)
            for _, f in ipairs(self.syms) do
              local sx, sy = f(tx, ty)
              if self:inBounds(sx, sy) then self.terrain[sy * self.w + sx] = M.LAND end
            end
          end
        end
      end
    end
  end
end

function M:channelLakes()
  local w, h = self.w, self.h
  local lab = self.comp.sea
  local size, edge = {}, {}
  for i = 0, w * h - 1 do
    local c = lab[i]
    if c then
      size[c] = (size[c] or 0) + 1
      local x, y = i % w, math.floor(i / w)
      if x == 0 or y == 0 or x == w - 1 or y == h - 1 then edge[c] = true end
    end
  end
  if not next(edge) then return end
  -- Dijkstra out from the sea: cheap through low ground, so channels wind like rivers
  local dist, par, steps = {}, {}, {}
  local heap = {}
  local function push(c, i)
    heap[#heap + 1] = { c, i }
    local k = #heap
    while k > 1 do
      local p = math.floor(k / 2)
      if heap[p][1] <= heap[k][1] then break end
      heap[p], heap[k] = heap[k], heap[p]; k = p
    end
  end
  local function pop()
    local top = heap[1]
    local last = table.remove(heap)
    if #heap > 0 then
      heap[1] = last
      local k = 1
      while true do
        local l, r, m = 2 * k, 2 * k + 1, k
        if heap[l] and heap[l][1] < heap[m][1] then m = l end
        if heap[r] and heap[r][1] < heap[m][1] then m = r end
        if m == k then break end
        heap[m], heap[k] = heap[k], heap[m]; k = m
      end
    end
    return top
  end
  for i = 0, w * h - 1 do
    if lab[i] and edge[lab[i]] then dist[i] = 0; steps[i] = 0; push(0, i) end
  end
  local wl = self.waterLevel
  while #heap > 0 do
    local top = pop()
    local c, i = top[1], top[2]
    if c <= dist[i] then
      local x, y = i % w, math.floor(i / w)
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local nx, ny = x + d[1], y + d[2]
        if nx >= 0 and ny >= 0 and nx < w and ny < h then
          local j = ny * w + nx
          local nc = c + 1 + math.max(0, self.height[j] - wl) * 60
          if not dist[j] or nc < dist[j] then
            dist[j] = nc; par[j] = i; steps[j] = steps[i] + 1; push(nc, j)
          end
        end
      end
    end
  end
  local minSize = math.max(30, w * h * 0.004)
  local best = {}
  for i = 0, w * h - 1 do
    local c = lab[i]
    if c and not edge[c] and size[c] >= minSize then
      if not best[c] or dist[i] < dist[best[c]] then best[c] = i end
    end
  end
  local maxLen = w * 0.14
  for _, start in pairs(best) do
    local i = start
    if steps[i] > maxLen then i = nil end -- too far inland: it will be filled instead
    while i and dist[i] > 0 do
      local x, y = i % w, math.floor(i / w)
      for _, o in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 } }) do
        for _, f in ipairs(self.syms) do
          local sx, sy = f(x + o[1], y + o[2])
          if self:inBounds(sx, sy) then
            local k = sy * w + sx
            if self.terrain[k] ~= M.WATER then
              self.terrain[k] = M.WATER
              self.height[k] = math.min(self.height[k], self.waterLevel - 0.01)
            end
          end
        end
      end
      i = par[i]
    end
  end
end

function M:fillLakes()
  local w, h = self.w, self.h
  local lab = self.comp.sea
  local size, edge = {}, {}
  for i = 0, w * h - 1 do
    local c = lab[i]
    if c then
      size[c] = (size[c] or 0) + 1
      local x, y = i % w, math.floor(i / w)
      if x == 0 or y == 0 or x == w - 1 or y == h - 1 then edge[c] = true end
    end
  end
  -- the sea that counts: the edge-touching body, or failing that the largest one if it is big
  local keep = {}
  local anyEdge = next(edge) ~= nil
  if anyEdge then keep = edge
  else
    local best, bs = nil, 0
    for c, n in pairs(size) do if n > bs then best, bs = c, n end end
    if best and bs > w * h * 0.12 then keep[best] = true end
  end
  local filled = 0
  for i = 0, w * h - 1 do
    local c = lab[i]
    if c and not keep[c] then
      self.terrain[i] = M.LAND
      self.height[i] = math.max(self.height[i], self.waterLevel + 0.01)
      filled = filled + 1
    end
  end
  self.lakesFilled = filled
end

function M:placeDeposits(rng)
  local w, h = self.w, self.h
  local deps = {}
  local taken = {}
  local function ok(x, y)
    if x < 2 or y < 2 or x >= w - 2 or y >= h - 2 then return false end
    if self.terrain[y * w + x] ~= M.LAND then return false end
    for _, d in ipairs(deps) do
      if math.abs(d.x - x) + math.abs(d.y - y) < 3 then return false end
    end
    return true
  end
  local syms = self.syms
  local function okAll(x, y)
    for _, f in ipairs(syms) do
      if not ok(f(x, y)) then return false end
    end
    -- the symmetric copies must not crowd each other
    for i = 2, #syms do
      local sx, sy = syms[i](x, y)
      if math.abs(sx - x) + math.abs(sy - y) < 4 then return false end
    end
    return true
  end
  local function add(x, y, rich)
    for _, f in ipairs(syms) do
      local sx, sy = f(x, y)
      deps[#deps + 1] = { x = sx, y = sy, rich = rich }
    end
  end
  -- near-base deposits
  local s = self.starts[1]
  local placed, tries = 0, 0
  while placed < 5 and tries < 500 do
    tries = tries + 1
    local ang = rng:random() * math.pi * 2
    local r = 3 + rng:random() * 5
    local x, y = math.floor(s.x + math.cos(ang) * r + 0.5), math.floor(s.y + math.sin(ang) * r + 0.5)
    if okAll(x, y) and U.dist(x, y, s.x, s.y) > 2.5 then
      add(x, y); placed = placed + 1
    end
  end
  -- rich land deposits around the middle of the map: worth fighting over
  local cx, cy = math.floor(w / 2), math.floor(h / 2)
  local richWant, richN = #syms == 2 and 2 or 1, 0
  tries = 0
  while richN < richWant and tries < 800 do
    tries = tries + 1
    local r = 2 + rng:random() * w * 0.09
    local a = rng:random() * math.pi * 2
    local x, y = math.floor(cx + math.cos(a) * r + 0.5), math.floor(cy + math.sin(a) * r + 0.5)
    if okAll(x, y) then add(x, y, true); richN = richN + 1 end
  end
  -- scattered deposits: scarcer than they used to be, and thinner near the bases so
  -- the metal that matters is out in the contested parts of the map
  local target = math.floor(w * h / 380)
  local far = w * 0.38
  tries = 0
  while #deps < target * 2 and tries < 8000 do
    tries = tries + 1
    local x, y = rng:random(2, w - 3), rng:random(2, h - 3)
    local dmin = math.huge
    for _, st in ipairs(self.starts) do dmin = math.min(dmin, U.dist(x, y, st.x, st.y)) end
    local weight = math.max(0.15, math.min(1, (dmin - 8) / far))
    if rng:random() < weight and okAll(x, y) then
      add(x, y)
      -- buddy deposit nearby
      if rng:random() < 0.6 then
        for _ = 1, 10 do
          local bx, by = x + rng:random(-3, 3), y + rng:random(-3, 3)
          if okAll(bx, by) then add(bx, by); break end
        end
      end
    end
  end
  self.deposits = deps
  self:placeSeaDeposits(rng)
end

-- Rich offshore deposits: worth more than land ones, and only reachable by sea
-- (a few sit close enough to the shore for land constructors). Whoever rules the
-- sea gets this income, so even an inland base has a reason to fight for the water.
function M:placeSeaDeposits(rng)
  local w, h = self.w, self.h
  -- distance (in tiles) from each water tile to the nearest land
  local dist, q, qh = {}, {}, 1
  for i = 0, w * h - 1 do
    if self.terrain[i] ~= M.WATER then dist[i] = 0; q[#q + 1] = i end
  end
  while qh <= #q do
    local i = q[qh]; qh = qh + 1
    local x, y = i % w, math.floor(i / w)
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + d[1], y + d[2]
      if nx >= 0 and ny >= 0 and nx < w and ny < h then
        local j = ny * w + nx
        if not dist[j] then dist[j] = dist[i] + 1; q[#q + 1] = j end
      end
    end
  end
  self.shoreDist = dist
  local water = 0
  for i = 0, w * h - 1 do if self.terrain[i] == M.WATER then water = water + 1 end end
  local deps = self.deposits
  local syms = self.syms
  local function ok(x, y)
    if x < 3 or y < 3 or x >= w - 3 or y >= h - 3 then return false end
    local i = y * w + x
    if self.terrain[i] ~= M.WATER or dist[i] < 1 or dist[i] > 7 then return false end
    for _, d in ipairs(deps) do
      if math.abs(d.x - x) + math.abs(d.y - y) < 3 then return false end
    end
    return true
  end
  local function okAll(x, y)
    for _, f in ipairs(syms) do if not ok(f(x, y)) then return false end end
    for i = 2, #syms do
      local sx, sy = syms[i](x, y)
      if math.abs(sx - x) + math.abs(sy - y) < 6 then return false end
    end
    return true
  end
  local function add(x, y)
    for _, f in ipairs(syms) do
      local sx, sy = f(x, y)
      deps[#deps + 1] = { x = sx, y = sy, sea = true, shore = dist[sy * w + sx] }
    end
  end
  local target = math.floor(water / 420 / #syms)  -- fields per symmetric copy
  local fields, tries = 0, 0
  while fields < target and tries < 4000 do
    tries = tries + 1
    local x, y = rng:random(3, w - 4), rng:random(3, h - 4)
    if okAll(x, y) then
      add(x, y); fields = fields + 1
      -- rich fields come in clusters of 2-3
      for _ = 1, rng:random(1, 2) do
        for _ = 1, 12 do
          local bx, by = x + rng:random(-3, 3), y + rng:random(-3, 3)
          if okAll(bx, by) then add(bx, by); break end
        end
      end
    end
  end
end

-- Nearest tile that satisfies pred, searching outward from (tx, ty)
function M:nearestTile(tx, ty, pred, maxR)
  maxR = maxR or 30
  if pred(tx, ty) then return tx, ty end
  for r = 1, maxR do
    local best, bd
    for dy = -r, r do
      for dx = -r, r do
        if math.abs(dx) == r or math.abs(dy) == r then
          local x, y = tx + dx, ty + dy
          if self:inBounds(x, y) and pred(x, y) then
            local d = dx * dx + dy * dy
            if not bd or d < bd then best, bd = { x, y }, d end
          end
        end
      end
    end
    if best then return best[1], best[2] end
  end
  return nil
end

-- Pre-render the terrain once per map into an image (12-16 px per tile, 8 in the browser), drawn
-- scaled up. Terrain types blend softly at the edges (with a little noise, so coasts and cliff
-- lines look natural, but never so much that you can't tell where a unit can go): grass with
-- lighter and drier patches, hills shaded by the light from the top left, cliffs darkening the
-- ground at their feet, sandy shores with foam, and water that deepens away from the coast.
-- Water is marked in the alpha channel so render.lua can make it shimmer (a tiny shader).
local function smooth(a, b, x)
  local t = (x - a) / (b - a)
  if t < 0 then return 0 elseif t > 1 then return 1 end
  return t * t * (3 - 2 * t)
end
local function lerp(a, b, t) return a + (b - a) * t end

-- per tile: how much of it is water / cliff / hill / river ford, and its light and height
-- (shared by the graphics-card painter and the fallback below)
function M:terrainTiles()
  local w, h = self.w, self.h
  local terrain, height, river = self.terrain, self.height, self.river
  local wl = self.waterLevel
  local W_, R_, H_, V_, HT, SH, LK, DP = {}, {}, {}, {}, {}, {}, {}, {}
  local function hAt(tx, ty)
    tx = math.max(0, math.min(w - 1, tx)); ty = math.max(0, math.min(h - 1, ty))
    local i = ty * w + tx
    local t = terrain[i]
    local hv = height[i] or 0
    if t == M.ROCK then hv = hv + 0.35 elseif t == M.HILL then hv = hv + 0.15 end
    return hv
  end
  for ty = 0, h - 1 do
    for tx = 0, w - 1 do
      local i = ty * w + tx
      local t = terrain[i]
      local hv = height[i] or 0
      W_[i] = t == M.WATER and 1 or 0
      R_[i] = t == M.ROCK and 1 or 0
      H_[i] = t == M.HILL and 1 or 0
      V_[i] = (t == M.LAND and river and river[i]) and 1 or 0
      HT[i] = hv
      local g = (hAt(tx - 1, ty) - hAt(tx + 1, ty)) + (hAt(tx, ty - 1) - hAt(tx, ty + 1))
      SH[i] = math.max(0.78, math.min(1.2, 1 + g * 0.9))
      LK[i] = wl > -0.5 and math.max(0, math.min(1, (hv - wl) * 3)) or 0.5 -- (higher ground is a touch lighter)
      DP[i] = math.max(0, math.min(1, (wl - hv) * 6))                     -- (water depth)
    end
  end
  return { W = W_, R = R_, H = H_, V = V_, HT = HT, SH = SH, LK = LK, DP = DP }
end

-- the same painting as the CPU version below, done by the graphics card in one pass (milliseconds
-- instead of seconds). Returns the finished ImageData, or nil if this machine can't.
local TERRAIN_SHADER = [[
  extern Image info;      // r = light, g = higher ground, b = water depth
  extern vec2 tiles;
  extern vec2 seed;
  extern number px;       // image pixels per tile
  float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
  float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
  }
  float fbm(vec2 p) { return vnoise(p) * 0.6 + vnoise(p * 2.03 + 17.0) * 0.3 + vnoise(p * 4.1 + 31.0) * 0.1; }
  vec4 effect(vec4 color, Image kinds, vec2 tc, vec2 sc) {
    vec4 k = Texel(kinds, tc);   // r water, g cliff, b hill, a ford (blended between tile centres)
    vec4 inf = Texel(info, tc);
    vec2 wp = tc * tiles;        // position in tiles
    float n1 = fbm(wp * 0.11 + seed);
    float n2 = fbm(wp * 0.6 + seed.yx);
    float grain = hash(floor(wp * px)) - 0.5;
    float edge = (n2 - 0.5) * 0.34;
    vec3 c = mix(vec3(0.29, 0.42, 0.22), vec3(0.39, 0.47, 0.24), n1);
    float dirt = smoothstep(0.58, 0.86, n1 * 0.65 + n2 * 0.45);
    c = mix(c, vec3(0.46, 0.39, 0.26), dirt * 0.55);
    c += vec3(0.05, 0.02, 0.0) * inf.g;
    c = mix(c, vec3(0.48, 0.45, 0.31), smoothstep(0.35, 0.65, k.b + edge * 0.6));
    float ao = 1.0 - 0.28 * smoothstep(0.1, 0.5, k.g);
    float rk = smoothstep(0.44, 0.56, k.g + edge);
    float crack = abs(n2 - 0.5) < 0.02 ? 0.7 : 1.0;
    c = mix(c, vec3(0.40, 0.38, 0.37) * (0.9 + n1 * 0.2) * crack, rk);
    ao = mix(ao, 1.0, rk);
    float fk = smoothstep(0.4, 0.6, k.a + edge * 0.5);
    c = mix(c, vec3(0.24, 0.43, 0.48), fk);
    c *= (0.7 + inf.r * 0.6) * ao;
    float a = 1.0;
    float wv = k.r + edge;
    if (wv > 0.4) {
      c = mix(c, vec3(0.68, 0.62, 0.43), smoothstep(0.4, 0.5, wv));
      float wk = smoothstep(0.52, 0.58, wv);
      float depth = max(inf.b * 0.7, smoothstep(0.6, 1.1, wv));
      vec3 wc = mix(vec3(0.17, 0.38, 0.52), vec3(0.06, 0.17, 0.35), depth);
      float foam = (1.0 - smoothstep(0.56, 0.66, wv)) * 0.55;
      wc = mix(wc, vec3(0.86, 0.92, 0.95), foam);
      c = mix(c, wc, wk);
      a = 1.0 - 0.4 * wk;
    } else if (fk > 0.5) { a = 0.8; }
    c += grain * 0.035;
    return vec4(c, a);
  }
]]

function M:terrainGPU(P, tiles)
  local w, h = self.w, self.h
  local lg = love.graphics
  local ok, res = pcall(function()
    local kd, inf = love.image.newImageData(w, h), love.image.newImageData(w, h)
    for ty = 0, h - 1 do
      for tx = 0, w - 1 do
        local i = ty * w + tx
        kd:setPixel(tx, ty, tiles.W[i], tiles.R[i], tiles.H[i], tiles.V[i])
        inf:setPixel(tx, ty, (tiles.SH[i] - 0.7) / 0.6, tiles.LK[i], tiles.DP[i], 1)
      end
    end
    local kImg, iImg = lg.newImage(kd), lg.newImage(inf)
    kImg:setFilter("linear", "linear"); iImg:setFilter("linear", "linear")
    kImg:setWrap("clamp", "clamp"); iImg:setWrap("clamp", "clamp")
    local sh = lg.newShader(TERRAIN_SHADER)
    sh:send("info", iImg)
    sh:send("tiles", { w, h })
    sh:send("seed", { (self.seed % 997) * 0.137, (self.seed % 991) * 0.211 })
    sh:send("px", P)
    local cv = lg.newCanvas(w * P, h * P)
    lg.push("all")
    lg.setCanvas(cv)
    lg.clear(0, 0, 0, 0)
    lg.origin()
    lg.setShader(sh)
    lg.setBlendMode("replace", "premultiplied")
    lg.setColor(1, 1, 1, 1)
    lg.draw(kImg, 0, 0, 0, P, P)
    lg.pop()
    local data = cv:newImageData()
    cv:release(); kImg:release(); iImg:release(); sh:release()
    return data
  end)
  if ok then return res end
  print("terrain: painting on the CPU instead (" .. tostring(res) .. ")")
end

function M:buildImages()
  local w, h = self.w, self.h
  local web = love.system.getOS() == "Web"
  local tiles = self:terrainTiles()
  local P = web and 8 or math.max(8, math.min(16, math.floor(2048 / math.max(w, h))))
  local id = self:terrainGPU(P, tiles)
  if not id then
    P = 8
    id = self:terrainCPU(P, tiles)
  end
  -- (no mipmaps in the browser: WebGL 1 can't mipmap a texture whose size isn't a power of two)
  local ok, img = pcall(love.graphics.newImage, id, { mipmaps = not web })
  if not ok then img = love.graphics.newImage(id) end
  self.image = img
  self.image:setFilter("linear", "linear")
  if not web then pcall(function() self.image:setMipmapFilter("linear") end) end
  self.imagePx = P

  -- minimap image: 1 px per tile
  local mm = love.image.newImageData(w, h)
  for ty = 0, h - 1 do
    for tx = 0, w - 1 do
      local r, g, b = id:getPixel(tx * P + math.floor(P / 2), ty * P + math.floor(P / 2))
      if self.terrain[ty * w + tx] == 4 then r, g, b = 0.12, 0.27, 0.12 end
      mm:setPixel(tx, ty, r, g, b, 1)
    end
  end
  self.mmData = mm
  self.minimap = love.graphics.newImage(mm)
  self.minimap:setFilter("linear", "linear")
end

-- the fallback painter, pixel by pixel on the CPU (slower; used if the graphics card can't)
function M:terrainCPU(P, tiles)
  local w, h = self.w, self.h
  local web = love.system.getOS() == "Web"
  local id = love.image.newImageData(w * P, h * P)
  local terrain, height, river = self.terrain, self.height, self.river
  local wl = self.waterLevel
  local noise = love.math.noise
  local seedX, seedY = (self.seed % 997) * 1.37, (self.seed % 991) * 2.11
  local W_, R_, H_, V_, HT, SH = tiles.W, tiles.R, tiles.H, tiles.V, tiles.HT, tiles.SH
  local GR1, GR2, DIRT = { 0.29, 0.42, 0.22 }, { 0.39, 0.47, 0.24 }, { 0.46, 0.39, 0.26 }
  local HILL, ROCK, SAND = { 0.48, 0.45, 0.31 }, { 0.40, 0.38, 0.37 }, { 0.68, 0.62, 0.43 }
  local SHALLOW, DEEP, FORD = { 0.17, 0.38, 0.52 }, { 0.06, 0.17, 0.35 }, { 0.24, 0.43, 0.48 }
  local floor, sin = math.floor, math.sin
  local inv = 1 / P
  -- noise once per 2x2 pixels (plenty for patches this size, and 4x cheaper)
  local NW = floor(w * P / 2) + 1
  local N1, N2 = {}, {}
  for by = 0, floor(h * P / 2) do
    for bx = 0, NW - 1 do
      local wx, wy = bx * 2 * inv, by * 2 * inv
      N1[by * NW + bx] = noise(wx * 0.07 + seedX, wy * 0.07 + seedY)
      N2[by * NW + bx] = noise(wx * 0.45 + seedY, wy * 0.45 + seedX)
    end
  end
  -- desktop: write the pixels straight into the image's memory (the browser build sets them one by one)
  local ptr
  if not web and id.getFFIPointer and id:getFormat() == "rgba8" then
    local okf, ffi = pcall(require, "ffi")
    if okf then ptr = ffi.cast("uint8_t*", id:getFFIPointer()) end
  end
  local IW = w * P
  local function c8(x) x = x * 255 + 0.5; if x < 0 then return 0 elseif x > 255 then return 255 end return floor(x) end
  for py = 0, h * P - 1 do
    local v = (py + 0.5) * inv - 0.5
    local ty0 = floor(v)
    local fy = v - ty0
    local ya, yb = math.max(0, ty0), math.min(h - 1, ty0 + 1)
    for px = 0, w * P - 1 do
      local u = (px + 0.5) * inv - 0.5
      local tx0 = floor(u)
      local fx = u - tx0
      local xa, xb = math.max(0, tx0), math.min(w - 1, tx0 + 1)
      local i00, i10, i01, i11 = ya * w + xa, ya * w + xb, yb * w + xa, yb * w + xb
      local w00, w10, w01, w11 = (1 - fx) * (1 - fy), fx * (1 - fy), (1 - fx) * fy, fx * fy
      local water = W_[i00] * w00 + W_[i10] * w10 + W_[i01] * w01 + W_[i11] * w11
      local rock = R_[i00] * w00 + R_[i10] * w10 + R_[i01] * w01 + R_[i11] * w11
      local hill = H_[i00] * w00 + H_[i10] * w10 + H_[i01] * w01 + H_[i11] * w11
      local ford = V_[i00] * w00 + V_[i10] * w10 + V_[i01] * w01 + V_[i11] * w11
      local hv = HT[i00] * w00 + HT[i10] * w10 + HT[i01] * w01 + HT[i11] * w11
      local shade = SH[i00] * w00 + SH[i10] * w10 + SH[i01] * w01 + SH[i11] * w11
      -- noise: big soft patches, and a ragged edge for coasts and cliffs
      local ni = floor(py / 2) * NW + floor(px / 2)
      local n1, n2 = N1[ni], N2[ni]
      local grain = (sin(px * 12.9898 + py * 78.233) * 43758.5453) % 1 - 0.5
      local edge = (n2 - 0.5) * 0.28
      -- land: grass, lighter/drier patches, dirt, hills
      local r = lerp(GR1[1], GR2[1], n1)
      local g = lerp(GR1[2], GR2[2], n1)
      local b = lerp(GR1[3], GR2[3], n1)
      local dirt = smooth(0.58, 0.86, n1 * 0.65 + n2 * 0.45)
      r, g, b = lerp(r, DIRT[1], dirt * 0.55), lerp(g, DIRT[2], dirt * 0.55), lerp(b, DIRT[3], dirt * 0.55)
      local k = wl > -0.5 and math.max(0, math.min(1, (hv - wl) * 3)) or 0.5
      r, g = r + k * 0.05, g + k * 0.02
      local hk = smooth(0.35, 0.65, hill + edge * 0.6)
      r, g, b = lerp(r, HILL[1], hk), lerp(g, HILL[2], hk), lerp(b, HILL[3], hk)
      -- the ground darkens at the foot of cliffs
      local ao = 1 - 0.28 * smooth(0.1, 0.5, rock)
      -- cliffs (impassable): grey stone with cracks
      local rk = smooth(0.44, 0.56, rock + edge)
      if rk > 0 then
        local crack = math.abs(n2 - 0.5) < 0.025 and 0.7 or 1
        local rs = (0.9 + n1 * 0.2) * crack
        r, g, b = lerp(r, ROCK[1] * rs, rk), lerp(g, ROCK[2] * rs, rk), lerp(b, ROCK[3] * rs, rk)
        ao = lerp(ao, 1, rk)
      end
      -- Arena river fords: shallow, walkable water
      local fk = smooth(0.4, 0.6, ford + edge * 0.5)
      if fk > 0 then r, g, b = lerp(r, FORD[1], fk), lerp(g, FORD[2], fk), lerp(b, FORD[3], fk) end
      shade = shade * ao
      r, g, b = r * shade, g * shade, b * shade
      -- coast: sand, then foam, then water deepening away from the shore
      local a = 1
      local wv = water + edge
      if wv > 0.4 then
        local sand = smooth(0.4, 0.5, wv)
        r, g, b = lerp(r, SAND[1], sand), lerp(g, SAND[2], sand), lerp(b, SAND[3], sand)
        local wk = smooth(0.52, 0.58, wv)
        if wk > 0 then
          local depth = math.max(0, math.min(1, (wl - hv) * 6))
          depth = math.max(depth * 0.7, smooth(0.6, 1.1, wv)) -- (deeper away from the coast)
          local cr, cg, cb = lerp(SHALLOW[1], DEEP[1], depth), lerp(SHALLOW[2], DEEP[2], depth), lerp(SHALLOW[3], DEEP[3], depth)
          local foam = (1 - smooth(0.56, 0.66, wv)) * 0.55
          cr, cg, cb = lerp(cr, 0.86, foam), lerp(cg, 0.92, foam), lerp(cb, 0.95, foam)
          r, g, b = lerp(r, cr, wk), lerp(g, cg, wk), lerp(b, cb, wk)
          a = 1 - 0.4 * wk -- (marks water for the shimmer)
        end
      elseif fk > 0.5 then
        a = 0.8
      end
      local j = grain * 0.035
      if ptr then
        local o = (py * IW + px) * 4
        ptr[o], ptr[o + 1], ptr[o + 2], ptr[o + 3] = c8(r + j), c8(g + j), c8(b + j), c8(a)
      else
        id:setPixel(px, py, r + j, g + j, b + j, a)
      end
    end
  end
  return id
end

-- How many separate ways in a land unit from base site s has to the Power Core: the ring of tiles
-- CORE_RING steps out from the core's 2x2 patch, walked in order around it; every unbroken stretch
-- of it that s can walk to (and that leads on in to the core) is one opening.
-- (several rings, 1 to 9 tiles out - right beside it is where builders stand - and the tightest counts: mountains can close off a whole basin
-- around the core with one pass some way out, while the ground right by the core is wide open)
M.CORE_RINGS = { 1, 2, 3, 5, 7, 9 }
function M:coreRing(r)
  local n = self.coreNode
  if not n then return {} end
  local x0, y0, x1, y1 = n.x - r, n.y - r, n.x + 1 + r, n.y + 1 + r
  local ring = {}
  for x = x0, x1 do ring[#ring + 1] = { x, y0 } end
  for y = y0 + 1, y1 do ring[#ring + 1] = { x1, y } end
  for x = x1 - 1, x0, -1 do ring[#ring + 1] = { x, y1 } end
  for y = y1 - 1, y0 + 1, -1 do ring[#ring + 1] = { x0, y } end
  return ring
end

function M:coreOpenings(s)
  local n = self.coreNode
  if not n then return 0 end
  local seen = self:landFloodFrom(s.x, s.y)
  if not seen[n.y * self.w + n.x] then return 0 end -- (can't reach the core at all)
  local best = math.huge
  for _, r in ipairs(M.CORE_RINGS) do best = math.min(best, self:ringOpenings(seen, r)) end
  return best
end

function M:ringOpenings(seen, r)
  local ring = self:coreRing(r)
  local open = {}
  for i, p in ipairs(ring) do open[i] = self:inBounds(p[1], p[2]) and seen[p[2] * self.w + p[1]] or false end
  -- count stretches of open tiles around the (circular) ring; a stretch as wide as a whole side of
  -- the ring is more than one way in (a builder can't be stuck behind a gap that wide), so each
  -- full side's width of it counts once more
  local side = 2 * r + 2
  local first
  for i = 1, #ring do if not open[i] then first = i; break end end
  if not first then return 4 end -- (open on every side)
  local ways, len = 0, 0
  for k = 1, #ring do
    local i = (first + k - 1) % #ring + 1
    if open[i] then len = len + 1 end
    if (not open[i] or k == #ring) and len > 0 then
      ways = ways + 1 + math.floor(len / side)
      len = 0
    end
  end
  return ways
end

-- Every base site must reach the core by at least two separate ways in (mountains used to wall it
-- in, leaving builders stuck trying to reach it). When one can't, carve 3-wide land corridors out
-- from the core - north, south, east and west, copied to every symmetric position so the map stays
-- fair - each until it joins land a base can already walk.
function M:ensureCoreAccess()
  local n = self.coreNode
  if not n then return 0 end
  local function worst()
    local m = math.huge
    for _, s in ipairs(self.starts) do m = math.min(m, self:coreOpenings(s)) end
    return m
  end
  if worst() >= 2 then return 0 end
  local w, h = self.w, self.h
  local reach = self:landFloodFrom(self.starts[1].x, self.starts[1].y)
  local carved = 0
  local cx, cy = n.x + 0.5, n.y + 0.5
  for _, d in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
    local joined = 0
    for step = 1, math.max(w, h) do
      local px, py = math.floor(cx + d[1] * step), math.floor(cy + d[2] * step)
      if not self:inBounds(px, py) or px < 2 or py < 2 or px > w - 3 or py > h - 3 then break end
      for k = -1, 1 do
        local tx, ty = px + (d[2] ~= 0 and k or 0), py + (d[1] ~= 0 and k or 0)
        for _, f in ipairs(self.syms) do
          local sx, sy = f(tx, ty)
          if self:inBounds(sx, sy) then
            local i = sy * w + sx
            local t = self.terrain[i]
            if t ~= M.LAND and t ~= M.HILL then self.terrain[i] = M.LAND; carved = carved + 1 end
          end
        end
      end
      -- (well past the core's ring and on land the bases already walk: this corridor is joined)
      if step > M.CORE_RINGS[#M.CORE_RINGS] + 1 and reach[py * w + px] then joined = joined + 1 end
      if joined >= 3 then break end
    end
  end
  if carved > 0 then self:labelComponents() end
  return carved
end

-- the Power Core node: a 2x2 patch of open land as near the middle as possible (clear of deposits)
function M:placeCoreNode()
  local cx, cy = math.floor(self.w / 2) - 1, math.floor(self.h / 2) - 1
  for r = 0, 14 do
    for dy = -r, r do
      for dx = -r, r do
        if math.max(math.abs(dx), math.abs(dy)) == r then
          local x, y = cx + dx, cy + dy
          local ok = true
          for yy = y, y + 1 do for xx = x, x + 1 do
            if not self:inBounds(xx, yy) or self.terrain[yy * self.w + xx] ~= M.LAND or self.deposit[yy * self.w + xx] then ok = false end
          end end
          if ok then
            self.coreNode = { x = x, y = y }
            self.coreTiles = {}
            for yy = y, y + 1 do for xx = x, x + 1 do self.coreTiles[yy * self.w + xx] = true end end
            return
          end
        end
      end
    end
  end
end

return M

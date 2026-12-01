-- Annihilation AI v2 (beta; Settings > Annihilation AI). Everything the classic AI does - its
-- economy, building, defenses, hunters, spotters, nukes, Commander - stays; v2 takes over three
-- decisions through the shared brain (src/brain.lua), with a personality drawn per game:
--   * its posture: strike now, mass up first, harass, or dig in (sets when waves go)
--   * where a wave goes: their base, an outlying expansion, the least defended spot, their army,
--     an exposed Commander
--   * what it builds: the classic mix, tilted to answer what you've got (no AA? more air)
-- Like AI War, it takes the best option more often the higher its level (63% at 5, 95% at 10);
-- level 8+ knows everything you have. Every choice goes in the match log.
local D = require("src.defs")
local U = require("src.util")
local B = require("src.brain")
local Tel = require("src.telemetry")
local AI = require("src.ai")

local AI2 = setmetatable({}, { __index = AI })
AI2.__index = AI2

local ARCHETYPES = {
  { name = "Blitz", weights = { aggression = 1.6, patience = 0.6, raid = 1.0, hold = 0.5, weakness = 1.0, hunt = 1.1, guns = 0.8, air = 1.0, risk = 1.4 } },
  { name = "Siege", weights = { aggression = 0.9, patience = 1.4, raid = 0.6, hold = 1.1, weakness = 0.9, hunt = 0.8, guns = 1.7, air = 0.8, risk = 0.8 } },
  { name = "Raider", weights = { aggression = 1.0, patience = 0.9, raid = 1.8, hold = 0.6, weakness = 1.5, hunt = 1.0, guns = 0.8, air = 1.3, risk = 1.0 } },
  { name = "Fortress", weights = { aggression = 0.6, patience = 1.7, raid = 0.6, hold = 1.8, weakness = 0.8, hunt = 0.9, guns = 1.2, air = 0.9, risk = 0.6 } },
  { name = "Hunter", weights = { aggression = 1.3, patience = 1.0, raid = 1.1, hold = 0.7, weakness = 1.1, hunt = 1.9, guns = 1.0, air = 1.2, risk = 1.1 } },
  { name = "Opportunist", weights = { aggression = 1.1, patience = 1.0, raid = 1.3, hold = 0.9, weakness = 1.9, hunt = 1.1, guns = 1.0, air = 1.1, risk = 0.9 } },
  { name = "Admiral", weights = { aggression = 1.1, patience = 1.1, raid = 1.1, hold = 0.9, weakness = 1.1, hunt = 1.0, guns = 0.9, air = 0.9, risk = 1.0, navy = 2.0 } },
  -- (Rush: the human's own favourite - vehicle plants, then the Commander pushes in with a few units.
  -- Never drawn at random; forced for balance experiments with PA_ARCH / PA_ARCH1 / PA_ARCH2)
  { name = "Rush", weights = { aggression = 2.2, patience = 0.4, raid = 0.6, hold = 0.2, weakness = 1.0, hunt = 1.6, guns = 0.6, air = 0.4, risk = 1.8 } },
  { name = "Skyborne", weights = { aggression = 1.1, patience = 1.1, raid = 1.2, hold = 0.8, weakness = 1.2, hunt = 1.2, guns = 0.7, air = 2.0, risk = 1.0 } },
}
AI2.ARCHETYPES = ARCHETYPES

function AI2.new(world, team, level, profileKey)
  -- its economy runs two levels up (see Game.new); its judgement at the level picked
  local self = AI.new(world, team, math.min(10, (level or 5) + 2), profileKey)
  setmetatable(self, AI2)
  self.diff.level = level or 5
  self.version = 2
  self.isV2 = true
  self.rng = love.math.newRandomGenerator(os.time() + team * 7919 + math.floor(love.math.random() * 1e6))
  -- read the map first (terrain isn't hidden, only units): it decides which personalities fit
  self:readMap()
  self.p = self:pickPersonality(os.getenv("PA_ARCH" .. team) or os.getenv("PA_ARCH"))
  self.level = self.diff.level or level or 5
  self.omniscient = self.level >= 8
  self.baseWave, self.baseGrow, self.baseRaid = self.diff.waveBase, self.diff.waveGrow, self.diff.raidEvery
  -- tempo: v2 plays faster than the classic AI at the same level - it thinks more often, builds
  -- its second and third plants much sooner, stops making constructors earlier, and gets its
  -- first army out the door (its own copy of the profile, so classic games aren't touched)
  local prof = {}
  for k, v in pairs(self.profile) do prof[k] = v end
  self.profile = prof
  local lv = self.level
  self.diff.think = math.max(0.35, self.diff.think * 0.6)
  self.diff.maxFactories = self.diff.maxFactories + 1 + math.floor(lv / 4)
  prof.factoryEcoMul = (prof.factoryEcoMul or 1) * (0.75 - 0.03 * lv)
  self.diff.builderBonus = self.diff.builderBonus - (lv >= 4 and 1 or 0)
  self.diff.firstWave = math.floor(self.diff.firstWave * 0.75)
  self.diff.waveBase = math.max(4, self.diff.waveBase - 1)
  -- and it puts its early metal into land, plants and army, not into specialist plants, towers
  -- and storage it doesn't need yet (Fortress / naval / air personalities aside)
  self.specFrom = (prof.navalFirst or prof.airFirst) and 200 or 300
  -- towers are what stop a Commander diving into the base: a couple at the core by ~2:30
  self.turretFrom = 140
  self.diff.turrets = math.max(2, self.diff.turrets)
  self.storageFrom = 480
  -- air defence it keeps whether or not it has seen aircraft: about one flak per eight land
  -- fighters, and flak riding with the Commander (its Defense Towers cover the base)
  self.flakShare = 0.12
  -- pulling hurt units out of a fight: a skill that grows with level (the Commander's own
  -- escape doesn't depend on this - he always knows to run)
  self.fleeSkill = math.min(1, 0.25 + 0.075 * self.level)
  self.fleeAt = 0.5 + 0.065 * self.level
  self.facPerIncome = tonumber(os.getenv("PA_FPI") or "") or 13
  self.facCap = 10
  self.reserved = {}
  -- personality shapes the opening
  local P = self.p.w
  self.diff.firstWave = math.floor(self.diff.firstWave * (1.25 - 0.3 * P.aggression + 0.15 * P.patience))
  self.diff.turrets = math.max(1, math.floor(self.diff.turrets * (0.6 + 0.45 * P.hold) + 0.5))
  if P.hold >= 1.4 then self.turretFrom = 170 end
  if P.raid >= 1.3 and not self.diff.raidEvery and self.level >= 4 then self.diff.raidEvery = 170 end
  if P.raid >= 1.3 and not self.huntersWanted and self.level >= 3 then self.huntersWanted, self.huntersFrom = 2, 200 end
  self.posture = { }
  self.tgtState = {}
  self:applyMapPlan()
  self.profileName = (self.profileName or "?") .. " v2 (" .. self.p.name .. ")"
  self.announced = false
  return self
end


---------------------------------------------------------------------------
-- Reading the map: what kind of game this ground makes

function AI2:readMap()
  local w = self.world
  local map = w.map
  local T = w.T
  local W, H = map.w * T, map.h * T
  local diag = math.sqrt(W * W + H * H)
  local cx, cy = W / 2, H / 2
  local me = w.teams[self.team]
  local ex, ey = self.enemyX or cx, self.enemyY or cy
  local cR = diag * 0.17
  local tot, inC, out = 0, 0, 0
  local sea = 0
  for _, d in ipairs(map.deposits) do
    local x, y = (d.x + 0.5) * T, (d.y + 0.5) * T
    local v = d.rich and 2.5 or 1
    tot = tot + v
    if d.sea then sea = sea + v end
    local dc = U.dist(x, y, cx, cy)
    if dc < cR then inC = inC + v
    else
      -- outlying: far from both bases and off the centre - raiding ground
      local dm, de = U.dist(x, y, me.startX, me.startY), U.dist(x, y, ex, ey)
      if dm > diag * 0.22 and de > diag * 0.22 then out = out + v end
    end
  end
  tot = math.max(1, tot)
  -- water near the centre and a sea route to their base: a navy can attack here
  local seaC = 0
  if self.seaSet then
    local tx, ty = map:tileAt(cx, cy)
    local best
    for y = 0, map.h - 1, 2 do
      for x = 0, map.w - 1, 2 do
        if self.seaSet[y * map.w + x] then
          local d = math.sqrt((x - tx) ^ 2 + (y - ty) ^ 2) * T
          if not best or d < best then best = d end
        end
      end
    end
    if best then seaC = math.max(0, 1 - best / (diag * 0.3)) end
  end
  local base = U.dist(me.startX, me.startY, ex, ey)
  self.mapRead = {
    center = math.min(1, inC / tot * 2.2),                     -- how much of the metal sits in the middle
    raid = math.min(1, out / tot * 1.2 * math.min(1.3, diag / 3800) * (1 - 0.45 * math.min(1, inC / tot * 2.2))), -- outlying metal, room to reach it, and a centre that doesn't eat everything
    naval = math.min(1, (self.navalReach and 0.45 or 0) + 0.55 * seaC + 0.4 * (sea / tot)),
    rush = math.max(0, 1 - base / (diag * 0.8)),                -- bases close together
    cx = cx, cy = cy, cR = cR, diag = diag,
  }
end

-- personalities that suit the map are more likely (never certain)
function AI2:pickPersonality(forced)
  local m = self.mapRead
  local fit = {
    Blitz = 0.8 + 0.6 * m.rush + 0.4 * m.center, Siege = 0.7 + 0.6 * m.center,
    Raider = 0.3 + 1.4 * m.raid, Fortress = 0.7 + 0.3 * (1 - m.rush),
    Hunter = 0.8 + 0.3 * m.center, Opportunist = 0.6 + 0.5 * m.raid + 0.3 * m.center,
    Admiral = m.naval > 0.55 and (0.2 + 1.6 * m.naval) or 0.02, Skyborne = 0.7, Rush = 0,
  }
  local opts = {}
  for _, a in ipairs(ARCHETYPES) do opts[#opts + 1] = { key = a.name, label = a.name, score = fit[a.name] or 0.5, a = a } end
  local pick
  if forced then for _, o in ipairs(opts) do if o.key == forced then pick = o end end end
  if not pick then
    local tot = 0
    for _, o in ipairs(opts) do tot = tot + o.score end
    local r = self.rng:random() * tot
    for _, o in ipairs(opts) do r = r - o.score; if r <= 0 and not pick then pick = o end end
    pick = pick or opts[1]
  end
  if pick.score <= 0 and not forced then pick = opts[1] end
  local p = { name = pick.a.name, w = {} }
  for k, v in pairs(pick.a.weights) do p.w[k] = v * (0.8 + self.rng:random() * 0.4) end
  p.w.navy = p.w.navy or 1
  return p
end

-- turn the map read + personality into a plan for the game
function AI2:applyMapPlan()
  local m, P, prof = self.mapRead, self.p.w, self.profile
  if self.p.name == "Rush" then
    -- plants and tanks, first push early, the Commander leading it in
    self.rush = true
    self.diff.firstWave, self.diff.waveBase, self.diff.waveGrow = 110, 3, 1
    self.diff.turrets, self.diff.raidEvery = 0, nil
    self.specFrom, self.turretFrom = 99999, 99999
    self.stageK = 0.55
    return
  end
  -- where the army waits between waves: out toward the centre when the centre is the game
  self.stageK = math.min(0.75, (0.2 + 0.55 * m.center) * (0.7 + 0.3 * P.aggression) * (1.15 - 0.35 * (P.hold - 1)))
  -- a navy when the water allows it (Admirals above all)
  if P.navy > 1.3 or (m.naval > 0.7 and self.rng:random() < m.naval * 0.6) then
    prof.navalFirst = true
    self.specFrom = 150
    self.navyPlan = true
    -- a battleship is the point of a navy here: start one as soon as the economy allows
    self.bbFrom, self.bbIncome = 200, 16
  end
  -- with real water on the map, the shipyard is the second plant (land and sea at once):
  -- offshore metal is navy-only, and battleships cover the centre from the coast
  if m.naval > 0.4 and P.navy >= 0.6 then self.yardFrom = self.navyPlan and 120 or 150 end
  -- raiding: how often, and how small a party it will send at unguarded metal
  local rp = m.raid * P.raid
  if rp > 0.35 then
    self.diff.raidEvery = math.floor(180 - 110 * math.min(1, rp))
    self.smallRaids = true
  elseif rp < 0.15 then
    self.diff.raidEvery = nil -- nothing out there worth the trip: everything goes to the centre
  end
  -- the Commander: aggressive personalities send it out to level up
  -- (it levels up by riding with the army - see thinkCommander - not by going off alone)
end

-- the staging point follows the posture and the map
function AI2:updateStage()
  local m = self.mapRead
  local k = self.stageK or 0.3
  local pk = self.posture.choice and self.posture.choice.key
  if pk == "dig" then k = math.min(k, 0.2) elseif pk == "strike" then k = math.min(0.85, k + 0.1) end
  if self.regroup then k = math.min(k, 0.12) end
  -- don't park the army out there before it's an army
  local n = 0
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and not e.def.building and e.def.weapon and e.key ~= "builder" and e.key ~= "commander" and e.def.domain == "land" then n = n + 1 end
  end
  if n < 5 then k = math.min(k, 0.15) end
  local sx, sy = self.baseX + (m.cx - self.baseX) * k, self.baseY + (m.cy - self.baseY) * k
  self.stageX, self.stageY = sx, sy
end

-- raids: small parties at metal nobody is guarding
function AI2:launchRaid(army, inWave)
  if not self.smallRaids then return AI.launchRaid(self, army, inWave) end
  local world = self.world
  local units, buildings = self:enemyUnits()
  local opts = {}
  for _, e in ipairs(buildings) do
    if e.key == "mex" or e.key == "solar" then
      local guard = 0
      for _, b in ipairs(buildings) do if b.def.weapon and U.dist2(b.x, b.y, e.x, e.y) < 420 * 420 then guard = guard + 1 end end
      for _, u in ipairs(units) do if u.def.weapon and U.dist2(u.x, u.y, e.x, e.y) < 500 * 500 then guard = guard + 1 end end
      local far = U.dist(e.x, e.y, self.enemyX, self.enemyY) / self.mapRead.diag
      opts[#opts + 1] = { key = tostring(e), label = e.key, e = e, guard = guard,
        score = (0.3 + far) / (1 + guard * 1.5) * (e.key == "mex" and 1.2 or 1) }
    end
  end
  local o = B.pick(opts, self.level, self.rng)
  if not o then return end
  local fast = { scout = true, gunship = true, bomber = true }
  local want = o.guard == 0 and self.rng:random(1, 2) or 4
  local squad = {}
  for _, u in ipairs(army) do
    if not inWave[u] and fast[u.key] and #squad < want and not u.disarmed and not (self.isHunter and self.isHunter[u]) and not (self.spotters and self.spotters[u]) then
      local layer = world:layerOf(u)
      if not layer or world.map:canReach(layer, u.x, u.y, o.e.x, o.e.y, u.def.weapon.range) then squad[#squad + 1] = u end
    end
  end
  if #squad < math.min(want, o.guard == 0 and 1 or 3) then return end
  self.lastRaid = world.time
  self.raidSquad = squad
  Tel.note(world, "raid", self.team, string.format("%d %s at a %s (%s)", #squad, #squad == 1 and "raider" or "raiders", o.e.key,
    o.guard == 0 and "unguarded" or "guarded"))
  for _, u in ipairs(squad) do
    world:issue(u, { type = "amove", x = o.e.x + self.rng:random(-30, 30), y = o.e.y + self.rng:random(-30, 30) })
    self.wave[u] = true
    inWave[u] = true
  end
end

-- the Commander: the classic logic first (spending upgrades, nukes, retreating when hurt,
-- hunting for XP...). If that leaves it on build duty, a v2 Commander that isn't timid goes up
-- behind the army at the staging point - it levels up by fighting there, and the base can spare
-- it once a few constructors are running
function AI2:thinkCommander()
  -- (the classic code sends a Commander that isn't on build duty straight home; at the front is
  -- where we want it, so it goes in looking like build duty)
  if self.cmdMode == "front" then self.cmdMode = "build" end
  local before = self.cmdMode
  local w = self.world
  local c = w.teams[self.team].commander
  -- while it's handling a fight at home (or getting out of shellfire) the classic logic would
  -- flip it back and forth every second; let v2 see that through
  if (self.cmdMode == "homefight" or self.cmdMode == "evade") and c and c.alive and w.time < (self.cmdHoldUntil or 0) then
    self:guardCommander(c, before)
    self:goForTheKill()
    return
  end
  AI.thinkCommander(self)
  if c and c.alive and c.key == "commander" then
    self:guardCommander(c, before)
    self:goForTheKill()
  end
  if not c or not c.alive or c.key ~= "commander" or self.cmdMode ~= "build" then return end
  local P = self.p.w
  -- early on, like a player would: once the first plant is up, the Commander walks to the middle
  -- and claims the Power Core and the metal there - while it's quiet, with flak at his side
  if self:commanderToCentre(c) then return end
  if P.hold > 1.4 or w.time < (self.rush and 100 or 110) or c.hp < c.maxhp * (self.rush and 0.45 or 0.7) then return end
  local builders, army = 0, 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team then
      if e.key == "builder" then builders = builders + 1
      elseif e.def.weapon and not e.def.building and e.key ~= "commander" and U.dist2(e.x, e.y, self.stageX, self.stageY) < 500 * 500 then army = army + 1 end
    end
  end
  if builders < 2 then return end
  -- ride with an attack wave (from behind), or wait with the army at the staging point
  local wl, wx, wy = 0, 0, 0
  for u in pairs(self.wave) do
    if u.alive and u.def.domain == "land" and u.key ~= "scout" then wl, wx, wy = wl + 1, wx + u.x, wy + u.y end
  end
  local tx, ty, why
  if wl >= (self.rush and 2 or 3) then
    wx, wy = wx / wl, wy / wl
    local bx, by = U.norm(self.baseX - wx, self.baseY - wy)
    tx, ty, why = wx + bx * 150, wy + by * 150, "with the wave"
  elseif army >= 2 then
    local bx, by = U.norm(self.baseX - self.stageX, self.baseY - self.stageY)
    tx, ty, why = self.stageX + bx * 120, self.stageY + by * 120, "at the staging point"
  else
    return
  end
  -- danger there (more than our side can handle): stay home
  if self:strengthNear(tx, ty, 600, true) > self:strengthNear(tx, ty, 600, false) * (self.rush and 2.2 or 1.3) + (self.rush and 900 or 400) then return end
  if self.cmdMode ~= "front" and not self.frontNoted then
    self.frontNoted = true
    Tel.note(w, "commander", self.team, "goes forward " .. why .. " to fight and level up")
  end
  self.cmdMode = "front"
  if #c.orders == 0 or U.dist(c.x, c.y, tx, ty) > 260 then
    w:issue(c, { type = "amove", x = tx, y = ty })
  end
end

-- losing the Commander loses the game. When it's in trouble: nearby units turn to cover it, and
-- if our army is closer and strong enough, it falls back behind the army (guns still up)
-- instead of powering down for the long run home
-- A functional navy, not a pile of ships. Every ship type gets a job or isn't built:
--  - destroyers in numbers only when they can reach something (water at the centre, a sea route
--    to the enemy); otherwise a couple to guard home water, plus enough to answer enemy ships
--  - battleships only when one can park in range of the centre and the economy carries it, and
--    never without patrol boats to screen it (two each) - boats come first
--  - patrol boats: eyes for the destroyers and screens for the battleships, no more
--  - submarines only to hunt enemy ships (battleships above all)
-- Nothing left to do: the shipyard idles and the metal goes to the land war.
function AI2:fleetPlan(t, canBB)
  local w = self.world
  local function have(k) return self:countPlanned(k) + self:queued(k) end
  local boats, dds, subs, bbs = have("boat"), have("destroyer"), have("sub"), have("battleship")
  local enemyShips, enemyBB = 0, 0
  for _, e in ipairs(self:enemyUnits()) do
    if e.def.domain == "sea" or e.def.domain == "sub" then
      if e.def.weapon then enemyShips = enemyShips + 1 end
      if e.key == "battleship" then enemyBB = enemyBB + 1 end
    end
  end
  if self.centreWater == nil then self:centreFleet() end
  local centre = self.centreWater and true or false
  local reach = self.navalReach and true or false
  -- battleship: worth it only with a firing position on the centre
  local bbUseful = false
  if canBB then
    local b = { x = 0, y = 0 }
    local px = self:bbParkSpot(b)
    bbUseful = px ~= nil
  end
  local caps = {
    destroyer = (centre and 5 or (reach and 3 or 2)) + math.ceil(enemyShips * 0.6),
    battleship = bbUseful and math.min(2, 1 + math.floor(math.max(0, t - 540) / 300)) or 0,
    sub = enemyBB * 2 + (enemyShips >= 4 and 2 or 0),
  }
  caps.boat = 1 + (centre and 1 or 0) + 2 * math.max(bbs, caps.battleship > bbs and bbs + 1 or bbs)
  caps.destroyer = math.min(8, caps.destroyer)
  caps.boat = math.min(7, caps.boat)
  -- the opening: eyes first, then a fighting ship
  if boats < 1 then return "boat" end
  if dds < 1 then return "destroyer" end
  -- a battleship is wanted: its screen comes first
  if caps.battleship > bbs and boats < 2 * (bbs + 1) and boats < caps.boat then return "boat" end
  local wts = {}
  if dds < caps.destroyer then wts.destroyer = 35 end
  if bbs < caps.battleship then wts.battleship = 30 end
  if boats < caps.boat then wts.boat = 20 end
  if subs < caps.sub then wts.sub = 25 + enemyBB * 20 end
  if not next(wts) then
    if not self.fleetFullNoted then
      self.fleetFullNoted = true
      Tel.note(w, "navy", self.team, string.format("fleet has what it needs (%d boats, %d destroyers, %d battleships, %d subs): shipyard idles",
        boats, dds, bbs, subs))
    end
    return nil
  end
  return self:pick(wts)
end

-- Battleships guard the middle: the gun reaches 4000, so the best spot is our own water
-- nearest the centre - everything our units (and a Power Core) can see there is in range, and
-- the ship stays on our side, under our cover, instead of sailing into theirs
function AI2:bbParkSpot(b)
  local w = self.world
  if self.bbPark == nil then
    self.bbPark = false
    local map = w.map
    local cx, cy
    if map.coreNode then cx, cy = map:center(map.coreNode.x, map.coreNode.y) else cx, cy = map.w * w.T / 2, map.h * w.T / 2 end
    local best, bs
    for _, k in ipairs({ 0.55, 0.4, 0.25, 0.7 }) do
      local x, y = self:waterNear(self.baseX + (cx - self.baseX) * k, self.baseY + (cy - self.baseY) * k, 40)
      if x then
        local dc, de = U.dist(x, y, cx, cy), U.dist(x, y, self.enemyX or cx, self.enemyY or cy)
        local db = U.dist(x, y, self.baseX, self.baseY)
        -- in range of the centre, nearer us than them
        if dc < D.units.battleship.weapon.range * 0.85 and db < de then
          local sc = dc + 0.5 * db
          if not bs or sc < bs then best, bs = { x = x, y = y }, sc end
        end
      end
    end
    if best then
      self.bbPark = best
      Tel.note(w, "navy", self.team, string.format("battleships take station %d from the centre to cover it", math.floor(U.dist(best.x, best.y, cx, cy))))
    end
  end
  if not self.bbPark then return nil end
  -- spread several ships out a little
  local k = 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.key == "battleship" then k = k + 1; if e == b then break end end
  end
  local a = k * 2.3
  local x, y = self:waterNear(self.bbPark.x + math.cos(a) * 90 * (k - 1), self.bbPark.y + math.sin(a) * 90 * (k - 1), 6)
  return x or self.bbPark.x, y or self.bbPark.y
end

-- could what's around (x, y) kill the Commander before he gets away? He's tanky and early
-- armies are small, so most of the time the answer is no. Ground units he can outrun once he
-- turns for home (a few seconds of fire); aircraft chase him all the way, so against air he needs
-- to survive the whole run home - unless flak rides with him. Returns ok, plus the seconds it
-- would take everything there to kill him, and the air alone
function AI2:commanderSafe(c, x, y, r)
  local w = self.world
  local ground, air, flak = 0, 0, 0
  w:query(x, y, r + 300, function(e)
    if not e.alive or (e.built or 1) < 1 or e.disarmed then return end
    local wp = e.def.weapon
    if self:isHostile(e.team) then
      if wp and wp.targets and wp.targets.land and U.dist2(x, y, e.x, e.y) < (r + (wp.range or 0)) ^ 2 then
        local dps = (wp.damage or 0) * (wp.shots or 1) / math.max(0.1, wp.reload or 1) * (1 + 0.1 * (e.level or 0))
        if e.def.domain == "air" then air = air + dps elseif not e.def.building then ground = ground + dps
        elseif U.dist2(x, y, e.x, e.y) < r * r then ground = ground + dps end
      end
    elseif e.team == self.team and e.key == "flak" and U.dist2(c.x, c.y, e.x, e.y) < 450 * 450 then
      flak = flak + 1
    end
  end)
  -- flak at his side shoots the aircraft down as they come: each truck roughly halves what gets through
  air = air * (0.5 ^ math.min(2, flak))
  local hp = c.hp
  local killT = (ground + air) > 0 and hp / (ground + air) or math.huge
  local airT = air > 0 and hp / air or math.huge
  local tm = w.teams[self.team]
  local home = tm and tm.startX and U.dist(x, y, tm.startX, tm.startY) or 1500
  local runHome = home / math.max(30, (c.def.speed or 50) * 1.25)
  -- (careful above level 5: a little more margin)
  local margin = self.level > 5 and 1.25 or 1
  local ok = killT > 12 * margin and airT > runHome * margin
  return ok, killT, airT
end

function AI2:commanderToCentre(c)
  local w = self.world
  local t = w.time
  self.cmdReserved = false
  if self.rush or t < 70 or t > 480 or c.hp < c.maxhp * 0.65 then return false end
  if self.p.w.hold > 1.4 then return false end
  local map = w.map
  local cn = map.coreNode
  local cx, cy
  if cn then cx, cy = map:center(cn.x, cn.y) else cx, cy = map.w * w.T / 2, map.h * w.T / 2 end
  -- a plant first (that's how a player opens)
  local plants = 0
  for _, e in ipairs(w.entities) do if e.alive and e.team == self.team and e.def.factory and e.built >= 1 then plants = plants + 1 end end
  if plants < 1 then return false end
  -- a couple of fighting units out (they'll be heading the same way): he goes with them
  local army = 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.def.weapon and not e.def.building and e.key ~= "commander"
      and e.key ~= "builder" and e.built >= 1 and e.def.domain ~= "sea" and e.def.domain ~= "sub" then army = army + 1 end
  end
  if army < 2 and t < 150 then return false end
  -- the one real danger: something there that can kill him before he gets away (air, above all)
  local safe, killT = self:commanderSafe(c, cx, cy, 650)
  if not safe then
    if not self.centreUnsafeNoted then
      self.centreUnsafeNoted = true
      Tel.note(w, "commander", self.team, string.format("stays off the centre: what's there could kill him in %.0fs", killT))
    end
    return false
  end
  local job
  if cn and not map.blocked[cn.y * map.w + cn.x] and not self.coreClaimed and w:canPlace("powercore", cn.x, cn.y, self.team, "land") then
    job = { type = "build", key = "powercore", tx = cn.x, ty = cn.y }
  else
    local best, bd
    for _, dp in ipairs(map.deposits) do
      if not dp.sea then
        local x, y = map:center(dp.x, dp.y)
        local d = U.dist2(x, y, cx, cy)
        if d < 750 * 750 and (not bd or d < bd) and w:canPlace("mex", dp.x, dp.y, self.team, "land") then best, bd = dp, d end
      end
    end
    if best then job = { type = "build", key = "mex", tx = best.x, ty = best.y } end
  end
  -- nothing to build there (it's taken, or all claimed): hold the centre and fight for it -
  -- that's where he levels up and where he props up a small army
  local hold = false
  if not job then
    if U.dist(c.x, c.y, cx, cy) < 300 and #c.orders > 0 then self.cmdReserved = true; return true end
    job = { type = "amove", x = cx + self.rng:random(-80, 80), y = cy + self.rng:random(-80, 80) }
    hold = true
  end
  -- wanted at the centre: the economy stops handing him home jobs; he finishes what he's on (just
  -- that - anything queued after it is dropped), then goes
  self.cmdReserved = true
  if #c.orders > 1 then for i = #c.orders, 2, -1 do c.orders[i] = nil end end
  if #c.orders > 0 and c.orders[1].type == "build" then return false end
  if job.key == "powercore" then self.coreClaimed = true end
  w:issue(c, job)
  if not self.centreNoted then
    self.centreNoted = true
    Tel.note(w, "commander", self.team, hold and "walks to the centre to fight for it and level up"
      or ("walks to the centre to claim " .. (job.key == "powercore" and "the Power Core" or "the metal there")))
  end
  return true
end

-- one or two flak trucks stay with the Commander wherever it goes (gunships are what kill it)
function AI2:escortFlak(c)
  local w = self.world
  if w.time < (self.nextEscort or 0) then return end
  self.nextEscort = w.time + 2
  local have, flak = {}, {}
  for u in pairs(self.reserved) do
    if u.key == "flak" then
      if u.alive and not u.disarmed then have[#have + 1] = u else self.reserved[u] = nil end
    end
  end
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.key == "flak" and e.built >= 1 and not e.disarmed and not self.reserved[e] then flak[#flak + 1] = e end
  end
  local want = (#have + #flak) >= 3 and 2 or ((#have + #flak) >= 1 and 1 or 0)
  table.sort(flak, function(a, b) return U.dist2(a.x, a.y, c.x, c.y) < U.dist2(b.x, b.y, c.x, c.y) end)
  local i = 1
  while #have < want and flak[i] do
    self.reserved[flak[i]] = true
    self.wave[flak[i]] = nil
    have[#have + 1] = flak[i]
    i = i + 1
  end
  if #have > 0 and not self.escortNoted then
    self.escortNoted = true
    Tel.note(w, "commander", self.team, string.format("%d flak truck%s ride with the Commander", #have, #have > 1 and "s" or ""))
  end
  -- keep them a little behind it (toward home), close enough to cover it
  local bx, by = U.norm(self.baseX - c.x, self.baseY - c.y)
  for k, u in ipairs(have) do
    local side = (k == 1) and 1 or -1
    local tx, ty = c.x + bx * 70 - by * 50 * side, c.y + by * 70 + bx * 50 * side
    if U.dist(u.x, u.y, tx, ty) > 140 then w:issue(u, { type = "move", x = tx, y = ty }) end
  end
end

function AI2:guardCommander(c, before)
  local w = self.world
  self:escortFlak(c)
  local danger = self:strengthNear(c.x, c.y, 500, true)
  local hpf = c.hp / c.maxhp
  local tm = w.teams[self.team]
  -- being hit by something it can't see (artillery out in the fog): get out early
  local hf = c.hitFrom
  local unseen = hf and w.time - hf.t < 2 and self:strengthNear(c.x, c.y, 450, true) <= 0
  if c.lastHit and w.time - c.lastHit < 2 and hpf < 0.62 and self.cmdMode ~= "retreat" and self.cmdMode ~= "covered"
    and self.cmdMode ~= "homefight" and self.cmdMode ~= "evade" then
    if unseen then
      -- shelled from out of sight (artillery): get out of its reach, sideways and back - running
      -- home in a straight line can mean running down the guns' line of fire. Guns stay up
      local ax, ay = U.norm(c.x - hf.x, c.y - hf.y)
      local hx, hy = U.norm(tm.startX - c.x, tm.startY - c.y)
      local dx, dy = U.norm(ax * 0.7 + hx * 0.5, ay * 0.7 + hy * 0.5)
      local map = w.map
      local tx, ty = map:tileAt(c.x + dx * 420, c.y + dy * 420)
      local nx, ny = map:nearestTile(math.max(1, math.min(map.w - 2, tx)), math.max(1, math.min(map.h - 2, ty)),
        function(x, y) return map:passable("land", x, y) end, 10)
      if nx then
        local fx, fy = map:center(nx, ny)
        c.disarmed = nil
        self.cmdMode, self.cmdHoldUntil = "evade", w.time + 6
        w:issue(c, { type = "move", x = fx, y = fy })
        Tel.note(w, "commander", self.team, string.format("shelled from out of sight at %d%%: moves out of range", math.floor(hpf * 100)))
      end
    else
      self.cmdMode = "retreat"
      local hx, hy = w:homeOf(self.team)
      w:issue(c, { type = "retreat", x = hx, y = hy })
      Tel.note(w, "commander", self.team, string.format("taking fire at %d%%: pulls out", math.floor(hpf * 100)))
    end
  end
  if self.cmdMode == "evade" and w.time >= (self.cmdHoldUntil or 0) then self.cmdMode = nil end
  -- out in the field and something arrives that could kill him faster than he could run (a
  -- gunship pack, above all): leave now, while he's still healthy, not at 60%
  if (self.cmdMode == "build" or self.cmdMode == "front") and hpf >= 0.62 and w.time >= (self.nextSafeCheck or 0) then
    self.nextSafeCheck = w.time + 1
    local tm2 = w.teams[self.team]
    local out = tm2 and tm2.startX and U.dist(c.x, c.y, tm2.startX, tm2.startY) > 700
    if out then
      local safe, killT, airT = self:commanderSafe(c, c.x, c.y, 450)
      if not safe and self.rng:random() < B.sharpness(self.level) + 0.3 then
        self.cmdMode = "retreat"
        w:issue(c, { type = "retreat", x = tm2.startX, y = tm2.startY })
        if w.time - (self.pullNoted or -99) > 20 then
          self.pullNoted = w.time
          Tel.note(w, "commander", self.team, string.format("pulls out early: what's coming could kill him in %.0fs%s", killT,
            airT < math.huge and string.format(" (air alone %.0fs)", airT) or ""))
        end
      end
    end
  end
  -- home, but the fight followed it there: sitting powered down at the spawn is death. Fight
  -- with the base if that's a fight it can win, otherwise slip away (guns up) and come back
  local spawnD = U.dist(c.x, c.y, tm.startX, tm.startY)
  if (self.cmdMode == "retreat" or self.cmdMode == "homefight") and spawnD < 260 and danger > 0 then
    local support = self:strengthNear(c.x, c.y, 550, false)
    c.disarmed = nil
    local th = self:enemyNearBase()
    self.cmdHoldUntil = w.time + 5
    if support + 500 * hpf >= danger * 0.75 and th then
      self.cmdMode = "homefight"
      w:issue(c, { type = "amove", x = th.x, y = th.y })
    else
      local ex, ey, n = 0, 0, 0
      w:query(c.x, c.y, 650, function(e)
        if e.alive and self:isHostile(e.team) and e.def.weapon then ex, ey, n = ex + e.x, ey + e.y, n + 1 end
      end)
      local ax, ay = -self.dirX, -self.dirY
      if n > 0 then ax, ay = U.norm(c.x - ex / n, c.y - ey / n) end
      local fx, fy = self:escapePoint(c)
      if U.dist(fx, fy, c.x, c.y) < 300 then fx, fy = c.x + ax * 600, c.y + ay * 600 end
      self.cmdMode = "homefight"
      w:issue(c, { type = "move", x = fx, y = fy })
    end
    if not self.homeNoted then
      self.homeNoted = true
      Tel.note(w, "commander", self.team, "the fight followed it home: powers up instead of waiting to be killed")
    end
  elseif self.cmdMode == "homefight" and danger <= 0 then
    self.cmdMode = nil
  end
  if danger <= 0 then return end
  local trouble = self.cmdMode == "retreat" or hpf < 0.7
  if not trouble then return end
  -- bodyguard: the nearest fighting units (not the hunters or spotters) go to it
  local near = {}
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.def.weapon and not e.def.building and e.key ~= "commander" and e.key ~= "builder"
      and not e.disarmed and e.def.domain ~= "sea" and e.def.domain ~= "sub" and not (self.isHunter and self.isHunter[e]) then
      local d = U.dist(e.x, e.y, c.x, c.y)
      if d < 900 then near[#near + 1] = { e = e, d = d } end
    end
  end
  table.sort(near, function(a, b) return a.d < b.d end)
  for i = 1, math.min(8, #near) do
    local e = near[i].e
    local o = e.orders[1]
    if not (o and o.guardCmd) then w:issue(e, { type = "amove", x = c.x, y = c.y, guardCmd = true }) end
    self.wave[e] = nil
  end
  if #near > 0 and not self.guardNoted then
    self.guardNoted = true
    Tel.note(w, "commander", self.team, string.format("in trouble: %d units cover it", math.min(8, #near)))
  end
  -- just started a retreat, but our army nearby is the safer place: fall back to it, armed
  if self.cmdMode == "retreat" and before ~= "retreat" and hpf > 0.3 then
    local ax, ay, n, str = 0, 0, 0, 0
    for i = 1, math.min(12, #near) do ax, ay, n = ax + near[i].e.x, ay + near[i].e.y, n + 1 end
    if n >= 4 then
      ax, ay = ax / n, ay / n
      str = self:strengthNear(ax, ay, 500, false)
      local home = U.dist(c.x, c.y, self.baseX, self.baseY)
      if str > danger * 1.2 and U.dist(c.x, c.y, ax, ay) < home * 0.6 then
        local bx, by = U.norm(ax - c.x, ay - c.y)
        c.disarmed = nil
        self.cmdMode = "covered"
        w:issue(c, { type = "move", x = ax + bx * 120, y = ay + by * 120 })
      end
    end
  end
end

-- go for the kill: their Commander, hurt or running, within reach of our units -> chase it down
-- (how reliably it seizes the moment grows with level)
function AI2:goForTheKill()
  local w = self.world
  if w.time < (self.nextKill or 0) then return end
  self.nextKill = w.time + 2
  local units = self:enemyUnits()
  for _, e in ipairs(units) do
    if e.key == "commander" and e.alive then
      local weak = e.hp / e.maxhp < 0.55 or w:isFleeing(e) or e.disarmed
      if weak and self.rng:random() < B.sharpness(self.level) then
        local hunters = {}
        for _, u in ipairs(w.entities) do
          if u.alive and u.team == self.team and u.def.weapon and not u.def.building and u.key ~= "commander" and u.key ~= "builder"
            and not u.disarmed and U.dist2(u.x, u.y, e.x, e.y) < 800 * 800 and w:canTarget(u, e) then
            hunters[#hunters + 1] = u
          end
        end
        -- is it worth it? At his drop pod he repairs even under fire, and his towers shoot back:
        -- if ten of ours can't take him down in about 12 seconds, hit the economy instead
        local worth = true
        local regen, atHome = w:commanderRegenUnderFire(e)
        if atHome and #hunters >= 2 then
          local dps = 0
          for i = 1, math.min(10, #hunters) do
            local u = hunters[i]
            local wpn = u.def.weapon
            dps = dps + wpn.damage * (1 + 0.15 * (u.level or 0)) / wpn.reload
          end
          local towers = 0
          w:query(e.x, e.y, 420, function(t) if t.alive and (t.key == "turret" or t.key == "basetower") and t.team == e.team and t.built >= 1 then towers = towers + 1 end end)
          local net = dps * (1 - 0.08 * towers) - regen
          local ttk = net > 0 and e.hp / net or 999
          if ttk > (self.pressing and 30 or 12) then
            worth = false
            if w.time - (self.notWorthNoted or -99) > 30 then
              self.notWorthNoted = w.time
              Tel.note(w, "kill", self.team, string.format("their Commander is home (repairs %d/s, %d towers): about %ds to kill - not worth it, hits the economy instead",
                math.floor(regen), towers, math.min(99, math.floor(ttk))))
            end
          end
        end
        if #hunters >= 2 and worth then
          for i = 1, math.min(10, #hunters) do
            w:issue(hunters[i], { type = "attack", target = e })
            self.wave[hunters[i]] = true
          end
          if w.time - (self.killNoted or -99) > 20 then
            self.killNoted = w.time
            Tel.note(w, "kill", self.team, string.format("their Commander is %s: %d units go for it",
              (w:isFleeing(e) or e.disarmed) and "running" or "hurt", math.min(10, #hunters)))
          end
        end
      end
    end
  end
end

---------------------------------------------------------------------------
-- What it knows about you

function AI2:enemyUnits()
  local w = self.world
  if self.euCache and w.time - self.euCache.t < 1 then return self.euCache.u, self.euCache.b end
  local out, buildings = {}, {}
  for _, e in ipairs(w.entities) do
    if e.alive and e.team and self:isHostile(e.team) then
      if e.def.building then
        if self.omniscient or self.known[e] then buildings[#buildings + 1] = e end
      elseif self.omniscient or self:sees(e) then
        out[#out + 1] = e
      end
    end
  end
  self.euCache = { t = w.time, u = out, b = buildings }
  return out, buildings
end

-- does this AI's side see the unit right now (a unit or building of ours within sight)?
function AI2:sees(e)
  local w = self.world
  local hit = false
  w:query(e.x, e.y, 480, function(o)
    if not hit and o.alive and o.team == self.team and o.def.sight and U.dist2(o.x, o.y, e.x, e.y) <= w:sightOf(o) ^ 2 then hit = true end
  end)
  return hit
end

local function value(e)
  local c = e.def.cost
  return c and (c.metal + c.energy / 10) or 50
end

---------------------------------------------------------------------------
-- Posture: when waves go

-- Losing the trades: a beaten AI used to keep feeding its army in a few units at a time while its
-- economy froze. Now, when the last minute went badly (it lost far more than it killed), it pulls
-- everything home behind its towers, stops sending small waves and raids, keeps expanding where
-- it's safe, and comes back only with a real army
local function unitValue(key)
  local d = D.units[key]
  local c = d and d.cost
  return c and (c.metal + c.energy / 10) or 60
end

function AI2:thinkRegroup(t, ours, theirs)
  local w = self.world
  local tel = w.tel
  if not tel or t < 120 then return false end
  local lost, killed = 0, 0
  for i = #tel.kills, 1, -1 do
    local k = tel.kills[i]
    if t - k.t > 60 then break end
    local d = D.units[k.vk]
    if d and not d.building and k.vk ~= "builder" then
      if k.vt == self.team then lost = lost + unitValue(k.vk)
      elseif k.at == self.team and k.vt and self:isHostile(k.vt) then killed = killed + unitValue(k.vk) end
    end
  end
  local d = self.diff
  if not self.regroup then
    if lost > 700 and lost > killed * 1.8 then
      self.regroup = { since = t, minUntil = t + 75 }
      self.savedRaid, self.savedSmall = d.raidEvery, self.smallRaids
      Tel.note(w, "regroup", self.team, string.format("losing the trades (lost %d, killed %d in the last minute): pulls back home, builds up before attacking again",
        math.floor(lost), math.floor(killed)))
    else
      return false
    end
  end
  -- out of it once the army is back up to a real fight (or after a long while)
  local ready = ours > theirs * (self.omniscient and 1.0 or 0.8) and ours > self.baseWave * 250
  if (t > self.regroup.minUntil and ready) or t - self.regroup.since > 240 then
    self.regroup = nil
    d.raidEvery, self.smallRaids = self.savedRaid, self.savedSmall
    Tel.note(w, "regroup", self.team, string.format("army back up (%d vs their %d): goes on the attack again", math.floor(ours), math.floor(theirs)))
    self.nextPosture = 0
    return false
  end
  -- while regrouping: big waves only, no raids, keep growing the economy
  d.waveBase, d.waveGrow, d.raidEvery = math.floor(self.baseWave * 2 + 0.5), self.baseGrow + 1, nil
  self.smallRaids = false
  if self.baseEco then d.expandMul = self.baseEco.expand end
  return true
end

function AI2:thinkPosture()
  local w = self.world
  local P = self.p.w
  local t = w.time
  if t < (self.nextPosture or 0) then return end
  self.nextPosture = t + 12
  local units = self:enemyUnits()
  local theirs = 0
  for _, e in ipairs(units) do if e.def.weapon then theirs = theirs + value(e) end end
  local ours, home = 0, 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and not e.def.building and e.def.weapon and e.key ~= "builder" then
      ours = ours + value(e)
      if U.dist(e.x, e.y, self.baseX, self.baseY) < 900 then home = home + value(e) end
    end
  end
  local odds = ours / math.max(1, ours + theirs * (self.omniscient and 1 or 1.3))
  local threat = self:enemyNearBase() and 1 or 0
  local since = t - (self.lastWave or -999)
  self:balanceArmy(ours)
  if self:thinkRegroup(t, ours, theirs) then return end
  local opts = {
    { key = "strike", label = "strike now", score = 0.55 * P.aggression * (0.3 + odds) * (P.risk ^ 0.5) * (since > 90 and 1.2 or 0.7) },
    { key = "mass", label = "mass up first", score = 0.5 * P.patience * (1.25 - odds) },
    { key = "harass", label = "harass", score = 0.42 * P.raid * (0.6 + 0.4 * odds) },
    { key = "dig", label = "dig in", score = 0.35 * P.hold * (0.6 + threat) * (1.3 - odds) },
  }
  local o, ch = B.commit(self.posture, opts, self.level, self.rng, t, { reconsider = 70, minHold = 30, margin = 1.3 })
  if not o then return end
  if ch then Tel.note(w, "posture", self.team, B.explain(opts, o)) end
  local d = self.diff
  if o.key == "strike" then
    d.waveBase, d.waveGrow, d.raidEvery = math.max(4, math.floor(self.baseWave * 0.65)), self.baseGrow, self.baseRaid
  elseif o.key == "mass" then
    d.waveBase, d.waveGrow, d.raidEvery = math.floor(self.baseWave * 1.4 + 0.5), self.baseGrow + 1, self.baseRaid
  elseif o.key == "harass" then
    d.waveBase, d.waveGrow, d.raidEvery = self.baseWave, self.baseGrow, 90
  else
    d.waveBase, d.waveGrow, d.raidEvery = math.floor(self.baseWave * 1.7 + 0.5), self.baseGrow + 1, self.baseRaid
  end
end

-- an economy is only worth what it fields. Past 2:30, a standing army worth about 25 seconds of
-- income (more for aggressive personalities) is the floor; below it, v2 stops expanding, stops
-- adding specialist plants and constructors, and puts everything into units until it's back
function AI2:balanceArmy(ours)
  local w = self.world
  local tm = w.teams[self.team]
  if not self.baseEco then self.baseEco = { expand = self.diff.expandMul, spec = self.specFrom, builders = self.diff.builderBonus } end
  if w.time < 150 then return end
  local want = tm.mIncome * 25 * (0.8 + 0.25 * self.p.w.aggression)
  local short = ours < want
  if short and not self.arming then
    self.arming = true
    self.diff.expandMul = self.baseEco.expand * 0.35
    self.specFrom = 99999
    self.diff.builderBonus = self.baseEco.builders - 2
    self.navyPaused = true
    Tel.note(w, "economy", self.team, string.format("army %d is thin for %.0f metal/s (wants %d): stops expanding, builds units", math.floor(ours), tm.mIncome, math.floor(want)))
  elseif self.arming and ours > want * 1.15 then
    self.arming = false
    self.diff.expandMul, self.specFrom, self.diff.builderBonus = self.baseEco.expand, self.baseEco.spec, self.baseEco.builders
    self.navyPaused = false
    Tel.note(w, "economy", self.team, string.format("army %d is enough: back to growing", math.floor(ours)))
  end
end

function AI2:thinkArmy()
  if not self.announced and self.world.tel then
    self.announced = true
    Tel.note(self.world, "personality", self.team, string.format("%s, level %d%s", self.p.name, self.level,
      self.omniscient and ", sees everything" or ""))
    local m = self.mapRead
    Tel.note(self.world, "map read", self.team, string.format("centre %.2f, raiding %.2f, navy %.2f%s (water %d tiles), rush %.2f -> stage %.0f%% of the way to the centre%s",
      m.center, m.raid, m.naval, self.navalReach and " (sea route to their base)" or "", self.waterSize or 0, m.rush, (self.stageK or 0) * 100,
      self.navyPlan and ", building a navy" or ""))
  end
  self:thinkPosture()
  self:updateStage()
  self.tgtPick = nil -- a fresh target choice for any wave launched this think
  local r = AI.thinkArmy(self)
  self:centreFleet()
  self:sendHurtHome()
  self:defendHome()
  return r
end

-- Where the water reaches the middle, destroyers go and hold it: they're the sea's brawlers,
-- and from there they fight for the Power Core alongside the army
function AI2:centreFleet()
  local w = self.world
  if self.centreWater == nil then
    self.centreWater = false
    local map = w.map
    local cx, cy
    if map.coreNode then cx, cy = map:center(map.coreNode.x, map.coreNode.y) else cx, cy = map.w * w.T / 2, map.h * w.T / 2 end
    local x, y = self:waterNear(cx, cy, 16)
    if x and U.dist(x, y, cx, cy) < 700 then
      self.centreWater = { x = x, y = y }
      Tel.note(w, "navy", self.team, string.format("water reaches the centre (%d from the core): destroyers will hold it", math.floor(U.dist(x, y, cx, cy))))
    end
  end
  local cw = self.centreWater
  if not cw then return end
  local n = 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.key == "destroyer" and e.built >= 1 then
      if e.hp < e.maxhp * 0.35 then
        -- badly hurt: home to repair, it rejoins later
        if self.reserved[e] then
          self.reserved[e] = nil
          if self.waterTX then
            local hx, hy = w.map:center(self.waterTX, self.waterTY)
            w:issue(e, { type = "retreat", x = hx, y = hy })
          end
        end
      elseif not e.retreating then
        n = n + 1
        self.reserved[e] = true
        self.wave[e] = nil
        local a = n * 2.4
        local tx, ty = self:waterNear(cw.x + math.cos(a) * 70 * math.min(n - 1, 3), cw.y + math.sin(a) * 70 * math.min(n - 1, 3), 5)
        tx, ty = tx or cw.x, ty or cw.y
        if #e.orders == 0 or U.dist(e.x, e.y, tx, ty) > 220 then w:issue(e, { type = "amove", x = tx, y = ty }) end
      end
    end
  end
  if n > 0 and not self.centreFleetNoted then
    self.centreFleetNoted = true
    Tel.note(w, "navy", self.team, "destroyers sail in to hold the centre")
  end
end

-- the navy as base defense: once the enemy shows aircraft (or the base is being hit), a couple of
-- destroyers hold the water nearest the base - their AA guns cover it like a tower line would,
-- and they can move to wherever the threat comes from
function AI2:harborGuard()
  local w = self.world
  if not self.waterTX then return end
  local units = self:enemyUnits()
  local air = 0
  for _, e in ipairs(units) do if e.def.domain == "air" then air = air + 1 end end
  local hot = self:enemyNearBase() ~= nil
  if air == 0 and not hot then return end
  -- the open water nearest the base
  if not self.harborX then self.harborX, self.harborY = w.map:center(self.waterTX, self.waterTY) end
  local n = 0
  for _, e in ipairs(w.entities) do
    if n >= 2 then break end
    if e.alive and e.team == self.team and e.key == "destroyer" and not e.disarmed then
      n = n + 1
      self.wave[e] = nil
      if #e.orders == 0 or U.dist(e.x, e.y, self.harborX, self.harborY) > 260 then
        w:issue(e, { type = "amove", x = self.harborX + self.rng:random(-80, 80), y = self.harborY + self.rng:random(-80, 80) })
      end
    end
  end
  if n > 0 and not self.harborNoted then
    self.harborNoted = true
    Tel.note(w, "navy", self.team, string.format("%d destroyers hold the water by the base (air cover)", n))
  end
end

-- a unit that ran from a fight is powered down until it's repaired. The classic code can still
-- pick it up for the next push (it's idle, it's in the wave list); v2 keeps it home instead
function AI2:sendHurtHome()
  local w = self.world
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.disarmed and not e.def.building and e.key ~= "commander" then
      self.wave[e] = nil
      if self.raidSquad then for i = #self.raidSquad, 1, -1 do if self.raidSquad[i] == e then table.remove(self.raidSquad, i) end end end
      local o = e.orders[1]
      -- home = the plant that built it (it repairs there), a shipyard for ships - like the
      -- player's Auto flee
      local hx, hy = require("src.automation").homeFor(w, e)
      local home = U.dist(e.x, e.y, hx, hy)
      if (not o or (o.type ~= "retreat" and o.type ~= "move")) and home > 300 then
        w:issue(e, { type = "retreat", x = hx, y = hy })
      elseif o and o.type == "move" and U.dist(o.x, o.y, hx, hy) > 400 and not w:isFleeing(e) then
        w:issue(e, { type = "retreat", x = hx, y = hy })
      end
    end
  end
end

-- the army is out at the centre and they're in our base: bring it home (the staged army first;
-- the wave too, if home is badly outmatched). The Commander's life is the game
function AI2:defendHome()
  local w = self.world
  local th = self:enemyNearBase()
  if not th then self.homeAlarm = nil; return end
  local theirs = self:strengthNear(self.baseX, self.baseY, 900, true)
  local ours = self:strengthNear(self.baseX, self.baseY, 900, false)
  if theirs <= ours * 0.8 then return end
  local deficit = theirs - ours * 0.8
  local pulled, need = 0, deficit
  local cands = {}
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.def.weapon and not e.def.building and e.key ~= "commander" and e.key ~= "builder"
      and not e.disarmed and (e.def.domain == "land" or e.def.domain == "air") and not (self.isHunter and self.isHunter[e]) then
      local d = U.dist(e.x, e.y, self.baseX, self.baseY)
      if d > 600 and d < 3000 then
        -- the wave only comes back when home is badly outmatched
        if not self.wave[e] or theirs > ours * 1.8 + 600 then cands[#cands + 1] = { e = e, d = d } end
      end
    end
  end
  table.sort(cands, function(a, b) return a.d < b.d end)
  for _, c in ipairs(cands) do
    if need <= 0 then break end
    local e = c.e
    local o = e.orders[1]
    if not (o and o.homeDef) then w:issue(e, { type = "amove", x = th.x, y = th.y, homeDef = true }) end
    self.wave[e] = nil
    local cost = e.def.cost
    need = need - (cost and (cost.metal + cost.energy / 10) or 80)
    pulled = pulled + 1
  end
  if pulled > 0 and w.time - (self.homeAlarm or -99) > 30 then
    self.homeAlarm = w.time
    Tel.note(w, "defend", self.team, string.format("base under attack (theirs %d vs ours %d): %d units come home", math.floor(theirs), math.floor(ours), pulled))
  end
end

---------------------------------------------------------------------------
-- Where a wave goes

function AI2:pickTarget(domain)
  if domain == "sea" then return AI.pickTarget(self, domain) end
  local w = self.world
  if w.twin then
    local px, py = require("src.twin").pingTarget(self)
    if px then return px + self.rng:random(-60, 60), py + self.rng:random(-60, 60) end
  end
  -- for a minute after our nuke lands, its crater is the target
  local np = self.nukePush
  if np and np.done and w.time < np.untilT then return np.x + self.rng:random(-60, 60), np.y + self.rng:random(-60, 60) end
  if self.tgtPick and w.time - self.tgtPick.t < 1.5 then return self.tgtPick.x, self.tgtPick.y end
  local P = self.p.w
  local units, buildings = self:enemyUnits()
  if #buildings == 0 and #units == 0 then return AI.pickTarget(self, domain) end
  -- cluster their buildings (an expansion, the main base...) and weigh each
  local clusters, used = {}, {}
  for i, b in ipairs(buildings) do
    if not used[i] then
      local c = { x = 0, y = 0, n = 0, val = 0, def = 0, eco = 0, fac = 0 }
      for j, b2 in ipairs(buildings) do
        if not used[j] and U.dist2(b.x, b.y, b2.x, b2.y) < 450 * 450 then
          used[j] = true
          c.x, c.y, c.n = c.x + b2.x, c.y + b2.y, c.n + 1
          c.val = c.val + value(b2)
          if b2.def.weapon then c.def = c.def + value(b2) end
          if b2.key == "mex" or b2.key == "solar" then c.eco = c.eco + 1 end
          if b2.def.factory then c.fac = c.fac + 1 end
        end
      end
      c.x, c.y = c.x / c.n, c.y / c.n
      clusters[#clusters + 1] = c
    end
  end
  local defOf = function(x, y)
    local s = 0
    for _, e in ipairs(units) do if e.def.weapon and U.dist2(e.x, e.y, x, y) < 600 * 600 then s = s + value(e) end end
    return s
  end
  local diag = math.sqrt((w.map.w * w.T) ^ 2 + (w.map.h * w.T) ^ 2)
  local opts = {}
  -- siege sense (above level 5 only - level 5 keeps throwing itself at you, as players liked):
  -- it adds up everything that defends a place, ships covering it from the water included,
  -- and backs off attacking where its army isn't clearly stronger
  local siegeSense = math.max(0, math.min(1, (self.level - 5) / 4))
  local myArmy = 0
  if siegeSense > 0 then
    for _, e in ipairs(w.entities) do
      if e.alive and e.team == self.team and e.def.weapon and not e.def.building and e.key ~= "commander" and e.key ~= "builder" then myArmy = myArmy + value(e) end
    end
  end
  local function seaCover(x, y)
    local s = 0
    for _, e in ipairs(units) do
      if (e.def.domain == "sea" or e.def.domain == "sub") and e.def.weapon and e.def.weapon.targets and e.def.weapon.targets.land then
        local r = math.min(e.def.weapon.range, 1500)
        if U.dist2(e.x, e.y, x, y) < r * r then s = s + value(e) end
      end
    end
    return s
  end
  for k, c in ipairs(clusters) do
    local guard = c.def + defOf(c.x, c.y)
    local soft = 1 / (1 + guard / 600)
    local d = U.dist(self.baseX, self.baseY, c.x, c.y)
    local s = (0.4 + 0.1 * math.min(6, c.n)) * (1 - 0.4 * d / diag / math.max(0.5, P.patience))
    s = s * (soft ^ (1 / math.max(0.5, P.risk))) * (1 + (P.weakness - 1) * soft)
    if c.eco > 0 and c.fac == 0 then s = s * (1 + 0.4 * (P.raid - 1) + 0.15) end      -- an outlying expansion
    if c.fac > 0 then s = s * (1 + 0.3 * (P.aggression - 1) + 0.2) end                -- their production
    if siegeSense > 0 then
      local full = guard + seaCover(c.x, c.y)
      if myArmy < full * 1.3 then s = s * (1 - 0.75 * siegeSense) end
    end
    opts[#opts + 1] = { key = string.format("b%d_%d", math.floor(c.x / 400), math.floor(c.y / 400)),
      label = (c.fac > 0 and "hit their base" or (c.eco > 0 and "an expansion" or "buildings")) .. string.format(" (%d)", c.n),
      score = s, x = c.x, y = c.y }
  end
  -- their economy where the towers don't reach: extractors and solar with no tower covering
  -- them. Against a base ringed with towers this is the better plan - starve it instead of
  -- feeding the towers
  local towers, turtleDef = {}, 0
  for _, b in ipairs(buildings) do
    if b.def.weapon then towers[#towers + 1] = b; turtleDef = turtleDef + value(b) end
  end
  local exposed = {}
  for _, b in ipairs(buildings) do
    if b.key == "mex" or b.key == "solar" or b.key == "tidal" then
      local covered = false
      for _, tw in ipairs(towers) do
        local r = (tw.def.weapon.range or 300) + 60
        if U.dist2(b.x, b.y, tw.x, tw.y) < r * r then covered = true; break end
      end
      if not covered then exposed[#exposed + 1] = b end
    end
  end
  if #exposed > 0 then
    -- the biggest group of exposed economy
    local bestG, bestN
    for _, b in ipairs(exposed) do
      local gx, gy, n = 0, 0, 0
      for _, b2 in ipairs(exposed) do
        if U.dist2(b.x, b.y, b2.x, b2.y) < 500 * 500 then gx, gy, n = gx + b2.x, gy + b2.y, n + 1 end
      end
      if not bestN or n > bestN then bestG, bestN = { x = gx / n, y = gy / n }, n end
    end
    local guard = defOf(bestG.x, bestG.y)
    local d = U.dist(self.baseX, self.baseY, bestG.x, bestG.y)
    local s = 0.42 * (0.5 + 0.5 * P.raid) * (0.6 + 0.1 * math.min(6, bestN)) / (1 + guard / 700)
      * (1 - 0.3 * d / diag) * (1 + math.min(1, turtleDef / 1500) * 0.6)
    opts[#opts + 1] = { key = "eco", label = string.format("raid their economy (%d unguarded)", bestN), score = s, x = bestG.x, y = bestG.y }
  end
  -- their army in the field, if it's where we can hit it
  local ax, ay, an, av = 0, 0, 0, 0
  for _, e in ipairs(units) do
    if e.def.weapon and e.def.domain == "land" and e.key ~= "commander" then ax, ay, an, av = ax + e.x, ay + e.y, an + 1, av + value(e) end
  end
  if an >= 4 then
    ax, ay = ax / an, ay / an
    opts[#opts + 1] = { key = "army", label = string.format("wear down their army (%d)", an), x = ax, y = ay,
      score = 0.45 * P.aggression * (P.risk ^ 0.7) * (1 - 0.3 * U.dist(self.baseX, self.baseY, ax, ay) / diag) }
  end
  -- the centre itself, when the map is about the centre
  local m = self.mapRead
  if m and m.center > 0.25 then
    local guard = defOf(m.cx, m.cy)
    local mine = 0
    for _, e in ipairs(w.entities) do
      if e.alive and e.team == self.team and e.def.weapon and not e.def.building and U.dist2(e.x, e.y, m.cx, m.cy) < m.cR * m.cR then mine = mine + 1 end
    end
    local s = 0.75 * m.center * (0.8 + 0.4 * P.aggression) / (1 + guard / 900) * (mine >= 6 and 0.5 or 1)
    opts[#opts + 1] = { key = "centre", label = "take the centre", score = s, x = m.cx + self.rng:random(-80, 80), y = m.cy + self.rng:random(-80, 80) }
  end
  -- an exposed Commander
  for _, e in ipairs(units) do
    if e.key == "commander" and e.alive then
      local guard = defOf(e.x, e.y) - value(e)
      local s = 0.5 * P.hunt * (1 / (1 + math.max(0, guard) / 500)) * (e.hp / e.maxhp < 0.6 and 1.3 or 1)
      -- at his drop pod he repairs under fire: a worse target than his economy
      local _, home = w:commanderRegenUnderFire(e)
      if home then s = s * 0.55 end
      opts[#opts + 1] = { key = "cmd", label = "all out for their Commander", score = s, x = e.x, y = e.y }
    end
  end
  local o, ch = B.commit(self.tgtState, opts, self.level, self.rng, w.time, { reconsider = 60, minHold = 20, margin = 1.3 })
  if not o then return AI.pickTarget(self, domain) end
  if ch then Tel.note(w, "target", self.team, B.explain(opts, o)) end
  self.tgtPick = { x = o.x, y = o.y, t = w.time }
  return o.x, o.y
end

---------------------------------------------------------------------------
-- What it builds: the classic mix, tilted to answer you (and by personality)

function AI2:pick(wts)
  local units = self:enemyUnits()
  local c = {}
  for _, e in ipairs(units) do c[e.key] = (c[e.key] or 0) + 1 end
  local air = (c.gunship or 0) + (c.bomber or 0) + (c.fighter or 0)
  local aa = (c.flak or 0) + (c.fighter or 0)
  local tanks = c.tank or 0
  local guns = c.artillery or 0
  local P = self.p.w
  -- how hard it leans into the answer grows with level
  local k = B.sharpness(self.level)
  local mul = {
    gunship = (aa == 0 and 1 + 0.8 * k or 1 / (1 + 0.2 * aa)) * P.air,
    bomber = (aa == 0 and 1 + 0.6 * k or 1 / (1 + 0.2 * aa)) * P.air * (tanks > 6 and 1.2 or 1),
    fighter = air > 0 and 1 + 0.5 * k or 0.8,
    flak = air > 2 and 1 + 0.6 * k or 1,
    artillery = (1 + 0.04 * k * tanks) * P.guns,
    tank = (1 + 0.03 * k * guns) * (0.8 + 0.2 * P.aggression),
    scout = (guns > 2 and 1 + 0.4 * k or 1) * (0.7 + 0.3 * P.raid),
    boat = (self.navyPlan and not self.navyPaused) and 1.4 or 1,
    destroyer = ((self.navyPlan and not self.navyPaused) and 1.4 or 1) * (self.centreWater and 1.8 or 1),
    battleship = (self.navyPlan and not self.navyPaused) and 1.6 or 1, sub = (self.navyPlan and not self.navyPaused) and 1.2 or 1,
  }
  local adj = {}
  for key, v in pairs(wts) do adj[key] = v * (mul[key] or 1) end
  return AI.pick(self, adj)
end

return AI2

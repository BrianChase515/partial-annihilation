-- Commander Craft computer player: works its economy like a Warcraft player (workers on
-- gold and wood, farms ahead of food, a hall that climbs the tiers), builds an army that
-- fits its race and tier, creeps with its heroes for experience, defends its base,
-- expands to the middle mine and attacks when it is strong enough. Difficulty changes how
-- fast it thinks and reacts, how tight its build is, how big its army gets before
-- attacking and how well its heroes use their skills.
local D = require("src.defs")
local U = require("src.util")
local C = require("src.craft")
local ARENA = require("src.arena")
local ArenaAI = require("src.arena_ai")
local B = require("src.brain")
local Tel = require("src.telemetry")

-- personalities (as in Annihilation): each game draws one, every weight nudged +/-20%
local ARCH = {
  { name = "Rusher",  weights = { aggression = 1.35, patience = 0.7, raid = 1.0, hunt = 1.1, creep = 0.8 } },
  { name = "Builder", weights = { aggression = 0.85, patience = 1.35, raid = 0.8, hunt = 0.9, creep = 1.1 } },
  { name = "Hunter",  weights = { aggression = 1.0, patience = 1.0, raid = 0.9, hunt = 1.45, creep = 1.3 } },
  { name = "Raider",  weights = { aggression = 1.0, patience = 0.9, raid = 1.5, hunt = 1.0, creep = 1.0 } },
}

local AI = {}
AI.__index = AI
local DBG = os.getenv("PA_CRAFTDBG")
local NOARMS = os.getenv("PA_NOARMS") -- test harness: the AI never calls To Arms

-- hero brains reuse the Arena AI's skill logic, pointed at Craft buildings
local HeroBrain = setmetatable({}, { __index = ArenaAI })
HeroBrain.__index = HeroBrain
function HeroBrain:nearestEnemyStructure(c)
  local w = self.world
  local best, bd
  for _, s in ipairs(w.entities) do
    if s.alive and s.def.building and s.team and s.team > 0 and w:hostile(s.team, self.team) then
      local d = U.dist(c.x, c.y, s.x, s.y)
      if not bd or d < bd then best, bd = s, d end
    end
  end
  return best, bd
end

AI.HeroBrain = HeroBrain

local COMP = {
  vanguard = { { "footman", 3 }, { "rifleman", 2.8 }, { "knight", 3, 3 }, { "cleric", 1, 2, 3 }, { "magus", 0.8, 2, 2 },
    { "mortar", 0.9, 2, 3 }, { "gryphon", 1.4, 3 } },
  warband = { { "grunt", 3 }, { "headhunter", 2.2 }, { "raider", 2, 2 }, { "shaman", 1, 2, 3 }, { "mystic", 0.8, 2, 2 },
    { "demolisher", 0.8, 2, 2 }, { "ironhide", 2.2, 3 }, { "wyvern", 1.3, 3 } },
}

-- Everything difficulty changes, in one place. The big levers:
--   act      - how reliably it does each chore on a given think (idle workers, empty production,
--              the next building): low levels forget things the way a busy human does
--   workers  - how many workers it keeps over the "right" number
--   tiers    - when it techs up;  expand - when it takes a second mine
--   smart    - attacks when it's actually stronger (instead of at a fixed army size)
function AI.params(L)
  return {
    think = math.max(0.3, 1.6 - 0.13 * L),
    act = math.min(1, 0.45 + 0.09 * L), -- (level 5 does nine chores in ten; from 7 it never forgets)
    workers = ({ -5, -4, -2, 0, 1, 2, 2, 3, 3, 3 })[L], -- spare workers over five a mine plus the wood crew (they're the next mine's)
    tier2At = 420 - 24 * L, tier3At = 900 - 45 * L,
    expandAt = ({ 900, 720, 480, 330, 240, 220, 200, 185, 170, 160 })[L], -- (level 5: a second mine by about 4:00)
    attackFood = L <= 3 and (10 + 2 * L) or (20 + L),
    smart = L >= 4, attackRatio = math.max(1.05, 1.55 - 0.06 * L), -- (level 5 goes in a quarter stronger)
    towers = L >= 6 and 2 or (L >= 4 and 1 or 0),
    research = math.min(1, 0.15 + 0.1 * L), -- (upgrades are worth more now: level 5 takes them two times in three)
    creep = L >= 3, creepRatio = 1.4 - 0.06 * L,
    focusHero = L >= 5, skillChance = 0.25 + 0.07 * L,
    heroRetreat = 0.2 + 0.02 * L,
    regroupRatio = 1.05 + 0.05 * L,
    -- (like Annihilation's computer, which out-earns you by 24% at level 5: here 20%)
    goldMul = ({ nil, nil, nil, 1.1, 1.2, 1.25, 1.3, 1.4, 1.5, 1.6 })[L],
    -- the hunting party goes for your units when it's this much stronger where they are
    huntRatio = math.max(1.1, 1.6 - 0.05 * L),
  }
end

-- the frozen yardstick every level is measured against (level 5 as of 0.13.0); tuning the
-- real levels never moves it
AI.BENCH = {
  think = 0.9, act = 1, workers = 0, tier2At = 240, tier3At = 550, expandAt = 405,
  attackFood = 18, smart = true, attackRatio = 1.4, towers = 1, research = 0.55,
  creep = true, creepRatio = 1.4, focusHero = true, skillChance = 0.65, heroRetreat = 0.32, regroupRatio = 1.35,
  legacy = true, -- keeps the 0.13.0 army habits (trickle attacks, thin spending) so the yardstick doesn't move
}

function AI.new(world, team, level, opts)
  local self = setmetatable({}, AI)
  self.world, self.team = world, team
  self.level = math.max(1, math.min(10, level or 5))
  world:setKiteSkill(team, self.level)
  local L = self.level
  local P = (opts and opts.bench) and AI.BENCH or AI.params(L)
  if opts and opts.legacy then P.legacy = true end
  local abl = os.getenv("PA_ABL") -- test harness: switch off one of the new habits
  if abl and not P.legacy then P[abl] = true end -- test harness: this level with the old army habits
  self.P = P
  self.rng = love.math.newRandomGenerator(world.map.seed + team * 313)
  self.thinkEvery = P.think
  self.think = 0.5
  self.race = C.raceOf(world, team)
  self.profileName = "Craft " .. self.race.name .. ((opts and opts.bench) and " (bench)" or "")
  self.brain = setmetatable({ world = world, team = team, level = L, rng = self.rng, skillChance = P.skillChance }, HeroBrain)
  self.tier2At, self.tier3At = P.tier2At, P.tier3At
  self.attackFood = P.attackFood
  self.workerGoal = 11
  self.mode = "build"
  -- (not the frozen yardstick: it keeps its old habits) a personality, and the AI War-style
  -- decisions - posture and attack plan - committed through the shared brain and logged
  if not P.legacy then
    self.p = B.personality(ARCH, self.rng)
    self.postState, self.tgtState = {}, {}
    self.posture = "creep"
  end
  -- maps with one way into a base (the Horseshoes) need no army at home; on the others a few
  -- units stay back as a home guard (and one more tower goes up) while the rest go hunting
  local tp = world.map.template
  self.openMap = not (tp == "horseshoe" or tp == "classic")
  if self.openMap and not P.legacy and L >= 3 then P.towers = P.towers + 1 end
  local tm = world.teams[team]
  tm.goldMul = P.goldMul -- the top difficulties mine faster (the menu says so)
  for _, h in ipairs(C.heroesOf(world, team, true)) do h.aiLevel = L end
  return self
end

---------------------------------------------------------------------------
-- helpers

function AI:mine(pred)
  local out = {}
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and pred(e) then out[#out + 1] = e end
  end
  return out
end

function AI:count(key, includeQueued)
  local n = 0
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team then
      if e.key == key then n = n + 1 end
      if includeQueued and e.queue then for _, k in ipairs(e.queue) do if k == key then n = n + 1 end end end
      if includeQueued and e.orders then
        for _, o in ipairs(e.orders) do if o.type == "build" and o.key == key and not o.ent then n = n + 1 end end
      end
    end
  end
  return n
end

function AI:hall()
  local best
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and e.def.hall and e.built >= 1 then
      if not best or (e.home and not best.home) then best = e end
    end
  end
  return best
end

-- a free spot for a building near (cx, cy) that doesn't block the mining path or wall in a door
function AI:findSite(key, cx, cy, minR, maxR)
  local w = self.world
  local d = D.units[key]
  local map = w.map
  local ctx, cty = map:tileAt(cx, cy)
  local hall = self:hall()
  local mine = hall and C.nearestMine(w, hall.x, hall.y)
  local tries = {}
  for r = minR or 3, maxR or 14 do
    for dy = -r, r do
      for dx = -r, r do
        if math.max(math.abs(dx), math.abs(dy)) == r then tries[#tries + 1] = { ctx + dx, cty + dy } end
      end
    end
    if #tries > 0 then
      -- shuffle a little within the ring so bases don't grow as perfect squares
      for i = #tries, 2, -1 do local j = self.rng:random(i); tries[i], tries[j] = tries[j], tries[i] end
      for _, t in ipairs(tries) do
        local tx, ty = t[1] - math.floor(d.w / 2), t[2] - math.floor(d.h / 2)
        if w:canPlace(key, tx, ty, self.team) then
          local ok = true
          -- keep a one-tile ring free around it (no walls)
          for yy = ty - 1, ty + d.h do
            for xx = tx - 1, tx + d.w do
              if (xx < tx or yy < ty or xx >= tx + d.w or yy >= ty + d.h) then
                local i = map:idx(xx, yy)
                if map.blocked[i] then ok = false end
              end
            end
          end
          -- stay off the hall-mine walkway
          if ok and hall and mine then
            local bx, by = (tx + d.w / 2) * w.T, (ty + d.h / 2) * w.T
            local ax, ay, qx, qy = hall.x, hall.y, mine.x, mine.y
            local vx, vy = qx - ax, qy - ay
            local len2 = vx * vx + vy * vy
            local tt = math.max(0, math.min(1, ((bx - ax) * vx + (by - ay) * vy) / len2))
            local px, py = ax + vx * tt, ay + vy * tt
            if U.dist(bx, by, px, py) < 3.5 * w.T + d.w * w.T * 0.5 then ok = false end
          end
          if ok and hall then
            local bx, by = (tx + d.w / 2) * w.T, (ty + d.h / 2) * w.T
            if not map:canReach("land", hall.x, hall.y + hall.def.h * w.T * 0.5 + 20, bx, by, d.w * w.T) then ok = false end
          end
          if ok then return tx, ty end
        end
      end
      tries = {}
    end
  end
end

function AI:pickBuilder(x, y)
  local best, bs
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and e.def.worker and not e.inMine and not e.militia then
      local o = e.orders[1]
      local busy = o and o.type == "build"
      if not busy then
        local s = U.dist(e.x, e.y, x, y)
        if o and o.type == "harvest" and o.kind == "gold" then s = s + 900 end -- prefer wood workers
        if e.carry then s = s + 300 end
        if not bs or s < bs then best, bs = e, s end
      end
    end
  end
  return best
end

function AI:build(key, cx, cy, minR, maxR)
  local tm = self.world.teams[self.team]
  local rg, rw = self:reserved()
  local d = D.units[key]
  if tm.gold - rg < (d.cost.gold or 0) or tm.wood - rw < (d.cost.wood or 0) then return false end
  local ok, why = C.canOrder(self.world, self.team, key)
  if not ok then if DBG then print("BUILDFAIL", self.team, key, why) end return false end
  local tx, ty = self:findSite(key, cx, cy, minR, maxR)
  if not tx then if DBG then print("BUILDFAIL", self.team, key, "nosite") end return false end
  local b = self:pickBuilder((tx + 1) * self.world.T, (ty + 1) * self.world.T)
  if not b then if DBG then print("BUILDFAIL", self.team, key, "nobuilder") end return false end
  if DBG then print("BUILD", math.floor(self.world.time), self.team, key) end
  self.world:issue(b, { type = "build", key = key, tx = tx, ty = ty })
  self.world:issue(b, { type = "harvest", kind = "wood" }, true)
  self.lastBuild = self.world.time
  return true
end

-- gold and wood promised to buildings whose workers are still walking to the site
function AI:reserved()
  local g, wd = 0, 0
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and e.def.worker then
      for _, o in ipairs(e.orders) do
        if o.type == "build" and not o.ent then
          local d = D.units[o.key]
          g, wd = g + (d.cost.gold or 0), wd + (d.cost.wood or 0)
        end
      end
    end
  end
  return g, wd
end

function AI:queue(f, key)
  if not f or not f.alive or f.built < 1 or #f.queue >= 2 then return false end
  local tm = self.world.teams[self.team]
  local rg, rw = self:reserved()
  local g, wd = C.price(self.world, self.team, key)
  if tm.gold - rg < g or tm.wood - rw < wd then return false end
  return C.enqueue(self.world, f, key)
end

---------------------------------------------------------------------------
-- main loop

function AI:update(dt)
  local w = self.world
  if DBG and w.time > 150 and not self.dumped then
    self.dumped = true
    for _, e in ipairs(w.entities) do
      if e.team == self.team and (e.def.worker or (e.def.building and e.built < 1)) then
        local o = e.orders and e.orders[1]
        print("DUMP", self.team, e.key, math.floor(e.x), math.floor(e.y), e.built, o and o.type, o and (o.key or o.kind), o and o.ent and o.ent.key, e.inMine and "inmine" or "",
          o and o.tx, o and o.ty, o and o.fail, e.path and #e.path, o and o.tx and w:canPlace(o.key, o.tx, o.ty, e.team))
      end
    end
  end
  if w.over or w.teams[self.team].dead then return end
  self.think = self.think - dt
  if self.think > 0 then return end
  self.think = self.thinkEvery * (0.8 + self.rng:random() * 0.4)
  local tm = w.teams[self.team]
  if self.p and not self.announced then
    self.announced = true
    Tel.note(w, "personality", self.team, string.format("%s, level %d", self.p.name, self.level))
  end
  for _, h in ipairs(C.heroesOf(w, self.team, false)) do
    h.aiLevel = self.level
    if h.offers and #h.offers > 0 then self.brain:pickOffer(h) end
  end
  self:economy(tm)
  if self.rng:random() < self.P.act then self:buildings(tm) end
  if self.rng:random() < self.P.act then self:production(tm) end
  local before = self.mode
  self:army(tm)
  if DBG and self.mode ~= before then print(string.format("MODE t=%d T%d %s -> %s", w.time, self.team, before, self.mode)) end
end

-- workers: keep the hall training them, everyone busy, about five on each mine
function AI:economy(tm)
  local w = self.world
  local hall = self:hall()
  local workers = self:mine(function(e) return e.def.worker end)
  local halls = self:mine(function(e) return e.def.hall and e.built >= 1 end)
  -- mines next to our halls
  local myMines = {}
  for _, h in ipairs(halls) do
    local m, d = C.nearestMine(w, h.x, h.y)
    if m and d < 600 then myMines[#myMines + 1] = m end
  end
  local woodWant = 2 + (tm.tier or 1) + math.min(1, #halls - 1)
  if not self.P.legacy then woodWant = 4 + 2 * ((tm.tier or 1) - 1) + 2 * math.max(0, #halls - 1) end
  if self.P.legacy then
    if tm.wood > 700 then woodWant = 1 elseif tm.wood > 400 then woodWant = math.min(woodWant, 3) end
  else
    -- wood piling up means gold is short, not that we have too many workers: shift a couple
    -- over, but never shrink the workforce (that was how a raided AI ended up on 8 workers)
    -- (and units are mostly gold: a big wood bank is workers that should be on a second mine)
    if tm.wood > 1000 then woodWant = math.max(2, woodWant - 3) elseif tm.wood > 600 then woodWant = math.max(3, woodWant - 2) end
  end
  local goal = math.max(4, 5 * #myMines + woodWant + 1 + self.P.workers)
  self.workerGoal, self.workerCount = goal, #workers
  if hall and #workers < goal and self.rng:random() < self.P.act then
    for _, h in ipairs(halls) do
      if #h.queue == 0 and #workers + self:count(self.race.worker, true) - #workers < goal then self:queue(h, self.race.worker) end
    end
  end
  -- idle or lost workers go back to work; balance gold vs wood
  local onGold, onWood, woodList = {}, 0, {}
  for _, e in ipairs(workers) do
    local o = e.orders[1]
    if o and o.type == "harvest" then
      if o.kind == "gold" then
        local m = o.target
        if m then onGold[m] = (onGold[m] or 0) + 1 end
      else onWood = onWood + 1; woodList[#woodList + 1] = e end
    elseif e.inMine then
      onGold[e.inMine] = (onGold[e.inMine] or 0) + 1
    end
  end
  local function needy()
    for _, m in ipairs(myMines) do if (onGold[m] or 0) < 5 then return m end end
  end
  for _, e in ipairs(workers) do
    if #e.orders == 0 and not e.inMine and not e.militia and self.rng:random() < self.P.act then
      local target = needy()
      if target and onWood >= math.min(2, woodWant) then
        w:issue(e, { type = "harvest", kind = "gold", target = target })
        onGold[target] = (onGold[target] or 0) + 1
      else
        local tx, ty = w.map:tileAt(e.x, e.y)
        local tr = C.nearestTree(w, tx, ty, 20)
        if tr then w:issue(e, { type = "harvest", kind = "wood", tree = tr }); onWood = onWood + 1 end
      end
    end
  end
  -- too many on wood while a mine is short: move one over (or when wood is piling up)
  local target = needy()
  if target and (onWood > woodWant or tm.wood > 800) and #woodList > 0 then
    local e = woodList[#woodList]
    if not e.carry then w:issue(e, { type = "harvest", kind = "gold", target = target }) end
  end
end

-- the build order: farms ahead of food, then production and tech
function AI:buildings(tm)
  local w = self.world
  local r = self.race
  local hall = self:hall()
  if not hall then
    -- lost the hall: rebuild one at the nearest mine if we can
    local anyWorker = self:mine(function(e) return e.def.worker end)[1]
    if anyWorker and self:count(r.hall, true) == 0 then
      local m = C.nearestMine(w, anyWorker.x, anyWorker.y)
      if m then self:build(r.hall, m.x, m.y + 200, 3, 10) end
    end
    return
  end
  -- unfinished foundations whose builder died or wandered off: send someone to finish them
  for _, b in ipairs(w.entities) do
    if b.alive and b.team == self.team and b.def.building and b.built < 1 then
      local busy = false
      for _, e in ipairs(w.entities) do
        if e.alive and e.team == self.team and e.def.worker then
          local o = e.orders[1]
          if o and ((o.type == "build" and o.ent == b) or (o.type == "assist" and o.target == b)) then busy = true; break end
        end
      end
      if not busy then
        local wk = self:pickBuilder(b.x, b.y)
        if wk then
          w:issue(wk, { type = "assist", target = b })
          w:issue(wk, { type = "harvest", kind = "wood" }, true)
        end
      end
    end
  end
  if (self.lastBuild or -99) > w.time - 1.5 then return end
  local t = w.time
  local L = self.level
  local hx, hy = hall.x, hall.y
  local function have(k) return self:count(k, true) end
  -- 1. food: stay ahead (two farms at a time once production is running)
  local spare = (tm.foodCap or 0) - (tm.foodUsed or 0)
  local farmsBuilding = 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == self.team and e.key == r.farm and e.built < 1 then farmsBuilding = farmsBuilding + 1 end
  end
  local prod = self:count(r.barracks) + (tm.tier >= 2 and 1 or 0)
  local farmLimit = prod >= 2 and 2 or 1
  if (tm.foodCap or 0) < D.CRAFT.FOOD_CAP and spare < 3 + prod * 3 and farmsBuilding + self:pendingBuild(r.farm) < farmLimit then
    if self:build(r.farm, hx, hy, 4, 13) then return end
  end
  -- 1b. dug in: up to four towers between the hall and the mine
  if self.posture == "turtle" and have(r.tower) < 4 and tm.gold >= D.units[r.tower].cost.gold then
    local m = C.nearestMine(w, hx, hy)
    if self:build(r.tower, m and (m.x + hx) / 2 or hx, m and (m.y + hy) / 2 or hy, 2, 8) then return end
  end
  -- 2. expand: the closest free mine whose guards are dead, once the main runs low or on schedule
  local exp = self:expansionMine()
  if DBG and math.floor(t) % 60 == 0 and self.lastExpDbg ~= math.floor(t) then
    self.lastExpDbg = math.floor(t)
    local cs = {}
    for i, cp in ipairs(w.craft.camps) do local n = 0; for _, u in ipairs(cp.units) do if u.alive then n = n + 1 end end; cs[#cs + 1] = i .. ":" .. n end
    print("EXP", math.floor(t), self.team, exp and math.floor(exp.x) .. "," .. math.floor(exp.y) or "none", table.concat(cs, " "))
  end
  local main = C.nearestMine(w, hx, hy)
  local halls = self:count(r.hall, true)
  local mainLow = not main or U.dist(main.x, main.y, hx, hy) > 700 or main.gold < 2500
  self.savingHall = nil
  -- (gold-starved with wood piling up later on: a third mine is where the army comes from)
  local woodRich = not self.P.legacy and halls < 3 and tm.wood > 900 and t > 300
  if exp and halls < 3 and (mainLow or (halls < 2 and t > self.P.expandAt) or woodRich) and not self:pendingBuildAny(r.hall) then
    local sx, sy = self:hallSpotNear(exp)
    if sx and self:build(r.hall, sx, sy, 0, 5) then
      self.expanding = exp
      Tel.note(w, "expand", self.team, string.format("expanding to a new gold mine (%d workers)", self.workerCount or 0))
      return
    end
    if tm.gold < D.units[r.hall].cost.gold then self.savingHall = true; return end
  end

  -- 3. the core buildings, in order
  local order = {
    { r.barracks, 1, 20 },
    { r.altar, 1, 75 },
    { r.mill, 1, 110 },
    { r.forge, 1, 150 },
  }
  if self.P.towers >= 1 then order[#order + 1] = { r.tower, 1, 200 } end
  if tm.tier >= 2 then
    for _, k in ipairs(D.units[r.worker].builds) do
      local d = D.units[k]
      if d.tier == 2 and d.factory then order[#order + 1] = { k, 1, 0 } end
    end
    order[#order + 1] = { r.barracks, 2, 0 }
  end
  if tm.tier >= 3 then
    for _, k in ipairs(D.units[r.worker].builds) do
      local d = D.units[k]
      if d.tier == 3 and d.factory then order[#order + 1] = { k, 1, 0 } end
    end
    if self.P.towers >= 2 then order[#order + 1] = { r.tower, 2, 0 } end
  end
  for _, o in ipairs(order) do
    local k, want, from = o[1], o[2], o[3]
    if t >= from * (L <= 3 and 1.4 or 1) and have(k) < want then
      local near = k == r.mill and self:woodSpot(hall) or nil
      if near then
        if self:build(k, near[1], near[2], 2, 8) then return end
      elseif k == r.tower then
        local m = C.nearestMine(w, hx, hy)
        if self:build(k, m and (m.x + hx) / 2 or hx, m and (m.y + hy) / 2 or hy, 3, 9) then return end
      elseif self:build(k, hx, hy, 5, 14) then return end
      if tm.gold < D.units[k].cost.gold then return end -- saving up for it
    end
  end
end

function AI:pendingBuildAny(key)
  if self:pendingBuild(key) > 0 then return true end
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and e.key == key and e.built < 1 then return true end
  end
  return false
end

-- the camp guarding the nearest free mine (if a camp is all that stands in the way of expanding)
function AI:expansionGuard()
  local w = self.world
  local base = self:hall()
  if not base then return nil end
  local best, bd, camp
  for _, m in ipairs(w.craft.mines) do
    if m.alive and m.gold > 1500 then
      local taken = false
      for _, e in ipairs(w.entities) do
        if e.alive and e.def.hall and U.dist(e.x, e.y, m.x, m.y) < 500 then taken = true end
      end
      local d = U.dist(base.x, base.y, m.x, m.y)
      -- (not over on their side of the map)
      local theirs = false
      for _, e in ipairs(w.entities) do
        if e.alive and e.def.hall and e.team and e.team > 0 and w:hostile(e.team, self.team) and U.dist(e.x, e.y, m.x, m.y) < d * 0.8 then theirs = true end
      end
      if not taken and not theirs and (not bd or d < bd) then
        local g
        for _, cp in ipairs(w.craft.camps) do
          for _, u in ipairs(cp.units) do if u.alive and U.dist(u.x, u.y, m.x, m.y) < 520 then g = cp end end
        end
        best, bd, camp = m, d, g
      end
    end
  end
  return camp, best
end

-- mines nobody has a hall at, nearest our base, whose creep camp is cleared
function AI:expansionMine()
  local w = self.world
  local base = self:hall()
  if not base then return nil end
  local best, bd
  for _, m in ipairs(w.craft.mines) do
    if m.alive and m.gold > 1500 then
      local taken = false
      for _, e in ipairs(w.entities) do
        if e.alive and e.def.hall and U.dist(e.x, e.y, m.x, m.y) < 500 then taken = true end
      end
      local guarded = false
      for _, cp in ipairs(w.craft.camps) do
        for _, u in ipairs(cp.units) do if u.alive and U.dist(u.x, u.y, m.x, m.y) < 520 then guarded = true end end
      end
      if not taken and not guarded then
        local d = U.dist(base.x, base.y, m.x, m.y)
        if not bd or d < bd then best, bd = m, d end
      end
    end
  end
  return best
end

-- a hall goes about five tiles from its mine, toward open ground
function AI:hallSpotNear(m)
  local w = self.world
  local map = w.map
  local best, bs
  for a = 0, 15 do
    local ang = a / 16 * math.pi * 2
    local x, y = m.x + math.cos(ang) * 200, m.y + math.sin(ang) * 200
    local tx, ty = map:tileAt(x, y)
    local open = 0
    for dy = -3, 3 do for dx = -3, 3 do if map:passable("land", tx + dx, ty + dy) then open = open + 1 end end end
    if not bs or open > bs then best, bs = { x, y }, open end
  end
  if best then return best[1], best[2] end
end

function AI:pendingBuild(key)
  local n = 0
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and e.orders then
      for _, o in ipairs(e.orders) do if o.type == "build" and o.key == key and not o.ent then n = n + 1 end end
    end
  end
  return n
end

-- where the wood line is: the nearest tree to the hall, pulled back toward the hall
function AI:woodSpot(hall)
  local w = self.world
  local tx, ty = w.map:tileAt(hall.x, hall.y)
  local tr = C.nearestTree(w, tx, ty, 18)
  if not tr then return nil end
  local x, y = (tr.x + 0.5) * w.T, (tr.y + 0.5) * w.T
  local dx, dy = U.norm(hall.x - x, hall.y - y)
  return { x + dx * 110, y + dy * 110 }
end

-- what to train and research
function AI:production(tm)
  local w = self.world
  local r = self.race
  local t = w.time
  local L = self.level
  local hall = self:hall()
  -- tier upgrades (they take priority: save for them)
  local saving = false
  -- (rebuilding the workforce comes first: the hall can't train workers while it upgrades)
  local short = not self.P.legacy and (self.workerCount or 99) < (self.workerGoal or 0) - 2
  -- (army wiped out: every coin goes into troops until there's an army again - no tech, no
  -- research. Saving for a tier while the enemy walks in is how one lost fight became a lost game)
  local rebuilding = not self.P.legacy and t > 240 and self:armyFood() < math.max(6, self.attackFood * 0.3)
  if rebuilding and not self.wasRebuilding then Tel.note(w, "army", self.team, "army wiped out: all gold into troops") end
  self.wasRebuilding = rebuilding
  if short or rebuilding then
    -- nothing
  elseif hall and tm.tier == 1 and t > self.tier2At and self:count(r.barracks) > 0 and #hall.queue == 0 then
    if not self:queue(hall, r.tiers[1]) then saving = true end
  elseif hall and tm.tier == 2 and t > self.tier3At and #hall.queue == 0 and not tm.research[r.tiers[2]] then
    local ok = C.canOrder(w, self.team, r.tiers[2])
    if ok then self:queue(hall, r.tiers[2]) elseif t > self.tier3At + 60 then saving = true end
  end
  -- more heroes
  local altar = self:mine(function(e) return e.def.altar and e.built >= 1 end)[1]
  if altar and #altar.queue == 0 then
    local n = #C.heroesOf(w, self.team, true)
    if n < 3 and tm.tier >= n + 1 then
      local pool = {}
      for _, k in ipairs(r.heroes) do
        local ok, why = C.canOrder(w, self.team, "hero_" .. k)
        if ok or (why and why:match("^Not enough")) then pool[#pool + 1] = k end
      end
      if #pool > 0 then
        if not self:queue(altar, "hero_" .. pool[self.rng:random(#pool)]) then saving = true end
      end
    end
  end
  if (saving or self.savingHall) and tm.gold < 500 then return end
  -- research at the forge and the unit buildings, when there's spare
  local spareGold = tm.gold - (tm.tier < 3 and 250 or 100)
  if spareGold > 0 and t > 200 and not rebuilding then
    for _, f in ipairs(self:mine(function(e) return e.def.factory and e.built >= 1 and #e.queue == 0 and not e.def.hall and not e.def.altar end)) do
      for _, k in ipairs(f.def.builds) do
        local d = D.units[k]
        if d.research and C.canOrder(w, self.team, k) then
          local useful = d.stat or d.flag
          if d.unitMods then for uk in pairs(d.unitMods) do if self:count(uk) >= 3 then useful = true end end end
          if useful and self.rng:random() < self.P.research then self:queue(f, k); break end
        end
      end
    end
  end
  -- units: weighted by race and tier, casters and siege capped
  local comp = COMP[r.key]
  for _, f in ipairs(self:mine(function(e) return e.def.factory and e.built >= 1 and not e.def.hall and not e.def.altar end)) do
    if #f.queue < (tm.gold > 600 and 2 or 1) then
      -- decide what this building makes next (by weight, newest tier favoured), then wait until we can pay
      local want = f.aiWant
      if want and not (tm.tier >= (D.units[want].tier or 1)) then want = nil end
      if not want then
        local opts, total = {}, 0
        for _, c in ipairs(comp) do
          local k, wgt, tier, cap = c[1], c[2], c[3] or 1, c[4]
          if U.contains(f.def.builds, k) and tm.tier >= tier and (not cap or self:count(k, true) < cap) then
            if tier == tm.tier and tier > 1 then wgt = wgt * 1.6 end
            opts[#opts + 1] = { k, wgt }; total = total + wgt
          end
        end
        local pick = self.rng:random() * total
        for _, o in ipairs(opts) do
          pick = pick - o[2]
          if pick <= 0 then want = o[1]; break end
        end
        f.aiWant = want
      end
      if want then
        local ok, why = C.canOrder(w, self.team, want)
        -- (down to the last few workers: keep a worker's price in hand - troops bought with the
        -- last gold leave a hall that can never train another worker, and no income ever again)
        if ok and not self.P.legacy and (self.workerCount or 99) < 6 and hall then
          local g = C.price(w, self.team, want)
          if tm.gold - g < (D.units[self.race.worker].cost.gold or 75) then ok, why = false, "Not enough gold (saving for workers)" end
        end
        if ok then
          if self:queue(f, want) then f.aiWant = nil end
        elseif why and not why:match("^Not enough gold") and not why:match("^Not enough wood") then
          f.aiWant = nil -- food or a cap: pick something else next time
        end
      end
    end
  end
end

---------------------------------------------------------------------------
-- the army: defend, creep, attack

function AI:armyUnits()
  local list = {}
  for _, e in ipairs(self.world.entities) do
    if e.alive and e.team == self.team and not e.def.building and not e.def.worker and e.def.weapon and not e.summon then
      list[#list + 1] = e
    end
  end
  return list
end

-- food in fighting units (heroes count 4): how big the army really is
function AI:armyFood()
  local f = 0
  for _, u in ipairs(self:armyUnits()) do f = f + (u.key == "commander" and 4 or (u.def.cost.food or 0)) end
  return f
end

function AI:enemyNear(x, y, r)
  local w = self.world
  local best, bd, n = nil, nil, 0
  w:query(x, y, r + 40, function(o)
    if o.alive and not o.dormant and not o.neutral and o.team and o.team > 0 and w:hostile(o.team, self.team) and not o.def.building then
      local d = U.dist(x, y, o.x, o.y)
      if d < r then
        n = n + 1
        if not bd or d < bd then best, bd = o, d end
      end
    end
  end)
  return best, n
end

local function strength(list)
  local s = 0
  for _, u in ipairs(list) do s = s + u.hp * ((u.def.weapon and u.def.weapon.damage or 5) / (u.def.weapon and u.def.weapon.reload or 1)) end
  return s
end

function AI:army(tm)
  local w = self.world
  local t = w.time
  local units = self:armyUnits()
  local hall = self:hall()
  local heroes = C.heroesOf(w, self.team, false)
  -- hero skills and escapes, whatever the army does
  for _, h in ipairs(heroes) do
    local foe, n = self:enemyNear(h.x, h.y, 600)
    local eh
    for _, o in ipairs(w.entities) do
      if o.alive and o.key == "commander" and w:hostile(o.team, self.team) and U.dist(o.x, o.y, h.x, h.y) < 650 then eh = o end
    end
    local danger = n >= 4 or (eh ~= nil)
    if foe or eh or (h.chase and h.chase.alive) then self.brain:useSkills(h, eh, danger) end
    -- a hurt hero goes home to heal (better players do it earlier)
    -- (also: what's around could kill him before he gets away - leave now, not at the threshold)
    local burst = false
    if not w:isFleeing(h) and hall and U.dist(h.x, h.y, hall.x, hall.y) > 500 and w.time >= (h.ktCheck or 0) then
      h.ktCheck = w.time + 0.5
      local kt = w:killTime(h)
      burst = kt < 2.5 + 0.35 * self.level and self.rng:random() < 0.35 + 0.07 * self.level
      if burst and w.tel then require("src.telemetry").note(w, "hero", self.team, string.format("%s gets out at %d%%: what's around could kill him in %.1fs", h.def.name, math.floor(h.hp / h.maxhp * 100), kt)) end
    end
    -- a much stronger hero about and not enough of our army with him: don't take him on alone
    -- (feeding him kills is how a game snowballs); and get out earlier against him
    local outclassed = false
    if not self.P.legacy and eh and (eh.clevel or 0) >= (h.clevel or 0) + 2 then
      local escort = 0
      for _, u in ipairs(units) do if u ~= h and U.dist(u.x, u.y, h.x, h.y) < 450 then escort = escort + ((u.def.cost and u.def.cost.food) or 4) end end
      outclassed = escort < 6
    end
    local retreatAt = self.P.heroRetreat + ((eh and (eh.clevel or 0) > (h.clevel or 0)) and 0.15 or 0)
    if outclassed and not w:isFleeing(h) and hall and U.dist(h.x, h.y, hall.x, hall.y) > 500 and w.time >= (h.avoidNote or 0) then
      h.avoidNote = w.time + 20
      Tel.note(w, "hero", self.team, string.format("%s backs off: their %s is level %d, he's %d, and he's on his own", h.def.name, eh.class or "hero", eh.clevel or 0, h.clevel or 0))
    end
    if (burst or outclassed or h.hp < h.maxhp * retreatAt) and not w:isFleeing(h) and hall and U.dist(h.x, h.y, hall.x, hall.y) > 500 then
      w:issue(h, { type = "retreat", x = hall.x, y = hall.y + 120 })
      h.aiHealing = true
    end
    if h.aiHealing and h.hp > h.maxhp * 0.85 then h.aiHealing = nil end
  end
  local fighters = {}
  for _, u in ipairs(units) do if not u.aiHealing and not w:isFleeing(u) then fighters[#fighters + 1] = u end end
  if DBG and t > 1500 and (self.dbgT or 0) < t - 30 then
    self.dbgT = t
    local o1 = fighters[1] and fighters[1].orders[1]
    print("ARMY", math.floor(t), self.team, self.mode, #units, #fighters, o1 and o1.type, o1 and o1.x and math.floor(o1.x), o1 and o1.y and math.floor(o1.y),
      fighters[1] and math.floor(fighters[1].x), fighters[1] and math.floor(fighters[1].y))
  end
  -- (the posture is rethought even with no army in the field or while defending: that's
  -- exactly when "dig in" matters)
  if not self.P.legacy then
    local f0 = 0
    for _, u in ipairs(fighters) do f0 = f0 + (u.key == "commander" and 4 or ((u.def.cost and u.def.cost.food) or 0)) end
    self:thinkPosture(fighters, f0)
  end
  if #fighters == 0 then return end
  -- 1. defend: anything hostile near our buildings pulls the whole army back
  local threat
  if self.level >= 2 then
    for _, b in ipairs(w.entities) do
      if b.alive and b.team == self.team and b.def.building then
        local foe = self:enemyNear(b.x, b.y, 650)
        if foe then threat = foe; break end
      end
    end
  end
  if threat then
    self.mode = "defend"
    self.target = nil
    -- workers in the way of a raid our army can't stop in time step back behind the hall
    if not self.P.legacy then
      local raid, guard, heroRaid = 0, 0, 0
      local tx, ty = threat.x, threat.y
      w:query(tx, ty, 500, function(o)
        if o.alive and o.team and o.team > 0 and o.def.weapon and not o.def.building and not o.def.worker then
          local sv = o.hp * (o.def.weapon.damage / o.def.weapon.reload)
          if w:hostile(o.team, self.team) then raid = raid + sv; if o.key == "commander" then heroRaid = heroRaid + sv end
          elseif o.team == self.team then guard = guard + sv end
        end
      end)
      local hall = self:hall()
      -- To Arms: a raid at a hall that the army can't stop alone but the army and the workers
      -- around that hall together can - call them up (from level 3; they go back on their own)
      local near, nd
      for _, b in ipairs(w.entities) do
        if b.alive and b.team == self.team and b.def.hall and b.built >= 1 then
          local d = U.dist(b.x, b.y, tx, ty)
          if not nd or d < nd then near, nd = b, d end
        end
      end
      if near and nd < C.ARMS_R and raid > guard * 1.2 and self.level >= 3 and not near.armsOn then
        local ws, wn = 0, 0
        for _, e in ipairs(w.entities) do
          if e.alive and e.team == self.team and e.def.worker and U.dist(e.x, e.y, near.x, near.y) <= C.ARMS_R then
            wn = wn + 1
            ws = ws + e.hp * (e.def.weapon.damage * C.ARMS_DMG / e.def.weapon.reload) / C.ARMS_ARMOR
          end
        end
        -- (or the last ditch: the hall itself is under attack and the army is gone - whatever
        -- it costs, a base that falls loses the game anyway)
        -- (a hero among the raiders counts three times over: his skills cut down a crowd of
        -- workers at once, which plain health-times-damage doesn't see)
        local winnable = wn >= 4 and guard + ws * (0.6 + 0.05 * self.level) > raid + heroRaid * 2
        -- (but only with a real crowd to call: one fresh worker at a time walking out of the hall
        -- into an army was the whole workforce fed away, and then no economy to come back with)
        local lastDitch = wn >= 3 and nd < 650 and self:armyFood() < 8
        if (winnable or lastDitch) and not NOARMS then
          local n = C.toArms(w, near)
          Tel.note(w, "defend", self.team, string.format("To Arms! %d workers fight %s", n, winnable and "a raid at the hall" or "for the hall - last ditch"))
        end
      end
      if near and near.armsOn then
        -- (the militia handle themselves; nobody flees)
      elseif hall and raid > guard * 1.2 then
        local dx, dy = U.norm(hall.x - tx, hall.y - ty)
        for _, e in ipairs(w.entities) do
          if e.alive and e.team == self.team and e.def.worker and not e.inMine and U.dist(e.x, e.y, tx, ty) < 420 then
            local o = e.orders[1]
            if not (o and o.type == "move" and o.flee) then
              w:issue(e, { type = "move", x = hall.x + dx * 260 + self.rng:random(-60, 60), y = hall.y + dy * 260 + self.rng:random(-60, 60), flee = true })
            end
          end
        end
        if w.time >= (self.fleeNote or 0) then
          self.fleeNote = w.time + 30
          Tel.note(w, "defend", self.team, "workers pull back from a raid the army can't stop")
        end
      end
    end
    for _, u in ipairs(fighters) do
      if not (u.orders[1] and u.orders[1].type == "amove" and U.dist(u.orders[1].x, u.orders[1].y, threat.x, threat.y) < 300) then
        w:issue(u, { type = "amove", x = threat.x, y = threat.y })
      end
    end
    -- workers fight back in a pinch against a small raid (they're cheap to replace later)
    return
  end
  -- 1b. finish it: once they have no army and no hero standing (or no hall and no workers),
  -- the game is only over when every building of theirs is down. Skip the creeping and the
  -- waiting and go and knock the rest flat, building by building, with direct attack orders
  if self:finishOff(fighters) then return end
  local food = 0
  for _, u in ipairs(fighters) do food = food + (u.key == "commander" and 4 or (u.def.cost.food or 0)) end
  local cx, cy = 0, 0
  for _, u in ipairs(fighters) do cx, cy = cx + u.x, cy + u.y end
  cx, cy = cx / #fighters, cy / #fighters
  -- 2. attacking: keep going while we're winning, fall back when beaten
  -- out of gold income for a minute and a half: stop waiting
  if (tm.goldRate or 1) >= 50 or t < 600 then self.brokeSince = nil else self.brokeSince = self.brokeSince or t end
  local broke = self.brokeSince and t - self.brokeSince > 90
  -- (decided to dig in: the wave comes home)
  if self.mode == "attack" and self.posture == "turtle" and not broke then self.mode = "gather" end
  if self.mode == "attack" then
    local near = {}
    for _, o in ipairs(w.entities) do
      if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and not o.def.building and o.def.weapon and U.dist(o.x, o.y, cx, cy) < 700 then near[#near + 1] = o end
    end
    if not broke and (strength(near) > strength(fighters) * self.P.regroupRatio or food < self.attackFood * 0.35) then
      self.mode = "regroup"
      self.regroupUntil = t + 30
      -- that wave failed: the next one waits for a bigger army instead of trickling in
      if not self.P.legacy then self.failedWaves = math.min(3, (self.failedWaves or 0) + 1) end
    else
      local tgt = self:attackTarget(cx, cy)
      if DBG and t > 1500 and math.floor(t) % 30 == 0 then
        print("ATK", math.floor(t), self.team, tgt and tgt.key, tgt and math.floor(tgt.x), tgt and math.floor(tgt.y), math.floor(cx), math.floor(cy), #fighters)
      end
      if tgt then
        -- the main body: the fighter with the most friends around it. Stragglers (a freshly revived
        -- hero, new units from the barracks) walk to it instead of marching alone into the enemy
        local lead, ln = nil, -1
        for _, u in ipairs(fighters) do
          local n = 0
          for _, v in ipairs(fighters) do if U.dist2(u.x, u.y, v.x, v.y) < 400 * 400 then n = n + 1 end end
          if n > ln then lead, ln = u, n end
        end
        for _, u in ipairs(fighters) do
          local o = u.orders[1]
          local far = not self.P.legacy and ln >= 3 and U.dist(u.x, u.y, lead.x, lead.y) > 700 and not self:enemyNear(u.x, u.y, 450)
          if far then
            if not (o and o.join and U.dist(o.x, o.y, lead.x, lead.y) < 300) then
              w:issue(u, { type = "amove", x = lead.x, y = lead.y, join = true })
            end
          elseif not o or (o.type == "amove" and U.dist(o.x, o.y, tgt.x, tgt.y) > 250) or o.type == "move" then
            w:issue(u, { type = "amove", x = tgt.x, y = tgt.y })
          end
        end
        -- better players focus a hurt enemy hero
        if self.P.focusHero then
          for _, o in ipairs(near) do
            if o.key == "commander" and o.hp < o.maxhp * 0.5 then
              for _, u in ipairs(fighters) do if U.dist(u.x, u.y, o.x, o.y) < 450 then w:issue(u, { type = "attack", target = o }) end end
              break
            end
          end
        end
      end
      return
    end
  end
  if self.mode == "regroup" and t < (self.regroupUntil or 0) then
    local hx, hy = self:rallyPoint()
    for _, u in ipairs(fighters) do
      if U.dist(u.x, u.y, hx, hy) > 300 and not (u.orders[1] and u.orders[1].type == "move") then
        w:issue(u, { type = "move", x = hx + self.rng:random(-80, 80), y = hy + self.rng:random(-80, 80) })
      end
    end
    return
  end
  -- (the posture - creep, mass up, strike, raid or dig in - is thought over above, AI War style:
  -- the best only some of the time)
  -- 3. creeping: with the hero and a few units, clear camps for experience and the middle mine
  -- (expansion time and a camp guards the mine we want: clearing it is the job, whatever the posture)
  local clearing = false
  if not self.P.legacy and self.posture ~= "turtle" and t > self.P.expandAt - 60 and self:count(self.race.hall, true) < 2 then
    clearing = self:expansionGuard() ~= nil
  end
  -- (the old habits creep here by posture; the hunting party below does it now, after the wave
  -- check - only clearing our next mine's camp comes first)
  local camp = self.P.creep and (self.P.legacy or clearing) and self:creepTarget(fighters, food)
  if camp and clearing and camp == self:expansionGuard() and (self.clearNote or 0) < t then
    self.clearNote = t + 60
    Tel.note(w, "expand", self.team, "clearing the camp at our next gold mine")
  end
  if camp then
    self.mode = "creep"
    for _, u in ipairs(fighters) do
      local o = u.orders[1]
      if not o or (o.type == "amove" and U.dist(o.x, o.y, camp.x, camp.y) > 200) then
        w:issue(u, { type = "amove", x = camp.x, y = camp.y })
      end
    end
    return
  end
  -- 3b. dug in: the army waits by the towers (it still defends, above); it comes out only
  -- when it's clearly the stronger side again
  if self.posture == "turtle" then
    local mine, theirs = strength(fighters), 0
    for _, o in ipairs(w.entities) do
      if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.worker and not o.def.building then
        theirs = theirs + o.hp * (o.def.weapon.damage / o.def.weapon.reload)
      end
    end
    if mine < theirs * 1.6 then
      self.mode = "turtle"
      local hall = self:hall()
      local towersAt
      for _, b2 in ipairs(w.entities) do
        if b2.alive and b2.team == self.team and b2.key == self.race.tower then towersAt = b2; break end
      end
      local hx, hy = (towersAt or hall or fighters[1]).x, (towersAt or hall or fighters[1]).y
      for _, u in ipairs(fighters) do
        if U.dist(u.x, u.y, hx, hy) > 260 and #u.orders == 0 then
          w:issue(u, { type = "amove", x = hx + self.rng:random(-110, 110), y = hy + self.rng:random(-110, 110) })
        end
      end
      return
    end
  end
  -- 4. strong enough: attack
  local need = math.min(self.attackFood + math.floor(t / 300) * 4 + 4 * (self.failedWaves or 0), 40)
  if t > 1200 then need = math.min(need, 18) end -- late game: no more turtling
  -- the posture sets how big a wave it waits for
  if not self.P.legacy then
    if self.posture == "strike" then need = math.floor(need * 0.65)
    elseif self.posture == "raid" then need = math.min(need, math.max(8, math.floor(self.attackFood * 0.45)))
    elseif self.posture == "mass" then need = math.min(40, math.floor(need * 1.35)) end
  end
  -- better players attack when they're actually stronger, not at a fixed army size
  if self.P.smart and food >= (self.P.legacy and 10 or math.max(12, self.attackFood * 0.7) + 3 * (self.failedWaves or 0)) then
    local mine = strength(fighters)
    local theirs = 0
    for _, o in ipairs(w.entities) do
      if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.worker then
        local s = o.hp * (o.def.weapon.damage / o.def.weapon.reload)
        -- (towers fight from where they stand: they matter where we'd attack, not across the map)
        if o.def.building then s = s * (self.P.legacy and 0.9 or 0.6) end
        theirs = theirs + s
      end
    end
    if mine > theirs * self.P.attackRatio then need = 0 end
  end
  -- a wave into a much bigger army is just feeding them: hold and grow instead (usually -
  -- the better players more reliably)
  local outmatched = false
  if not self.P.legacy and not broke and t < 1200 and (food >= need or (tm.foodUsed or 0) >= D.CRAFT.FOOD_CAP - 6) then
    local mine, theirs = strength(fighters), 0
    for _, o in ipairs(w.entities) do
      if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.building and not o.def.worker then
        theirs = theirs + o.hp * (o.def.weapon.damage / o.def.weapon.reload)
      end
    end
    if mine < theirs * 0.75 and self.rng:random() < 0.45 + 0.07 * self.level then
      outmatched = true
      if t >= (self.holdNote or 0) then
        self.holdNote = t + 60
        Tel.note(w, "wave", self.team, string.format("holding the wave: their army is bigger (%d%% of theirs)", math.floor(mine / math.max(1, theirs) * 100)))
      end
    end
  end
  -- (our hero two or more levels behind theirs: catch up by hunting first, unless our army is
  -- far bigger - a wave led by an under-levelled hero just feeds theirs)
  if not self.P.legacy and not broke and not outmatched and t < 1200 then
    local mh, th = 0, 0
    for _, h in ipairs(C.heroesOf(w, self.team, false)) do mh = math.max(mh, h.clevel or 0) end
    for tt = 1, w.np do
      if w:hostile(tt, self.team) then for _, h in ipairs(C.heroesOf(w, tt, false)) do th = math.max(th, h.clevel or 0) end end
    end
    if th >= mh + 2 then
      local mine, theirs = strength(fighters), 0
      for _, o in ipairs(w.entities) do
        if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.building and not o.def.worker then
          theirs = theirs + o.hp * (o.def.weapon.damage / o.def.weapon.reload)
        end
      end
      if mine < theirs * 1.6 then
        outmatched = true
        if t >= (self.lvlNote or 0) then
          self.lvlNote = t + 60
          Tel.note(w, "wave", self.team, string.format("holding the wave: our hero is level %d, theirs %d - hunting first", mh, th))
        end
      end
    end
  end
  -- out of gold for good: no point waiting, go and finish it
  if not outmatched and (food >= need or (tm.foodUsed or 0) >= D.CRAFT.FOOD_CAP - 6 or broke) then
    self.mode = "attack"
    if not self.P.legacy then
      self.tgtState = {} -- a fresh plan for each wave
      Tel.note(w, "wave", self.team, string.format("wave: %d food of units%s (%s)", food, #C.heroesOf(w, self.team, false) > 0 and " with the hero" or "", self.posture or "?"))
    end
    return
  end
  -- 4b. no wave yet: the hunting party - the hero and the army with him - goes after creeps and
  -- after the enemy's units wherever it's clearly the stronger side
  if not self.P.legacy and self:hunt(fighters) then return end
  -- 5. otherwise: gather at the rally point
  self.mode = "gather"
  local hx, hy = self:rallyPoint()
  for _, u in ipairs(fighters) do
    if U.dist(u.x, u.y, hx, hy) > 350 and #u.orders == 0 then
      w:issue(u, { type = "amove", x = hx + self.rng:random(-90, 90), y = hy + self.rng:random(-90, 90) })
    end
  end
end

---------------------------------------------------------------------------
-- The hunting party: how a player levels heroes. New units walk out to the hero, and the party
-- hunts creep camps and the enemy's units - workers at a mine, a lone unit, a hurt hero, a
-- small army - wherever it is clearly stronger than what's around them (their nearby troops,
-- towers, and the workers a hall could call To Arms). On maps with more than one way into the
-- base a small home guard stays behind.

function AI:homeGuard(fighters)
  if not self.openMap then return {}, fighters end
  local G = math.floor(1 + 0.6 * self.level) -- food of units that stay home (level 5: 4)
  local total = 0
  for _, u in ipairs(fighters) do if u.key ~= "commander" then total = total + (u.def.cost.food or 0) end end
  if total < G * 2 then return {}, fighters end -- (a small army goes out whole: the hero needs it)
  local hx, hy = self:rallyPoint()
  local list = {}
  for _, u in ipairs(fighters) do if u.key ~= "commander" then list[#list + 1] = u end end
  table.sort(list, function(a, b) return U.dist2(a.x, a.y, hx, hy) < U.dist2(b.x, b.y, hx, hy) end)
  local guard, gset, f = {}, {}, 0
  for _, u in ipairs(list) do
    if f >= G then break end
    guard[#guard + 1] = u; gset[u] = true; f = f + (u.def.cost.food or 0)
  end
  local party = {}
  for _, u in ipairs(fighters) do if not gset[u] then party[#party + 1] = u end end
  return guard, party
end

-- what stands around (x, y) on the enemy's side: their fighters, towers in range, and the
-- workers a hall nearby could call To Arms
function AI:defenseAt(x, y)
  local w = self.world
  local s = 0
  w:query(x, y, 950, function(o)
    if o.alive and not o.dormant and not o.neutral and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon then
      local d = U.dist(o.x, o.y, x, y)
      local sv = o.hp * (o.def.weapon.damage / o.def.weapon.reload)
      if o.def.building then
        if d < (o.def.weapon.range or 300) + 120 then s = s + sv end
      elseif o.def.worker then
        -- (workers by a hall can be called up, and hit a lot harder then)
        local hall
        w:query(o.x, o.y, C.ARMS_R, function(b) if b.alive and b.team == o.team and b.def.hall then hall = b end end)
        if hall and d < 600 then s = s + sv * C.ARMS_DMG / C.ARMS_ARMOR * 0.7 elseif d < 300 then s = s + sv end
      elseif d < 850 then
        -- (an army a little way off joins the fight: count it too)
        s = s + sv * (o.key == "commander" and 1.8 or 1)
      end
    end
  end)
  return s
end

function AI:preyTarget(party, lead)
  local w = self.world
  local mine = 0
  for _, u in ipairs(party) do
    mine = mine + u.hp * ((u.def.weapon and u.def.weapon.damage or 5) / (u.def.weapon and u.def.weapon.reload or 1)) * (u.key == "commander" and 1.8 or 1)
  end
  local reach = 1900 + 60 * self.level
  local best, bs
  for _, o in ipairs(w.entities) do
    if o.alive and not o.dormant and not o.neutral and o.team and o.team > 0 and w:hostile(o.team, self.team)
      and not o.def.building and not o.inMine then
      local d = U.dist(o.x, o.y, lead.x, lead.y)
      if d < reach then
        -- (cheap test first: score, then only the best few get the costly strength check)
        local sc = d
        if o.def.worker then sc = sc * 0.75 end
        if o.key == "commander" and o.hp < o.maxhp * 0.5 then sc = sc * 0.6 end
        if not bs or sc < bs then
          if mine > self:defenseAt(o.x, o.y) * self.P.huntRatio then best, bs = o, sc end
        end
      end
    end
  end
  return best, bs
end

function AI:hunt(fighters)
  local w = self.world
  local t = w.time
  local guard, party = self:homeGuard(fighters)
  -- the home guard waits in front of the hall
  if #guard > 0 then
    local hx, hy = self:rallyPoint()
    for _, u in ipairs(guard) do
      if U.dist(u.x, u.y, hx, hy) > 300 and (#u.orders == 0 or (u.orders[1].hunt)) then
        w:issue(u, { type = "amove", x = hx + self.rng:random(-90, 90), y = hy + self.rng:random(-90, 90) })
      end
    end
  end
  if #party == 0 then return false end
  if t < (self.huntPause or 0) then return false end
  local lead
  for _, u in ipairs(party) do if u.key == "commander" then lead = u; break end end
  if not lead then
    local ln = -1
    for _, u in ipairs(party) do
      local n = 0
      for _, v in ipairs(party) do if U.dist2(u.x, u.y, v.x, v.y) < 400 * 400 then n = n + 1 end end
      if n > ln then lead, ln = u, n end
    end
  end
  local pf = 0
  for _, u in ipairs(party) do pf = pf + (u.key == "commander" and 4 or (u.def.cost.food or 0)) end
  -- a fight going wrong: fall back home and wait a little (a lost hunting party is the enemy
  -- hero's experience - the way a game snowballs)
  local mineS, theirS = 0, 0
  for _, u in ipairs(party) do
    if U.dist(u.x, u.y, lead.x, lead.y) < 700 then mineS = mineS + strength({ u }) * (u.key == "commander" and 1.8 or 1) end
  end
  for _, o in ipairs(w.entities) do
    if o.alive and not o.dormant and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.worker
      and U.dist(o.x, o.y, lead.x, lead.y) < 700 then
      theirS = theirS + strength({ o }) * (o.key == "commander" and 1.8 or (o.def.building and 0.8 or 1))
    end
  end
  if theirS > mineS * (1.05 - 0.02 * self.level) then
    self.huntPause = t + 25
    self.mode = "regroup"
    self.regroupUntil = t + 20
    Tel.note(w, "hunt", self.team, "hunting party falls back: the fight is going against it")
    local hx, hy = self:rallyPoint()
    for _, u in ipairs(party) do w:issue(u, { type = "move", x = hx + self.rng:random(-80, 80), y = hy + self.rng:random(-80, 80) }) end
    return true
  end
  local camp = self.P.creep and self:creepTarget(party, pf)
  local campD = camp and U.dist(camp.x, camp.y, lead.x, lead.y)
  local prey, preyS = nil, nil
  if self.level >= 3 then prey, preyS = self:preyTarget(party, lead) end
  local tx, ty, what
  if prey and (not campD or preyS * 0.8 < campD) then
    tx, ty, what = prey.x, prey.y, prey
  elseif camp then
    tx, ty, what = camp.x, camp.y, camp
  else
    return false
  end
  self.mode = "hunt"
  if what ~= self.huntWhat and w.tel and t >= (self.huntNote or 0) then
    self.huntNote = t + 20
    Tel.note(w, "hunt", self.team, what == camp and "hunting party: a creep camp"
      or string.format("hunting party: their %s%s", what.def.name or what.key, what.def.worker and " (a worker)" or ""))
  end
  self.huntWhat = what
  for _, u in ipairs(party) do
    local o = u.orders[1]
    if u ~= lead and U.dist(u.x, u.y, lead.x, lead.y) > 700 and not self:enemyNear(u.x, u.y, 400) then
      -- (new units from the barracks, a risen hero: walk out to the party)
      if not (o and o.join and U.dist(o.x, o.y, lead.x, lead.y) < 300) then
        w:issue(u, { type = "amove", x = lead.x, y = lead.y, join = true, hunt = true })
      end
    elseif not o or o.type == "move" or (o.type == "amove" and U.dist(o.x, o.y, tx, ty) > 220) then
      w:issue(u, { type = "amove", x = tx, y = ty, hunt = true })
    end
  end
  return true
end

-- the enemy is beaten but not finished: every fighter goes for the nearest of their buildings
-- (skipping one the army hasn't managed to scratch for a while - something in the way)
function AI:finishOff(fighters)
  local w = self.world
  local t = w.time
  local army, heroes, workers, halls = 0, 0, 0, 0
  local blds = {}
  for _, o in ipairs(w.entities) do
    if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) then
      if o.def.building then
        blds[#blds + 1] = o
        if o.def.hall then halls = halls + 1 end
      elseif o.key == "commander" then heroes = heroes + 1
      elseif o.def.worker then workers = workers + 1
      elseif o.def.weapon then army = army + 1 end
    end
  end
  if #blds == 0 or t < 240 then self.finishing = nil; return false end
  -- (a fallen hero they can raise again at an altar still counts: they're not finished yet)
  for tt = 1, w.np do
    if w:hostile(tt, self.team) then
      for _, o in ipairs(C.heroesOf(w, tt, true)) do
        if not o.alive and o.respawnAt then
          for _, b in ipairs(blds) do if b.team == tt and b.def.altar then heroes = heroes + 1; break end end
        end
      end
    end
  end
  local beaten = (army == 0 and heroes == 0) or (halls == 0 and workers == 0 and army <= 2)
  if not beaten then self.finishing = nil; return false end
  if not self.finishing then
    self.finishing = { skip = {} }
    Tel.note(w, "finish", self.team, string.format("they're beaten: knocking down their last %d building%s", #blds, #blds == 1 and "" or "s"))
  end
  local F = self.finishing
  self.mode = "attack"
  -- the main body's middle
  local cx, cy = 0, 0
  for _, u in ipairs(fighters) do cx, cy = cx + u.x, cy + u.y end
  cx, cy = cx / #fighters, cy / #fighters
  -- watchdog: the target hasn't lost health in 45 seconds - try another one for a minute
  local tg = F.target
  if tg and tg.alive then
    if tg.hp < (F.hp or 1e9) - 1 then F.hp, F.since = tg.hp, t end
    -- (still walking there doesn't count)
    if U.dist(cx, cy, tg.x, tg.y) > 500 then F.since = t end
    if t - (F.since or t) > 45 then
      F.skip[tg] = t + 60
      Tel.note(w, "finish", self.team, string.format("can't get at their %s - trying another building", tg.def.name or tg.key))
      tg = nil
    end
  else tg = nil end
  if not tg then
    local bd
    for _, b in ipairs(blds) do
      if not (F.skip[b] and F.skip[b] > t) then
        local d = U.dist(cx, cy, b.x, b.y)
        if b.def.weapon then d = d * 0.8 end -- towers first: they're shooting back
        if not bd or d < bd then tg, bd = b, d end
      end
    end
    if not tg then F.skip = {}; tg = blds[1] end
    F.target, F.hp, F.since = tg, tg.hp, t
  end
  for _, u in ipairs(fighters) do
    local o = u.orders[1]
    -- (anything fighting back nearby gets dealt with first)
    local foe = self:enemyNear(u.x, u.y, 300)
    if foe then
      if not (o and o.type == "attack" and o.target and o.target.alive) then w:issue(u, { type = "attack", target = foe }) end
    elseif w:canTarget(u, tg) then
      if not (o and o.type == "attack" and o.target == tg) then w:issue(u, { type = "attack", target = tg }) end
    elseif not (o and o.type == "amove" and U.dist(o.x, o.y, tg.x, tg.y) < 200) then
      w:issue(u, { type = "amove", x = tg.x, y = tg.y })
    end
  end
  return true
end

function AI:rallyPoint()
  local hall = self:hall()
  if not hall then return self.world.teams[self.team].startX, self.world.teams[self.team].startY end
  -- in front of the hall, toward the middle of the map (the way out of the base)
  local w = self.world
  local mx, my = w.map.w * w.T / 2, w.map.h * w.T / 2
  local dx, dy = U.norm(mx - hall.x, my - hall.y)
  local x, y = hall.x + dx * 380, hall.y + dy * 380
  local tx, ty = w.map:tileAt(x, y)
  local nx, ny = w.map:nearestTile(tx, ty, function(a, b) return w.map:passable("land", a, b) end, 8)
  if nx then x, y = w.map:center(nx, ny) end
  return x, y
end

-- the nearest living creep camp we can take: small ones with the hero early, the
-- middle one (with its boss) once the army is a real one
-- the opening minutes: the hero creeps the small camps by our base on his own, as players do
local function t0Early(w) return w.time < 150 end

function AI:creepTarget(fighters, food)
  local w = self.world
  local heroes = C.heroesOf(w, self.team, false)
  if #heroes == 0 then return nil end
  local h = heroes[1]
  local best, bd
  -- (a real army goes creeping, not the hero with a grunt: the hero alone loses units to it)
  local troops = 0
  for _, u in ipairs(fighters) do if u.key ~= "commander" and u.def.cost then troops = troops + (u.def.cost.food or 0) end end
  local guard = not self.P.legacy and self:expansionGuard()
  for _, cp in ipairs(w.craft.camps) do
    local hp, alive = 0, 0
    for _, u in ipairs(cp.units) do if u.alive then hp = hp + u.hp; alive = alive + 1 end end
    if alive > 0 then
      local myHp = 0
      -- (a hero's skills and healing make him worth more than his health alone)
      for _, u in ipairs(fighters) do myHp = myHp + u.hp * ((u.key == "commander" and not self.P.legacy) and 1.8 or 1) end
      local bigCamp = alive >= 4
      -- (a hero of level 3+ carries a small army: waiting for six food of troops before a big camp
      -- left it level 2 for nine minutes while the player hunted every camp on the map)
      local hl0 = h.clevel or 0
      local need = (self.P.legacy or hl0 < 3) and (bigCamp and 6 or 3) or (bigCamp and 4 or 2)
      if myHp > hp * self.P.creepRatio and (self.P.legacy or troops >= need or t0Early(w)) then
        local d = U.dist(h.x, h.y, cp.x, cp.y)
        -- the camp in the way of our next expansion counts as much nearer
        if cp == guard then d = d * 0.35 end
        -- the enemy's side of the map is off limits for creeping
        local enemyHall
        for _, e in ipairs(w.entities) do
          -- (camps by an enemy hall are off limits - but only near it: a player who expands
          -- early used to put half the map's camps out of bounds)
          if e.alive and e.def.hall and w:hostile(e.team, self.team) and U.dist(e.x, e.y, cp.x, cp.y) < (self.P.legacy and 1700 or 750) then enemyHall = true end
        end
        if not enemyHall and (not bd or d < bd) then best, bd = cp, d end
      end
    end
  end
  return best
end

-- what to march on: the nearest enemy building (their expansion first), else their units
-- every dozen seconds: what to do with the army now. Scores follow the situation and the
-- personality; brain.commit takes the best only some of the time (sharper at higher levels)
function AI:thinkPosture(fighters, food)
  local w = self.world
  local t = w.time
  if t < (self.nextPosture or 0) then return end
  self.nextPosture = t + 12
  local P = self.p.w
  local mine = strength(fighters)
  local theirs, towers, exposed = 0, 0, 0
  for _, o in ipairs(w.entities) do
    if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) then
      if o.def.weapon and not o.def.worker then
        local s = o.hp * (o.def.weapon.damage / o.def.weapon.reload)
        if o.def.building then towers = towers + s * 0.6 else theirs = theirs + s end
      end
    end
  end
  exposed = #self:exposedEconomy()
  local odds = mine / math.max(1, mine + theirs + towers * 0.5)
  local h = C.heroesOf(w, self.team, false)[1]
  local hl = h and h.clevel or 0
  local camp = self.P.creep and self:creepTarget(fighters, food)
  local opts = {
    { key = "creep", label = "creep with the hero", score = camp and (0.55 * P.creep * (hl < 3 and 1.3 or (hl < 5 and 0.8 or 0.4)) * (t < 780 and 1 or 0.5)) or 0 },
    { key = "mass", label = "mass up first", score = 0.45 * P.patience * (1.25 - odds) },
    { key = "strike", label = "strike", score = 0.55 * P.aggression * (0.3 + odds) * (t > 210 and 1 or 0.3) },
    -- beaten up (army gone, theirs still around): towers at home, the army behind them, let them come
    -- (a spell, not a way of life: about two and a half minutes, then not again for four)
    { key = "turtle", label = "dig in behind towers", score = (not self.P.legacy and odds < 0.3 and t > 300 and food < 8 and t >= (self.turtleCool or 0))
      and (0.5 * (P.patience or 1) * (1.4 - odds) * (theirs > 0 and 1 or 0.3)) or 0 },
    { key = "raid", label = "raid their economy", score = exposed > 0 and (0.45 * P.raid * (0.6 + 0.4 * odds) * (1 + math.min(1, towers / math.max(1, theirs + 1)) * 0.5) * (t > 180 and 1 or 0.3)) or 0 },
  }
  local o, changed = B.commit(self.postState, opts, self.level, self.rng, t, { reconsider = 50, minHold = 20, margin = 1.25 })
  if not o then return end
  self.posture = o.key
  if o.key == "turtle" then
    self.turtleSince = self.turtleSince or t
    if t - self.turtleSince > 150 then
      -- dug in long enough: come out (mass up and go again) and don't dig in again for a while
      self.turtleCool, self.turtleSince = t + 240, nil
      self.posture = "mass"
      self.postState = {}
      Tel.note(w, "posture", self.team, "done digging in: building up to strike again")
      return
    end
  else
    self.turtleSince = nil
  end
  if changed then Tel.note(w, "posture", self.team, B.explain(opts, o)) end
end

-- the enemy's economy away from their towers: workers out at a mine or a wood line, and halls
-- (an expansion) no tower covers
function AI:exposedEconomy()
  local w = self.world
  local towers, out = {}, {}
  for _, e in ipairs(w.entities) do
    if e.alive and e.team and e.team > 0 and w:hostile(e.team, self.team) and e.def.building and e.def.weapon and e.built >= 1 then towers[#towers + 1] = e end
  end
  for _, e in ipairs(w.entities) do
    if e.alive and e.team and e.team > 0 and w:hostile(e.team, self.team) and (e.def.worker or e.def.hall) then
      local covered = false
      for _, tw in ipairs(towers) do
        local r = (tw.def.weapon.range or 300) + 80
        if U.dist2(e.x, e.y, tw.x, tw.y) < r * r then covered = true; break end
      end
      if not covered then out[#out + 1] = e end
    end
  end
  return out
end

-- the wave's plan: their base, their economy, their army or their hero - weighed like the
-- Annihilation AI weighs its targets, committed for a while, and logged
function AI:pickPlan(cx, cy)
  local w = self.world
  local t = w.time
  local P = self.p.w
  local diag = math.sqrt((w.map.w * w.T) ^ 2 + (w.map.h * w.T) ^ 2)
  local function guardAt(x, y, r)
    local s = 0
    for _, o in ipairs(w.entities) do
      if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.worker and U.dist2(o.x, o.y, x, y) < r * r then
        s = s + o.hp * (o.def.weapon.damage / o.def.weapon.reload) * (o.def.building and 1.25 or 1)
      end
    end
    return s
  end
  local opts = {}
  -- their base: the hall with the most around it
  local base
  for _, e in ipairs(w.entities) do
    if e.alive and e.team and e.team > 0 and w:hostile(e.team, self.team) and e.def.hall then
      if not base or U.dist(cx, cy, e.x, e.y) < U.dist(cx, cy, base.x, base.y) then base = e end
    end
  end
  if base then
    local g = guardAt(base.x, base.y, 600)
    opts[#opts + 1] = { key = "base", label = "hit their base", x = base.x, y = base.y, ent = base,
      score = 0.5 * P.aggression / (1 + g / 4000) * (1 - 0.3 * U.dist(cx, cy, base.x, base.y) / diag) }
  end
  -- their economy away from the towers
  local eco = self:exposedEconomy()
  if #eco > 0 then
    local best, bn
    for _, e in ipairs(eco) do
      local n = 0
      for _, f in ipairs(eco) do if U.dist2(e.x, e.y, f.x, f.y) < 350 * 350 then n = n + 1 end end
      if not bn or n > bn then best, bn = e, n end
    end
    local g = guardAt(best.x, best.y, 500)
    opts[#opts + 1] = { key = "eco", label = string.format("raid their economy (%d)", bn), x = best.x, y = best.y, ent = best,
      score = 0.45 * P.raid * (0.6 + 0.1 * math.min(6, bn)) / (1 + g / 3000) * (self.posture == "raid" and 1.8 or 1) }
  end
  -- their army in the field
  local ax, ay, an = 0, 0, 0
  for _, o in ipairs(w.entities) do
    if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.building and not o.def.worker and o.key ~= "commander" then
      ax, ay, an = ax + o.x, ay + o.y, an + 1
    end
  end
  if an >= 3 then
    ax, ay = ax / an, ay / an
    -- (only worth it with the bigger army; and a raiding party avoids their army, it doesn't seek it)
    local rel = 1
    if not self.P.legacy then
      local mine, theirs = strength(self:armyUnits()), 0
      for _, o in ipairs(w.entities) do
        if o.alive and o.team and o.team > 0 and w:hostile(o.team, self.team) and o.def.weapon and not o.def.building and not o.def.worker then
          theirs = theirs + o.hp * (o.def.weapon.damage / o.def.weapon.reload)
        end
      end
      rel = U.clamp(mine / math.max(1, theirs), 0.15, 1.5) * (self.posture == "raid" and 0.3 or 1)
    end
    opts[#opts + 1] = { key = "army", label = string.format("wear down their army (%d)", an), x = ax, y = ay,
      score = 0.4 * P.aggression * (1 - 0.3 * U.dist(cx, cy, ax, ay) / diag) * rel }
  end
  -- their hero, if he's out on his own or hurt
  for _, o in ipairs(w.entities) do
    if o.alive and o.key == "commander" and o.team and w:hostile(o.team, self.team) then
      local g = guardAt(o.x, o.y, 450)
      local s = 0.45 * P.hunt * (o.hp / o.maxhp < 0.5 and 1.4 or 1) / (1 + math.max(0, g - o.hp * 30) / 3000)
      opts[#opts + 1] = { key = "hero", label = "go for their hero", x = o.x, y = o.y, ent = o, score = s }
    end
  end
  if #opts == 0 then return nil end
  local o, changed = B.commit(self.tgtState, opts, self.level, self.rng, t, { reconsider = 40, minHold = 15, margin = 1.3 })
  if not o then return nil end
  if changed then Tel.note(w, "target", self.team, B.explain(opts, o)) end
  -- the hero target moves: follow him
  if o.ent and o.ent.alive then return o.ent end
  return { x = o.x, y = o.y, key = o.key }
end

function AI:attackTarget(cx, cy)
  local w = self.world
  if not self.P.legacy then
    local p = self:pickPlan(cx, cy)
    if p then return p end
  end
  local best, bd
  for _, e in ipairs(w.entities) do
    if e.alive and e.team and e.team > 0 and w:hostile(e.team, self.team) and (e.def.building or e.key == "commander") then
      local d = U.dist(cx, cy, e.x, e.y)
      if e.def.weapon and e.def.building then d = d * 0.9 end
      if not bd or d < bd then best, bd = e, d end
    end
  end
  return best
end

return AI

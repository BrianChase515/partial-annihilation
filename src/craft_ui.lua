-- Commander Craft: HUD pieces (resource bar, build card prices, orders bar, sidebar)
-- and world decorations (trees, gold mines, what workers carry).
local D = require("src.defs")
local U = require("src.util")
local R = require("src.render")
local C = require("src.craft")
local ARENA = require("src.arena")

local CU = {}
local lg = love.graphics
local function font(n) return R.font(n) end

---------------------------------------------------------------------------
-- World

function CU.drawWorld(world, x0, y0, x1, y1, list)
  local map = world.map
  if map.mmDirty and map.minimap and map.mmData then
    map.minimap:replacePixels(map.mmData)
    map.mmDirty = false
  end
  C.drawGround(world, x0, y0, x1, y1)
end

-- drawn after the units: mine gold, worker loads
function CU.drawOver(world, cam, list)
  local T = world.T
  for _, e in ipairs(list) do
    if e.militia and e.alive then
      -- called To Arms: gold ring while running to the hall to arm up, red ring and a raised
      -- blade once armed, grey while going back to hang the weapons up
      local m = e.militia
      local tt = love.timer.getTime()
      lg.setLineWidth(2)
      if m.disarming then lg.setColor(0.7, 0.72, 0.75, 0.7)
      elseif m.armed then lg.setColor(1, 0.3, 0.2, 0.75 + 0.2 * math.sin(tt * 6))
      else lg.setColor(1, 0.8, 0.25, 0.6 + 0.3 * math.sin(tt * 10)) end
      lg.circle("line", e.x, e.y, (e.def.radius or 8) + 4)
      if m.armed and m.sling then
        -- a sling: a leather strap swung overhead, a stone in its pouch
        local a = tt * 9 + (e.id or 0)
        local px, py = e.x + 7 + math.cos(a) * 7, e.y - 20 + math.sin(a) * 4
        lg.setColor(0.6, 0.42, 0.22)
        lg.line(e.x + 5, e.y - 12, px, py)
        lg.setColor(0.78, 0.76, 0.72)
        lg.circle("fill", px, py, 2.2)
      elseif m.armed then
        lg.setColor(0.9, 0.92, 1)
        lg.line(e.x + 6, e.y - 16, e.x + 12, e.y - 26)
        lg.setColor(0.6, 0.4, 0.2)
        lg.line(e.x + 4, e.y - 14, e.x + 9, e.y - 17)
      end
      lg.setLineWidth(1)
    end
    if e.def.hall and e.armsOn and e.alive then
      local tt = love.timer.getTime()
      local C = require("src.craft")
      lg.setColor(1, 0.3, 0.2, 0.12 + 0.06 * math.sin(tt * 3))
      lg.setLineWidth(2)
      lg.circle("line", e.x, e.y, C.ARMS_R)
      lg.setLineWidth(1)
      lg.setFont(font(13))
      local s = 1 / math.max(cam.zoom, 0.7)
      local txt = "TO ARMS"
      lg.setColor(1, 0.4, 0.3)
      lg.print(txt, e.x - font(13):getWidth(txt) * s / 2, e.y - e.def.h * T * 0.5 - 22 * s, 0, s, s)
    end
    if e.key == "goldmine" and e.alive then
      local half = e.def.w * T * 0.5
      local f = math.max(0, e.gold / e.goldMax)
      lg.setColor(0, 0, 0, 0.6)
      lg.rectangle("fill", e.x - half, e.y + half + 4, half * 2, 7, 2)
      lg.setColor(1, 0.82, 0.25)
      lg.rectangle("fill", e.x - half, e.y + half + 4, half * 2 * f, 7, 2)
      if cam.zoom > 0.5 then
        lg.setFont(font(11))
        local s = 1 / math.max(cam.zoom, 0.7)
        local txt = U.fmt(math.floor(e.gold)) .. " gold"
        lg.setColor(1, 0.9, 0.5)
        lg.print(txt, e.x - font(11):getWidth(txt) * s / 2, e.y + half + 12, 0, s, s)
      end
      -- your workers on it: one pip each, out of the cap (green and FULL when it's full)
      local C = require("src.craft")
      local n = C.minersOn(world, world.playerTeam or 1, e)
      local cap = C.MINE_CAP
      local s = 1 / math.max(cam.zoom, 0.7)
      local py = e.y + half + (cam.zoom > 0.5 and 30 or 16) * s
      local gap = 11 * s
      local full = n >= cap
      for i = 1, cap do
        local px = e.x + (i - (cap + 1) / 2) * gap
        lg.setColor(0, 0, 0, 0.65); lg.circle("fill", px, py, 4.2 * s)
        if i <= n then
          if full then lg.setColor(0.45, 1, 0.5) else lg.setColor(1, 0.82, 0.25) end
          lg.circle("fill", px, py, 3.2 * s)
        else
          lg.setColor(1, 1, 1, 0.35); lg.setLineWidth(1); lg.circle("line", px, py, 3 * s)
        end
      end
      if full and cam.zoom > 0.5 then
        lg.setFont(font(10))
        lg.setColor(0.45, 1, 0.5)
        lg.print("FULL", e.x + (cap + 1) / 2 * gap, py - 6 * s, 0, s, s)
      end
    elseif e.carry and e.alive then
      if e.carry.kind == "gold" then lg.setColor(1, 0.82, 0.25) else lg.setColor(0.55, 0.36, 0.18) end
      lg.circle("fill", e.x + 7, e.y - 7, 4)
      lg.setColor(0, 0, 0, 0.7)
      lg.circle("line", e.x + 7, e.y - 7, 4)
    elseif e.chopping and e.alive and e.orders[1] and e.orders[1].type == "harvest" then
      local k = math.sin(world.time * 12 + e.id) * 0.5 + 0.5
      lg.setColor(0.9, 0.85, 0.7, 0.8)
      lg.setLineWidth(2)
      lg.line(e.x + math.cos(e.angle) * 6, e.y + math.sin(e.angle) * 6,
        e.x + math.cos(e.angle + k) * 14, e.y + math.sin(e.angle + k) * 14)
    end
  end
end

---------------------------------------------------------------------------
-- Top bar: gold, wood, food, upkeep, tier

function CU.drawTop(game)
  local w = game.world
  local tm = w.teams[1]
  local r = C.raceOf(w, 1)
  local x = 14
  local function chip(label, value, col, sub)
    lg.setFont(font(13))
    lg.setColor(col[1], col[2], col[3])
    lg.print(label, x, 10)
    x = x + font(13):getWidth(label) + 6
    lg.setFont(font(15))
    lg.setColor(1, 1, 1)
    lg.print(value, x, 8)
    x = x + font(15):getWidth(value) + 6
    if sub then
      lg.setFont(font(11))
      lg.setColor(0.6, 0.7, 0.8)
      lg.print(sub, x, 12)
      x = x + font(11):getWidth(sub)
    end
    x = x + 20
  end
  chip("GOLD", tostring(math.floor(tm.gold)), { 1, 0.82, 0.25 }, tm.goldRate and string.format("+%d/min", tm.goldRate) or nil)
  chip("WOOD", tostring(math.floor(tm.wood)), { 0.6, 0.85, 0.45 }, tm.woodRate and string.format("+%d/min", tm.woodRate) or nil)
  local full = (tm.foodUsed or 0) >= (tm.foodCap or 0)
  lg.setFont(font(13))
  lg.setColor(0.95, 0.6, 0.45)
  lg.print("FOOD", x, 10)
  x = x + font(13):getWidth("FOOD") + 6
  lg.setFont(font(15))
  if full then lg.setColor(1, 0.4, 0.35) else lg.setColor(1, 1, 1) end
  local ft = string.format("%d/%d", tm.foodUsed or 0, tm.foodCap or 0)
  lg.print(ft, x, 8)
  x = x + font(15):getWidth(ft) + 10
  local mul, txt, lvl = C.upkeep(tm)
  lg.setFont(font(12))
  if lvl == 1 then lg.setColor(0.5, 0.9, 0.5) elseif lvl == 2 then lg.setColor(1, 0.8, 0.3) else lg.setColor(1, 0.45, 0.35) end
  lg.print(txt, x, 11)
  x = x + font(12):getWidth(txt) + 18
  lg.setColor(0.85, 0.75, 0.5)
  lg.print(r.tierNames[tm.tier or 1], x, 11)
  game.craftTopRight = x + font(12):getWidth(r.tierNames[tm.tier or 1])
end

---------------------------------------------------------------------------
-- Command card: prices and greyed-out buttons

function CU.drawCardButton(game, b)
  local w = game.world
  local d = D.units[b.key]
  local ok, why = C.canOrder(w, 1, b.key)
  local mx, my = love.mouse.getPosition()
  local hover = mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h
  local active = game.mode == "build" and game.buildKey == b.key
  -- a tier lock is a different grey from "can't afford yet"
  local locked = why and (why:match("^Needs") or why:match("^Hero #") or why:match("^Already") or why:match("three heroes"))
  lg.setColor(0.12, 0.15, 0.2)
  if hover then lg.setColor(0.18, 0.24, 0.3) end
  if active then lg.setColor(0.15, 0.32, 0.22) end
  lg.rectangle("fill", b.x, b.y, b.w, b.h, 6)
  lg.setColor(0.3, 0.38, 0.46)
  lg.rectangle("line", b.x + 0.5, b.y + 0.5, b.w - 1, b.h - 1, 6)
  local iconKey = b.key
  if d.heroRecruit then iconKey = "cls_" .. d.heroRecruit end
  if d.research or d.heroRecruit then
    require("src.icons").draw(iconKey, b.x + b.w / 2, b.y + b.h / 2 - 6, 34)
    if not require("src.icons").has(iconKey) then
      lg.setFont(font(14)); lg.setColor(1, 0.9, 0.6)
      lg.print(d.short, b.x + b.w / 2 - font(14):getWidth(d.short) / 2, b.y + b.h / 2 - 14)
    end
  else
    require("src.ui").drawIcon(b.key, b.x + b.w / 2, b.y + b.h / 2 - 6, 40, 1)
  end
  if locked then
    lg.setColor(0.05, 0.06, 0.08, 0.72)
    lg.rectangle("fill", b.x, b.y, b.w, b.h, 6)
    lg.setFont(font(10))
    lg.setColor(0.8, 0.7, 0.5)
    local tierN = d.tier and ("T" .. d.tier) or "--"
    lg.print(tierN, b.x + b.w - font(10):getWidth(tierN) - 4, b.y + 3)
  elseif not ok then
    lg.setColor(0.25, 0.05, 0.05, 0.35)
    lg.rectangle("fill", b.x, b.y, b.w, b.h, 6)
  end
  local g, wd = C.price(w, 1, b.key)
  lg.setFont(font(11))
  lg.setColor(1, 0.82, 0.25)
  lg.print(tostring(g), b.x + 4, b.y + b.h - 16)
  if wd > 0 then
    lg.setColor(0.6, 0.85, 0.45)
    local t = tostring(wd)
    lg.print(t, b.x + b.w - font(11):getWidth(t) - 4, b.y + b.h - 16)
  end
  lg.setColor(1, 1, 1, 0.75)
  lg.print(string.upper(b.hotkey or ""), b.x + 5, b.y + 3)
  if b.kind == "factory" then
    local n = 0
    for _, f in ipairs(game:selectedFactories()) do
      for _, k in ipairs(f.queue) do if k == b.key then n = n + 1 end end
    end
    if n > 0 then
      lg.setFont(font(15))
      lg.setColor(0.4, 1, 0.5)
      lg.print(tostring(n), b.x + b.w - font(15):getWidth(tostring(n)) - 5, b.y + 2)
    end
  end
  return hover
end

function CU.tooltip(game, b)
  local w = game.world
  local d = D.units[b.key]
  local g, wd, food = C.price(w, 1, b.key)
  local lines = { d.name }
  if d.heroRecruit then
    local cls = ARENA.byClass[d.heroRecruit]
    lines[1] = "Hero: " .. cls.name
    lines[#lines + 1] = cls.tag
  end
  local cost = string.format("Cost: %d gold", g)
  if wd > 0 then cost = cost .. string.format(", %d wood", wd) end
  if food > 0 then cost = cost .. string.format(", %d food", food) end
  lines[#lines + 1] = cost .. string.format("   (%ds)", math.ceil(d.cost.work / 10))
  if d.weapon and not d.research then
    lines[#lines + 1] = string.format("%s: %d damage, range %d%s", d.melee and "Melee" or "Ranged", d.weapon.damage, d.weapon.range,
      d.weapon.targets.air and ", hits air" or "")
  end
  if d.hp and d.hp > 1 and not d.research then lines[#lines + 1] = string.format("Health %d", d.hp) end
  if d.food and d.building then lines[#lines + 1] = string.format("Provides %d food", d.food) end
  lines[#lines + 1] = d.desc or ""
  local ok, why = C.canOrder(w, 1, b.key)
  if not ok and why then lines[#lines + 1] = "[" .. why .. "]" end
  if b.kind == "factory" and not d.research and not d.heroRecruit then lines[#lines + 1] = "Click = 1, Shift-click = 5, right-click removes (refunds)" end
  return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Orders bar

CU.ORDERS = {
  { "amove", "Attack", "A", "Attack-move: click a spot; units fight anything on the way." },
  { "stop", "Stop", "S", "Stop: cancel orders and hold position." },
  { "hold", "Hold", "D", "Hold ground: the selected units fire at anything in range but won't move (no chasing, no kiting). Any new order releases them." },
  { "guard", "Guard", "U", "Guard: click one of your units (a worker heading out, your hero) - the selected fighters follow it and fight anything that comes near it. Right-clicking a friendly unit does the same." },
  { "patrol", "Patrol", "P", "Patrol back and forth to a spot." },
  { "flee", "Flee", "F", "A selected hero flees to your hall (+50% speed) and heals there. Only heroes flee: units fight on, and lost ones are rebuilt." },
  { "army", "Army", "Ctrl+A", "Select every fighting unit, heroes included (not workers)." },
  { "builder", "Worker", "Tab", "Jump to the next idle worker. N trains one at your hall from anywhere (Shift+N: five); the WORKERS panel top left shows who is on which job." },
  { "arms", "To Arms", "J", "To Arms: the workers of the selected town hall (or the one nearest the middle of the screen) drop their jobs and run to the hall to trade their tools for weapons and armor - more than double damage and 40% less damage taken, against their usual work gear. Half take blades, half take slings (range 240, hit flyers, and keep their distance), so a hero can't simply outrun them all. Then they fight anything near that hall (gold ring: arming up, red: armed). Each worker answers its nearest hall, so with two halls each calls its own crew. Press again for Back to Work: they go back to the hall to disarm (grey), then to the job they left; they also stand down on their own once the hall has been quiet for 12 s." },
  { "cmd", "Hero", "C", "Several heroes selected: switch which one Q W E R control (the selection stays). Otherwise: jump to your next hero. Shift+C always jumps." },
  { "follow", "Follow", "L", "Camera follows the selection." },
  { "help", "Help", "F1", "All controls and tips." },
}

function CU.orderButtons(game)
  local w, h = lg.getDimensions()
  local UI = require("src.ui")
  local hero = require("src.craft_game").activeHero(game)
  local heroSel = hero and game.selected[hero]
  local mobile = #game:selectedMobile() > 0
  local n = #game:selectedList()
  local armsHall = require("src.craft_game").armsHall(game)
  local enabled = { amove = mobile, stop = mobile, hold = n > 0, guard = mobile, patrol = mobile, flee = heroSel, army = true, builder = true,
    cmd = true, follow = n > 0, help = true, arms = armsHall ~= nil }
  local list, gap, total = {}, 4, 0
  for _, o in ipairs(CU.ORDERS) do total = total + (o[1]:match("^skill") and 96 or 60) + gap end
  total = total - gap
  local x = math.floor(w / 2 - total / 2)
  local y = h - UI.PANEL_H - UI.ORDERS_H
  for _, o in ipairs(CU.ORDERS) do
    local slot = tonumber(o[1]:match("^skill(%d)"))
    local bw = slot and 96 or 60
    local b = { x = x, y = y + 3, w = bw, h = UI.ORDERS_H - 6, action = o[1], key = o[3], on = enabled[o[1]] }
    if slot then
      local sk = hero and hero.skills and hero.skills[slot]
      if sk then
        local def = ARENA.SKILLS[sk.key]
        b.label, b.tip, b.skill = def.name, def.desc .. (heroSel and "" or "  (select the hero to use Q W E R from the keyboard)"), sk
        b.cd = math.max(0, sk.readyAt - game.world.time)
        b.cdMax = def.cd * ((hero.mods and hero.mods.cdr) or 1)
        b.on = hero.alive
      else
        b.label = slot == 4 and "Ultimate" or "Skill " .. slot
        b.tip = slot == 4 and "Your hero unlocks the ultimate at level 6." or "Learn more skills at levels 2 and 4."
        b.on = false
      end
    else
      b.label, b.tip = o[2], o[4]
      if o[1] == "arms" and armsHall and armsHall.armsOn then
        b.label, b.armsOn = "To Work", true
        b.tip = "Back to Work: this hall's militia go back to the hall to hang up their weapons (losing the extra damage and armor), then to the jobs they left."
      end
    end
    list[#list + 1] = b
    x = x + bw + gap
  end
  return list, list[1].x - 6, y, total + 12
end

---------------------------------------------------------------------------
-- Sidebar: production buildings and heroes (workers are counted, not listed)

function CU.sidebarLists(game)
  local facs, heroes = {}, {}
  for _, e in ipairs(game.world.entities) do
    if e.alive and e.team == 1 and e.built >= 1 then
      if e.def.factory then facs[#facs + 1] = e
      elseif e.key == "commander" then heroes[#heroes + 1] = e end
    end
  end
  table.sort(facs, function(a, b) return a.id < b.id end)
  table.sort(heroes, function(a, b) return a.id < b.id end)
  return facs, heroes
end

---------------------------------------------------------------------------
-- Worker panel (top left, beside MAKE / HEROES): train one (N, Shift+N five), and how many
-- workers are on each job - click a job to pick up a mine crew's worth of them (the ones nearest
-- the middle of the screen), Shift+click for all of them

CU.JOBS = {
  { "gold", "Gold", { 1, 0.82, 0.25 } },
  { "wood", "Wood", { 0.6, 0.85, 0.45 } },
  { "build", "Build", { 0.55, 0.75, 1 } },
  { "arms", "Arms", { 1, 0.45, 0.35 } },
  { "idle", "Idle", { 1, 0.65, 0.2 } },
  { "move", "Walking", { 0.7, 0.75, 0.8 } },
}

function CU.jobOf(e)
  if e.militia then return "arms" end
  if e.inMine then return "gold" end
  local o = e.orders[1]
  if not o then return "idle" end
  if o.type == "harvest" then return o.kind == "wood" and "wood" or "gold" end
  if o.type == "build" or o.type == "assist" or o.type == "repair" or o.type == "repairzone" then return "build" end
  return "move"
end

function CU.workersByJob(w)
  local by = { gold = {}, wood = {}, build = {}, arms = {}, idle = {}, move = {} }
  local n = 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == 1 and e.def.worker and (e.built or 1) >= 1 then
      local j = CU.jobOf(e)
      by[j][#by[j] + 1] = e
      n = n + 1
    end
  end
  return by, n
end

function CU.drawWorkerPanel(game, x, y, tile)
  local w = game.world
  local by, n = CU.workersByJob(w)
  local r = C.raceOf(w, 1)
  local wk = r and r.worker
  local mx, my = love.mouse.getPosition()
  local pw = tile + 34
  local panel = { x = x, y = y, w = pw, rows = {} }
  lg.setFont(font(11))
  lg.setColor(0.6, 0.66, 0.74)
  lg.print("WORKERS", x + 2, y - 18)
  -- the train button: the worker's picture, how many there are, + N
  local bh = tile
  local hover = mx >= x and mx <= x + pw and my >= y and my <= y + bh
  lg.setColor(hover and 0.16 or 0.07, hover and 0.2 or 0.09, hover and 0.26 or 0.12, 0.9)
  lg.rectangle("fill", x, y, pw, bh, 5)
  lg.setColor(0.3, 0.38, 0.46)
  lg.setLineWidth(1)
  lg.rectangle("line", x + 0.5, y + 0.5, pw - 1, bh - 1, 5)
  if wk then require("src.ui").drawIcon(wk, x + 22, y + 24, 30, 1) end
  lg.setFont(font(15))
  lg.setColor(1, 1, 1)
  lg.print(tostring(n), x + 42, y + 6)
  -- (in training at your halls)
  local q = 0
  for _, e in ipairs(w.entities) do
    if e.alive and e.team == 1 and e.def.hall then
      for _, k in ipairs(e.queue or {}) do if D.units[k] and D.units[k].worker then q = q + 1 end end
    end
  end
  lg.setFont(font(10))
  if q > 0 then
    lg.setColor(0.3, 1, 0.4)
    lg.print("+" .. q, x + 46 + font(15):getWidth(tostring(n)), y + 10)
  end
  lg.setColor(0.6, 0.66, 0.74)
  lg.print("train: N", x + 42, y + 36)
  panel.train = { x = x, y = y, w = pw, h = bh }
  -- the jobs
  local ry = y + bh + 4
  local rh = 17
  for _, j in ipairs(CU.JOBS) do
    local list = by[j[1]]
    if #list > 0 or (j[1] ~= "arms" and j[1] ~= "move") then
      local hv = mx >= x and mx <= x + pw and my >= ry and my <= ry + rh
      lg.setColor(hv and 0.16 or 0.07, hv and 0.2 or 0.09, hv and 0.26 or 0.12, 0.88)
      lg.rectangle("fill", x, ry, pw, rh, 4)
      lg.setFont(font(11))
      local c = j[3]
      lg.setColor(c[1], c[2], c[3], #list > 0 and 1 or 0.45)
      lg.print(j[2], x + 6, ry + 2)
      lg.setColor(1, 1, 1, #list > 0 and 1 or 0.45)
      local t = tostring(#list)
      lg.print(t, x + pw - 8 - font(11):getWidth(t), ry + 2)
      panel.rows[#panel.rows + 1] = { job = j[1], name = j[2], x = x, y = ry, w = pw, h = rh }
      ry = ry + rh + 2
    end
  end
  panel.h = ry - y
  game.workerPanel = panel
end

-- N / the panel's train button: one worker (Shift: five) at your least-busy hall
function CU.trainWorkers(game, count)
  local CG = require("src.craft_game")
  for _ = 1, count or 1 do CG.trainWorker(game, true) end
end

function CU.selectJob(game, job, all)
  local w = game.world
  local by = CU.workersByJob(w)
  local list = {}
  for _, e in ipairs(by[job] or {}) do if not e.inMine then list[#list + 1] = e end end
  if #list == 0 then game:notice("No workers on " .. job, 1); return end
  if not all and #list > C.MINE_CAP then
    -- a mine crew's worth: the ones nearest the middle of the screen
    local sw, sh = love.graphics.getDimensions()
    local cx, cy = game:screenToWorld(sw / 2, sh / 2)
    table.sort(list, function(a, b) return U.dist(a.x, a.y, cx, cy) < U.dist(b.x, b.y, cx, cy) end)
    for i = #list, C.MINE_CAP + 1, -1 do list[i] = nil end
  end
  game:select(list)
  game:notice(string.format("%d %s worker%s selected - right-click a mine or a tree%s", #list, job, #list == 1 and "" or "s",
    all and "" or " (Shift+click: all of them)"), 1.6)
end

function CU.workerPanelClick(game, x, y, b)
  local p = game.workerPanel
  if not p or x < p.x or x > p.x + p.w or y < p.y or y > p.y + p.h then return false end
  if b ~= 1 then return true end
  local shift = love.keyboard.isDown("lshift", "rshift")
  local t = p.train
  if y >= t.y and y <= t.y + t.h then CU.trainWorkers(game, shift and 5 or 1); return true end
  for _, r in ipairs(p.rows) do
    if y >= r.y and y <= r.y + r.h then CU.selectJob(game, r.job, shift); return true end
  end
  return true
end

---------------------------------------------------------------------------
-- Help

CU.HELP = [[
COMMANDER CRAFT - CONTROLS                         (a Warcraft-style mode)

Goal: destroy every enemy building. Lose all of yours and you're out (no hall left = your base is revealed).

Economy
  Workers (Peasants / Peons): right-click a GOLD MINE to mine (one worker inside at a time, 5 per mine at most),
  right-click a TREE to chop wood. They carry it to your hall (wood also to a Lumber Mill / War Mill).
  New workers start gathering by themselves. Tab = next idle worker, N = train a worker from anywhere (Shift+N: five).
  The WORKERS panel (top left) counts workers on each job: click a job to pick up five of them, Shift+click for all.
  J = To Arms: the hall's workers run to it to arm up (more than double damage, 40% less damage taken; half get slings), then fight near it;
  J again sends them back to the hall to disarm, then to work. Each worker answers its nearest hall. Mines run dry: the middle mine is the big one,
  guarded by creeps - kill them for gold and hero experience.
  Everything is paid in full when you order it (right-click a queued unit to cancel and get it back).
  FOOD: every unit uses food; Farms / Burrows and halls provide it (max 80).
  UPKEEP: above 40 food your gold income drops 30%, above 60 food it drops 60%. Big armies cost you.

Building and tiers
  Select a worker, then Q W E R T Y U I O P (or click) to place a building.
  Halls upgrade: Town Hall -> Keep -> Castle (Vanguard), Great Hall -> Stronghold -> Fortress (Warband).
  Higher tiers unlock units, buildings, research and your 2nd (tier 2) and 3rd (tier 3) hero.
  Units never level up: every improvement is bought - weapons and armor at the Blacksmith / War Mill,
  and each production building researches upgrades for the units it trains.

Heroes
  You start with one hero (your class), with one skill. Every level: +6% health, +5% damage and a card
  (Z / X): skills at 2 and 4, the ultimate at 6, upgrades otherwise. Experience comes from enemy units
  and creeps dying near your heroes (shared between them).
  Select a hero: Q W E R cast his skills at the mouse.  F = flee to your hall (+50% speed).
  Several heroes selected: C switches which one Q W E R control, without changing the selection (Shift+C jumps).
  The hero bar (top right) shows every hero's health and cooldowns: click a skill to cast it, a portrait to make
  that hero active (double-click to jump there).
  Heroes heal fast next to your halls. Fallen heroes rise at your altar (or hall) after a short wait, for 80 + 30 x level gold.

Melee units (swords, axes, cavalry) must reach their target; ranged units and towers hit from afar and can
shoot flyers. Siege (Mortars, Demolishers) wrecks buildings. Casters heal, slow or bloodlust on their own.

  Right-click = move / attack / gather.  A = attack-move,  hold G + click = group move,  S = stop,  D = hold ground,  Ctrl+A = army
  Ctrl+1..9 groups, 1..9 recall.  Space = last attack.  Esc = menu,  F3 = pause,  + / - = game speed
]]

---------------------------------------------------------------------------
-- Hero bar (top right): every hero at a glance - health, level, unspent cards and each skill's
-- cooldown as a clock sweep. Click a portrait to make that hero the one Q W E R drive (double-click
-- jumps there); click a skill to cast it (aimed skills then take a click on the map).

local function box(x, y, w, h, a)
  lg.setColor(0.07, 0.09, 0.12, a or 0.9)
  lg.rectangle("fill", x, y, w, h, 6)
  lg.setColor(0.25, 0.32, 0.4, 0.8)
  lg.setLineWidth(1)
  lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 6)
end

-- a skill name squeezed into a small tile: the word that says most ("Lightning Sentry" -> "Sentry")
local function shortName(name)
  local words = {}
  for wd in name:gmatch("%S+") do words[#words + 1] = wd end
  local pick = words[#words] or name
  -- ("Jaguar Stance" is Jaguar, not Stance)
  if #words >= 2 and (#words[#words] <= 3 or words[#words] == "Stance") then pick = words[1] end
  if #pick > 7 then pick = pick:sub(1, 6) .. "." end
  return pick
end

-- a hero's four skills as tiles across `width`, each with its cooldown as a clock sweep; returns
-- their rects for clicking, and calls onHover(def, slot, x, y) for the one under the mouse.
-- unlocks: what an empty slot shows (the Arena: the level that skill comes at)
function CU.skillTiles(h, now, tx, sy, width, onHover, unlocks)
  local mx, my = love.mouse.getPosition()
  local rects = {}
  local gap = 4
  local tw = math.floor((width - gap * 3) / 4)
  for slot = 1, 4 do
    local sx, th = tx + (slot - 1) * (tw + gap), 26
    local sk = h.skills and h.skills[slot]
    local def = sk and ARENA.SKILLS[sk.key]
    local hov = mx >= sx and mx <= sx + tw and my >= sy and my <= sy + th
    local ready = def and h.alive and now >= sk.readyAt
    if def then
      if slot == 4 then lg.setColor(ready and 0.42 or 0.22, ready and 0.3 or 0.17, ready and 0.08 or 0.06)
      else lg.setColor(ready and 0.13 or 0.1, ready and 0.3 or 0.15, ready and 0.42 or 0.2) end
    else
      lg.setColor(0.1, 0.11, 0.13)
    end
    lg.rectangle("fill", sx, sy, tw, th, 4)
    if def and not ready and h.alive then
      -- clock sweep: the dark part shrinks as the skill comes back
      local cdMax = def.cd * ((h.mods and h.mods.cdr) or 1)
      local left = math.max(0, sk.readyAt - now)
      local f = math.min(1, left / math.max(0.1, cdMax))
      lg.setScissor(sx, sy, tw, th)
      lg.setColor(0, 0, 0, 0.55)
      lg.arc("fill", sx + tw / 2, sy + th / 2, tw, -math.pi / 2, -math.pi / 2 + f * math.pi * 2)
      lg.setScissor()
    elseif ready then
      -- just came back: a short glow
      local since = now - sk.readyAt
      if since < 0.6 then
        lg.setColor(1, 1, 1, 0.5 * (1 - since / 0.6))
        lg.rectangle("fill", sx, sy, tw, th, 4)
      end
    end
    lg.setColor(hov and 1 or 0.4, hov and 1 or 0.48, hov and 1 or 0.58, def and 0.9 or 0.4)
    lg.setLineWidth(1)
    lg.rectangle("line", sx + 0.5, sy + 0.5, tw - 1, th - 1, 4)
    -- the stance he's in now
    local inStance = def and h.stance and (sk.key == h.stance or (sk.key == "eaglestance" and h.stance == "eagle") or h.stance == "avatar" and def.tags[1] == "stance")
    if inStance then
      lg.setColor(1, 0.85, 0.35, 0.95)
      lg.setLineWidth(2)
      lg.rectangle("line", sx + 1, sy + 1, tw - 2, th - 2, 4)
      lg.setLineWidth(1)
    end
    lg.setFont(font(10))
    if def then
      local name = shortName(def.name)
      lg.setColor(1, 1, 1, ready and 1 or 0.65)
      lg.print(name, sx + tw / 2 - font(10):getWidth(name) / 2, sy + 2)
      local sub = ready and ARENA.KEYS[slot]:upper() or string.format("%d", math.ceil(sk.readyAt - now))
      if not h.alive then sub = "-" end
      lg.setColor(ready and 0.75 or 1, ready and 0.85 or 0.8, ready and 1 or 0.45)
      lg.print(sub, sx + tw / 2 - font(10):getWidth(sub) / 2, sy + 13)
    else
      lg.setColor(0.4, 0.42, 0.46)
      local t = unlocks and unlocks[slot] or (slot == 4 and "L6" or "-")
      lg.print(t, sx + tw / 2 - font(10):getWidth(t) / 2, sy + 7)
    end
    rects[slot] = { x = sx, y = sy, w = tw, h = th, def = def }
    if hov and def then onHover(def, slot, sx, sy + th + 4) end
  end
  return rects
end

CU.HERO_ROW = 64

function CU.drawHeroBar(game)
  local w = game.world
  local UI = require("src.ui")
  local heroes = C.heroesOf(w, 1, true)
  game.heroBar = nil
  if #heroes == 0 then return end
  local active = require("src.craft_game").activeHero(game)
  local sw = lg.getWidth()
  local bw, rh = UI.SCORE_W, CU.HERO_ROW
  local x, y = sw - bw - 10, (w.score and game.scoreBottom or UI.TOP_H) + 6
  local bh = #heroes * rh + 4
  box(x, y, bw, bh, 0.88)
  local bar = { x = x, y = y, w = bw, h = bh, rows = {} }
  local mx, my = love.mouse.getPosition()
  local now = w.time
  for i, h in ipairs(heroes) do
    local ry = y + 2 + (i - 1) * rh
    local row = { hero = h, x = x, y = ry, w = bw, h = rh, skills = {} }
    local isActive = h == active and #heroes > 1
    if isActive then
      lg.setColor(1, 0.82, 0.3, 0.13)
      lg.rectangle("fill", x + 3, ry + 1, bw - 6, rh - 2, 5)
      lg.setColor(1, 0.82, 0.3, 0.9)
      lg.setLineWidth(2)
      lg.rectangle("line", x + 3, ry + 1, bw - 6, rh - 2, 5)
    end
    local hit = h.alive and now - (h.lastHit or -99) < 1.2
    if hit then
      lg.setColor(1, 0.2, 0.15, 0.18 + 0.18 * math.sin(love.timer.getTime() * 14))
      lg.rectangle("fill", x + 3, ry + 1, bw - 6, rh - 2, 5)
    end
    -- portrait
    local cls = ARENA.byClass[h.class]
    require("src.ui").drawIcon("cls_" .. h.class, x + 26, ry + 24, 34, h.alive and 1 or 0)
    row.portrait = { x = x + 6, y = ry + 4, w = 40, h = 40 }
    lg.setFont(font(10))
    lg.setColor(1, 0.9, 0.55)
    local lv = "L" .. (h.clevel or 0)
    lg.print(lv, x + 26 - font(10):getWidth(lv) / 2, ry + 44)
    -- name, status, health, experience
    local tx = x + 52
    lg.setFont(font(12))
    lg.setColor(h.alive and 1 or 0.6, h.alive and 1 or 0.6, h.alive and 1 or 0.6)
    lg.print(cls and cls.name or h.class, tx, ry + 3)
    -- Auto is casting this one's skills (it isn't the hero Q W E R controls)
    if h.alive and require("src.automation").heroIsAuto(game, h) then
      local nw = font(12):getWidth(cls and cls.name or h.class)
      lg.setFont(font(10))
      lg.setColor(0.25, 0.75, 0.95, 0.25)
      lg.rectangle("fill", tx + nw + 6, ry + 4, font(10):getWidth("AUTO") + 8, 13, 3)
      lg.setColor(0.55, 0.88, 1)
      lg.print("AUTO", tx + nw + 10, ry + 4)
    end
    local status, sc
    if not h.alive then status, sc = h.respawnAt and (h.respawnAt > now and string.format("rises in %ds", math.ceil(h.respawnAt - now)) or string.format("needs %d gold", C.reviveCost(h))) or "fallen", { 1, 0.45, 0.4 }
    elseif h.offers and #h.offers > 0 then status, sc = "CARD! Z / X", { 1, 0.85, 0.35 }
    elseif w:isFleeing(h) then status, sc = "fleeing", { 1, 0.75, 0.3 }
    elseif hit then status, sc = "under attack", { 1, 0.45, 0.4 }
    elseif h.stance then status, sc = h.stance:upper(), { 0.95, 0.8, 0.45 } end
    if status then
      lg.setFont(font(10))
      lg.setColor(sc)
      lg.print(status, x + bw - 10 - font(10):getWidth(status), ry + 5)
    end
    local hbw = bw - 62
    local frac = h.alive and h.hp / h.maxhp or 0
    lg.setColor(0.12, 0.14, 0.18)
    lg.rectangle("fill", tx, ry + 20, hbw, 7, 2)
    lg.setColor(0.2 + (1 - frac) * 0.8, 0.3 + frac * 0.6, 0.15)
    lg.rectangle("fill", tx, ry + 20, hbw * frac, 7, 2)
    local xf = R.cmdXP(h)
    lg.setColor(0.65, 0.55, 1, 0.9)
    lg.rectangle("fill", tx, ry + 28, hbw * (xf or 0), 2)
    row.skills = CU.skillTiles(h, now, tx, ry + 33, hbw, function(def, slot, sx, by) game.heroBarTip = { def = def, slot = slot, x = sx, y = by } end)
    bar.rows[#bar.rows + 1] = row
  end
  game.heroBar = bar
  game.cardBottom = y + bh
  -- the hovered skill's description, under the bar
  local tip = game.heroBarTip
  game.heroBarTip = nil
  if tip and mx >= x and mx <= x + bw and my >= y and my <= y + bh then
    local text = tip.def.name .. (tip.def.ult and "  (ultimate)" or "") .. "\n" .. tip.def.desc ..
      string.format("\nCooldown %ds.  Click to cast%s.", tip.def.cd, tip.def.aim == "point" and ", then click the map" or "")
    local ww = 260
    local _, lines = font(12):getWrap(text, ww)
    local th = #lines * font(12):getHeight() + 12
    local bx = math.min(x, sw - ww - 22)
    local by = y + bh + 4
    box(bx, by, ww + 12, th, 0.97)
    lg.setFont(font(12))
    lg.setColor(0.9, 0.93, 0.97)
    lg.printf(text, bx + 6, by + 6, ww)
  end
end

function CU.heroBarClick(game, x, y)
  local bar = game.heroBar
  if not bar or x < bar.x or x > bar.x + bar.w or y < bar.y or y > bar.y + bar.h then return false end
  local w = game.world
  for _, row in ipairs(bar.rows) do
    local h = row.hero
    for slot, r in pairs(row.skills) do
      if r.def and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
        if not h.alive then return true end
        game.activeHero = h
        if r.def.aim == "point" then
          game.mode, game.skillSlot, game.skillHero = "skill", slot, h
        else
          local ok, why = ARENA.useSkill(w, h, slot, h.x, h.y)
          if not ok and why then game:notice(why, 1.2) end
        end
        return true
      end
    end
    if y >= row.y and y <= row.y + row.h then
      game.activeHero = h
      local now = love.timer.getTime()
      if game.heroBarLast and game.heroBarLast.h == h and now - game.heroBarLast.t < 0.35 and h.alive then
        game:centerOn(h.x, h.y)
      end
      game.heroBarLast = { h = h, t = now }
      return true
    end
  end
  return true
end

return CU

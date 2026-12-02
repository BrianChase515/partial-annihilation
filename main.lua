-- Partial Annihilation: a small land/sea/air RTS.

-- Standalone builds (Windows .exe, Linux AppImage / Steam Deck) update by downloading the new
-- game into their save folder (src/online.lua), into whichever of two slots isn't in use (Windows
-- keeps the running one locked). If a slot is newer than the built-in game, run the newest: mount
-- it ahead of the built-in files and hand over to its own main.lua. Older slots are deleted (say,
-- after a newer build was installed by hand).
if not PA_UPDATE_BOOT and love.filesystem.isFused() and love.system.getOS() ~= "Web" then
  PA_UPDATE_BOOT = true
  local function ver()
    local s = love.filesystem.read("src/defs.lua")
    local v = s and s:match('D%.VERSION = "([^"]+)"')
    local n = 0
    if v then for part in v:gmatch("%d+") do n = n * 1000 + tonumber(part) end end
    return n, v
  end
  local mine = ver()
  local best, bestN, bestV = nil, mine, nil
  local slots = { "game-update.love", "game-update-b.love" }
  for _, f in ipairs(slots) do
    if love.filesystem.getInfo(f, "file") and love.filesystem.mount(f, "/", false) then
      local n, v = ver()
      love.filesystem.unmount(f)
      if n > bestN then best, bestN, bestV = f, n, v end
    end
  end
  for _, f in ipairs(slots) do
    if f ~= best and love.filesystem.getInfo(f, "file") then love.filesystem.remove(f) end
  end
  if best and love.filesystem.mount(best, "/", false) then
    PA_RUNNING_UPDATE, PA_UPDATE_SLOT = bestV, best
    local chunk = love.filesystem.load("main.lua")
    if chunk then return chunk() end
    love.filesystem.unmount(best)
  end
end

local Menu = require("src.menu")
local Game = require("src.game")

local state, menu, game
PAD = require("src.pad")
PAD.install({ state = function() return state end, game = function() return game end })
local lastOpts
local autotest = nil
smoke = nil

local function startGame(opts)
  -- v2 is the computer opponent in Annihilation and Commander of Heroes (the Arena and Craft
  -- have their own AIs). Test runs pick their AI themselves
  if not opts.autotest then
    if opts.coh then opts.aiV2 = true
    elseif (opts.mode == nil or opts.mode == "rts") and not (opts.mods and opts.mods.squads) then opts.aiV2 = true end
  end
  lastOpts = opts
  opts.seed = opts.seed or os.time()
  game = Game.new(opts)
  state = "game"
end

local function parseMods(args)
  for i, a in ipairs(args or {}) do
    if a == "--mods" and args[i + 1] then
      local m = {}
      for k in args[i + 1]:gmatch("[^,]+") do m[k] = true end
      return m
    end
  end
end

-- Fit the window to the display: small screens (Steam Deck 1280x800, laptops) go
-- borderless fullscreen; --window WxH forces a windowed size (for testing).
local function fitWindow(args)
  local forced
  for i, a in ipairs(args or {}) do
    if a == "--window" and args[i + 1] then
      local w, h = args[i + 1]:match("(%d+)x(%d+)")
      forced = { tonumber(w), tonumber(h) }
    end
  end
  local flags = { resizable = true, minwidth = 960, minheight = 600, vsync = 1, msaa = 4, highdpi = true }
  if forced then
    love.window.setMode(forced[1], forced[2], flags)
    return
  end
  local dw, dh = love.window.getDesktopDimensions()
  if love.system.getOS() == "Web" then
    -- browser: never lay out smaller than the Steam Deck layout; the page scales the canvas to fit
    if dw and dh then love.window.setMode(math.max(1280, dw), math.max(800, dh), { resizable = false, vsync = 1, msaa = 4 }) end
    return
  end
  if dw and (dw < 1650 or dh < 1010) then
    flags.fullscreen, flags.fullscreentype = true, "desktop"
    love.window.setMode(dw, dh, flags)
  end
end

-- Text lands on whole pixels: centred labels often fall between pixels, and with smooth
-- filtering that draws them blurry (worst on small fonts and on a Retina or Deck screen)
do
  local lg = love.graphics
  local print0, printf0 = lg.print, lg.printf
  local floor = math.floor
  lg.print = function(t, x, y, ...)
    if type(x) == "number" then x = floor(x + 0.5) end
    if type(y) == "number" then y = floor(y + 0.5) end
    return print0(t, x, y, ...)
  end
  lg.printf = function(t, x, y, ...)
    if type(x) == "number" then x = floor(x + 0.5) end
    if type(y) == "number" then y = floor(y + 0.5) end
    return printf0(t, x, y, ...)
  end
end

-- Test and tool runs (any --flag on the command line except --window): an error prints its
-- traceback and quits, instead of LOVE's error screen sitting there waiting for a click - a
-- crashed test then ends and says why, rather than leaving a frozen window up
local function isToolRun(args)
  for _, a in ipairs(args or {}) do
    if type(a) == "string" and a:match("^%-%-%a") and a ~= "--window" and a ~= "--fused" then return true end
  end
  return false
end
if isToolRun(arg) then
  -- (runs that work on the title menu itself may stay there)
  TOOL_RUN = { t0 = 0, menuOk = false }
  for _, a in ipairs(arg or {}) do
    if a == "--uishot" or a == "--menushot" or a == "--smoketest" or a == "--updtest" then TOOL_RUN.menuOk = true end
  end
  function love.errorhandler(msg)
    print("ERROR\t" .. tostring(msg) .. "\n" .. debug.traceback("", 2))
    io.stdout:flush()
    return nil -- (no error screen: LOVE quits)
  end
end

function love.load(args)
  if TOOL_RUN then
    TOOL_RUN.t0 = love.timer.getTime()
    TOOL_RUN.loads = (TOOL_RUN.loads or 0) + 1
    TOOL_RUN.loadArgs = table.concat(args or {}, " ")
  end
  fitWindow(args)
  -- the player's settings (window size, camera speeds, volumes); tests run with the defaults
  local SET = require("src.settings")
  require("src.automation").load()
  local testing = false
  for _, a in ipairs(args or {}) do if a:sub(1, 2) == "--" then testing = true end end
  if not testing then
    SET.load()
    SET.applyWindow()
  end
  SET.applySound()
  SET.onWindow = function() if game then game:clampCam() end end
  SET.onEdge = function(on) if game then game.edgePan = on end end
  love.graphics.setDefaultFilter("linear", "linear")
  love.keyboard.setKeyRepeat(false)
  require("src.sfx").init()
  if TOOL_RUN then TOOL_RUN.stage = "ghost" end
  require("src.ghost").install() -- Mirror and Nemesis, if this version has unlocked them
  if TOOL_RUN then TOOL_RUN.stage = "parse" end
  for i, a in ipairs(args or {}) do
    if TOOL_RUN then TOOL_RUN.seen = (TOOL_RUN.seen or "") .. "[" .. tostring(a) .. "]" end
    if a == "--autotest" then
      autotest = { minutes = tonumber(args[i + 1]) or 15, seed = tonumber(args[i + 2]) or 12345, size = tonumber(args[i + 3]) or 96,
        level1 = tonumber(args[i + 4]) or 5, profile1 = args[i + 5] or "Balanced",
        level2 = tonumber(args[i + 6]) or 5, profile2 = args[i + 7] or "Balanced" }
    end
  end
  for i, a in ipairs(args or {}) do
    if a == "--autotest4" then
      autotest = { minutes = tonumber(args[i + 1]) or 20, seed = tonumber(args[i + 2]) or 5, size = tonumber(args[i + 3]) or 128 }
      local mode = args[i + 4] or "ffa"
      local profs = { "Balanced", "Aggressive", "Turtle", "Raider" }
      local players = {}
      for p = 1, 4 do
        players[p] = { ally = mode == "2v2" and ((p == 1 or p == 3) and 1 or 2) or p, level = 5, profile = profs[p] }
      end
      if mode == "3" then players[4] = nil end
      startGame({ size = autotest.size, water = 0.30, seed = autotest.seed, autotest = true, players = players,
        level1 = 5, profile1 = profs[1], mods = parseMods(args) })
      return
    end
  end
  for i, a in ipairs(args or {}) do
    -- Commander Wars: every Commander steered by the twin-stick bot, every side by AI v2
    -- love . --twintest <minutes> <seed> <size> <2|4|2v2> <level>
    if a == "--twintest" then
      autotest = { minutes = tonumber(args[i + 1]) or 15, seed = tonumber(args[i + 2]) or 5, size = tonumber(args[i + 3]) or 96 }
      local fmt = args[i + 4] or "2"
      local lvl = tonumber(args[i + 5]) or 5
      local players = {}
      local n = (fmt == "2") and 2 or 4
      for p = 1, n do players[p] = { ally = fmt == "2v2" and ((p == 1 or p == 3) and 1 or 2) or p, level = lvl } end
      startGame({ size = autotest.size, water = 0.30, seed = autotest.seed, autotest = true, players = players,
        level1 = lvl, aiV2 = true, twin = true, twinLevel = lvl })
      return
    end
  end
  for i, a in ipairs(args or {}) do
    -- love . --crafttest <minutes> <seed> <levelA/levelB> [raceA,raceB] [classA,classB]
    if a == "--crafttest" then
      autotest = { minutes = tonumber(args[i + 1]) or 20, seed = tonumber(args[i + 2]) or 5, size = 88, craft = true }
      local la, lb = (args[i + 3] or "5/5"):match("^(%w+)/(%w+)$")
      local races, classes = {}, {}
      for k in (args[i + 4] or ""):gmatch("[^,]+") do races[#races + 1] = k end
      for k in (args[i + 5] or ""):gmatch("[^,]+") do classes[#classes + 1] = k end
      local players = {
        { ally = 1, level = tonumber(la) or tonumber(la:match("^(%d+)L$") or "") or 5, race = races[1], class = classes[1], bench = la == "B", legacy = la:match("L$") ~= nil },
        { ally = 2, level = tonumber(lb) or tonumber(lb:match("^(%d+)L$") or "") or 5, race = races[2], class = classes[2], bench = lb == "B", legacy = lb:match("L$") ~= nil },
      }
      local tmpl
      for k, x in ipairs(args) do if x == "--template" then tmpl = args[k + 1] end end
      if tmpl == "cross" then
        -- 2v2: teammates share a race
        local r1 = races[1] or "vanguard"
        local r2 = races[2] or "warband"
        players[1].race, players[2].race = r1, r2
        players[3] = { ally = 1, level = players[1].level, race = r1, bench = players[1].bench, legacy = players[1].legacy }
        players[4] = { ally = 2, level = players[2].level, race = r2, bench = players[2].bench, legacy = players[2].legacy }
      end
      startGame({ size = 88, seed = autotest.seed, autotest = true, players = players, mode = "craft", template = tmpl })
      return
    end
  end
  for i, a in ipairs(args or {}) do
    -- love . --arenatest <minutes> <seed> <size> <1v1|2v2|1v2> <level> [class1,class2,...]
    if a == "--arenatest" then
      autotest = { minutes = tonumber(args[i + 1]) or 20, seed = tonumber(args[i + 2]) or 5, size = tonumber(args[i + 3]) or 80, arena = true }
      local fmt = args[i + 4] or "1v1"
      local lvlA, lvlB = (args[i + 5] or ""):match("^(%d+)/(%d+)$")
      local lvl = tonumber(args[i + 5]) or 5
      local classes = {}
      for k in (args[i + 6] or ""):gmatch("[^,]+") do classes[#classes + 1] = k end
      local players = {}
      local nffa = tonumber(fmt:match("^ffa(%d)"))
      if nffa then
        for p = 1, nffa do players[#players + 1] = { ally = p, level = lvl } end
      else
        local a1, a2 = fmt:match("(%d)v(%d)")
        a1, a2 = tonumber(a1) or 1, tonumber(a2) or 1
        for p = 1, a1 do players[#players + 1] = { ally = 1, level = tonumber(lvlA) or lvl } end
        for p = 1, a2 do players[#players + 1] = { ally = 2, level = tonumber(lvlB) or lvl } end
      end
      for p, pl in ipairs(players) do pl.class = classes[p] end
      local tmpl
      for k, x in ipairs(args) do if x == "--template" then tmpl = args[k + 1] end end
      startGame({ size = autotest.size, seed = autotest.seed, autotest = true, players = players, mode = "arena", template = tmpl })
      return
    end
  end
  if autotest then
    startGame({ size = autotest.size, water = 0.30, seed = autotest.seed, autotest = true, mods = parseMods(args),
      level = autotest.level2, profile = autotest.profile2, level1 = autotest.level1, profile1 = autotest.profile1 })
    return
  end
  for i, a in ipairs(args or {}) do
    if a == "--trailer" then
      smoke = require("tools.trailer")
      menu = Menu.new()
      state = "menu"
      smoke.start(function(opts) startGame(opts) return game end, args[i + 1] or "rts")
      return
    end
    if a == "--maptest" then
      if os.getenv("PA_SEEDS") then require("tools.maptest").detail() else require("tools.maptest").run(args[i + 1], args[i + 2]) end
      io.stdout:flush()
      os.exit(0)
    end
    if a == "--battlesim" then
      smoke = require("tools.battlesim")
      menu = Menu.new()
      state = "menu"
      local rest = {}
      for k = i + 1, #args do rest[#rest + 1] = args[k] end
      smoke.start(function(opts) startGame(opts) return game end, rest)
      return
    end
    if a == "--tourney" then
      smoke = require("tools.tourney")
      menu = Menu.new()
      state = "menu"
      local rest = {}
      for k = i + 1, #args do rest[#rest + 1] = args[k] end
      smoke.start(function(opts) startGame(opts) return game end, rest)
      return
    end
    if a == "--updtest" then
      -- the in-game updater, end to end: download the newest build over the .love we run from
      UPDTEST = { t = 0 }
      menu = Menu.new()
      state = "menu"
      return
    end
    if a == "--uishot" then
      smoke = require("tools.uishot")
      menu = Menu.new()
      PA_MENU = menu -- the screenshot tool can photograph the title screen
      state = "menu"
      smoke.start(function(opts) startGame(opts) return game end, args[i + 1] or "rts", tonumber(args[i + 2]) or 300)
      return
    end
    if a == "--twinsmoke" then
      smoke = require("tools.twinsmoke")
      menu = Menu.new()
      state = "menu"
      smoke.start(function(opts) startGame(opts) return game end, tonumber(args[i + 1]) or 12)
      return
    end
    if a == "--showcase" then
      smoke = require("showcase")
      menu = Menu.new()
      state = "menu"
      smoke.start(function(opts) startGame(opts) return game end)
      return
    end
    if a == "--smoketest" then
      smoke = require("smoketest")
      menu = Menu.new()
      state = "menu"
      smoke.start(function(opts) startGame(opts) return game end)
      return
    end
  end
  menu = Menu.new()
  state = "menu"
  for i, a in ipairs(args or {}) do
    if a == "--menushot" then
      menu.mode = args[i + 1] or "rts"
      if os.getenv("PA_HELP") then menu.showHelp = true end
      if tonumber(args[i + 2] or "") then menu.arena.format = tonumber(args[i + 2]); menu.arena.template = tonumber(args[i + 3] or "") or menu.arena.template end
      menu.noOnline = true
      menuShot = 0
    end
  end
end

-- Headless-ish accelerated simulation for testing: AI vs AI
local function runAutotest()
  local world = game.world
  local dt = 1 / 30
  world.debugDeaths = true
  local t0 = love.timer.getTime()
  local nextReport = 60
  local maxSec = autotest.minutes * 60
  for i, a in ipairs(arg or {}) do if a == "--shotat" then maxSec = tonumber(arg[i + 1]) end end
  -- (watchdog: a run that takes far longer than it should on the wall clock stops and says where it
  -- got to, rather than leaving a frozen window behind; PA_WALL sets the limit in seconds. The
  -- window's events are pumped now and then so the OS doesn't mark it as not responding)
  local wall = tonumber(os.getenv("PA_WALL") or 240)
  local nextPump = t0 + 1
  while world.time < maxSec and not world.over do
    local now = love.timer.getTime()
    if now >= nextPump then
      nextPump = now + 1
      love.event.pump()
      if now - t0 > wall then
        print(string.format("WATCHDOG\tstopped after %ds of wall time at game time %d:%02d (of %d:00) - too slow or stuck", now - t0,
          math.floor(world.time / 60), math.floor(world.time % 60), autotest.minutes))
        io.stdout:flush()
        break
      end
    end
    world:update(dt)
    for _, ai in ipairs(game.ais) do ai:update(dt) end
    if world.craft and world.time >= nextReport then
      nextReport = nextReport + 60
      for t = 1, world.np do
        local tm = world.teams[t]
        local kinds, workers, gold, wood = {}, 0, 0, 0
        for _, e in ipairs(world.entities) do
          if e.alive and e.team == t then
            kinds[e.key] = (kinds[e.key] or 0) + 1
            local o = e.orders and e.orders[1]
            if e.def.worker then workers = workers + 1 end
            if o and o.type == "harvest" then if o.kind == "gold" then gold = gold + 1 else wood = wood + 1 end end
          end
        end
        local ks = {}
        for k, n in pairs(kinds) do ks[#ks + 1] = k .. "=" .. n end
        table.sort(ks)
        local heroes = {}
        for _, h in ipairs(require("src.craft").heroesOf(world, t, true)) do
          heroes[#heroes + 1] = string.format("%s L%d%s", h.class, h.clevel or 0, h.alive and "" or " DEAD")
        end
        print(string.format("[%4ds] T%d %s tier%d gold %d (+%d/min) wood %d (+%d/min) food %d/%d workers %d (g%d w%d) | heroes %s | %s",
          world.time, t, tm.race, tm.tier, tm.gold, tm.goldRate or 0, tm.wood, tm.woodRate or 0, tm.foodUsed or 0, tm.foodCap or 0,
          workers, gold, wood, table.concat(heroes, ", "), table.concat(ks, " ")))
        -- (PA_FINISHDBG: what the AI is doing when the other side is down to its last buildings)
        local ai = game.ais[t]
        if os.getenv("PA_FINISHDBG") and ai and ai.armyUnits then
          local bl = {}
          for _, e in ipairs(world.entities) do
            if e.alive and e.def.building and e.team and e.team > 0 and world:hostile(e.team, t) then bl[#bl + 1] = string.format("%s@%d,%d", e.key, e.x, e.y) end
          end
          if #bl <= 8 then
            local cx, cy, n = 0, 0, 0
            for _, u in ipairs(ai:armyUnits()) do cx, cy, n = cx + u.x, cy + u.y, n + 1 end
            local tgt = n > 0 and ai:attackTarget(cx / n, cy / n)
            local ords = {}
            for _, u in ipairs(ai:armyUnits()) do local o = u.orders[1]; ords[#ords + 1] = o and (o.type .. (o.x and string.format("@%d,%d", o.x, o.y) or "")) or "idle" end
            print(string.format("        FINISHDBG T%d mode %s posture %s army %d at %d,%d target %s | left: %s | orders: %s", t, tostring(ai.mode), tostring(ai.posture), n,
              n > 0 and cx / n or 0, n > 0 and cy / n or 0, tgt and (tgt.key .. string.format("@%d,%d", tgt.x, tgt.y)) or "none", table.concat(bl, " "), table.concat(ords, ", ")))
          end
        end
      end
      io.stdout:flush()
    elseif world.arena and world.time >= nextReport then
      nextReport = nextReport + 60
      local st = world.arena
      local alive = {}
      for sd = 1, st.nSides do alive[sd] = 0 end
      for _, s in ipairs(st.structures) do if s.alive then alive[s.side] = alive[s.side] + 1 end end
      local kl = {}
      for sd = 1, st.nSides do kl[sd] = st.kills[sd] end
      local parts = {}
      for t = 1, world.np do
        local c = world.teams[t].commander
        parts[#parts + 1] = string.format("T%d %s L%d %s deaths %d", t, c.class, c.clevel or 0, c.alive and ("hp" .. math.floor(c.hp)) or "DEAD", st.deaths[t] or 0)
      end
      print(string.format("[%4ds] wave %d kills %s towers %s units %d | %s", world.time, st.wave, table.concat(kl, "-"),
        table.concat(alive, "/"), #world.entities, table.concat(parts, " | ")))
      io.stdout:flush()
    elseif world.time >= nextReport then
      nextReport = nextReport + 60
      print(string.format("MEM lua %.1f MB  texture %.1f MB", collectgarbage("count") / 1024, love.graphics.getStats().texturememory / 1048576))
      local s = {}
      for t = 1, world.np do
        local tm = world.teams[t]
        local units, blds = 0, 0
        local kinds = {}
        for _, e in ipairs(world.entities) do
          if e.team == t then
            if e.def.building then blds = blds + 1 else units = units + 1 end
            kinds[e.key] = (kinds[e.key] or 0) + 1
          end
        end
        local ks = {}
        local lv = { 0, 0, 0, 0, 0, 0 }
        for _, e in ipairs(world.entities) do
          if e.team == t and e.def.weapon then lv[(e.level or 0) + 1] = lv[(e.level or 0) + 1] + 1 end
        end
        ks[#ks + 1] = "LV:" .. table.concat(lv, "/")
        local c = tm.commander
        local ups = {}
        for _, u in ipairs(c.upgrades or {}) do ups[#ups + 1] = u.key end
        ks[#ks + 1] = string.format("CMD:L%d xp%d {%s}", c.clevel or 0, c.cxp or 0, table.concat(ups, ","))
        if c.twin then ks[#ks + 1] = string.format("TWIN:kills%d,%s", c.twin.kills, c.twin.weapon) end
        for k, n in pairs(kinds) do ks[#ks + 1] = k .. "=" .. n end
        table.sort(ks)
        s[#s + 1] = string.format("T%d m=%d(+%.1f) e=%d(+%.0f) units=%d blds=%d cmdHP=%d [%s]", t, tm.metal, tm.mIncome, tm.energy, tm.eIncome,
          units, blds, tm.commander.alive and tm.commander.hp or 0, table.concat(ks, " "))
      end
      print(string.format("[%5.0fs game, %.1fs real] %s", world.time, love.timer.getTime() - t0, s[1]))
      for k = 2, #s do print(string.rep(" ", 28) .. s[k]) end
      io.stdout:flush()
    end
  end
  local dead = {}
  for t = 1, world.np do if world.teams[t].dead then dead[#dead + 1] = t .. "@" .. math.floor(world.teams[t].deadTime) end end
  if world.wih then
    for _, e in ipairs(world.entities) do if e.alive and e.squad then print("WIHLEFT", e.team, e.key, math.floor(e.x), math.floor(e.y), e.broken and "broken" or "", e.surrendered and "surr" or "") end end
  end
  print("NUKES", world.nukeCount or 0)
  if world.alien then print("ALIEN captures", world.alien.captures, "state", world.alien.state, "lastOwner", world.alien.lastOwner) end
  if world.score then
    local t = {}
    for p = 1, world.np do t[#t + 1] = p .. "=" .. math.floor(world.score[p].pts) end
    print("SCORES", table.concat(t, " "))
  end
  if world.twin then require("src.twin").report(world) end
  print("RESULT", world.over and ("winner alliance " .. world.over.winnerAlly .. " at " .. math.floor(world.over.time) .. "s") or "no winner",
    "eliminated:", table.concat(dead, ","), "entities", #world.entities)
  -- point the camera at the action for the screenshot
  local p = world.projectiles[#world.projectiles]
  if p then game:centerOn(p.x, p.y) end
  game.cam.zoom = 1.0
  if p then game:centerOn(p.x, p.y) end
  io.stdout:flush()
end

function love.update(dt)
  dt = math.min(dt, 0.1)
  if UPDTEST then
    local ON = require("src.online")
    if not UPDTEST.started then UPDTEST.started = true; ON.update(); print("UPDTEST tmp", ON.tmp) end
    ON.poll()
    UPDTEST.t = UPDTEST.t + dt
    if ON.state == "updated" or ON.state == "failed" or UPDTEST.t > 150 then
      print("UPDTEST", ON.state, ON.msg)
      love.event.quit()
    end
    return
  end
  if autotest then
    if not autotest.done then
      autotest.done = true
      local ok, err = xpcall(runAutotest, debug.traceback)
      if not ok then print("ERROR", err) end
      autotest.shot = 0
    end
    return
  end
  if smoke then
    local ok, err = xpcall(function() smoke.update(dt) end, debug.traceback)
    if not ok then print("ERROR", err); love.event.quit() end
    return
  end
  local MUSIC = require("src.music")
  PAD.update(dt)
  MUSIC.update(dt, state == "menu" and "menu" or nil)
  if state == "menu" and TOOL_RUN and not TOOL_RUN.menuOk and love.timer.getTime() - TOOL_RUN.t0 > 20 then
    -- a test run that ended up on the title screen (its arguments lost or not understood) says
    -- so and quits, instead of sitting there until someone closes it
    print("STUCK\ta test run is sitting on the title menu - arguments: " .. table.concat(arg or {}, " ")
      .. " | love.load ran " .. tostring(TOOL_RUN.loads) .. "x with: " .. tostring(TOOL_RUN.loadArgs) ..  " | stage " .. tostring(TOOL_RUN.stage) .. " seen " .. tostring(TOOL_RUN.seen) .. " | autotest " .. tostring(autotest) .. " smoke " .. tostring(smoke) .. " game " .. tostring(game))
    io.stdout:flush()
    love.event.quit()
    return
  end
  if state == "menu" then
    love.mouse.setGrabbed(false)
    MUSIC.menu(menu and menu:musicMode())
    menu:update(dt)
  else
    game:update(dt)
    if (game.quitToTitle or game.playAgain) and game.log then game.log:finish() end
    if game.quitToTitle then
      require("src.cries").stopBed()
      require("src.voice").modeMuted = false
      menu = Menu.new(lastOpts)
      state = "menu"
    elseif game.playAgain then
      local o = {}
      for k, v in pairs(lastOpts) do o[k] = v end
      if not o.savedMap and not game.restartSame then o.seed = nil end
      startGame(o)
    end
  end
end

function love.draw()
  if autotest then
    game:draw()
    autotest.shot = (autotest.shot or 0) + 1
    if autotest.shot == 3 then
      love.graphics.captureScreenshot("autotest.png")
    elseif autotest.shot == 6 then
      print("SCREENSHOT", love.filesystem.getSaveDirectory() .. "/autotest.png")
      love.event.quit()
    end
    return
  end
  if state == "menu" then menu:draw() else game:draw() end
  PAD.draw()
  if smoke then smoke.afterDraw() end
  if menuShot then
    menuShot = menuShot + 1
    if menuShot == 20 then love.graphics.captureScreenshot("menu_" .. menu.mode .. ".png") end
    if menuShot == 24 then love.event.quit() end
  end
end

function love.mousepressed(x, y, b)
  if autotest then return end
  if state == "menu" then
    if menu:mousepressed(x, y, b) == "start" then startGame(menu:options()) end
  else
    game:mousepressed(x, y, b)
  end
end

function love.mousereleased(x, y, b)
  if state == "game" and not autotest then game:mousereleased(x, y, b) end
end

function love.mousemoved(x, y, dx, dy)
  if state == "game" and not autotest then game:mousemoved(x, y, dx, dy) end
end

function love.wheelmoved(dx, dy)
  if state == "game" and not autotest then game:wheelmoved(dx, dy) end
end

function love.keypressed(k)
  if autotest then return end
  if k == "f11" or (k == "f" and love.keyboard.isDown("lgui", "rgui") and love.keyboard.isDown("lctrl", "rctrl")) then
    love.window.setFullscreen(not love.window.getFullscreen(), "desktop")
    if game then game:clampCam() end
    return
  end
  -- F12: a screenshot into the logs folder (beside the match logs), noted in the match log
  if k == "f12" then
    local name = os.date("shot_%Y-%m-%d_%H%M%S.png")
    local log = state ~= "menu" and game and game.log
    love.graphics.captureScreenshot(function(img)
      local ok, data = pcall(function() return img:encode("png"):getString() end)
      if not ok then return end
      local dir = log and log.path and log.path:match("^(.*)/[^/]+$")
      local f = dir and io.open(dir .. "/" .. name, "wb")
      if f then f:write(data); f:close()
      else love.filesystem.createDirectory("logs"); love.filesystem.write("logs/" .. name, data) end
    end)
    if log then log:event("screenshot " .. name) end
    if game and state ~= "menu" and game.notice then game:notice("Screenshot saved: " .. name, 2) end
    return
  end
  if state == "menu" then
    if menu:keypressed(k) == "start" then startGame(menu:options()) end
  else
    game:keypressed(k)
  end
end

function love.gamepadpressed(j, b) if not autotest then PAD.pressed(j, b) end end
function love.gamepadreleased(j, b) if not autotest then PAD.released(j, b) end end
function love.joystickadded(j) PAD.added(j) end
function love.joystickremoved(j) PAD.removed(j) end

function love.textinput(t)
  if state == "game" and game and not autotest then game:textinput(t) end
end

function love.resize()
  if state == "game" and game then
    -- early in a match (e.g. the browser sizing its canvas), keep the Commander in view
    local c = game.world.teams[1].commander
    if game.world.time < 5 and c and c.alive and not game.opts.autotest then game:centerOn(c.x, c.y) end
    game:clampCam()
  end
end

function love.quit()
  if game and game.log then pcall(function() game.log:finish() end) end
  return false
end

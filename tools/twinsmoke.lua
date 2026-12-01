-- Dev tool: Commander Only with a scripted player. Starts the mode from the title screen's
-- options, drives the real input paths (keys, held fire, dash, pings, upgrades) and checks
-- each did something, then plays on to the end and takes a screenshot of the HUD.
-- love . --twinsmoke [minutes]   (not shipped)
local U = require("src.util")
local S = {}
local co, startFn, pending
local function frame() coroutine.yield() end
local function check(name, ok, extra)
  print("[twinsmoke]", ok and "ok  " or "FAIL", name, extra or "")
  if not ok then S.failed = true end
end

local function script(minutes)
  frame()
  local Menu = require("src.menu")
  local menu = Menu.new()
  menu.mode = "twin"
  local hasCard, hasLevel = false, false
  for _, r in ipairs(menu:rects()) do
    if r.tab == "twin" then hasCard = true end
    if r.slot == 1 and r.kind == "lvup" then hasLevel = true end
  end
  check("menu card + your-side level", hasCard and hasLevel)
  local opts = menu:options()
  check("menu options", opts.twin == true and opts.twinLevel ~= nil)
  opts.seed = 9
  local game = startFn(opts)
  local w = game.world
  check("game is Commander Only", game.twin and w.twin ~= nil)
  local c = w.teams[1].commander
  check("player Commander is manual", c.twin and not c.twin.bot)
  local mine = 0
  for _, ai in ipairs(game.ais) do if ai.team == 1 then mine = mine + 1 end end
  check("an AI runs your side", mine == 1)
  local builders = 0
  for _, e in ipairs(w.entities) do if e.team == 1 and e.key == "builder" then builders = builders + 1 end end
  check("starting constructors", builders == 2)
  local function run(sec, each)
    local n = math.floor(sec * 30)
    for i = 1, n do
      if each then each(i) end
      game:update(1 / 30)
      if i % 3 == 0 then frame() end
      if w.over then return end
    end
  end
  -- wait out the drop pods, then walk right
  run(4)
  local x0 = c.x
  PAD.vheld.d = true
  run(1.5)
  PAD.vheld.d = nil
  check("WASD moves him", math.abs(c.x - x0) > 30, string.format("moved %d", c.x - x0))
  -- guns
  game:keypressed("e"); run(0.5)
  check("E -> flak", c.twin.weapon == "flak")
  game:keypressed("r"); run(0.5)
  check("R -> rockets", c.twin.weapon == "rockets")
  game:keypressed("q"); run(0.5)
  check("Q -> cannon", c.twin.weapon == "cannon")
  -- fire at the mouse
  local sx, sy = game:worldToScreen(c.x + 200, c.y)
  love.mouse.setPosition(sx, sy)
  PAD.vmouse[1] = true
  local shots = 0
  run(1.2, function()
    for _, p in ipairs(w.projectiles) do if p.aimed and p.source == c and not p.counted then p.counted = true; shots = shots + 1 end end
  end)
  PAD.vmouse[1] = nil
  check("hold left button fires aimed shots", shots >= 2, shots .. " shots")
  -- dash
  local dx0 = c.x
  game:keypressed("space")
  run(0.1)
  check("Space dashes", c.twin.dashCd > 0 and (c.dashInvuln or 0) > w.time - 0.2)
  run(0.3)
  local hp = c.hp
  c.dashInvuln = w.time + 1
  w:damage(c, 500, nil)
  check("no damage mid-dash", c.hp == hp)
  c.dashInvuln = nil
  -- looking around: peek with the right button, then the minimap, then C to come back
  local UI = require("src.ui")
  local function camOff()
    local vw, vh = game:viewSize()
    local cx, cy = game:screenToWorld(vw / 2, (vh - UI.PANEL_H + UI.TOP_H) / 2)
    return U.dist(cx, cy, c.x, c.y)
  end
  local vw, vh = game:viewSize()
  love.mouse.setPosition(vw - 20, (vh - UI.PANEL_H) / 2)
  PAD.vmouse[2] = true
  run(1.5)
  local peekOff = camOff()
  PAD.vmouse[2] = nil
  run(2)
  check("right button peeks, then comes back", peekOff > 250 and camOff() < 200, string.format("peek %d back %d", peekOff, camOff()))
  local mmx, mmy = 10 + 4, vh - UI.PANEL_H + 10 + 4
  game:mousepressed(mmx, mmy, 1)
  game:mousereleased(mmx, mmy, 1)
  run(1)
  local freeOff = camOff()
  check("minimap click looks away and stays", game.twinFree and freeOff > 600, string.format("off %d", freeOff))
  game:keypressed("c"); run(1.5)
  check("C brings the camera back", not game.twinFree and camOff() < 200, string.format("off %d", camOff()))
  game:mousepressed(mmx, mmy, 1); game:mousereleased(mmx, mmy, 1); run(0.5)
  w:damage(c, 50, nil); run(0.5)
  check("a hit brings the camera back", not game.twinFree)
  -- pings
  game:keypressed("f"); run(1.5)
  local pg = w.twin.pings[w.ally[1]]
  check("F pings attack", pg and pg.kind == "attack" and pg.done)
  run(60)
  game:keypressed("g"); run(1.5)
  pg = w.twin.pings[w.ally[1]]
  check("G calls guards", pg and pg.kind == "rally" and pg.done, "guards " .. tostring(pg and pg.n))
  game:keypressed("h"); run(1.5)
  pg = w.twin.pings[w.ally[1]]
  check("H sends the army home", pg and pg.kind == "defend" and pg.done, "units " .. tostring(pg and pg.n))
  -- shots at him are aimed (non-homing): spawn an enemy tank beside him and let it shoot
  local en
  for t = 2, w.np do if w:hostile(t, 1) then en = t; break end end
  local tank = w:spawn("tank", en, c.x + 150, c.y, 1)
  w:fire(tank, c)
  local p = w.projectiles[#w.projectiles]
  local aimedAtHim = p and p.source == tank and p.aimed and not p.target
  check("enemy shots at him are aimed", aimedAtHim)
  if tank.alive then w:remove(tank) end
  -- the portrait reacts to a hit
  c.twin.face.shake = 0
  w:damage(c, 400, nil)
  run(0.1)
  check("portrait shakes when hit", c.twin.face.shake > 0)
  -- the portrait badly busted up (then patched up again)
  local hp0 = c.hp
  c.hp = c.maxhp * 0.12
  c.twin.face.lastHp = c.hp
  pending = "twinsmoke_hud.png"
  frame(); frame()
  c.hp = hp0
  c.twin.face.lastHp = hp0
  -- play on: the player stands at home firing at whatever's near, picking upgrades as they come
  local endT = (minutes or 12) * 60
  while w.time < endT and not w.over and c.alive do
    run(5, function(i)
      if #c.offers > 0 then game:keypressed("z") end
      if i % 30 == 1 then
        local best, bd
        w:query(c.x, c.y, 360, function(o)
          if o.alive and o.team and w:hostile(o.team, 1) then
            local d = U.dist2(c.x, c.y, o.x, o.y)
            if not bd or d < bd then best, bd = o, d end
          end
        end)
        if best then
          local mx, my = game:worldToScreen(best.x, best.y)
          love.mouse.setPosition(mx, my)
          PAD.vmouse[1] = true
        else
          PAD.vmouse[1] = nil
        end
      end
    end)
  end
  PAD.vmouse[1] = nil
  print(string.format("[twinsmoke] played to %d:%02d  over=%s  you %s level %d kills %d", math.floor(w.time / 60), math.floor(w.time % 60),
    tostring(w.over and w.over.winnerAlly), c.alive and "alive" or "dead", c.clevel or 0, c.twin.kills))
  run(4)
  pending = "twinsmoke_end.png"
  frame(); frame()
  print("[twinsmoke]", S.failed and "FAILED" or "DONE")
end

function S.start(fn, minutes) startFn = fn; co = coroutine.create(function() script(minutes) end) end
function S.update()
  if coroutine.status(co) == "dead" then love.event.quit(); return end
  local ok, err = coroutine.resume(co)
  if not ok then error(err .. "\n" .. debug.traceback(co)) end
end
function S.afterDraw() if pending then love.graphics.captureScreenshot(pending); pending = nil end end
return S

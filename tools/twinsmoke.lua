-- Dev tool: Commander Wars with a scripted player. Starts the mode from the title screen's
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
  -- (a mouse of its own: moving the real pointer only works while the window has focus, and
  -- someone using the computer meanwhile would steer the test)
  local mpos = { 400, 300 }
  love.mouse.setPosition = function(x, y) mpos[1], mpos[2] = x, y end
  love.mouse.getPosition = function() return mpos[1], mpos[2] end
  love.mouse.getX = function() return mpos[1] end
  love.mouse.getY = function() return mpos[2] end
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
  check("game is Commander Wars", game.twin and w.twin ~= nil)
  local c = w.teams[1].commander
  check("player Commander is manual", c.twin and not c.twin.bot)
  local mine = 0
  for _, ai in ipairs(game.ais) do if ai.team == 1 then mine = mine + 1 end end
  check("an AI runs your side", mine == 1)
  local builders = 0
  for _, e in ipairs(w.entities) do if e.team == 1 and e.key == "builder" then builders = builders + 1 end end
  check("starting constructors", builders == 2)
  for t = 1, w.np do
    local f
    for _, e in ipairs(w.entities) do if e.team == t and e.key == "landfac" and e.built >= 1 then f = e end end
    local hx, hy = w:homeOf(t)
    check("starting vehicle plant, side " .. t, f ~= nil, f and string.format("%d from the pod", U.dist(f.x, f.y, hx, hy)))
  end
  check("no Auto in Commander Wars", not require("src.automation").applies(game))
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
  -- looking around: peek with the right button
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
  -- the view is locked: the wheel doesn't zoom, the minimap doesn't move it
  local z0 = game.cam.zoom
  game:wheelmoved(0, -3)
  check("zoom is locked", game.cam.zoom == z0)
  local mmx, mmy = 10 + 4, vh - UI.PANEL_H + 10 + 4
  game:mousepressed(mmx, mmy, 1); game:mousereleased(mmx, mmy, 1); run(1)
  check("minimap click doesn't move the camera", camOff() < 200, string.format("off %d", camOff()))
  -- an army to order about (the side's own: wait until it has a dozen)
  for _ = 1, 40 do
    local n = 0
    for _, u in ipairs(w.entities) do if u.alive and u.team == 1 and u.twinGroup then n = n + 1 end end
    if n >= 12 then break end
    run(5)
  end
  local ai
  for _, a in ipairs(game.ais) do if a.team == 1 then ai = a end end
  local groups = {}
  for _, u in ipairs(w.entities) do if u.alive and u.team == 1 and u.twinGroup then groups[u.twinGroup] = (groups[u.twinGroup] or 0) + 1 end end
  check("units sorted into four groups", groups[1] and groups[2] and groups[3] and groups[4],
    string.format("%s/%s/%s/%s", tostring(groups[1]), tostring(groups[2]), tostring(groups[3]), tostring(groups[4])))
  -- Alt: on open ground = move, to group 2 only
  game:keypressed("2")
  check("2 selects group 2", game.twinSel == 2)
  -- (an empty bit of ground near him)
  local px, py = c.x + 160, c.y + 60
  for k = 0, 23 do
    local ang, r = k * 0.9, 120 + (k % 4) * 50
    local qx, qy = c.x + math.cos(ang) * r, c.y + math.sin(ang) * r
    local busy = false
    w:query(qx, qy, 90, function(o) if o.alive and U.dist(qx, qy, o.x, o.y) < 90 + o.def.radius then busy = true end end)
    if not busy then px, py = qx, qy; break end
  end
  local gx, gy = game:worldToScreen(px, py)
  love.mouse.setPosition(gx, gy)
  game:keypressed("lalt")
  local pg = w.twin.pings[w.ally[1]]
  check("Alt on ground = move", pg and pg.kind == "move" and pg.sel == 2)
  local wrongGroup = false
  for _, q in ipairs(ai.twinPending or {}) do if q.u.twinGroup ~= 2 then wrongGroup = true end end
  check("only group 2 hears it", not wrongGroup and #(ai.twinPending or {}) > 0, #(ai.twinPending or {}) .. " pending")
  run(5)
  -- Alt on one of ours = defend it; on an enemy = attack it
  game:keypressed("`")
  local friend
  for _, u in ipairs(w.entities) do if u.alive and u.team == 1 and u.def.building then friend = u; break end end
  local fx, fy = game:worldToScreen(friend.x, friend.y)
  love.mouse.setPosition(fx, fy)
  game:keypressed("lalt")
  pg = w.twin.pings[w.ally[1]]
  check("Alt on a friendly = defend", pg and pg.kind == "defend" and pg.sel == "all")
  local en
  for t = 2, w.np do if w:hostile(t, 1) then en = t; break end end
  local foe = w:spawn("tank", en, c.x + 220, c.y, 1)
  run(0.1)
  w:updateFog(true)
  local ex, ey = game:worldToScreen(foe.x, foe.y)
  love.mouse.setPosition(ex, ey)
  game:keypressed("lalt")
  pg = w.twin.pings[w.ally[1]]
  check("Alt on an enemy = attack", pg and pg.kind == "attack", pg and pg.kind)
  if foe.alive then w:remove(foe) end
  -- the orders wheel: hold Tab, point at "Attack", let go
  game:keypressed("3")
  PAD.vheld.tab = true
  game:keypressed("tab")
  run(0.2)
  check("Tab opens the wheel (and slows the game)", game.twinWheel ~= nil)
  local W2, H2 = love.graphics.getDimensions()
  local ai4 = 4 -- (Attack: the 4th entry, straight down)
  local a = (ai4 - 1) / #require("src.twin").DOCTRINES * math.pi * 2 - math.pi / 2
  love.mouse.setPosition(W2 / 2 + math.cos(a) * 120, H2 / 2 - 40 + math.sin(a) * 120)
  run(0.2)
  PAD.vheld.tab = nil
  run(0.2)
  check("letting go gives the order", not game.twinWheel and ai.groupDoctrine and ai.groupDoctrine[3] == "attack",
    tostring(ai.groupDoctrine and ai.groupDoctrine[3]))
  run(8)
  local onIt = 0
  for _, u in ipairs(w.entities) do if u.alive and u.team == 1 and u.twinGroup == 3 and u.twinDoc == "attack" then onIt = onIt + 1 end end
  check("group 3 takes up the attack", onIt > 0, onIt .. " units")
  -- flee: a second's charge, then home; then two minutes to wait
  local hx, hy = w:homeOf(1)
  c.x, c.y = hx + 900, hy
  game:keypressed("f")
  run(1.4)
  check("F flees home", U.dist(c.x, c.y, hx, hy) < 60 and (c.twin.fleeCd or 0) > 100, string.format("%d from home", U.dist(c.x, c.y, hx, hy)))
  -- only the drop pod heals him
  c.x, c.y = hx + 900, hy
  w:damage(c, 800, nil); run(0.3)
  local hp1 = c.hp
  c.hp = c.hp + 300 -- (as if a constructor or a repair zone had patched him)
  run(0.2)
  check("nothing but the pod heals him", c.hp <= hp1 + 0.5, string.format("%d -> %d", hp1, c.hp))
  c.x, c.y = hx, hy
  run(0.1)
  -- a nuke costs him a quarter
  c.dashInvuln = nil
  local hp2 = c.hp
  w:detonate({ tx = c.x + 40, ty = c.y, src = nil })
  check("a nuke takes a quarter", math.abs((hp2 - c.hp) - c.maxhp * 0.25) < 30, string.format("%d -> %d", hp2, c.hp))
  -- the cards: one for his guns or dash in every offer, none of the cut ones; Mk II and dash
  -- cards change what they say
  local CMD = require("src.commander")
  local cut, own = false, 0
  for _ = 1, 30 do
    local off = CMD.offer(w.rngCmd, c)
    if off[1] and off[1].twin then own = own + 1 end
    for _, u in ipairs(off) do if CMD.TWIN_SKIP[u.key] then cut = true end end
  end
  check("every offer has a gun or dash card", own == 30, own .. "/30")
  check("cut cards never offered", not cut)
  local TWm = require("src.twin")
  local d0, n0 = TWm.gun(c, "cannon").damage, TWm.gun(c, "rockets").salvo
  CMD.byKey.cannon2.apply(w, c); CMD.byKey.rockets2.apply(w, c); CMD.byKey.dashcd.apply(w, c)
  check("Cannon Mk II hits harder", TWm.gun(c, "cannon").damage > d0 * 1.3)
  game:keypressed("r"); run(0.6)
  c.reload = 0
  local before = #w.projectiles
  TWm.fire(w, c, c.x + 200, c.y)
  check("Rockets Mk II fires four", #w.projectiles - before == 4 and n0 == 3, (#w.projectiles - before) .. " rockets")
  c.twin.dashCd = 0
  game:keypressed("space"); run(0.05)
  check("Afterburner shortens the dash recharge", c.twin.dashCd < 2.2 and c.twin.dashCd > 1.5, string.format("%.2f s", c.twin.dashCd))
  -- Flak Mk II shoots an incoming shell down
  CMD.byKey.flak2.apply(w, c)
  local enT
  for t = 2, w.np do if w:hostile(t, 1) then enT = t; break end end
  local shell = { x = c.x + 260, y = c.y, sx = c.x + 260, sy = c.y, tx = c.x, ty = c.y, speed = 60, damage = 85, splash = 55,
    team = enT, weapon = { ballistic = true, splash = 55, targets = { land = true } } }
  w.projectiles[#w.projectiles + 1] = shell
  game:keypressed("e"); run(0.5)
  c.reload = 0
  TWm.fire(w, c, shell.x - 10, shell.y)
  run(0.6)
  check("Flak Mk II bursts an incoming shell", shell.dead == true, tostring((c.twin.intercepts or 0)) .. " shot down")
  game:keypressed("q"); run(0.5)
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
  -- the army panel: clicking group 4's row sends orders there; hovering it explains the ring
  local UI2 = require("src.ui")
  local rowY = UI2.TOP_H + 8 + 44 + 3 * 54 + 25
  game:mousepressed(60, rowY, 1); game:mousereleased(60, rowY, 1)
  check("clicking a group's row selects it", game.twinSel == 4, tostring(game.twinSel))
  love.mouse.setPosition(8 + 236 - 26, UI2.TOP_H + 8 + 44 + 2 * 54 + 25) -- (group 3's ring, for the screenshot)
  -- poke his portrait: he gets ruder the more you do it
  local fr = game.twinFaceRect
  local said = {}
  for k = 1, 6 do
    game:mousepressed(fr.x + fr.w / 2, fr.y + fr.h / 2, 1); game:mousereleased(fr.x + fr.w / 2, fr.y + fr.h / 2, 1)
    said[k] = game.twinQuip and game.twinQuip.text
  end
  check("poking the portrait gets a reaction, then a ruder one", said[1] and said[6] and said[1] ~= said[6], tostring(said[6]))
  pending = "twinsmoke_poke.png"
  frame(); frame()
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

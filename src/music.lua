-- Dynamic orchestral score. Three tempo-locked stems loop together; their volumes follow
-- how much fighting the player is involved in:
--   calm      -> ambient strings, choir, harp, celesta
--   skirmish  -> + cellos/basses ostinato, tremolo, timpani (tension)
--   battle    -> + full brass, percussion, driving strings (combat)
-- Streamed from disk, so memory use stays tiny.
local M = { muted = false, volume = 0.55, intensity = 0, heat = 0, mood = 0 }
-- mood (-1 losing .. +1 winning) colours the mix: behind, an uneasy tension layer never quite
-- leaves even in quiet moments; ahead, the calm is fuller and the fights swell harder. The next
-- suite in a rotation is picked to match (bright suites when winning, dark ones when losing).
M.BRIGHT = { _f = true, _k = true, _d = true, _r = true }
M.DARK = { _c = true, _h = true, _l = true, _i = true, _m = true, _n = true, _o = true }
local stems, gains = {}, { ambient = 0, tension = 0, combat = 0 }
local stinger
local playing = false
local resyncT = 0
local lastTell, loops = 0, 0
local swap = 1          -- gain multiplier while crossing from one suite to the next
local swapping = false

-- music has its own random stream, seeded from the clock, so the first suite of every match is a
-- fresh pick no matter what the map generator or the AIs drew from love.math beforehand
local rng
local function rand(a, b)
  if not rng then
    local t = (love.timer and love.timer.getTime() or 0) * 1000
    rng = love.math.newRandomGenerator(os.time() + math.floor(t) % 1000003)
    for _ = 1, 3 do rng:random() end
  end
  if a then return rng:random(a, b) end
  return rng:random()
end
local recent = {}   -- the last few suites heard, newest first (avoided when picking)
local function heard(s)
  for i = #recent, 1, -1 do if recent[i] == s then table.remove(recent, i) end end
  table.insert(recent, 1, s)
  while #recent > 3 do table.remove(recent) end
end
-- a random suite from the pool, steering clear of the ones heard most recently
local function pickFrom(pool)
  for keep = math.min(#recent, #pool - 1), 0, -1 do
    local ok = {}
    for _, s in ipairs(pool) do
      local fresh = true
      for i = 1, keep do if recent[i] == s then fresh = false end end
      if fresh then ok[#ok + 1] = s end
    end
    if #ok > 0 then return ok[rand(1, #ok)] end
  end
  return pool[rand(1, #pool)]
end

local function load(name, mode)
  local ok, s = pcall(love.audio.newSource, "assets/music/" .. name .. ".ogg", mode or "stream")
  return ok and s or nil
end

local function smooth(e0, e1, x)
  local t = math.max(0, math.min(1, (x - e0) / (e1 - e0)))
  return t * t * (3 - 2 * t)
end

-- five soundtracks: "" (D minor), "_b" Iron Tide (E minor), "_c" Ashfall (C minor),
-- "_d" Overdrive (A minor), "_e" Last Light (G minor)
-- three fantasy suites for Commander Craft: "_f" Banners of Dawn (D major), "_g" Drums of the
-- Warband (D dorian), "_h" Moonlit Grove (E minor). The RTS plays the original five, Craft its
-- own three, and the Arena (a mashup) any of the eight.
-- and four more for Craft: "_i" Frostpeak Vigil (A minor), "_j" Caravan of Sands (D phrygian),
-- "_k" The Elven Watch (F lydian), "_l" Siege of Ironhold (C minor)
M.SUITES = { "", "_b", "_c", "_d", "_e", "_f", "_g", "_h", "_i", "_j", "_k", "_l", "_p", "_q", "_r" }
-- War is Hell (Commander of Heroes) has its own three, and only those: "_m" No Man's Land,
-- "_n" Iron Rain, "_o" The Long Night
-- and three for Annihilation in a rock / prog vein: "_p" Thunder Run (F# minor, drums),
-- "_q" Steel Sky (B minor, lead guitar), "_r" Glass Mountain (E lydian, 7/8, prog)
-- Which suites each mode plays. Annihilation, Commander Wars and Commander of Heroes share the
-- RTS score; Craft has its fantasy suites; War is Hell only its own three; the Arena (Commanders
-- with fantasy heroes) mixes the RTS and Craft scores.
local RTS = { "", "_b", "_c", "_d", "_e", "_p", "_q", "_r" }
local CRAFT = { "_f", "_g", "_h", "_i", "_j", "_k", "_l" }
local ARENA = {}
for _, s in ipairs(RTS) do ARENA[#ARENA + 1] = s end
for _, s in ipairs(CRAFT) do ARENA[#ARENA + 1] = s end
M.POOLS = { rts = RTS, twin = RTS, coh = RTS, craft = CRAFT, wih = { "_m", "_n", "_o" }, arena = ARENA }
M.LOOPS_PER_SUITE = 1   -- during a match, each suite plays through once, then the next one comes in
M.NAMES = { [""] = "Annihilation", _b = "Iron Tide", _c = "Ashfall", _d = "Overdrive", _e = "Last Light",
  _f = "Banners of Dawn", _g = "Drums of the Warband", _h = "Moonlit Grove",
  _i = "Frostpeak Vigil", _j = "Caravan of Sands", _k = "The Elven Watch", _l = "Siege of Ironhold",
  _m = "No Man's Land", _n = "Iron Rain", _o = "The Long Night",
  _p = "Thunder Run", _q = "Steel Sky", _r = "Glass Mountain" }
M.changedAt = nil   -- love.timer time of the last soundtrack change (for the "Music:" label)

-- A match plays its pool like a shuffled deck: every suite once, in random order, before any
-- comes round again (and a new deck never opens on the suite that just ended).
local function shuffled(pool, skip)
  local bag = {}
  for _, s in ipairs(pool) do if s ~= skip then bag[#bag + 1] = s end end
  for i = #bag, 2, -1 do local j = rand(1, i); bag[i], bag[j] = bag[j], bag[i] end
  return bag
end

-- the next suite to play: the next card in the deck, though a clear lead or deficit plays a
-- matching suite (bright or dark) from the deck first if one is left in it. Each suite still
-- plays once per pass, so the mood can never pin the music to the same one or two tracks.
function M.nextSuite()
  local pool = M.pool or M.SUITES
  if not M.bag or #M.bag == 0 then M.bag = shuffled(pool, #pool > 1 and M.suite or nil) end
  local mood = M.mood or 0
  local want = mood > 0.35 and M.BRIGHT or (mood < -0.35 and M.DARK or nil)
  local pick = 1
  if want then
    for i, s in ipairs(M.bag) do if want[s] then pick = i; break end end
  end
  return table.remove(M.bag, pick)
end

-- start a match: a random first suite (not one heard lately), then the rest of the pool shuffled
function M.match(mode)
  local pool = M.POOLS[mode] or M.SUITES
  if M.suite then heard(M.suite) end
  local first = pickFrom(pool)
  M.pool = pool
  M.bag = shuffled(pool, first)
  M.rotate = true
  M.start(first)
end

function M.start(suite)
  if not love.audio then return end
  suite = suite or M.suite or ""
  if suite ~= M.suite then
    for _, st in pairs(stems) do st:stop() end
    stems = {}
    playing = false
    M.suite = suite
    heard(suite)
  end
  if not stems.ambient then
    for _, k in ipairs({ "ambient", "tension", "combat" }) do
      stems[k] = load(k .. suite)
      if stems[k] then stems[k]:setLooping(true); stems[k]:setVolume(0) end
    end
  end
  if stinger then stinger:stop(); stinger = nil end
  if playing then return end
  playing = true
  -- every suite starts from its first bar (joining one partway through sounded cut off)
  local off = 0
  lastTell, loops = off, 0
  for _, s in pairs(stems) do s:seek(off); s:play() end
  M.changedAt = love.timer.getTime()
end

function M.stop()
  playing = false
  for _, s in pairs(stems) do s:stop() end
end

-- something happened involving the player's side; amount ~ how dramatic it was
function M.bump(amount)
  M.heat = math.min(1.6, M.heat + amount)
end

-- level = "menu" keeps it to the ambient layer at a lower volume
function M.update(dt, level)
  if not playing then return end
  -- heat decays; intensity chases heat (fast attack, slow release)
  M.heat = math.max(0, M.heat - (M.heat * 0.12 + 0.015) * dt)
  local target = math.min(1, math.max(M.heat, M.floor or 0))
  if level == "menu" then target = 0 end
  local rate = target > M.intensity and 0.45 or 0.12
  M.intensity = M.intensity + (target - M.intensity) * math.min(1, dt * rate * 3)
  local i = M.intensity
  local mood = level == "menu" and 0 or (M.mood or 0)
  local behind = math.max(0, -mood)
  local ahead = math.max(0, mood)
  local want = {
    ambient = (1 - 0.65 * smooth(0.2, 0.8, i)) * (1 - 0.25 * behind),
    tension = math.max(smooth(0.12, 0.45, i), 0.45 * behind),
    combat = math.min(1, smooth(0.45, 0.8, i) * (1 + 0.25 * ahead)),
  }
  local master = M.muted and 0 or M.volume * (level == "menu" and 0.7 or 1)
  if M.fadeOut then
    M.fadeOut = math.max(0, M.fadeOut - dt * 0.5)
    master = master * M.fadeOut
    if M.fadeOut <= 0 then M.stop() end
  end
  -- count loops; after a few, fade out and come back in with the next suite
  if stems.ambient and level ~= "menu" and M.rotate and not M.fadeOut then
    local t = stems.ambient:tell()
    if t < lastTell - 1 then loops = loops + 1 end
    lastTell = t
    local ok, dur = pcall(function() return stems.ambient:getDuration() end)
    local nearEnd = ok and dur and loops >= M.LOOPS_PER_SUITE - 1 and t > dur - 2.6
    if (loops >= M.LOOPS_PER_SUITE or nearEnd) and not swapping then swapping = true end
  end
  if swapping then
    swap = swap - dt / 2.5
    if swap <= 0 then
      swapping = false
      M.start(M.nextSuite())
      swap = 0
    end
  elseif swap < 1 then
    swap = math.min(1, swap + dt / 3)
  end
  master = master * math.max(0, swap)
  for k, s in pairs(stems) do
    gains[k] = gains[k] + (want[k] - gains[k]) * math.min(1, dt * 1.5)
    s:setVolume(gains[k] * master)
  end
  -- keep the stems sample-locked (streams can drift apart a hair over long sessions)
  resyncT = resyncT + dt
  if resyncT > 4 and stems.ambient then
    resyncT = 0
    local t = stems.ambient:tell()
    for k, s in pairs(stems) do
      if k ~= "ambient" and math.abs(s:tell() - t) > 0.03 then s:seek(t) end
    end
  end
end

function M.setMuted(m)
  M.muted = m
  if stinger then stinger:setVolume(m and 0 or M.volume) end
end

-- end of game: fade the loops, play the fanfare or the lament
function M.finale(won)
  M.fadeOut = 1
  stinger = load(won and "victory" or "defeat", "static")
  if stinger and not M.muted then stinger:setVolume(M.volume * 1.1); stinger:play() end
end

-- how the match is going for the player, from the live score: -1 (losing badly) .. +1 (winning big).
-- A big swing either way gives the music a swell.
function M.setMood(m)
  m = math.max(-1, math.min(1, m))
  local old = M.mood or 0
  M.mood = old + (m - old) * 0.35
  if (old < -0.3 and M.mood > 0.3) or (old > 0.3 and M.mood < -0.3) then M.bump(0.6) end
end

function M.reset()
  M.heat, M.intensity, M.fadeOut, M.floor, M.mood = 0, 0, nil, 0, 0
  loops, swap, swapping = 0, 1, false
  lastTell = stems.ambient and stems.ambient:tell() or 0
end

-- title screen: make sure the calm layer is playing
function M.menu(mode)
  if stinger and stinger:isPlaying() then return end
  M.fadeOut = nil
  M.rotate = false
  local pool = M.POOLS[mode] or M.SUITES
  -- switching the title-screen tab to Craft (or away from it) changes the music too
  local fits = false
  for _, s in ipairs(pool) do if s == M.suite then fits = true end end
  if playing and not fits and mode then playing = false end
  if not playing then
    M.reset()
    -- a different soundtrack from the one that just played
    M.start(pickFrom(pool))
  end
  M.heat, M.floor = 0, 0
end

return M

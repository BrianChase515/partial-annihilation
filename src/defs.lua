-- Unit and building definitions for Partial Annihilation.
-- cost: metal, energy, work (work / buildPower = seconds to build)
-- domain: land | sea | sub | air | building
-- weapon.targets: set of domains it can hit (buildings count as "land")

local D = {}

D.TILE = 32
D.VERSION = "0.29.22"
-- high-score season: every minor version (0.25, 0.26...) is a new season - the game changes a lot
-- between them, so scores are only compared like for like
D.SEASON = D.VERSION:match("^(%d+%.%d+)")
-- each mode's own maturity (the package keeps one version for updates and score seasons)
D.MODE_VERSIONS = {
  rts = { "1.0", "Ready: rich economy, Power Core tower, Defense and Garrison Towers, a real navy, Auto standing orders, nukes from level 5 up; tuned for ~12-minute games." },
  arena = { "0.9", "Nearly there: heroes, lanes, jungle, callouts and the computer allies are in; final balance passes." },
  craft = { "0.7", "Races, heroes, maps and the computer opponent are in; still being played and balanced." },
  coh = { "0.4", "Squads, leader skills, capture points and tickets - and War is Hell. Still being balanced." },
  twin = { "0.8", "Annihilation where you steer only your Commander, twin-stick style, and the computer runs every base. Guns, orders and cards are in; tuning continues." },
}
D.MODE_NAMES = { rts = "Annihilation", arena = "Commander Arena", craft = "Commander Craft", coh = "Commander of Heroes", twin = "Commander Wars" }

D.units = {
  commander = {
    name = "Commander", short = "CMD", domain = "land", shape = "commander",
    radius = 15, hp = 3000, speed = 58, sight = 340, turn = 6,
    buildPower = 12, buildRange = 130, regen = 4,
    builds = { "mex", "solar", "landfac", "airfac", "shipyard", "turret", "storage", "powercore", "refinery" },
    weapon = { damage = 45, range = 210, reload = 0.6, speed = 560, targets = { land = true, sea = true } },
    income = { metal = 1.5, energy = 22 },
    storage = { metal = 900, energy = 3750 },
    desc = "Your leader. Builds anything. If it dies, you lose.",
  },
  builder = {
    name = "Constructor", short = "B", domain = "land", shape = "square",
    radius = 10, hp = 180, speed = 74, sight = 260,
    buildPower = 7, buildRange = 105,
    builds = { "mex", "solar", "landfac", "airfac", "shipyard", "turret", "storage", "powercore", "refinery" },
    cost = { metal = 60, energy = 500, work = 60 },
    desc = "Builds structures. Right-click your own unfinished or damaged things to help or repair.",
  },
  scout = {
    name = "Scout", short = "1", domain = "land", shape = "square",
    radius = 8, hp = 130, speed = 155, sight = 420,
    weapon = { damage = 4, range = 150, reload = 0.35, speed = 650, targets = { land = true, sea = true } },
    cost = { metal = 35, energy = 280, work = 28 },
    desc = "Fast and fragile. Good for finding the enemy.",
  },
  tank = {
    name = "Tank", short = "2", domain = "land", shape = "square",
    radius = 12, hp = 650, speed = 72, sight = 290,
    weapon = { damage = 32, range = 190, reload = 1.0, speed = 520, targets = { land = true, sea = true } },
    cost = { metal = 115, energy = 850, work = 95 },
    desc = "Main battle unit. Solid all-rounder on land.",
  },
  artillery = {
    name = "Artillery", short = "3", domain = "land", shape = "square",
    radius = 12, hp = 300, speed = 45, sight = 270, needsSpotter = true,
    weapon = { damage = 85, range = 440, minRange = 90, reload = 3.2, speed = 300, splash = 55, ballistic = true, targets = { land = true, sea = true } },
    cost = { metal = 160, energy = 1200, work = 130 },
    desc = "Long range, splash damage. Weak up close. Only sees 270: to fire at full range it needs a spotter (a Scout sees farthest).",
  },
  flak = {
    name = "Flak Truck", short = "4", domain = "land", shape = "square",
    radius = 11, hp = 380, speed = 72, sight = 320,
    weapon = { damage = 30, range = 320, reload = 0.5, speed = 850, splash = 38, targets = { air = true } },
    cost = { metal = 105, energy = 900, work = 90 },
    desc = "Anti-air only. Flak bursts damage every aircraft nearby.",
  },
  fighter = {
    name = "Fighter", short = "1", domain = "air", shape = "tri",
    radius = 10, hp = 210, speed = 270, sight = 420,
    weapon = { damage = 19, range = 170, reload = 0.4, speed = 900, targets = { air = true } },
    cost = { metal = 90, energy = 1500, work = 80 },
    desc = "Fast air superiority. Only hits aircraft.",
  },
  bomber = {
    name = "Bomber", short = "2", domain = "air", shape = "tri",
    radius = 12, hp = 360, speed = 175, sight = 300,
    weapon = { damage = 130, range = 60, reload = 2.4, speed = 260, splash = 50, ballistic = true, bomb = true, targets = { land = true, sea = true } },
    cost = { metal = 150, energy = 2500, work = 140 },
    desc = "Drops heavy bombs on ground and ships.",
  },
  gunship = {
    name = "Gunship", short = "3", domain = "air", shape = "tri",
    radius = 12, hp = 520, speed = 135, sight = 320,
    weapon = { damage = 14, range = 175, reload = 0.3, speed = 700, targets = { land = true, sea = true } },
    cost = { metal = 200, energy = 2600, work = 160 },
    desc = "Hovering attacker. Steady damage to ground and ships.",
  },
  -- The navy mirrors the army: the patrol boat scouts and screens (long sight, flak), the
  -- destroyer is the line ship (hits hard at good range, needs eyes for the full reach), and the
  -- battleship is the siege gun (shells almost anywhere it can see, but sees little itself,
  -- can't fight off what gets close and can't touch aircraft - it needs boats around it)
  boat = {
    name = "Patrol Boat", short = "1", domain = "sea", shape = "circle",
    radius = 11, hp = 480, speed = 175, sight = 600,
    weapon = { damage = 11, range = 220, reload = 0.5, speed = 700, targets = { land = true, sea = true } },
    aaWeapon = { damage = 34, range = 270, reload = 0.45, speed = 950, splash = 36, targets = { air = true } },
    cost = { metal = 110, energy = 800, work = 85 },
    desc = "The navy's fast escort: quick (175), sees 600 across the water, and its flak shreds aircraft that come close (270). Light guns against ships and the shore. Keep a few with every battleship.",
  },
  destroyer = {
    name = "Destroyer", short = "2", domain = "sea", shape = "circle",
    radius = 16, hp = 2200, speed = 72, sight = 300, needsSpotter = true,
    -- long guns: parked off your coast it covers the whole base (your buildings spot for it)
    weapon = { damage = 80, range = 850, reload = 1.4, speed = 650, splash = 30, targets = { land = true, sea = true, sub = true } },
    cost = { metal = 280, energy = 1800, work = 200 },
    desc = "The navy's line ship and your coast's guard: heavy splash guns out to 850 - parked off your start it covers your whole base - and depth charges for subs. It only sees 300 itself: your buildings, units or patrol boats spot for it. Can't hit aircraft.",
  },
  battleship = {
    name = "Battleship", short = "4", domain = "sea", shape = "circle",
    radius = 22, hp = 6500, speed = 36, sight = 300, needsSpotter = true,
    -- (the whole map, any size: parked off your coast it shells anything your units or buildings
    -- can see. Up close it's helpless, and it can't shoot at aircraft)
    weapon = { damage = 115, range = 9000, minRange = 200, reload = 4.2, speed = 650, splash = 60, ballistic = true,
      targets = { land = true, sea = true } },
    cost = { metal = 800, energy = 5500, work = 520 },
    desc = "Siege ship. Shells anything you can see, anywhere on the map - but it only sees 300 itself, fires slowly, can't hit anything within 200 and can't shoot aircraft or subs. Very tough, very slow: a big army or an air raid will overwhelm it unless patrol boats screen it. Everyone will hunt it.",
  },
  seabuilder = {
    name = "Sea Constructor", short = "B", domain = "sea", shape = "circle",
    radius = 12, hp = 500, speed = 80, sight = 300,
    buildPower = 8, buildRange = 110,
    builds = { "mex", "tidal", "seabattery", "shipyard" },
    cost = { metal = 65, energy = 520, work = 62 },
    desc = "Builds offshore extractors, tidal generators, Sea Batteries and shipyards.",
  },
  sub = {
    name = "Submarine", short = "3", domain = "sub", shape = "circle",
    radius = 12, hp = 700, speed = 82, sight = 300,
    weapon = { damage = 150, range = 230, reload = 3.0, speed = 260, torpedo = true, targets = { sea = true, sub = true } },
    cost = { metal = 200, energy = 1500, work = 170 },
    desc = "Torpedoes ships. Only ships can hit it.",
  },

  walker = {
    name = "Alien Walker", short = "W", domain = "land", shape = "walker",
    radius = 26, hp = 9000, speed = 42, sight = 480, regen = 15,
    weapon = { damage = 150, range = 340, reload = 1.1, speed = 520, splash = 60, targets = { land = true, sea = true, air = true } },
    cost = { metal = 1500, energy = 0, work = 1 },
    desc = "Alien tech. Devastating guns that hit land, sea and air. Claimed by holding its zone.",
  },

  -- Commander Arena summons ------------------------------------------
  drone = {
    name = "Drone", short = "R", domain = "land", shape = "square", arenaOnly = true,
    radius = 10, hp = 520, speed = 80, sight = 300,
    weapon = { damage = 26, range = 170, reload = 0.9, speed = 560, targets = { land = true, sea = true } },
    cost = { metal = 50, energy = 0, work = 1 },
    desc = "A wreck rebuilt by a Reclaimer. Fights for its master.",
  },
  wolf = {
    name = "Wolf", short = "W", domain = "land", shape = "square", arenaOnly = true,
    radius = 10, hp = 720, speed = 112, sight = 300,
    weapon = { damage = 30, range = 110, reload = 0.7, speed = 700, targets = { land = true, sea = true } },
    cost = { metal = 50, energy = 0, work = 1 },
    desc = "A Shifter's loyal hunter.",
  },
  shadow = {
    name = "Shadow Clone", short = "SC", domain = "land", shape = "square", arenaOnly = true,
    radius = 13, hp = 1300, speed = 80, sight = 330,
    weapon = { damage = 55, range = 200, reload = 0.6, speed = 600, targets = { land = true, sea = true } },
    cost = { metal = 50, energy = 0, work = 1 },
    desc = "An Infiltrator's shadow. Gone in 15 seconds.",
  },
  decoy = {
    name = "Decoy", short = "D", domain = "land", shape = "square", arenaOnly = true,
    radius = 13, hp = 1500, speed = 0, sight = 200,
    cost = { metal = 50, energy = 0, work = 1 },
    desc = "Draws enemy fire.",
  },
  sentry = {
    name = "Lightning Sentry", short = "LS", domain = "building", building = true, arenaOnly = true,
    w = 1, h = 1, place = "land", hp = 600, sight = 320,
    weapon = { damage = 28, range = 270, reload = 0.45, speed = 900, targets = { land = true, sea = true } },
    cost = { metal = 40, energy = 0, work = 1 },
    desc = "An Infiltrator's trap turret.",
  },

  ghoul = {
    name = "Ghoul", short = "G", domain = "land", shape = "square", arenaOnly = true,
    radius = 9, hp = 400, speed = 98, sight = 280,
    weapon = { damage = 18, range = 100, reload = 0.6, speed = 700, targets = { land = true, sea = true } },
    cost = { metal = 40, energy = 0, work = 1 },
    desc = "A Hexer's shambling servant.",
  },
  gargantuan = {
    name = "Gargantuan", short = "GG", domain = "land", shape = "square", arenaOnly = true,
    radius = 17, hp = 2600, speed = 72, sight = 300,
    weapon = { damage = 70, range = 120, reload = 1.1, speed = 600, splash = 45, targets = { land = true, sea = true } },
    cost = { metal = 200, energy = 0, work = 1 },
    desc = "A hulking brute raised by a Hexer's ultimate.",
  },

  -- Arena jungle: neutral camps and the Colossus (they only fight back) ---------------
  scavenger = {
    name = "Scavenger", short = "s", domain = "land", shape = "square", arenaOnly = true, jungle = true,
    radius = 10, hp = 650, speed = 75, sight = 260, xp = 70,
    weapon = { damage = 26, range = 130, reload = 0.8, speed = 650, targets = { land = true, sea = true } },
    cost = { metal = 60, energy = 0, work = 1 },
    desc = "A feral salvage drone guarding its scrap pile. Only fights if you start it.",
  },
  ravager = {
    name = "Ravager", short = "RV", domain = "land", shape = "square", arenaOnly = true, jungle = true,
    radius = 15, hp = 2200, speed = 65, sight = 280, xp = 210,
    weapon = { damage = 70, range = 150, reload = 1.2, speed = 600, splash = 40, targets = { land = true, sea = true } },
    cost = { metal = 200, energy = 0, work = 1 },
    desc = "A heavy jungle brute. Worth a lot of experience.",
  },
  colossus = {
    name = "Colossus", short = "COL", domain = "land", shape = "square", arenaOnly = true, jungle = true, boss = true,
    radius = 26, hp = 16000, speed = 45, sight = 340, xp = 900,
    weapon = { damage = 150, range = 230, reload = 1.6, speed = 520, splash = 70, targets = { land = true, sea = true } },
    cost = { metal = 1500, energy = 0, work = 1 },
    desc = "The ancient war machine in the pit. Whoever brings it down wins the Colossus Crest for their whole side.",
  },

  -- Commander Arena structures (not buildable) ------------------------
  atower = {
    name = "Defense Tower", short = "DT", domain = "building", building = true, arenaOnly = true,
    w = 2, h = 2, place = "land", hp = 2000, sight = 420,
    weapon = { damage = 75, range = 330, reload = 1.0, speed = 760, targets = { land = true, sea = true } },
    cost = { metal = 600, energy = 0, work = 1 },
    desc = "Guards a lane. Shoots creeps first, and Commanders who attack a Commander under it.",
  },
  core = {
    name = "Core", short = "CORE", domain = "building", building = true, arenaOnly = true,
    w = 4, h = 4, place = "land", hp = 5000, sight = 460,
    weapon = { damage = 130, range = 380, reload = 0.85, speed = 800, targets = { land = true, sea = true } },
    cost = { metal = 1500, energy = 0, work = 1 },
    desc = "Destroy the enemy Core to win. Heals friendly Commanders nearby.",
  },

  -- Buildings ---------------------------------------------------------
  mex = {
    name = "Metal Extractor", short = "M", domain = "building", building = true,
    w = 1, h = 1, place = "deposit", hp = 400,
    income = { metal = 2.4 },
    cost = { metal = 50, energy = 300, work = 45 },
    desc = "Build on a metal deposit. +2.4 metal per second (+3.9 on a rich deposit: gold ring in the middle, teal ring offshore).",
  },
  solar = {
    name = "Solar Collector", short = "E", domain = "building", building = true,
    w = 2, h = 2, place = "land", hp = 500,
    income = { energy = 21 },
    cost = { metal = 70, energy = 0, work = 55 },
    desc = "+21 energy per second.",
  },
  seabattery = {
    name = "Sea Battery", short = "SB", domain = "building", building = true,
    w = 2, h = 2, place = "water", hp = 1900,
    weapon = { damage = 34, range = 330, reload = 0.45, speed = 820, splash = 30, targets = { land = true, sea = true, air = true } },
    cost = { metal = 170, energy = 1100, work = 120 },
    desc = "A floating gun platform. Tougher than a Defense Tower and hits land, sea AND air. Built on water by Sea Constructors.",
  },
  -- Commander of Heroes only: the field HQ (squads are led by veteran units of their type;
  -- this old generic leader is kept for saved games and tools)
  leader = {
    name = "Squad Leader", short = "SL", domain = "land", shape = "commander", squadOnly = true,
    radius = 13, hp = 1600, speed = 72, sight = 360, regen = 2,
    weapon = { damage = 26, range = 230, reload = 0.8, speed = 600, targets = { land = true, sea = true } },
    cost = { metal = 0, energy = 0, work = 1 },
    desc = "Leads a squad. Returns at the HQ 45 seconds after falling.",
  },
  hq = {
    name = "Field HQ", short = "HQ", domain = "building", building = true, squadOnly = true,
    w = 3, h = 3, place = "land", hp = 9000, sight = 400,
    weapon = { damage = 45, range = 340, reload = 0.6, speed = 700, targets = { land = true, sea = true, air = true } },
    cost = { metal = 0, energy = 0, work = 1 },
    desc = "Your base. Units near it heal fast, fallen squad members are replaced here (faster the more points you hold) and leaders return (45s). If it falls, you lose.",
  },
  -- Metal Alert modifier only: the ore truck and the refinery it delivers to
  oretruck = {
    name = "Ore Truck", short = "T", domain = "land", shape = "square", convoyOnly = true, truck = true,
    radius = 11, hp = 450, speed = 78, sight = 220,
    cost = { metal = 0, energy = 0, work = 1 },
    desc = "Hauls metal from its extractor to your Refinery by itself. Lose it and the extractor needs a minute to roll out a new one.",
  },
  powercore = {
    name = "Power Core", short = "PC", domain = "building", building = true, coreOnly = true,
    w = 2, h = 2, place = "core", hp = 2400, sight = 1100, -- (a tall tower: whoever holds it sees the whole middle)
    income = { metal = 10, energy = 150 },
    -- (slow to raise - about a minute for one constructor - so taking it is a commitment, and
    -- it falls about as fast as it went up)
    cost = { metal = 200, energy = 900, work = 400 },
    desc = "Only on the Power Core node in the middle of the map: +10 metal and +150 energy a second - about four extractors' worth. It's a tall tower that sees 1100 around it, so your artillery and battleships can hit anything in the middle. Whoever holds the centre runs two fronts.",
  },
  refinery = {
    name = "Refinery", short = "RF", domain = "building", building = true, convoyOnly = true,
    w = 3, h = 3, place = "land", hp = 2400,
    storage = { metal = 1000, energy = 0 },
    cost = { metal = 250, energy = 1500, work = 200 },
    desc = "Metal Alert: ore trucks bring your extractors' metal here. No refinery, no metal.",
  },
  tidal = {
    name = "Tidal Generator", short = "TG", domain = "building", building = true,
    w = 2, h = 2, place = "water", hp = 450,
    income = { energy = 36 },
    cost = { metal = 80, energy = 0, work = 60 },
    desc = "+36 energy per second. Must be built on water (Sea Constructor).",
  },
  storage = {
    name = "Storage", short = "S", domain = "building", building = true,
    w = 2, h = 2, place = "land", hp = 800,
    storage = { metal = 1500, energy = 6000 },
    cost = { metal = 90, energy = 400, work = 60 },
    desc = "+1500 metal and +6000 energy storage.",
  },
  landfac = {
    name = "Vehicle Plant", short = "VP", domain = "building", building = true,
    w = 3, h = 3, place = "land", hp = 2400, factory = true, buildPower = 10,
    builds = { "builder", "scout", "tank", "artillery", "flak" },
    cost = { metal = 280, energy = 900, work = 190 },
    desc = "Builds land units.",
  },
  airfac = {
    name = "Aircraft Plant", short = "AP", domain = "building", building = true,
    w = 3, h = 3, place = "land", hp = 2000, factory = true, buildPower = 10,
    builds = { "fighter", "bomber", "gunship" },
    cost = { metal = 340, energy = 1600, work = 240 },
    desc = "Builds aircraft.",
  },
  shipyard = {
    name = "Shipyard", short = "SY", domain = "building", building = true,
    w = 3, h = 3, place = "water", hp = 2400, factory = true, buildPower = 10,
    builds = { "seabuilder", "boat", "destroyer", "sub", "battleship" },
    cost = { metal = 280, energy = 900, work = 190 },
    desc = "Builds ships. Must be placed on water.",
  },
  turret = {
    name = "Defense Tower", short = "T", domain = "building", building = true,
    w = 1, h = 1, place = "land", hp = 1600,
    weapon = { damage = 30, range = 300, reload = 0.5, speed = 650, targets = { land = true, sea = true } },
    -- and a flak mount on top: its own gun, so it never stops shooting tanks to shoot planes
    aaWeapon = { damage = 26, range = 320, reload = 0.6, speed = 900, splash = 34, targets = { air = true } },
    antiCommander = true, -- (x2.5 against Commanders, see D.TOWER_VS_COMMANDER)
    cost = { metal = 95, energy = 750, work = 78 },
    desc = "Defensive tower: a gun for land units and ships, and a flak mount for aircraft. Hits Commanders 2.5x as hard: a Commander needs support to take a base with towers, and a hurt one is safe under its own.",
  },
  basetower = {
    -- (Annihilation) the two towers the drop pod sets down at the start point: a better tower
    -- than you can build, so a Commander who has to run home early isn't simply chased down
    -- and killed there - the first retreat shouldn't end the game. Not buildable.
    name = "Garrison Tower", short = "G", domain = "building", building = true,
    w = 1, h = 1, place = "land", hp = 2000, sight = 420,
    weapon = { damage = 38, range = 350, reload = 0.5, speed = 700, targets = { land = true, sea = true } },
    aaWeapon = { damage = 32, range = 370, reload = 0.55, speed = 950, splash = 38, targets = { air = true } },
    antiCommander = true,
    cost = { metal = 150, energy = 1000, work = 1 },
    desc = "Set down by the drop pod at your start point: tougher, longer-ranged and harder-hitting than a Defense Tower, with a flak mount. It can't be built - it's there so a Commander who flees home early has somewhere safe to stand.",
  },
  aaturret = {
    -- (retired: the Defense Tower does both now. Kept so older saves and tools still load)
    name = "AA Tower", short = "A", domain = "building", building = true,
    w = 1, h = 1, place = "land", hp = 900,
    weapon = { damage = 34, range = 340, reload = 0.5, speed = 900, splash = 38, targets = { air = true } },
    cost = { metal = 95, energy = 750, work = 80 },
    desc = "Defensive tower against aircraft.",
  },
}

-- Commander Craft (Warcraft-style mode): its own units, buildings, research and races
require("src.craft_defs")(D)

-- Towers stop Commanders (Annihilation 0.9): Defense Towers hit a Commander 2.5x as hard, so a
-- Commander has to come with support to crack a defended base - and a hurt Commander, or units
-- that fled home, are safe under their towers. Other buildings don't shoot; towers are cheap.
D.TOWER_VS_COMMANDER = 2.5
-- what Scouts raid: they hit these 1.75x as hard in Annihilation (see W:damage)
D.RAID_TARGETS = { builder = true, seabuilder = true, mex = true, solar = true, tidal = true }

-- Annihilation only: health multipliers for units, buildings and the Commander (Commander of
-- Heroes uses the same units at their plain numbers). Tuned for ~12-minute games on a medium map
-- xpf: unit veterancy speed (xp per level = hp x xpf x ...); lead: share of what his army kills
-- within leadR that the Commander earns as XP; cthr: scales his level thresholds
-- (tested AI vs AI on a medium map with some water: ~11.5-minute games, first fighting ~2:05, a
-- level-5 Commander in about two games of three, a General in nearly every game)
D.RTS_TUNE = { unithp = 2, bldhp = 2, cmdhp = 1.5, xpf = 0.45, lead = 0.35, leadR = 600, cthr = 1, homeArmor = 0, dropTowers = 2, splashXp = 0.4, repairCost = 0.4, shipStartLevel = 1, shipXp = 1.0, xpMinHp = 300, homeRegen = 35, decayAfter = 8, decayTime = 15,
  lvlDmg = 0.10, lvlRof = 0.05 } -- (veterancy per level in Annihilation: +10% damage, +5% fire rate, +10% health - no heal on ranking up)

-- Fill in derived fields
for key, d in pairs(D.units) do
  d.key = key
  if d.building then
    d.radius = math.max(d.w, d.h) * D.TILE * 0.5
    d.sight = d.sight or (d.weapon and d.weapon.range + 60 or 240)
  end
  if d.weapon then
    d.weapon.minRange = d.weapon.minRange or 0
    d.weapon.splash = d.weapon.splash or 0
  end
  if d.aaWeapon then
    d.aaWeapon.minRange = d.aaWeapon.minRange or 0
    d.aaWeapon.splash = d.aaWeapon.splash or 0
  end
end

-- Which weapon target flag hits which domain
function D.canHit(weapon, targetDomain)
  if targetDomain == "building" then return weapon.targets.land end
  return weapon.targets[targetDomain] == true
end

D.hotkeys = { "q", "w", "e", "r", "t", "y", "u", "i", "o" }

D.teamColor = {
  [0] = { 0.72, 0.42, 1.00 },  -- neutral alien tech / undecided drop crews
  [-1] = { 0.62, 0.52, 0.30 }, -- marauders (drop crews that attacked)
  [1] = { 0.30, 0.62, 1.00 },
  [2] = { 1.00, 0.34, 0.28 },
  [3] = { 0.35, 0.85, 0.40 },
  [4] = { 1.00, 0.78, 0.22 },
  [5] = { 0.20, 0.85, 0.80 },
  [6] = { 1.00, 0.48, 0.78 },
  [7] = { 0.62, 0.45, 1.00 },
  [8] = { 1.00, 0.58, 0.20 },
  [9] = { 0.92, 0.92, 0.95 },
  [10] = { 0.62, 0.40, 0.25 },
}
D.teamName = { "Blue", "Red", "Green", "Gold", "Teal", "Pink", "Violet", "Orange", "White", "Brown", [0] = "Neutral", [-1] = "Marauders" }
-- Groovy modifier palette (60s/70s): turquoise, hot pink, lime, tangerine
D.groovyColor = {
  [-1] = { 0.95, 0.95, 0.30 },
  [0] = { 0.85, 0.35, 1.00 },
  [1] = { 0.10, 0.88, 0.85 },
  [2] = { 1.00, 0.22, 0.68 },
  [3] = { 0.62, 1.00, 0.18 },
  [4] = { 1.00, 0.58, 0.08 },
}

-- AI strength by level 1..10 (5 matches the original "Normal")
function D.aiLevel(n)
  n = math.max(1, math.min(10, n or 5))
  local income = n <= 5 and (0.6 + 0.1 * (n - 1)) or (1.0 + 0.12 * (n - 5))
  return {
    level = n,
    income = income,
    think = math.max(0.4, 2.4 - 0.25 * (n - 1)),
    waveBase = math.max(5, math.floor(11 - 0.75 * (n - 1) + 0.5)),
    waveGrow = 1 + math.floor(n / 4),
    firstWave = math.max(90, 540 - 75 * (n - 1)),
    maxFactories = 2 + math.floor(n / 2),
    turrets = 1 + math.floor(n / 3) + (n >= 5 and 1 or 0),
    builderBonus = n >= 7 and 1 or 0,
    retreat = n >= 4,          -- pulls badly damaged units home
    raids = n >= 6,            -- occasional harassment of outlying extractors
  }
end

-- v2's income by the level you pick: it plays with a bigger economy than its level (it's built
-- to out-earn you a little), in even steps - no cliff between 6 and 7
D.V2_INCOME = { 0.8, 0.9, 1.0, 1.12, 1.24, 1.30, 1.38, 1.46, 1.55, 1.64 }

-- AI personalities, independent of strength. Multipliers adjust the level's values.
D.profiles = {
  { key = "Balanced",   desc = "Plays a bit of everything.", hunters = 2, huntersFrom = 300, huntersChance = 0.5 },
  { key = "Aggressive", desc = "Rushes early and keeps the pressure on.",
    firstWaveMul = 0.55, waveMul = 0.7, turretMul = 0.3, expandMul = 0.8, hunters = 3, huntersFrom = 150,
    weights = { tank = 1.4, scout = 1.6, artillery = 0.5 } },
  { key = "Turtle",     desc = "Rings its base and outposts with towers, parks battleships in its harbor, attacks late with big waves.", commander = "cautious",
    firstWaveMul = 1.7, waveMul = 1.6, turretMul = 3, turretBonus = 2, aaBonus = 2, expandMul = 1.0, fortify = true, fortifyFrom = 140, harbor = true,
    weights = { artillery = 2.2, flak = 1.5, destroyer = 1.5 } },
  { key = "Boomer",     desc = "Grabs the whole map's metal, then floods you.",
    firstWaveMul = 1.5, waveMul = 1.5, expandMul = 1.8, builderBonus = 2, factoryEcoMul = 0.75 },
  { key = "Air",        desc = "Rules the skies.", airFirst = true, factoryAirShare = 0.75,
    weights = { fighter = 1.3, bomber = 1.5, gunship = 1.5, flak = 0.5 } },
  { key = "Naval",      desc = "Builds a navy wherever there is water.", navalFirst = true,
    weights = { destroyer = 1.5, sub = 1.3, boat = 1.3 } },
  { key = "Raider",     desc = "Constant hit-and-run attacks on your extractors.", raidEvery = 50, hunters = 4, huntersFrom = 120,
    weights = { scout = 2.5, gunship = 1.6, boat = 1.4 } },
  { key = "Warlord",    desc = "Its Commander leads from the front, hunts for kills and nukes early.", commander = "aggressive",
    firstWaveMul = 0.8, builderBonus = 1, hunters = 3, huntersFrom = 210, weights = { tank = 1.3, artillery = 1.2 } },
  { key = "Random",     desc = "One of the above, chosen secretly." },
}
function D.profile(key)
  for _, p in ipairs(D.profiles) do if p.key == key then return p end end
  return D.profiles[1]
end

return D

-- Commander progression: levels from his own kills, a roguelike upgrade pick
-- (2 random choices from 20) at levels 1-4, and a Nuke at level 5. In long games he keeps
-- going: every level after 5 adds another nuke, each level a good deal harder to reach than the
-- last. Nukes don't recharge - they stockpile, one per level from 5 up.
local C = {}

-- Commander XP = metal value of everything he personally destroys (cumulative per level)
C.THRESHOLDS = { 300, 820, 1650, 2850, 4500, 9000, 16000, 26000, 40000, 60000 }
C.MAX_LEVEL = 10
C.NUKE_LEVEL = 5
C.NUKE_RADIUS = 280
-- (no recharge: level 5 gives one nuke and every level after gives another; they stockpile)
C.NUKE_SPEED = 420         -- missile speed (it's a long, visible flight)

-- Each upgrade sets fields in cmd.mods (read by the world) or does something once.
C.upgrades = {
  { key = "hull",      name = "Reinforced Hull",    desc = "+40% max health.",
    apply = function(w, e) e.mods.hp = (e.mods.hp or 1) * 1.4; local old = e.maxhp; e.maxhp = math.floor(e.def.hp * e.mods.hp * (e.hpMul or 1)); e.hp = e.hp + (e.maxhp - old) end },
  { key = "regen",     name = "Nano Regeneration",  desc = "Repairs himself 25 HP per second, even in combat.",
    apply = function(w, e) e.mods.regen = 25 end },
  { key = "cannon",    name = "Heavy Cannon",       desc = "+60% weapon damage.",
    apply = function(w, e) e.mods.dmg = (e.mods.dmg or 1) * 1.6 end },
  { key = "loader",    name = "Rapid Loader",       desc = "Fires 50% faster.",
    apply = function(w, e) e.mods.rof = (e.mods.rof or 1) * 1.5 end },
  { key = "barrel",    name = "Long Barrel",        desc = "+35% weapon range.",
    apply = function(w, e) e.mods.range = (e.mods.range or 1) * 1.35 end },
  { key = "treads",    name = "Overdrive Treads",   desc = "+40% movement speed.",
    apply = function(w, e) e.mods.speed = (e.mods.speed or 1) * 1.4 end },
  { key = "engineer",  name = "Engineer Core",      desc = "Builds twice as fast.",
    apply = function(w, e) e.mods.build = (e.mods.build or 1) * 2 end },
  { key = "nanolathe", name = "Extended Nanolathe", desc = "+70% build reach, so he can build from safety.",
    apply = function(w, e) e.mods.buildRange = (e.mods.buildRange or 1) * 1.7 end },
  { key = "siphon",    name = "Resource Siphon",    desc = "Commander produces +4 metal and +40 energy per second.",
    apply = function(w, e) e.mods.income = { metal = 4, energy = 40 }; w.economyDirty = true end },
  { key = "storage",   name = "Mass Storage",       desc = "+1500 metal and +6000 energy storage.",
    apply = function(w, e) e.mods.storage = { metal = 1500, energy = 6000 }; w.economyDirty = true end },
  { key = "flakmount", name = "Flak Mount",         desc = "His gun can now shoot down aircraft.",
    apply = function(w, e) e.mods.hitsAir = true end },
  { key = "splash",    name = "Explosive Shells",   desc = "Shots explode, hitting everything nearby.",
    apply = function(w, e) e.mods.splash = 55 end },
  { key = "eye",       name = "Radar Eye",          desc = "+70% sight range.",
    apply = function(w, e) e.mods.sight = (e.mods.sight or 1) * 1.7 end },
  { key = "healaura",  name = "Repair Aura",        desc = "Friendly units within 300 repair 3% per second, even mid-fight.",
    apply = function(w, e) e.mods.healAura = true end },
  { key = "rally",     name = "Inspiring Presence", desc = "Friendly units within 350 deal +25% damage.",
    apply = function(w, e) e.mods.dmgAura = true end },
  { key = "shield",    name = "Shield Generator",   desc = "Takes 40% less damage.",
    apply = function(w, e) e.mods.armor = (e.mods.armor or 1) * 0.6 end },
  { key = "secondwind", name = "Second Wind",       desc = "Once: survives a killing blow at 1 HP and is invulnerable for 4 seconds.",
    apply = function(w, e) e.mods.secondWind = true end },
  { key = "recall",    name = "Emergency Recall",   desc = "Teleports home when below 25% health (every 2 minutes).",
    apply = function(w, e) e.mods.recall = true end },
  { key = "salvage",   name = "Salvager",           desc = "Anything he destroys refunds 40% of its metal cost to you.",
    apply = function(w, e) e.mods.salvage = 0.4 end },
  { key = "reinforce", name = "Reinforcements",     desc = "Four veteran tanks arrive at his side right now.",
    apply = function(w, e) w:reinforce(e) end },
  -- Commander Wars only: his three guns one step up (Mk II is as far as they go), and his dash
  { key = "cannon2", twin = true, name = "Cannon Mk II", desc = "Cannon: +40% damage, fires 20% faster, +15% range.",
    apply = function(w, e) e.twin.wl = e.twin.wl or {}; e.twin.wl.cannon = 2 end },
  { key = "flak2", twin = true, name = "Flak Mk II", desc = "Flak: bursts half again as wide, +40% damage - and they shoot down enemy shells, bombs and rockets caught in them.",
    apply = function(w, e) e.twin.wl = e.twin.wl or {}; e.twin.wl.flak = 2 end },
  { key = "rockets2", twin = true, name = "Rockets Mk II", desc = "Rockets: four to a salvo (was three), +15% damage, reloads 25% faster.",
    apply = function(w, e) e.twin.wl = e.twin.wl or {}; e.twin.wl.rockets = 2 end },
  { key = "dashcd", twin = true, name = "Afterburner", desc = "Dash recharges 40% faster.",
    apply = function(w, e) e.twin.dashCdMul = 0.6 end },
  { key = "dashlen", twin = true, name = "Long Dash", desc = "Dash carries him half again as far, and he's untouchable for longer.",
    apply = function(w, e) e.twin.dashLen = 1.5 end },
}
C.byKey = {}
for _, u in ipairs(C.upgrades) do C.byKey[u.key] = u end

-- Commander Wars: he doesn't build, only his drop pod heals him and his side runs its own
-- economy, so those cards aren't offered; others read (or work) a little differently there
-- (and the blanket damage cards give way to his guns' own Mk II cards)
C.TWIN_SKIP = { engineer = true, nanolathe = true, regen = true, storage = true, salvage = true, cannon = true, loader = true }
C.TWIN_DESC = {
  barrel = "+35% range with all three guns.",
  splash = "Cannon shells and rockets explode wider, hitting everything nearby.",
  flakmount = "Cannon and Rockets hit aircraft too.",
  recall = "Flee recharges twice as fast (1 minute) and the jump home is almost instant.",
}

-- Two random upgrades the Commander doesn't have yet (in Commander Wars: one for his guns or
-- dash, one from the rest, so the few picks he gets always include a weapon choice)
function C.offer(rng, e)
  if e.twin then
    local own, rest = {}, {}
    for _, u in ipairs(C.upgrades) do
      if not e.taken[u.key] and not C.TWIN_SKIP[u.key] then
        local card = C.TWIN_DESC[u.key] and setmetatable({ desc = C.TWIN_DESC[u.key] }, { __index = u }) or u
        if u.twin then own[#own + 1] = card else rest[#rest + 1] = card end
      end
    end
    local out = {}
    if #own > 0 then out[#out + 1] = table.remove(own, rng:random(#own)) end
    local second = #rest > 0 and rest or own
    if #second > 0 then out[#out + 1] = table.remove(second, rng:random(#second)) end
    return out
  end
  local pool = {}
  for _, u in ipairs(C.upgrades) do
    if not e.taken[u.key] and not u.twin then
      pool[#pool + 1] = u
    end
  end
  local out = {}
  for _ = 1, math.min(2, #pool) do
    local i = rng:random(#pool)
    out[#out + 1] = table.remove(pool, i)
  end
  return out
end

return C

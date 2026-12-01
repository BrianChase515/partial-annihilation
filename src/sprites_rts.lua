-- Pictures for Annihilation (and Commander of Heroes): vehicles, aircraft, ships and the base.
-- Units face +x; a unit's radius is 1, a building's half-width is 1. See sprites.lua.
return function(DEFS, K)
  local lg = K.lg

  ---------------------------------------------------------------- land

  -- Commander: a walking mech. Legs face where he walks; the torso and arm cannons aim.
  DEFS.commander = { px = 128, extent = 1.7,
    body = {
      base = function()
        for _, sy in ipairs({ -1, 1 }) do
          local y = sy * 0.46
          K.col(K.STEEL_D); K.rect("fill", -0.62, y - 0.17, 0.66, y + 0.17, 0.1)
          K.col(K.STEEL); K.rect("fill", 0.38, y - 0.21, 0.80, y + 0.21, 0.1)
          K.col(K.STEEL_D); K.rect("fill", -0.80, y - 0.19, -0.48, y + 0.19, 0.08)
          K.ink(); K.lw(0.06)
          K.rect("line", -0.62, y - 0.17, 0.66, y + 0.17, 0.1)
          K.rect("line", 0.38, y - 0.21, 0.80, y + 0.21, 0.1)
          K.rect("line", -0.80, y - 0.19, -0.48, y + 0.19, 0.08)
        end
        K.col(K.STEEL_D); K.circ("fill", 0, 0, 0.36)
      end,
    },
    turret = {
      base = function()
        for _, sy in ipairs({ -1, 1 }) do K.barrel(0.05, 1.5, sy * 0.78, 0.1) end
      end,
      team = function()
        for _, sy in ipairs({ -1, 1 }) do
          local y = sy * 0.72
          K.grey(0.80); K.rect("fill", -0.36, y - 0.24, 0.46, y + 0.24, 0.12)
          K.grey(1.0); K.rect("fill", -0.28, y - 0.15, 0.36, y + 0.02, 0.08)
          K.ink(); K.lw(0.06); K.rect("line", -0.36, y - 0.24, 0.46, y + 0.24, 0.12)
        end
        local hex = K.hex(0, 0, 0.62)
        K.grey(0.72); lg.polygon("fill", hex)
        K.grey(1.0); K.circ("fill", 0.02, -0.04, 0.44)
        K.ink(); K.lw(0.07); lg.polygon("line", hex)
      end,
      top = function()
        -- gold trim says Commander at a glance, like the classic frame
        K.col(K.GOLD); K.lw(0.07); K.circ("line", 0.02, -0.04, 0.44)
        K.canopy(0.24, 0, 0.22, 0.17)
        K.ink(); K.lw(0.05); lg.line(-0.30, -0.22, -0.70, -0.44)
        K.light(-0.70, -0.44, 0.06)
      end,
    },
  }

  -- Squad Leader (Commander of Heroes): a lighter scout mech with a command antenna
  DEFS.leader = { px = 128, extent = 1.7,
    body = {
      base = function()
        for _, sy in ipairs({ -1, 1 }) do
          local y = sy * 0.42
          K.col(K.STEEL_D); K.rect("fill", -0.55, y - 0.14, 0.62, y + 0.14, 0.08)
          K.col(K.STEEL); K.rect("fill", 0.36, y - 0.18, 0.72, y + 0.18, 0.08)
          K.ink(); K.lw(0.055); K.rect("line", -0.55, y - 0.14, 0.62, y + 0.14, 0.08); K.rect("line", 0.36, y - 0.18, 0.72, y + 0.18, 0.08)
        end
      end,
    },
    turret = {
      base = function() K.barrel(0.1, 1.35, 0.62, 0.09) end,
      team = function()
        local p = { -0.55, -0.45, 0.35, -0.55, 0.62, -0.2, 0.62, 0.2, 0.35, 0.55, -0.55, 0.45 }
        K.hull(p, { 0.35, -0.55, 0.62, -0.2, 0.62, 0.2, 0.35, 0.55 })
        K.grey(0.6); K.rect("fill", -0.5, -0.3, -0.2, 0.3, 0.05)
      end,
      top = function()
        K.canopy(0.28, 0, 0.18, 0.14)
        K.col(K.GOLD); K.lw(0.05); lg.line(-0.35, 0.1, -0.35, 0.35)
        K.ink(); K.lw(0.04); lg.line(-0.35, -0.2, -0.9, -0.55); K.light(-0.9, -0.55, 0.06, K.GOLD)
      end,
    },
  }

  -- Constructor: a wheeled builder with a nano-lathe crane arm
  DEFS.builder = { px = 128, extent = 1.6,
    body = {
      base = function() K.wheels({ -0.55, 0.0, 0.55 }, 0.68, 0.17, 0.12) end,
      team = function()
        K.hull({ -0.85, -0.58, 0.75, -0.58, 0.9, -0.4, 0.9, 0.4, 0.75, 0.58, -0.85, 0.58 },
          { 0.45, -0.58, 0.75, -0.58, 0.9, -0.4, 0.9, 0.4, 0.75, 0.58, 0.45, 0.58 })
        K.vents(-0.78, -0.4, -0.45, 0.4, 3)
      end,
      top = function()
        K.canopy(0.62, 0, 0.14, 0.3)
        -- the crane: a hazard-yellow arm with a glowing emitter
        K.col(K.HAZARD); K.lw(0.16); lg.line(-0.2, 0.0, 0.55, -0.15)
        K.ink(); K.lw(0.03); lg.line(-0.2, -0.08, 0.55, -0.23); lg.line(-0.2, 0.08, 0.55, -0.07)
        K.col(K.STEEL_D); K.circ("fill", -0.2, 0, 0.17)
        K.rgb(0.35, 1, 0.5); K.circ("fill", 0.6, -0.15, 0.1)
        K.rgb(0.7, 1, 0.8, 0.6); K.circ("fill", 0.6, -0.15, 0.17)
      end,
    },
  }

  -- Scout: a fast four-wheeled buggy with a light gun
  DEFS.scout = { px = 96, extent = 1.6,
    body = {
      base = function() K.wheels({ -0.55, 0.6 }, 0.7, 0.22, 0.14) end,
      team = function()
        K.hull({ -0.8, -0.5, 0.55, -0.5, 1.0, -0.18, 1.0, 0.18, 0.55, 0.5, -0.8, 0.5 },
          { 0.55, -0.5, 1.0, -0.18, 1.0, 0.18, 0.55, 0.5 })
      end,
      top = function()
        K.col(K.STEEL_D); K.lw(0.08); lg.line(-0.25, -0.5, -0.25, 0.5)
        K.canopy(0.3, 0, 0.16, 0.25)
      end,
    },
    turret = {
      base = function() K.barrel(-0.2, 0.95, 0, 0.06, false) end,
      team = function() K.disc(-0.25, 0, 0.24) end,
    },
  }

  -- Tank: tracks and a sloped hull, with a turret that turns to aim
  DEFS.tank = { px = 128, extent = 1.7,
    body = {
      base = function() K.tracks(-1.08, 1.08, 0.56, 1.0) end,
      team = function()
        K.hull({ -0.92, -0.62, 0.70, -0.62, 0.98, -0.36, 0.98, 0.36, 0.70, 0.62, -0.92, 0.62 },
          { 0.70, -0.62, 0.98, -0.36, 0.98, 0.36, 0.70, 0.62 })
        K.vents(-0.86, -0.42, -0.50, 0.42, 4)
      end,
    },
    turret = {
      base = function() K.barrel(0.30, 1.6, 0, 0.085) end,
      team = function() K.disc(-0.05, 0, 0.47); K.hatch(-0.20, 0.17, 0.13) end,
    },
  }

  -- Artillery: a wheeled truck howitzer - eight wheels, a cab up front, stabilizer legs braced out
  -- to the sides, a rack of shells, and a very long gun behind an angled shield. (Nothing like the
  -- tank's tracks and round turret, so the two read apart at a glance.)
  DEFS.artillery = { px = 128, extent = 2.1,
    body = {
      base = function()
        K.wheels({ -0.95, -0.5, 0.35, 0.8 }, 0.62, 0.19, 0.13)
        -- stabilizer legs, braced out from the back
        for _, sy in ipairs({ -1, 1 }) do
          K.col(K.STEEL_D); K.lw(0.1); lg.line(-0.6, sy * 0.5, -1.05, sy * 1.2)
          K.col(K.HAZARD); K.rect("fill", -1.2, sy * 1.2 - 0.12, -0.9, sy * 1.2 + 0.12, 0.03)
          K.ink(); K.lw(0.03); K.rect("line", -1.2, sy * 1.2 - 0.12, -0.9, sy * 1.2 + 0.12, 0.03)
        end
      end,
      team = function()
        -- a long, narrow chassis and a cab at the front
        K.grey(0.78); K.rect("fill", -1.15, -0.5, 0.62, 0.5, 0.05)
        K.ink(); K.lw(0.06); K.rect("line", -1.15, -0.5, 0.62, 0.5, 0.05)
        K.grey(1.0); K.rect("fill", 0.62, -0.44, 1.12, 0.44, 0.1)
        K.ink(); K.lw(0.06); K.rect("line", 0.62, -0.44, 1.12, 0.44, 0.1)
      end,
      top = function()
        K.canopy(0.98, 0, 0.11, 0.33)
        -- shell rack along the side
        for i = 0, 4 do
          local x = 0.0 + i * 0.11
          K.col(K.GOLD); K.rect("fill", x, 0.3, x + 0.08, 0.46, 0.02)
          K.col(K.GOLD_D); K.rect("fill", x, 0.3, x + 0.08, 0.34)
        end
      end,
    },
    turret = {
      base = function()
        -- the long gun, with a recoil sleeve and a big muzzle brake
        K.col(K.STEEL); K.rect("fill", -0.2, -0.11, 1.95, 0.11)
        K.col(K.STEEL_D); K.rect("fill", -0.2, -0.14, 0.45, 0.14, 0.03)
        K.col(K.STEEL_D); K.rect("fill", 1.75, -0.17, 2.05, 0.17, 0.03)
        K.ink(); K.lw(0.04); K.rect("line", -0.2, -0.11, 1.95, 0.11); K.rect("line", 1.75, -0.17, 2.05, 0.17, 0.03)
        lg.line(1.85, -0.17, 1.85, 0.17); lg.line(1.95, -0.17, 1.95, 0.17)
      end,
      team = function()
        -- a turntable mount behind an angled gun shield
        K.grey(0.7); K.circ("fill", -0.45, 0, 0.44)
        K.ink(); K.lw(0.05); K.circ("line", -0.45, 0, 0.44)
        local sh = { 0.3, -0.55, 0.55, -0.34, 0.55, 0.34, 0.3, 0.55, 0.1, 0.38, 0.1, -0.38 }
        K.grey(1.0); lg.polygon("fill", sh)
        K.ink(); K.lw(0.05); lg.polygon("line", sh)
      end,
    },
  }

  -- Flak Truck: a six-wheeled truck with twin anti-air cannons
  DEFS.flak = { px = 128, extent = 1.6,
    body = {
      base = function() K.wheels({ -0.6, -0.1, 0.6 }, 0.62, 0.16, 0.12) end,
      team = function()
        K.grey(0.82); K.rect("fill", -0.9, -0.52, 0.45, 0.52, 0.05)
        K.grey(1.0); K.rect("fill", 0.5, -0.45, 0.95, 0.45, 0.1)
        K.ink(); K.lw(0.06); K.rect("line", -0.9, -0.52, 0.45, 0.52, 0.05); K.rect("line", 0.5, -0.45, 0.95, 0.45, 0.1)
      end,
      top = function() K.canopy(0.78, 0, 0.12, 0.3) end,
    },
    turret = {
      base = function() K.barrel(-0.2, 1.15, -0.14, 0.055); K.barrel(-0.2, 1.15, 0.14, 0.055) end,
      team = function()
        K.grey(0.9); K.ell("fill", -0.3, 0, 0.32, 0.36)
        K.ink(); K.lw(0.06); K.ell("line", -0.3, 0, 0.32, 0.36)
      end,
      top = function() K.col(K.GLASS_D); K.rect("fill", -0.45, -0.12, -0.25, 0.12) end,
    },
  }

  -- Ore Truck: a hauler with an open bin full of ore
  DEFS.oretruck = { px = 128, extent = 1.6,
    body = {
      base = function()
        K.wheels({ -0.6, -0.15, 0.62 }, 0.62, 0.16, 0.12)
        -- ore in the bin
        K.rgb(0.75, 0.45, 0.2); K.rect("fill", -0.82, -0.42, 0.25, 0.42)
        for i = 0, 9 do
          K.rgb(0.55 + (i % 3) * 0.12, 0.35 + (i % 2) * 0.1, 0.15)
          K.circ("fill", -0.72 + (i % 5) * 0.22, -0.2 + math.floor(i / 5) * 0.38, 0.11)
        end
      end,
      team = function()
        K.grey(0.75); K.lw(0.12); K.rect("line", -0.88, -0.48, 0.31, 0.48, 0.04)
        K.ink(); K.lw(0.04); K.rect("line", -0.94, -0.54, 0.37, 0.54, 0.05)
        K.grey(1.0); K.rect("fill", 0.42, -0.46, 0.95, 0.46, 0.1)
        K.ink(); K.lw(0.06); K.rect("line", 0.42, -0.46, 0.95, 0.46, 0.1)
      end,
      top = function() K.canopy(0.76, 0, 0.13, 0.32) end,
    },
  }

  ---------------------------------------------------------------- air

  -- Fighter: a swept delta jet
  DEFS.fighter = { px = 96, extent = 1.6,
    body = {
      base = function()
        K.rgb(1, 0.6, 0.2, 0.9); K.ell("fill", -0.98, -0.12, 0.12, 0.07); K.ell("fill", -0.98, 0.12, 0.12, 0.07)
      end,
      team = function()
        local w = { 1.25, 0, 0.2, -0.22, -0.35, -1.0, -0.62, -1.0, -0.6, -0.25, -0.95, -0.5, -0.95, 0.5, -0.6, 0.25, -0.62, 1.0, -0.35, 1.0, 0.2, 0.22 }
        K.grey(0.85); lg.polygon("fill", w)
        K.grey(1.0); lg.polygon("fill", 1.25, 0, 0.2, -0.22, -0.9, -0.12, -0.9, 0.12, 0.2, 0.22)
        K.grey(0.6); K.lw(0.04); lg.line(-0.2, -0.3, -0.45, -0.9); lg.line(-0.2, 0.3, -0.45, 0.9)
        K.ink(); K.lw(0.06); lg.polygon("line", w)
      end,
      top = function() K.canopy(0.5, 0, 0.26, 0.1) end,
    },
  }

  -- Bomber: a broad flying wing with four engines
  DEFS.bomber = { px = 128, extent = 1.7,
    body = {
      base = function()
        for _, y in ipairs({ -0.75, -0.38, 0.38, 0.75 }) do
          K.col(K.STEEL_D); K.rect("fill", -0.35, y - 0.1, 0.25, y + 0.1, 0.05)
          K.rgb(1, 0.6, 0.2, 0.9); K.ell("fill", -0.42, y, 0.1, 0.06)
        end
      end,
      team = function()
        local w = { 0.95, 0, 0.55, -0.3, -0.05, -1.45, -0.4, -1.45, -0.55, -0.5, -0.75, -0.25, -0.75, 0.25, -0.55, 0.5, -0.4, 1.45, -0.05, 1.45, 0.55, 0.3 }
        K.grey(0.8); lg.polygon("fill", w)
        K.grey(1.0); lg.polygon("fill", 0.95, 0, 0.55, -0.3, -0.7, -0.2, -0.7, 0.2, 0.55, 0.3)
        K.ink(); K.lw(0.06); lg.polygon("line", w)
        K.ink(); K.lw(0.035)
        for _, y in ipairs({ -0.75, -0.38, 0.38, 0.75 }) do K.rect("line", -0.35, y - 0.1, 0.25, y + 0.1, 0.05) end
      end,
      top = function()
        K.canopy(0.55, 0, 0.2, 0.12)
        K.rgb(0.1, 0.1, 0.12); K.rect("fill", -0.4, -0.12, 0.1, 0.12, 0.03)
      end,
    },
  }

  -- Gunship: a helicopter; the rotor is a translucent blur
  DEFS.gunship = { px = 128, extent = 1.7,
    body = {
      base = function()
        K.col(K.STEEL_D); K.rect("fill", 0.3, -0.62, 0.75, -0.42); K.rect("fill", 0.3, 0.42, 0.75, 0.62)
        K.ink(); K.lw(0.04); K.rect("line", 0.3, -0.62, 0.75, -0.42); K.rect("line", 0.3, 0.42, 0.75, 0.62)
      end,
      team = function()
        K.grey(0.85); K.ell("fill", 0.1, 0, 0.75, 0.4)
        K.grey(0.75); K.rect("fill", -1.35, -0.1, -0.4, 0.1)
        K.grey(1.0); K.rect("fill", -1.45, -0.35, -1.25, 0.35, 0.05)
        K.ink(); K.lw(0.06); K.ell("line", 0.1, 0, 0.75, 0.4); K.rect("line", -1.35, -0.1, -0.4, 0.1); K.rect("line", -1.45, -0.35, -1.25, 0.35, 0.05)
      end,
      top = function()
        K.canopy(0.55, 0, 0.25, 0.22)
        -- (faint, so the team colour underneath still reads)
        K.rgb(0.85, 0.88, 0.92, 0.07); K.circ("fill", 0.05, 0, 1.25)
        K.rgb(0.85, 0.88, 0.92, 0.25); K.lw(0.03); K.circ("line", 0.05, 0, 1.25)
        K.rgb(0.2, 0.2, 0.24, 0.4); K.lw(0.06)
        lg.line(-1.15, -0.45, 1.25, 0.45); lg.line(-0.45, 1.15, 0.55, -1.15)
        K.col(K.STEEL_D); K.circ("fill", 0.05, 0, 0.12)
      end,
    },
  }

  ---------------------------------------------------------------- sea

  local function shipHull(len, beam, stern)
    local p = { len, 0, len * 0.55, -beam, -stern, -beam * 0.92, -stern - 0.06, 0, -stern, beam * 0.92, len * 0.55, beam }
    K.grey(0.8); lg.polygon("fill", p)
    K.grey(1.0); lg.polygon("fill", len, 0, len * 0.55, -beam * 0.7, len * 0.55, beam * 0.7)
    K.ink(); K.lw(0.06); lg.polygon("line", p)
  end
  local function wake(len)
    K.rgb(1, 1, 1, 0.35); K.lw(0.06)
    lg.line(-len, -0.25, -len - 0.35, -0.38); lg.line(-len, 0.25, -len - 0.35, 0.38)
  end

  DEFS.boat = { px = 96, extent = 1.6,
    body = {
      base = wake and function() wake(1.0) end,
      team = function() shipHull(1.45, 0.5, 1.0) end,
      top = function()
        K.col(K.STEEL_L); K.rect("fill", -0.55, -0.26, 0.15, 0.26, 0.05)
        K.col(K.GLASS_D); K.rect("fill", 0.05, -0.2, 0.15, 0.2)
        K.ink(); K.lw(0.04); K.rect("line", -0.55, -0.26, 0.15, 0.26, 0.05)
      end,
    },
    turret = {
      base = function() K.barrel(0.55, 1.35, 0, 0.06, false) end,
      top = function() K.col(K.STEEL); K.circ("fill", 0.6, 0, 0.17); K.ink(); K.lw(0.04); K.circ("line", 0.6, 0, 0.17) end,
    },
  }

  DEFS.seabuilder = { px = 96, extent = 1.6,
    body = {
      base = function() wake(1.0) end,
      team = function() shipHull(1.35, 0.6, 1.0) end,
      top = function()
        K.col(K.STEEL_L); K.rect("fill", -0.85, -0.35, -0.3, 0.35, 0.05)
        K.ink(); K.lw(0.04); K.rect("line", -0.85, -0.35, -0.3, 0.35, 0.05)
        K.col(K.HAZARD); K.lw(0.14); lg.line(-0.1, 0, 0.75, -0.2)
        K.col(K.STEEL_D); K.circ("fill", -0.1, 0, 0.15)
        K.rgb(0.35, 1, 0.5); K.circ("fill", 0.8, -0.2, 0.1)
        K.rgb(0.7, 1, 0.8, 0.6); K.circ("fill", 0.8, -0.2, 0.17)
      end,
    },
  }

  DEFS.destroyer = { px = 128, extent = 1.65,
    body = {
      base = function() wake(1.05) end,
      team = function() shipHull(1.55, 0.48, 1.05) end,
      top = function()
        K.col(K.STEEL_L); K.rect("fill", -0.55, -0.24, 0.25, 0.24, 0.05)
        K.col(K.STEEL); K.rect("fill", -0.4, -0.15, 0.05, 0.15, 0.03)
        K.col(K.GLASS_D); K.rect("fill", 0.15, -0.18, 0.25, 0.18)
        K.ink(); K.lw(0.04); K.rect("line", -0.55, -0.24, 0.25, 0.24, 0.05)
        K.col(K.STEEL_D); K.circ("fill", -0.75, 0, 0.12)
      end,
    },
    turret = {
      base = function() K.barrel(0.7, 1.45, -0.06, 0.045, false); K.barrel(0.7, 1.45, 0.06, 0.045, false) end,
      top = function() K.col(K.STEEL); K.circ("fill", 0.72, 0, 0.18); K.ink(); K.lw(0.04); K.circ("line", 0.72, 0, 0.18) end,
    },
  }

  DEFS.battleship = { px = 192, extent = 1.75,
    body = {
      base = function() wake(1.4) end,
      team = function()
        local p = { 1.7, 0, 1.25, -0.62, -1.2, -0.68, -1.45, -0.35, -1.45, 0.35, -1.2, 0.68, 1.25, 0.62 }
        K.grey(0.78); lg.polygon("fill", p)
        K.grey(0.95); lg.polygon("fill", 1.7, 0, 1.25, -0.45, -1.1, -0.48, -1.1, 0.48, 1.25, 0.45)
        K.ink(); K.lw(0.05); lg.polygon("line", p)
      end,
      top = function()
        -- bridge, funnel and two big turrets fore and aft
        K.col(K.STEEL_L); K.rect("fill", -0.35, -0.3, 0.35, 0.3, 0.05)
        K.col(K.GLASS_D); K.rect("fill", 0.25, -0.24, 0.33, 0.24)
        K.col(K.STEEL_D); K.ell("fill", -0.55, 0, 0.16, 0.12)
        K.ink(); K.lw(0.035); K.rect("line", -0.35, -0.3, 0.35, 0.3, 0.05)
        for _, tx in ipairs({ 0.85, -0.95 }) do
          local dir = tx > 0 and 1 or -1
          K.barrel(tx, tx + dir * 0.6 + (dir < 0 and 0 or 0), -0.08, 0.04, false)
          K.barrel(tx, tx + dir * 0.6, 0.08, 0.04, false)
          K.col(K.STEEL); K.circ("fill", tx, 0, 0.22)
          K.col(K.STEEL_L); K.circ("fill", tx - 0.03, -0.04, 0.12)
          K.ink(); K.lw(0.035); K.circ("line", tx, 0, 0.22)
        end
      end,
    },
  }

  DEFS.sub = { px = 96, extent = 1.6,
    body = {
      team = function()
        K.grey(0.75); K.ell("fill", 0, 0, 1.35, 0.42)
        K.grey(0.95); K.ell("fill", 0.15, -0.05, 1.0, 0.25)
        K.ink(); K.lw(0.06); K.ell("line", 0, 0, 1.35, 0.42)
      end,
      top = function()
        K.col(K.STEEL_D); K.ell("fill", 0.25, 0, 0.32, 0.16)
        K.ink(); K.lw(0.04); K.ell("line", 0.25, 0, 0.32, 0.16)
        K.col(K.STEEL_D); K.rect("fill", -1.4, -0.32, -1.2, 0.32)
      end,
    },
  }

  ---------------------------------------------------------------- buildings

  -- Metal Extractor (1x1): a drill rig on an octagonal pad
  DEFS.mex = { px = 96, extent = 1.0, building = true,
    body = {
      base = function()
        K.col(K.CONCRETE); lg.polygon("fill", K.ngon(0, 0, 0.98, 8, math.pi / 8))
        K.ink(); K.lw(0.04); lg.polygon("line", K.ngon(0, 0, 0.98, 8, math.pi / 8))
      end,
      team = function()
        K.grey(0.85); K.circ("fill", 0, 0, 0.7)
        K.ink(); K.lw(0.05); K.circ("line", 0, 0, 0.7)
        K.grey(0.6); for k = 0, 3 do lg.push(); lg.rotate(k * math.pi / 2 + math.pi / 4); K.rect("fill", 0.45, -0.1, 0.9, 0.1); lg.pop() end
      end,
      top = function()
        K.col(K.STEEL_D); K.circ("fill", 0, 0, 0.4)
        K.col(K.GOLD); for k = 0, 5 do local a = k * math.pi / 3; lg.polygon("fill", 0, 0, math.cos(a) * 0.36, math.sin(a) * 0.36, math.cos(a + 0.5) * 0.36, math.sin(a + 0.5) * 0.36) end
        K.col(K.STEEL_L); K.circ("fill", 0, 0, 0.12)
        K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.4)
      end,
    },
  }

  -- Solar Collector (2x2): a grid of glass cells in a team frame
  DEFS.solar = { px = 128, extent = 1.0, building = true,
    body = {
      base = function() K.pad(0.97) end,
      team = function()
        K.grey(0.8); K.rect("fill", -0.88, -0.88, 0.88, 0.88, 0.05)
        K.ink(); K.lw(0.04); K.rect("line", -0.88, -0.88, 0.88, 0.88, 0.05)
      end,
      top = function()
        for i = 0, 2 do for j = 0, 2 do
          local x, y = -0.78 + i * 0.53, -0.78 + j * 0.53
          K.rgb(0.10, 0.2, 0.42); K.rect("fill", x, y, x + 0.48, y + 0.48)
          K.rgb(0.25, 0.45, 0.8); K.rect("fill", x + 0.03, y + 0.03, x + 0.45, y + 0.2)
          K.rgb(1, 1, 1, 0.25); K.lw(0.015); lg.line(x + 0.24, y, x + 0.24, y + 0.48)
        end end
      end,
    },
  }

  -- Tidal Generator (2x2): a round turbine housing over the water
  DEFS.tidal = { px = 128, extent = 1.0, building = true,
    body = {
      base = function()
        K.rgb(0.1, 0.25, 0.4, 0.7); K.circ("fill", 0, 0, 0.98)
      end,
      team = function()
        K.grey(0.85); K.circ("fill", 0, 0, 0.8)
        K.grey(1.0); K.circ("fill", -0.12, -0.14, 0.55)
        K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.8)
      end,
      top = function()
        K.col(K.STEEL_D); K.circ("fill", 0, 0, 0.5)
        K.col(K.STEEL_L)
        for k = 0, 3 do lg.push(); lg.rotate(k * math.pi / 2 + 0.3); lg.polygon("fill", 0, -0.06, 0.46, -0.16, 0.46, 0.08, 0, 0.06); lg.pop() end
        K.col(K.STEEL); K.circ("fill", 0, 0, 0.12)
        K.rgb(0.6, 0.85, 1, 0.5); K.lw(0.03); K.circ("line", 0, 0, 0.92)
      end,
    },
  }

  -- Storage (2x2): two big silos
  DEFS.storage = { px = 128, extent = 1.0, building = true,
    body = {
      base = function() K.pad(0.97) end,
      team = function()
        for _, c in ipairs({ { -0.42, -0.4 }, { 0.42, 0.4 } }) do
          K.grey(0.8); K.circ("fill", c[1], c[2], 0.5)
          K.grey(1.0); K.circ("fill", c[1] - 0.1, c[2] - 0.1, 0.32)
          K.ink(); K.lw(0.04); K.circ("line", c[1], c[2], 0.5)
        end
      end,
      top = function()
        for _, c in ipairs({ { -0.42, -0.4 }, { 0.42, 0.4 } }) do
          K.col(K.STEEL_D); K.circ("fill", c[1], c[2], 0.14)
          K.ink(); K.lw(0.03); K.circ("line", c[1], c[2], 0.25)
        end
        K.col(K.STEEL); K.lw(0.08); lg.line(-0.1, 0.1, 0.1, -0.1)
        K.gear(0.5, -0.5, 0.14)
      end,
    },
  }

  -- Vehicle Plant (3x3): a hall with a corrugated roof and a big door on the exit side
  DEFS.landfac = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        K.pad(0.97)
        K.hazard(-0.44, 0.55, 0.44, 0.95)
        K.col(K.STEEL_D); K.rect("fill", -0.82, -0.88, 0.82, 0.56, 0.04)
      end,
      team = function()
        K.roof(-0.76, -0.82, 0.76, 0.44, 8)
        K.grey(0.55); K.rect("fill", -0.44, 0.40, 0.44, 0.58)
        K.ink(); K.lw(0.025); K.rect("line", -0.44, 0.40, 0.44, 0.58)
      end,
      top = function()
        K.door(-0.36, 0.36, 0.44, 0.58)
        K.fan(-0.52, -0.56, 0.13); K.fan(-0.20, -0.56, 0.13)
        K.col(K.STEEL_D); K.rect("fill", 0.38, -0.72, 0.60, -0.50, 0.03)
        K.rgb(0.05, 0.05, 0.06); K.circ("fill", 0.49, -0.61, 0.07)
        K.gear(0.20, -0.12, 0.17)
      end,
    },
  }

  -- Aircraft Plant (3x3): a hangar opening onto a short runway
  DEFS.airfac = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        K.pad(0.97)
        K.rgb(0.2, 0.21, 0.23); K.rect("fill", -0.3, 0.2, 0.3, 0.95)
        K.rgb(0.95, 0.95, 0.9); for y = 0.3, 0.9, 0.18 do K.rect("fill", -0.03, y, 0.03, y + 0.09) end
        K.col(K.HAZARD); K.rect("fill", -0.3, 0.9, 0.3, 0.95)
      end,
      team = function()
        -- an arched hangar roof
        K.grey(0.78); K.rect("fill", -0.85, -0.85, 0.85, 0.28, 0.25)
        for i = 0, 5 do K.grey(i % 2 == 0 and 1.0 or 0.88); K.rect("fill", -0.85 + i * 0.283, -0.85, -0.85 + i * 0.283 + 0.14, 0.28) end
        K.ink(); K.lw(0.025); K.rect("line", -0.85, -0.85, 0.85, 0.28, 0.25)
      end,
      top = function()
        K.door(-0.42, 0.42, 0.18, 0.3)
        -- a wing emblem
        K.rgb(0.92, 0.93, 0.95); lg.polygon("fill", 0, -0.55, 0.42, -0.3, 0.12, -0.32, 0, -0.18, -0.12, -0.32, -0.42, -0.3)
        K.light(-0.75, 0.9, 0.04, { 0.3, 1, 0.4 }); K.light(0.75, 0.9, 0.04, { 0.3, 1, 0.4 })
      end,
    },
  }

  -- Shipyard (3x3): a dock basin with gantry cranes
  DEFS.shipyard = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        K.pad(0.97)
        K.rgb(0.1, 0.27, 0.45); K.rect("fill", -0.4, -0.6, 0.4, 0.97)
        K.rgb(0.3, 0.55, 0.8, 0.5); K.lw(0.02); for y = -0.4, 0.9, 0.2 do lg.line(-0.35, y, 0.35, y + 0.03) end
      end,
      team = function()
        for _, sx in ipairs({ -1, 1 }) do
          K.grey(0.82); K.rect("fill", sx * 0.42, -0.9, sx * 0.9, 0.9, 0.03)
          K.ink(); K.lw(0.03); K.rect("line", math.min(sx * 0.42, sx * 0.9), -0.9, math.max(sx * 0.42, sx * 0.9), 0.9, 0.03)
        end
        K.grey(0.95); K.rect("fill", -0.42, -0.9, 0.42, -0.6)
        K.ink(); K.lw(0.03); K.rect("line", -0.42, -0.9, 0.42, -0.6)
      end,
      top = function()
        -- two gantries across the basin
        for _, y in ipairs({ -0.15, 0.4 }) do
          K.col(K.HAZARD); K.rect("fill", -0.62, y - 0.05, 0.62, y + 0.05)
          K.ink(); K.lw(0.02); K.rect("line", -0.62, y - 0.05, 0.62, y + 0.05)
          K.col(K.STEEL_D); K.rect("fill", 0.05, y - 0.09, 0.2, y + 0.09)
        end
        -- an anchor
        K.rgb(0.92, 0.93, 0.95); K.lw(0.05)
        lg.line(0.66, -0.55, 0.66, -0.2); lg.arc("line", "open", 0.66, -0.3, 0.12, 0.3, math.pi - 0.3); lg.line(0.58, -0.48, 0.74, -0.48)
      end,
    },
  }

  -- Refinery (3x3): fuel tanks, pipes and a flare stack
  DEFS.refinery = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        K.pad(0.97)
        K.col(K.STEEL); K.lw(0.06)
        lg.line(-0.45, -0.45, 0.45, -0.45, 0.45, 0.45); lg.line(-0.45, 0.45, 0.1, 0.45)
      end,
      team = function()
        for _, c in ipairs({ { -0.5, -0.5, 0.34 }, { 0.5, -0.5, 0.3 }, { -0.5, 0.48, 0.3 } }) do
          K.grey(0.82); K.circ("fill", c[1], c[2], c[3])
          K.grey(1.0); K.circ("fill", c[1] - 0.07, c[2] - 0.07, c[3] * 0.6)
          K.ink(); K.lw(0.03); K.circ("line", c[1], c[2], c[3])
        end
        K.grey(0.7); K.rect("fill", 0.2, 0.2, 0.85, 0.85, 0.04)
        K.ink(); K.lw(0.03); K.rect("line", 0.2, 0.2, 0.85, 0.85, 0.04)
      end,
      top = function()
        K.col(K.STEEL_D); K.circ("fill", 0.55, 0.55, 0.13)
        K.rgb(1, 0.55, 0.15, 0.85); K.circ("fill", 0.55, 0.55, 0.09)
        K.rgb(1, 0.9, 0.4); K.circ("fill", 0.55, 0.55, 0.04)
        K.fan(0.35, 0.35, 0.08)
      end,
    },
  }

  -- turrets: a gun on a fortified base (1x1, 2x2)
  local function towerBase(r, gold)
    return function()
      K.col(K.CONCRETE); lg.polygon("fill", K.ngon(0, 0, r, 8, math.pi / 8))
      K.ink(); K.lw(0.05); lg.polygon("line", K.ngon(0, 0, r, 8, math.pi / 8))
      if gold then K.col(K.GOLD); K.lw(0.08); K.rect("line", -0.95, -0.95, 0.95, 0.95, 0.1) end
    end
  end

  DEFS.turret = { px = 96, extent = 1.25, building = true,
    body = { base = towerBase(0.95) },
    turret = {
      base = function() K.barrel(0.2, 1.2, 0, 0.1) end,
      team = function() K.disc(0, 0, 0.55); K.hatch(-0.18, 0.18, 0.13) end,
    },
  }

  DEFS.basetower = { px = 96, extent = 1.25, building = true,
    body = { base = towerBase(0.95, true) },
    turret = {
      base = function() K.barrel(0.2, 1.2, -0.13, 0.08); K.barrel(0.2, 1.2, 0.13, 0.08) end,
      team = function() K.disc(0, 0, 0.6) end,
      top = function() K.col(K.GOLD); K.lw(0.06); K.circ("line", 0, 0, 0.35) end,
    },
  }

  DEFS.aaturret = { px = 96, extent = 1.25, building = true,
    body = { base = towerBase(0.95) },
    turret = {
      team = function()
        for _, sy in ipairs({ -1, 1 }) do
          K.grey(0.85); K.rect("fill", -0.4, sy * 0.55 - 0.25, 0.55, sy * 0.55 + 0.25, 0.05)
          K.ink(); K.lw(0.05); K.rect("line", -0.4, sy * 0.55 - 0.25, 0.55, sy * 0.55 + 0.25, 0.05)
        end
        K.disc(-0.05, 0, 0.35)
      end,
      top = function()
        for _, sy in ipairs({ -1, 1 }) do
          for j = 0, 2 do K.rgb(0.95, 0.35, 0.25); K.circ("fill", 0.45, sy * 0.55 - 0.15 + j * 0.15, 0.06) end
        end
      end,
    },
  }

  DEFS.seabattery = { px = 128, extent = 1.25, building = true,
    body = {
      base = function()
        K.col(K.CONCRETE); K.rect("fill", -0.95, -0.95, 0.95, 0.95, 0.12)
        K.hazard(-0.95, 0.75, 0.95, 0.95)
        K.ink(); K.lw(0.03); K.rect("line", -0.95, -0.95, 0.95, 0.95, 0.12)
      end,
    },
    turret = {
      base = function() K.barrel(0.3, 1.22, -0.12, 0.08); K.barrel(0.3, 1.22, 0.12, 0.08) end,
      team = function()
        K.grey(0.85); K.rect("fill", -0.6, -0.45, 0.45, 0.45, 0.15)
        K.grey(1.0); K.rect("fill", -0.1, -0.38, 0.4, 0.38, 0.1)
        K.ink(); K.lw(0.05); K.rect("line", -0.6, -0.45, 0.45, 0.45, 0.15)
        K.vents(-0.5, -0.3, -0.2, 0.3, 3)
      end,
    },
  }

  -- Field HQ (3x3): a sandbagged command bunker with a radar dish that turns
  DEFS.hq = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        K.pad(0.97, { 0.36, 0.34, 0.28 })
        -- sandbag ring
        for k = 0, 23 do
          local a = k * math.pi * 2 / 24
          K.rgb(0.72, 0.64, 0.45); K.ell("fill", math.cos(a) * 0.82, math.sin(a) * 0.82, 0.13, 0.08)
          K.ink(0.6); K.lw(0.015); K.ell("line", math.cos(a) * 0.82, math.sin(a) * 0.82, 0.13, 0.08)
        end
      end,
      team = function()
        K.grey(0.82); lg.polygon("fill", K.hex(0, 0, 0.62, 0))
        K.grey(1.0); lg.polygon("fill", K.hex(-0.05, -0.05, 0.42, 0))
        K.ink(); K.lw(0.035); lg.polygon("line", K.hex(0, 0, 0.62, 0))
      end,
      top = function()
        K.col(K.GOLD); K.lw(0.04); lg.polygon("line", K.hex(0, 0, 0.5, 0))
        K.col(K.STEEL_D); K.rect("fill", -0.45, 0.3, -0.25, 0.5)
        K.light(-0.35, 0.4, 0.05)
      end,
    },
    turret = {
      top = function()
        K.col(K.STEEL_L); K.ell("fill", 0.05, 0, 0.12, 0.3)
        K.col(K.STEEL); K.lw(0.04); lg.line(0, 0, 0.3, 0)
        K.ink(); K.lw(0.03); K.ell("line", 0.05, 0, 0.12, 0.3)
        K.col(K.STEEL_D); K.circ("fill", 0, 0, 0.08)
      end,
    },
  }
end

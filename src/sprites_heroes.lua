-- Pictures for the ten hero classes (Commander Arena and Commander Craft), what they summon,
-- and the Arena's own creeps and structures. Heroes are baked at a higher resolution than
-- ordinary units and wear a faint gold ring. Units face +x; a unit's radius is 1.
return function(DEFS, K)
  local lg = K.lg

  ---------------------------------------------------------------- hero parts

  local function heroRing() K.col(K.GOLD, 0.4); K.lw(0.05); K.circ("line", 0, 0, 1.18) end
  local function pauldrons(c, cd, r, y)
    for _, sy in ipairs({ -1, 1 }) do
      K.col(cd); K.circ("fill", 0.04, sy * y, r)
      K.col(c); K.circ("fill", 0.02, sy * y - 0.03, r * 0.78)
      K.rgb(1, 1, 1, 0.45); K.circ("fill", 0.0, sy * y - r * 0.35, r * 0.26)
      K.ink(); K.lw(0.045); K.circ("line", 0.04, sy * y, r)
    end
  end
  local function cape(len, spread)
    local p = { -0.1, -0.66, -0.7 * len, -0.86 * spread, -1.2 * len, -0.62 * spread, -1.4 * len, 0.0, -1.2 * len, 0.62 * spread, -0.7 * len, 0.86 * spread, -0.1, 0.66 }
    K.grey(0.68); lg.polygon("fill", p)
    K.grey(0.52); K.lw(0.05)
    lg.line(-0.35, -0.4, -1.05 * len, -0.45 * spread); lg.line(-0.35, 0.0, -1.25 * len, 0.0); lg.line(-0.35, 0.4, -1.05 * len, 0.45 * spread)
    K.ink(); K.lw(0.06); lg.polygon("line", p)
  end
  local function torso(rx, ry, paint)
    K.grey(paint or 1.0); K.ell("fill", 0, 0, rx, ry)
    K.ink(); K.lw(0.06); K.ell("line", 0, 0, rx, ry)
  end
  local function glow(x, y, r, c)
    K.col(c, 0.22); K.circ("fill", x, y, r * 2)
    K.col(c, 0.5); K.circ("fill", x, y, r * 1.35)
    K.col(c); K.circ("fill", x, y, r)
    K.rgb(1, 1, 1, 0.8); K.circ("fill", x - r * 0.25, y - r * 0.3, r * 0.35)
  end
  local function staffY(y, len, orb)
    K.col(K.WOOD); K.rect("fill", -0.3, y - 0.05, len, y + 0.05, 0.02)
    K.ink(); K.lw(0.03); K.rect("line", -0.3, y - 0.05, len, y + 0.05, 0.02)
    if orb then glow(len + 0.08, y, 0.12, orb) end
  end
  local function hero(o)
    return { px = 160, extent = o.extent or 1.75,
      body = {
        base = o.base,
        team = o.team,
        top = function() heroRing(); if o.top then o.top() end end,
      },
    }
  end

  ---------------------------------------------------------------- the ten heroes

  -- Warden: plate armour, gold pauldrons, a team cape and a great hammer
  DEFS.cls_warden = hero({
    base = function()
      K.col(K.WOOD); K.rect("fill", 0.10, 0.52, 1.02, 0.66, 0.04)
      K.ink(); K.lw(0.04); K.rect("line", 0.10, 0.52, 1.02, 0.66, 0.04)
      K.col(K.STEEL); K.rect("fill", 0.92, 0.26, 1.30, 0.92, 0.07)
      K.col(K.STEEL_L); K.rect("fill", 0.97, 0.30, 1.16, 0.88, 0.05)
      K.col(K.GOLD); K.rect("fill", 0.92, 0.53, 1.30, 0.65)
      K.ink(); K.lw(0.05); K.rect("line", 0.92, 0.26, 1.30, 0.92, 0.07)
    end,
    team = function() cape(1, 1); torso(0.5, 0.66) end,
    top = function()
      pauldrons(K.GOLD, K.GOLD_D, 0.27, 0.52)
      K.col(K.STEEL_L); K.circ("fill", 0, 0, 0.33)
      K.rgb(0.92, 0.93, 0.98); K.lw(0.12); lg.line(-0.30, 0, 0.22, 0)
      K.rgb(0.1, 0.1, 0.12); K.rect("fill", 0.22, -0.13, 0.30, 0.13)
      K.ink(); K.lw(0.05); K.circ("line", 0, 0, 0.33)
    end,
  })

  -- Ranger: a hooded archer with a longbow drawn and a quiver on the back
  DEFS.cls_ranger = hero({
    base = function()
      K.col(K.WOOD); K.lw(0.11); lg.arc("line", "open", 0.35, 0, 0.95, -1.15, 1.15)
      K.col(K.GOLD); K.lw(0.05); lg.arc("line", "open", 0.35, 0, 0.95, -0.15, 0.15)
      K.rgb(0.92, 0.92, 0.88); K.lw(0.02)
      local ex, ey = 0.35 + math.cos(1.15) * 0.95, math.sin(1.15) * 0.95
      lg.line(ex, -ey, 0.0, 0, ex, ey)
      -- the arrow, nocked
      K.col(K.WOOD_D); K.lw(0.04); lg.line(0.0, 0, 1.25, 0)
      K.col(K.STEEL_L); lg.polygon("fill", 1.2, -0.07, 1.42, 0, 1.2, 0.07)
      -- quiver
      K.col(K.WOOD_D); K.rect("fill", -0.85, -0.35, -0.35, -0.15, 0.05)
      K.rgb(0.95, 0.95, 0.95); for i = 0, 3 do K.rect("fill", -0.95, -0.34 + i * 0.05, -0.85, -0.31 + i * 0.05) end
    end,
    team = function() cape(0.85, 0.85); torso(0.42, 0.56, 0.9) end,
    top = function()
      K.rgb(0.22, 0.35, 0.2); K.circ("fill", -0.04, 0, 0.34)
      K.rgb(0.3, 0.46, 0.26); lg.polygon("fill", -0.04, -0.34, 0.38, 0, -0.04, 0.34)
      K.col(K.SKIN); K.ell("fill", 0.16, 0, 0.12, 0.13)
      K.ink(); K.lw(0.04); K.circ("line", -0.04, 0, 0.34)
      K.rgb(0.25, 0.45, 0.22); K.circ("fill", 0.05, -0.5, 0.12); K.circ("fill", 0.05, 0.5, 0.12)
    end,
  })

  -- Elementalist: a robed mage with a fire orb and an ice orb circling him
  DEFS.cls_elementalist = hero({
    base = function()
      staffY(0.55, 1.05, { 1.0, 0.55, 0.15 })
      glow(0.45, -0.95, 0.13, { 1.0, 0.45, 0.15 })
      glow(-0.75, -0.6, 0.11, { 0.5, 0.85, 1.0 })
    end,
    team = function()
      K.grey(0.78); K.ell("fill", -0.15, 0, 0.65, 0.78); K.ink(); K.lw(0.06); K.ell("line", -0.15, 0, 0.65, 0.78)
      K.grey(1.0); K.ell("fill", -0.05, 0, 0.42, 0.58); K.ink(); K.lw(0.04); K.ell("line", -0.05, 0, 0.42, 0.58)
    end,
    top = function()
      K.col(K.GOLD); K.lw(0.05); lg.line(-0.6, 0, 0.3, 0)
      K.rgb(0.55, 0.2, 0.15); K.circ("fill", 0, 0, 0.38)
      K.rgb(0.8, 0.35, 0.2); lg.polygon("fill", 0, -0.38, 0.32, -0.06, 0.32, 0.06, 0, 0.38)
      K.col(K.GOLD); K.circ("fill", -0.05, 0, 0.1)
      K.ink(); K.lw(0.045); K.circ("line", 0, 0, 0.38)
      K.rgb(1, 0.7, 0.3, 0.6); K.lw(0.03); K.circ("line", 0, 0, 1.0)
    end,
  })

  -- Ascetic: a bald monk with wrapped fists, a team sash and prayer beads
  DEFS.cls_ascetic = hero({
    base = function()
      for _, sy in ipairs({ -1, 1 }) do
        K.col(K.SKIN); K.ell("fill", 0.55, sy * 0.5, 0.3, 0.13)
        K.rgb(0.95, 0.93, 0.85); K.circ("fill", 0.85, sy * 0.5, 0.15)
        K.ink(); K.lw(0.04); K.circ("line", 0.85, sy * 0.5, 0.15); K.ell("line", 0.55, sy * 0.5, 0.3, 0.13)
      end
    end,
    team = function()
      K.rgb(0.95, 0.6, 0.2); K.ell("fill", -0.08, 0, 0.5, 0.66)
      K.ink(); K.lw(0.06); K.ell("line", -0.08, 0, 0.5, 0.66)
      K.grey(1.0); lg.polygon("fill", -0.5, -0.5, -0.3, -0.62, 0.42, 0.42, 0.25, 0.55)
      K.grey(1.0); lg.polygon("fill", -0.55, 0.45, -0.95, 0.35, -0.95, 0.6, -0.55, 0.62)
      K.ink(); K.lw(0.04); lg.polygon("line", -0.5, -0.5, -0.3, -0.62, 0.42, 0.42, 0.25, 0.55)
    end,
    top = function()
      K.col(K.SKIN); K.circ("fill", 0, 0, 0.3)
      K.rgb(1, 1, 1, 0.45); K.ell("fill", -0.08, -0.1, 0.12, 0.07)
      K.ink(); K.lw(0.045); K.circ("line", 0, 0, 0.3)
      K.rgb(0.35, 0.2, 0.1); for k = 0, 11 do local a = k * math.pi / 6; K.circ("fill", math.cos(a) * 0.42, math.sin(a) * 0.42, 0.045) end
      K.rgb(0.3, 0.8, 1, 0.5); K.circ("fill", 0.06, 0, 0.05)
    end,
  })

  -- Infiltrator: a dark-hooded assassin with twin blades and glowing goggles
  DEFS.cls_infiltrator = hero({
    base = function()
      for _, sy in ipairs({ -1, 1 }) do
        K.rgb(0.75, 0.8, 0.95); lg.polygon("fill", 0.35, sy * 0.52 - 0.05, 1.15, sy * 0.62, 0.35, sy * 0.52 + 0.06)
        K.ink(); K.lw(0.03); lg.polygon("line", 0.35, sy * 0.52 - 0.05, 1.15, sy * 0.62, 0.35, sy * 0.52 + 0.06)
        K.rgb(0.2, 0.18, 0.22); K.rect("fill", 0.2, sy * 0.52 - 0.06, 0.38, sy * 0.52 + 0.06)
      end
    end,
    team = function()
      K.rgb(0.16, 0.15, 0.2); lg.polygon("fill", -0.1, -0.55, -0.95, -0.7, -1.2, 0, -0.95, 0.7, -0.1, 0.55)
      K.ink(); K.lw(0.05); lg.polygon("line", -0.1, -0.55, -0.95, -0.7, -1.2, 0, -0.95, 0.7, -0.1, 0.55)
      K.rgb(0.2, 0.19, 0.25); K.ell("fill", -0.05, 0, 0.42, 0.56); K.ink(); K.lw(0.05); K.ell("line", -0.05, 0, 0.42, 0.56)
      -- the team scarf
      K.grey(1.0); lg.polygon("fill", -0.25, -0.3, 0.15, -0.32, 0.15, 0.32, -0.25, 0.3); lg.polygon("fill", -0.25, 0.1, -0.95, 0.2, -1.0, 0.35, -0.25, 0.3)
      K.ink(); K.lw(0.035); lg.polygon("line", -0.25, -0.3, 0.15, -0.32, 0.15, 0.32, -0.25, 0.3)
    end,
    top = function()
      K.rgb(0.12, 0.11, 0.15); K.circ("fill", 0, 0, 0.3)
      K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.3)
      K.rgb(0.3, 1, 0.55); K.circ("fill", 0.2, -0.1, 0.07); K.circ("fill", 0.2, 0.1, 0.07)
      K.rgb(0.3, 1, 0.55, 0.35); K.circ("fill", 0.2, -0.1, 0.13); K.circ("fill", 0.2, 0.1, 0.13)
    end,
  })

  -- Juggernaut: a hulking brute in spiked plate with a two-handed axe and a horned helm
  DEFS.cls_juggernaut = hero({ extent = 1.8,
    base = function()
      K.col(K.WOOD_D); K.rect("fill", -0.1, 0.58, 1.15, 0.72, 0.03)
      K.col(K.STEEL_L)
      for _, sy in ipairs({ -1, 1 }) do lg.polygon("fill", 0.85, 0.65, 1.0, 0.65 + sy * 0.55, 1.35, 0.65 + sy * 0.4, 1.3, 0.65) end
      K.col(K.STEEL); K.rect("fill", 0.82, 0.55, 1.32, 0.75)
      K.ink(); K.lw(0.05)
      for _, sy in ipairs({ -1, 1 }) do lg.polygon("line", 0.85, 0.65, 1.0, 0.65 + sy * 0.55, 1.35, 0.65 + sy * 0.4, 1.3, 0.65) end
    end,
    team = function() cape(0.8, 1.05); torso(0.6, 0.78, 0.92); K.vents(-0.42, -0.25, -0.12, 0.25, 3) end,
    top = function()
      pauldrons(K.STEEL, K.STEEL_D, 0.33, 0.6)
      for _, sy in ipairs({ -1, 1 }) do K.spikes(0.04, sy * 0.6, 0.3, 6, 0.16) end
      K.col(K.STEEL); K.circ("fill", 0.02, 0, 0.36)
      K.rgb(0.95, 0.92, 0.8)
      lg.polygon("fill", -0.05, -0.3, 0.25, -0.55, 0.35, -0.75, 0.1, -0.3); lg.polygon("fill", -0.05, 0.3, 0.25, 0.55, 0.35, 0.75, 0.1, 0.3)
      K.rgb(1, 0.35, 0.2); K.rect("fill", 0.24, -0.14, 0.32, 0.14)
      K.ink(); K.lw(0.05); K.circ("line", 0.02, 0, 0.36)
    end,
  })

  -- Shifter: a druid in a team-dyed fur cloak, with an antlered headdress and claws
  DEFS.cls_shifter = hero({
    base = function()
      for _, sy in ipairs({ -1, 1 }) do
        K.col(K.HIDE); K.ell("fill", 0.55, sy * 0.48, 0.28, 0.13)
        K.rgb(0.95, 0.92, 0.82)
        for i = -1, 1 do lg.polygon("fill", 0.78, sy * 0.48 + i * 0.07 - 0.025, 1.05, sy * 0.48 + i * 0.1, 0.78, sy * 0.48 + i * 0.07 + 0.025) end
      end
    end,
    team = function()
      K.grey(0.72); lg.polygon("fill", K.ngon(-0.25, 0, 0.82, 11, 0.3))
      K.grey(0.58); K.lw(0.04); for k = 0, 10 do local a = k * math.pi * 2 / 11 + 0.3; lg.line(-0.25, 0, -0.25 + math.cos(a) * 0.82, math.sin(a) * 0.82) end
      K.ink(); K.lw(0.05); lg.polygon("line", K.ngon(-0.25, 0, 0.82, 11, 0.3))
      torso(0.42, 0.56, 1.0)
    end,
    top = function()
      K.col(K.HIDE); K.circ("fill", 0, 0, 0.3)
      K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.3)
      K.rgb(0.85, 0.78, 0.6); K.lw(0.07)
      for _, sy in ipairs({ -1, 1 }) do
        lg.line(0, sy * 0.2, -0.25, sy * 0.65); lg.line(-0.12, sy * 0.43, 0.15, sy * 0.62); lg.line(-0.2, sy * 0.56, -0.45, sy * 0.72)
      end
      K.rgb(0.6, 1, 0.5); K.circ("fill", 0.18, -0.08, 0.04); K.circ("fill", 0.18, 0.08, 0.04)
    end,
  })

  -- Hexer: a witch doctor with a skull mask, a bone staff with a sickly glow, and fetishes
  DEFS.cls_hexer = hero({
    base = function()
      K.rgb(0.92, 0.88, 0.78); K.rect("fill", -0.3, 0.5, 1.05, 0.58)
      K.rgb(0.92, 0.88, 0.78); K.circ("fill", 1.1, 0.54, 0.14)
      K.rgb(0.1, 0.1, 0.1); K.circ("fill", 1.12, 0.5, 0.035); K.circ("fill", 1.12, 0.58, 0.035)
      glow(1.1, 0.54, 0.08, { 0.5, 1.0, 0.3 })
      for i = 0, 2 do K.rgb(0.6, 0.45, 0.3); K.circ("fill", -0.45 - i * 0.18, -0.55, 0.07); K.ink(); K.lw(0.02); K.circ("line", -0.45 - i * 0.18, -0.55, 0.07) end
    end,
    team = function()
      K.grey(0.62); lg.polygon("fill", K.ngon(-0.15, 0, 0.72, 9, 0))
      K.ink(); K.lw(0.05); lg.polygon("line", K.ngon(-0.15, 0, 0.72, 9, 0))
      torso(0.4, 0.56, 0.92)
    end,
    top = function()
      -- feathers and the skull mask
      for k = 0, 4 do local a = math.pi * 0.6 + k * math.pi * 0.2; K.rgb(0.2, 0.7, 0.35); K.ell("fill", math.cos(a) * 0.38, math.sin(a) * 0.38, 0.13, 0.05) end
      K.rgb(0.92, 0.88, 0.78); K.ell("fill", 0.05, 0, 0.3, 0.27)
      K.rgb(0.08, 0.08, 0.08); K.circ("fill", 0.15, -0.1, 0.06); K.circ("fill", 0.15, 0.1, 0.06)
      K.rgb(0.5, 1, 0.3); K.circ("fill", 0.15, -0.1, 0.025); K.circ("fill", 0.15, 0.1, 0.025)
      K.ink(); K.lw(0.04); K.ell("line", 0.05, 0, 0.3, 0.27)
      K.rgb(0.5, 1, 0.3, 0.45); K.lw(0.03); K.circ("line", 0, 0, 0.98)
    end,
  })

  -- Spiritcaller: a shaman with a great feathered headdress and a spirit-totem staff
  DEFS.cls_spiritcaller = hero({
    base = function() staffY(0.6, 1.0, { 0.55, 0.95, 1.0 }) end,
    team = function() cape(0.85, 0.9); torso(0.45, 0.6, 1.0) end,
    top = function()
      for k = 0, 10 do
        local a = math.pi * 0.55 + k * math.pi * 0.09
        local x, y = math.cos(a) * 0.45, math.sin(a) * 0.45
        K.rgb(0.95, 0.95, 0.92); K.ell("fill", x, y, 0.17, 0.06)
        K.rgb(0.75, 0.25, 0.2); K.ell("fill", x + math.cos(a) * 0.1, y + math.sin(a) * 0.1, 0.07, 0.04)
      end
      K.col(K.GREEN_SKIN); K.circ("fill", 0, 0, 0.3)
      K.rgb(0.95, 0.92, 0.82); lg.polygon("fill", 0.22, -0.12, 0.38, -0.18, 0.27, -0.05); lg.polygon("fill", 0.22, 0.12, 0.38, 0.18, 0.27, 0.05)
      K.rgb(0.9, 0.2, 0.15); K.lw(0.04); lg.line(0.0, -0.2, 0.2, -0.2); lg.line(0.0, 0.2, 0.2, 0.2)
      K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.3)
      K.rgb(0.55, 0.95, 1, 0.45); K.lw(0.03); K.circ("line", 0, 0, 0.98)
    end,
  })

  -- Reclaimer: a scrapper in a heavy rig, with a salvage claw arm and a drone dock on the back
  DEFS.cls_reclaimer = hero({
    base = function()
      -- the claw arm
      K.col(K.STEEL); K.rect("fill", 0.15, 0.48, 0.95, 0.64, 0.04)
      K.col(K.STEEL_D); K.circ("fill", 0.15, 0.56, 0.12)
      K.col(K.STEEL_L); lg.polygon("fill", 0.9, 0.42, 1.35, 0.3, 1.25, 0.48, 1.0, 0.52)
      K.col(K.STEEL_L); lg.polygon("fill", 0.9, 0.7, 1.35, 0.82, 1.25, 0.64, 1.0, 0.6)
      K.ink(); K.lw(0.04); K.rect("line", 0.15, 0.48, 0.95, 0.64, 0.04)
      lg.polygon("line", 0.9, 0.42, 1.35, 0.3, 1.25, 0.48, 1.0, 0.52); lg.polygon("line", 0.9, 0.7, 1.35, 0.82, 1.25, 0.64, 1.0, 0.6)
      -- the welding torch hand
      K.col(K.STEEL_D); K.rect("fill", 0.2, -0.6, 0.7, -0.48)
      glow(0.78, -0.54, 0.07, { 0.5, 0.85, 1.0 })
    end,
    team = function()
      K.grey(0.75); K.rect("fill", -0.95, -0.42, -0.35, 0.42, 0.1)
      K.ink(); K.lw(0.05); K.rect("line", -0.95, -0.42, -0.35, 0.42, 0.1)
      K.vents(-0.88, -0.3, -0.55, 0.3, 4)
      torso(0.48, 0.62, 1.0)
    end,
    top = function()
      K.fan(-0.75, -0.55, 0.14); K.fan(-0.75, 0.55, 0.14)
      K.col(K.STEEL); K.circ("fill", 0, 0, 0.33)
      K.col(K.HAZARD); K.rect("fill", -0.2, -0.3, -0.05, 0.3)
      K.canopy(0.18, 0, 0.12, 0.2)
      K.ink(); K.lw(0.045); K.circ("line", 0, 0, 0.33)
    end,
  })

  ---------------------------------------------------------------- summons

  local function wolfBody(c, len)
    len = len or 1
    K.col(c); K.ell("fill", -0.1 * len, 0, 0.85 * len, 0.36)
    K.col(c); K.ell("fill", 0.85 * len, 0, 0.3, 0.2)
    lg.polygon("fill", 1.05 * len, -0.1, 1.35 * len, 0, 1.05 * len, 0.1)
    lg.polygon("fill", 0.75 * len, -0.15, 0.7 * len, -0.32, 0.88 * len, -0.18); lg.polygon("fill", 0.75 * len, 0.15, 0.7 * len, 0.32, 0.88 * len, 0.18)
    lg.polygon("fill", -0.85 * len, -0.08, -1.45 * len, -0.22, -1.35 * len, 0.05)
    K.ink(); K.lw(0.045); K.ell("line", -0.1 * len, 0, 0.85 * len, 0.36); K.ell("line", 0.85 * len, 0, 0.3, 0.2)
    K.rgb(1, 0.85, 0.2); K.circ("fill", 0.98 * len, -0.08, 0.035); K.circ("fill", 0.98 * len, 0.08, 0.035)
  end

  DEFS.wolf = { px = 96, extent = 1.6,
    body = {
      base = function() wolfBody({ 0.5, 0.48, 0.46 }) end,
      team = function() K.grey(1.0); K.lw(0.1); lg.line(0.6, -0.3, 0.6, 0.3) end,
    },
  }

  DEFS.shadow = { px = 128, extent = 1.6,
    body = {
      base = function() K.rgb(0.45, 0.3, 0.7, 0.35); K.circ("fill", 0, 0, 0.95) end,
      team = function()
        K.grey(0.35); K.ell("fill", -0.1, 0, 0.5, 0.62); K.ink(); K.lw(0.05); K.ell("line", -0.1, 0, 0.5, 0.62)
      end,
      top = function()
        K.rgb(0.1, 0.08, 0.14); K.circ("fill", 0, 0, 0.3)
        K.rgb(0.75, 0.45, 1); K.circ("fill", 0.18, -0.09, 0.06); K.circ("fill", 0.18, 0.09, 0.06)
        for _, sy in ipairs({ -1, 1 }) do K.rgb(0.75, 0.55, 1, 0.8); lg.polygon("fill", 0.3, sy * 0.48 - 0.04, 1.05, sy * 0.58, 0.3, sy * 0.48 + 0.05) end
      end,
    },
  }

  DEFS.decoy = { px = 128, extent = 1.6,
    body = {
      base = function()
        K.col(K.WOOD); K.rect("fill", -0.05, -0.85, 0.05, 0.85)
        K.rgb(0.85, 0.72, 0.38); for _, sy in ipairs({ -1, 1 }) do lg.polygon("fill", 0, sy * 0.85, -0.1, sy * 1.05, 0.12, sy * 1.0) end
      end,
      team = function() K.grey(0.85); K.ell("fill", -0.05, 0, 0.4, 0.55); K.ink(); K.lw(0.05); K.ell("line", -0.05, 0, 0.4, 0.55) end,
      top = function()
        K.rgb(0.85, 0.72, 0.38); K.circ("fill", 0, 0, 0.27)
        K.rgb(0.35, 0.25, 0.15); K.lw(0.04); lg.line(0.08, -0.1, 0.18, 0.0, 0.08, 0.1)
        K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.27)
      end,
    },
  }

  DEFS.ghoul = { px = 96, extent = 1.6,
    body = {
      base = function()
        for _, sy in ipairs({ -1, 1 }) do
          K.rgb(0.6, 0.68, 0.55); K.ell("fill", 0.55, sy * 0.45, 0.3, 0.12)
          K.rgb(0.2, 0.2, 0.18); for i = -1, 1 do lg.line(0.82, sy * 0.45 + i * 0.06, 1.0, sy * 0.45 + i * 0.1) end
        end
      end,
      team = function() K.grey(0.6); K.ell("fill", -0.15, 0, 0.5, 0.6); K.ink(); K.lw(0.05); K.ell("line", -0.15, 0, 0.5, 0.6)
        K.grey(0.4); K.lw(0.04); lg.line(-0.5, -0.4, -0.2, 0.1); lg.line(-0.55, 0.2, -0.1, 0.45) end,
      top = function()
        K.rgb(0.65, 0.72, 0.58); K.circ("fill", 0.1, 0, 0.27)
        K.rgb(0.8, 1, 0.4); K.circ("fill", 0.25, -0.08, 0.04); K.circ("fill", 0.25, 0.08, 0.04)
        K.ink(); K.lw(0.04); K.circ("line", 0.1, 0, 0.27)
      end,
    },
  }

  DEFS.gargantuan = { px = 160, extent = 1.6,
    body = {
      base = function()
        K.rgb(0.62, 0.66, 0.55); K.ell("fill", 0.4, -0.75, 0.42, 0.2); K.ell("fill", 0.45, 0.75, 0.42, 0.2)
        K.col(K.STEEL_L); K.lw(0.08); lg.arc("line", "open", 0.95, 0.75, 0.22, -2.5, 1.2)
        K.ink(); K.lw(0.04); K.ell("line", 0.4, -0.75, 0.42, 0.2); K.ell("line", 0.45, 0.75, 0.42, 0.2)
      end,
      team = function()
        K.rgb(0.58, 0.62, 0.5); K.ell("fill", -0.05, 0, 0.75, 0.9)
        K.ink(); K.lw(0.05); K.ell("line", -0.05, 0, 0.75, 0.9)
        K.grey(0.85); K.rect("fill", -0.6, -0.3, -0.1, 0.3, 0.05)
        K.ink(); K.lw(0.03); for y = -0.6, 0.61, 0.3 do lg.line(-0.3, y - 0.1, -0.3, y + 0.1); lg.line(-0.36, y, -0.24, y) end
      end,
      top = function()
        K.rgb(0.66, 0.7, 0.58); K.circ("fill", 0.35, 0, 0.26)
        K.rgb(0.8, 1, 0.4); K.circ("fill", 0.5, -0.08, 0.045); K.circ("fill", 0.5, 0.08, 0.045)
        K.ink(); K.lw(0.04); K.circ("line", 0.35, 0, 0.26)
        K.rgb(0.5, 1, 0.3, 0.4); K.lw(0.04); K.circ("line", 0, 0, 1.05)
      end,
    },
  }

  DEFS.drone = { px = 96, extent = 1.5,
    body = {
      base = function()
        for _, c in ipairs({ { 0.55, -0.55 }, { 0.55, 0.55 }, { -0.55, -0.55 }, { -0.55, 0.55 } }) do
          K.col(K.STEEL_D); K.lw(0.1); lg.line(0, 0, c[1], c[2])
          K.rgb(0.8, 0.85, 0.9, 0.35); K.circ("fill", c[1], c[2], 0.35)
          K.col(K.STEEL); K.circ("fill", c[1], c[2], 0.08)
        end
      end,
      team = function() K.grey(0.9); lg.polygon("fill", K.hex(0, 0, 0.42)); K.ink(); K.lw(0.05); lg.polygon("line", K.hex(0, 0, 0.42)) end,
      top = function() K.rgb(0.5, 0.85, 1); K.circ("fill", 0.18, 0, 0.1); K.rgb(1, 1, 1, 0.7); K.circ("fill", 0.15, -0.03, 0.035) end,
    },
  }

  -- Lightning Sentry (1x1): a tesla coil
  DEFS.sentry = { px = 96, extent = 1.2, building = true,
    body = {
      base = function()
        K.col(K.CONCRETE); lg.polygon("fill", K.ngon(0, 0, 0.92, 6))
        K.ink(); K.lw(0.04); lg.polygon("line", K.ngon(0, 0, 0.92, 6))
      end,
      team = function() K.grey(0.85); K.circ("fill", 0, 0, 0.6); K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.6) end,
      top = function()
        K.col(K.GOLD_D); for r = 0.48, 0.2, -0.12 do K.lw(0.06); K.circ("line", 0, 0, r) end
        glow(0, 0, 0.13, { 0.6, 0.85, 1.0 })
        K.rgb(0.75, 0.9, 1, 0.8); K.lw(0.03); lg.line(0.1, -0.1, 0.5, -0.55, 0.62, -0.4, 0.95, -0.8)
      end,
    },
  }

  ---------------------------------------------------------------- Arena creeps and structures

  local function legs(n, len, span, c)
    K.col(c or K.STEEL_D); K.lw(0.08)
    for i = 0, n - 1 do
      local x = -span + i * (2 * span / (n - 1))
      for _, sy in ipairs({ -1, 1 }) do lg.line(x, 0, x + 0.25, sy * len, x + 0.45, sy * (len + 0.1)) end
    end
  end

  -- Scavenger: a scuttling six-legged salvage bot
  DEFS.scavenger = { px = 96, extent = 1.6,
    body = {
      base = function() legs(3, 0.85, 0.45) end,
      team = function() K.grey(0.8); K.ell("fill", -0.05, 0, 0.75, 0.5); K.grey(1.0); K.ell("fill", 0.05, -0.05, 0.5, 0.32); K.ink(); K.lw(0.05); K.ell("line", -0.05, 0, 0.75, 0.5) end,
      top = function()
        K.col(K.STEEL_L); K.lw(0.06); lg.line(0.6, -0.15, 1.0, -0.3); lg.line(0.6, 0.15, 1.0, 0.3)
        K.rgb(1, 0.4, 0.2); K.circ("fill", 0.62, -0.1, 0.05); K.circ("fill", 0.62, 0.1, 0.05)
      end,
    },
  }

  -- Ravager: a four-legged hunter mech with a jaw
  DEFS.ravager = { px = 128, extent = 1.6,
    body = {
      base = function()
        legs(2, 0.85, 0.55)
        K.col(K.STEEL); lg.polygon("fill", 0.7, -0.25, 1.35, -0.12, 1.0, 0, 1.35, 0.12, 0.7, 0.25)
        K.ink(); K.lw(0.04); lg.polygon("line", 0.7, -0.25, 1.35, -0.12, 1.0, 0, 1.35, 0.12, 0.7, 0.25)
      end,
      team = function()
        K.hull({ -0.95, -0.45, 0.5, -0.55, 0.85, -0.2, 0.85, 0.2, 0.5, 0.55, -0.95, 0.45 }, { 0.5, -0.55, 0.85, -0.2, 0.85, 0.2, 0.5, 0.55 })
        K.vents(-0.8, -0.3, -0.45, 0.3, 3)
      end,
      top = function() K.rgb(1, 0.3, 0.2); K.circ("fill", 0.62, -0.18, 0.07); K.circ("fill", 0.62, 0.18, 0.07); K.rgb(1, 0.3, 0.2, 0.35); K.circ("fill", 0.62, -0.18, 0.13); K.circ("fill", 0.62, 0.18, 0.13) end,
    },
  }

  -- Colossus: the jungle boss, a huge walker with a glowing core and four guns
  DEFS.colossus = { px = 192, extent = 1.6,
    body = {
      base = function()
        K.col(K.STEEL_D); K.lw(0.16)
        for k = 0, 3 do local a = k * math.pi / 2 + math.pi / 4; lg.line(0, 0, math.cos(a) * 1.2, math.sin(a) * 1.2) end
        for k = 0, 3 do local a = k * math.pi / 2 + math.pi / 4; K.col(K.STEEL); K.circ("fill", math.cos(a) * 1.25, math.sin(a) * 1.25, 0.18); K.ink(); K.lw(0.04); K.circ("line", math.cos(a) * 1.25, math.sin(a) * 1.25, 0.18) end
        K.barrel(0.3, 1.45, -0.35, 0.08); K.barrel(0.3, 1.45, 0.35, 0.08)
      end,
      team = function()
        K.grey(0.75); lg.polygon("fill", K.hex(0, 0, 0.92))
        K.grey(1.0); lg.polygon("fill", K.hex(-0.05, -0.05, 0.62))
        K.ink(); K.lw(0.05); lg.polygon("line", K.hex(0, 0, 0.92))
        K.vents(-0.75, -0.25, -0.5, 0.25, 3)
      end,
      top = function() glow(0.05, 0, 0.2, { 1.0, 0.4, 0.2 }); K.col(K.STEEL_D); K.lw(0.05); K.circ("line", 0.05, 0, 0.36) end,
    },
  }

  -- Arena Defense Tower (2x2): a fortified tower with twin cannons and a shield emitter
  DEFS.atower = { px = 128, extent = 1.2, building = true,
    body = {
      base = function()
        K.col(K.CONCRETE); lg.polygon("fill", K.ngon(0, 0, 0.95, 8, math.pi / 8))
        K.col(K.STEEL_D); lg.polygon("fill", K.ngon(0, 0, 0.75, 8, math.pi / 8))
        K.ink(); K.lw(0.03); lg.polygon("line", K.ngon(0, 0, 0.95, 8, math.pi / 8))
      end,
      team = function() for k = 0, 3 do local a = k * math.pi / 2 + math.pi / 4; K.grey(0.95); K.circ("fill", math.cos(a) * 0.82, math.sin(a) * 0.82, 0.1) end end,
    },
    turret = {
      base = function() K.barrel(0.25, 1.15, -0.16, 0.08); K.barrel(0.25, 1.15, 0.16, 0.08) end,
      team = function() K.disc(-0.05, 0, 0.55) end,
      top = function() glow(-0.1, 0, 0.1, { 0.5, 0.8, 1.0 }) end,
    },
  }

  -- Arena Core (4x4): a reactor with pylons and a turning emitter
  DEFS.core = { px = 256, extent = 1.0, building = true,
    body = {
      base = function()
        K.pad(0.97)
        for _, c in ipairs({ { -0.72, -0.72 }, { 0.72, -0.72 }, { -0.72, 0.72 }, { 0.72, 0.72 } }) do
          K.col(K.STEEL_D); lg.polygon("fill", K.ngon(c[1], c[2], 0.18, 6)); K.ink(); K.lw(0.02); lg.polygon("line", K.ngon(c[1], c[2], 0.18, 6))
          K.rgb(0.5, 0.85, 1, 0.8); K.circ("fill", c[1], c[2], 0.06)
          K.rgb(0.5, 0.85, 1, 0.4); K.lw(0.02); lg.line(c[1], c[2], c[1] * 0.4, c[2] * 0.4)
        end
      end,
      team = function()
        K.grey(0.75); K.circ("fill", 0, 0, 0.62)
        K.grey(1.0); K.circ("fill", -0.08, -0.08, 0.44)
        K.ink(); K.lw(0.025); K.circ("line", 0, 0, 0.62)
        K.grey(0.6); for k = 0, 7 do local a = k * math.pi / 4; K.lw(0.04); lg.line(math.cos(a) * 0.45, math.sin(a) * 0.45, math.cos(a) * 0.62, math.sin(a) * 0.62) end
      end,
      top = function()
        K.col(K.STEEL_D); K.circ("fill", 0, 0, 0.3)
        glow(0, 0, 0.16, { 0.5, 0.9, 1.0 })
        K.col(K.GOLD); K.lw(0.03); K.circ("line", 0, 0, 0.36)
      end,
    },
    turret = {
      base = function() K.barrel(0.15, 0.75, 0, 0.06, false) end,
    },
  }
end

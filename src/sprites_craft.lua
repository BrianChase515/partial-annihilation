-- Pictures for Commander Craft: the Vanguard (order and steel), the Warband (tribes and beasts),
-- the creeps and the gold mine. Units face +x; a unit's radius is 1, a building's half-width is 1.
return function(DEFS, K)
  local lg = K.lg

  ---------------------------------------------------------------- weapons (base layer)

  local function sword(y, len)
    len = len or 1.3
    K.rgb(0.84, 0.87, 0.92); lg.polygon("fill", 0.22, y - 0.07, len - 0.18, y - 0.07, len, y, len - 0.18, y + 0.07, 0.22, y + 0.07)
    K.ink(); K.lw(0.04); lg.polygon("line", 0.22, y - 0.07, len - 0.18, y - 0.07, len, y, len - 0.18, y + 0.07, 0.22, y + 0.07)
    K.col(K.GOLD_D); K.rect("fill", 0.14, y - 0.2, 0.25, y + 0.2, 0.03)
  end
  local function axe(y, big)
    local s = big and 1.3 or 1
    K.col(K.WOOD); K.rect("fill", 0.0, y - 0.05, 1.1 * s, y + 0.05)
    K.col(K.STEEL_L); lg.polygon("fill", 0.8 * s, y, 1.05 * s, y - 0.42 * s, 1.25 * s, y - 0.2 * s, 1.15 * s, y)
    K.ink(); K.lw(0.04); lg.polygon("line", 0.8 * s, y, 1.05 * s, y - 0.42 * s, 1.25 * s, y - 0.2 * s, 1.15 * s, y)
  end
  local function club(y)
    K.col(K.WOOD); lg.polygon("fill", 0.0, y - 0.05, 1.05, y - 0.15, 1.15, y, 1.05, y + 0.15, 0.0, y + 0.05)
    K.ink(); K.lw(0.04); lg.polygon("line", 0.0, y - 0.05, 1.05, y - 0.15, 1.15, y, 1.05, y + 0.15, 0.0, y + 0.05)
    K.rgb(0.9, 0.86, 0.75); K.circ("fill", 0.95, y - 0.14, 0.04); K.circ("fill", 1.05, y + 0.1, 0.04)
  end
  local function spear(y, len)
    len = len or 1.45
    K.col(K.WOOD); K.rect("fill", -0.4, y - 0.035, len - 0.2, y + 0.035)
    K.col(K.STEEL_L); lg.polygon("fill", len - 0.25, y - 0.09, len, y, len - 0.25, y + 0.09)
    K.ink(); K.lw(0.03); lg.polygon("line", len - 0.25, y - 0.09, len, y, len - 0.25, y + 0.09)
  end
  local function staff(y, orb)
    K.col(K.WOOD); K.rect("fill", -0.2, y - 0.04, 1.05, y + 0.04)
    K.col(orb, 0.35); K.circ("fill", 1.1, y, 0.22)
    K.col(orb); K.circ("fill", 1.1, y, 0.12)
    K.rgb(1, 1, 1, 0.8); K.circ("fill", 1.07, y - 0.04, 0.04)
  end
  local function rifle(y)
    K.col(K.WOOD_D); K.rect("fill", -0.1, y - 0.06, 0.55, y + 0.06, 0.02)
    K.col(K.STEEL); K.rect("fill", 0.5, y - 0.035, 1.4, y + 0.035)
    K.ink(); K.lw(0.03); K.rect("line", 0.5, y - 0.035, 1.4, y + 0.035)
  end
  local function bow(y)
    K.col(K.WOOD); K.lw(0.08); lg.arc("line", "open", 0.55, y, 0.42, -1.2, 1.2)
    K.rgb(0.9, 0.9, 0.85); K.lw(0.02); lg.line(0.55 + math.cos(-1.2) * 0.42, y + math.sin(-1.2) * 0.42, 0.55 + math.cos(1.2) * 0.42, y + math.sin(1.2) * 0.42)
  end
  local function pick(y)
    K.col(K.WOOD); K.rect("fill", 0.0, y - 0.04, 0.95, y + 0.04)
    K.col(K.STEEL_L); K.lw(0.08); lg.arc("line", "open", 1.2, y, 0.32, math.pi - 0.7, math.pi + 0.7)
  end
  local function roundShield(x, y, r)
    K.grey(0.70); K.circ("fill", x, y, r)
    K.grey(1.0); K.circ("fill", x, y, r * 0.8)
    K.ink(); K.lw(0.06); K.circ("line", x, y, r)
  end
  local function shieldBoss(x, y, r)
    K.col(K.STEEL_L); K.lw(0.06); K.circ("line", x, y, r * 0.9)
    K.col(K.STEEL_L); K.circ("fill", x, y, r * 0.27)
    K.ink(); K.lw(0.03); K.circ("line", x, y, r * 0.27)
  end

  -- a person seen from above: weapon(s) under team-painted shoulders, head on top
  local function person(o)
    return { px = o.px or 128, extent = o.extent or 1.6,
      body = {
        base = o.weapon,
        team = function()
          if o.robe then K.grey(0.8); K.ell("fill", -0.15, 0, o.d or 0.6, o.w or 0.72); K.ink(); K.lw(0.06); K.ell("line", -0.15, 0, o.d or 0.6, o.w or 0.72)
          else K.shoulders({ w = o.w, d = o.d }) end
          if o.team then o.team() end
        end,
        top = function()
          if o.underHead then o.underHead() end
          K.head({ r = o.headR, color = o.skin })
          if o.hat then o.hat() end
          if o.extra then o.extra() end
        end,
      },
    }
  end
  local function helmet(c) return function()
    K.col(c or K.STEEL_L); K.circ("fill", -0.03, -0.05, 0.22)
    K.rgb(1, 1, 1, 0.45); K.ell("fill", -0.08, -0.12, 0.1, 0.05)
    K.col(K.STEEL_D); K.rect("fill", 0.22, -0.05, 0.34, 0.05)
  end end
  local function hood() K.grey(0.95); K.circ("fill", 0, 0, 0.36); K.ink(); K.lw(0.05); K.circ("line", 0, 0, 0.36) end
  local function tusks(x)
    K.rgb(0.95, 0.92, 0.82)
    lg.polygon("fill", x, -0.12, x + 0.16, -0.18, x + 0.05, -0.05)
    lg.polygon("fill", x, 0.12, x + 0.16, 0.18, x + 0.05, 0.05)
  end
  local function mohawk(c)
    return function() K.col(c or { 0.85, 0.2, 0.15 }); K.lw(0.1); lg.line(-0.28, 0, 0.18, 0) end
  end

  ---------------------------------------------------------------- Vanguard units

  DEFS.peasant = person({ w = 0.55, d = 0.38, skin = K.SKIN, headR = 0.28, weapon = function() pick(0.5) end,
    hat = function() K.rgb(0.85, 0.72, 0.38); K.circ("fill", 0, 0, 0.32); K.rgb(0.7, 0.55, 0.25); K.circ("fill", 0, 0, 0.17); K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.32) end })

  DEFS.footman = person({ w = 0.66, d = 0.46, skin = K.STEEL, headR = 0.34, weapon = function() sword(0.6) end,
    team = function() roundShield(0.34, -0.56, 0.5) end,
    underHead = function() shieldBoss(0.34, -0.56, 0.5) end, hat = helmet() })

  DEFS.rifleman = person({ w = 0.6, d = 0.42, skin = K.SKIN, headR = 0.29, weapon = function() rifle(0.3) end,
    hat = function()
      K.col(K.STEEL); K.circ("fill", -0.02, 0, 0.3); K.col(K.STEEL_L); K.circ("fill", -0.06, -0.06, 0.17)
      K.ink(); K.lw(0.04); K.circ("line", -0.02, 0, 0.3)
      K.rgb(0.65, 0.4, 0.2); K.ell("fill", 0.2, 0.0, 0.08, 0.14)
    end,
    extra = function() K.rgb(0.45, 0.32, 0.18); K.rect("fill", -0.55, 0.3, -0.25, 0.55, 0.05) end })

  DEFS.cleric = person({ robe = true, w = 0.68, d = 0.55, skin = K.SKIN, headR = 0.27,
    weapon = function() staff(0.55, { 1.0, 0.85, 0.4 }) end,
    hat = function() hood(); K.col(K.SKIN); K.circ("fill", 0.12, 0, 0.16) end,
    extra = function() K.col(K.GOLD); K.lw(0.06); lg.line(-0.5, 0, -0.2, 0); lg.line(-0.35, -0.14, -0.35, 0.14) end })

  DEFS.magus = person({ robe = true, w = 0.66, d = 0.55, skin = K.SKIN, headR = 0.27,
    weapon = function() staff(0.55, { 0.45, 0.75, 1.0 }) end,
    hat = function()
      K.rgb(0.2, 0.25, 0.55); K.circ("fill", 0, 0, 0.36); K.rgb(0.3, 0.38, 0.75); K.circ("fill", -0.04, -0.04, 0.2)
      K.col(K.GOLD); K.circ("fill", -0.04, -0.04, 0.06)
      K.ink(); K.lw(0.04); K.circ("line", 0, 0, 0.36)
    end })

  -- Knight: a rider on a barded warhorse
  DEFS.knight = { px = 128, extent = 1.7,
    body = {
      base = function()
        -- the horse
        K.rgb(0.42, 0.30, 0.2); K.ell("fill", -0.1, 0, 1.0, 0.42)
        K.rgb(0.42, 0.30, 0.2); K.ell("fill", 1.02, 0, 0.32, 0.17)
        K.rgb(0.25, 0.17, 0.1); K.lw(0.08); lg.line(0.6, 0, 0.95, 0)
        K.rgb(0.25, 0.17, 0.1); lg.polygon("fill", -1.1, -0.06, -1.45, -0.14, -1.45, 0.14, -1.1, 0.06)
        K.ink(); K.lw(0.05); K.ell("line", -0.1, 0, 1.0, 0.42); K.ell("line", 1.02, 0, 0.32, 0.17)
        spear(0.42, 1.65)
      end,
      team = function()
        -- barding and the rider's shoulders
        K.grey(0.75); K.rect("fill", -0.55, -0.44, 0.25, 0.44, 0.1)
        K.ink(); K.lw(0.04); K.rect("line", -0.55, -0.44, 0.25, 0.44, 0.1)
        K.shoulders({ w = 0.5, d = 0.32 })
        roundShield(0.05, -0.5, 0.3)
      end,
      top = function()
        K.head({ r = 0.26, color = K.STEEL })
        K.rgb(0.95, 0.95, 1); K.lw(0.09); lg.line(-0.24, 0, 0.12, 0)
        shieldBoss(0.05, -0.5, 0.3)
      end,
    },
  }

  -- Mortar Team: two crew and a mortar tube on a bipod
  DEFS.mortar = { px = 128, extent = 1.6,
    body = {
      base = function()
        K.col(K.STEEL_D); K.lw(0.06); lg.line(0.6, 0, 0.95, -0.3); lg.line(0.6, 0, 0.95, 0.3)
        K.col(K.STEEL); K.circ("fill", 0.6, 0, 0.24); K.rgb(0.05, 0.05, 0.05); K.circ("fill", 0.6, 0, 0.14)
        K.ink(); K.lw(0.04); K.circ("line", 0.6, 0, 0.24)
        K.rgb(0.35, 0.25, 0.15); K.rect("fill", -0.85, -0.2, -0.55, 0.2, 0.04)
      end,
      team = function()
        for _, c in ipairs({ { -0.2, -0.45 }, { -0.25, 0.45 } }) do
          K.grey(0.82); K.ell("fill", c[1], c[2], 0.28, 0.38); K.ink(); K.lw(0.05); K.ell("line", c[1], c[2], 0.28, 0.38)
        end
      end,
      top = function()
        for _, c in ipairs({ { -0.2, -0.45 }, { -0.25, 0.45 } }) do
          K.col(K.SKIN); K.circ("fill", c[1], c[2], 0.17); K.col(K.STEEL); K.circ("fill", c[1] - 0.02, c[2] - 0.02, 0.14)
          K.ink(); K.lw(0.035); K.circ("line", c[1], c[2], 0.17)
        end
      end,
    },
  }

  -- Gryphon Rider: an eagle-headed beast with spread wings
  local function wings(c, cd, span, feather)
    return function()
      for _, sy in ipairs({ -1, 1 }) do
        local p = { 0.3, sy * 0.2, 0.05, sy * span, -0.45, sy * (span + 0.1), -0.65, sy * (span - 0.2), -0.5, sy * 0.3 }
        K.col(c); lg.polygon("fill", p)
        K.col(cd); K.lw(0.04)
        if feather then for i = 1, 3 do lg.line(-0.1 * i, sy * 0.35, -0.2 - 0.12 * i, sy * (span - 0.05)) end
        else lg.line(0.05, sy * 0.3, -0.45, sy * (span + 0.05)); lg.line(0.05, sy * 0.3, -0.62, sy * (span - 0.25)) end
        K.ink(); K.lw(0.05); lg.polygon("line", p)
      end
    end
  end
  DEFS.gryphon = { px = 128, extent = 1.7,
    body = {
      base = function()
        wings({ 0.85, 0.72, 0.5 }, { 0.6, 0.48, 0.3 }, 1.5, true)()
        K.rgb(0.75, 0.6, 0.38); K.ell("fill", -0.2, 0, 0.75, 0.32)
        K.rgb(0.95, 0.95, 0.92); K.circ("fill", 0.65, 0, 0.22)
        K.col(K.GOLD); lg.polygon("fill", 0.82, -0.07, 1.05, 0, 0.82, 0.07)
        K.rgb(0.75, 0.6, 0.38); lg.polygon("fill", -0.9, 0, -1.3, -0.16, -1.3, 0.16)
        K.ink(); K.lw(0.04); K.ell("line", -0.2, 0, 0.75, 0.32); K.circ("line", 0.65, 0, 0.22)
        spear(0.32, 1.45)
      end,
      team = function() K.grey(0.85); K.ell("fill", -0.05, 0, 0.28, 0.36); K.ink(); K.lw(0.05); K.ell("line", -0.05, 0, 0.28, 0.36) end,
      top = function() K.head({ r = 0.18, color = K.STEEL_L, x = 0.0 }) end,
    },
  }

  ---------------------------------------------------------------- Warband units

  local ORC = K.GREEN_SKIN
  DEFS.peon = person({ w = 0.55, d = 0.38, skin = ORC, headR = 0.28, weapon = function() pick(0.5) end,
    extra = function() tusks(0.2) end })

  DEFS.grunt = person({ w = 0.74, d = 0.5, skin = ORC, headR = 0.33, extent = 1.7, weapon = function() axe(0.62, true) end,
    team = function()
      for _, sy in ipairs({ -1, 1 }) do K.grey(1.0); K.circ("fill", 0.0, sy * 0.52, 0.24); K.ink(); K.lw(0.05); K.circ("line", 0.0, sy * 0.52, 0.24) end
    end,
    underHead = function() for _, sy in ipairs({ -1, 1 }) do K.spikes(0.0, sy * 0.52, 0.22, 5, 0.14) end end,
    hat = mohawk(), extra = function() tusks(0.24) end })

  DEFS.headhunter = person({ w = 0.58, d = 0.4, skin = { 0.35, 0.55, 0.62 }, headR = 0.27, weapon = function() spear(0.45, 1.5) end,
    hat = mohawk({ 0.95, 0.35, 0.2 }), extra = function() tusks(0.2)
      K.rgb(0.9, 0.86, 0.75); for i = -1, 1 do K.circ("fill", -0.45, i * 0.2, 0.06) end end })

  -- Raider: an orc on a great wolf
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
  DEFS.raider = { px = 128, extent = 1.7,
    body = {
      base = function() wolfBody({ 0.45, 0.43, 0.42 }); sword(0.45, 1.25) end,
      team = function() K.grey(0.75); K.rect("fill", -0.5, -0.38, 0.15, 0.38, 0.08); K.ink(); K.lw(0.04); K.rect("line", -0.5, -0.38, 0.15, 0.38, 0.08); K.shoulders({ w = 0.48, d = 0.3 }) end,
      top = function() K.head({ r = 0.24, color = ORC }); mohawk()(); tusks(0.18) end,
    },
  }

  DEFS.shaman = person({ robe = true, w = 0.64, d = 0.52, skin = ORC, headR = 0.27,
    weapon = function() staff(0.55, { 0.5, 0.85, 1.0 }) end,
    hat = function()
      -- a wolf-skull headdress
      K.rgb(0.92, 0.88, 0.78); K.ell("fill", 0.05, 0, 0.28, 0.2); lg.polygon("fill", 0.25, -0.08, 0.45, 0, 0.25, 0.08)
      K.rgb(0.1, 0.1, 0.1); K.circ("fill", 0.15, -0.07, 0.04); K.circ("fill", 0.15, 0.07, 0.04)
    end })

  DEFS.mystic = person({ robe = true, w = 0.62, d = 0.52, skin = { 0.35, 0.55, 0.62 }, headR = 0.26,
    weapon = function() staff(0.55, { 0.8, 0.45, 1.0 }) end,
    hat = mohawk({ 0.6, 0.3, 0.85 }),
    extra = function() K.rgb(0.8, 0.45, 1, 0.5); K.lw(0.04); K.circ("line", -0.15, 0, 0.5) end })

  -- Demolisher: a wheeled catapult with a boulder in its sling
  DEFS.demolisher = { px = 128, extent = 1.6,
    body = {
      base = function()
        K.wheels({ -0.6, 0.6 }, 0.7, 0.24, 0.12)
        K.col(K.WOOD); K.rect("fill", -0.9, -0.62, 0.9, -0.48); K.rect("fill", -0.9, 0.48, 0.9, 0.62)
        K.rect("fill", -0.8, -0.6, -0.65, 0.6); K.rect("fill", 0.55, -0.6, 0.7, 0.6)
        K.col(K.WOOD_D); K.rect("fill", -0.8, -0.08, 0.75, 0.08)
        K.ink(); K.lw(0.035); K.rect("line", -0.9, -0.62, 0.9, -0.48); K.rect("line", -0.9, 0.48, 0.9, 0.62)
      end,
      team = function()
        K.grey(0.9); lg.polygon("fill", 0.6, -0.6, 0.95, -0.7, 0.6, -0.45); lg.polygon("fill", 0.6, 0.6, 0.95, 0.7, 0.6, 0.45)
        K.grey(0.8); K.rect("fill", -0.35, -0.35, 0.05, 0.35, 0.05)
        K.ink(); K.lw(0.04); K.rect("line", -0.35, -0.35, 0.05, 0.35, 0.05)
      end,
      top = function()
        K.rgb(0.5, 0.48, 0.45); K.circ("fill", 0.78, 0, 0.2); K.rgb(0.62, 0.6, 0.56); K.circ("fill", 0.74, -0.05, 0.1)
        K.ink(); K.lw(0.04); K.circ("line", 0.78, 0, 0.2)
        K.spikes(-0.15, 0, 0.2, 6, 0.1)
      end,
    },
  }

  DEFS.wyvern = { px = 128, extent = 1.7,
    body = {
      base = function()
        wings({ 0.4, 0.55, 0.35 }, { 0.25, 0.38, 0.22 }, 1.55, false)()
        K.rgb(0.35, 0.5, 0.3); K.ell("fill", -0.15, 0, 0.8, 0.3)
        K.rgb(0.35, 0.5, 0.3); K.ell("fill", 0.75, 0, 0.3, 0.17)
        lg.polygon("fill", -0.9, -0.08, -1.55, 0, -0.9, 0.08)
        K.rgb(0.95, 0.9, 0.75); lg.polygon("fill", 0.6, -0.12, 0.45, -0.32, 0.65, -0.14); lg.polygon("fill", 0.6, 0.12, 0.45, 0.32, 0.65, 0.14)
        K.ink(); K.lw(0.04); K.ell("line", -0.15, 0, 0.8, 0.3); K.ell("line", 0.75, 0, 0.3, 0.17)
        spear(0.32, 1.4)
      end,
      team = function() K.grey(0.85); K.ell("fill", -0.1, 0, 0.26, 0.34); K.ink(); K.lw(0.05); K.ell("line", -0.1, 0, 0.26, 0.34) end,
      top = function() K.head({ r = 0.17, color = ORC, x = -0.05 }) end,
    },
  }

  -- Ironhide: a huge armoured beast carrying a war drum
  DEFS.ironhide = { px = 128, extent = 1.6,
    body = {
      base = function()
        K.rgb(0.45, 0.4, 0.36); K.ell("fill", -0.1, 0, 1.05, 0.72)
        K.rgb(0.45, 0.4, 0.36); K.ell("fill", 0.95, 0, 0.35, 0.32)
        K.rgb(0.95, 0.92, 0.82); lg.polygon("fill", 1.15, -0.2, 1.5, -0.35, 1.25, -0.08); lg.polygon("fill", 1.15, 0.2, 1.5, 0.35, 1.25, 0.08)
        K.rgb(0.35, 0.3, 0.27); K.lw(0.04); for i = -2, 2 do lg.arc("line", "open", -0.1, 0, 0.85, -0.6 + i * 0.02, 0.6) end
        K.ink(); K.lw(0.05); K.ell("line", -0.1, 0, 1.05, 0.72); K.ell("line", 0.95, 0, 0.35, 0.32)
      end,
      team = function()
        K.grey(0.8); K.rect("fill", -0.7, -0.55, 0.3, 0.55, 0.1)
        K.ink(); K.lw(0.05); K.rect("line", -0.7, -0.55, 0.3, 0.55, 0.1)
        K.grey(1.0); K.circ("fill", -0.2, 0, 0.32); K.ink(); K.lw(0.04); K.circ("line", -0.2, 0, 0.32)
      end,
      top = function()
        K.rgb(0.8, 0.7, 0.5); K.circ("fill", -0.2, 0, 0.22); K.rgb(0.6, 0.45, 0.25); K.lw(0.03); K.circ("line", -0.2, 0, 0.22)
        K.spikes(-0.2, 0, 0.32, 8, 0.12)
      end,
    },
  }

  ---------------------------------------------------------------- creeps

  local FUR = { 0.55, 0.45, 0.3 }
  local function snout()
    K.col(FUR); K.ell("fill", 0.3, 0, 0.18, 0.12)
    K.rgb(0.1, 0.08, 0.06); K.circ("fill", 0.44, 0, 0.04)
    K.rgb(0.35, 0.27, 0.18); lg.polygon("fill", -0.1, -0.18, -0.2, -0.38, 0.02, -0.22); lg.polygon("fill", -0.1, 0.18, -0.2, 0.38, 0.02, 0.22)
  end
  DEFS.gnoll = person({ w = 0.64, d = 0.45, skin = FUR, headR = 0.27, weapon = function() club(0.55) end, extra = snout })
  DEFS.gnollarcher = person({ w = 0.56, d = 0.4, skin = FUR, headR = 0.25, weapon = function() bow(0.0) end, extra = snout })
  DEFS.ogrelord = person({ w = 0.85, d = 0.6, skin = { 0.62, 0.55, 0.42 }, headR = 0.36, extent = 1.6, weapon = function() club(0.75) end,
    team = function() K.grey(1.0); K.rect("fill", -0.45, -0.35, 0.2, 0.35, 0.1); K.ink(); K.lw(0.05); K.rect("line", -0.45, -0.35, 0.2, 0.35, 0.1) end,
    hat = function() K.col(K.GOLD); for i = -1, 1 do lg.polygon("fill", -0.1, i * 0.18 - 0.07, 0.1, i * 0.18, -0.1, i * 0.18 + 0.07) end end,
    extra = function() tusks(0.28) end })

  ---------------------------------------------------------------- buildings

  local GRASS = { 0.30, 0.42, 0.24 }
  local DIRT = { 0.45, 0.36, 0.25 }
  local function ground(c, e) K.col(c); K.rect("fill", -(e or 0.97), -(e or 0.97), e or 0.97, e or 0.97, 0.1); K.ink(0.5); K.lw(0.02); K.rect("line", -(e or 0.97), -(e or 0.97), e or 0.97, e or 0.97, 0.1) end
  local function flag(x, y)
    return function() K.col(K.WOOD_D); K.lw(0.035); lg.line(x, y, x, y - 0.3) end,
      function() K.grey(1.0); lg.polygon("fill", x, y - 0.3, x + 0.22, y - 0.24, x, y - 0.17); K.ink(); K.lw(0.015); lg.polygon("line", x, y - 0.3, x + 0.22, y - 0.24, x, y - 0.17) end
  end
  local function roundTower(x, y, r)
    K.col(K.STONE); K.circ("fill", x, y, r)
    K.ink(); K.lw(0.025); K.circ("line", x, y, r)
  end
  local function cone(x, y, r)
    K.grey(0.75); K.circ("fill", x, y, r)
    K.grey(1.0); lg.polygon("fill", x, y, x + r, y, x + r * 0.7, y - r * 0.7, x, y - r)
    K.grey(0.88); lg.polygon("fill", x, y, x - r, y, x - r * 0.7, y - r * 0.7, x, y - r)
    K.ink(); K.lw(0.025); K.circ("line", x, y, r)
  end
  local function palisade(e)
    for i = 0, 35 do
      local a = i * math.pi * 2 / 36
      local x, y = math.cos(a) * e, math.sin(a) * e
      K.col(K.WOOD); K.circ("fill", x, y, 0.06)
      K.rgb(0.9, 0.85, 0.7); K.circ("fill", x, y, 0.025)
    end
  end
  local function smoke(x, y)
    K.rgb(0.75, 0.75, 0.75, 0.45); K.circ("fill", x, y, 0.1); K.circ("fill", x + 0.1, y - 0.1, 0.08); K.circ("fill", x + 0.18, y - 0.22, 0.06)
  end
  local function glow(x, y, r, c)
    K.col(c, 0.25); K.circ("fill", x, y, r * 1.8)
    K.col(c, 0.55); K.circ("fill", x, y, r * 1.2)
    K.col(c); K.circ("fill", x, y, r)
  end

  -- Vanguard: stone, slate roofs in the team colour, gold trim
  DEFS.v_hall = { px = 256, extent = 1.0, building = true,
    body = {
      base = function()
        ground(GRASS)
        K.stones(-0.8, -0.8, 0.8, 0.8)
        for _, c in ipairs({ { -0.72, -0.72 }, { 0.72, -0.72 }, { -0.72, 0.72 }, { 0.72, 0.72 } }) do roundTower(c[1], c[2], 0.24) end
        K.rgb(0.25, 0.18, 0.1); K.rect("fill", -0.15, 0.68, 0.15, 0.85)
      end,
      team = function()
        K.pitched(-0.62, -0.32, 0.62, 0.32, true)
        K.pitched(-0.22, -0.62, 0.22, 0.62, true)
        for _, c in ipairs({ { -0.72, -0.72 }, { 0.72, -0.72 }, { -0.72, 0.72 }, { 0.72, 0.72 } }) do cone(c[1], c[2], 0.2) end
      end,
      top = function()
        K.col(K.GOLD); K.circ("fill", 0, 0, 0.1); K.ink(); K.lw(0.02); K.circ("line", 0, 0, 0.1)
        local pole, cloth = flag(0, -0.05); pole(); K.col(K.GOLD); lg.polygon("fill", 0, -0.35, 0.22, -0.29, 0, -0.22)
      end,
    },
  }

  DEFS.v_farm = { px = 128, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        for i = 0, 6 do
          local y = -0.85 + i * 0.25
          K.rgb(0.55, 0.65, 0.25); K.rect("fill", -0.9, y, 0.15, y + 0.12)
          K.rgb(0.85, 0.75, 0.3); for x = -0.85, 0.1, 0.14 do K.circ("fill", x, y + 0.06, 0.035) end
        end
        K.col(K.WOOD); K.lw(0.03); K.rect("line", -0.93, -0.93, 0.93, 0.93, 0.05)
      end,
      team = function() K.pitched(0.25, -0.55, 0.85, 0.35, true) end,
      top = function() K.rgb(0.25, 0.18, 0.1); K.rect("fill", 0.5, 0.35, 0.62, 0.45) end,
    },
  }

  DEFS.v_barracks = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        K.stones(-0.85, -0.85, 0.85, 0.15)
        -- training yard: dummies and a weapon rack
        for _, x in ipairs({ -0.5, 0.0, 0.5 }) do
          K.col(K.WOOD); K.rect("fill", x - 0.04, 0.4, x + 0.04, 0.7)
          K.rgb(0.85, 0.75, 0.45); K.circ("fill", x, 0.5, 0.12); K.ink(); K.lw(0.02); K.circ("line", x, 0.5, 0.12)
        end
        K.col(K.WOOD); K.rect("fill", -0.85, 0.82, 0.85, 0.88)
        for x = -0.8, 0.8, 0.15 do K.col(K.STEEL_L); K.rect("fill", x, 0.72, x + 0.03, 0.85) end
      end,
      team = function() K.pitched(-0.78, -0.78, 0.78, 0.08, true) end,
      top = function()
        K.rgb(0.2, 0.14, 0.08); K.rect("fill", -0.15, 0.08, 0.15, 0.2)
        -- crossed swords
        K.rgb(0.92, 0.93, 0.95); K.lw(0.05); lg.line(-0.18, -0.5, 0.18, -0.2); lg.line(0.18, -0.5, -0.18, -0.2)
      end,
    },
  }

  DEFS.v_altar = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(GRASS)
        K.col(K.STONE); lg.polygon("fill", K.ngon(0, 0, 0.92, 8, math.pi / 8))
        K.col(K.STONE_D); lg.polygon("fill", K.ngon(0, 0, 0.62, 8, math.pi / 8))
        K.ink(); K.lw(0.02); lg.polygon("line", K.ngon(0, 0, 0.92, 8, math.pi / 8))
        for k = 0, 7 do
          local a = k * math.pi / 4
          K.col(K.STONE); K.circ("fill", math.cos(a) * 0.78, math.sin(a) * 0.78, 0.09)
          K.ink(); K.lw(0.015); K.circ("line", math.cos(a) * 0.78, math.sin(a) * 0.78, 0.09)
        end
      end,
      team = function()
        for k = 0, 3 do
          local a = k * math.pi / 2 + math.pi / 4
          K.grey(0.95); K.rect("fill", math.cos(a) * 0.45 - 0.08, math.sin(a) * 0.45 - 0.08, math.cos(a) * 0.45 + 0.08, math.sin(a) * 0.45 + 0.08)
        end
      end,
      top = function() glow(0, 0, 0.16, { 1, 0.85, 0.4 }); K.col(K.GOLD); K.lw(0.04); K.circ("line", 0, 0, 0.32) end,
    },
  }

  DEFS.v_forge = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        K.stones(-0.85, -0.85, 0.85, 0.2)
        K.col(K.STEEL_D); K.rect("fill", 0.15, 0.4, 0.5, 0.55, 0.03)
        K.col(K.STEEL_D); K.rect("fill", 0.25, 0.55, 0.4, 0.7)
      end,
      team = function() K.pitched(-0.8, -0.8, 0.4, 0.15, true) end,
      top = function()
        K.col(K.STONE_D); K.rect("fill", 0.48, -0.75, 0.8, -0.43, 0.03); K.rgb(0.1, 0.08, 0.06); K.circ("fill", 0.64, -0.59, 0.1)
        smoke(0.66, -0.66)
        glow(-0.5, 0.55, 0.12, { 1, 0.5, 0.15 })
        K.col(K.STONE_D); K.lw(0.04); K.circ("line", -0.5, 0.55, 0.2)
      end,
    },
  }

  DEFS.v_mill = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        -- log piles
        for j = 0, 2 do for i = 0, 3 do
          local x, y = 0.25 + i * 0.16, 0.25 + j * 0.2
          K.col(K.WOOD); K.circ("fill", x, y, 0.08); K.rgb(0.78, 0.62, 0.4); K.circ("fill", x, y, 0.045)
        end end
      end,
      team = function() K.pitched(-0.85, -0.85, 0.85, 0.1, true) end,
      top = function()
        K.col(K.STEEL_L); K.circ("fill", -0.5, 0.5, 0.22)
        K.col(K.STEEL); for k = 0, 11 do local a = k * math.pi / 6; lg.polygon("fill", -0.5 + math.cos(a) * 0.22, 0.5 + math.sin(a) * 0.22, -0.5 + math.cos(a + 0.26) * 0.28, 0.5 + math.sin(a + 0.26) * 0.28, -0.5 + math.cos(a + 0.4) * 0.22, 0.5 + math.sin(a + 0.4) * 0.22) end
        K.col(K.STEEL_D); K.circ("fill", -0.5, 0.5, 0.05)
      end,
    },
  }

  DEFS.v_sanctum = { px = 192, extent = 1.0, building = true,
    body = {
      base = function() ground(GRASS); K.col(K.STONE); K.circ("fill", 0, 0, 0.88); K.ink(); K.lw(0.02); K.circ("line", 0, 0, 0.88) end,
      team = function()
        K.grey(0.75); K.circ("fill", 0, 0, 0.7)
        K.grey(1.0); K.circ("fill", -0.12, -0.12, 0.48)
        K.ink(); K.lw(0.02); K.circ("line", 0, 0, 0.7)
        for k = 0, 7 do local a = k * math.pi / 4; K.lw(0.015); lg.line(math.cos(a) * 0.2, math.sin(a) * 0.2, math.cos(a) * 0.7, math.sin(a) * 0.7) end
      end,
      top = function()
        glow(0, 0, 0.13, { 0.45, 0.75, 1.0 })
        K.rgb(0.6, 0.85, 1, 0.8); K.lw(0.03)
        for k = 0, 2 do local a = k * 2.094; lg.line(math.cos(a) * 0.8, math.sin(a) * 0.8, math.cos(a + 2.094) * 0.8, math.sin(a + 2.094) * 0.8) end
      end,
    },
  }

  DEFS.v_aviary = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(GRASS)
        for _, c in ipairs({ { -0.6, 0.55 }, { 0.6, 0.55 }, { 0.6, -0.55 } }) do
          K.rgb(0.75, 0.62, 0.35); K.circ("fill", c[1], c[2], 0.25); K.rgb(0.6, 0.48, 0.25); K.circ("fill", c[1], c[2], 0.14)
          K.rgb(0.95, 0.92, 0.85); K.circ("fill", c[1] - 0.04, c[2], 0.05); K.circ("fill", c[1] + 0.05, c[2] + 0.03, 0.05)
        end
        roundTower(-0.25, -0.25, 0.48)
      end,
      team = function() cone(-0.25, -0.25, 0.42) end,
      top = function()
        K.rgb(0.92, 0.93, 0.95)
        lg.polygon("fill", -0.25, -0.38, 0.05, -0.2, -0.15, -0.22, -0.25, -0.12, -0.35, -0.22, -0.55, -0.2)
      end,
    },
  }

  DEFS.v_workshop = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        K.stones(-0.85, -0.85, 0.85, 0.15)
        K.col(K.WOOD); K.lw(0.05); K.circ("line", 0.5, 0.55, 0.22); lg.line(0.28, 0.55, 0.72, 0.55); lg.line(0.5, 0.33, 0.5, 0.77)
        K.col(K.WOOD); K.rect("fill", -0.75, 0.4, -0.15, 0.7, 0.03)
      end,
      team = function() K.pitched(-0.78, -0.78, 0.78, 0.08, true) end,
      top = function() K.gear(0.0, -0.36, 0.16); K.gear(0.32, -0.5, 0.09) end,
    },
  }

  -- Guard Tower: a stone tower with a crossbow on top that turns to aim
  DEFS.v_tower = { px = 128, extent = 1.2, building = true,
    body = {
      base = function()
        K.col(K.STONE); K.circ("fill", 0, 0, 0.92)
        for k = 0, 11 do local a = k * math.pi / 6; K.col(K.STONE_D); K.rect("fill", math.cos(a) * 0.82 - 0.08, math.sin(a) * 0.82 - 0.08, math.cos(a) * 0.82 + 0.08, math.sin(a) * 0.82 + 0.08) end
        K.ink(); K.lw(0.03); K.circ("line", 0, 0, 0.92)
        K.col(K.STONE_D); K.circ("fill", 0, 0, 0.66)
      end,
    },
    turret = {
      base = function()
        K.col(K.WOOD); K.rect("fill", -0.35, -0.06, 0.85, 0.06)
        K.col(K.WOOD_D); K.lw(0.08); lg.arc("line", "open", 0.35, 0, 0.5, -1.3, 1.3)
      end,
      team = function() K.grey(0.9); K.circ("fill", -0.3, 0, 0.26); K.ink(); K.lw(0.04); K.circ("line", -0.3, 0, 0.26) end,
      top = function() K.head({ r = 0.15, color = K.STEEL, x = -0.3 }) end,
    },
  }

  -- Warband: hide tents in the team colour, palisades, bones and spikes
  DEFS.w_hall = { px = 256, extent = 1.0, building = true,
    body = {
      base = function() ground(DIRT); palisade(0.9) end,
      team = function()
        K.tent(0, 0, 0.6, 10)
        for _, c in ipairs({ { -0.6, -0.55 }, { 0.6, -0.55 }, { -0.6, 0.55 }, { 0.6, 0.55 } }) do K.tent(c[1], c[2], 0.22, 6) end
      end,
      top = function()
        K.rgb(0.25, 0.18, 0.1); K.circ("fill", 0, 0, 0.12)
        smoke(0.02, -0.05)
        -- great tusks either side of the door
        K.rgb(0.95, 0.92, 0.82)
        lg.polygon("fill", -0.2, 0.55, -0.1, 0.95, -0.05, 0.58); lg.polygon("fill", 0.2, 0.55, 0.1, 0.95, 0.05, 0.58)
        K.spikes(0, 0, 0.6, 12, 0.1)
      end,
    },
  }

  DEFS.w_barracks = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT); palisade(0.9)
        for x = -0.6, 0.65, 0.3 do K.col(K.WOOD); K.rect("fill", x, 0.62, x + 0.05, 0.75) end
      end,
      team = function() K.tent(-0.3, -0.25, 0.42, 8); K.tent(0.4, -0.35, 0.32, 6); K.tent(0.3, 0.3, 0.28, 6) end,
      top = function()
        K.rgb(0.25, 0.18, 0.1); K.circ("fill", -0.3, -0.25, 0.08)
        K.rgb(0.92, 0.93, 0.95); K.lw(0.05); lg.line(-0.6, 0.35, -0.25, 0.65); lg.line(-0.25, 0.35, -0.6, 0.65)
      end,
    },
  }

  DEFS.w_altar = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        for k = 0, 5 do
          local a = k * math.pi / 3
          K.col(K.STONE); K.rect("fill", math.cos(a) * 0.68 - 0.12, math.sin(a) * 0.68 - 0.12, math.cos(a) * 0.68 + 0.12, math.sin(a) * 0.68 + 0.12, 0.03)
          K.ink(); K.lw(0.02); K.rect("line", math.cos(a) * 0.68 - 0.12, math.sin(a) * 0.68 - 0.12, math.cos(a) * 0.68 + 0.12, math.sin(a) * 0.68 + 0.12, 0.03)
        end
        K.col(K.STONE_D); K.circ("fill", 0, 0, 0.34)
      end,
      team = function() for k = 0, 5 do local a = k * math.pi / 3 + math.pi / 6; K.grey(0.9); lg.polygon("fill", math.cos(a) * 0.4, math.sin(a) * 0.4, math.cos(a) * 0.62, math.sin(a) * 0.62 - 0.05, math.cos(a) * 0.62, math.sin(a) * 0.62 + 0.05) end end,
      top = function() glow(0, 0, 0.15, { 0.75, 0.4, 1.0 }); K.rgb(0.95, 0.92, 0.82); lg.polygon("fill", -0.06, -0.2, 0.06, -0.2, 0, -0.42) end,
    },
  }

  DEFS.w_forge = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        K.col(K.STEEL_D); K.rect("fill", 0.2, 0.35, 0.55, 0.5, 0.03); K.rect("fill", 0.3, 0.5, 0.45, 0.65)
        for i = 0, 4 do K.col(K.STEEL_L); K.rect("fill", -0.8 + i * 0.12, 0.6, -0.76 + i * 0.12, 0.85) end
      end,
      team = function() K.tent(-0.3, -0.3, 0.55, 8) end,
      top = function()
        K.col(K.STONE_D); K.circ("fill", 0.55, -0.55, 0.22); glow(0.55, -0.55, 0.1, { 1, 0.5, 0.15 }); smoke(0.6, -0.65)
        K.rgb(0.95, 0.92, 0.82); lg.polygon("fill", -0.5, -0.3, -0.3, -0.65, -0.15, -0.3)
      end,
    },
  }

  DEFS.w_lodge = { px = 192, extent = 1.0, building = true,
    body = { base = function() ground(GRASS); K.col(K.WOOD); K.lw(0.04); K.circ("line", 0, 0, 0.88) end,
      team = function() K.tent(0, 0, 0.72, 12) end,
      top = function()
        K.rgb(0.2, 0.15, 0.1); K.circ("fill", 0, 0, 0.14)
        glow(0, 0, 0.07, { 0.5, 0.95, 1.0 })
        K.rgb(0.5, 0.95, 1, 0.5); K.lw(0.03); K.circ("line", 0, 0, 0.82)
        for k = 0, 3 do local a = k * math.pi / 2 + 0.4; K.rgb(0.95, 0.92, 0.82); K.circ("fill", math.cos(a) * 0.55, math.sin(a) * 0.55, 0.05) end
      end,
    },
  }

  DEFS.w_totem = { px = 192, extent = 1.0, building = true,
    body = { base = function() ground(DIRT); palisade(0.9) end,
      team = function() K.tent(-0.55, 0.5, 0.3, 6); K.tent(0.55, 0.5, 0.3, 6); K.grey(0.9); K.circ("fill", 0, -0.1, 0.36); K.ink(); K.lw(0.03); K.circ("line", 0, -0.1, 0.36) end,
      top = function()
        -- a horned bull skull on the totem
        K.rgb(0.95, 0.92, 0.82); K.ell("fill", 0, -0.1, 0.2, 0.24)
        K.lw(0.08); lg.arc("line", "open", 0, -0.3, 0.32, math.pi * 0.95, math.pi * 1.5); lg.arc("line", "open", 0, -0.3, 0.32, -math.pi * 0.5, -math.pi * 0.05)
        K.rgb(0.1, 0.08, 0.06); K.circ("fill", -0.08, -0.12, 0.05); K.circ("fill", 0.08, -0.12, 0.05)
      end,
    },
  }

  DEFS.w_beastiary = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        ground(DIRT)
        K.col(K.WOOD); K.lw(0.04)
        K.rect("line", -0.85, 0.0, -0.05, 0.85); K.rect("line", 0.05, 0.0, 0.85, 0.85)
        for x = -0.85, 0.86, 0.17 do lg.line(x, 0.0, x, 0.85) end
        K.rgb(0.55, 0.48, 0.3); for i = 0, 5 do K.circ("fill", -0.7 + i * 0.28, 0.45, 0.05) end
      end,
      team = function() K.tent(0, -0.45, 0.42, 8) end,
      top = function()
        K.rgb(0.25, 0.18, 0.1); K.circ("fill", 0, -0.45, 0.08)
        K.rgb(0.95, 0.92, 0.82); lg.polygon("fill", -0.4, -0.55, -0.6, -0.85, -0.3, -0.6); lg.polygon("fill", 0.4, -0.55, 0.6, -0.85, 0.3, -0.6)
      end,
    },
  }

  -- Burrow / Watch Tower: the Warband's towers, with a spear-thrower on top
  local function spearThrower()
    return {
      base = function() spear(0, 1.05); K.col(K.WOOD_D); K.lw(0.06); lg.arc("line", "open", 0.2, 0, 0.35, -1.3, 1.3) end,
      team = function() K.grey(0.9); K.circ("fill", -0.3, 0, 0.24); K.ink(); K.lw(0.04); K.circ("line", -0.3, 0, 0.24) end,
      top = function() K.head({ r = 0.14, color = ORC, x = -0.3 }) end,
    }
  end
  DEFS.w_burrow = { px = 128, extent = 1.2, building = true,
    body = {
      base = function()
        K.col(DIRT); K.circ("fill", 0, 0, 0.92)
        K.rgb(0.38, 0.3, 0.2); K.circ("fill", 0, 0, 0.68)
        K.ink(); K.lw(0.03); K.circ("line", 0, 0, 0.92)
      end,
      team = function() K.grey(0.8); lg.polygon("fill", K.ngon(0, 0, 0.6, 6)); K.ink(); K.lw(0.03); lg.polygon("line", K.ngon(0, 0, 0.6, 6)) end,
      top = function() K.spikes(0, 0, 0.85, 10, 0.18) end,
    },
    turret = spearThrower(),
  }
  DEFS.w_tower = { px = 128, extent = 1.2, building = true,
    body = {
      base = function()
        for _, c in ipairs({ { -0.7, -0.7 }, { 0.7, -0.7 }, { -0.7, 0.7 }, { 0.7, 0.7 } }) do K.col(K.WOOD); K.circ("fill", c[1], c[2], 0.12) end
        K.col(K.WOOD); K.lw(0.06); lg.line(-0.7, -0.7, 0.7, 0.7); lg.line(0.7, -0.7, -0.7, 0.7)
        K.col(K.WOOD_D); K.rect("fill", -0.62, -0.62, 0.62, 0.62, 0.04)
        K.col(K.WOOD); K.lw(0.02); for x = -0.55, 0.6, 0.15 do lg.line(x, -0.6, x, 0.6) end
        K.ink(); K.lw(0.03); K.rect("line", -0.62, -0.62, 0.62, 0.62, 0.04)
      end,
      team = function()
        for _, c in ipairs({ { -0.62, -0.62 }, { 0.62, -0.62 }, { -0.62, 0.62 }, { 0.62, 0.62 } }) do
          K.grey(1.0); lg.polygon("fill", c[1], c[2], c[1] + 0.2 * (c[1] > 0 and -1 or 1), c[2], c[1], c[2] + 0.2 * (c[2] > 0 and -1 or 1))
        end
      end,
    },
    turret = spearThrower(),
  }

  -- Gold Mine: a rocky mound with a cave mouth and gold veins (in the mine's gold "team" colour)
  DEFS.goldmine = { px = 192, extent = 1.0, building = true,
    body = {
      base = function()
        K.rgb(0.42, 0.4, 0.37); lg.polygon("fill", -0.9, 0.5, -0.8, -0.5, -0.3, -0.92, 0.4, -0.85, 0.92, -0.3, 0.9, 0.6, 0.4, 0.92, -0.5, 0.9)
        K.rgb(0.52, 0.5, 0.46); lg.polygon("fill", -0.6, 0.2, -0.5, -0.45, -0.1, -0.7, 0.45, -0.6, 0.7, -0.1, 0.55, 0.35)
        K.ink(); K.lw(0.025); lg.polygon("line", -0.9, 0.5, -0.8, -0.5, -0.3, -0.92, 0.4, -0.85, 0.92, -0.3, 0.9, 0.6, 0.4, 0.92, -0.5, 0.9)
        K.rgb(0.08, 0.06, 0.05); K.ell("fill", 0, 0.55, 0.3, 0.2)
        K.col(K.WOOD); K.lw(0.06); lg.line(-0.3, 0.6, -0.3, 0.35, 0.3, 0.35, 0.3, 0.6)
      end,
      team = function()
        for _, c in ipairs({ { -0.4, -0.2 }, { 0.1, -0.45 }, { 0.45, 0.0 }, { -0.15, 0.1 }, { 0.6, -0.4 }, { -0.6, 0.35 } }) do
          K.grey(1.0); lg.polygon("fill", K.ngon(c[1], c[2], 0.1, 5, c[1] * 3))
          K.grey(0.7); K.lw(0.015); lg.polygon("line", K.ngon(c[1], c[2], 0.1, 5, c[1] * 3))
        end
      end,
    },
  }
end

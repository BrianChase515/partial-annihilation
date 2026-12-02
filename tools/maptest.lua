-- Map test: every Power Core can be reached from every base site through at least two separate
-- openings (mountains once walled the core in and left builders stuck trying to reach it).
--   sh tools/test.sh -t 300 --maptest [seeds] [first seed]
-- (the game seeds its maps from the clock - numbers around 1.8 billion - and small seeds turned out
-- not to produce the walled-in cores those do, so the default is a run of seeds like the game's.
-- Seed 1796219459 at 128 tiles, a real Commander Wars game where no base could reach the core, is
-- always checked too)
-- Generates Annihilation / Commander Wars maps over sizes, water levels and both symmetries, as
-- the game does (generate, place the core, make sure it can be reached), and reports any map
-- where a base still has fewer than two ways in. Also counts how many needed carving.
local Map = require("src.map")
local T = {}

-- (PA_SEEDS="s1,s2,...": rebuild those exact maps - from match logs - and print each base's ways in;
-- PA_SIZE / PA_WATER / PA_NP as the game had them)
function T.detail()
  local size, water, np = tonumber(os.getenv("PA_SIZE") or 128), tonumber(os.getenv("PA_WATER") or 0.3), tonumber(os.getenv("PA_NP") or 4)
  for sd in os.getenv("PA_SEEDS"):gmatch("%d+") do
    local m = Map.generate({ size = size, water = water, seed = tonumber(sd), mapPlayers = np })
    m:placeCoreNode()
    local land, rich = 0, 0
    for _, d in pairs(m.deposit) do if type(d) == "table" and d.rich then rich = rich + 1 else land = land + 1 end end
    if not m.coreNode then print(string.format("seed %s: no core", sd)) else
      local ways = {}
      for k, s in ipairs(m.starts) do
        local seen = m:landFloodFrom(s.x, s.y)
        local per = {}
        for _, r in ipairs(Map.CORE_RINGS) do per[#per + 1] = r .. ":" .. m:ringOpenings(seen, r) end
        ways[#ways + 1] = string.format("base %d %d [%s]", k, m:coreOpenings(s), table.concat(per, " "))
      end
      print(string.format("seed %s (deposits %d/%d): core %d,%d | %s", sd, land, rich, m.coreNode.x, m.coreNode.y, table.concat(ways, " | ")))
      local carved = m:ensureCoreAccess()
      if carved > 0 then
        local after = {}
        for k, s in ipairs(m.starts) do after[#after + 1] = string.format("base %d %d", k, m:coreOpenings(s)) end
        print(string.format("   after the fix (%d tiles carved): %s", carved, table.concat(after, " | ")))
      end
    end
  end
end

function T.run(seeds, first)
  seeds, first = tonumber(seeds) or 60, tonumber(first) or 1796219400
  local total, carvedMaps, fails, unreachableBefore, noCore = 0, 0, 0, 0, 0
  -- the map from a real game that had its core sealed off
  do
    local m = Map.generate({ size = 128, water = 0.3, seed = 1796219459, mapPlayers = 4 })
    m:placeCoreNode()
    m:ensureCoreAccess()
    for k, s in ipairs(m.starts) do
      if m:coreOpenings(s) < 2 then
        fails = fails + 1
        print(string.format("FAIL  known case seed 1796219459: base %d has %d way(s) in", k, m:coreOpenings(s)))
      end
    end
  end
  for seed = first, first + seeds - 1 do
    for _, size in ipairs({ 96, 112, 128 }) do
      for _, water in ipairs({ 0.15, 0.30, 0.45 }) do
        for _, np in ipairs({ 2, 4 }) do
          local m = Map.generate({ size = size, water = water, seed = seed, mapPlayers = np })
          m:placeCoreNode()
          total = total + 1
          if not m.coreNode then
            -- (the middle is water or rock for 14 tiles around: the game plays without a core there)
            noCore = noCore + 1
          else
            local before = math.huge
            for _, s in ipairs(m.starts) do before = math.min(before, m:coreOpenings(s)) end
            if before < 2 then unreachableBefore = unreachableBefore + 1 end
            local carved = m:ensureCoreAccess()
            if carved > 0 then carvedMaps = carvedMaps + 1 end
            for k, s in ipairs(m.starts) do
              local n = m:coreOpenings(s)
              if n < 2 then
                fails = fails + 1
                print(string.format("FAIL  seed %d size %d water %.2f %dp: base %d has %d way(s) in to the core at %d,%d (had %d)",
                  seed, size, water, np, k, n, m.coreNode.x, m.coreNode.y, before))
              end
            end
          end
        end
      end
    end
  end
  print(string.format("MAPTEST %d maps (%d with no core - open water or rock in the middle): %d had a base with fewer than two ways in before the fix, %d needed carving, %d still fail",
    total, noCore, unreachableBefore, carvedMaps, fails))
  if fails > 0 then print("ERROR\tmaptest: " .. fails .. " core(s) still walled in") end
end

return T

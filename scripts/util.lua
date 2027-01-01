local U = {}
U.ITEM_J, U.FLUID_J = 54000, 2160       -- Pyanodon burner: 180 kW at 5/1.5 items a second; 25 units of fluid count as one item
--- Plan of the grounds, in tiles: x to the right, y down, 0,0 is 2 tiles above the middle of the building.
U.TRACK = {a = -5, b = 17, c = 37}
U.GATE = 67                       -- x of the two tracks through the fence
U.HATCH, U.INLET = -9, 24         -- x of the fuel hatch and of the fuel pipe, both at the lower edge
local W = {english = {base="Disposal", a="Solids", b="Fluids", c="Fuel"}, russian = {base="Утилизация", a="Сухое", b="Жидкое", c="Топливо"}}

function U.set(name) return settings.global["disposal-complex-"..name].value end
function U.words() return W[U.set("names")] end

function U.pos(c, x, y) return {x = c.position.x + x, y = c.position.y + y - 2} end
--- +1: trains come in on the left and leave on the right; -1: the other way round.
function U.way(c) return c.entry == "right" and -1 or 1 end

--- The train network a complex works with: "ltn", "cybersyn", or nil when neither mod is there.
function U.has(system) return script.active_mods[system == "ltn" and "LogisticTrainNetwork" or "cybersyn"] ~= nil end
function U.system(cfg)
  if cfg.system and U.has(cfg.system) then return cfg.system end
  return U.has("ltn") and "ltn" or U.has("cybersyn") and "cybersyn" or nil
end
--- Nothing is waiting to be rebuilt: the entry and the network are the ones the player chose.
function U.settled(c) return c.entry == c.cfg.entry and c.system == U.system(c.cfg) end

local FUEL = {chemical=true, biomass=true}
local item_fuel, fluid_fuel = {}, {}
--- Energy of one item in joules, or nil when the item is no fuel for the furnaces.
function U.item_fuel(name)
  local v = item_fuel[name]
  if v == nil then
    local p = prototypes.item[name]; v = false
    if p and not p.hidden and p.fuel_value > 0 then for _, k in pairs(p.fuel_categories or {}) do if FUEL[k] then v = p.fuel_value end end end
    item_fuel[name] = v
  end
  return v or nil
end
function U.fluid_fuel(name)
  local v = fluid_fuel[name]
  if v == nil then local p = prototypes.fluid[name]; v = p and not p.hidden and p.fuel_value > 0 and p.fuel_value or false; fluid_fuel[name] = v end
  return v or nil
end

function U.sum(t) local n = 0; for _, x in pairs(t) do n = n + (type(x)=="table" and x.count or x) end return n end

--- What the wagons carry: {items=, fluids=, list={{type,name,count}}}
function U.cargo(train)
  local r = {items=0, fluids=0, list={}}
  local seen = {}
  for _, w in pairs(train.cargo_wagons) do
    for _, i in pairs(w.get_inventory(defines.inventory.cargo_wagon).get_contents()) do
      r.items = r.items + i.count
      if seen[i.name] then seen[i.name].count = seen[i.name].count + i.count
      else seen[i.name] = {type="item", name=i.name, count=i.count}; r.list[#r.list+1] = seen[i.name] end
    end
  end
  for _, w in pairs(train.fluid_wagons) do
    for n, a in pairs(w.get_fluid_contents()) do if a >= 0.5 then
      r.fluids = r.fluids + a
      local k = "fluid/"..n
      if seen[k] then seen[k].count = seen[k].count + a else seen[k] = {type="fluid", name=n, count=a}; r.list[#r.list+1] = seen[k] end
    end end
  end
  table.sort(r.list, function(x,y) return x.count > y.count end)
  return r
end
function U.cargo_text(list, max)
  local s = {}
  max = max or 5
  for i = 1, math.min(#list, max) do s[i] = string.format("[%s=%s] %d", list[i].type, list[i].name, math.ceil(list[i].count)) end
  if #list > max then s[max+1] = "…" end
  return table.concat(s, ", ")
end
function U.train_name(train)
  local l = train.locomotives.front_movers[1] or train.locomotives.back_movers[1]
  return l and l.backer_name or "#"..train.id
end
function U.train_text(train)
  local l = train.locomotives.front_movers[1] or train.locomotives.back_movers[1]
  return l and ("[train="..l.unit_number.."] "..l.backer_name) or ("#"..train.id)
end
function U.stop_text(stop) return "[train-stop="..stop.unit_number.."] "..stop.backer_name end

--- 1234567 -> "1 234 567"
function U.num(n)
  local s = string.format("%d", math.floor(n + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
  return (out:gsub("^%s+", ""):gsub("^%-%s+", "-"))
end

function U.chat(force, message)
  for _, p in pairs(force.connected_players) do
    if p.mod_settings["disposal-complex-chat"].value then p.print(message) end
  end
end
return U

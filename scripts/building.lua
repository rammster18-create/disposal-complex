local U = require("scripts.util")
local Log = require("scripts.log")
local B = {}
local D = defines.direction
local LTN_STOP, LTN_IN = "logistic-train-stop", "logistic-train-stop-input"
local CYB_STOP, CYB_COMB = "train-stop", "cybersyn-combinator"        -- Cybersyn only knows the vanilla stop
local CYB_BITS = 2 + 4                                               -- requests only, any train layout
local STOCK = {"locomotive","cargo-wagon","fluid-wagon","artillery-wagon","infinity-cargo-wagon"}

function B.defaults()
  return {a_on=true, a_net=-1, b_on=true, b_net=-1, c_on=true, c_net=-1, priority=0, drones=true, entry="left",
    solid=nil, solid_hold=2000, solid_low=1000, fluid=nil, fluid_hold=50000, fluid_low=25000, keep={}, base=nil}
end

local function sub(c, name, x, y, dir, extra)
  local t = {name=name, position=U.pos(c,x,y), direction=dir, force=c.force, create_build_effect_smoke=false}
  for k, v in pairs(extra or {}) do t[k] = v end
  local e = c.surface.create_entity(t)
  if not e then error("disposal-complex: could not create "..name) end
  e.destructible, e.minable_flag = false, false
  return e
end

--- Station names: "<base> Solids <n>". All three share the number, which is the smallest free one.
function B.rename(c)
  local w = U.words()
  local base, custom = c.cfg.base or w.base, c.cfg.base ~= nil
  local own = {[c.stops.a.unit_number]=true, [c.stops.b.unit_number]=true, [c.stops.c.unit_number]=true}
  local function free(names)
    for _, n in pairs(names) do
      for _, s in pairs(game.train_manager.get_train_stops{station_name=n}) do if not own[s.unit_number] then return false end end
    end
    return true
  end
  local n = custom and 0 or 1
  local names
  repeat
    local tail = n > 0 and (" "..n) or ""
    names = {a=base.." "..w.a..tail, b=base.." "..w.b..tail, c=base.." "..w.c..tail}
    n = n == 0 and 2 or n + 1
  until free(names)
  for k, x in pairs(names) do
    local old = c.stops[k].backer_name
    if old ~= x then
      c.stops[k].backer_name = x
      -- trains already called keep their order under the new name
      for _, j in pairs(storage.jobs) do
        if j.id == c.id and j.train.valid then
          local s = j.train.get_schedule()
          for i, r in pairs(s.get_records() or {}) do
            if r.temporary and r.station == old then
              local current = s.current == i
              s.remove_record{schedule_index=i}
              s.add_record{station=x, temporary=true, wait_conditions={{type="empty"}}, index={schedule_index=i}}
              if current and not j.train.manual_mode then s.go_to_station(i) end
            end
          end
        end
      end
    end
  end
end

--- Network signal of a track for Cybersyn. nil = any network, which only the receiving tracks may have.
function B.signal(c, k) return c.cfg[k.."_sig"] or k == "c" and {type="virtual", name="signal-A"} or nil end

local function cybersyn_params(c)
  c.cyb.get_or_create_control_behavior().parameters = {operation="/", first_signal=B.signal(c, "c"), second_constant=CYB_BITS}
end
--- The player chose another network signal for the fuel station.
function B.retune(c)
  if c.cyb and c.cyb.valid then cybersyn_params(c); remote.call("cybersyn", "combinator_update", c.cyb) end
end

--- The hidden combinator tells the train network what the fuel station wants. False when there is nobody to tell.
function B.wire(c)
  if c.system == "cybersyn" then return c.cyb ~= nil and c.cyb.valid and c.comb.valid end
  if c.system ~= "ltn" then return false end
  if c.ltn_input and c.ltn_input.valid and c.comb.valid then return true end
  c.ltn_input = c.surface.find_entities_filtered{name=LTN_IN, position=c.stops.c.position, radius=2.5}[1]
  if not c.ltn_input then return false end
  local id = defines.wire_connector_id.circuit_red
  c.comb.get_wire_connector(id, true).connect_to(c.ltn_input.get_wire_connector(id, true), false, defines.wire_origin.script)
  return true
end

local function rails(c)
  for _, g in pairs{-U.GATE, U.GATE} do for y = U.TRACK.a+14, 67, 2 do c.rails[#c.rails+1] = sub(c, "disposal-complex-rail", g, y, D.north) end end
  for _, t in pairs(U.TRACK) do
    for x = -53, 53, 2 do c.rails[#c.rails+1] = sub(c, "disposal-complex-rail", x, t, D.east) end
    for _, r in pairs{{"b",-65,6,2},{"a",-67,11,2},{"b",-61,2,12},{"a",-56,0,12},{"a",56,0,6},{"b",61,2,6},{"b",65,6,0},{"a",67,11,0}} do
      c.rails[#c.rails+1] = sub(c, "disposal-complex-rail-"..r[1], r[2], t+r[3], r[4])
    end
  end
end

--- A signal for trains that leave the straight rail at x,y in the direction dx,dy.
local function signal(c, kind, x, y, dx, dy)
  local p = U.pos(c, x, y)
  local rail = c.surface.find_entities_filtered{name="disposal-complex-rail", position=p, radius=0.2}[1]
  local a, b = rail.get_rail_end(defines.rail_direction.front), rail.get_rail_end(defines.rail_direction.back)
  local function far(e) local q = e.location.position; return (q.x-p.x)*dx + (q.y-p.y)*dy end
  local at = (far(a) > far(b) and a or b).out_signal_location
  local s = c.surface.create_entity{name="disposal-complex-"..kind, position=at.position, direction=at.direction, force=c.force, create_build_effect_smoke=false}
  if not s then error("disposal-complex: could not create a signal") end
  s.destructible, s.minable_flag = false, false
  c.signals[#c.signals+1] = s
end

--- Everything that depends on the side of the entry: stations and signals.
local function place_way(c)
  local w = U.way(c)
  local dir = w > 0 and D.east or D.west
  c.signals = {}
  signal(c, "rail-chain-signal", -w*U.GATE, 65, 0, -1)          -- wait outside until the way to the own track is free
  signal(c, "rail-signal", w*U.GATE, 63, 0, 1)
  for k, t in pairs(U.TRACK) do
    signal(c, "rail-signal", -w*53, t, w, 0)
    if k ~= "c" then signal(c, "rail-signal", -w*3, t, w, 0) end  -- a second train waits here
    signal(c, "rail-chain-signal", w*47, t, w, 0)
  end
  c.system = U.system(c.cfg)
  for k, name in pairs{a="disposal-complex-stop", b="disposal-complex-stop", c=c.system == "ltn" and LTN_STOP or c.system == "cybersyn" and CYB_STOP or "disposal-complex-stop"} do
    local x = w*43
    if k == "c" then x = w > 0 and 11 or -41 end                 -- within reach of the fuel crane
    local s = sub(c, name, x, U.TRACK[k]+2*w, dir, {raise_built = k == "c"})
    s.operable = false
    c.stops[k] = s
    storage.stops[s.unit_number] = {id=c.id, lane=k}
  end
  c.stops.a.trains_limit, c.stops.b.trains_limit = 0, 0
  c.comb = sub(c, "disposal-complex-signals", w > 0 and 11 or -41, U.TRACK.c+4)
  c.comb.operable = false
  c.ltn_input, c.cyb, c.extra = nil, nil, nil
  B.rename(c)
  if c.system == "cybersyn" then
    -- its combinator stands behind the stop and reads the hidden one
    c.stops.c.trains_limit = 1
    local p = U.pos(c, (w > 0 and 11 or -41) + 0.5, U.TRACK.c + 4*w)
    c.extra = {c.surface.create_entity{name="disposal-complex-pole", position=p, force=c.force}, c.surface.create_entity{name="disposal-complex-power", position=p, force=c.force}}
    for _, e in pairs(c.extra) do e.destructible, e.minable_flag = false, false end
    c.cyb = c.surface.create_entity{name=CYB_COMB, position=p, direction=D.north, force=c.force, create_build_effect_smoke=false}
    c.cyb.destructible, c.cyb.minable_flag, c.cyb.operable = false, false, false
    cybersyn_params(c)
    local id = defines.wire_connector_id
    c.comb.get_wire_connector(id.circuit_red, true).connect_to(c.cyb.get_wire_connector(id.combinator_input_red, true), false, defines.wire_origin.script)
    script.raise_script_built{entity=c.cyb}
  end
  B.wire(c)
end
local function remove_way(c)
  if c.cyb and c.cyb.valid then c.cyb.destroy{raise_destroy=true} end
  for _, e in pairs(c.extra or {}) do if e.valid then e.destroy() end end
  for _, s in pairs(c.stops) do if s.valid then storage.stops[s.unit_number] = nil; s.destroy{raise_destroy=true} end end
  for _, s in pairs(c.signals) do if s.valid then s.destroy() end end
  if c.comb.valid then c.comb.destroy() end
end

function B.create(core, tags)
  local c = {v=2, id=core.unit_number, core=core, surface=core.surface, position=core.position, force=core.force,
    cfg=B.defaults(), waste={}, waste_fluid={}, fuel={}, fuel_fluid={}, heat=0, lanes={a={},b={},c={}}, stops={}, signals={}, rails={}, cranes={}, burned=0, load=0, gas=0, solid=0}
  for k, x in pairs(tags or {}) do c.cfg[k] = x end
  c.entry = c.cfg.entry
  Log.init(c)
  storage.complexes[c.id] = c
  rails(c)
  place_way(c)
  c.hatch = sub(c, "disposal-complex-hatch-plain", U.HATCH, 67)
  c.tank = sub(c, "disposal-complex-fuel-tank", U.INLET, 67, D.north)
  B.hatch(c)
  return c
end

local function area(c) local p, q = U.pos(c,-80,-64), U.pos(c,80,68); return {{p.x,p.y},{q.x,q.y}} end
function B.occupied(c) return c.surface.count_entities_filtered{area=area(c), type=STOCK, limit=1} > 0 end

--- Trains that have to leave before the entry can change sides: on the grounds or already on their way.
function B.trains(c)
  local seen, n = {}, 0
  for _, e in pairs(c.surface.find_entities_filtered{area=area(c), type=STOCK}) do seen[e.train.id] = true end
  for _, s in pairs(c.stops) do for _, t in pairs(s.get_train_stop_trains and s.get_train_stop_trains() or {}) do
    if t.path_end_stop == s and t.has_path and t.state ~= defines.train_state.destination_full then seen[t.id] = true end
  end end
  for _ in pairs(seen) do n = n + 1 end
  return n
end

--- Moves stations and signals to the side the player chose and hands the fuel station over to the chosen
--- train network, once the grounds are empty. now = do not wait (the mod behind the station is gone).
function B.turn(c, now)
  if U.settled(c) and not now then c.leaving = nil return end
  if not now then
    c.leaving = B.trains(c)
    if c.leaving > 0 then return end
  end
  local jobs = {}
  for id, j in pairs(storage.jobs) do if j.id == c.id and c.stops[j.lane].valid then jobs[id] = c.stops[j.lane].backer_name end end
  remove_way(c)
  c.entry, c.leaving = c.cfg.entry, nil
  for _, l in pairs(c.lanes) do l.train = nil end
  place_way(c)
  for id, old in pairs(jobs) do              -- trains that wait in their depots keep the order
    local j = storage.jobs[id]
    if j and j.train.valid and old == c.stops[j.lane].backer_name and not j.train.manual_mode then j.train.recalculate_path() end
  end
end

local function wipe(t)
  for _, o in pairs(t or {}) do
    if type(o) == "table" then wipe(o) elseif type(o) == "userdata" and o.object_name == "LuaRenderObject" and o.valid then o.destroy() end
  end
end
B.wipe = wipe
function B.destroy(c)
  storage.complexes[c.id] = nil
  for _, k in pairs(c.cranes) do wipe(k.draw) end
  for _, l in pairs(c.lanes) do wipe(l.hoses) end
  wipe(c.fx)
  remove_way(c)
  for _, e in pairs{c.hatch, c.tank} do if e.valid then e.destroy() end end
  for _, r in pairs(c.rails) do
    -- a rail with a wagon on it cannot be removed: leave it for the player to mine
    if r.valid and not r.destroy() and r.valid then r.minable_flag = true; r.destructible = true end
  end
end

--- A large stock of fuel stays behind in chests: in the hands of robots it would end up all over the ground.
function B.crates(c)
  local kind
  for _, n in pairs{"steel-chest","iron-chest","wooden-chest"} do if not kind and prototypes.entity[n] and not prototypes.entity[n].hidden then kind = n end end
  local x, chest = U.HATCH, nil
  for name, a in pairs(c.fuel) do
    local left = math.floor(a)
    while left > 0 do
      local n = chest and chest.insert{name=name, count=left} or 0
      left = left - n
      if left > 0 then
        local new = kind and c.surface.create_entity{name=kind, position=U.pos(c, x, 63), force=c.force, raise_built=true}
        if not new or not new.can_insert{name=name, count=1} then break end
        chest, x = new, x + 1
      end
    end
  end
end

--- Is there a robot network at the hatch?
function B.network(c) return c.surface.find_logistic_network_by_position(U.pos(c, U.HATCH, 67), c.force) ~= nil end
--- The hatch is a logistic chest only while robots may and can bring fuel; otherwise the game would show
--- the blinking "not in a network" sign on it. Returns true when the chest was replaced.
function B.robots(c)
  local want = c.cfg.solid and c.cfg.drones and B.network(c) and "disposal-complex-hatch" or "disposal-complex-hatch-plain"
  if c.hatch.name == want then return false end
  local inv = c.hatch.get_inventory(defines.inventory.chest)
  local keep = game.create_inventory(#inv)
  for i = 1, #inv do keep[i].swap_stack(inv[i]) end
  c.hatch.destroy()
  c.hatch = sub(c, want, U.HATCH, 67)
  inv = c.hatch.get_inventory(defines.inventory.chest)
  for i = 1, #inv do inv[i].swap_stack(keep[i]) end
  keep.destroy()
  c.asked, c.asked_name = nil, nil
  return true
end
--- Fuel hatch: only the chosen fuel fits in; robots bring it when asked to.
function B.hatch(c)
  B.robots(c)
  local inv, fuel = c.hatch.get_inventory(defines.inventory.chest), c.cfg.solid
  for i = 1, #inv do
    if fuel then inv.set_filter(i, fuel) else inv.set_filter(i, nil) end
  end
  inv.set_bar(fuel and #inv+1 or 1)
end
return B

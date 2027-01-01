local U = require("scripts.util")
local Log = require("scripts.log")
local B = require("scripts.building")
local T = {}
local band = bit32.band
local TO_DEPOT, TO_DEPOT_BYPASS, UNLOADING = 5, 6, 4          -- Cybersyn: status numbers of a train
local HALL = "underground-train-depots"                          -- surface of the mod Underground Train Depot
local WAIT = defines.train_state.wait_station

--- Network of an LTN depot stop, read from the signals the player gave it. nil when the stop is no depot.
local function depot_network(stop)
  local input = stop.surface.find_entities_filtered{name="logistic-train-stop-input", position=stop.position, radius=2.5}
  local best, dist
  for _, e in pairs(input) do
    local d = (e.position.x-stop.position.x)^2 + (e.position.y-stop.position.y)^2
    if not dist or d < dist then best, dist = e, d end
  end
  if not best then return nil end
  local depot, net = false, nil
  for _, s in pairs(best.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green) or {}) do
    if s.signal.type == "virtual" then
      if s.signal.name == "ltn-depot" and s.count > 0 then depot = true
      elseif s.signal.name == "ltn-network-id" then net = s.count end
    end
  end
  if not depot then return nil end
  return net or settings.global["ltn-stop-default-network"].value
end

--- Networks of a Cybersyn combinator that makes a stop a depot: {signal name = mask}.
local SETTING = {["cybersyn-priority"]=true, ["cybersyn-request-threshold"]=true, ["cybersyn-fluid-request-threshold"]=true, ["cybersyn-locked-slots"]=true, ["cybersyn-reserved-fluid-capacity"]=true}
local function cybersyn_networks(comb)
  if not (comb and comb.valid) then return nil end
  local first = comb.get_or_create_control_behavior().parameters.first_signal
  local name = first and first.name
  if not name then return nil end
  local nets, each = {}, name == "signal-each"
  if not each then nets[name] = settings.global["cybersyn-network-flag"].value end
  local id = defines.wire_connector_id
  for _, s in pairs(comb.get_signals(id.combinator_input_red, id.combinator_input_green) or {}) do
    if each and s.signal.type == "virtual" and not SETTING[s.signal.name] or s.signal.name == name then nets[s.signal.name] = s.count end
  end
  return nets
end

--- net: a number from LTN or a table from Cybersyn. A complex only serves the trains of its own train network.
local function reachable(c, k, net)
  local mine = c.cfg[k.."_net"]
  if type(net) == "number" then return c.system == "ltn" and band(mine, net) ~= 0 end
  if c.system ~= "cybersyn" then return false end
  local s = B.signal(c, k)
  if s then return net[s.name] ~= nil and band(mine, net[s.name]) ~= 0 end
  for _, mask in pairs(net) do if band(mine, mask) ~= 0 then return true end end
  return false
end

function T.energy(c)
  local e = c.heat
  for n, a in pairs(c.fuel) do e = e + a * (U.item_fuel(n) or 0) end
  for n, a in pairs(c.fuel_fluid) do e = e + a * (U.fluid_fuel(n) or 0) end
  return e
end

--- Enough fuel to burn something? A rest of heat too small for a single item does not count.
function T.fueled(c) return T.energy(c) >= U.ITEM_J*U.set("fuel-multiplier") end

local function length(train)
  local l = 0
  for _, w in pairs(train.carriages) do l = l + w.prototype.joint_distance + w.prototype.connection_distance end
  return l
end

--- How many trains each track may call: one at the station and one behind it, as long as the stores can take both loads.
function T.limits(c)
  local fuel = T.fueled(c)
  local jobs = {a={}, b={}}
  c.waiting = 0
  for _, j in pairs(storage.jobs) do
    if j.id == c.id then c.waiting = c.waiting + 1; local l = jobs[j.lane]; l[#l+1] = j end
  end
  local room = {items = U.set("items-capacity") - U.sum(c.waste), fluids = U.set("fluid-capacity") - U.sum(c.waste_fluid)}
  local empty = {items = next(c.waste) == nil, fluids = next(c.waste_fluid) == nil}
  for k, l in pairs(jobs) do
    local n = 0
    if c.cfg[k.."_on"] and fuel and U.settled(c) then
      n = 2
      for _, what in pairs{"items","fluids"} do
        local m1, m2 = 0, 0                  -- the two largest loads on their way
        for _, j in pairs(l) do local x = j[what]; if x > m1 then m1, m2 = x, m1 elseif x > m2 then m2 = x end end
        if m1 > 0 and not (room[what] >= m1 + m2) then n = math.min(n, (room[what] >= m1 or empty[what]) and 1 or 0) end
      end
    end
    if c.stops[k].trains_limit ~= n then c.stops[k].trains_limit = n end
  end
  if c.waiting > 0 and not fuel and not c.warned then
    c.warned = true
    U.chat(c.force, {"disposal-complex.chat-no-fuel", U.stop_text(c.stops.a), c.waiting})
  elseif fuel then c.warned = nil end
end

local function job_records(train, c)
  local s = train.get_schedule()
  local names = {[c.stops.a.backer_name]=true, [c.stops.b.backer_name]=true}
  local found = {}
  for i, r in pairs(s.get_records() or {}) do if r.temporary and r.station and names[r.station] then found[#found+1] = i end end
  return s, found
end

--- Sends a train with leftovers to the best complex. early = the train is still on its way to a depot on another surface.
function T.dispatch(train, net, early)
  if storage.jobs[train.id] then return false end
  local cargo = U.cargo(train)
  if #cargo.list == 0 then return false end
  local front = train.front_stock
  local lane = cargo.items > 0 and "a" or "b"      -- the first track also has pumps, so mixed trains go there
  local list, why, bad = {}, nil, nil
  storage.retry[train.id] = nil
  local below = not early and front.surface.name == HALL
  local queue = {}
  for _, j in pairs(storage.jobs) do queue[j.id] = (queue[j.id] or 0) + 1 end
  for _, c in pairs(storage.complexes) do
    if below and c.core.valid and c.force == front.force and c.cfg[lane.."_on"] and reachable(c, lane, net) then
      -- too late: there is no way out of the hall for it
      if not why then why, bad = {"disposal-complex.chat-below", U.train_text(train), U.cargo_text(cargo.list)}, {c, "below"} end
    elseif c.core.valid and c.force == front.force and c.surface == front.surface
      and c.cfg[lane.."_on"] and reachable(c, lane, net) then
      local kept
      for _, x in pairs(cargo.list) do if c.cfg.keep[x.type.."/"..x.name] then kept = x end end
      if kept then
        if not why then why, bad = {"disposal-complex.chat-kept", U.train_text(train), "["..kept.type.."="..kept.name.."]"}, {c, "kept"} end
        storage.kept[train.id] = {train=train, id=c.id}
      elseif length(train) > 43 then if not why then why, bad = {"disposal-complex.chat-long", U.train_text(train)}, {c, "long"} end
      elseif not early or c.stops[lane].trains_limit > c.stops[lane].trains_count then
        local p = c.position
        list[#list+1] = {c=c, cost=(queue[c.id] or 0)*100000 + (T.fueled(c) and 0 or 1e9) + math.sqrt((p.x-front.position.x)^2+(p.y-front.position.y)^2)}
      end
    end
  end
  table.sort(list, function(x,y) return x.cost < y.cost end)
  for _, x in pairs(list) do
    local c = x.c
    local stop = c.stops[lane]
    local ok = game.train_manager.request_train_path{type="all-goals-accessible", train=train, goals={stop}, search_direction="any-direction-with-locomotives"}
    if ok.amount_accessible == 1 then
      -- Cybersyn may give a train it knows a new order at any moment, so it has to forget this one until it is empty
      if type(net) == "table" and remote.call("cybersyn", "get_train", train.id) then remote.call("cybersyn", "remove_train", train.id) end
      local s = train.get_schedule()
      local i = s.add_record{station=stop.backer_name, temporary=true, wait_conditions={{type="empty"}}}
      storage.jobs[train.id] = {train=train, id=c.id, lane=lane, items=cargo.items, fluids=cargo.fluids, first=cargo.items+cargo.fluids, tick=game.tick, log=Log.add(c, train, cargo, "coming")}
      storage.kept[train.id], storage.retry[train.id] = nil, nil
      T.limits(c)
      s.go_to_station(i)
      U.chat(c.force, {"disposal-complex.chat-called", U.train_text(train), U.stop_text(stop), U.cargo_text(cargo.list)})
      return true
    end
    if not why then why, bad = {"disposal-complex.chat-no-path", U.train_text(train), U.stop_text(stop)}, {c, "no-path"} end
    if not early then storage.retry[train.id] = {train=train, tick=game.tick} end
  end
  if why and (storage.told[train.id] or -1e9) < game.tick - 36000 then
    storage.told[train.id] = game.tick
    U.chat(front.force, why)
    Log.add(bad[1], train, cargo, bad[2])
  end
  return false
end

function T.check(train)
  if train.state ~= WAIT or not train.station or #U.cargo(train).list == 0 then return false end
  local net
  if train.station.name == "logistic-train-stop" then net = depot_network(train.station)
  elseif U.has("cybersyn") then
    local depot = remote.call("cybersyn", "get_depot", train.station.unit_number)
    net = depot and cybersyn_networks(depot.entity_comb)
  end
  return net and T.dispatch(train, net) or false
end

--- Looks at every parked train of the force: for a new complex and for the button in the window.
function T.scan(force)
  local n = 0
  for _, t in pairs(game.train_manager.get_trains{force=force, is_moving=false}) do if T.check(t) then n = n + 1 end end
  return n
end

--- LTN: a train leaves a requester with leftovers. Only used when its depot is on another surface (an underground depot),
--- because from there the train cannot find a way to the complex. The way down has a plain station of the same name
--- on the surface, so only stations with the depot signal count.
function T.left_requester(e)
  local train = e.train
  if not (train and train.valid) then return end
  local name
  for _, r in pairs((train.get_schedule().get_records()) or {}) do if not r.temporary then name = r.station break end end
  if not name then return end
  local surface = train.front_stock.surface
  for _, s in pairs(game.train_manager.get_train_stops{station_name=name, force=train.front_stock.force}) do
    if s.surface ~= surface and s.name == "logistic-train-stop" then
      local net = depot_network(s)
      if net then T.dispatch(train, net, true) return end
    end
  end
end

--- Cybersyn: a train stands in its depot with cargo.
function T.nonempty(e)
  local train = e.train_entity or e.train
  if not (train and train.valid) or not next(storage.complexes) then return end
  local depot = remote.call("cybersyn", "get_depot", e.depot_id)
  local net = depot and cybersyn_networks(depot.entity_comb)
  if net then T.dispatch(train, net) end
end
--- Cybersyn: a train leaves a requester. As with LTN this only matters when its depot is on another surface.
function T.status_changed(e)
  if e.old_status ~= UNLOADING or e.new_status ~= TO_DEPOT and e.new_status ~= TO_DEPOT_BYPASS or not next(storage.complexes) then return end
  local t = remote.call("cybersyn", "get_train", e.train_id)
  local train = t and t.entity
  if not (train and train.valid) or #U.cargo(train).list == 0 or train.front_stock.surface_index == t.depot_surface_id then return end
  local net = type(t.network_mask) == "table" and t.network_mask or t.network_name and {[t.network_name]=t.network_mask}
  if net then T.dispatch(train, net, true) end
end

--- The lane is done with the train: drop its record and let it go on.
function T.release(c, train)
  local s, found = job_records(train, c)
  for i = #found, 1, -1 do s.remove_record{schedule_index=found[i]} end
  if (s.get_record_count() or 0) > 0 then s.go_to_station(1) end
  T.finish(c, train)
end
--- The job of a train is over: it was unloaded, or it never came.
function T.finish(c, train, id)
  local j = storage.jobs[id or train.id]
  if not j then return end
  storage.jobs[id or train.id] = nil
  if not j.arrived then Log.set(c, j.log, "lost") return end
  Log.set(c, j.log, "done")
  c.stat.trains = c.stat.trains + 1
  if train.valid then U.chat(c.force, {"disposal-complex.chat-done", U.train_text(train)}) end
end
--- A train leaves its track by itself as soon as it is empty.
function T.left(c, train)
  if #U.cargo(train).list == 0 then T.finish(c, train) end
end

--- Forgets jobs that ended some other way: the player emptied the train, changed its schedule or removed it.
function T.clean()
  for id, j in pairs(storage.jobs) do
    local c = storage.complexes[j.id]
    if not j.train.valid then
      if c then T.finish(c, j.train, id) else storage.jobs[id] = nil end
    elseif not c then
      storage.jobs[id] = nil
      local s = j.train.get_schedule()
      for i = s.get_record_count() or 0, 1, -1 do
        local r = s.get_record{schedule_index=i}
        if r.temporary and r.station and (r.station == j.name_a or r.station == j.name_b) then s.remove_record{schedule_index=i} end
      end
      if (s.get_record_count() or 0) > 0 and not j.train.manual_mode then s.go_to_station(1) end
    else
      j.name_a, j.name_b = c.stops.a.backer_name, c.stops.b.backer_name
      local s, found = job_records(j.train, c)
      if #found == 0 then T.finish(c, j.train, id)
      elseif c.lanes.a.train ~= j.train and c.lanes.b.train ~= j.train and #U.cargo(j.train).list == 0 then
        for i = #found, 1, -1 do s.remove_record{schedule_index=found[i]} end
        if (s.get_record_count() or 0) > 0 and not j.train.manual_mode then s.go_to_station(1) end
        T.finish(c, j.train, id)
      end
    end
  end
  for id, k in pairs(storage.kept) do
    if not k.train.valid or not storage.complexes[k.id] or k.train.state ~= WAIT or #U.cargo(k.train).list == 0 then storage.kept[id] = nil end
  end
  -- the way may have been repaired: look again once a minute, one train at a time
  local due
  for id, r in pairs(storage.retry) do
    if not r.train.valid or r.train.state ~= WAIT or #U.cargo(r.train).list == 0 then storage.retry[id] = nil
    elseif r.tick <= game.tick - 3600 and (not due or r.tick < due.tick) then due = r end
  end
  if due then due.tick = game.tick; T.check(due.train) end
  for id, t in pairs(storage.told) do if t < game.tick - 36000 then storage.told[id] = nil end end
end
return T

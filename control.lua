local U = require("scripts.util")
local B = require("scripts.building")
local T = require("scripts.trains")
local Work = require("scripts.work")
local Gui = require("scripts.gui")
local Log = require("scripts.log")
local Place = require("scripts.place")
local NAME = "disposal-complex"

local function init()
  for _, k in pairs{"complexes","stops","jobs","open","told","reach","kept","retry","refused"} do storage[k] = storage[k] or {} end
end
local function network_events()
  if remote.interfaces["logistic-train-network"] then
    script.on_event(remote.call("logistic-train-network","on_requester_remaining_cargo"), T.left_requester)
  end
  if remote.interfaces["cybersyn"] then
    script.on_event(remote.call("cybersyn","get_on_train_nonempty_in_depot"), T.nonempty)
    script.on_event(remote.call("cybersyn","get_on_train_status_changed"), T.status_changed)
  end
end
script.on_init(function() init(); network_events() end)
script.on_load(network_events)
script.on_configuration_changed(function()
  init()
  -- the complex of 0.1.0 was much smaller: take it down and leave the item where it stood
  for id, c in pairs(storage.complexes) do
    if c.v ~= 2 then
      storage.complexes[id] = nil
      for _, s in pairs(c.stops) do if s.valid then storage.stops[s.unit_number] = nil; s.destroy{raise_destroy=true} end end
      for _, e in pairs{c.hatch, c.tank, c.comb} do if e.valid then e.destroy() end end
      for _, r in pairs(c.rails) do if r.valid and not r.destroy() and r.valid then r.minable_flag = true; r.destructible = true end end
      if c.core.valid then c.core.destroy() end
      c.surface.spill_item_stack{position=c.position, stack={name=NAME, count=1}, enable_looted=true, force=c.force}
      c.force.print{"disposal-complex.chat-old", "[gps="..math.floor(c.position.x)..","..math.floor(c.position.y)..","..c.surface.name.."]"}
    end
  end
  for _, p in pairs(game.players) do Gui.close(p) end      -- the window may look different now
  T.clean()
  for _, c in pairs(storage.complexes) do
    if c.system == nil then c.system = "ltn" end             -- up to 0.3.0 there was only LTN
    if not c.stops.c.valid or c.system == "cybersyn" and not (c.cyb and c.cyb.valid) then B.turn(c, true) end
    if c.lanes.a.train and not c.lanes.a.train.valid then c.lanes.a.train = nil end
  end
  for _, c in pairs(storage.complexes) do Log.init(c); B.wipe(c.fx); c.fx = nil; for _, l in pairs(c.lanes) do B.wipe(l.hoses); l.hoses = nil end end       -- pictures may have changed: draw them anew
  -- a fuel can disappear together with its mod
  for _, c in pairs(storage.complexes) do
    for _, t in pairs{c.waste, c.fuel} do for n in pairs(t) do if not prototypes.item[n] then t[n] = nil end end end
    for _, t in pairs{c.waste_fluid, c.fuel_fluid} do for n in pairs(t) do if not prototypes.fluid[n] then t[n] = nil end end end
    if c.cfg.solid and not U.item_fuel(c.cfg.solid) then c.cfg.solid = nil end
    if c.cfg.fluid and not U.fluid_fuel(c.cfg.fluid) then c.cfg.fluid = nil end
    for k in pairs(c.cfg.keep) do local ty, n = k:match("^(%a+)/(.+)$"); if not prototypes[ty][n] then c.cfg.keep[k] = nil end end
    for _, w in pairs(c.cranes) do B.wipe(w.draw); w.draw = nil; if w.hold then for i = #w.hold, 1, -1 do if not prototypes.item[w.hold[i].name] then table.remove(w.hold, i) end end end end
  end
end)

local filter = {{filter="name", name=NAME}}
local PLACER = NAME.."-placer"
local placed = {{filter="name", name=NAME}, {filter="name", name=PLACER}, {filter="ghost_name", name=PLACER}}
local function built(e)
  local core = e.entity
  if core and core.valid and (core.name == PLACER or core.name == "entity-ghost" and core.ghost_name == PLACER) then core = Place.here(e) end
  if not (core and core.valid and core.name == NAME) then return end
  local tags = e.tags and e.tags[NAME]
  if tags then tags.keep = tags.keep or {} end
  local c = B.create(core, tags)
  Work.round(c)
  T.scan(core.force)
end
for _, n in pairs{"on_built_entity","on_robot_built_entity","script_raised_built","script_raised_revive"} do script.on_event(defines.events[n], built, placed) end

local function removed(e)
  local c = e.entity.valid and storage.complexes[e.entity.unit_number]
  if not c then return end
  if e.buffer then
    local inv = c.hatch.get_inventory(defines.inventory.chest)
    for _, i in pairs(inv.get_contents()) do c.fuel[i.name] = (c.fuel[i.name] or 0) + i.count end
    if U.sum(c.fuel) > 200 then B.crates(c)
    else for n, a in pairs(c.fuel) do if a >= 1 then e.buffer.insert{name=n, count=math.floor(a)} end end end
  end
  B.destroy(c)
  T.clean()
end
for _, n in pairs{"on_player_mined_entity","on_robot_mined_entity","on_entity_died","script_raised_destroy"} do script.on_event(defines.events[n], removed, filter) end

script.on_event(defines.events.on_train_changed_state, function(e)
  local train = e.train
  if train.state == defines.train_state.wait_station and train.station then
    local s = storage.stops[train.station.unit_number]
    if s then
      storage.complexes[s.id].lanes[s.lane].train = train
      local j = storage.jobs[train.id]
      if j then j.arrived = true; Log.set(storage.complexes[s.id], j.log, "unloading") end
      return
    end
    if next(storage.complexes) then T.check(train) end
  elseif e.old_state == defines.train_state.wait_station then
    for _, c in pairs(storage.complexes) do for _, l in pairs(c.lanes) do if l.train == train then l.train = nil; T.left(c, train) end end end
  end
end)

script.on_event(defines.events.on_tick, function(e)
  if not next(storage.complexes) then return end
  Work.tick(e.tick)
  if e.tick % 30 == 0 then for i in pairs(storage.open) do Gui.refresh(i) end end
  if e.tick % 300 == 0 then T.clean() end
end)

-- The building is 160 tiles wide, and the game measures reach to its middle. So the reach of the character grows
-- while the complex is in hand or under the cursor of somebody who stands next to it.
local FAR = 130
local function near(p, e)
  if e.surface ~= p.surface then return false end
  local dx = math.max(0, math.abs(p.position.x-e.position.x)-80)
  local dy = math.max(0, math.abs(p.position.y-e.position.y)-66)
  return dx*dx + dy*dy <= 20*20
end
local function reach(e)
  local p = game.get_player(e.player_index)
  if not p.character then storage.reach[p.index] = nil return end
  local had = storage.reach[p.index]
  if had and had.character ~= p.character then had = nil end
  had = had or {character=p.character, build=0, reach=0}
  local s = p.cursor_stack
  local held = s and s.valid_for_read and s.name == NAME or p.cursor_ghost and (p.cursor_ghost.name.name or p.cursor_ghost.name) == NAME
  local build = held and FAR or 0
  local r = p.selected and p.selected.name == NAME and near(p, p.selected) and FAR or 0
  if build ~= had.build then p.character_build_distance_bonus = math.max(0, p.character_build_distance_bonus + build - had.build); had.build = build end
  if r ~= had.reach then p.character_reach_distance_bonus = math.max(0, p.character_reach_distance_bonus + r - had.reach); had.reach = r end
  storage.reach[p.index] = (build > 0 or r > 0) and had or nil
end
script.on_event({defines.events.on_player_cursor_stack_changed, defines.events.on_selected_entity_changed}, reach)

script.on_event("disposal-complex-open", function(e)
  local p = game.get_player(e.player_index)
  local c = p.selected and p.selected.name == NAME and storage.complexes[p.selected.unit_number]
  if not c or not p.is_cursor_empty() then return end
  if c.force ~= p.force or not (near(p, c.core) or p.controller_type == defines.controllers.remote) then return end
  Gui.open(p, c)
end)
script.on_event(defines.events.on_gui_closed, function(e) if e.element and e.element.valid and e.element.name == NAME then Gui.close(game.get_player(e.player_index)) end end)
script.on_event(defines.events.on_gui_click, Gui.click)
script.on_event(defines.events.on_gui_confirmed, Gui.confirmed)
script.on_event({defines.events.on_gui_text_changed, defines.events.on_gui_elem_changed, defines.events.on_gui_checked_state_changed, defines.events.on_gui_switch_state_changed}, Gui.changed)
script.on_event(defines.events.on_player_removed, function(e) storage.open[e.player_index] = nil; storage.reach[e.player_index] = nil end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(e)
  if e.setting == "disposal-complex-names" then for _, c in pairs(storage.complexes) do B.rename(c) end end
  if e.setting == "disposal-complex-chat" and e.player_index then Gui.refresh(e.player_index) end
end)

script.on_event(defines.events.on_entity_settings_pasted, function(e)
  local a, b = storage.complexes[e.source.unit_number or 0], storage.complexes[e.destination.unit_number or 0]
  if not (a and b and a ~= b) then return end
  local base = b.cfg.base
  b.cfg = table.deepcopy(a.cfg); b.cfg.base = base
  local inv = b.hatch.get_inventory(defines.inventory.chest)
  for _, i in pairs(inv.get_contents()) do b.fuel[i.name] = (b.fuel[i.name] or 0) + i.count end
  inv.clear()
  B.hatch(b)
end)

local INNER = {}
for _, n in pairs{"logistic-train-stop","logistic-train-stop-input","logistic-train-stop-output","train-stop","cybersyn-combinator"} do if prototypes.entity[n] then INNER[#INNER+1] = n end end
-- a blueprint keeps the building and its settings; the hidden LTN station inside stays out of it
script.on_event(defines.events.on_player_setup_blueprint, function(e)
  local map = e.mapping.get()
  local bp = e.stack or e.record
  if not bp then return end
  local hit, drop = false, {}
  local inner = {}
  for _, c in pairs(storage.complexes) do
    for _, x in pairs(c.surface.find_entities_filtered{name=INNER, position=c.stops.c.position, radius=3.5}) do inner[x.unit_number] = true end
  end
  if not next(inner) then return end
  for i, x in pairs(map) do
    if x.valid and x.unit_number then
      if x.name == NAME and storage.complexes[x.unit_number] then
        local cfg = table.deepcopy(storage.complexes[x.unit_number].cfg); cfg.base = nil
        bp.set_blueprint_entity_tag(i, NAME, cfg); hit = true
      elseif inner[x.unit_number] then drop[i] = true; hit = true end
    end
  end
  if hit and next(drop) then
    local keep = {}
    for _, x in pairs(bp.get_blueprint_entities() or {}) do if not drop[x.entity_number] then keep[#keep+1] = x end end
    bp.set_blueprint_entities(keep)
  end
end)

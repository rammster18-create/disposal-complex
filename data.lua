local G = "__disposal-complex__/graphics/"
local Art = require("art")
local F = Art.files
local empty = util.empty_sprite()
local hidden_flags = {"not-blueprintable","not-deconstructable","not-upgradable","not-in-kill-statistics","not-rotatable","not-repairable","placeable-neutral","player-creation"}
local OY = -2                              -- the middle of the building is 2 tiles below the zero of the plan

local function strip(e)
  e.minable, e.next_upgrade, e.fast_replaceable_group, e.placeable_by, e.factoriopedia_alternative = nil, nil, nil, nil, nil
  e.hidden, e.hidden_in_factoriopedia = true, true
  return e
end
local function pic(name, extra)
  local f = F[name]
  local s = {filename = G..name..".png", width = f.w, height = f.h, scale = f.scale or 1}
  if f.shift then s.shift = {f.shift[1], f.shift[2]} end
  for k, x in pairs(extra or {}) do s[k] = x end
  return s
end
local function group(prefix, extra)
  local l, i = {}, 0
  while F[prefix..i] do l[#l+1] = pic(prefix..i, extra); i = i + 1 end
  return l
end

local floor = {}
for r = 0, 3 do for q = 0, 3 do local s = pic("base-"..r..q); s.shift[2] = s.shift[2] + OY; floor[#floor+1] = s end end

local core = {
  type = "simple-entity-with-owner", name = "disposal-complex",
  icon = G.."icon.png", icon_size = 64,
  flags = {"placeable-neutral","placeable-player","player-creation","not-rotatable"},
  minable = {mining_time = 2, result = "disposal-complex"},
  placeable_by = {item="disposal-complex", count=1},
  max_health = 20000, corpse = "big-remnants", dying_explosion = "massive-explosion",
  build_grid_size = 2, tile_width = 160, tile_height = 132, remove_decoratives = "true",
  collision_box = {{-79.9,-65.9},{79.9,65.9}}, selection_box = {{-80,-66},{80,66}}, selection_priority = 49,       -- above the ore below it, under the trains and the things inside it (50)
  collision_mask = {layers = {item=true, object=true, player=true, water_tile=true, is_object=true, is_lower_object=true}},
  render_layer = "floor", picture = {layers = floor},
  map_color = {0.75,0.35,0.1},
  resistances = {{type="fire", percent=100},{type="impact", percent=80}},
}

-- What the player holds. The game checks the whole ground of a held building again and again, and in a forest that
-- is too much for 160x132 tiles. This one collides with nothing; the script looks at the ground once, at the click.
local placer = {
  type = "simple-entity-with-owner", name = "disposal-complex-placer",
  localised_name = {"entity-name.disposal-complex"}, localised_description = {"entity-description.disposal-complex"},
  icon = G.."icon.png", icon_size = 64, hidden = true, hidden_in_factoriopedia = true, factoriopedia_alternative = "disposal-complex",
  flags = {"placeable-neutral","placeable-player","player-creation","not-rotatable","not-on-map","not-in-kill-statistics"},
  max_health = 1, build_grid_size = 2, tile_width = 4, tile_height = 4,
  collision_box = {{-1.9,-1.9},{1.9,1.9}}, selection_box = {{-2,-2},{2,2}}, collision_mask = {layers = {}},
  picture = {filename = G.."preview.png", width = 1312, height = 1088, scale = 4},
}

-- the tracks are part of the ground picture, so the rails themselves stay invisible
local none = {north={}, northeast={}, east={}, southeast={}, south={}, southwest={}, west={}, northwest={}}
local function rail(kind, name)
  local e = strip(table.deepcopy(data.raw[kind][kind]))
  e.name, e.flags = name, {"placeable-neutral","player-creation","not-blueprintable","not-deconstructable","not-upgradable","building-direction-8-way"}
  e.localised_name = {"entity-name.disposal-complex-rail"}
  e.deconstruction_alternative = nil
  e.minable = {mining_time = 0.2}
  e.selection_priority = 1
  local p = table.deepcopy(none)
  p.render_layers = e.pictures.render_layers
  e.pictures = p
  return e
end
local function signal(kind)
  local e = strip(table.deepcopy(data.raw[kind][kind]))
  e.name, e.flags = "disposal-complex-"..kind, {"not-blueprintable","not-deconstructable","not-upgradable","not-in-kill-statistics","placeable-neutral","player-creation","building-direction-16-way","filter-directions"}
  e.localised_name = {"entity-name.disposal-complex-signal"}
  return e
end

local stop = strip(table.deepcopy(data.raw["train-stop"]["train-stop"]))
stop.name, stop.flags = "disposal-complex-stop", hidden_flags

local hatch = strip(table.deepcopy(data.raw["logistic-container"]["requester-chest"]))
hatch.name, hatch.flags = "disposal-complex-hatch", hidden_flags
hatch.localised_description = {"entity-description.disposal-complex-hatch"}
hatch.inventory_size, hatch.inventory_type, hatch.trash_inventory_size = 40, "with_filters_and_bar", 0
hatch.collision_box, hatch.selection_box = {{-2.9,-0.9},{2.9,0.9}}, {{-3,-1},{3,1}}
hatch.picture = empty
hatch.robot_door = nil
hatch.circuit_wire_max_distance, hatch.circuit_connector = 0, nil
-- the same hatch without robots: a logistic chest outside of a robot network would blink all the time
local plain = strip(table.deepcopy(data.raw["container"]["steel-chest"]))
plain.name, plain.flags = "disposal-complex-hatch-plain", hidden_flags
plain.localised_name = {"entity-name.disposal-complex-hatch"}
plain.localised_description = {"entity-description.disposal-complex-hatch"}
plain.inventory_size, plain.inventory_type = 40, "with_filters_and_bar"
plain.collision_box, plain.selection_box = table.deepcopy(hatch.collision_box), table.deepcopy(hatch.selection_box)
plain.picture = empty
plain.circuit_wire_max_distance, plain.circuit_connector = 0, nil

local tank = strip(table.deepcopy(data.raw["storage-tank"]["storage-tank"]))
tank.name, tank.flags = "disposal-complex-fuel-tank", {"not-blueprintable","not-deconstructable","not-upgradable","placeable-neutral","player-creation"}
tank.collision_box, tank.selection_box = {{-0.9,-0.9},{0.9,0.9}}, {{-1,-1},{1,1}}
tank.fluid_box = {volume = 10000, pipe_connections = {{position = {0.5,0.5}, direction = defines.direction.south}}, pipe_covers = pipecoverspictures(), hide_connection_info = false}
tank.window_bounding_box = {{0,0},{0,0}}
tank.pictures = {picture = empty, window_background = empty, fluid_background = empty, flow_sprite = empty, gas_flow = util.empty_animation and util.empty_animation() or empty}
tank.circuit_wire_max_distance, tank.circuit_connector = 0, nil
tank.water_reflection = nil

local comb = strip(table.deepcopy(data.raw["constant-combinator"]["constant-combinator"]))
comb.name = "disposal-complex-signals"
comb.flags = {"not-blueprintable","not-deconstructable","not-upgradable","not-on-map","placeable-off-grid","hide-alt-info","not-in-kill-statistics"}
comb.collision_box, comb.selection_box, comb.selectable_in_game = nil, nil, false
comb.collision_mask = {layers = {}}
comb.sprites, comb.activity_led_sprites = empty, empty
comb.activity_led_light, comb.draw_circuit_wires, comb.draw_copper_wires = nil, false, false

-- the Cybersyn combinator inside needs a little electricity of its own
local pole = strip(table.deepcopy(data.raw["electric-pole"]["small-electric-pole"]))
pole.name, pole.flags = "disposal-complex-pole", {"not-blueprintable","not-deconstructable","not-upgradable","not-on-map","placeable-off-grid","hide-alt-info","not-in-kill-statistics"}
pole.collision_box, pole.selection_box, pole.selectable_in_game = nil, nil, false
pole.collision_mask = {layers = {}}
pole.supply_area_distance, pole.maximum_wire_distance, pole.auto_connect_up_to_n_wires = 2.5, 0, 0
pole.pictures = {filename = "__core__/graphics/empty.png", width = 1, height = 1, direction_count = 1}
pole.connection_points = {{wire = {}, shadow = {}}}
pole.radius_visualisation_picture, pole.water_reflection, pole.integration_patch = nil, nil, nil
pole.draw_copper_wires, pole.draw_circuit_wires = false, false
local power = {type = "electric-energy-interface", name = "disposal-complex-power", icon = G.."icon.png", icon_size = 64, hidden = true, hidden_in_factoriopedia = true,
  flags = table.deepcopy(pole.flags), max_health = 100, collision_mask = {layers = {}}, selectable_in_game = false,
  energy_source = {type = "electric", usage_priority = "tertiary", buffer_capacity = "50kJ", input_flow_limit = "0W", output_flow_limit = "20kW", render_no_power_icon = false, render_no_network_icon = false},
  energy_production = "20kW", energy_usage = "0W", picture = empty}

-- Pyanodon and other overhauls may lack some of these
local function existing(list) local r = {} for _, n in pairs(list) do if data.raw.technology[n] and not data.raw.technology[n].hidden then r[#r+1] = n end end return r end
local ingredients = {}
for _, i in pairs{{"steel-plate",1000},{"concrete",2000},{"iron-gear-wheel",500},{"electronic-circuit",200},{"pipe",500},{"stone-furnace",100},{"rail",300},{"logistic-train-stop",3}} do
  local it = data.raw.item[i[1]] or data.raw["rail-planner"][i[1]]
  if it and not it.hidden then ingredients[#ingredients+1] = {type="item", name=i[1], amount=i[2]} end
end

data:extend{
  core, placer, rail("straight-rail","disposal-complex-rail"), rail("curved-rail-a","disposal-complex-rail-a"), rail("curved-rail-b","disposal-complex-rail-b"),
  signal("rail-signal"), signal("rail-chain-signal"), stop, hatch, plain, tank, comb, pole, power,
  {type="item", name="disposal-complex", icon=G.."icon.png", icon_size=64, subgroup=data.raw["item-subgroup"]["py-void"] and "py-void" or "train-transport", order="z[disposal-complex]", place_result="disposal-complex-placer", localised_name={"entity-name.disposal-complex"}, localised_description={"entity-description.disposal-complex"}, stack_size=1},
  {type="recipe", name="disposal-complex", enabled=false, energy_required=30,
    ingredients=ingredients,
    results={{type="item",name="disposal-complex",amount=1}}},
  {type="technology", name="disposal-complex", icon=G.."technology.png", icon_size=256,
    prerequisites=existing{data.raw.technology["logistic-train-network"] and "logistic-train-network" or "cybersyn-train-network","fluid-wagon","concrete"},
    effects={{type="unlock-recipe",recipe="disposal-complex"}},
    unit={count=300,time=30,ingredients={{"automation-science-pack",1},{"logistic-science-pack",1}}}},
  {type="custom-input", name="disposal-complex-open", key_sequence="", linked_game_control="open-gui"},
}

---------------------------------------------------------------- pictures the script draws
local function sprite(name, extra)
  local s = pic(name, extra); s.type, s.name = "sprite", "disposal-complex-"..name
  data:extend{s}
end
local function animation(name, speed, extra)
  local f = F[name]
  local a = pic(name, extra)
  a.type, a.name, a.frame_count, a.line_length, a.animation_speed = "animation", "disposal-complex-"..name, f.frames, f.line, speed
  data:extend{a}
end
data:extend{
  {type="sprite", name="disposal-complex-top", layers=group("top-")},
  {type="sprite", name="disposal-complex-windows", layers=group("win-", {draw_as_glow=true})},
}
for _, n in pairs{"dump-side","dump-left","dump-up","dump-down","dump-side-full","dump-left-full","dump-up-full","dump-down-full","tanker-side","tanker-left","tanker-up","tanker-down",
  "loader-side","loader-left","loader-up","loader-down","loader-side-full","loader-left-full","loader-up-full","loader-down-full",
  "crane-base","crane-top","crane-shadow","grab-open","grab-closed","barrier-post","barrier-boom","headlights","rope"} do sprite(n) end
local bulbs = {}
for i, p in pairs(Art.bulb) do bulbs[i] = {filename=G.."bulb.png", width=64, height=64, scale=1, shift={p[1],p[2]}, draw_as_glow=true} end
data:extend{{type="sprite", name="disposal-complex-bulbs", layers=bulbs}}
sprite("lamps-light", {scale=8})
for i, h in pairs(Art.hose) do for _, n in pairs{"hose","hose-mark"} do
  data:extend{{type="sprite", name="disposal-complex-"..n.."-"..i, filename=G..n..".png", x=h[1], y=h[2], width=h[3], height=h[4], shift={h[5],h[6]}, scale=32/48}}
end end
for i = 1, #Art.mouth do local s = pic("mouth", {x=(i-1)*F.door.w, width=F.door.w}); s.type, s.name = "sprite", "disposal-complex-mouth-"..i; data:extend{s} end
for _, k in pairs{"heap","heap-coal"} do for i = 1, F[k].n do local s = pic(k, {x=(i-1)*F[k].w}); s.type, s.name = "sprite", "disposal-complex-"..k.."-"..i; data:extend{s} end end
animation("door", 1)
animation("fire", 0.5, {draw_as_glow=true})
animation("flare", 0.5, {draw_as_glow=true})
animation("fan", 0.6)
animation("smoke", 0.3)
animation("steam", 0.25)
require("style")

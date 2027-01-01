-- Putting the complex on the ground. The player holds a light stand-in (see data.lua); the ground is checked here, once.
local Place = {}
local NAME = "disposal-complex"
local HX, HY = 80, 66
local LAYERS = {"item","object","player","is_object","is_lower_object"}
local NATURE = {"tree","simple-entity","cliff","plant"}
local SKIP = {tree=true, ["simple-entity"]=true, cliff=true, plant=true, character=true, ["item-entity"]=true, corpse=true, ["character-corpse"]=true, fish=true}

--- What stands in the way: number of plants and rocks, everything else, and whether there is water.
--- A forest holds more than ten thousand trees, so they are only counted here.
local function look(surface, at)
  local box = {{at.x-HX+0.1, at.y-HY+0.1}, {at.x+HX-0.1, at.y+HY-0.1}}
  local function of(types) return {area=box, collision_mask=LAYERS, type=types} end
  local nature = surface.count_entities_filtered(of(NATURE))
  local people = surface.find_entities_filtered{area=box, type="character"}
  local items = surface.find_entities_filtered{area=box, type="item-entity"}
  local other = {}
  local soft = surface.count_entities_filtered(of{"character","item-entity","corpse","character-corpse","fish"})
  if surface.count_entities_filtered{area=box, collision_mask=LAYERS} > nature + soft then
    for _, x in pairs(surface.find_entities_filtered{area=box, collision_mask=LAYERS}) do if not SKIP[x.type] then other[#other+1] = x end end
  end
  local wet = surface.count_tiles_filtered{area=box, collision_mask="water_tile", limit=1} > 0
  return nature, other, wet, people, items, of(NATURE)
end

local function say(player, at, text)
  if not player then return end
  player.create_local_flying_text{text=text, position=at, time_to_live=300, speed=0.3}
  player.print(text)
  player.play_sound{path="utility/cannot_build"}
end
local function mark(player, surface, list)      -- show the first ones for some seconds
  if not player then return end
  for i = 1, math.min(#list, 60) do
    local b = list[i].bounding_box
    rendering.draw_rectangle{color={1,0.15,0.1}, width=3, left_top=b.left_top, right_bottom=b.right_bottom, surface=surface, players={player}, time_to_live=600}
  end
end
local function give_back(e, player, surface, at, force, quality)
  local stack = {name=NAME, count=1, quality=quality}
  if player then
    local hand = player.cursor_stack
    if hand and not hand.valid_for_read and hand.can_set_stack(stack) and not player.cursor_ghost then hand.set_stack(stack) return end
    if player.insert(stack) > 0 then return end
  end
  surface.spill_item_stack{position=at, stack=stack, enable_looted=true, force=force}
end

--- The stand-in was put down: replace it by the complex, or by its ghost. Returns the complex when it stands.
function Place.here(e)
  local x = e.entity
  local ghost = x.name == "entity-ghost"
  local surface, at, force, quality, tags = x.surface, x.position, x.force, x.quality.name, ghost and x.tags or e.tags
  local player = e.player_index and game.get_player(e.player_index) or nil
  x.destroy()
  local old = player and storage.refused[player.index]
  if old and old.tick > game.tick - 30 then           -- the button is still held: do not look at every step of the mouse
    old.tick = game.tick
    if not ghost then give_back(e, player, surface, at, force, quality) end
    return
  end
  local nature, other, wet, people, items, plants = look(surface, at)
  local text
  if wet then text = {"disposal-complex.place-water"}
  elseif #other > 0 then text = {"disposal-complex.place-other", #other, other[1].type == "entity-ghost" and other[1].ghost_localised_name or other[1].localised_name}
  elseif nature > 0 and not ghost then text = {"disposal-complex.place-nature", nature} end
  local core
  if not text then
    if ghost then
      local g = surface.create_entity{name="entity-ghost", inner_name=NAME, position=at, force=force, player=player, quality=quality}
      if g then
        if tags then g.tags = tags end
        if nature > 0 then
          for _, n in pairs(surface.find_entities_filtered(plants)) do if n.minable then n.order_deconstruction(force, player) end end
          if player then player.print{"disposal-complex.place-ghost", nature} end
        end
        return
      end
    else
      -- people inside walk out, things on the ground are picked up
      for _, p in pairs(people) do
        local to = surface.find_non_colliding_position(p.name, {p.position.x, at.y+HY+4}, 30, 0.5)
        if to then p.teleport(to) end
      end
      for _, i in pairs(items) do if i.valid then if player then player.insert(i.stack) end i.destroy() end end
      core = surface.create_entity{name=NAME, position=at, force=force, player=player, quality=quality, raise_built=false}
      if core and player then core.last_user = player end
    end
    if core then return core end
    text = {"disposal-complex.place-no"}
  end
  if player then storage.refused[player.index] = {tick=game.tick} end
  say(player, at, text)
  plants.limit = 60
  mark(player, surface, #other > 0 and other or nature > 0 and surface.find_entities_filtered(plants) or {})
  if not ghost then give_back(e, player, surface, at, force, quality) end
end
return Place

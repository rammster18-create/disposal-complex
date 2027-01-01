local U = require("scripts.util")
local B = require("scripts.building")
local T = require("scripts.trains")
local Fx = require("scripts.fx")
local Log = require("scripts.log")
local Files = require("art").files
local Crane = {foot=Files["crane-base"].foot, ring=Files["crane-base"].ring, reach=Files["crane-top"].reach}
local Work = {}
local STEP = 30                       -- ticks between two rounds of a complex
local ITEM_J, FLUID_J = U.ITEM_J, U.FLUID_J
local ITEM_P = 0.15                   -- Pyanodon burner: 30 pollution a minute at the same speed
local GRAB = 1000
local FLUID_RATE = 1500               -- a second and wagon
local SPEED_X, SPEED_A, SPEED_H = 0.2, 0.009, 0.035
-- cranes: a portal on rails (foot: y of the front rail) with an upper part that turns on it.
-- over, drop: orientation of the boom above the track and above the bunkers; the two big cranes turn outwards and never meet.
-- up, down, bunker: length of the rope when raised, above a wagon, in a bunker.
local CRANE = {
  a1 = {lane="a", scale=1, foot=-9.2, over=0.478, drop=0.945, up=1.6, down=3.3, bunker=3.7, home=-36, lim=40},
  a2 = {lane="a", scale=1, foot=-9.2, over=0.522, drop=0.055, up=1.6, down=3.3, bunker=3.7, home=36, lim=40},
  c  = {lane="c", scale=0.62, foot=44.8, over=0.055, drop=0.5, up=1.0, down=2.5, bunker=3.1, home=-20, lim=40},
}
local APART = 9.5                     -- between the two big cranes
for _, K in pairs(CRANE) do
  K.y = K.foot - Crane.foot*K.scale                       -- the slewing ring on the picture
  K.reach = Crane.reach*K.scale
  K.shift = K.reach*math.sin(2*math.pi*K.over)                -- the crane stands this far left of the wagon
end

---------------------------------------------------------------- storage
local function add(t, name, n) t[name] = (t[name] or 0) + n end
function Work.store_item(c, name, quality, n)
  if U.item_fuel(name) then
    local m = math.min(n, math.max(0, U.set("fuel-items-capacity") - U.sum(c.fuel)))
    if m > 0 then add(c.fuel, name, m); n = n - m end
  end
  if n > 0 then add(c.waste, name, n) end
end
function Work.store_fluid(c, name, n)
  if U.fluid_fuel(name) then
    local m = math.min(n, math.max(0, U.set("fuel-fluid-capacity") - U.sum(c.fuel_fluid)))
    if m > 0 then add(c.fuel_fluid, name, m); n = n - m end
  end
  if n > 0 then add(c.waste_fluid, name, n) end
end

---------------------------------------------------------------- cranes
local function crane(c, k)
  local w, K = c.cranes[k], CRANE[k]
  if w and not w.a then                -- a crane of version 0.4.0 and older
    B.wipe(w.draw)
    for _, i in pairs(w.hold or {}) do Work.store_item(c, i.name, nil, i.count) end
    w = nil
  end
  -- a: 0 above the bunkers, 1 above the track
  if not w then w = {x=K.home, a=0, h=0, state="idle", hold=nil}; c.cranes[k] = w end
  if not w.draw or not w.draw.top.valid then
    -- inside one layer the game puts the picture with the larger y on top, so every part has a layer of its own
    local at = U.pos(c, w.x, K.y)
    local function sprite(name, extra)
      local t = {sprite="disposal-complex-"..name, target=at, surface=c.surface, x_scale=K.scale, y_scale=K.scale, render_layer="higher-object-above"}
      for a, x in pairs(extra or {}) do t[a] = x end
      return rendering.draw_sprite(t)
    end
    w.draw = {shadow=sprite("crane-shadow", {render_layer="higher-object-under"}), base=sprite("crane-base"), rope=sprite("rope", {render_layer="train-stop-top"}),
      load=sprite("grab-open", {x_scale=1, y_scale=1, visible=false, render_layer="train-stop-top"}), grab=sprite("grab-open", {render_layer="item-in-inserter-hand"}), top=sprite("crane-top", {render_layer="above-inserters"})}
    w.drawn = nil
    if w.hold and w.hold[1] then w.draw.grab.sprite = "disposal-complex-grab-closed"; w.draw.load.sprite = "item/"..w.hold[1].name; w.draw.load.visible = true end
  end
  return w
end
--- Where the end of the boom is, and how the boom is turned.
local function boom(K, w)
  local s = w.a*w.a*(3-2*w.a)          -- starts and stops softly
  local o = K.drop + (K.over-K.drop)*s
  return w.x + K.reach*math.sin(2*math.pi*o), K.y - K.reach*math.cos(2*math.pi*o), o
end
local function place(c, k, w)
  local key = w.x*1000000 + w.a*10000 + w.h
  if w.drawn == key then return end
  w.drawn = key
  local d, K = w.draw, CRANE[k]
  local x, y, o = boom(K, w)
  local down = w.a > 0.5 and K.down or K.bunker
  local gy = y + K.up + (down-K.up)*w.h
  local size = K.scale*(1.12-0.12*w.h)                        -- a raised grab is nearer to the eye
  local ring = Crane.ring
  d.base.target = U.pos(c, w.x - ring[1]*K.scale, K.y - ring[2]*K.scale)
  d.top.target, d.top.orientation = U.pos(c, w.x, K.y), o
  d.shadow.target, d.shadow.orientation = U.pos(c, w.x + 2.6*K.scale, K.y + 5.6*K.scale), o
  d.grab.target, d.grab.x_scale, d.grab.y_scale = U.pos(c, x, gy), size, size
  local len = math.max(0.1, gy - 1.9*size - y)
  d.rope.target = U.pos(c, x, y + len/2)
  d.rope.y_scale = len/2
  if w.hold then d.load.target = U.pos(c, x, gy + 1.7*size) end
end
local function toward(x, goal, step)
  if math.abs(goal-x) <= step then return goal, true end
  return x + (goal > x and step or -step), false
end
--- The two big cranes share a train: the left one takes the left half, both work from left to right.
local function next_wagon(c, k, w, train)
  local list, lo, hi = {}, 1e9, -1e9
  for _, x in pairs(train.cargo_wagons) do
    local at = x.position.x - c.position.x
    lo, hi = math.min(lo, at), math.max(hi, at)
    if not x.get_inventory(defines.inventory.cargo_wagon).is_empty() then list[#list+1] = {x=at, wagon=x} end
  end
  table.sort(list, function(p, q) return p.x < q.x end)
  local mid = hi-lo < 1 and (lo > 0 and lo-1 or lo) or (lo+hi)/2      -- a single wagon goes to the crane of its side
  for _, x in pairs(list) do
    if k == "c" or (k == "a1") == (x.x <= mid) then
      w.goal = math.max(-CRANE[k].lim, math.min(CRANE[k].lim, x.x - CRANE[k].shift))
      return x.wagon
    end
  end
end
local function crane_tick(c, k)
  local K, w = CRANE[k], crane(c, k)
  local lane, st = c.lanes[K.lane], w.state
  if st == "idle" then
    if lane.train and lane.train.valid and (k == "c" or next(c.waste) == nil or U.sum(c.waste) < U.set("items-capacity")) then
      w.wagon = next_wagon(c, k, w, lane.train)
      if w.wagon then w.state = "go" end
    end
    if w.state == "idle" and k ~= "c" then                    -- out of the way of the other one
      local o = c.cranes[k == "a1" and "a2" or "a1"]
      if o and o.goal and o.state ~= "idle" then
        if k == "a2" and w.x < o.goal+APART then w.x = toward(w.x, math.min(K.lim, o.goal+APART), SPEED_X)
        elseif k == "a1" and w.x > o.goal-APART then w.x = toward(w.x, math.max(-K.lim, o.goal-APART), SPEED_X) end
      end
    end
  elseif st == "go" then
    if not (w.wagon and w.wagon.valid and lane.train) then w.state = "idle" return end
    local a, b
    local x; x, a = toward(w.x, w.goal, SPEED_X)
    if k == "a1" and x > w.x and c.cranes.a2 and x > c.cranes.a2.x-APART and not (c.cranes.a2.state == "idle" and c.cranes.a2.x >= K.lim) then a = false else w.x = x end
    w.a, b = toward(w.a, 1, SPEED_A)
    if a and b then w.state = "down" end
  elseif st == "down" then
    local a; w.h, a = toward(w.h, 1, SPEED_H)
    if a then
      if w.wagon and w.wagon.valid and lane.train then
        local inv, left, hold = w.wagon.get_inventory(defines.inventory.cargo_wagon), GRAB, {}
        for _, i in pairs(inv.get_contents()) do
          if left <= 0 then break end
          local n = inv.remove{name=i.name, quality=i.quality, count=math.min(left, i.count)}
          if n > 0 then hold[#hold+1] = {name=i.name, count=n}; left = left - n end
        end
        if #hold > 0 then w.hold = hold; w.draw.grab.sprite = "disposal-complex-grab-closed"; w.draw.load.sprite = "item/"..hold[1].name; w.draw.load.visible = true end
      end
      w.state = "up"
    end
  elseif st == "up" then
    local a; w.h, a = toward(w.h, 0, SPEED_H)
    if a then w.state = w.hold and "carry" or "idle" end
  elseif st == "carry" then
    local a; w.a, a = toward(w.a, 0, SPEED_A)
    if a then w.state = "lower" end
  elseif st == "lower" then
    local a; w.h, a = toward(w.h, 1, SPEED_H)
    if a then
      for _, i in pairs(w.hold or {}) do Work.store_item(c, i.name, nil, i.count); if k ~= "c" then Fx.drop(c, (boom(K, w)), i.count) end end
      w.hold = nil; w.draw.load.visible = false; w.draw.grab.sprite = "disposal-complex-grab-open"; w.state = "raise"
    end
  elseif st == "raise" then
    local a; w.h, a = toward(w.h, 0, SPEED_H)
    if a then w.state = "idle" end
  end
  place(c, k, w)
end

---------------------------------------------------------------- pumps
local LANES = {"a","b","c"}
local HATCH = {a=-5.8, b=16.2, c=36.2}                -- y of the hatch of a tank wagon on the picture
local PUMPS = {-29,-17.4,-5.8,5.8,17.4,29,34.8}        -- x of the pumps between the tanks and track b
--- Number of the hose picture: on track b it comes from the nearest pump, on the others from the pipe next to the track.
local function hose(k, x)
  if k ~= "b" then return k == "a" and 46 or 47 end
  local d = 1e9
  for _, p in pairs(PUMPS) do if math.abs(p-x) < math.abs(d) then d = p-x end end
  return 23 + math.max(-22, math.min(22, math.floor(d*2+0.5)))
end
local function pumps(c, k)
  local lane = c.lanes[k]
  local on = {}
  for _, w in pairs(lane.train.fluid_wagons) do
    for name, amount in pairs(w.get_fluid_contents()) do
      local n = math.min(amount, FLUID_RATE * STEP / 60)
      if k ~= "c" and next(c.waste_fluid) and not U.fluid_fuel(name) then n = math.min(n, U.set("fluid-capacity") - U.sum(c.waste_fluid)) end
      if n > 0 then
        n = w.extract_fluid{name=name, amount=n}
        if n > 0 then Work.store_fluid(c, name, n); on[w.unit_number] = {w=w, color=prototypes.fluid[name].base_color} end
      end
    end
  end
  lane.hoses = lane.hoses or {}
  for id, h in pairs(lane.hoses) do if not on[id] then for _, o in pairs(h) do if o.valid then o.destroy() end end lane.hoses[id] = nil end end
  for id, x in pairs(on) do
    local color = x.color
    if not lane.hoses[id] then
      local at = {x=x.w.position.x, y=U.pos(c, 0, HATCH[k]).y}
      local n = hose(k, x.w.position.x - c.position.x)
      local light = {r=0.3+0.7*(color.r or 0), g=0.3+0.7*(color.g or 0), b=0.3+0.7*(color.b or 0), a=1}
      local function part(name, tint, layer) return rendering.draw_sprite{sprite=name..n, tint=tint, target=at, surface=c.surface, render_layer=layer} end
      lane.hoses[id] = {part("disposal-complex-hose-", nil, "higher-object-above"), part("disposal-complex-hose-mark-", light, "train-stop-top")}
    end
  end
end

---------------------------------------------------------------- burning
local function take_heat(c, want)
  while c.heat < want do
    local n = next(c.fuel)
    if n then
      local v = U.item_fuel(n) or 0
      if v > 0 then c.heat = c.heat + v end
      c.fuel[n] = c.fuel[n] > 1 and c.fuel[n]-1 or nil
    else
      n = next(c.fuel_fluid)
      if not n then break end
      local v = U.fluid_fuel(n) or 0
      if v <= 0 then c.fuel_fluid[n] = nil
      else
        local m = math.min(c.fuel_fluid[n], (want-c.heat)/v + 1)
        c.heat = c.heat + m*v
        c.fuel_fluid[n] = c.fuel_fluid[n]-m > 0.01 and c.fuel_fluid[n]-m or nil
      end
    end
  end
  return c.heat
end
local function burn(c, list, rate, joule)
  local done = 0
  while done < rate do
    local n, have = next(list)
    if not n then break end
    local m = math.min(have, rate-done)
    local e = m*joule
    local heat = take_heat(c, e)
    if heat < e then m = joule > 0 and m*heat/e or m; if joule == ITEM_J*U.set("fuel-multiplier") then m = math.floor(m) end end
    if m <= 0 then break end
    c.heat = math.max(0, c.heat - m*joule)
    list[n] = have-m > 0.01 and have-m or nil
    done = done + m
    if heat < e then break end
  end
  return done
end

---------------------------------------------------------------- fuel intake and the LTN station
local function intake(c)
  local cfg = c.cfg
  if B.robots(c) then B.hatch(c) end
  local inv = c.hatch.get_inventory(defines.inventory.chest)
  local stock = U.sum(c.fuel)
  local want = math.max(0, math.min(cfg.solid_hold, U.set("fuel-items-capacity")) - stock)
  if cfg.solid and want > 0 then
    local have = inv.get_item_count(cfg.solid)
    if have > 0 then
      local n = inv.remove{name=cfg.solid, count=math.min(want, have)}
      if n > 0 then add(c.fuel, cfg.solid, n); stock = stock+n; want = want-n end
    end
  end
  local point = c.hatch.get_requester_point()
  local ask = point and cfg.solid and cfg.drones and want > 0 and math.min(want, prototypes.item[cfg.solid].stack_size*4) or 0
  if point and (ask ~= c.asked or cfg.solid ~= c.asked_name) then
    local s = point.get_section(1) or point.add_section()
    if ask > 0 then s.set_slot(1, {value={type="item", name=cfg.solid, quality="normal", comparator="="}, min=ask}) else s.clear_slot(1) end
    c.asked, c.asked_name = ask, cfg.solid
  end
  local fluid = U.sum(c.fuel_fluid)
  c.wrong_fluid = nil
  for name, amount in pairs(c.tank.get_fluid_contents()) do
    if name == cfg.fluid then
      local n = math.min(amount, math.max(0, math.min(cfg.fluid_hold, U.set("fuel-fluid-capacity")) - fluid))
      if n > 0 then n = c.tank.extract_fluid{name=name, amount=n}; add(c.fuel_fluid, name, n); fluid = fluid+n end
    elseif amount > 0 then c.wrong_fluid = name end
  end
  if not B.wire(c) then return end
  local filters = {}
  local function sig(t, n, v) filters[#filters+1] = {value={type=t, name=n, quality="normal", comparator="="}, min=v} end
  if c.system == "cybersyn" then
    local s = B.signal(c, "c")
    if cfg.c_net ~= 0 then sig(s.type or "item", s.name, cfg.c_net) end
    sig("virtual","cybersyn-request-threshold",1); sig("virtual","cybersyn-fluid-request-threshold",1)
    if cfg.priority ~= 0 then sig("virtual","cybersyn-priority",cfg.priority) end
  else
    sig("virtual","ltn-network-id",cfg.c_net)
    sig("virtual","ltn-max-trains",1); sig("virtual","ltn-max-train-length",6)
    sig("virtual","ltn-requester-threshold",1)
    if cfg.priority ~= 0 then sig("virtual","ltn-requester-priority",cfg.priority) end
  end
  if cfg.c_on and (c.system ~= "cybersyn" or cfg.c_net ~= 0) and U.settled(c) then
    local hold = math.min(cfg.solid_hold, U.set("fuel-items-capacity"))
    if cfg.solid and stock < math.min(cfg.solid_low, hold) then sig("item", cfg.solid, -(hold-stock)) end
    hold = math.min(cfg.fluid_hold, U.set("fuel-fluid-capacity"))
    if cfg.fluid and fluid < math.min(cfg.fluid_low, hold) then sig("fluid", cfg.fluid, -math.floor(hold-fluid)) end
  end
  local b = c.comb.get_or_create_control_behavior()
  local s = b.get_section(1) or b.add_section()
  s.filters = filters
end

---------------------------------------------------------------- one round
local function lane_done(c, k)
  local lane = c.lanes[k]
  local t = lane.train
  if not t.valid then lane.train = nil return end
  if k == "c" then return end        -- LTN sends the fuel train home itself
  if t.state ~= defines.train_state.wait_station then return end
  local cargo = U.cargo(t)
  local j = storage.jobs[t.id]
  if j then j.items, j.fluids = cargo.items, cargo.fluids; Log.set(c, j.log, "unloading") end
  if cargo.items == 0 and cargo.fluids == 0 then
    for _, w in pairs(t.fluid_wagons) do w.clear_fluids() end
    T.release(c, t)
  end
end

local gas = {}
local function is_gas(name)
  if gas[name] == nil then local p = prototypes.fluid[name]; gas[name] = p.gas_temperature <= p.default_temperature end
  return gas[name]
end

function Work.round(c)
  if not c.core.valid then return end
  c.rounds = ((c.rounds or 0) + 1) % 4
  if c.rounds == 0 then c.core.minable_flag = not B.occupied(c) end
  if not U.settled(c) then B.turn(c) else c.leaving = nil end
  for _, k in pairs(LANES) do
    local l = c.lanes[k]
    if l.train and l.train.valid then pumps(c, k)
    elseif l.hoses and next(l.hoses) then for id, h in pairs(l.hoses) do for _, o in pairs(h) do if o.valid then o.destroy() end end l.hoses[id] = nil end end
  end
  intake(c)
  local f = U.set("fuel-multiplier")
  local sec = STEP/60
  c.carry = (c.carry or 0) + U.set("items-per-second")*sec
  local n = 0
  if next(c.waste) then n = burn(c, c.waste, math.floor(c.carry), ITEM_J*f) end
  c.carry = c.carry - math.floor(c.carry)
  local rate, m, flared = U.set("fluid-per-second")*sec, 0, 0
  if next(c.waste_fluid) then
    local part = {{}, {}}                    -- liquids go to the furnaces, gases to the flares
    for name, a in pairs(c.waste_fluid) do part[is_gas(name) and 2 or 1][name] = a end
    local liquid = burn(c, part[1], rate, FLUID_J*f)
    flared = burn(c, part[2], rate-liquid, FLUID_J*f)
    m = liquid + flared
    c.waste_fluid = part[1]
    for name, a in pairs(part[2]) do c.waste_fluid[name] = a end
  end
  local units = n + m/25
  c.burning, c.burned = units > 0, c.burned + units
  local st = c.stat
  local heat = n*ITEM_J*f + m*FLUID_J*f
  st.items, st.fluid, st.heat = st.items + n, st.fluid + m, st.heat + heat
  c.now = {items=n/sec, fluid=m/sec, power=heat/sec, pollution=units*ITEM_P*U.set("pollution-multiplier")*60/sec}
  c.full_power = U.set("items-per-second")*ITEM_J*f
  c.solid = n > 0 and 1 or 0
  c.load = math.min(1, math.max(n/(U.set("items-per-second")*sec), (m-flared)/rate))
  c.gas = math.min(1, flared/rate)
  if units > 0 then
    local p = units*ITEM_P*U.set("pollution-multiplier")
    if p > 0 then c.surface.pollute(c.position, p, "disposal-complex") end
  end
  for _, k in pairs{"a","b","c"} do if c.lanes[k].train then lane_done(c, k) end end
  T.limits(c)
  Fx.round(c, T.fueled(c))
end

function Work.tick(tick)
  for id, c in pairs(storage.complexes) do
    if c.core.valid then
      for k, K in pairs(CRANE) do
        local w = c.cranes[k]
        -- a standing crane needs no work, but it has to be there, also right after an update of the mod
        if not w or w.state ~= "idle" or c.lanes[K.lane].train or not (w.draw and w.draw.top and w.draw.top.valid) then crane_tick(c, k) end
      end
      if (tick+id) % STEP == 0 then Work.round(c) end
      Fx.tick(c, tick)
    end
  end
end
return Work

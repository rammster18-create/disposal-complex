-- Everything that only looks: smoke, flames, lights, the loader, lorries, barriers, heaps. Nothing here moves cargo.
local U = require("scripts.util")
local B = require("scripts.building")
local Art = require("art")
local Fx = {}
local P = "disposal-complex-"
local abs, min, max, random = math.abs, math.min, math.max, math.random
local DARK = 0.25

---------------------------------------------------------------- drawing
local function sprite(c, name, x, y, layer, extra)
  local t = {sprite=P..name, target=U.pos(c,x,y), surface=c.surface, render_layer=layer}
  for k, v in pairs(extra or {}) do t[k] = v end
  return rendering.draw_sprite(t)
end
local function anim(c, name, x, y, layer, extra)
  local t = {animation=P..name, target=U.pos(c,x,y), surface=c.surface, render_layer=layer}
  for k, v in pairs(extra or {}) do t[k] = v end
  return rendering.draw_animation(t)
end
local function lamp(c, x, y, scale, color, extra)
  local t = {sprite="utility/light_medium", target=U.pos(c,x,y), surface=c.surface, scale=scale, color=color, intensity=0.8, minimum_darkness=0}
  for k, v in pairs(extra or {}) do t[k] = v end
  return rendering.draw_light(t)
end

local LEFT_POST, RIGHT_POST, POST_Y = -69.6, 64.4, 61.4        -- on the ground behind the fence, left of each track
local function create(c)
  local f = {p={0,0,0,0}, steam_p=0, flare_p=0, heap={}, coal={}, fan={}, smoke={}, flare={}, flare_light={}, gate={}, cars={}}
  c.fx = f
  for i, m in pairs(Art.bunker) do f.heap[i] = sprite(c, "heap-1", m[1], m[2], "lower-object", {visible=false}) end
  for i, m in pairs(Art.coal) do f.coal[i] = sprite(c, "heap-coal-1", m[1], m[2], "lower-object", {visible=false}) end
  for i, m in pairs(Art.fan) do f.fan[i] = anim(c, "fan", m[1], m[2], "lower-object", {x_scale=m[3], y_scale=m[3], animation_offset=i*5, animation_speed=0}) end
  local d = {i=1, o=0, want=0}
  f.door = d
  d.mouth = sprite(c, "mouth-1", 0, 0, "lower-object", {visible=false})
  d.fire = anim(c, "fire", 0, 0, "lower-object-above-shadow", {visible=false})
  d.leaf = anim(c, "door", 0, 0, "lower-object-overlay", {visible=false, animation_speed=0})
  d.light = lamp(c, 0, 0, 2.2, {1,0.45,0.1}, {visible=false})
  f.top = sprite(c, "top", 0, 0, "higher-object-under")
  f.windows = sprite(c, "windows", 0, 0, "object-under", {visible=false})
  f.bulbs = sprite(c, "bulbs", 0, 0, "train-stop-top", {visible=false})
  -- the picture of the lamp light covers the plan from -70 to 70, so its middle is the zero of the plan
  f.lamps = rendering.draw_light{sprite=P.."lamps-light", target=U.pos(c,0,0), surface=c.surface, minimum_darkness=DARK, intensity=1, visible=false}
  for i, x in pairs{LEFT_POST, RIGHT_POST} do
    f.gate[i] = {x=x, a=0, post=sprite(c, "barrier-post", x, POST_Y, "higher-object-above"), boom=sprite(c, "barrier-boom", x+Art.pivot[1], POST_Y+Art.pivot[2], "train-stop-top")}
  end
  for i in pairs(Art.chimney) do f.smoke[i] = anim(c, "smoke", 0, 0, "smoke", {visible=false, animation_offset=i*17, animation_speed=0.9+0.07*i}) end
  f.steam = anim(c, "steam", 0, 0, "smoke", {visible=false})
  for i, m in pairs(Art.flare) do
    f.flare[i] = anim(c, "flare", m[1], m[2], "smoke", {visible=false, animation_offset=i*17, animation_speed=0.95+0.05*i})
    f.flare_light[i] = lamp(c, m[1]+0.8, m[2]+4, 6, {1,0.45,0.12}, {visible=false})
  end
end

---------------------------------------------------------------- lorries: one way round, fuel in at the bottom, out behind the furnaces
local X, Y0, Y1, R = 50, 55.5, -59.6, 3.4
local W, H = 2*X, Y0-Y1
local LOOP = 2*(W+H)
local CORNER = {{-X,Y0,180,W}, {-X,Y1,90,W+H}, {X,Y1,0,2*W+H}, {X,Y0,-90,LOOP}}   -- x, y, heading before it, distance
local function at(s)
  s = s % LOOP
  for i, k in pairs(CORNER) do
    local d = s - k[4]
    if i == 4 and s < R then d = s end
    if abs(d) < R then                       -- round the corner
      local t = (d+R)/(2*R)
      local a, b = math.rad(k[3]), math.rad(k[3]-90)
      local x0, y0 = k[1]-R*math.cos(a), k[2]+R*math.sin(a)
      local x1, y1 = k[1]+R*math.cos(b), k[2]-R*math.sin(b)
      return (1-t)^2*x0+2*t*(1-t)*k[1]+t*t*x1, (1-t)^2*y0+2*t*(1-t)*k[2]+t*t*y1, k[3]-90*t
    end
  end
  if s < W then return X-s, Y0, 180 elseif s < W+H then return -X, Y0-(s-W), 90
  elseif s < 2*W+H then return -X+(s-W-H), Y1, 0 end
  return X, Y1+(s-2*W-H), 270
end
Fx.at = at
local LOAD = {dump={W/2+25, W/2+37}, tanker={16, 33}}                     -- under the portals and the filling racks
local DROP = {W+H+17, W+H+39, W+H+61, W+H+83}
local CALM, BUSY, ACC, GAP = 0.085, 0.115, 0.0016, 10.5                  -- tiles a tick without and with work
local NAMES = {[0]="side", [90]="up", [180]="left", [270]="down"}
local function face(h)
  h = h % 360
  local v = math.floor((h+45)/90) % 4 * 90
  local r = (h-v+180) % 360 - 180
  return NAMES[v], (-r/360) % 1
end
local function show(c, car)
  local x, y, h = at(car.s)
  local n, o = face(h)
  n = car.kind.."-"..n..((car.full and car.kind == "dump") and "-full" or "")
  if n ~= car.name then car.body.sprite = P..n; car.name = n end
  local p = U.pos(c, x, y)
  car.body.target, car.body.orientation = p, o
  car.light.target, car.light.orientation = p, (90-h)/360 % 1
  local high = abs(x) > 42 and y > -27       -- above ramps and viaducts, corners included; further up the pipes go over the road
  if high ~= car.high then car.high = high; car.body.render_layer = high and "higher-object-above" or "object" end
end
local function fleet(c)
  local kinds = {"dump","tanker","dump","tanker","dump"}
  for i, k in pairs(kinds) do
    local s = (LOOP*(1-i/#kinds) + 60 + random(-8,8)) % LOOP          -- spread over the whole way, the first one is ahead
    local x, y, h = at(s)
    local car = {kind=k, s=s, v=0, full=false, goal=LOAD[k][i%2+1], wait=random(30,70), to="load"}
    car.light = rendering.draw_light{sprite=P.."headlights", target=U.pos(c,x,y), surface=c.surface, scale=4, intensity=0.9, minimum_darkness=DARK, visible=false}
    car.body = sprite(c, k.."-"..face(h), x, y, "object")
    if (car.goal - s) % LOOP > (DROP[4] - s) % LOOP then car.goal = DROP[4]; car.to = "drop"; car.full = true; show(c, car) end
    c.fx.cars[i] = car
  end
end
local function drive(c, f)
  local n, top = #f.cars, c.burning and BUSY or CALM
  for i, car in pairs(f.cars) do
    local ahead = f.cars[(i-2) % n + 1]
    local room = (ahead.s - car.s) % LOOP - GAP
    local left = car.goal and (car.goal - car.s) % LOOP or 1e9
    if left > LOOP-1 then left = 0 end
    if car.goal and left < 0.05 then
      car.v = 0
      if car.wait > 0 then car.wait = car.wait - 1
      elseif car.to == "drop" then
        car.full, car.to, car.goal, car.wait = false, "load", LOAD[car.kind][random(2)], random(45,90); show(c, car)
      elseif f.lit then
        car.full, car.to, car.goal, car.wait = true, "drop", DROP[random(4)], random(45,90); show(c, car)
      end
    else
      local free = max(0, min(room, left))
      -- the one behind goes slower when it comes near, so that they do not gather in a queue
      local v = min(top*min(1, max(0.55, room/55)), math.sqrt(2*ACC*free) + (free > 0 and 0.004 or 0), car.v + ACC)
      if not f.lit then v = max(0, car.v - ACC) end
      if v > 0 then car.v = v; car.s = (car.s + min(v, free)) % LOOP; show(c, car)
      else car.v = 0 end
    end
  end
end

---------------------------------------------------------------- the loader: heap, furnace, another heap
local ROAD, SCOOP, POUR = -30.9, -30.1, -33.1
local function loader(c, f)
  local l = {x=-37, y=ROAD, h=0, full=false, todo={}}
  l.light = rendering.draw_light{sprite=P.."headlights", target=U.pos(c,l.x,l.y), surface=c.surface, scale=4, intensity=0.6, minimum_darkness=DARK, visible=false}
  l.body = sprite(c, "loader-side", l.x, l.y, "object")
  f.loader = l
end
local function plan(c, f, l)
  local q = {}
  local function add(k, v) q[#q+1] = {k, v} end
  local x = l.x
  local function go(to)
    if abs(to-x) > 0.1 then add("h", to > x and 0 or 180); add("x", to) end
    x = to
  end
  local heaps = {}
  for i, o in pairs(f.heap) do if o.visible then heaps[#heaps+1] = i end end
  if f.lit and c.solid > 0 and #heaps > 0 then
    go(Art.bunker[heaps[random(#heaps)]][1])
    add("h", 270); add("y", SCOOP); add("wait", 45); add("full", true); add("y", ROAD)
    local d
    repeat d = random(#Art.mouth) until d ~= f.door.i
    go(Art.mouth[d][1])
    add("h", 90); add("open", d); add("y", POUR); add("wait", 25); add("full", false); add("wait", 25); add("y", ROAD); add("close", true)
  elseif f.lit and random(60) == 1 then go(random(-38, 38))            -- on duty: now and then a short drive
  else add("wait", 30) end
  l.todo = q
end
local function work(c, f)
  local l = f.loader
  local t = l.todo[1]
  if not t then plan(c, f, l) return end
  local k, v, done = t[1], t[2], false
  if k == "wait" then t[2] = v-1; if v <= 1 then done = true end
  elseif k == "x" or k == "y" then
    local step = k == "x" and 0.11 or 0.035
    if abs(v-l[k]) <= step then l[k] = v; done = true else l[k] = l[k] + (v > l[k] and step or -step) end
  elseif k == "h" then
    local d = (v-l.h+180) % 360 - 180
    if abs(d) <= 2.5 then l.h = v; done = true else l.h = (l.h + (d > 0 and 2.5 or -2.5)) % 360 end
  elseif k == "full" then l.full = v; done = true
  elseif k == "open" then
    local d = f.door
    if d.i ~= v then
      d.i, d.o = v, 0
      local m = U.pos(c, Art.mouth[v][1], Art.mouth[v][2])
      d.mouth.sprite = P.."mouth-"..v
      d.mouth.target, d.fire.target, d.leaf.target = m, m, m
      d.light.target = U.pos(c, Art.mouth[v][1], Art.mouth[v][2]+2)
    end
    d.want = 11
    done = d.o >= 11
  elseif k == "close" then f.door.want = 0; done = true end
  if done then table.remove(l.todo, 1) end
  if k ~= "wait" then
    local n, o = face(l.h)
    n = "loader-"..n..(l.full and "-full" or "")
    if n ~= l.name then l.body.sprite = P..n; l.name = n end
    local p = U.pos(c, l.x, l.y)
    l.body.target, l.body.orientation = p, o
    l.light.target, l.light.orientation = p, (90-l.h)/360 % 1
  end
end
local function door(f)
  local d = f.door
  if d.o == d.want then return end
  d.o = d.o + (d.want > d.o and 0.4 or -0.4)
  if abs(d.o-d.want) < 0.4 then d.o = d.want end
  local on = d.o > 0
  if on ~= d.on then d.on = on; for _, k in pairs{"mouth","fire","leaf","light"} do d[k].visible = on end end
  d.leaf.animation_offset = math.floor(d.o)
  d.light.intensity = 0.8*d.o/11
end

---------------------------------------------------------------- smoke and flames follow the work
local function near(x, goal, step) if abs(goal-x) <= step then return goal end return x + (goal > x and step or -step) end
local function plume(c, o, m, art, p, size)
  local on = p > 0.005
  if o.visible ~= on then o.visible = on end
  if not on then return end
  local s, a = (0.55+0.45*p)*size, 0.42 + 0.58*p
  local k = Art.files[art]
  o.target = U.pos(c, m[1]+k.off[1]*s, m[2]+k.off[2]*s)
  o.x_scale, o.y_scale, o.color = s, s, {a,a,a,a}
end
local function flames(c, f, now)
  local idle = f.lit and U.set("idle")/100 or 0
  local sum = 0
  for i, m in pairs(Art.chimney) do
    local goal = f.lit and max(idle, c.burning and min(1, max(0, c.load*4-(i-1))) or 0) or 0
    local p = near(f.p[i], goal, goal > f.p[i] and 0.03 or 0.005)      -- up in 4 seconds, down in 20
    if p ~= f.p[i] or now then f.p[i] = p; plume(c, f.smoke[i], m, "smoke", p, 1) end
    sum = sum + p/4
  end
  local s = near(f.steam_p, sum, 0.02)
  if s ~= f.steam_p or now then f.steam_p = s; plume(c, f.steam, Art.steam, "steam", s, 1) end
  local p = near(f.flare_p, f.lit and max(idle, c.gas) or 0, 0.03)
  if p ~= f.flare_p or now then
    f.flare_p = p
    local a, on = Art.files.flare, p > 0.005
    local k = (0.2+0.8*p)*1.05
    for i, m in pairs(Art.flare) do
      local o, l = f.flare[i], f.flare_light[i]
      o.visible, l.visible = on, on
      o.x_scale, o.y_scale = k, k
      o.target = U.pos(c, m[1]+a.cx*k, m[2]+0.3-(a.h/64-a.foot)*k)
      l.scale, l.intensity = 2+7*p, 0.35+0.5*p
    end
  end
end

---------------------------------------------------------------- twice a second
local function level(list, name, n, share, tall)
  local filled = share > 0 and max(1, math.ceil(share*#list - 0.001)) or 0
  for i, o in pairs(list) do
    local j = (i*3) % #list + 1                       -- not from left to right
    local x = max(0, min(1, share*#list*0.7 + 1 - j*0.7))
    if j <= filled then x = max(x, 0.05) end
    local v = x > 0
    if o.visible ~= v then o.visible = v end
    if v then
      local s = P..name..(min(3, 1+math.floor(x*2.99)) + (tall and i%2*3 or 0))
      if o.sprite ~= s then o.sprite = s end
    end
  end
end
--- A crane put n items down at x.
function Fx.drop(c, x, n)
  c.piles = c.piles or {}
  local best, dist = 1, 1e9
  for i, m in pairs(Art.bunker) do if abs(m[1]-x) < dist then best, dist = i, abs(m[1]-x) end end
  c.piles[best] = (c.piles[best] or 0) + n
end

function Fx.round(c, fuel)
  local f = c.fx
  if not f or not f.top.valid then
    B.wipe(f); create(c); f = c.fx; fleet(c); loader(c, f); f.fresh = true
  end
  local dark = c.surface.darkness > DARK
  if f.lit ~= fuel or f.dark ~= dark then
    f.lit, f.dark = fuel, dark
    f.windows.visible, f.bulbs.visible, f.lamps.visible = fuel and dark, fuel and dark, fuel
    for _, o in pairs(f.cars) do o.light.visible = fuel end
    f.loader.light.visible = fuel
  end
  local spin = not fuel and 0 or c.burning and 1 or 0.35
  if f.spin ~= spin then f.spin = spin; for _, o in pairs(f.fan) do o.animation_speed = spin end end
  -- the waste lies in the bunkers where the cranes dropped it
  local total, sum, piles = U.sum(c.waste), 0, c.piles or {}
  for _, a in pairs(piles) do sum = sum + a end
  for i, o in pairs(f.heap) do
    local a = sum > 0 and (piles[i] or 0)*total/sum or total/#f.heap
    if c.piles then c.piles[i] = a end
    local v = a >= 1
    if o.visible ~= v then o.visible = v end
    if v then
      local s = P.."heap-"..(min(3, 1+math.floor(a/min(5000, U.set("items-capacity")/8)*2.99)) + i%2*3)
      if o.sprite ~= s then o.sprite = s end
    end
  end
  level(f.coal, "heap-coal-", 3, min(1, U.sum(c.fuel)/U.set("fuel-items-capacity")), false)
  -- moving things only while somebody looks
  f.seen = false
  for _, p in pairs(c.force.connected_players) do
    if p.surface == c.surface and abs(p.position.x-c.position.x) < 260 and abs(p.position.y-c.position.y) < 220 then f.seen = true break end
  end
  if f.watch_all then f.seen = true end
  if f.seen then
    local coming = {false, false}
    local w = U.way(c)
    local function close(t, gate, dist)                -- a train that moves and is near this gate
      local q = U.pos(c, gate*U.GATE, 66)
      local a, b = t.front_stock.position, t.back_stock.position
      return t.speed ~= 0 and math.min((a.x-q.x)^2+(a.y-q.y)^2, (b.x-q.x)^2+(b.y-q.y)^2) < dist*dist
    end
    for _, s in pairs(c.stops) do
      if s.valid then for _, t in pairs(s.get_train_stop_trains()) do
        if t.path_end_stop == s and t.front_stock and t.front_stock.surface == c.surface and close(t, -w, 70) then coming[w > 0 and 1 or 2] = true end
      end end
    end
    for _, e in pairs(c.surface.find_entities_filtered{type="locomotive", area={U.pos(c, w > 0 and 40 or -72, -10), U.pos(c, w > 0 and 72 or -40, 66)}}) do
      if e.train.path_end_stop and storage.stops[e.train.path_end_stop.unit_number] == nil and close(e.train, w, 60) then coming[w > 0 and 2 or 1] = true end
    end
    for i, g in pairs(f.gate) do
      local q = U.pos(c, i == 1 and -U.GATE or U.GATE, 66)
      g.want = c.surface.count_entities_filtered{area={{q.x-1.5,q.y-10},{q.x+1.5,q.y+4}}, type={"locomotive","cargo-wagon","fluid-wagon","artillery-wagon","infinity-cargo-wagon"}, limit=1} > 0 and 1 or coming[i] and 1 or 0
    end
  end
end

function Fx.tick(c, tick)
  local f = c.fx
  if not f or not f.seen then return end
  if tick % 6 == 0 or f.fresh then flames(c, f, f.fresh); f.fresh = nil end
  drive(c, f)
  if f.lit or #f.loader.todo > 0 then work(c, f) end
  door(f)
  for _, g in pairs(f.gate) do
    if g.want and g.a ~= g.want then g.a = near(g.a, g.want, 0.03); g.boom.orientation = (-0.25*g.a*g.a*(3-2*g.a)) % 1 end
  end
end
return Fx

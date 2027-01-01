local U = require("scripts.util")
local B = require("scripts.building")
local T = require("scripts.trains")
local Log = require("scripts.log")
local Gui = {}
local NAME = "disposal-complex"
local L = "disposal-complex."
local GREEN, ORANGE, RED, GREY, WHITE = {0.56,0.86,0.57}, {0.96,0.73,0.36}, {1,0.6,0.56}, {0.79,0.77,0.74}, {1,1,1}
local BAR = {waste={0.79,0.54,0.23}, waste_fluid={0.31,0.56,0.75}, fuel={0.44,0.68,0.35}, fuel_fluid={0.44,0.68,0.35}}
local TABS = {{"overview","overview"},{"fuel","fuel"},{"network","network"},{"keep","keep"},{"log","log"}}
local KEEP = 20

---------------------------------------------------------------- small pieces
local function t(key, ...) return {L..key, ...} end
local function add(parent, spec, look)
  local e = parent.add(spec)
  for k, v in pairs(look or {}) do e.style[k] = v end
  return e
end
local function label(p, caption, style, look) return add(p, {type="label", caption=caption, style=style or "label"}, look) end
local function row(p, look)
  local f = add(p, {type="flow", direction="horizontal"}, {vertical_align="center", horizontal_spacing=8})
  for k, v in pairs(look or {}) do f.style[k] = v end
  return f
end
local function column(p, look) return add(p, {type="flow", direction="vertical"}, look or {vertical_spacing=10}) end
local function space(p) return add(p, {type="empty-widget"}, {horizontally_stretchable=true}) end
local function icon(p, name, size) return add(p, {type="sprite", sprite="disposal-complex-gui-"..name, resize_to_sprite=false}, {width=size, height=size}) end
local function panel(p, title, width, look)
  local f = add(p, {type="frame", direction="vertical", style="dc_panel"}, {width=width})
  for k, v in pairs(look or {}) do f.style[k] = v end
  if title then label(f, title, "dc_heading") end
  return f
end
local function number(p, c, field, width)
  return add(p, {type="textfield", numeric=true, allow_negative=field:find("_net") ~= nil or field == "priority", text=tostring(c.cfg[field]), lose_focus_on_confirm=true, tags={dc=field}}, {width=width or 92, horizontal_align="right"})
end
local function check(p, c, field, caption, tip)
  return p.add{type="checkbox", state=c.cfg[field], caption=caption or "", tooltip=tip, tags={dc=field}}
end
--- A table whose columns keep their width: heads = {{caption, width}, ...}
local function grid(p, heads)
  local g = p.add{type="table", column_count=#heads, draw_horizontal_lines=true, draw_horizontal_line_after_headers=true}
  g.style.vertical_spacing = 6
  g.style.horizontal_spacing = 0
  for _, h in pairs(heads) do label(g, h[1], "dc_head", {width=h[2]}) end
  return g
end
local function cell(g, width) return row(g, {width=width}) end
local function set(e, caption, color)
  e.caption = caption
  if color then e.style.font_color = color end
end
--- A bar with an optional light mark that shows below which stock a train is ordered.
local function bar(p, r, key, width, marked)
  local f = add(p, {type="flow", direction="vertical"}, {vertical_spacing=0, width=width})
  r[key] = add(f, {type="progressbar", value=0, style="dc_bar"}, {width=width, color=BAR[key]})
  if marked then r[key.."_mark"] = add(f, {type="empty-widget", style="dc_mark", ignored_by_interaction=true}, {top_margin=-22}); r[key.."_width"] = width end
end
local CAP = {waste="items-capacity", waste_fluid="fluid-capacity", fuel="fuel-items-capacity", fuel_fluid="fuel-fluid-capacity"}
local function fill(c, r, key, of)
  local n, max = U.sum(c[key]), of or U.set(CAP[key])
  r[key].value = max > 0 and math.min(1, n/max) or 0
  local m = r[key.."_mark"]
  if m then
    local low = key == "fuel" and c.cfg.solid_low or c.cfg.fluid_low
    m.visible = c.cfg[key == "fuel" and "solid" or "fluid"] ~= nil
    m.style.left_margin = math.floor((r[key.."_width"]-2) * math.max(0, math.min(1, max > 0 and low/max or 0)))
  end
  return n, max
end
local function icons(list, kind, max)
  local l = {}
  for n, a in pairs(list) do l[#l+1] = {n=n, a=a} end
  table.sort(l, function(x, y) return x.a > y.a end)
  local s = {}
  for i = 1, math.min(#l, max) do s[i] = "["..kind.."="..l[i].n.."] "..U.num(math.ceil(l[i].a)) end
  if #l > max then s[max+1] = "+"..(#l-max) end
  return #s > 0 and table.concat(s, "   ") or t("empty")
end
local function span(ticks)
  local m = math.floor(ticks/3600)
  if m < 1 then return t("time-s", math.floor(ticks/60)) end
  if m < 60 then return t("time-m", m) end
  if m < 6000 then return t("time-h", math.floor(m/60), m%60) end
  return t("time-days", math.floor(m/1440))
end

---------------------------------------------------------------- what goes on in the complex
local function status(c)
  local e = T.energy(c)
  if not T.fueled(c) then return t("status-no-fuel"), RED, t("status-waiting", c.waiting or 0), t("status-fill") end
  local now = c.now or {items=0, fluid=0, power=0}
  local rate = c.burning and now.power > 0 and now.power or c.full_power or 1
  local left = c.burning and t("status-lasts", span(e/rate*60)) or t("status-saves")
  if c.burning then
    local s = now.items > 0 and t("status-items", U.num(now.items)) or t("status-fluid", U.num(now.fluid))
    return t("status-burning"), GREEN, s, left
  end
  return t("status-idle"), ORANGE, t("status-nothing"), left
end
local function wants(c)                       -- what the fuel station asks of the train network at the moment
  local s = {}
  local stock = U.sum(c.fuel)
  local hold = math.min(c.cfg.solid_hold, U.set("fuel-items-capacity"))
  if c.cfg.solid and stock < math.min(c.cfg.solid_low, hold) then s[#s+1] = "[item="..c.cfg.solid.."] "..U.num(hold-stock) end
  local fluid = U.sum(c.fuel_fluid)
  hold = math.min(c.cfg.fluid_hold, U.set("fuel-fluid-capacity"))
  if c.cfg.fluid and fluid < math.min(c.cfg.fluid_low, hold) then s[#s+1] = "[fluid="..c.cfg.fluid.."] "..U.num(hold-fluid) end
  return #s > 0 and table.concat(s, "  ") or nil
end
--- A train that brings fuel to the third track, and whether it still has to fetch it ("fetch"), is being loaded
--- ("load") or comes with it ("way"). LTN puts a stop on the bare rail before every station, so the end of the
--- path says nothing; the schedule does.
local function on_way(c)
  local stop, best, stage = c.stops.c, nil, nil
  for _, x in pairs(stop.get_train_stop_trains()) do
    local s = x.schedule
    if s and not x.manual_mode then
      local before
      for i = s.current, #s.records do
        local name = s.records[i].station
        if name == stop.backer_name then
          if not before then return x, "way" end
          -- LTN keeps the depot as the first record: standing there with an order is fine, driving there means that
          -- all is done. Cybersyn has it as the last one.
          local waits, home = x.state == defines.train_state.wait_station, c.system == "ltn" and s.current == 1
          if not best and (waits or not home) then best, stage = x, waits and not home and before == s.current and "load" or "fetch" end
          break
        elseif name then before = before or i end
      end
    end
  end
  return best, stage
end
Gui.on_way = on_way
local function second(c, k)                   -- the train that waits on the grounds behind the first one
  for _, j in pairs(storage.jobs) do
    if j.id == c.id and j.lane == k and j.train.valid and j.train ~= c.lanes[k].train then
      local p = j.train.front_stock.position
      if j.train.front_stock.surface == c.surface and math.abs(p.x-c.position.x) < 80 and math.abs(p.y-c.position.y) < 66 then return j.train end
    end
  end
end
local function train_line(train) return t("train-line", U.train_name(train), #train.carriages) end

---------------------------------------------------------------- the five tabs
local build, refresh = {}, {}

function build.overview(c, p, r)
  local cols = add(p, {type="flow"}, {horizontal_spacing=10})
  local left, right = column(cols, {vertical_spacing=10, width=440}), column(cols, {vertical_spacing=10, width=434})
  local f = left.add{type="frame", style="dc_frame_dark"}
  f.add{type="camera", style="dc_camera", position=U.pos(c, 0, -14), surface_index=c.surface.index, zoom=0.2}
  f = panel(left, t("tracks"), 440, {height=300})
  local g = grid(f, {{t("track"),104},{t("train"),176},{t("now"),132}})
  for _, k in pairs{"a","a2","b","b2","c"} do
    r[k.."_name"] = label(g, k:len() == 1 and t("track-"..k) or t("second"), k:len() == 1 and "dc_bold" or "dc_muted", {width=104})
    r[k.."_train"] = label(g, "", nil, {width=176})
    r[k.."_state"] = label(g, "", nil, {width=132})
  end

  f = panel(right, t("store"), 434)
  for _, k in pairs{"waste","waste_fluid"} do
    local line = row(f)
    icon(line, k == "waste" and "solids" or "fluids", 24); label(line, t(k)); space(line); r[k.."_text"] = label(line, "")
    bar(f, r, k, 408)
    r[k.."_icons"] = label(f, "", "dc_text", {maximal_width=408})
  end
  f = panel(right, t("fuel"), 434)
  for _, k in pairs{"fuel","fuel_fluid"} do
    local line = row(f)
    label(line, t(k == "fuel" and "solid" or "liquid")); space(line); r[k.."_text"] = label(line, "")
    bar(f, r, k, 408, true)
  end
  label(f, t("mark-hint"), "dc_muted", {maximal_width=408})
  f = panel(right, nil, 434)
  local line = row(f); label(line, t("burned")); space(line); r.burned = label(line, "")
  line = row(f); label(line, t("pollution")); space(line); r.pollution = label(line, "")
  add(f, {type="button", caption=t("scan"), tooltip=t("scan-tip"), style="dc_button", tags={dc="scan"}}, {width=408})
end
function refresh.overview(c, r)
  for _, k in pairs{"a","b"} do
    local x = c.lanes[k].train
    local w = second(c, k)
    if x and x.valid then
      set(r[k.."_train"], train_line(x))
      local j = storage.jobs[x.id]
      local part = j and j.first and j.first > 0 and math.floor(100*(1-(j.items+j.fluids)/j.first)) or 0
      set(r[k.."_state"], t("unloaded", part), GREEN)
    else
      set(r[k.."_train"], c.cfg[k.."_on"] and t("free") or t("off"))
      set(r[k.."_state"], c.cfg[k.."_on"] and t("waits-cargo") or "", GREY)
    end
    set(r[k.."2_train"], w and train_line(w) or "")
    set(r[k.."2_state"], w and t("waits-inside") or "", WHITE)
    for _, n in pairs{"name","train","state"} do r[k.."2_"..n].visible = w ~= nil end
  end
  local x, w, stage = c.lanes.c.train, on_way(c)
  local asks = wants(c)
  if x and x.valid then set(r.c_train, train_line(x)); set(r.c_state, t("unloading"), GREEN)
  elseif w then set(r.c_train, train_line(w)); set(r.c_state, t(stage == "way" and "on-way" or stage == "load" and "loads" or "fetches"), GREEN)
  elseif not c.cfg.c_on then set(r.c_train, t("off")); set(r.c_state, "")
  elseif asks then set(r.c_train, asks); set(r.c_state, t("ordered"), ORANGE)
  else set(r.c_train, t("free")); set(r.c_state, t("enough"), GREY) end
  for _, k in pairs{"waste","waste_fluid"} do
    local n, max = fill(c, r, k)
    r[k.."_text"].caption = t("of", U.num(n), U.num(max))
    r[k.."_icons"].caption = icons(c[k], k == "waste" and "item" or "fluid", 5)
  end
  for _, k in pairs{"fuel","fuel_fluid"} do
    local n, max = fill(c, r, k)
    r[k.."_text"].caption = t("of", U.num(n), U.num(max))
  end
  r.burned.caption = U.num(c.stat.items + c.stat.fluid/25)
  r.pollution.caption = U.num(c.now and c.now.pollution or 0)
end

local function fuel_info(c, k)
  local n = c.cfg[k]
  if not n then return t("fuel-none"), t("fuel-choose") end
  local p = k == "solid" and prototypes.item[n] or prototypes.fluid[n]
  local v = (k == "solid" and U.item_fuel(n) or U.fluid_fuel(n) or 0)/1e6
  return p.localised_name, t(k == "solid" and "energy-item" or "energy-fluid", string.format(v >= 10 and "%.0f" or "%.2f", v))
end
function build.fuel(c, p, r)
  local cols = add(p, {type="flow"}, {horizontal_spacing=10})
  local items, fluids = {}, {}
  for _, k in pairs{"chemical","biomass"} do if prototypes.fuel_category[k] then items[#items+1] = {filter="fuel-category", ["fuel-category"]=k} end end
  for n in pairs(prototypes.fluid) do if U.fluid_fuel(n) then fluids[#fluids+1] = n end end
  for _, k in pairs{"solid","fluid"} do
    local store = k == "solid" and "fuel" or "fuel_fluid"
    local f = panel(cols, t(k == "solid" and "solid-fuel" or "liquid-fuel"), 437, {height=236})
    if k == "solid" or #fluids > 0 then
      local line = row(f)
      if k == "solid" then line.add{type="choose-elem-button", elem_type="item", item=c.cfg.solid, elem_filters=items, tags={dc="solid"}}
      else line.add{type="choose-elem-button", elem_type="fluid", fluid=c.cfg.fluid, elem_filters={{filter="name", name=fluids}}, tags={dc="fluid"}} end
      local two = column(line, {vertical_spacing=0})
      r[k.."_name"] = label(two, "", "dc_bold"); r[k.."_info"] = label(two, "", "dc_muted")
      bar(f, r, store, 411, true)
      r[store.."_text"] = label(f, "", "dc_muted")
      line = row(f); label(line, t("hold"), nil).tooltip = t("hold-tip"); space(line); number(line, c, k.."_hold")
      line = row(f); label(line, t("low"), nil).tooltip = t("low-tip"); space(line); number(line, c, k.."_low")
    else label(f, t("no-burning-fluids"), "dc_muted", {maximal_width=411}) end
  end
  local f = panel(p, t("delivery"), 884)
  local W = {250, 400, 200}
  local g = grid(f, {{t("way"),W[1]},{t("now"),W[2]},{t("allow"),W[3]}})
  for _, k in pairs{"train","robots","inserter","pipe"} do
    local x = cell(g, W[1]); icon(x, k, 28); label(x, t("by-"..k), "dc_bold")
    r["by_"..k] = label(g, "", nil, {width=W[2]})
    x = cell(g, W[3])
    if k == "train" then check(x, c, "c_on", t("yes")) elseif k == "robots" then check(x, c, "drones", t("yes"), t("drones-tip")) else label(x, t("always")) end
  end
  f = panel(p, nil, 884)
  local line = row(f, {horizontal_spacing=40})
  local x = column(line, {vertical_spacing=0}); label(x, t("power"), "dc_muted"); r.power = label(x, "", "dc_big")
  x = column(line, {vertical_spacing=0}); label(x, t("lasts"), "dc_muted"); r.lasts = label(x, "", "dc_big")
  space(line)
  label(line, t("fuel-hint"), "dc_muted", {width=420})
end
function refresh.fuel(c, r)
  for _, k in pairs{"solid","fluid"} do
    local store = k == "solid" and "fuel" or "fuel_fluid"
    if r[store] then
      r[k.."_name"].caption, r[k.."_info"].caption = fuel_info(c, k)
      local n, max = fill(c, r, store)
      r[store.."_text"].caption = t("of", U.num(n), U.num(max))
    end
  end
  local x, w, stage = c.lanes.c.train, on_way(c)
  local asks = wants(c)
  set(r.by_train, not c.cfg.c_on and t("off") or x and x.valid and t("train-here", U.train_name(x)) or w and t(stage == "way" and "train-way" or stage == "load" and "train-loads" or "train-fetches", U.train_name(w)) or asks and t("train-ordered", asks) or t("enough"))
  local n = 0
  local point = c.hatch.get_requester_point()
  for _, i in pairs(point and point.targeted_items_deliver or {}) do n = n + (i.count or 0) end
  set(r.by_robots, not c.cfg.solid and t("choose-solid") or not c.cfg.drones and t("off") or not point and t("robots-none") or n > 0 and t("robots-carry", U.num(n)) or (c.asked or 0) > 0 and t("robots-asked", U.num(c.asked)) or t("enough"))
  set(r.by_inserter, c.cfg.solid and t("inserter-hint") or t("choose-solid"))
  set(r.by_pipe, c.wrong_fluid and t("wrong-fluid", "[fluid="..c.wrong_fluid.."]") or c.cfg.fluid and t("pipe-hint", "[fluid="..c.cfg.fluid.."]") or t("choose-fluid"), c.wrong_fluid and RED or WHITE)
  local now = c.now and c.now.power or 0
  r.power.caption = t("mw", string.format("%.1f", now/1e6))
  local e = T.energy(c)
  r.lasts.caption = not T.fueled(c) and t("nothing") or span(e/(now > 0 and now or c.full_power or 1)*60)
end

function build.network(c, p, r)
  local both = U.has("ltn") and U.has("cybersyn")
  local top = add(p, {type="flow"}, {horizontal_spacing=10})
  local f = panel(top, t("name"), both and 437 or 884, both and {height=128} or nil)
  local line = both and column(f, {vertical_spacing=8}) or row(f)
  add(line, {type="textfield", text=c.cfg.base or "", lose_focus_on_confirm=true, tooltip=t("name-tip"), tags={dc="base"}}, {width=260})
  label(line, t(both and "name-short" or "name-hint"), "dc_muted", both and {width=405} or {left_margin=12, width=560})
  if both then
    f = panel(top, t("system"), 437, {height=128})
    line = add(f, {type="flow"}, {horizontal_spacing=0})
    for _, k in pairs{"ltn","cybersyn"} do r["system_"..k] = line.add{type="button", caption=k == "ltn" and "LTN" or "Cybersyn", style="dc_side", tags={dc="system", to=k}} end
    label(f, t("system-hint"), "dc_muted", {width=405})
  end
  f = panel(p, t("stations"), 884)
  local cyb = U.system(c.cfg) == "cybersyn"
  r.cyb = cyb
  local W = cyb and {210, 220, 90, 100, 120, 110} or {240, 250, 100, 130, 130}
  local heads = {{t("station"),W[1]},{t("takes"),W[2]},{t("on"),W[3]},{t("network"),W[#W-1]},{t("priority"),W[#W]}}
  if cyb then table.insert(heads, 4, {t("signal"),W[4]}); heads[5][1] = t("mask") end
  local g = grid(f, heads)
  for _, k in pairs{"a","b","c"} do
    r["stop_"..k] = label(g, "", "dc_bold", {width=W[1]})
    local x = cell(g, W[2]); icon(x, k == "a" and "solids" or k == "b" and "fluids" or "fuel", 28); label(x, t("takes-"..k))
    check(cell(g, W[3]), c, k.."_on")
    if cyb then cell(g, W[4]).add{type="choose-elem-button", elem_type="signal", signal=k == "c" and B.signal(c, k) or c.cfg[k.."_sig"], tooltip=t(k == "c" and "signal-tip" or "signal-any-tip"), tags={dc=k.."_sig"}} end
    number(cell(g, W[#W-1]), c, k.."_net")
    x = cell(g, W[#W])
    if k == "c" then number(x, c, "priority") else label(x, t("not-needed"), "dc_muted") end
  end
  label(f, t(cyb and "mask-hint" or "network-hint"), "dc_muted", {maximal_width=850})
  f = panel(p, t("entry"), 884)
  line = row(f)
  local two = column(line, {vertical_spacing=8, width=500})
  local sides = add(two, {type="flow"}, {horizontal_spacing=0})
  for _, k in pairs{"left","right"} do r["side_"..k] = sides.add{type="button", caption=t("entry-"..k), style="dc_side", tooltip=t("entry-tip"), tags={dc="entry", to=k}} end
  r.turn = label(two, "", "dc_text", {maximal_width=480})
  space(line)
  local pic = column(line, {vertical_spacing=2})
  r.plan = add(pic, {type="sprite", sprite="disposal-complex-gui-entry-left", resize_to_sprite=false}, {width=320, height=104})
  local names = row(pic, {width=320})
  r.name_left = label(names, "", "dc_bold", {left_margin=10}); space(names); r.name_right = label(names, "", "dc_bold", {right_margin=10})
end
function refresh.network(c, r)
  for _, k in pairs{"a","b","c"} do r["stop_"..k].caption = c.stops[k].backer_name end
  local side = c.cfg.entry
  for _, k in pairs{"left","right"} do
    local s = k == side and "dc_side_on" or "dc_side"
    if r["side_"..k].style.name ~= s then r["side_"..k].style = s end
  end
  local system = U.system(c.cfg)
  for _, k in pairs{"ltn","cybersyn"} do
    local x, s = r["system_"..k], k == system and "dc_side_on" or "dc_side"
    if x and x.style.name ~= s then x.style = s end
  end
  r.plan.sprite = "disposal-complex-gui-entry-"..side
  set(r.name_left, t(side == "left" and "way-in" or "way-out"), side == "left" and GREEN or ORANGE)
  set(r.name_right, t(side == "left" and "way-out" or "way-in"), side == "left" and ORANGE or GREEN)
  if not system then set(r.turn, t("no-network-mod"), RED)
  elseif not B.wire(c) then set(r.turn, t("state-no-ltn"), RED)
  elseif not U.settled(c) then set(r.turn, t("state-leaving", c.leaving or 0), ORANGE)
  else set(r.turn, t("entry-ok"), GREY) end
end

function build.keep(c, p, r)
  local f = panel(p, nil, 884)
  local line = row(f); icon(line, "keep", 28); label(line, t("keep"), "dc_heading")
  label(f, t("keep-hint"), "dc_text", {maximal_width=850})
  local list = {item={}, fluid={}}
  for k in pairs(c.cfg.keep) do local ty, n = k:match("^(%a+)/(.+)$"); list[ty][#list[ty]+1] = n end
  r.slots = {}
  for _, ty in pairs{"item","fluid"} do
    table.sort(list[ty])
    f = panel(p, t("keep-"..ty), 884)
    local g = f.add{type="table", column_count=KEEP, style="slot_table"}
    local n = ty == "item" and math.max(40, math.ceil((#list[ty]+1)/KEEP)*KEEP) or KEEP
    for i = 1, n do
      r.slots[#r.slots+1] = g.add{type="choose-elem-button", elem_type=ty, item=ty == "item" and list.item[i] or nil, fluid=ty == "fluid" and list.fluid[i] or nil, style="slot_button", tags={dc="keep", type=ty}}
    end
  end
  f = panel(p, t("kept"), 884, {height=210})
  local s = add(f, {type="scroll-pane", horizontal_scroll_policy="never"}, {maximal_height=160, horizontally_stretchable=true})
  r.kept = s
end
function refresh.keep(c, r)
  local list, key = {}, ""
  for id, k in pairs(storage.kept) do if k.id == c.id and k.train.valid then list[#list+1] = k.train; key = key..id.."," end end
  if r.kept_key == key then return end
  r.kept_key = key
  r.kept.clear()
  if #list == 0 then label(r.kept, t("kept-none"), "dc_muted") return end
  local W = {230, 230, 250, 110}
  local g = grid(r.kept, {{t("train"),W[1]},{t("depot"),W[2]},{t("cargo"),W[3]},{"",W[4]}})
  for _, x in pairs(list) do
    label(g, U.train_name(x), "dc_bold", {width=W[1]})
    label(g, x.station and x.station.backer_name or "", nil, {width=W[2]})
    label(g, U.cargo_text(U.cargo(x).list, 3), nil, {width=W[3]})
    g.add{type="button", caption=t("show"), style="dc_button", tags={dc="show", train=x.id}}
  end
end

local STATE = {coming=WHITE, unloading=GREEN, done=WHITE, lost=GREY, kept=ORANGE, long=RED, ["no-path"]=RED, below=ORANGE}
function build.log(c, p, r)
  local line = add(p, {type="flow"}, {horizontal_spacing=10})
  for _, k in pairs{"trains","items","fluid","heat"} do
    local f = panel(line, nil, 213.5 - 0.5, {height=74})
    label(f, t("sum-"..k), "dc_muted"); r["sum_"..k] = label(f, "", "dc_big")
  end
  local f = panel(p, t("last-trains"), 884, {height=430})
  r.list = add(f, {type="scroll-pane", horizontal_scroll_policy="never"}, {maximal_height=380, horizontally_stretchable=true})
  line = row(p)
  local own = game.get_player(r.player)
  r.chat = line.add{type="checkbox", state=own and own.mod_settings["disposal-complex-chat"].value or false, caption=t("chat-me"), tags={dc="chat"}}
  space(line)
  line.add{type="button", caption=t("clear-log"), style="dc_button", tags={dc="clear-log"}}
end
function refresh.log(c, r)
  r.sum_trains.caption, r.sum_items.caption, r.sum_fluid.caption = U.num(c.stat.trains), U.num(c.stat.items), U.num(c.stat.fluid)
  r.sum_heat.caption = t("gj", string.format("%.1f", c.stat.heat/1e9))
  if r.rev ~= c.log_rev then
    r.rev, r.times, r.live = c.log_rev, {}, {}
    r.list.clear()
    if #c.log == 0 then label(r.list, t("log-empty"), "dc_muted") return end
    local W = {90, 200, 300, 240}
    local g = grid(r.list, {{t("when"),W[1]},{t("train"),W[2]},{t("cargo"),W[3]},{t("result"),W[4]}})
    for i, e in pairs(c.log) do
      r.times[i] = label(g, "", "dc_muted", {width=W[1]})
      label(g, e.train, "dc_bold", {width=W[2]})
      label(g, e.cargo, nil, {width=W[3]})
      local x = label(g, e.state == "done" and t("log-done", span(e.took or 0)) or t("log-"..e.state), nil, {width=W[4], font_color=STATE[e.state]})
      if e.state == "coming" then r.live[#r.live+1] = {e=e, label=x} end
    end
  end
  -- called trains: where are they now
  if #r.live > 0 then
    local by = {}
    for _, j in pairs(storage.jobs) do if j.log and j.train.valid then by[j.log] = j.train.state end end
    local S = defines.train_state
    for _, x in pairs(r.live) do
      local s = by[x.e]
      if s == S.destination_full or s == S.wait_station then set(x.label, t("log-queue"), GREY)
      elseif s == S.no_path then set(x.label, t("log-lost-way"), RED)
      elseif s == S.manual_control or s == S.manual_control_stop then set(x.label, t("log-manual"), ORANGE)
      elseif s then set(x.label, t("log-on-way"), WHITE) end
    end
  end
  for i, x in pairs(r.times) do local e = c.log[i]; if e then x.caption = game.tick-e.tick < 600 and t("just-now") or span(game.tick-e.tick) end end
end

---------------------------------------------------------------- the window
function Gui.close(player)
  local f = player.gui.screen[NAME]
  if f then f.destroy() end
  storage.open[player.index] = nil
end

local function show(o, c, tab)
  o.tab = tab
  for _, x in pairs(TABS) do
    local tail = x[1] == tab and "_on" or ""
    o.tabs[x[1]].icon.style, o.tabs[x[1]].name.style = "dc_tab_icon"..tail, "dc_tab"..tail
  end
  o.page.clear()
  o.r = {player=o.player}
  build[tab](c, o.page, o.r)
end

function Gui.open(player, c, tab)
  Gui.close(player)
  local f = player.gui.screen.add{type="frame", name=NAME, direction="vertical", style="dc_window"}
  f.auto_center = true
  local top = row(f, {height=46, left_padding=18, right_padding=6, horizontal_spacing=12})
  top.drag_target = f
  label(top, {"entity-name.disposal-complex"}, "dc_title").ignored_by_interaction = true
  local o = {id=c.id, player=player.index, tabs={}}
  o.name = label(top, "", "dc_muted"); o.name.ignored_by_interaction = true
  space(top).ignored_by_interaction = true
  top.add{type="empty-widget", style="dc_hazard", ignored_by_interaction=true}
  top.add{type="button", caption=t("on-map"), style="dc_button", tags={dc="map"}}
  top.add{type="sprite-button", sprite="utility/close_black", style="dc_close", tooltip=t("close"), tags={dc="close"}}
  local tabs = add(f, {type="flow"}, {horizontal_spacing=2})
  for _, x in pairs(TABS) do
    local g = add(tabs, {type="flow"}, {horizontal_spacing=0})
    o.tabs[x[1]] = {icon=g.add{type="sprite-button", sprite="disposal-complex-gui-"..x[2], style="dc_tab_icon", tags={dc="tab", tab=x[1]}},
      name=g.add{type="button", caption=t("tab-"..x[1]), style="dc_tab", tags={dc="tab", tab=x[1]}}}
  end
  local body = f.add{type="frame", direction="vertical", style="dc_body"}
  local s = body.add{type="frame", direction="horizontal", style="dc_strip"}
  o.status, o.rate = label(s, "", "dc_bold"), label(s, "", "dc_muted")
  space(s)
  o.left = label(s, "", "dc_muted")
  o.page = column(body, {vertical_spacing=10})
  storage.open[player.index] = o
  show(o, c, tab or "overview")
  Gui.refresh(player.index)
  player.opened = f
end

function Gui.refresh(index)
  local o = storage.open[index]
  if not o then return end
  local c = storage.complexes[o.id]
  local player = game.get_player(index)
  if not c or not c.core.valid or not o.page or not o.page.valid then if player then Gui.close(player) end return end
  local a, color, b, d = status(c)
  set(o.status, {"", "● ", a}, color); o.rate.caption, o.left.caption = b, d
  o.name.caption = c.stops.a.backer_name:gsub("%s+%S+%s+(%d+)$", " %1")
  refresh[o.tab](c, o.r)
end

local LIMIT = {a_net=true, b_net=true, c_net=true, priority=true, solid_hold=true, solid_low=true, fluid_hold=true, fluid_low=true}
local function complex(e)
  local o = storage.open[e.player_index]
  return o and storage.complexes[o.id], o
end
function Gui.changed(e)
  local tag = e.element and e.element.valid and e.element.tags.dc
  local c, o = nil, nil
  if tag then c, o = complex(e) end
  if not c then return end
  local el, cfg = e.element, c.cfg
  if tag == "keep" then
    cfg.keep = {}
    for _, b in pairs(o.r.slots or {}) do if b.valid and b.elem_value then cfg.keep[b.tags.type.."/"..b.elem_value] = true end end
  elseif tag == "solid" or tag == "fluid" then
    local v = el.elem_value
    if tag == "solid" and v and not U.item_fuel(v) then el.elem_value = cfg.solid return end
    if tag == "solid" and v ~= cfg.solid then
      -- what is left of the old fuel goes to the store, so the hatch is free for the new one
      local inv = c.hatch.get_inventory(defines.inventory.chest)
      for _, i in pairs(inv.get_contents()) do c.fuel[i.name] = (c.fuel[i.name] or 0) + i.count end
      inv.clear()
    end
    cfg[tag] = v
    if tag == "solid" then B.hatch(c) end
    Gui.refresh(e.player_index)
  elseif tag == "a_sig" or tag == "b_sig" or tag == "c_sig" then
    cfg[tag] = el.elem_value
    if tag == "c_sig" then
      if not el.elem_value then el.elem_value = B.signal(c, "c") end
      B.retune(c)
    end
  elseif tag == "chat" then
    game.get_player(e.player_index).mod_settings["disposal-complex-chat"] = {value=el.state}
  elseif LIMIT[tag] then
    local n = tonumber(el.text)
    if n then cfg[tag] = math.max(-2147483648, math.min(2147483647, math.floor(n))) end
  elseif el.type == "checkbox" then cfg[tag] = el.state
  end
end
function Gui.confirmed(e)
  local tag = e.element.valid and e.element.tags.dc
  local c = tag == "base" and complex(e)
  if not c then return end
  local s = e.element.text:match("^%s*(.-)%s*$")
  c.cfg.base = s ~= "" and s or nil
  B.rename(c)
  Gui.refresh(e.player_index)
end
local function look_at(player, surface, position)
  Gui.close(player)
  player.set_controller{type=defines.controllers.remote, surface=surface, position=position}
end
function Gui.click(e)
  local tag = e.element and e.element.valid and e.element.tags.dc
  if not tag then return end
  local player = game.get_player(e.player_index)
  if tag == "close" then Gui.close(player) return end
  local c, o = complex(e)
  if not c then return end
  if tag == "tab" then show(o, c, e.element.tags.tab); Gui.refresh(e.player_index)
  elseif tag == "map" then look_at(player, c.surface, c.position)
  elseif tag == "scan" then player.print(t("scan-result", T.scan(c.force)))
  elseif tag == "entry" then c.cfg.entry = e.element.tags.to; Gui.refresh(e.player_index)
  elseif tag == "system" then
    c.cfg.system = e.element.tags.to
    show(o, c, "network"); Gui.refresh(e.player_index)
  elseif tag == "clear-log" then Log.clear(c); Gui.refresh(e.player_index)
  elseif tag == "show" then
    local k = storage.kept[e.element.tags.train]
    if k and k.train.valid then look_at(player, k.train.front_stock.surface, k.train.front_stock.position) end
  end
end
return Gui

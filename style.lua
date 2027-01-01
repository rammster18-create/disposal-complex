-- Own look of the window. Every style has its own name, so no other window changes.
local G = "__disposal-complex__/graphics/gui/"
local S = data.raw["gui-style"].default
local BLACK, WHITE, CREAM = {0.08,0.05,0.02}, {1,1,1}, {1,0.9,0.75}

-- nine pieces of a picture: the corners keep their size, the rest stretches
local function nine(file, w, h, c, tint)
  local function s(x, y, sw, sh) return {filename=G..file, position={x,y}, size={sw,sh}, tint=tint} end
  local mw, mh = w-2*c, h-2*c
  return {base={
    left_top=s(0,0,c,c), top=s(c,0,mw,c), right_top=s(w-c,0,c,c),
    left=s(0,c,c,mh), center=s(c,c,mw,mh), right=s(w-c,c,c,mh),
    left_bottom=s(0,h-c,c,c), bottom=s(c,h-c,mw,c), right_bottom=s(w-c,h-c,c,c)}}
end
local function whole(file, w, h) return {base={filename=G..file, position={0,0}, size={w,h}}} end

S.dc_window = {type="frame_style", parent="frame", graphical_set=whole("window.png",960,804), width=960, height=804,
  top_padding=22, bottom_padding=24, left_padding=28, right_padding=28, use_header_filler=false,
  vertical_flow_style={type="vertical_flow_style", vertical_spacing=0}}
S.dc_body = {type="frame_style", parent="frame", graphical_set=nine("body.png",32,32,2), padding=10, width=904, height=660, use_header_filler=false,
  vertical_flow_style={type="vertical_flow_style", vertical_spacing=10}}
S.dc_strip = {type="frame_style", parent="frame", graphical_set=nine("strip.png",32,32,2), height=40, width=884, top_padding=8, bottom_padding=8, left_padding=12, right_padding=12, use_header_filler=false,
  horizontal_flow_style={type="horizontal_flow_style", horizontal_spacing=24, vertical_align="center"}}
S.dc_panel = {type="frame_style", parent="frame", graphical_set=nine("panel.png",256,256,3), top_padding=8, bottom_padding=10, left_padding=12, right_padding=12, use_header_filler=false,
  vertical_flow_style={type="vertical_flow_style", vertical_spacing=8}}
S.dc_frame_dark = {type="frame_style", parent="frame", graphical_set=nine("strip.png",32,32,2), padding=3, use_header_filler=false}

local function button(file, w, h, c, font, over, down)
  return {type="button_style", parent="button", font=font or "default-bold", minimal_width=0,
    default_font_color=BLACK, hovered_font_color=BLACK, clicked_font_color=BLACK, disabled_font_color={0.35,0.33,0.3},
    default_graphical_set=nine(file,w,h,c), hovered_graphical_set=over or nine("tab-on.png",240,44,4), clicked_graphical_set=down or nine("tab-on.png",240,44,4,{0.8,0.75,0.7}),
    selected_graphical_set=nine("tab-on.png",240,44,4), selected_hovered_graphical_set=nine("tab-on.png",240,44,4), selected_clicked_graphical_set=nine("tab-on.png",240,44,4),
    disabled_graphical_set=nine(file,w,h,c,{0.7,0.7,0.7})}
end
S.dc_button = button("button.png",240,40,4); S.dc_button.height = 34; S.dc_button.left_padding = 14; S.dc_button.right_padding = 14
S.dc_close = button("button.png",240,40,4); S.dc_close.width = 34; S.dc_close.height = 34; S.dc_close.padding = 6

-- a tab is two buttons without a gap: the icon and the name
local light, dark = {1.15,1.15,1.15}, {0.8,0.8,0.8}
for _, on in pairs{false, true} do
  local file, tail = on and "tab-on.png" or "tab.png", on and "_on" or ""
  local over, down = nine(file,240,44,2,on and WHITE or light), nine(file,240,44,2,dark)
  local icon, name = button(file,240,44,2,nil,over,down), button(file,240,44,2,nil,over,down)
  icon.width, icon.height, icon.padding = 40, 44, 5
  name.height, name.left_padding, name.right_padding = 44, 6, 14
  local color = on and BLACK or WHITE
  for _, k in pairs{"default_font_color","hovered_font_color","clicked_font_color"} do name[k] = color end
  S["dc_tab_icon"..tail], S["dc_tab"..tail] = icon, name
  local side = table.deepcopy(name)
  side.width, side.height, side.padding, side.left_padding, side.right_padding = 142, 34, 0, 0, 0
  S["dc_side"..tail] = side
end

S.dc_title = {type="label_style", parent="frame_title", font="heading-1", font_color=CREAM}
S.dc_heading = {type="label_style", font="default-large-bold", font_color=CREAM}
S.dc_muted = {type="label_style", font_color={0.79,0.77,0.74}, single_line=false}
S.dc_bold = {type="label_style", font="default-bold", font_color=WHITE}
S.dc_big = {type="label_style", font="heading-1", font_color=WHITE}
S.dc_text = {type="label_style", single_line=false}
S.dc_head = {type="label_style", font="default-semibold", font_color={0.84,0.82,0.78}}
S.dc_hazard = {type="empty_widget_style", graphical_set=whole("hazard.png",320,20), width=320, height=20}
S.dc_mark = {type="empty_widget_style", graphical_set=whole("mark.png",4,4), width=2, height=22}
S.dc_camera = {type="camera_style", width=430, height=262}
S.dc_bar = {type="progressbar_style", parent="progressbar", bar_width=22, height=22, horizontally_stretchable="on"}

for _, n in pairs{"overview","fuel","network","keep","log","train","robots","inserter","pipe","solids","fluids","gas"} do
  data:extend{{type="sprite", name="disposal-complex-gui-"..n, filename=G.."icon-"..n..".png", size=64, flags={"gui-icon"}}}
end
for _, n in pairs{"left","right"} do
  data:extend{{type="sprite", name="disposal-complex-gui-entry-"..n, filename=G.."entry-"..n..".png", width=320, height=104, flags={"gui-icon"}}}
end

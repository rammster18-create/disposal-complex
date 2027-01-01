-- the complex stands in the menus right behind the burner of Pyanodons Industry, wherever other mods have moved that one
local item, recipe = data.raw.item["disposal-complex"], data.raw.recipe["disposal-complex"]
local burner, how = data.raw.item["py-burner"], data.raw.recipe["py-burner"]
if burner and burner.subgroup then
  item.subgroup, item.order = burner.subgroup, (burner.order or "").."-z[disposal-complex]"
  if how then recipe.subgroup, recipe.order = how.subgroup, (how.order or burner.order or "").."-z[disposal-complex]" end
end

-- ore under the complex must not take the cursor: Pyanodon gives its ores 40, all the others have 50 like the trains
for _, ore in pairs(data.raw.resource) do if (ore.selection_priority or 50) > 40 then ore.selection_priority = 40 end end

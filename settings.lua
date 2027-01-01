data:extend{
  {type="string-setting", name="disposal-complex-names", setting_type="runtime-global", default_value="english", allowed_values={"english","russian"}, order="a"},
  {type="int-setting", name="disposal-complex-items-per-second", setting_type="runtime-global", default_value=100, minimum_value=1, maximum_value=10000, order="b"},
  {type="int-setting", name="disposal-complex-fluid-per-second", setting_type="runtime-global", default_value=2500, minimum_value=1, maximum_value=1000000, order="c"},
  {type="double-setting", name="disposal-complex-fuel-multiplier", setting_type="runtime-global", default_value=1, minimum_value=0.01, maximum_value=100, order="d"},
  {type="double-setting", name="disposal-complex-pollution-multiplier", setting_type="runtime-global", default_value=3, minimum_value=0, maximum_value=100, order="e"},
  {type="int-setting", name="disposal-complex-items-capacity", setting_type="runtime-global", default_value=100000, minimum_value=1000, order="f"},
  {type="int-setting", name="disposal-complex-fluid-capacity", setting_type="runtime-global", default_value=1000000, minimum_value=1000, order="g"},
  {type="int-setting", name="disposal-complex-fuel-items-capacity", setting_type="runtime-global", default_value=20000, minimum_value=100, order="h"},
  {type="int-setting", name="disposal-complex-fuel-fluid-capacity", setting_type="runtime-global", default_value=200000, minimum_value=1000, order="i"},
  {type="bool-setting", name="disposal-complex-chat", setting_type="runtime-per-user", default_value=true, order="a"},
  {type="int-setting", name="disposal-complex-idle", setting_type="runtime-global", default_value=10, minimum_value=0, maximum_value=100, order="j"},
}

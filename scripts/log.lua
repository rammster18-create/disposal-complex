-- The last trains of a complex. An entry is shared with the job of its train, so it follows what happens to it.
local U = require("scripts.util")
local Log = {}
local MAX = 50

--- state: coming, unloading, done, lost, kept, long, no-path, below
function Log.add(c, train, cargo, state, what)
  local e = {tick=game.tick, train=U.train_name(train), cargo=U.cargo_text(cargo.list, 3), total=cargo.items+cargo.fluids, state=state, what=what}
  table.insert(c.log, 1, e)
  c.log[MAX+1] = nil
  c.log_rev = c.log_rev + 1
  return e
end
function Log.set(c, e, state)
  if not e or e.state == state then return end
  if state == "done" then e.took = game.tick - (e.arrived or e.tick) end
  if state == "unloading" then e.arrived = game.tick end
  e.state = state
  c.log_rev = c.log_rev + 1
end
function Log.clear(c) c.log = {}; c.log_rev = c.log_rev + 1 end
function Log.init(c)
  c.log, c.log_rev = c.log or {}, c.log_rev or 0
  c.stat = c.stat or {trains=0, items=0, fluid=0, heat=0}
end
return Log

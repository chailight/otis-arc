-- test harness for otis arc support
-- stubs the norns APIs the script uses, then drives the arc callbacks.
-- param/controlspec behaviour follows norns' Control param as understood:
--   raw is stored normalised (0-1), get() maps + rounds to step,
--   delta adds d * quantum to raw, set() unmaps and only bangs on change.

-- run from anywhere: lua test/test_arc.lua  (or pass the otis folder as arg 1)
local SCRIPT_DIR = arg[1] or ((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/..")

---------------------------------------------------------------- fake clock
local now = 1000
local function advance(dt) now = now + dt end

---------------------------------------------------------------- util
util = {}
function util.clamp(x, lo, hi) return math.min(math.max(x, lo), hi) end
function util.round(x, q)
  q = q or 1
  if q == 0 then return x end
  return math.floor(x / q + 0.5) * q
end
function util.linlin(slo, shi, dlo, dhi, f)
  if f <= slo then return dlo end
  if f >= shi then return dhi end
  return (f - slo) / (shi - slo) * (dhi - dlo) + dlo
end
function util.time() return now end

---------------------------------------------------------------- controlspec
controlspec = {}
local CS = {}
CS.__index = CS
function controlspec.new(minval, maxval, warp, step, default, units, quantum)
  return setmetatable({minval = minval, maxval = maxval, warp = warp,
    step = step or 0, default = default or minval, quantum = quantum or 0.01}, CS)
end
function CS:map(r)
  local v
  if self.warp == "exp" then
    v = self.minval * math.exp(math.log(self.maxval / self.minval) * r)
  else
    v = self.minval + r * (self.maxval - self.minval)
  end
  return util.clamp(util.round(v, self.step), self.minval, self.maxval)
end
function CS:unmap(v)
  v = util.clamp(v, self.minval, self.maxval)
  if self.warp == "exp" then
    return math.log(v / self.minval) / math.log(self.maxval / self.minval)
  end
  return (v - self.minval) / (self.maxval - self.minval)
end

---------------------------------------------------------------- params
local P = {list = {}, by_id = {}}
params = P
local function add(p) table.insert(P.list, p); P.by_id[p.id] = p; return p end
function P:add_separator() end
function P:hide() end
function P:show() end
_menu = {rebuild_params = function() end}
function P:add_group() end
function P:add_control(id, name, cs, formatter)
  add({id = id, name = name, kind = "control", cs = cs, raw = cs:unmap(cs.default), formatter = formatter,
    get = function(self) return P:get(self.id) end})
end
function P:add_option(id, name, options, default)
  add({id = id, kind = "number", min = 1, max = #options, value = default or 1})
end
function P:add_number(id, name, min, max, default)
  add({id = id, kind = "number", min = min, max = max, value = default})
end
function P:add_file(id) add({id = id, kind = "file", value = "-"}) end
function P:add_trigger(id) add({id = id, kind = "trigger"}) end
function P:add(t)
  if t.type == "option" then
    P:add_option(t.id, t.name, t.options, t.default)
    P.by_id[t.id].action = t.action
  end
end
function P:set_action(id, f) P.by_id[id].action = f end
local function bang(p)
  if p.action then p.action(P:get(p.id)) end
end
function P:get(id)
  local p = assert(P.by_id[id], "no param " .. tostring(id))
  if p.kind == "control" then return p.cs:map(p.raw) end
  return p.value
end
local function set_raw(p, r)
  r = util.clamp(r, 0, 1)
  if p.raw ~= r then p.raw = r; bang(p) end
end
function P:set(id, v)
  local p = assert(P.by_id[id], "no param " .. tostring(id))
  if p.kind == "control" then
    set_raw(p, p.cs:unmap(v))
  else
    v = util.clamp(v, p.min or v, p.max or v)
    if p.value ~= v then p.value = v; bang(p) end
  end
end
function P:delta(id, d)
  local p = assert(P.by_id[id], "no param " .. tostring(id))
  if p.kind == "control" then
    set_raw(p, p.raw + d * p.cs.quantum)
  else
    P:set(id, p.value + d)
  end
end
function P:bang() for _, p in ipairs(P.list) do if p.kind ~= "trigger" then bang(p) end end end

---------------------------------------------------------------- hardware / system stubs
local noop = function() end
local function sink() return setmetatable({}, {__index = function() return noop end}) end
-- softcut records the calls the tests check
local sc_calls = {cut_cut = {}, rec_level = {}}
softcut = setmetatable({
  level_cut_cut = function(src, dst, v) sc_calls.cut_cut[src .. ">" .. dst] = v end,
  rec_level = function(i, v) sc_calls.rec_level[i] = v end,
}, {__index = function() return noop end})
audio = sink()
engine = sink()
screen = sink()
os.execute = noop
clock = {run = noop, sleep = noop}
poll = {set = function() return {start = noop} end}
metro = {init = function() return {start = noop, stop = noop} end, free_all = noop}
midi = {connect = function() return {} end, to_msg = function() return {} end}
local gleds = {}
local G = {all = function() gleds = {} end, refresh = noop}
function G:led(x, y, v) gleds[x .. "," .. y] = v end
grid = {connect = function() return G end}

-- arc stub records leds of the last frame
local leds, frame = {}, {}
local A = {}
function A:all(v) frame = {{}, {}, {}, {}} end
function A:led(ring, x, v)
  assert(x >= 1 and x <= 64, "led index out of range: ring " .. ring .. " x " .. tostring(x))
  assert(v >= 0 and v <= 15, "led level out of range: " .. tostring(v))
  frame[ring][x] = v
end
function A:refresh() leds = frame end
arc = {connect = function() return A end}

function include(path) return dofile(SCRIPT_DIR .. "/" .. path .. ".lua") end

---------------------------------------------------------------- load script
dofile(SCRIPT_DIR .. "/otis.lua")
init()

---------------------------------------------------------------- test helpers
local pass, fail = 0, 0
local function check(name, cond, detail)
  if cond then pass = pass + 1; print("  pass  " .. name)
  else fail = fail + 1; print("  FAIL  " .. name .. (detail and ("  (" .. detail .. ")") or "")) end
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local function gp(id) return params:get(id) end
local function turn(ring, d, count, dt)
  -- send count deltas of d to a ring, dt seconds apart
  for _ = 1, count do advance(dt or 0.2); A.delta(ring, d) end
end
local function goto_page(p)
  -- enc 1 navigation, from any page
  enc(1, -5); enc(1, p - 1)
end
local function reset_loops()
  -- start to 0 first so the end isn't clamped by an old start
  for i = 1, 2 do
    params:set(i .. "loop_start", 0)
    params:set(i .. "loop_end", 10)
    params:set(i .. "loop_start", 5)
  end
end

---------------------------------------------------------------- tests
print("page routing")
goto_page(1)
local v1, p1, v2, p2 = gp("1vol"), gp("1pan"), gp("2vol"), gp("2pan")
turn(1, -100, 1); turn(2, 100, 1); turn(3, -100, 1); turn(4, -100, 1)
check("mix ring1 -> 1vol", gp("1vol") < v1, gp("1vol"))
check("mix ring2 -> 1pan", gp("1pan") > p1, gp("1pan"))
check("mix ring3 -> 2vol", gp("2vol") < v2, gp("2vol"))
check("mix ring4 -> 2pan", gp("2pan") < p2, gp("2pan"))
check("mix doesn't touch speed/feedback", near(gp("1speed"), 1) and near(gp("1feedback"), 0.75))

goto_page(2)
local s1, f1, s2, f2 = gp("1speed"), gp("1feedback"), gp("2speed"), gp("2feedback")
turn(1, 100, 1); turn(2, -100, 1); turn(3, -100, 1); turn(4, 100, 1)
check("play ring1 -> 1speed", gp("1speed") > s1, gp("1speed"))
check("play ring2 -> 1feedback", gp("1feedback") < f1, gp("1feedback"))
check("play ring3 -> 2speed", gp("2speed") < s2, gp("2speed"))
check("play ring4 -> 2feedback", gp("2feedback") > f2, gp("2feedback"))

goto_page(3)
reset_loops()
turn(1, 50, 1); turn(2, 50, 1); turn(3, -50, 1); turn(4, -50, 1)
check("edit ring1 -> 1loop_start", gp("1loop_start") > 5, gp("1loop_start"))
check("edit ring2 -> 1loop_end", gp("1loop_end") > 10, gp("1loop_end"))
check("edit ring3 -> 2loop_start", gp("2loop_start") < 5, gp("2loop_start"))
check("edit ring4 -> 2loop_end", gp("2loop_end") < 10, gp("2loop_end"))

print("loop points: fine by default, no snap back")
reset_loops()
turn(1, 1, 50, 0.2)  -- slow: 0.002 s per delta
check("50 slow deltas = +0.10 s", near(gp("1loop_start"), 5.10, 1e-6), gp("1loop_start"))
turn(1, -1, 50, 0.2)
check("and back again = 5.00 s", near(gp("1loop_start"), 5.00, 1e-6), gp("1loop_start"))
turn(2, 1, 4, 0.2)
check("4 slow deltas (0.008 s) don't move yet", near(gp("1loop_end"), 10, 1e-6), gp("1loop_end"))
turn(2, 1, 1, 0.2)
check("5th delta moves one 0.01 s step", near(gp("1loop_end"), 10.01, 1e-6), gp("1loop_end"))
-- global fine/coarse should not change edit page arc resolution
key(1, 1); enc(1, -1); key(1, 0)  -- set coarse
reset_loops()
turn(1, 1, 50, 0.2)
check("edit page ignores global coarse setting", near(gp("1loop_start"), 5.10, 1e-6), gp("1loop_start"))

print("loop points: acceleration")
reset_loops()
turn(2, 1, 1000, 0.2)  -- one slow revolution
local slow = gp("1loop_end") - 10
reset_loops()
turn(2, 5, 200, 0.002) -- one fast revolution, 2500 deltas/sec
local fast = gp("1loop_end") - 10
check("slow revolution ~2 s", near(slow, 2.0, 0.02), slow)
check("fast revolution moves much further", fast > slow * 10, fast)
check("fast revolution capped near 20x fine (~40 s)", fast <= 40.0 + 0.01, fast)

print("arc key = coarse")
reset_loops()
A.key(1, 1)
turn(1, 1, 50, 0.2)
check("held: 50 deltas = +1.00 s", near(gp("1loop_start"), 6.00, 1e-6), gp("1loop_start"))
A.key(1, 0)
turn(1, 1, 50, 0.2)
check("released: back to fine (+0.10 s)", near(gp("1loop_start"), 6.10, 1e-6), gp("1loop_start"))
check("arc key doesn't change page", (function()
  local before = gp("1loop_end"); A.key(1, 1); A.key(1, 0); turn(2, 1, 5, 0.2)
  return near(gp("1loop_end"), before + 0.01, 1e-6) end)())

print("loop limits")
params:set("1loop_start", 59); params:set("1loop_end", 60)
turn(2, 1, 100, 0.2)
check("loop end stops at 60", near(gp("1loop_end"), 60), gp("1loop_end"))
turn(2, -1, 5, 0.2)
check("no build-up at limit: 5 deltas back = -0.01 s", near(gp("1loop_end"), 59.99, 1e-6), gp("1loop_end"))

print("grid alt slide")
reset_loops()
G.key(1, 8, 1)  -- hold grid alt
turn(1, 1, 500, 0.2)  -- +1.00 s
check("slide moves start", near(gp("1loop_start"), 6.00, 1e-6), gp("1loop_start"))
check("slide keeps length", near(gp("1loop_end") - gp("1loop_start"), 5.00, 1e-6), gp("1loop_end") - gp("1loop_start"))
A.key(1, 1)
turn(1, 1, 5000, 0.2)  -- far past the end of the buffer
A.key(1, 0)
check("slide stops at 60 s", near(gp("1loop_end"), 60, 1e-6), gp("1loop_end"))
check("length kept at 60 s limit", near(gp("1loop_end") - gp("1loop_start"), 5.00, 1e-6), gp("1loop_end") - gp("1loop_start"))
A.key(1, 1)
turn(1, -1, 5000, 0.2)
A.key(1, 0)
turn(1, -1, 3, 0.2)
A.key(1, 0); turn(1, 1, 5, 0.2); A.key(1, 1); turn(1, -1, 5000, 0.2); A.key(1, 0)
check("slide stops at 0 s", near(gp("1loop_start"), 0, 1e-6), gp("1loop_start"))
check("length kept at 0 s limit", near(gp("1loop_end") - gp("1loop_start"), 5.00, 1e-6), gp("1loop_end") - gp("1loop_start"))
turn(1, -1, 4, 0.2)  -- leftover at the 0 s limit
turn(1, 1, 5, 0.2)
check("no build-up at slide limit: 5 deltas = +0.01 s", near(gp("1loop_start"), 0.01, 1e-6), gp("1loop_start"))
local e_before = gp("1loop_end")
turn(2, 1, 5, 0.2)
check("ring 2 under grid alt still moves loop end", near(gp("1loop_end"), e_before + 0.01, 1e-6), gp("1loop_end"))
G.key(1, 8, 0)
reset_loops()
turn(1, 1, 50, 0.2)
check("grid alt released: ring 1 back to loop start only", near(gp("1loop_start"), 5.10, 1e-6) and near(gp("1loop_end"), 10, 1e-6))
reset_loops()
G.key(1, 8, 1); turn(3, -1, 500, 0.2); G.key(1, 8, 0)
check("ring 3 slides loop R", near(gp("2loop_start"), 4.00, 1e-6) and near(gp("2loop_end"), 9.00, 1e-6), gp("2loop_start") .. " " .. gp("2loop_end"))

print("mute blocks volume ring")
goto_page(1)
params:set("1vol", 0.5)
key(2, 1); key(2, 0)  -- mute L
turn(1, 100, 1)
check("muted L: ring 1 doesn't change 1vol", near(gp("1vol"), 0.5), gp("1vol"))
key(2, 1); key(2, 0)  -- unmute L
turn(1, 100, 1)
check("unmuted L: ring 1 changes 1vol", gp("1vol") > 0.5, gp("1vol"))

print("global fine/coarse on mix + play pages")
goto_page(2)
key(1, 1); enc(1, -1); key(1, 0)  -- coarse
params:set("1feedback", 0.5)
turn(2, 100, 1)
local coarse = gp("1feedback") - 0.5
key(1, 1); enc(1, 1); key(1, 0)   -- fine
params:set("1feedback", 0.5)
turn(2, 100, 1)
local fine = gp("1feedback") - 0.5
check("coarse: 100 deltas = +0.10 feedback", near(coarse, 0.10, 1e-6), coarse)
check("fine: 100 deltas = +0.01 feedback", near(fine, 0.01, 1e-6), fine)
A.key(1, 1)
params:set("1feedback", 0.5)
turn(2, 100, 1)
A.key(1, 0)
check("arc key forces coarse while global is fine", near(gp("1feedback") - 0.5, 0.10, 1e-6), gp("1feedback") - 0.5)
key(1, 1); enc(1, -1); key(1, 0)  -- back to coarse

print("quantized speed")
params:set("speed_controls", 2)
params:set("1speed", 1)
local before = gp("1speed")
turn(1, 1, 63, 0.01)
check("63 deltas: no step", near(gp("1speed"), before), gp("1speed"))
turn(1, 1, 1, 0.01)
check("64th delta: one step", not near(gp("1speed"), before), gp("1speed"))
params:set("speed_controls", 1)

print("ring leds")
goto_page(2)
params:set("1speed", 1); params:set("2speed", -1)
params:set("1feedback", 0.5)
arc_redraw()
check("speed 1 forward lights led 9 bright", leds[1][9] == 15, tostring(leds[1][9]))
check("speed -1 reverse lights led 57 bright", leds[3][57] == 15, tostring(leds[3][57]))
check("feedback 0.5 fills to led 32", leds[2][32] == 15 and leds[2][33] == nil, tostring(leds[2][32]))
params:set("1speed", 4); params:set("2speed", -4); arc_redraw()
check("speed +4 / -4 end at led 32 / 34", leds[1][32] == 15 and leds[3][34] == 15)
goto_page(1)
params:set("1pan", -1); params:set("2pan", 1); params:set("1vol", 1); arc_redraw()
check("pan -1 ends at led 34", leds[2][34] == 15, tostring(leds[2][34]))
check("pan +1 ends at led 32", leds[4][32] == 15, tostring(leds[4][32]))
check("vol 1 fills ring", leds[1][64] == 15 and leds[1][1] == 5)
goto_page(3)
params:set("1loop_start", 0); params:set("1loop_end", 30); params:set("1loop_start", 15); arc_redraw()
check("loop start ring highlights start (15 s = led 16)", leds[1][16] == 15, tostring(leds[1][16]))
check("loop end ring highlights end (30 s = led 32)", leds[2][32] == 15, tostring(leds[2][32]))
check("loop region lit between", leds[1][24] ~= nil and leds[1][40] == nil)

print("held lfo (grid lfo on button)")
goto_page(3)
reset_loops()
key(1, 1); enc(1, -1); key(1, 0)  -- coarse
params:set("1lfo_freq", 0.01); params:set("1lfo_depth", 25)
params:set("1offset", 0); params:set("1lfo_shape", 1)
G.key(3, 7, 1)  -- hold lfo 1 on
check("holding turns lfo 1 on", gp("1lfo") == 2)
turn(1, 1, 10, 0.2)
check("ring 1 -> lfo speed in 0.01 steps (10 deltas = +0.05)", near(gp("1lfo_freq"), 0.06, 1e-6), gp("1lfo_freq"))
turn(2, 1, 9, 0.2)
check("ring 2: 9 deltas don't move depth", gp("1lfo_depth") == 25, gp("1lfo_depth"))
turn(2, 1, 1, 0.2)
check("ring 2: 10th delta = depth +1", gp("1lfo_depth") == 26, gp("1lfo_depth"))
turn(2, 1, 2000, 0.2)
check("depth stops at 100", gp("1lfo_depth") == 100, gp("1lfo_depth"))
turn(2, -1, 2000, 0.2)
check("depth stops at 0", gp("1lfo_depth") == 0, gp("1lfo_depth"))
turn(3, 1, 100, 0.2)
check("ring 3 -> offset (+0.35 -> 0.3/0.4 at 0.1 step)", gp("1offset") > 0.25 and gp("1offset") < 0.45, gp("1offset"))
turn(4, 1, 64, 0.2)
check("ring 4: 64 deltas = next shape", gp("1lfo_shape") == 2, gp("1lfo_shape"))
turn(4, 1, 1000, 0.2)
check("shape stops at last (r env)", gp("1lfo_shape") == 5, gp("1lfo_shape"))
turn(4, -1, 1000, 0.2)
check("shape stops at first (sine)", gp("1lfo_shape") == 1, gp("1lfo_shape"))
check("loop points untouched while lfo held", near(gp("1loop_start"), 5) and near(gp("1loop_end"), 10))
-- E1 controls lfo speed while the button is held, so set fine before holding
G.key(3, 7, 0); key(1, 1); enc(1, 1); key(1, 0); G.key(3, 7, 1)  -- fine
params:set("1lfo_freq", 1)
turn(1, 1, 100, 0.2)
check("fine: 100 deltas = +0.05 Hz", near(gp("1lfo_freq"), 1.05, 1e-6), gp("1lfo_freq"))
A.key(1, 1); params:set("1lfo_freq", 1); turn(1, 1, 100, 0.2); A.key(1, 0)
check("arc key forces coarse: 100 deltas = +0.50 Hz", near(gp("1lfo_freq"), 1.50, 1e-6), gp("1lfo_freq"))
G.key(3, 7, 0); key(1, 1); enc(1, -1); key(1, 0); G.key(3, 7, 1)  -- coarse

print("held lfo ring leds")
params:set("1lfo_freq", 10); params:set("1lfo_depth", 50)
params:set("1offset", -4); params:set("1lfo_shape", 3)
arc_redraw()
check("speed 10 fills to led 64", leds[1][64] == 15, tostring(leds[1][64]))
check("depth 50 ends at led 32", leds[2][32] == 15 and leds[2][33] == nil, tostring(leds[2][32]))
check("offset -4 ends at led 34", leds[3][34] == 15, tostring(leds[3][34]))
check("shape 3 segment bright, others dim", leds[4][30] == 15 and leds[4][10] == 2, tostring(leds[4][30]) .. " " .. tostring(leds[4][10]))
params:set("1offset", 3); arc_redraw()
check("offset +3 ends at led 32", leds[3][32] == 15, tostring(leds[3][32]))
check("lfo hold screen redraws", (pcall(redraw)))

G.key(3, 7, 0)  -- release
turn(1, 1, 50, 0.2)
check("release: arc back to edit page (loop start +0.10)", near(gp("1loop_start"), 5.10, 1e-6), gp("1loop_start"))
G.key(5, 7, 1)  -- hold lfo 3
params:set("3lfo_freq", 1)
turn(1, 1, 10, 0.2)
check("holding lfo 3 maps ring 1 to 3lfo_freq", near(gp("3lfo_freq"), 1.05, 1e-6), gp("3lfo_freq"))
G.key(5, 7, 0)

print("cross routing: params + softcut")
check("cross_1_2 defaults to 0", gp("cross_1_2") == 0)
check("cross_2_1 defaults to 0", gp("cross_2_1") == 0)
check("init routes 1>2 at 0", sc_calls.cut_cut["1>2"] == 0, tostring(sc_calls.cut_cut["1>2"]))
check("init routes 2>1 at 0", sc_calls.cut_cut["2>1"] == 0, tostring(sc_calls.cut_cut["2>1"]))
params:set("cross_1_2", 0.5)
check("cross_1_2 0.5 -> level_cut_cut(1, 2, 0.5)", sc_calls.cut_cut["1>2"] == 0.5)
check("2>1 unaffected", sc_calls.cut_cut["2>1"] == 0)
params:set("cross_2_1", 0.3)
check("cross_2_1 0.3 -> level_cut_cut(2, 1, 0.3)", near(sc_calls.cut_cut["2>1"], 0.3))
check("1>2 unaffected", sc_calls.cut_cut["1>2"] == 0.5)
params:set("cross_1_2", 1.7)
check("clamped to 1", gp("cross_1_2") == 1 and sc_calls.cut_cut["1>2"] == 1)
params:set("cross_1_2", 0)
check("0 disconnects (level 0)", sc_calls.cut_cut["1>2"] == 0)
local xp = params.by_id["cross_1_2"]
params:set("cross_1_2", 0.5)
check("menu shows percent (50%)", xp.formatter(xp) == "50%", xp.formatter(xp))
check("menu names 1 > 2 / 2 > 1", xp.name == "1 > 2" and params.by_id["cross_2_1"].name == "2 > 1")
params:set("1feedback", 0.6); params:set("cross_1_2", 0.9)
check("feedback param unchanged by setting cross", near(gp("1feedback"), 0.6))
params:set("cross_1_2", 0.5)
params:set("2rec", 0)
check("rec off on destination sets its rec level 0 (cross input not recorded)", sc_calls.rec_level[2] == 0)
params:set("2rec", 1)
check("rec back on restores rec level 1", sc_calls.rec_level[2] == 1)

print("cross routing: grid")
local expect = {0, 0.25, 0.5, 0.75, 1}
local ok12, ok21 = true, true
for k = 1, 5 do
  G.key(9 + k, 4, 1); G.key(9 + k, 4, 0)
  if not near(gp("cross_1_2"), expect[k]) then ok12 = false end
  G.key(9 + k, 8, 1); G.key(9 + k, 8, 0)
  if not near(gp("cross_2_1"), expect[k]) then ok21 = false end
end
check("row 4 keys 10-14 set L>R to 0/25/50/75/100%", ok12)
check("row 8 keys 10-14 set R>L to 0/25/50/75/100%", ok21)
G.key(12, 4, 1); G.key(12, 4, 0)
check("directions independent", near(gp("cross_1_2"), 0.5) and near(gp("cross_2_1"), 1))
G.key(10, 4, 1); G.key(10, 4, 0)
check("first key disconnects", gp("cross_1_2") == 0 and sc_calls.cut_cut["1>2"] == 0)
params:set("cross_1_2", 0.75); params:set("cross_2_1", 0)
grid_redraw()
check("leds: L>R 75% lights key 13", gleds["13,4"] == 15 and gleds["10,4"] == 4 and gleds["14,4"] == 4)
check("leds: R>L 0% lights key 10", gleds["10,8"] == 15 and gleds["11,8"] == 4)
check("pan row 3 leds still drawn", gleds["12,3"] ~= nil)
check("lfo off buttons on row 8 still drawn", gleds["3,8"] ~= nil)
check("grid alt led still drawn", gleds["1,8"] ~= nil)
params:set("1pan", 0); G.key(14, 3, 1); G.key(14, 3, 0)
check("pan row 3 still sets pan", near(gp("1pan"), 1))

print("cross routing: lfo")
check("lfo target list has 23 entries (2 appended)", params.by_id["1lfo_target"].max == 23)
G.key(4, 7, 1)          -- hold lfo 2 on
G.key(11, 4, 1); G.key(11, 4, 0)
check("hold lfo + row 4 key patches cross_1_2 (target 22)", gp("2lfo_target") == 22, gp("2lfo_target"))
G.key(13, 8, 1); G.key(13, 8, 0)
check("hold lfo + row 8 key patches cross_2_1 (target 23)", gp("2lfo_target") == 23, gp("2lfo_target"))
G.key(12, 7, 1); G.key(12, 7, 0)
check("existing patch (pan R, target 5) still works", gp("2lfo_target") == 5, gp("2lfo_target"))
G.key(4, 7, 0)
G.key(1, 8, 1); G.key(4, 7, 1); G.key(4, 7, 0); G.key(1, 8, 0)
check("grid alt + lfo button unpatches (target none)", gp("2lfo_target") == 1, gp("2lfo_target"))
G.key(4, 8, 1); G.key(4, 8, 0)
check("lfo off button still turns lfo off", gp("2lfo") == 1)
-- drive the existing lfo update with set slopes
for i = 1, 4 do params:set(i .. "lfo", 1) end
params:set("1lfo", 2); params:set("1lfo_target", 22)
local function mod(slope) lfo[1].slope = slope; lfo.process(); return gp("cross_1_2") end
check("lfo slope -1 -> 0", near(mod(-1), 0))
check("lfo slope 0 -> 0.5", near(mod(0), 0.5))
check("lfo slope 1 -> 1", near(mod(1), 1))
check("lfo with offset beyond range clamps (3 -> 1, -4 -> 0)", near(mod(3), 1) and near(mod(-4), 0))
mod(0.2)
check("modulated value reaches softcut (0.6)", near(sc_calls.cut_cut["1>2"], 0.6))
grid_redraw()
check("leds follow modulated value (0.6 -> key 12)", gleds["12,4"] == 15, tostring(gleds["12,4"]))
params:set("1lfo_target", 23)
lfo[1].slope = -0.5; lfo.process()
check("lfo on cross_2_1 (slope -0.5 -> 0.25)", near(gp("cross_2_1"), 0.25))
params:set("1lfo_target", 4)
lfo[1].slope = 0.5; lfo.process()
check("existing target 1pan still modulates", near(gp("1pan"), 0.5))
params:set("1lfo_target", 8)
lfo[1].slope = 0.4; lfo.process()
check("existing target 1feedback still modulates", near(gp("1feedback"), 0.4))
params:set("1lfo", 1); params:set("1lfo_target", 1)
params:set("cross_1_2", 0); params:set("cross_2_1", 0)

print("screen redraw on every page")
for p = 1, 3 do
  goto_page(p)
  for _, held in ipairs({0, 1}) do
    A.key(1, held)
    local ok, err = pcall(redraw)
    check("redraw page " .. p .. " arc key " .. held, ok, err)
  end
end
A.key(1, 0)

print(string.format("\n%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)

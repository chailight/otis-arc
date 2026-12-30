--
--        otis-arc
--      stereo tape     _
--        delay/         | \
--          looper        | |
--                         | |
--    |\                   | |
--   /, ~\              / /
--  X     `-.........-------./ /
--   ~-. ~  ~              |
--      \             /   |
--       \  /_     ___\ /
--       | /\ ~~~~~   \ |
--       | | \           || |
--       | |\ \         || )
--      (_/ (_/       ((_/
--
--
--
-- there are five pages of
-- controls, mix, play, edit,
-- route, and filter.
--
-- navigate with enc 1.
-- ALT is key 1.
--
-- mix ----------
--
-- key2 = mute L
-- key3 = mute R
--
-- enc2 = vol L
-- enc3 = vol R
-- ALT + enc2 = pan L
-- ALT + enc3 = pan R
--
-- play ----------
--
-- key2 = flip L
-- key3 = flip R
-- ALT + key2 = skip L
-- ALT + key3 = skip R
--
-- enc2 = tape speed L
-- enc3 = tape speed R
-- ALT + enc2 = feedback L
-- ALT + enc3 = feedback R
--
-- edit ----------
--
-- key2 = rec on/off L
-- key3 = rec on/off R
-- ALT + key2 = clear buffer L
-- ALT + key3 = clear buffer R
--
-- enc2 = tape length L
-- enc3 = tape length R
-- ALT + enc2 = skip config
-- ALT + enc3 = speed config
--
-- route ----------
--
-- key2 = 1>2 send off
-- key3 = 2>1 send off
--
-- enc2 = send 1>2
-- enc3 = send 2>1
-- ALT + enc2 = erosion 2
-- ALT + enc3 = erosion 1
--
-- filter ----------
--
-- enc2 = rec cutoff 1
-- enc3 = rec cutoff 2
-- ALT + enc2 = rec filter 1
-- ALT + enc3 = rec filter 2
--
-- route is grouped by path:
-- enc2 = 1>2 and erosion 2,
-- enc3 = 2>1 and erosion 1.
-- filter encoders follow the
-- loop number. arc rings on
-- route are by path (rings
-- 1+2 = what 2 records, rings
-- 3+4 = what 1 records); on
-- filter, rings 1+2 = loop 1,
-- rings 3+4 = loop 2.
--
-- arc ----------
--
-- the arc follows the page.
-- mix/play/edit:
-- rings 1+2 = L, rings 3+4 = R
--
-- mix: vol L, pan L,
--      vol R, pan R
-- play: speed L, feedback L,
--       speed R, feedback R
-- edit: start L, end L,
--       start R, end R
--
-- loop points are fine by
-- default, spin fast to
-- move further.
-- hold arc key = coarse
-- grid alt + ring 1/3 on
-- edit = slide loop L/R
--
-- grid rows 4/8, keys 10-14
-- = cross routing L>R / R>L
-- (0, 25, 50, 75, 100%)
--
-- route: 1>2 send, erosion 2,
--        2>1 send, erosion 1
-- filter: cutoff 1, rec filter 1,
--         cutoff 2, rec filter 2
--
-- hold a grid lfo on button:
-- ring1 = lfo speed
-- ring2 = lfo depth
-- ring3 = lfo offset
-- ring4 = lfo shape
--
-- ----------
--
-- otis-arc: otis with arc
-- support, based on otis
-- v2.3 by @justmat
--
-- https://github.com/chailight/otis-arc
-- https://llllllll.co/t/22149


engine.name = "Decimator"

local g = grid.connect()
local g_alt = false

local a = arc.connect()
local a_alt = false
-- arc sensitivity (arc sends ~1024 deltas per revolution)
-- values below are for coarse; fine (alt + enc1 right) is 10x finer,
-- holding the arc key always forces coarse
local ARC_SPEED_SENS = 1 / 20      -- free speed: ~4.0 per revolution
local ARC_SPEED_QUANT_TICKS = 64   -- quantized speed: one step per 64 deltas
local ARC_FEEDBACK_SENS = 1 / 10   -- feedback: ~0 -> 1 per revolution
local ARC_VOL_SENS = 1 / 10        -- volume: ~0 -> 1 per revolution
local ARC_PAN_SENS = 1 / 10        -- pan: ~full width per revolution
-- loop points (seconds per delta). fine by default, with acceleration
local ARC_LOOP_FINE = 0.002        -- ~2 secs per revolution when turned slowly
local ARC_LOOP_COARSE = 0.02       -- ~20 secs per revolution (arc key held)
local ARC_LOOP_ACCEL_MAX = 20      -- fastest spins move up to 20x fine
local ARC_LOOP_ACCEL_LO = 200      -- deltas/sec where acceleration starts
local ARC_LOOP_ACCEL_HI = 2000     -- deltas/sec where it reaches max
local ARC_LOOP_STEP = 0.01         -- loop point resolution (param step)
local arc_speed_accum = {0, 0}
local arc_loop_accum = {0, 0, 0, 0}
local arc_last_time = {0, 0, 0, 0}
local arc_rate = {0, 0, 0, 0}
-- held lfo (grid lfo on button) controls
local ARC_LFO_SPEED_SENS = 1 / 20  -- lfo speed: ~5 Hz per revolution
local ARC_LFO_OFFSET_SENS = 1 / 20 -- lfo offset: ~3.5 per revolution
local ARC_LFO_DEPTH_TICKS = 10     -- lfo depth: one step per 10 deltas (~0-100 per revolution)
local ARC_LFO_SHAPE_TICKS = 64     -- lfo shape: one step per 64 deltas
local arc_lfo_depth_accum = 0
local arc_lfo_shape_accum = 0
-- route and filter pages
local ARC_SEND_SENS = 1 / 20       -- cross routing send: ~50% per revolution (~5% fine)
local ARC_EROSION_SENS = 1 / 20    -- erosion: ~50% per revolution (~5% fine)
local ARC_CUTOFF_SENS = 1 / 10     -- rec cutoff: ~100 Hz -> 12 kHz per revolution (log)
local ARC_FILTER_TYPE_TICKS = 64   -- rec filter type: one step per 64 deltas
local arc_filter_type_accum = {0, 0}
local arc_mapping = nil            -- last arc mapping, to reset counts on change

local sc = include("lib/tlps")
sc.file_path = "/home/we/dust/audio/tape/otis."

local m = midi.connect()

local alt = 0
local page = 2
local page_time = 1
local skip_time_L = 1
local skip_time_R = 1
local muted_L = false
local pre_mute_vol_L = 0
local muted_R = false
local pre_mute_vol_R = 0
local rec1 = true
local rec2 = true
local flipped_L = false
local flipped_R = false
local skipped_L = false
local skipped_R = false
local fine_adjust = false

local pages = {"mix", "play", "edit", "route", "filter"}
local page_x = {12, 34, 56, 78, 102} -- page name positions in the header
local skip_options = {"start", "???", "coco"}
local skip_pos = {nil, nil}
local spds = include("lib/spds")
local speed_index = {4, 4} -- maybe move this to spds.lua?


-- flip, skip, and speed controls
local function skip(n)
  -- reset loop to start, or jump to a random position
  local switch = params:get("skip_controls")
  if switch == 1 then
    softcut.position(n, params:get(n .. "loop_start"))
  elseif switch == 2 then
    local length = params:get(n .. "loop_end")
    softcut.position(n, lfo.scale(math.random(), params:get(n .. "loop_start"), 1.0, 0.25, length))
  elseif switch == 3 then
    if skip_pos[n] == nil then
      skip_pos[n] = positions[n]
    else
      softcut.position(n, skip_pos[n])
    end
    --print(n == 1 and "L" .. " " .. "skip position " .. skip_pos[n] or "R" .. " " .. "skip position " .. skip_pos[n])
  end
  -- for screen drawing
  if n == 1 then skip_time_L = util.time() end
  if n == 2 then skip_time_R = util.time() end
end


local function flip(n)
  -- flip tape direction
  local spd = params:get(n .. "speed")
  spd = -spd
  params:set(n .. "speed", spd)
  if n == 1 then
    flipped_L = not flipped_L
  else
    flipped_R = not flipped_R
  end
end


local function check_flip_set_speed(i, val)
  if i == 1 and flipped_L then
    params:set("1speed", -val)
  elseif i == 2 and flipped_R then
    params:set("2speed", -val)
  else
    params:set(i .. "speed", val)
  end
end


local function speed_control(n, d)
  -- free speed controls
  if params:get("speed_controls") == 1 then
    params:delta(n .. "speed", d)
  -- quantized speed controls
  else
    local speed_set = spds.names[params:get("speed_controls")]

    if d < 0 then
      speed_index[n] = util.clamp(speed_index[n] - 1, 1, #spds[speed_set])
    else
      speed_index[n] = util.clamp(speed_index[n] + 1, 1, #spds[speed_set])
    end
    params:set(n .. "speed", spds[speed_set][speed_index[n]])
  end
end


local function check_for_speed_modulation()
  local l,r,lfo = false,false, {0, 0}
  for i = 1, 4 do
    if params:get(i .. "lfo_target") == 10 then
      l = true
      lfo[1] = i
    elseif params:get(i .. "lfo_target") == 11 then
      r = true
      lfo[2] = i
    end
  end
  return l,r,lfo
end


-- for lib/hnds
lfo = include("lib/hnds")

local lfo_types = {"sine", "square", "s+h", "l env follower", "r env follower"}
local show_lfo_info = {false, false, false, false}
local lfo_index = nil


local lfo_targets = {
  "none",
  "sample_rate",
  "bit_depth",
  "1pan",
  "2pan",
  "1vol",
  "2vol",
  "1feedback",
  "2feedback",
  "1speed",
  "2speed",
  "rec L",
  "rec R",
  "flip L",
  "flip R",
  "skip L",
  "skip R",
  "saturation",
  "crossover",
  "tone",
  "hiss",
  -- appended so existing target indices (and saved psets) don't change
  "cross_1_2",
  "cross_2_1",
  "1erosion",
  "2erosion",
  "1erosion_cutoff",
  "2erosion_cutoff",
}


function lfo.process()
  for i = 1, 4 do
    local target = params:get(i .. "lfo_target")

    if params:get(i .. "lfo") == 2 then
      -- sample rate
      if target == 2 then
        params:set(lfo_targets[target], lfo.scale(lfo[i].slope, -1, 1, 0.0, 48000.0))
      -- bit depth
      elseif target == 3 then
        params:set(lfo_targets[target], lfo.scale(lfo[i].slope, -1, 1, 4.0, 32.0))
      -- left/right panning, volume, feedback
      elseif target > 3 and target <= 9 then
        params:set(lfo_targets[target], util.clamp(lfo[i].slope, -1, 1))
      -- speed
      elseif target == 10 then
        -- free speed/no speed control
        if params:get("speed_controls") == 1 then
          check_flip_set_speed(1, lfo[i].slope)
        -- quantized speed
        elseif params:get("speed_controls") > 1 then
          local speed_set = spds.names[params:get("speed_controls")]
          speed_index[1] = util.round(util.linlin(-1.0,1.0,1,#spds[speed_set], lfo[i].slope))
          check_flip_set_speed(1, spds[speed_set][speed_index[1]])
        end
      elseif target == 11 then
        -- free speed/no speed control
        if params:get("speed_controls") == 1 then
          check_flip_set_speed(2, lfo[i].slope)
        -- quantized speed
        elseif params:get("speed_controls") > 1 then
          local speed_set = spds.names[params:get("speed_controls")]
          speed_index[2] = util.round(util.linlin(-1.0,1.0,1,#spds[speed_set], lfo[i].slope))
          check_flip_set_speed(2, spds[speed_set][speed_index[2]])
        end
      -- record L on/off
      elseif target == 12 then
        if lfo[i].trig and lfo[i].slope > 0 then
          rec1 = not rec1
          params:set("1rec", rec1 == true and 1 or 0)
        end
      -- record R on/off
      elseif target == 13 then
        if lfo[i].trig and lfo[i].slope > 0 then
          rec2 = not rec2
          params:set("2rec", rec2 == true and 1 or 0)
        end
      -- flip L
      elseif target == 14 then
        if lfo[i].trig then
          flip(1)
        end
      -- flip R
      elseif target == 15 then
        if lfo[i].trig then
          flip(2)
        end
      -- skip L
      elseif target == 16 then
        if lfo[i].trig and lfo[i].slope > 0 then
          skipped_L = not skipped_L
          skip(1)
        end
      -- skip R
      elseif target == 17 then
        if lfo[i].trig and lfo[i].slope > 0 then
          skipped_R = not skipped_R
          skip(2)
        end
      elseif target == 18 then --saturation
        params:set(lfo_targets[target], lfo.scale(lfo[i].slope, -1, 1, 0.0, 400.0))
      elseif target == 19 then --crossover
        params:set(lfo_targets[target], lfo.scale(lfo[i].slope, -1, 1, 50, 10000.0))
      elseif target == 20 then --tone
        params:set(lfo_targets[target], lfo.scale(lfo[i].slope, -1, 1, 0.01, 1))
      elseif target == 21 then --noise
        params:set(lfo_targets[target], lfo.scale(lfo[i].slope, -1, 1, 0, 5))
      elseif target >= 22 and target <= 25 then -- cross routing 1>2, 2>1, erosion 1, 2
        params:set(lfo_targets[target], util.clamp(lfo.scale(lfo[i].slope, -1, 1, 0.0, 1.0), 0, 1))
      elseif target == 26 or target == 27 then -- record cutoff 1, 2 (exponential, via the controlspec)
        params:set_raw(lfo_targets[target], util.clamp(lfo.scale(lfo[i].slope, -1, 1, 0.0, 1.0), 0, 1))
      end
    end
  end
end


-- for softcut phase/position polls
positions = { -1, -1}

local function update_positions(i, pos)
  positions[i] = pos
end

-- norns controls --
-- encoders --
local function mix_enc(n, d)
  if alt == 1 then
      if n == 2 then
        params:delta("1pan", d)
      elseif n == 3 then
        params:delta("2pan", d)
      end
  else
    if n == 2 then
      if not muted_L then
        params:delta("1vol", d)
      end
    elseif n == 3 then
      if not muted_R then
        params:delta("2vol", d)
      end
    end
  end
end


local function play_enc(n, d)
  if alt == 1 then
    if n == 2 then
      params:delta("1feedback", d)
    elseif n == 3 then
      params:delta("2feedback", d)
    end
  else
    local l,r,lfo = check_for_speed_modulation()
    if n == 2 then
      if l then
        params:delta(lfo[1] .. "offset", d)
      else
        speed_control(n - 1, d)
      end
    elseif n == 3 then
      if r then
        params:delta(lfo[2] .. "offset", d)
      else
        speed_control(n - 1, d)
      end
    end
  end
end


local function edit_enc(n, d)
  if alt == 1 then
    if n == 2 then
      params:delta("1loop_end", d)
    elseif n == 3 then
      params:delta("2loop_end", d)
    end
  else
    if n == 2 then
      params:delta("1loop_start", d)
    elseif n == 3 then
      params:delta("2loop_start", d)
    end
  end
end


-- lfo target index for each send (see lfo_targets)
local send_lfo_target = {cross_1_2 = 22, cross_2_1 = 23}

local function set_send(id, v)
  -- set a send level. any running lfo on the send keeps going, re-centred on
  -- the new level: the lfo maps slope -1..1 to 0..1, so offset 2v - 1 puts
  -- the middle of its swing at v.
  for i = 1, 4 do
    if params:get(i .. "lfo") == 2 and params:get(i .. "lfo_target") == send_lfo_target[id] then
      params:set(i .. "offset", 2 * v - 1)
    end
  end
  params:set(id, v)
end

local function nudge_send(id, d)
  -- change a send by d (params:delta units: 1 = 1%). if an lfo is modulating
  -- the send, move the centre of its swing instead (as the grid keys do),
  -- so the change isn't overwritten by the next lfo update
  local running = {}
  for i = 1, 4 do
    if params:get(i .. "lfo") == 2 and params:get(i .. "lfo_target") == send_lfo_target[id] then
      table.insert(running, i)
    end
  end
  if #running == 0 then
    params:delta(id, d)
    return
  end
  local centre = util.clamp((params:get(running[1] .. "offset") + 1) / 2 + d * 0.01, 0, 1)
  for _, i in ipairs(running) do
    params:set(i .. "offset", 2 * centre - 1)
  end
end

-- route page encoders are grouped by path:
-- enc 2 = the 1 > 2 path (send 1 > 2, then erosion of loop 2)
-- enc 3 = the 2 > 1 path (send 2 > 1, then erosion of loop 1)
-- filter page encoders follow the screen: enc 2 = loop 1, enc 3 = loop 2
local function route_enc(n, d)
  if alt == 1 then
    if n == 2 then
      params:delta("2erosion", d)
    elseif n == 3 then
      params:delta("1erosion", d)
    end
  else
    if n == 2 then
      nudge_send("cross_1_2", d)
    elseif n == 3 then
      nudge_send("cross_2_1", d)
    end
  end
end


local function filter_enc(n, d)
  if alt == 1 then
    -- filter type: one step per click
    if n == 2 then
      params:delta("1erosion_type", d > 0 and 1 or -1)
    elseif n == 3 then
      params:delta("2erosion_type", d > 0 and 1 or -1)
    end
  else
    local fd = fine_adjust == true and d * 0.1 or d
    if n == 2 then
      params:delta("1erosion_cutoff", fd)
    elseif n == 3 then
      params:delta("2erosion_cutoff", fd)
    end
  end
end


local function route_key(n, z)
  -- key 2 / key 3 set a send to 0 (e.g. to stop runaway feedback).
  -- an lfo on the send keeps running, re-centred on 0.
  if n == 2 and z == 1 then
    set_send("cross_1_2", 0)
  elseif n == 3 and z == 1 then
    set_send("cross_2_1", 0)
  end
end


function enc(n, d)
  -- holding the lfo on/patch grid button will hijack the encoders
  -- if an lfo on/patch button is held store the lfo index in id
  -- otherwise id will be nil
  local id = nil
  for i = 1, 4 do
    if show_lfo_info[i] then
      id = i
    end
  end
  -- enc 1 navigation
  if n == 1 and not id then
    if alt == 1 then
      fine_adjust = d > 0 and true or false
    else
      page = util.clamp(page + d, 1, #pages)
      page_time = util.time()
    end
  end

  if id then
    if n == 1 then
      params:delta(id .. "lfo_freq", d / 10)
    elseif n == 2 then
      params:delta(id .. "lfo_depth", d)
    elseif n == 3 then
      params:delta(id .. "offset", d)
    end
  elseif g_alt then
    -- hold grid alt to use enc 2 and 3 to slide your loops around
    if n == 2 then
      params:delta("1loop_start", d / 12)
      params:delta("1loop_end", d / 12)
    elseif n == 3 then
      params:delta("2loop_start", d / 12)
      params:delta("2loop_end", d / 12)
    end
  elseif page == 1 then
    mix_enc(n, fine_adjust == true and d * 0.01 or d)
  elseif page == 2 then
    play_enc(n, fine_adjust == true and d * 0.01 or d)
  elseif page == 3 then
    edit_enc(n, fine_adjust == true and d * 0.01 or d)
  elseif page == 4 then
    route_enc(n, fine_adjust == true and d * 0.01 or d)
  elseif page == 5 then
    filter_enc(n, d)
  end
end

-- keys --
local function mix_key(n, z)
  if n == 2 and z == 1 then
    if not muted_L then
      pre_mute_vol_L = params:get("1vol")
      softcut.level(1, 0)
      muted_L = true
    else
      softcut.level(1, pre_mute_vol_L)
      muted_L = false
    end
  elseif n == 3 and z == 1 then
    if not muted_R then
      pre_mute_vol_R = params:get("2vol")
      softcut.level(2, 0)
      muted_R = true
    else
      softcut.level(2, pre_mute_vol_R)
      muted_R = false
    end
  end
end


local function play_key(n, z)
  if alt == 1 then
    if n == 2 and z == 1 then
      skip(1)
    elseif n == 3 and z ==1 then
      skip(2)
    end
  else
    if n == 2 and z == 1 then
      flip(1)
    elseif n == 3 and z == 1 then
      flip(2)
    end
  end
end


local function edit_key(n, z)
  if alt == 1 then
    if n == 2 and z == 1 then
      softcut.buffer_clear_channel(1)
    elseif n == 3 and z == 1 then
      softcut.buffer_clear_channel(2)
    end
  else
    if n == 2 and z == 1 then
      rec1 = not rec1
      params:set("1rec", rec1 == true and 1 or 0)
    elseif n == 3 and z == 1 then
      rec2 = not rec2
      params:set("2rec", rec2 == true and 1 or 0)
    end
  end
end


function key(n, z)
  -- norns key 1 serves as an alt button
  if n == 1 then alt = z end
  -- holding the lfo on/patch grid button will hijack the norns keys
  -- if an lfo on/patch button is held store the lfo index in id
  -- otherwise id will be nil
  local id = nil
  for i = 1, 4 do
    if show_lfo_info[i] then
      id = i
    end
  end
  
  if id then
    if n == 2 and z == 1 then
      params:set(lfo_index .. "lfo_shape", params:get(lfo_index .. "lfo_shape") - 1)
    elseif n == 3 and z == 1 then
      params:set(lfo_index .. "lfo_shape", params:get(lfo_index .. "lfo_shape") + 1)
    end
  -- mix
  elseif page == 1 then
    mix_key(n, z)
  -- play
  elseif page == 2 then
    play_key(n, z)
  elseif page == 3 then
  -- edit
    edit_key(n, z)
  elseif page == 4 then
  -- route
    route_key(n, z)
  end
end

-- midi controls --
local function midi_control(data)
  local msg = midi.to_msg(data)
  if msg.type == "note_on" then
    if msg.note == 1 then
      softcut.buffer_clear_channel(1)
    elseif msg.note == 2 then
      softcut.buffer_clear_channel(2)
    elseif msg.note == 36 then
      edit_key(2, 1) -- rec L
    elseif msg.note == 37 then
      edit_key(3, 1) -- rec R
    elseif msg.note == 48 then
      play_key(2, 1) -- flip L
    elseif msg.note == 49 then
      play_key(3, 1) -- flip R
    elseif msg.note == 50 then
      skip(1)
      skip_time_L = util.time()
    elseif msg.note == 51 then
      skip(2)
      skip_time_R = util.time()
    end
  elseif msg.type == "note_off" then
  elseif msg.type == "cc" then
    if msg.cc == 112 then
      params:set("1feedback", util.linlin(0, 127, 0.00, 1.00, msg.val))
      params:set("2feedback", util.linlin(0, 127, 0.00, 1.00, msg.val))

    end
  end
end


function init()

  -- set the midi event function
  m.event = midi_control
  -- engine parameters
  params:add_separator("engine")
  -- sample rate
  params:add_control("sample_rate", "sample rate", controlspec.new(0, 48000, "lin", 10, 48000, ''))
  params:set_action("sample_rate", function(x) engine.srate(x) end)
  -- bit depth
  params:add_control("bit_depth", "bit depth", controlspec.new(4, 31, "lin", 0, 31, ''))
  params:set_action("bit_depth", function(x) engine.sdepth(x) end)
  -- tape sat
  params:add_control("saturation", "saturation", controlspec.new(0.1, 400, "exp", 1, 5, ''))
  params:set_action("saturation", function(x) engine.distAmount(x) end)
  -- crossover filter
  params:add_control("crossover", "crossover", controlspec.new(50, 10000, "exp", 10, 2000, ''))
  params:set_action("crossover", function(x) engine.crossover(x) end)
  -- bias
  params:add_control("tone", "tone", controlspec.new(0.001, 1, "lin", 0.001, 0.004, ''))
  params:set_action("tone", function(x) engine.highbias(x) end)
  -- tape hiss
  params:add_control("hiss", "hiss", controlspec.new(0, 10, "lin", 0.01, 0.001, ''))
  params:set_action("hiss", function(x) engine.hissAmount(x) end)

  params:add_separator("config")

  params:add_option("skip_controls", "skip controls", skip_options, 1)
  params:add_option("speed_controls", "speed controls", spds.names, 1)

  params:add{
    type = "option", id = "audio_routing", name = "audio routing", 
    options = {"in+cut->eng", "in->eng", "cut->eng"},
    -- min = 1, max = 3, 
    default = 1,
    action = function(value) 
      rerouting_audio = true
      clock.run(route_audio)
    end
    }

  -- setup softcut and start the phase polls
  sc.init()
  for i = 1, 2 do
    softcut.phase_quant(i, .005)
    softcut.event_phase(update_positions)
    softcut.poll_start_phase()
  end

  -- for lib/hnds
  for i = 1, 4 do
    lfo[i].lfo_targets = lfo_targets
  end
  lfo.init()

  params:bang()
  softcut.buffer_clear()
  -- timers for screen and grid redraws
  local screen_metro = metro.init()
  screen_metro.time = 1/30
  screen_metro.event = function() redraw() end
  screen_metro:start()

  local grid_metro = metro.init()
  grid_metro.time = 1/15
  grid_metro.event = function() grid_redraw() end
  grid_metro:start()

  local arc_metro = metro.init()
  arc_metro.time = 1/30
  arc_metro.event = function() arc_redraw() end
  arc_metro:start()

 audio.level_eng_cut(0)
end

-- screen drawing
local function draw_left()
  -- tape direction indicator
  screen.line_rel(0, -7)
  screen.line_rel(-3, 3)
  screen.line_rel(3, 3)
  screen.fill()
end


local function draw_right()
  -- tape direction indicator
  screen.line_rel(0, -7)
  screen.line_rel(3, 3)
  screen.line_rel(-3, 3)
  screen.fill()
end


local function draw_skip()
  -- skip indicator
  screen.line_rel(0, -5)
  screen.line_rel(-11, 0)
  screen.line_rel(0, 5)
  screen.line_rel(5, 0)
  screen.line_rel(-2, -2)
  screen.line_rel(0, 4)
  screen.line_rel(2, -2)
  screen.stroke()
end


local function draw_skip_rand()
  screen.text("???")
end


local function draw_skip_coco()
  screen.text("coco")
end


local function draw_page_mix()
  -- screen drawing for the mix page
  screen.level(alt == 1 and 3 or 15)
  screen.move(64, 15)
  screen.text_center("volume L : " .. string.format("%.2f", params:get("1vol")))
  screen.move(64, 23)
  screen.text_center("volume R : " .. string.format("%.2f", params:get("2vol")))
  screen.level(alt == 1 and 15 or 3)
  screen.move(64, 31)
  screen.text_center("pan L : " .. string.format("%.2f", params:get("1pan")))
  screen.move(64, 39)
  screen.text_center("pan R : " .. string.format("%.2f", params:get("2pan")))

  screen.level(muted_L == false and 3 or 15)
  screen.move(5, 52)
  screen.text("mute L")
  screen.level(muted_R == false and 3 or 15)
  screen.move(122, 52)
  screen.text_right("mute R")
end


local function draw_page_play()
  -- screen drawing for the play page
  local l,r,lfo = check_for_speed_modulation()
  screen.level(alt == 1 and 3 or 15)
  screen.move(64, 15)
  if l then
    screen.text_center("spd:" .. string.format("%.2f", math.abs(params:get("1speed"))) .. " " .. "offset:" .. string.format("%.2f", params:get(lfo[1] .. "offset")))
  else
   screen.text_center("speed L : " .. string.format("%.2f", math.abs(params:get("1speed"))))
  end
  screen.move(64, 23)
  if r then
    screen.text_center("spd:" .. string.format("%.2f", math.abs(params:get("2speed"))) .. " " .. "offset:" .. string.format("%.2f", params:get(lfo[2] .. "offset")))
  else
    screen.text_center("speed R : " .. string.format("%.2f", math.abs(params:get("2speed"))))
  end
  screen.level(alt == 1 and 15 or 3)
  screen.move(64, 31)
  screen.text_center("feedback L : " .. string.format("%.2f", params:get("1feedback")))
  screen.move(64, 39)
  screen.text_center("feedback R : " .. string.format("%.2f", params:get("2feedback")))

  screen.move(22, 16)
  screen.level(params:get("1speed") < 0 and 15 or 0)
  draw_left()
  screen.move(22, 24)
  screen.level(params:get("2speed") < 0 and 15 or 0)
  draw_left()
  screen.move(108, 16)
  screen.level(params:get("1speed") > 0 and 15 or 0)
  draw_right()
  screen.move(108, 24)
  screen.level(params:get("2speed") > 0 and 15 or 0)
  draw_right()

  screen.level(alt == 1 and 3 or 15)
  screen.move(5, 52)
  screen.text("flip")
  screen.move(122, 52)
  screen.text_right("flip")
  screen.level(alt == 1 and 15 or 3)
  screen.move(5, 60)
  screen.text("skip")
  screen.move(122, 60)
  screen.text_right("skip")

  if util.time() - skip_time_L < .15 then
    local switch = params:get("skip_controls")
    if switch == 1 then
      screen.move(18, 40)
      draw_skip()
    elseif switch == 2 then
      screen.move(7, 40)
      draw_skip_rand()
    elseif switch == 3 then
      screen.move(6, 40)
      draw_skip_coco()
    end
  end

  if util.time() - skip_time_R < .15 then
    local switch = params:get("skip_controls")
    if switch == 1 then
      screen.move(120, 40)
      draw_skip()
    elseif switch == 2 then
      screen.move(109, 40)
      draw_skip_rand()
    elseif switch == 3 then
      screen.move(108, 40)
      draw_skip_coco()
    end
  end
end


local function draw_page_edit()
  -- screen drawing for edit page
  screen.level(alt == 1 and 3 or 15)
  screen.move(64, 15)
  screen.text_center("loop start L : " .. string.format("%.2f", params:get("1loop_start")))
  screen.move(64, 23)
  screen.text_center("loop start R : " .. string.format("%.2f", params:get("2loop_start")))
  screen.level(alt == 1 and 15 or 3)
  screen.move(64, 31)
  screen.text_center("loop end L : " .. string.format("%.2f", params:get("1loop_end")))
  screen.move(64, 39)
  screen.text_center("loop end R : " .. string.format("%.2f", params:get("2loop_end")))

  screen.level(alt == 1 and 3 or 15)
  screen.move(5, 52)
  screen.text(params:get("1rec") == 1 and "rec : on" or "rec : off")
  screen.move(122, 52)
  screen.text_right(params:get("2rec") == 1 and "rec : on" or "rec : off")
  screen.level(alt == 1 and 15 or 3)
  screen.move(5, 60)
  screen.text("clear")
  screen.move(122, 60)
  screen.text_right("clear")
end


local function pct(v)
  v = v * 100
  return v < 10 and string.format("%.1f%%", v) or string.format("%d%%", util.round(v))
end


local function draw_page_route()
  -- screen drawing for the route page (cross routing + erosion)
  -- each send is shown with the erosion of the loop it records into
  -- bright lines: enc 2 / enc 3, dim lines: ALT + enc 2 / enc 3
  screen.level(alt == 1 and 3 or 15)
  screen.move(64, 15)
  screen.text_center("1 > 2 : " .. pct(params:get("cross_1_2")))
  screen.level(alt == 1 and 15 or 3)
  screen.move(64, 23)
  screen.text_center("erosion 2 : " .. pct(params:get("2erosion")))
  screen.level(alt == 1 and 3 or 15)
  screen.move(64, 31)
  screen.text_center("2 > 1 : " .. pct(params:get("cross_2_1")))
  screen.level(alt == 1 and 15 or 3)
  screen.move(64, 39)
  screen.text_center("erosion 1 : " .. pct(params:get("1erosion")))

  -- key 2 / key 3 set a send to 0 (e.g. to stop runaway feedback),
  -- lit while that send is above 0
  screen.level(params:get("cross_1_2") > 0 and 15 or 3)
  screen.move(5, 52)
  screen.text("kill 1>2")
  screen.level(params:get("cross_2_1") > 0 and 15 or 3)
  screen.move(122, 52)
  screen.text_right("kill 2>1")
end


local function draw_page_filter()
  -- screen drawing for the filter page (record filters)
  -- bright lines: enc 3 / enc 2, dim lines: ALT + enc 3 / enc 2
  local types = {"lp", "hp", "bp"}
  screen.level(alt == 1 and 3 or 15)
  screen.move(64, 15)
  screen.text_center("cutoff 1 : " .. util.round(params:get("1erosion_cutoff")) .. " hz")
  screen.move(64, 23)
  screen.text_center("cutoff 2 : " .. util.round(params:get("2erosion_cutoff")) .. " hz")
  screen.level(alt == 1 and 15 or 3)
  screen.move(64, 31)
  screen.text_center("filter 1 : " .. types[params:get("1erosion_type")])
  screen.move(64, 39)
  screen.text_center("filter 2 : " .. types[params:get("2erosion_type")])

  -- erosion amounts, for reference (set on the route page)
  screen.level(3)
  screen.move(64, 52)
  screen.text_center("erosion 1 : " .. pct(params:get("1erosion")) .. "  -- 2 : " .. pct(params:get("2erosion")))
end


local function draw_lfo_info()
  screen.clear()
  screen.move(64, 5)
  screen.level(3)
  screen.text_center("lfo " .. lfo_index)
  screen.level(15)

  screen.move(5, 23)
  screen.text("target: " .. lfo_targets[params:get(lfo_index .. "lfo_target")])
  screen.move(75, 23)
  screen.text("shape: " .. lfo_types[params:get(lfo_index .. "lfo_shape")])
  screen.move(5, 33)
  screen.text("1. speed: " .. string.format("%.2f", params:get(lfo_index .. "lfo_freq")))
  screen.move(75, 33)
  screen.text("2. depth: " .. params:get(lfo_index .. "lfo_depth"))
  screen.move(5, 43)
  screen.text("3. offset: " .. string.format("%.2f", params:get(lfo_index .. "offset")))
end


function redraw()
  screen.clear()
  screen.aa(0)
  screen.font_face(25)
  screen.font_size(6)
  screen.move(page_x[page], 5)
  -- current page indication
  if util.time() - page_time < .6 then
    screen.level(15)
    screen.text(pages[page])
  else
    screen.level(1)
    screen.text(pages[page])
  end
  -- indicate fine/coarse adjustments
  screen.move(5, 5)
  -- holding the arc key forces coarse on the arc, so show it
  screen.level((alt == 1 or a_alt) and 15 or 1)
  screen.text_right((fine_adjust == true and not a_alt) and " f" or " c")
  
  -- holding the lfo on/patch grid button will hijack the screen
  -- if an lfo on/patch button is held store the lfo index in id
  -- otherwise id will be nil
  local show = nil
  for i= 1, 4 do
    if show_lfo_info[i] then
      show = i
    end
  end

  if show then
    draw_lfo_info()
  elseif page == 1 then
    draw_page_mix()
  elseif page == 2 then
    draw_page_play()
  elseif page == 3 then
    draw_page_edit()
  elseif page == 4 then
    draw_page_route()
  elseif page == 5 then
    draw_page_filter()
  end
  screen.update()
end

-- grid stuff

function g.key(x, y, z)
  -- grid alt key
  if x == 1 and y == 8 then
    g_alt = z == 1 and true or false
  end

  -- grid lfo patching
  for i = 1, 4 do
    if show_lfo_info[i] then
      if x >= 1 and x <= 2 and y == 1 then
        params:set(i .. "lfo_target", 12)
      elseif x >= 1 and x <= 2 and y == 5 then
        params:set(i .. "lfo_target", 13)
      elseif x == 4 and y == 1 then
        params:set(i .. "lfo_target", 14)
      elseif x == 4 and y == 5 then
        params:set(i .. "lfo_target", 15)
      elseif x == 1 and y == 2 or x == 8 and y == 2 then
        params:set(i .. "lfo_target", 10)
      elseif x == 1 and y == 6 or x == 8 and y == 6 then
        params:set(i .. "lfo_target", 11)
      elseif x == 5 and y == 1 then
        params:set(i .. "lfo_target", 16)
      elseif x == 5 and y == 5 then
        params:set(i .. "lfo_target", 17)
      elseif x >= 10 and x <= 14 and y == 3 then
        params:set(i .. "lfo_target", 4)
      elseif x >= 10 and x <= 14 and y == 7 then
        params:set(i .. "lfo_target", 5)
      elseif x >= 10 and x <= 14 and y == 4 then
        params:set(i .. "lfo_target", 22)
      elseif x >= 10 and x <= 14 and y == 8 then
        params:set(i .. "lfo_target", 23)
      end
    end
  end

  if z == 1 then
    -- record L/R on/off toggles
    if x == 1 and y == 1 then
      rec1 = true
      params:set("1rec", rec1 == true and 1 or 0)
    elseif x == 2 and y == 1 then
      rec1 = false
      params:set("1rec", rec1 == true and 1 or 0)
    elseif x == 1 and y == 5 then
      rec2 = true
      params:set("2rec", rec2 == true and 1 or 0)
    elseif x == 2 and y == 5 then
      rec2 = false
      params:set("2rec", rec2 == true and 1 or 0)
    end
    -- flip/skip L/R
    if x == 4 and y == 1 then
      flip(1)
    elseif x == 4 and y == 5 then
      flip(2)
    end
  
    if x == 5 and y == 1 and z == 1 then
      skip(1)
      skip_time_L = util.time()
    elseif x == 5 and y == 5 and z == 1 then
      skip(2)
      skip_time_R = util.time()
    end
    -- speed controls
    -- holding grid alt and pressing a speed button will return speed to 1
    -- otherwise increase or decrease speed, respecting the speed mode settings
    if x == 1 and y == 2 then
      if g_alt then
        params:set("1speed", 1)
      --elseif math.abs(params:get("1speed")) > 0.25 then
      elseif params:get("speed_controls") == 1 then
        params:delta("1speed", -3 / 7.5)
      else
        speed_control(1, -1)
      end
    end
    
    if x > 1 and x < 8 and y == 2 then
      if g_alt then
      else
        if params:get("speed_controls") > 1 then
          local n = x - 1
          params:set("1speed", spds[spds.names[params:get("speed_controls")]][n])
          speed_index[1] = n
        end
      end
    end
    
    if x == 8 and y == 2 then
      if g_alt then
        params:set("1speed", 1)
      elseif params:get("speed_controls") == 1 then
        params:delta("1speed", 3 / 7.5)
      else
        speed_control(1, 1)
      end
    end

    if x == 1 and y == 6 then
      if g_alt then
        params:set("2speed", 1)
      elseif params:get("speed_controls") == 1 then
        params:delta("2speed", -3 / 7.5)
      else
        speed_control(2, -1)
      end
    end

    if x > 1 and x < 8 and y == 6 then
      if g_alt then
      else
        if params:get("speed_controls") > 1 then
          local n = x - 1
          params:set("2speed", spds[spds.names[params:get("speed_controls")]][n])
          speed_index[2] = n
        end
      end
    end

    if x == 8 and y == 6 then
      if g_alt then
        params:set("2speed", 1)
      elseif params:get("speed_controls") == 1 then
        params:delta("2speed", 3 / 7.5)
      else
        speed_control(2, 1)
      end
    end

    -- holding grid alt will surface the L/R buffer clear buttons
    if x == 8 and y == 1 then
      if g_alt then
        softcut.buffer_clear_channel(1)
      end
    end
      
    if x == 8 and y == 5 then
      if g_alt then
        softcut.buffer_clear_channel(2)
      end
    end
    -- jump to rough position
    if x >= 9 and x <= 16 and y == 1 then
      local s, e = params:get("1loop_start"), params:get("1loop_end") 
      local p = util.linlin(9, 16, s, e, x)
      softcut.position(1, p)
    elseif x >= 9 and x <= 16 and y == 5 then
      local s, e = params:get("2loop_start"), params:get("2loop_end") 
      local p = util.linlin(9, 16, s, e, x)
      softcut.position(2, p)
    end
    -- set pan position
    if x > 9 and x <= 14 then
      local pan = util.linlin(10, 14, -1, 1, x)
      if y == 3  then 
        params:set("1pan", pan)
      elseif y == 7 then
        params:set("2pan", pan)
      end
    end
    -- set cross routing send level (0, 25, 50, 75, 100%)
    -- row 4 = L > R, row 8 = R > L
    if x >= 10 and x <= 14 then
      local level = (x - 10) / 4
      -- an lfo on the send keeps running, re-centred on the new level
      if y == 4 then
        set_send("cross_1_2", level)
      elseif y == 8 then
        set_send("cross_2_1", level)
      end
    end
    -- double/half loop length
    if x == 10 and y == 2 or x == 14 and y == 2 then
      local s, e = params:get("1loop_start"), params:get("1loop_end") 
      local l = e - s
      local nl = x == 10 and l / 2 or l * 2
      params:set("1loop_end", s + nl)
    elseif x == 10 and y == 6  or x == 14 and y == 6 then
      local s, e = params:get("2loop_start"), params:get("2loop_end") 
      local l = e - s
      local nl = x == 10 and l / 2 or l * 2
      params:set("2loop_end", s + nl)
    end
  end
  -- lfo on/off
  -- hold grid alt and press either a lfo on/patch or lfo off button
  -- to clear the lfo target
  if x >= 3 and x <= 6 and y == 7 then
    lfo_index = x - 2
    --current_lfo = lfo_index
    if g_alt then
      params:set(lfo_index .. "lfo_target", 1)
    else
      params:set(lfo_index .. "lfo", 2)
      show_lfo_info[lfo_index] = z == 1 and true or false
    end
  end

  if x >= 3 and x <= 6 and y == 8 and z == 1 then
    lfo_index = x - 2
    if g_alt then
      params:set(lfo_index .. "lfo", 0)
      params:set(lfo_index .. "lfo_target", 1)
    else
      params:set(lfo_index .. "lfo", 0)
    end
  end
end


function grid_redraw()

  g:all(0)

  if rec1 then
    g:led(1, 1, 15)
    g:led(2, 1, 4)
  else
    g:led(1, 1, 4)
    g:led(2, 1, 15)
  end

  g:led(4, 1, 15)
  g:led(5, 1, 15)

  g:led(1, 2, 15)
  g:led(8, 2, 15)
  
  if params:get("speed_controls") > 1 then
    for i = 1, 6 do
      g:led(i + 1, 2, 4)
    end
    g:led(speed_index[1] + 1, 2, 15)
  end
  

  if rec2 then
    g:led(1, 5, 15)
    g:led(2, 5, 4)
  else
    g:led(1, 5, 4)
    g:led(2, 5, 15)
  end

  g:led(4, 5, 15)
  g:led(5, 5, 15)

  g:led(1, 6, 15)
  g:led(8, 6, 15)

  if params:get("speed_controls") > 1 then
    for i = 1, 6 do
      g:led(i + 1, 6, 4)
    end
    g:led(speed_index[2] + 1, 6, 15)
  end

  g:led(1, 8, g_alt == true and 15 or 4)
  if g_alt then
    g:led(8, 1, 15)
    g:led(8, 5, 15)
  end
  -- lfo on/off/slope-feedback
  for i = 1, 4 do
    g:led(i + 2, 7, params:get(i .. "lfo") == 2 and math.floor(util.linlin( -1, 1, 0, 15, lfo[i].slope)) or 4)
    g:led(i + 2, 8, params:get(i .. "lfo") == 2 and 4 or 15)
  end
  -- rough buffer position
  for i = 1, 2 do
    local loop_in, loop_out = params:get(i .. "loop_start"), params:get(i .. "loop_end")
    for j = 9, 16 do
      g:led(j, i == 1 and 1 or 5, 4)
    end
    g:led(math.floor(util.linlin(loop_in, loop_out, 9, 17, positions[i])), i == 1 and 1 or 5, 15)
  end
  -- loop length modifiers
  g:led(10, 2, 15)
  g:led(14, 2, 15)
  g:led(10, 6, 15)
  g:led(14, 6, 15)
  -- pan position
  for i = 1, 2 do
    for j = 10, 14 do
      g:led(j, i == 1 and 3 or 7, 4)
      g:led(math.floor(util.linlin(-1, 1, 10, 14, params:get(i == 1 and "1pan" or "2pan"))), i== 1 and 3 or 7, 15)
    end
  end
  -- cross routing send level, rounded to the nearest of the 5 keys
  for i = 1, 2 do
    local y = i == 1 and 4 or 8
    for j = 10, 14 do
      g:led(j, y, 4)
    end
    g:led(10 + util.round(params:get(i == 1 and "cross_1_2" or "cross_2_1") * 4), y, 15)
  end
  g:refresh()
end

-- arc stuff

local function arc_speed(n, d)
  -- mirror the norns play page: if an lfo is modulating this loop's
  -- speed, the arc adjusts that lfo's offset instead
  local l, r, spd_lfo = check_for_speed_modulation()
  if (n == 1 and l) or (n == 2 and r) then
    params:delta(spd_lfo[n] .. "offset", d * ARC_SPEED_SENS)
  elseif params:get("speed_controls") == 1 then
    params:delta(n .. "speed", d * ARC_SPEED_SENS)
  else
    -- quantized speeds step through the scale, so accumulate deltas
    -- and only move one step per ARC_SPEED_QUANT_TICKS
    arc_speed_accum[n] = arc_speed_accum[n] + d
    if math.abs(arc_speed_accum[n]) >= ARC_SPEED_QUANT_TICKS then
      speed_control(n, arc_speed_accum[n])
      arc_speed_accum[n] = 0
    end
  end
end


local function arc_loop_secs(n, d)
  -- convert ring deltas to seconds: coarse while the arc key is held,
  -- otherwise fine, accelerating as the ring is spun faster
  if a_alt then return d * ARC_LOOP_COARSE end
  local now = util.time()
  local dt = now - arc_last_time[n]
  arc_last_time[n] = now
  if dt > 0.1 then
    arc_rate[n] = 0
  else
    -- smoothed deltas per second
    arc_rate[n] = arc_rate[n] * 0.7 + (math.abs(d) / math.max(dt, 0.001)) * 0.3
  end
  local accel = util.clamp(util.linlin(ARC_LOOP_ACCEL_LO, ARC_LOOP_ACCEL_HI, 1, ARC_LOOP_ACCEL_MAX, arc_rate[n]), 1, ARC_LOOP_ACCEL_MAX)
  return d * ARC_LOOP_FINE * accel
end


local function arc_loop_steps(n, secs)
  -- loop points are quantized to ARC_LOOP_STEP and their param actions
  -- re-set the value, so small moves would snap back. accumulate per ring
  -- and only hand back whole steps (in seconds)
  arc_loop_accum[n] = arc_loop_accum[n] + secs
  local steps
  if arc_loop_accum[n] >= 0 then
    steps = math.floor(arc_loop_accum[n] / ARC_LOOP_STEP + 1e-6)
  else
    steps = math.ceil(arc_loop_accum[n] / ARC_LOOP_STEP - 1e-6)
  end
  local move = steps * ARC_LOOP_STEP
  arc_loop_accum[n] = arc_loop_accum[n] - move
  return move
end


local function arc_loop_limits(loop, which)
  -- the range a loop point can move in (matches lib/tlps clamping)
  local s, e = params:get(loop .. "loop_start"), params:get(loop .. "loop_end")
  if which == "start" then
    return 0, math.min(e - 0.01, 59.99)
  else
    return math.max(s + 0.01, 0.25), 60
  end
end


local function arc_loop_point(n, loop, which, d)
  local id = loop .. "loop_" .. which
  local old = params:get(id)
  local lo, hi = arc_loop_limits(loop, which)
  -- already at a limit and turning into it: drop leftover movement so it
  -- doesn't build up and delay turning back the other way
  if (d > 0 and old >= hi - 1e-6) or (d < 0 and old <= lo + 1e-6) then
    arc_loop_accum[n] = 0
    return
  end
  local move = arc_loop_steps(n, arc_loop_secs(n, d))
  if move ~= 0 then
    params:set(id, old + move)
  end
end


local function arc_loop_slide(n, loop, d)
  -- move loop start and end together, keeping the loop length
  local s, e = params:get(loop .. "loop_start"), params:get(loop .. "loop_end")
  -- already at either end of the buffer: drop leftover movement
  if (d > 0 and e >= 60 - 1e-6) or (d < 0 and s <= 1e-6) then
    arc_loop_accum[n] = 0
    return
  end
  local move = arc_loop_steps(n, arc_loop_secs(n, d))
  if move == 0 then return end
  move = util.clamp(move, -s, 60 - e)
  if move == 0 then
    arc_loop_accum[n] = 0
    return
  end
  -- order matters: each point is clamped against the other
  if move > 0 then
    params:set(loop .. "loop_end", e + move)
    params:set(loop .. "loop_start", s + move)
  else
    params:set(loop .. "loop_start", s + move)
    params:set(loop .. "loop_end", e + move)
  end
end


local function held_lfo()
  -- the lfo whose grid lfo on button is held (the one the screen shows),
  -- or nil if none is held
  if lfo_index and show_lfo_info[lfo_index] then return lfo_index end
  local id = nil
  for i = 1, 4 do
    if show_lfo_info[i] then id = i end
  end
  return id
end


local function arc_step(accum, d, ticks)
  -- count deltas, return (whole steps, remaining count)
  accum = accum + d
  local steps = 0
  if math.abs(accum) >= ticks then
    steps = accum > 0 and math.floor(accum / ticks) or math.ceil(accum / ticks)
    accum = accum - steps * ticks
  end
  return steps, accum
end


local function arc_lfo(i, n, d)
  -- held lfo: ring 1 speed, ring 2 depth, ring 3 offset, ring 4 shape
  if n == 1 or n == 3 then
    -- speed and offset follow the global fine/coarse setting
    if fine_adjust and not a_alt then d = d * 0.1 end
    if n == 1 then
      params:delta(i .. "lfo_freq", d * ARC_LFO_SPEED_SENS)
    else
      params:delta(i .. "offset", d * ARC_LFO_OFFSET_SENS)
    end
  elseif n == 2 then
    local steps
    steps, arc_lfo_depth_accum = arc_step(arc_lfo_depth_accum, d, ARC_LFO_DEPTH_TICKS)
    if steps ~= 0 then
      params:set(i .. "lfo_depth", util.clamp(params:get(i .. "lfo_depth") + steps, 0, 100))
    end
  elseif n == 4 then
    local steps
    steps, arc_lfo_shape_accum = arc_step(arc_lfo_shape_accum, d, ARC_LFO_SHAPE_TICKS)
    if steps ~= 0 then
      params:set(i .. "lfo_shape", util.clamp(params:get(i .. "lfo_shape") + steps, 1, #lfo_types))
    end
  end
end


local function arc_reset_counts()
  -- clear part-way counts for stepped controls when the mapping changes
  arc_speed_accum = {0, 0}
  arc_loop_accum = {0, 0, 0, 0}
  arc_lfo_depth_accum = 0
  arc_lfo_shape_accum = 0
  arc_filter_type_accum = {0, 0}
end


local function arc_route_filter(n, d)
  -- route page, grouped by path:
  -- rings 1 & 2 = the 1 > 2 path, rings 3 & 4 = the 2 > 1 path
  -- filter page, by loop: rings 1 & 2 = loop 1, rings 3 & 4 = loop 2
  if page == 4 then
    if fine_adjust and not a_alt then d = d * 0.1 end
    if n == 1 then
      nudge_send("cross_1_2", d * ARC_SEND_SENS)
    elseif n == 2 then
      params:delta("2erosion", d * ARC_EROSION_SENS)
    elseif n == 3 then
      nudge_send("cross_2_1", d * ARC_SEND_SENS)
    elseif n == 4 then
      params:delta("1erosion", d * ARC_EROSION_SENS)
    end
  else
    -- filter: ring 1 = 1 cutoff, ring 2 = 1 type, ring 3 = 2 cutoff, ring 4 = 2 type
    local loop = n <= 2 and 1 or 2
    if n == 2 or n == 4 then
      local steps
      steps, arc_filter_type_accum[loop] = arc_step(arc_filter_type_accum[loop], d, ARC_FILTER_TYPE_TICKS)
      if steps ~= 0 then
        params:set(loop .. "erosion_type", util.clamp(params:get(loop .. "erosion_type") + steps, 1, 3))
      end
    else
      if fine_adjust and not a_alt then d = d * 0.1 end
      params:delta(loop .. "erosion_cutoff", d * ARC_CUTOFF_SENS)
    end
  end
end


function a.delta(n, d)
  local held = held_lfo()
  local mapping = held and ("lfo" .. held) or page
  if mapping ~= arc_mapping then
    arc_reset_counts()
    arc_mapping = mapping
  end

  -- holding a grid lfo on button maps the arc to that lfo
  if held then
    arc_lfo(held, n, d)
    return
  end

  if page == 4 or page == 5 then
    arc_route_filter(n, d)
    return
  end

  -- the arc follows the current page
  -- rings 1 & 2 control loop 1 (L), rings 3 & 4 control loop 2 (R)
  local loop = n <= 2 and 1 or 2
  local first = n % 2 == 1

  if page == 3 then
    -- edit: loop start / loop end (own fine/coarse handling)
    if first and g_alt then
      arc_loop_slide(n, loop, d)
    elseif first then
      arc_loop_point(n, loop, "start", d)
    else
      arc_loop_point(n, loop, "end", d)
    end
    return
  end

  -- other pages follow the global fine/coarse setting, arc key forces coarse
  if fine_adjust and not a_alt then d = d * 0.1 end

  if page == 1 then
    -- mix: volume / pan
    if first then
      local muted = loop == 1 and muted_L or muted_R
      if not muted then
        params:delta(loop .. "vol", d * ARC_VOL_SENS)
      end
    else
      params:delta(loop .. "pan", d * ARC_PAN_SENS)
    end
  elseif page == 2 then
    -- play: speed / feedback
    if first then
      arc_speed(loop, d)
    else
      params:delta(loop .. "feedback", d * ARC_FEEDBACK_SENS)
    end
  end
end


function a.key(n, z)
  -- hold the arc key for coarse adjustments
  a_alt = z == 1
end


-- if the arc is unplugged with its key held, don't stay stuck in coarse
arc.remove = function()
  a_alt = false
end


local function arc_pos(v, lo, hi)
  -- map a value to an led position (1 - 64), led 1 is at the top
  return util.clamp(math.floor(util.linlin(lo, hi, 1, 64.99, v)), 1, 64)
end


local function draw_arc_speed(ring, n)
  -- bipolar: top is speed 0, clockwise is forward, counter-clockwise is reverse
  local spd = params:get(n .. "speed")
  local steps = util.round(util.linlin(0, 4, 0, 31, math.abs(spd)))
  local dir = spd < 0 and -1 or 1
  for i = 0, steps do
    a:led(ring, ((dir * i) % 64) + 1, i == steps and 15 or 4)
  end
  -- mark speed 1 in each direction
  a:led(ring, 9, steps >= 8 and dir == 1 and 15 or 2)
  a:led(ring, 57, steps >= 8 and dir == -1 and 15 or 2)
end


local function draw_arc_feedback(ring, n)
  local fb = params:get(n .. "feedback")
  local steps = math.floor(fb * 64)
  for i = 1, steps do
    a:led(ring, i, i == steps and 15 or 5)
  end
  if steps == 0 then a:led(ring, 1, 1) end
end


local function draw_arc_vol(ring, n)
  local muted = n == 1 and muted_L or muted_R
  local steps = math.floor(params:get(n .. "vol") * 64)
  for i = 1, steps do
    a:led(ring, i, i == steps and (muted and 4 or 15) or (muted and 1 or 5))
  end
  if steps == 0 then a:led(ring, 1, 1) end
end


local function draw_arc_pan(ring, n)
  -- centre at the top, left is counter-clockwise, right is clockwise
  local pan = params:get(n .. "pan")
  local steps = util.round(math.abs(pan) * 31)
  local dir = pan < 0 and -1 or 1
  for i = 0, steps do
    a:led(ring, ((dir * i) % 64) + 1, i == steps and 15 or 4)
  end
end


local function draw_arc_loop(ring, n, which)
  -- show the loop region across the 60 second buffer, the play head,
  -- and highlight the loop point this ring edits
  local s = arc_pos(params:get(n .. "loop_start"), 0, 60)
  local e = arc_pos(params:get(n .. "loop_end"), 0, 60)
  for i = s, e do
    a:led(ring, i, 3)
  end
  if positions[n] >= 0 then
    a:led(ring, arc_pos(positions[n], 0, 60), 8)
  end
  a:led(ring, which == "start" and s or e, 15)
end


local function draw_arc_lfo(i)
  -- ring 1: speed fill, with a dot showing the lfo's live output
  local steps = arc_pos(params:get(i .. "lfo_freq"), 0.01, 10)
  for x = 1, steps do
    a:led(1, x, x == steps and 15 or 4)
  end
  if params:get(i .. "lfo") == 2 then
    local out = util.round(util.clamp(lfo[i].slope, -1, 1) * 31)
    local x = (out % 64) + 1
    if x ~= steps then a:led(1, x, 9) end
  end
  -- ring 2: depth fill
  local depth = params:get(i .. "lfo_depth")
  local dsteps = math.floor(depth / 100 * 64)
  for x = 1, dsteps do
    a:led(2, x, x == dsteps and 15 or 5)
  end
  if dsteps == 0 then a:led(2, 1, 1) end
  -- ring 3: offset, bipolar around the top (0)
  local offset = params:get(i .. "offset")
  local osteps = util.round(offset < 0 and offset / 4 * 31 or offset / 3 * 31)
  local dir = osteps < 0 and -1 or 1
  for x = 0, math.abs(osteps) do
    a:led(3, ((dir * x) % 64) + 1, x == math.abs(osteps) and 15 or 4)
  end
  -- ring 4: shape, one segment per shape, the selected one bright
  local shape = params:get(i .. "lfo_shape")
  local seg = 64 / #lfo_types
  for s = 1, #lfo_types do
    local first = math.floor((s - 1) * seg) + 1
    local last = math.floor(s * seg) - 1
    for x = first, last do
      a:led(4, x, s == shape and 15 or 2)
    end
  end
end


local function draw_arc_unipolar(ring, v)
  -- 0: dim marker at the top. otherwise fill clockwise; any value above 0
  -- lights at least one led so small sends / erosion are visible
  v = util.clamp(v, 0, 1)
  if v <= 0 then
    a:led(ring, 1, 2)
    return
  end
  local steps = util.clamp(math.ceil(v * 64), 1, 64)
  for x = 1, steps do
    a:led(ring, x, x == steps and 15 or 5)
  end
end


local function draw_arc_cutoff(ring, loop)
  -- log scale 100 Hz - 12 kHz: dim track with a bright marker
  local fc = params:get(loop .. "erosion_cutoff")
  local pos = arc_pos(math.log(fc / 100) / math.log(120), 0, 1)
  for x = 1, pos do
    a:led(ring, x, 2)
  end
  a:led(ring, pos, 15)
  if pos > 1 then a:led(ring, pos - 1, 8) end
  if pos < 64 then a:led(ring, pos + 1, 8) end
end


local function draw_arc_filter_type(ring, loop)
  -- three segments: lp, hp, bp, the selected one bright
  local t = params:get(loop .. "erosion_type")
  for s = 1, 3 do
    local first = math.floor((s - 1) * 64 / 3) + 1
    local last = math.floor(s * 64 / 3) - 1
    for x = first, last do
      a:led(ring, x, s == t and 15 or 2)
    end
  end
end


function arc_redraw()
  a:all(0)
  local held = held_lfo()
  if held then
    draw_arc_lfo(held)
    a:refresh()
    return
  end
  if page == 4 then
    draw_arc_unipolar(1, params:get("cross_1_2"))
    draw_arc_unipolar(2, params:get("2erosion"))
    draw_arc_unipolar(3, params:get("cross_2_1"))
    draw_arc_unipolar(4, params:get("1erosion"))
    a:refresh()
    return
  elseif page == 5 then
    draw_arc_cutoff(1, 1)
    draw_arc_filter_type(2, 1)
    draw_arc_cutoff(3, 2)
    draw_arc_filter_type(4, 2)
    a:refresh()
    return
  end
  for n = 1, 2 do
    local ring = n == 1 and 1 or 3
    if page == 1 then
      draw_arc_vol(ring, n)
      draw_arc_pan(ring + 1, n)
    elseif page == 2 then
      draw_arc_speed(ring, n)
      draw_arc_feedback(ring + 1, n)
    else
      draw_arc_loop(ring, n, "start")
      draw_arc_loop(ring + 1, n, "end")
    end
  end
  a:refresh()
end


function route_audio()
    clock.sleep(0.5)
    local selected_route = params:get("audio_routing")
    if rerouting_audio == true then
      rerouting_audio = false
      if selected_route == 1 then -- audio in + softcut output -> supercollider
        os.execute("jack_connect crone:output_5 SuperCollider:in_1;")  
        os.execute("jack_connect crone:output_6 SuperCollider:in_2;")
        os.execute("jack_connect softcut:output_1 SuperCollider:in_1;")  
        os.execute("jack_connect softcut:output_2 SuperCollider:in_2;")
      elseif selected_route == 2 then --just audio in -> supercollider
        os.execute("jack_disconnect softcut:output_1 SuperCollider:in_1;")  
        os.execute("jack_disconnect softcut:output_2 SuperCollider:in_2;")
        os.execute("jack_connect crone:output_5 SuperCollider:in_1;")  
        os.execute("jack_connect crone:output_6 SuperCollider:in_2;")
      elseif selected_route == 3 then -- just softcut output -> supercollider
        os.execute("jack_disconnect crone:output_5 SuperCollider:in_1;")  
        os.execute("jack_disconnect crone:output_6 SuperCollider:in_2;")
        os.execute("jack_connect softcut:output_1 SuperCollider:in_1;")  
        os.execute("jack_connect softcut:output_2 SuperCollider:in_2;")
      end
    end
end

function cleanup ()
  if _print then print = _print end
  print("cleanup")
  metro.free_all()
  os.execute("jack_disconnect softcut:output_1 SuperCollider:in_1;")  
  os.execute("jack_disconnect softcut:output_2 SuperCollider:in_2;")
  os.execute("jack_connect crone:output_5 SuperCollider:in_1;")  
  os.execute("jack_connect crone:output_6 SuperCollider:in_2;")
  audio.level_eng_cut(1)
end

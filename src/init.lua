local capabilities = require "st.capabilities"
local Driver = require "st.driver"
local cosock = require "cosock"
local socket = cosock.socket

local CAP_PLACE = capabilities["yellowdrum27443.memberPlace"]
local CAP_CUSTOM_PLACE = capabilities["yellowdrum27443.customPlace"]
local CAP_SUMMARY = capabilities["yellowdrum27443.presenceSummary"]
local MEMBER_SLOTS = { "member1", "member2", "member3", "member4", "member5", "member6", "member7", "member8", "member9", "member10" }

local function format_elapsed(since_ts)
  local diff = math.max(0, os.time() - (tonumber(since_ts) or os.time()))
  local days = math.floor(diff / 86400)
  local hours = math.floor((diff % 86400) / 3600)
  local mins = math.floor((diff % 3600) / 60)
  if days > 0 then
    return string.format("%dd %dh", days, hours)
  elseif hours > 0 then
    return string.format("%dh %dm", hours, mins)
  else
    return string.format("%dm", mins)
  end
end

local function emit_to_comp(device, comp_id, event)
  if comp_id == "main" then
    device:emit_event(event)
  else
    local comp = device.profile and device.profile.components and device.profile.components[comp_id]
    if comp then device:emit_component_event(comp, event) end
  end
end

local function get_tracked_count(device)
  local n = (device.preferences and tonumber(device.preferences.trackedMemberCount)) or 2
  return math.max(1, math.min(10, math.floor(n)))
end

local function update_occupancy_only(device)
  local tracked_n = get_tracked_count(device)
  local home_count = 0
  for idx, slot_id in ipairs(MEMBER_SLOTS) do
    local place = device:get_field("place_" .. slot_id) or "Away"
    if idx <= tracked_n and place:lower() == "home" then
      home_count = home_count + 1
    end
  end
  local anyone_home = (home_count > 0)
  device:emit_event(capabilities.presenceSensor.presence(anyone_home and "present" or "not present"))
  device:emit_event(capabilities.switch.switch(anyone_home and "on" or "off"))
  device:emit_event(CAP_SUMMARY.summary({ value = string.format("%d of %d Home", home_count, tracked_n) }, { state_change = true }))
end

local function emit_current_duration(device, slot_id)
  local place = device:get_field("place_" .. slot_id) or "Away"
  local since_ts = device:get_field("since_" .. slot_id) or os.time()
  local text = string.format("%s • %s", place, format_elapsed(since_ts))
  emit_to_comp(device, slot_id, CAP_SUMMARY.summary({ value = text }, { state_change = true }))
end

local function cancel_slot_timer(device, slot_id)
  device:set_field("timer_" .. slot_id, nil)
end

local function commit_slot_place(device, slot_id, place_name, log_transition)
  local place = (place_name and place_name ~= "") and place_name or "Away"
  local prev_place = device:get_field("place_" .. slot_id)
  local prev_since = device:get_field("since_" .. slot_id)
  local now = os.time()

  local summary_text = place
  if log_transition and prev_place and prev_place ~= place and prev_since then
    summary_text = string.format("%s (was %s • %s)", place, prev_place, format_elapsed(prev_since))
  elseif prev_since then
    summary_text = string.format("%s • %s", place, format_elapsed(prev_since))
  end

  if log_transition or not prev_since or prev_place ~= place then
    device:set_field("since_" .. slot_id, now, { persist = true })
  end
  device:set_field("place_" .. slot_id, place, { persist = true })

  local is_home = (place:lower() == "home")
  emit_to_comp(device, slot_id, CAP_PLACE.place(place))
  emit_to_comp(device, slot_id, CAP_CUSTOM_PLACE.customPlace(place))
  emit_to_comp(device, slot_id, capabilities.presenceSensor.presence(is_home and "present" or "not present"))
  emit_to_comp(device, slot_id, capabilities.switch.switch(is_home and "on" or "off"))
  emit_to_comp(device, slot_id, CAP_SUMMARY.summary({ value = summary_text }, { state_change = true }))
  update_occupancy_only(device)
end

local function handle_slot_change(device, slot_id, target_place)
  local place = (target_place and target_place ~= "") and target_place or "Away"
  local current = device:get_field("place_" .. slot_id) or "Away"
  if place == current then
    cancel_slot_timer(device, slot_id)
    emit_to_comp(device, slot_id, CAP_PLACE.place(place))
    emit_to_comp(device, slot_id, CAP_CUSTOM_PLACE.customPlace(place))
    emit_current_duration(device, slot_id)
    update_occupancy_only(device)
    return
  end

  local delay_min
  if place:lower() == "home" then
    delay_min = (device.preferences and tonumber(device.preferences.arrivalDelayMin)) or 0
  else
    delay_min = (device.preferences and tonumber(device.preferences.departureDelayMin)) or 0
  end

  cancel_slot_timer(device, slot_id)
  if delay_min > 0 then
    emit_to_comp(device, slot_id, CAP_PLACE.place(place))
    emit_to_comp(device, slot_id, CAP_CUSTOM_PLACE.customPlace(place))
    emit_to_comp(device, slot_id, CAP_SUMMARY.summary({ value = string.format("%s (switching to %s in %dm)", current, place, delay_min) }, { state_change = true }))
    local token = tostring(os.time()) .. "-" .. tostring(math.random(1000000))
    device:set_field("timer_" .. slot_id, token)
    cosock.spawn(function()
      socket.sleep(delay_min * 60)
      if device:get_field("timer_" .. slot_id) ~= token then return end
      device:set_field("timer_" .. slot_id, nil)
      commit_slot_place(device, slot_id, place, true)
    end)
  else
    commit_slot_place(device, slot_id, place, true)
  end
end

local function extract_arg(cmd, default_val)
  if not cmd or not cmd.args then return default_val end
  return cmd.args.customPlace or cmd.args.place or cmd.args.value or cmd.args[1] or default_val
end

local function discovery_handler(driver)
  if #driver:get_devices() == 0 then
    driver:try_create_device({
      type = "LAN",
      device_network_id = "vpresence-household-hub-1",
      label = "Location Presence Hub",
      profile = "household-hub-2",
      manufacturer = "Community",
      model = "All-in-One Presence Hub"
    })
  end
end

local function device_init(_, device)
  local n = get_tracked_count(device)
  device:try_update_metadata({ profile = "household-hub-" .. n })
  for _, slot_id in ipairs(MEMBER_SLOTS) do
    local saved = device:get_field("place_" .. slot_id) or "Away"
    commit_slot_place(device, slot_id, saved, false)
  end
end

local vp_driver = Driver("virtual-presence", {
  discovery = discovery_handler,
  lifecycle_handlers = {
    init = device_init,
    added = device_init,
    infoChanged = function(driver, device, _, args)
      local n = get_tracked_count(device)
      device:try_update_metadata({ profile = "household-hub-" .. n })
      update_occupancy_only(device)
      local old_p = args and args.old_st_store and args.old_st_store.preferences and args.old_st_store.preferences.addHubTrigger
      local new_p = device.preferences and device.preferences.addHubTrigger
      if old_p ~= nil and new_p ~= nil and old_p ~= new_p then
        local idx = #driver:get_devices() + 1
        driver:try_create_device({
          type = "LAN",
          device_network_id = string.format("vpresence-household-hub-%d-%d", os.time(), idx),
          label = string.format("Location Presence Hub %d", idx),
          profile = "household-hub-2",
          manufacturer = "Community",
          model = "All-in-One Presence Hub"
        })
      end
    end
  },
  capability_handlers = {
    [CAP_PLACE.ID] = {
      [CAP_PLACE.commands.setPlace.NAME] = function(_, device, cmd)
        if cmd.component ~= "main" then
          handle_slot_change(device, cmd.component, extract_arg(cmd, "Home"))
        end
      end
    },
    [CAP_CUSTOM_PLACE.ID] = {
      [CAP_CUSTOM_PLACE.commands.setCustomPlace.NAME] = function(_, device, cmd)
        if cmd.component ~= "main" then
          handle_slot_change(device, cmd.component, extract_arg(cmd, "Away"))
        end
      end
    },
    [capabilities.switch.ID] = {
      [capabilities.switch.commands.on.NAME] = function(_, device, cmd)
        if cmd.component ~= "main" then handle_slot_change(device, cmd.component, "Home") end
      end,
      [capabilities.switch.commands.off.NAME] = function(_, device, cmd)
        if cmd.component ~= "main" then handle_slot_change(device, cmd.component, "Away") end
      end
    },
    [capabilities.refresh.ID] = {
      [capabilities.refresh.commands.refresh.NAME] = function(_, device)
        local tracked_n = get_tracked_count(device)
        for idx, slot_id in ipairs(MEMBER_SLOTS) do
          if idx <= tracked_n then
            emit_current_duration(device, slot_id)
          end
        end
        update_occupancy_only(device)
      end
    }
  }
})

vp_driver:run()

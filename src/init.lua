local capabilities = require "st.capabilities"
local Driver = require "st.driver"

local CAP_PLACE = capabilities["yellowdrum27443.memberPlace"]
local CAP_SUMMARY = capabilities["yellowdrum27443.presenceSummary"]
local HOUSEHOLD_DNI = "vpresence-household-master"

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

local function is_household_device(device)
  return device.device_network_id == HOUSEHOLD_DNI
end

local function refresh_member_summary(device)
  if is_household_device(device) then return end
  local place = device:get_field("current_place") or "Home"
  local since_ts = device:get_field("place_since") or os.time()
  local pending = device:get_field("pending_target")
  local text = string.format("%s • %s", place, format_elapsed(since_ts))
  if pending and pending ~= "" then
    text = string.format("%s (switching to %s...)", text, pending)
  end
  device:emit_event(CAP_SUMMARY.summary(text))
end

local function update_household_occupancy(driver)
  local household_dev = nil
  local total_members = 0
  local home_count = 0

  for _, dev in ipairs(driver:get_devices()) do
    if is_household_device(dev) then
      household_dev = dev
    else
      total_members = total_members + 1
      local place = dev:get_field("current_place") or "Home"
      if place:lower() == "home" then
        home_count = home_count + 1
      end
    end
  end

  if not household_dev then return end
  local anyone_home = (home_count > 0)
  household_dev:emit_event(capabilities.presenceSensor.presence(anyone_home and "present" or "not present"))
  household_dev:emit_event(capabilities.switch.switch(anyone_home and "on" or "off"))
  local label = string.format("%d of %d Home (%s)", home_count, total_members, anyone_home and "Occupied" or "Empty")
  household_dev:emit_event(CAP_SUMMARY.summary(label))
end

local function cancel_pending_timer(device)
  local timer = device:get_field("transition_timer")
  if timer then
    device.thread:cancel_timer(timer)
    device:set_field("transition_timer", nil)
  end
  device:set_field("pending_target", nil)
end

local function commit_place(driver, device, place_name, reset_timer_ts)
  local place = (place_name and place_name ~= "") and place_name or "Home"
  local prev = device:get_field("current_place")
  if reset_timer_ts or not device:get_field("place_since") or prev ~= place then
    device:set_field("place_since", os.time(), { persist = true })
  end
  device:set_field("current_place", place, { persist = true })
  device:set_field("pending_target", nil)

  local is_home = (place:lower() == "home")
  device:emit_event(CAP_PLACE.place(place))
  device:emit_event(capabilities.presenceSensor.presence(is_home and "present" or "not present"))
  device:emit_event(capabilities.switch.switch(is_home and "on" or "off"))
  refresh_member_summary(device)
  update_household_occupancy(driver)
end

local function handle_place_change(driver, device, target_place)
  if is_household_device(device) then return end
  local place = (target_place and target_place ~= "") and target_place or "Home"
  local current = device:get_field("current_place") or "Home"

  if place == current then
    cancel_pending_timer(device)
    refresh_member_summary(device)
    return
  end

  local delay_min = 0
  if place:lower() == "home" then
    delay_min = (device.preferences and tonumber(device.preferences.arrivalDelayMin)) or 0
  else
    delay_min = (device.preferences and tonumber(device.preferences.departureDelayMin)) or 0
  end

  cancel_pending_timer(device)
  if delay_min > 0 then
    device:set_field("pending_target", place)
    refresh_member_summary(device)
    local timer = device.thread:call_with_delay(delay_min * 60, function()
      device:set_field("transition_timer", nil)
      commit_place(driver, device, place, true)
    end, "place-delay")
    device:set_field("transition_timer", timer)
  else
    commit_place(driver, device, place, true)
  end
end

local function count_member_devices(driver)
  local n = 0
  for _, dev in ipairs(driver:get_devices()) do
    if not is_household_device(dev) then n = n + 1 end
  end
  return n
end

local function create_member_device(driver, index)
  driver:try_create_device({
    type = "LAN",
    device_network_id = string.format("vpresence-%d-%d", os.time(), index),
    label = string.format("Member Presence %d", index),
    profile = "virtual-presence",
    manufacturer = "Community",
    model = "Virtual Presence Sensor"
  })
end

local function ensure_household_device(driver)
  for _, dev in ipairs(driver:get_devices()) do
    if is_household_device(dev) then return end
  end
  driver:try_create_device({
    type = "LAN",
    device_network_id = HOUSEHOLD_DNI,
    label = "Household Occupancy",
    profile = "household-occupancy",
    manufacturer = "Community",
    model = "Household Occupancy Sensor"
  })
end

local function discovery_handler(driver)
  if count_member_devices(driver) == 0 then
    create_member_device(driver, 1)
  end
end

local function device_init(driver, device)
  if is_household_device(device) then
    update_household_occupancy(driver)
  else
    local saved = device:get_field("current_place") or "Home"
    commit_place(driver, device, saved, false)
  end
end

local function info_changed(driver, device, _, args)
  if is_household_device(device) then return end
  local old_prefs = (args and args.old_st_store and args.old_st_store.preferences) or {}
  local new_prefs = device.preferences or {}

  if old_prefs.addMemberTrigger ~= nil and new_prefs.addMemberTrigger ~= nil and old_prefs.addMemberTrigger ~= new_prefs.addMemberTrigger then
    create_member_device(driver, count_member_devices(driver) + 1)
  end

  if new_prefs.enableHouseholdDevice == true and old_prefs.enableHouseholdDevice ~= true then
    ensure_household_device(driver)
  end
end

local vp_driver = Driver("virtual-presence", {
  discovery = discovery_handler,
  lifecycle_handlers = {
    init = device_init,
    added = device_init,
    infoChanged = info_changed
  },
  capability_handlers = {
    [CAP_PLACE.ID] = {
      [CAP_PLACE.commands.setPlace.NAME] = function(driver, device, cmd)
        handle_place_change(driver, device, (cmd.args and (cmd.args.place or cmd.args[1])) or "Home")
      end,
      [CAP_PLACE.commands.setCustomPlace.NAME] = function(driver, device, cmd)
        handle_place_change(driver, device, (cmd.args and (cmd.args.customPlace or cmd.args[1])) or "Away")
      end
    },
    [capabilities.switch.ID] = {
      [capabilities.switch.commands.on.NAME] = function(driver, device)
        if not is_household_device(device) then handle_place_change(driver, device, "Home") end
      end,
      [capabilities.switch.commands.off.NAME] = function(driver, device)
        if not is_household_device(device) then handle_place_change(driver, device, "Away") end
      end
    },
    [capabilities.refresh.ID] = {
      [capabilities.refresh.commands.refresh.NAME] = function(driver, device)
        if is_household_device(device) then
          update_household_occupancy(driver)
        else
          refresh_member_summary(device)
          update_household_occupancy(driver)
        end
      end
    }
  }
})

vp_driver:call_on_schedule(60, function()
  for _, dev in ipairs(vp_driver:get_devices()) do
    if not is_household_device(dev) then
      refresh_member_summary(dev)
    end
  end
  update_household_occupancy(vp_driver)
end, "presence-duration-tick")

vp_driver:run()

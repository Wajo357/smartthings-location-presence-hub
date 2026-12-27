local capabilities = require "st.capabilities"
local Driver = require "st.driver"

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

local function refresh_slot_summary(device, slot_id, idx, tracked_n)
  if idx > tracked_n then
    emit_to_comp(device, slot_id, CAP_SUMMARY.summary("Unused slot"))
    return
  end
  local place = device:get_field("place_" .. slot_id) or "Away"
  local since_ts = device:get_field("since_" .. slot_id) or os.time()
  local pending = device:get_field("pending_" .. slot_id)
  local text = string.format("%s • %s", place, format_elapsed(since_ts))
  if pending and pending ~= "" then
    text = string.format("%s (to %s...)", text, pending)
  end
  emit_to_comp(device, slot_id, CAP_SUMMARY.summary(text))
end

local function refresh_all_hub(device)
  local tracked_n = get_tracked_count(device)
  local home_count = 0
  for idx, slot_id in ipairs(MEMBER_SLOTS) do
    local place = device:get_field("place_" .. slot_id) or "Away"
    if idx <= tracked_n and place:lower() == "home" then
      home_count = home_count + 1
    end
    refresh_slot_summary(device, slot_id, idx, tracked_n)
  end
  local anyone_home = (home_count > 0)
  device:emit_event(capabilities.presenceSensor.presence(anyone_home and "present" or "not present"))
  device:emit_event(capabilities.switch.switch(anyone_home and "on" or "off"))
  device:emit_event(CAP_SUMMARY.summary(string.format("%d of %d Home (%s)", home_count, tracked_n, anyone_home and "Occupied" or "Empty")))
end

local function cancel_slot_timer(device, slot_id)
  local timer = device:get_field("timer_" .. slot_id)
  if timer then
    device.thread:cancel_timer(timer)
    device:set_field("timer_" .. slot_id, nil)
  end
  device:set_field("pending_" .. slot_id, nil)
end

local function commit_slot_place(device, slot_id, place_name, reset_ts)
  local place = (place_name and place_name ~= "") and place_name or "Away"
  local prev = device:get_field("place_" .. slot_id)
  if reset_ts or not device:get_field("since_" .. slot_id) or prev ~= place then
    device:set_field("since_" .. slot_id, os.time(), { persist = true })
  end
  device:set_field("place_" .. slot_id, place, { persist = true })
  device:set_field("pending_" .. slot_id, nil)

  local is_home = (place:lower() == "home")
  emit_to_comp(device, slot_id, CAP_PLACE.place(place))
  emit_to_comp(device, slot_id, CAP_CUSTOM_PLACE.customPlace(place))
  emit_to_comp(device, slot_id, capabilities.presenceSensor.presence(is_home and "present" or "not present"))
  emit_to_comp(device, slot_id, capabilities.switch.switch(is_home and "on" or "off"))
  refresh_all_hub(device)
end

local function handle_slot_change(device, slot_id, target_place)
  local place = (target_place and target_place ~= "") and target_place or "Away"
  local current = device:get_field("place_" .. slot_id) or "Away"
  if place == current then
    cancel_slot_timer(device, slot_id)
    refresh_all_hub(device)
    return
  end

  local delay_min = 0
  if place:lower() == "home" then
    delay_min = (device.preferences and tonumber(device.preferences.arrivalDelayMin)) or 0
  else
    delay_min = (device.preferences and tonumber(device.preferences.departureDelayMin)) or 0
  end

  cancel_slot_timer(device, slot_id)
  if delay_min > 0 then
    device:set_field("pending_" .. slot_id, place)
    refresh_all_hub(device)
    local timer = device.thread:call_with_delay(delay_min * 60, function()
      device:set_field("timer_" .. slot_id, nil)
      commit_slot_place(device, slot_id, place, true)
    end, "delay-" .. slot_id)
    device:set_field("timer_" .. slot_id, timer)
  else
    commit_slot_place(device, slot_id, place, true)
  end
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
  for _, slot_id in ipairs(MEMBER_SLOTS) do
    local saved = device:get_field("place_" .. slot_id) or "Away"
    commit_slot_place(device, slot_id, saved, false)
  end
end

local vp_driver = Driver("virtual-presence", {
  discovery = discovery_handler,
  lifecycle_handlers = {
    init = function(driver, device)
      local n = get_tracked_count(device)
      device:try_update_metadata({ profile = "household-hub-" .. n })
      device_init(driver, device)
    end,
    added = device_init,
    infoChanged = function(driver, device, _, args)
      local n = get_tracked_count(device)
      device:try_update_metadata({ profile = "household-hub-" .. n })
      refresh_all_hub(device)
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
          handle_slot_change(device, cmd.component, (cmd.args and (cmd.args.place or cmd.args[1])) or "Home")
        end
      end
    },
    [CAP_CUSTOM_PLACE.ID] = {
      [CAP_CUSTOM_PLACE.commands.setCustomPlace.NAME] = function(_, device, cmd)
        if cmd.component ~= "main" then
          handle_slot_change(device, cmd.component, (cmd.args and (cmd.args.customPlace or cmd.args[1])) or "Away")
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
      [capabilities.refresh.commands.refresh.NAME] = function(_, device) refresh_all_hub(device) end
    }
  }
})

vp_driver:call_on_schedule(60, function()
  for _, dev in ipairs(vp_driver:get_devices()) do refresh_all_hub(dev) end
end, "presence-duration-tick")

vp_driver:run()

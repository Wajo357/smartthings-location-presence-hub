# Virtual Presence Tracker for SmartThings (Edge Driver)

A standalone, 100% local SmartThings Edge driver that creates dedicated **Presence Sensor** devices for household members—complete with multi-location tracking (`Home`, `Work`, `School`, `Gym`, `Errands`, `Away`), configurable arrival/departure debounce delays, live time-at-location readouts, and an optional **Household Occupancy** (`X of Y Home`) master sensor.

> **Disclaimer:** This is an unofficial, independent community project and is not affiliated with, endorsed by, or supported by Samsung SmartThings.

---

## Why Use Virtual Presence Tracker?
- **Dedicated Presence Sensor Icon (No Power-Switch Clutter):** Shows a proper presence badge instead of a light-switch icon while still supporting standard `switch` (`On`/`Off`) actions under the hood for 1-for-1 replacement of existing virtual switches.
- **Timestamped Location History:** Every arrival, departure, and place change (`Home`, `Work`, `School`, `Gym`, `Errands`, `Away`) is logged in the device's **History** tab so you can easily verify and debug when SmartThings detects family members arriving or leaving.
- **Built-In Arrival & Departure Debounce Delays:** Set **Arrival Delay (0–10 min)** and **Departure Delay (0–15 min)** per person in device settings to eliminate false triggers from brief GPS drift or Wi-Fi sleep.
- **Live Duration Readout:** Displays how long each person has been at their current place (e.g., `Home • 3h 20m`) directly on the device screen.
- **Optional Household Occupancy Sensor:** Toggle on a master **Household Occupancy** device (`Present` when at least 1 member is `Home`, `Not present` when `0` are `Home`) that displays `"X of Y Home (Occupied / Empty)"`.
- **100% Local on Your SmartThings Hub:** Requires zero external servers, Raspberry Pis, or cloud bridges.

---

## Quick Setup Guide

### Step 1: Install the Edge Driver
1. Open the [**Wajo357 SmartThings Edge Drivers** invitation link](https://https://smartthings.com/invite/o3jVLzv53R2V) and enroll your SmartThings Hub.
2. Select **Available Drivers** and install **Virtual Presence Tracker** onto your hub.

### Step 2: Create Your Member Presence Devices
1. Open the **SmartThings** mobile app → tap **`+` (top-right) → Add device → Scan for nearby devices**.
2. A starter device named **Member Presence 1** will appear (rename it to e.g. *Alex Presence*). Future scans will never create unwanted duplicates.
3. **Add Additional Family Members:** Open **Member Presence 1 → Settings (⋮)** and flip **Create Another Member Device** (each flip creates one additional member device).
4. **Optional Master Occupancy Sensor:** In **Member Presence 1 → Settings (⋮)**, toggle ON **Enable Household Occupancy Device** to create **Household Occupancy** (`X of Y Home`).

### Step 3: Link With SmartThings Routines
Create two simple Routines per household member:
- **Arrive Home:**
  - **If:** *Member location* → **[Person]** is at **Home**
  - **Then:** **[Person's Presence Device]** → *Set Current Place:* **Home (Present)** *(or **Turn on**)*
- **Leave Home:**
  - **If:** *Member location* → **[Person]** is away from **Home**
  - **Then:** **[Person's Presence Device]** → *Set Current Place:* **Away** *(or **Turn off**)*
- *(Optional — Linked Places like Work or School):* Add a routine *"If Member location = [Person] is at [Linked Place] → Set Current Place: **Work**"* (or **School**, **Gym**, **Errands**).

---

## Device Settings Reference
- **Arrival Delay (Minutes) (`0–10`, default `0`):** Waits *X* minutes before marking `Present` when switching to `Home` (prevents drive-by geofence triggers).
- **Departure Delay (Minutes) (`0–15`, default `0`):** Waits *X* minutes before marking `Not present` when leaving `Home` (cancels automatically if the person returns within the window).
- **Enable Household Occupancy Device (`true`/`false`, default `false`):** Creates the master **Household Occupancy** (`X of Y Home`) sensor.
- **Create Another Member Device (`true`/`false`):** Flip this toggle in Settings to spawn one new `Member Presence` device.

---

## Source Code
- **GitHub Repository:** [https://github.com/Wajo357/smartthings-virtual-presence](https://github.com/Wajo357/smartthings-virtual-presence)

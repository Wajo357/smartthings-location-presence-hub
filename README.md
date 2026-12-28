# Location Presence Hub for SmartThings (Edge Driver)

A lightweight, **100% local SmartThings Edge driver** that consolidates up to **10 members, guests, or Galaxy SmartTags** plus a master **Location Occupancy** (`X of Y Home`) sensor inside **one single SmartThings device**—saving device slots toward SmartThings' 300-device location cap while giving you full timestamped presence history, custom locations, and debounce delays.

> **Disclaimer:** This is an unofficial, independent community project and is not affiliated with, endorsed by, or supported by Samsung SmartThings.

---

## Key Features
- **All-in-One Multi-Member Hub (Saves Device Slots):** Tracks **1 to 10 members** (`Member 1`–`Member 10`) alongside a master **Location Occupancy** (`X of Y Home (Occupied / Empty)`) sensor inside **1 device**—dynamically hiding unused member slots based on your **Tracked Members (1–10)** setting. *(Need 11+ slots? Flip **Add Another Location Hub** in Settings to spawn an overflow hub.)*
- **Dedicated Presence Sensor Icon + Virtual Switch Compatibility:** Displays a proper `PresenceSensor` badge (`Present` / `Not present`) without power-switch clutter, while supporting standard `switch` (`On` / `Off`) actions on every member slot so you can drop it straight into existing virtual-switch routines as a 1-for-1 replacement.
- **6 Quick Presets + Unlimited Custom Free-Text Locations:** Pick from **Home (Present)**, **Work**, **School**, **Gym**, **Errands**, and **Away**—or pass **any custom place name** (e.g., `"Office"`, `"Daycare"`, `"Airport"`) from SmartThings Routines via **Set Custom Place Name**. Any location other than `"Home"` marks the member `Not present` (`Off`) and logs the exact place name in **History**.
- **Works With Phones & Galaxy SmartTags:** Link any member slot to a person's SmartThings Mobile Presence or a **Samsung Galaxy SmartTag / SmartTag2** (via Arrived/Left location or SmartTag button press routines).
- **Built-In Arrival & Departure Debounce Delays:** Set **Arrival Delay (0–10 min)** to block drive-by triggers and **Departure Delay (0–15 min)** to prevent false "Everyone Left" triggers from brief GPS drift or Wi-Fi sleep.
- **Live Time-at-Place Readout:** Shows how long each member has been at their current location (e.g., `Home • 3h 20m` or `Work • 45m`) right on the device screen.
- **Entry Announcements:** Marks each newly arrived member as **Entry Pending** for a configurable window. The main-component **Check Entry** control reports **Last Entry** as the arriving member slot, `Group` when multiple members are pending, or `None` when no eligible member is pending.
- **Occupancy Room Tile:** Keeps the main room-view tile showing `X of Y Home` while the additional entry controls remain available in detail view and Routines.
- **100% Local on Your SmartThings Hub:** Requires zero Raspberry Pi, external servers, or cloud bridges.

---

## Quick Setup Guide

### Step 1: Install the Edge Driver
1. Open the [**Wajo357 SmartThings Edge Drivers** invitation link](https://bestow-regional.api.smartthings.com/invite/WnlLK5ZN3B2K) and enroll your SmartThings Hub.
2. Select **Available Drivers** and install **Location Presence Hub** onto your hub.

### Step 2: Create & Configure Your Location Presence Hub
1. Open the **SmartThings** mobile app → tap **`+` (top-right) → Add device → Scan for nearby devices**.
2. A single device named **Location Presence Hub** will appear (check **No room assigned** or **Devices → ⋮ → Manage devices** if it doesn't pop up immediately). Future scans will never create duplicate devices.
3. Open **Location Presence Hub → Settings (⋮)** and set **Tracked Members (1–10)** to the exact number of people/SmartTags you want to display (the screen automatically adjusts to show only those slots).

### Step 3: Link Phones or Galaxy SmartTags via SmartThings Routines
Create two simple Routines for each tracked slot (`Member 1`–`Member 10`):
- **Arrive at Location:**
  - **If:** *Member location* → **[Person]** is at **[Location]** *(or **Galaxy SmartTag** arrives at **[Location]**)*
  - **Then:** **Location Presence Hub** → **[Member X]** → *Set Preset Place:* **Home (Present)** *(or **Turn on**)*
- **Leave Location:**
  - **If:** *Member location* → **[Person]** is away from **[Location]** *(or **Galaxy SmartTag** leaves **[Location]**)*
  - **Then:** **Location Presence Hub** → **[Member X]** → *Set Preset Place:* **Away** *(or **Turn off**)*
- *(Optional — Linked Places & Custom Locations):*
  - **If:** *Member location* → **[Person]** is at **[Linked Place]**
  - **Then:** **Location Presence Hub** → **[Member X]** → *Set Custom Place Name:* type any place name (e.g., `"Office"` or `"Soccer Field"`).

### Optional: Entry Announcements
Use one door Routine and one speaker Routine per member slot:
1. **Door opens:** run **Location Presence Hub** → main component → **Check Entry**.
2. **Speaker Routine:** when **Last Entry** equals that slot (for example, `Member 1`), play the corresponding person's message.
3. Ignore `Group` and `None` so simultaneous arrivals do not overlap or garble announcements.

`Entry Pending` turns On only when a tracked member transitions from a non-Home place to Home. It expires after the configured **Entry Pending Timeout** (default five minutes), clears when the member leaves, and can be toggled manually for testing. `Check Entry` clears all pending members after evaluating them. Member names can be customized in SmartThings; `Last Entry` uses stable slot values (`Member 1` through `Member 10`) so existing Routines are unaffected by renaming.

### Entry Capabilities
- `yellowdrum27443.entryPending`: per-member `On`/`Off` state and manual override command.
- `yellowdrum27443.entryCheck`: main-component one-shot **Check Entry** command.
- `yellowdrum27443.lastEntry`: main-component result containing `None`, `Group`, or `Member 1` through `Member 10`.

Capability definitions and presentations are included under [`capabilities/`](capabilities/).

---

## Device Settings Reference

| Setting | Range / Default | Description |
| :--- | :--- | :--- |
| **Tracked Members (1–10)** | `1–10` (default `2`) | Dynamically shows/hides Member slots on the card and sets the `Y` denominator in `X of Y Home`. |
| **Arrival Delay (Minutes)** | `0–10` (default `0`) | Waits *X* minutes before marking a member `Present` when arriving at Location. |
| **Departure Delay (Minutes)** | `0–15` (default `0`) | Waits *X* minutes before marking a member `Not present` when leaving Location. |
| **Entry Pending Timeout (Minutes)** | `1–60` (default `5`) | How long a newly arrived member remains eligible for a door-entry announcement. |
| **Add Another Location Hub** | `true`/`false` | Flip this toggle in Settings to spawn an additional 10-member Location Presence Hub if you need 11+ slots. |

---

## Source Code
- **GitHub Repository:** [https://github.com/Wajo357/smartthings-location-presence-hub](https://github.com/Wajo357/smartthings-location-presence-hub)

---

## License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details. Provided "as is", without warranty of any kind.

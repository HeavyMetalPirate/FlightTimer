# FlightTimer

A World of Warcraft addon for **WotLK 3.3.5a** that tracks and displays flight path durations and costs, so you always know how long your next gryphon ride will take.

---

## Features

### In-flight progress bar
While riding a flight path, a draggable progress bar shows the route name, a live countdown, and a colour-shifting fill from blue to green as you approach your destination. On first flight of a new route the bar shows elapsed time instead, since no duration is recorded yet.

<screenshot of the in-flight progress bar mid-flight showing "Stormwind, Elwynn → Ironforge, Dun Morogh, 1:23 remaining" with a partially filled bar>

---

### Flight master tooltips
Hover over any destination node in the flight master UI to see the recorded duration, live cost (reputation-discounted in real time), and hop count. If you have never flown that route before, the duration shows as "Unknown (not yet flown)". If the route has changed since your last flight (a new intermediate node was discovered), a warning is shown.

<screenshot of a taxi map node tooltip showing "FlightTimer / Duration: 2:14 / Cost: 45s / Hops: 2">

---

### Missing route indicator
Destination nodes you have never flown to from the current origin are highlighted with a red halo using the node's own icon texture. Nodes where the route has changed since your last recording show an amber halo. This makes it easy to see at a glance which routes still need to be flown once.

<screenshot of the flight master map with several nodes showing red halos and one showing amber, alongside clean nodes for known routes>

---

### Arrival messages
On landing, a chat message confirms where you arrived, how long the flight took, and what it cost. An optional flavour line adds a contextual quip — either destination-specific or based on the time of day.

<screenshot of the arrival chat message "Welcome to Ironforge! Flight time: 2:14 • Cost: 45s" followed by a flavour line>

---

### Route Browser (`/ft`)
Type `/ft` to open the Route Browser — a searchable, scrollable list of every recorded flight route, filterable by origin and destination. Each route shows per-faction data (Horde in red, Alliance in blue) including duration, cost, and the date it was last recorded.

<screenshot of the Route Browser window showing the Routes tab with several routes listed, filter boxes at the top, and the settings row at the bottom>

The **Flight Log** tab shows your personal flight history for any character on your account, with faction tag, route, duration, cost, and timestamp for each entry. Use the `<` and `>` buttons to browse between characters.

<screenshot of the Flight Log tab showing a list of recent flights with timestamps, and the character selector showing "Hugewitch-Realm" at the top>

---

### Minimap button
A draggable minimap button provides quick access to everything. Left-click opens the Route Browser. Right-click opens a dropdown with shortcuts to the browser, demo mode, toggles for arrival quips and debug mode, and an option to print session stats to chat. Hover over the button to see your current session stats without opening anything.

<screenshot of the minimap button right-click dropdown menu, and the hover tooltip showing session flights, airtime, and gold spent>

---

### Settings
The bottom of the Route Browser contains two rows of settings accessible at any time:

| Setting | Description |
|---|---|
| Debug mode | Prints internal diagnostic output to chat |
| Arrival quips | Enables the contextual funny message on landing |
| Demo bar | Shows the progress bar with fake data so you can drag it to your preferred position |
| Show missing | Toggles the red/amber halo overlay on the flight master map |
| Sound cue | Plays a sound at a configurable time before landing (10s / 30s / 60s) or on landing |

<screenshot of the settings rows at the bottom of the Route Browser showing both rows of controls including the sound threshold radio buttons>

---

### Session stats
Your current session stats are always visible by hovering the minimap button. To print them to chat, use `/ft stats` or the right-click dropdown.

```
FlightTimer — Session Stats
  Flights this session : 7
  Total airtime        : 14:32
  Spent (session)      : 2g 18s
  Spent (all-time)     : 47g 3s 22c
  Routes in DB         : 83  (51H / 41A)
```

---

## Installation

### Manual
1. Download and extract the `FlightTimer` folder.
2. Place it in `World of Warcraft\Interface\AddOns\`.
3. Log in and confirm the addon is enabled in the character select screen.

### GitAddonsManager
If you use [GitAddonsManager](https://woblight.gitlab.io/overview/gitaddonsmanager/) to manage your addons, add the repository URL and let the client clone it directly into your AddOns directory. Updates are then handled by the tool with a single click.

The addon starts recording immediately on first login. There is nothing to configure before your first flight — just fly routes and the data builds up automatically.

---

## Slash commands

| Command | Description |
|---|---|
| `/ft` | Open / close the Route Browser |
| `/ft stats` | Print session stats to chat |
| `/ft demo` | Toggle demo/config mode for the flight bar |
| `/ft route <from>\|<to>` | Print details for a specific route |
| `/ft delete <from>\|<to> [h/a]` | Delete a route (optionally Horde or Alliance only) |
| `/ft reset` | Wipe all saved route data |
| `/ft status` | Show current in-flight state |
| `/ft debug` | Toggle debug output |
| `/ft help` | Print command list |

---

## How data is stored

Route durations and costs are stored **globally** — data recorded on your main character is immediately available on any alt. The addon always keeps the most recent measurement rather than averaging, because discovering a new intermediate flight master can shorten a route substantially and an average would be misleading.

Flight log entries and gold spend counters are stored **per character**, so the log tab shows each character's individual history and you can compare spend across alts.

All data persists across sessions via the `FlightTimerDB` SavedVariables file.

---

## Custom sounds

The sound cue uses built-in WoW sound IDs by default. To use your own sound file, place it **outside the addon folder** — for example:

```
World of Warcraft\Interface\Sounds\FlightTimer\myfile.wav
```

Using a path outside the addon folder means the file survives addon updates regardless of how you installed FlightTimer. If you place the file inside `Interface\AddOns\FlightTimer\Sounds\` instead, be aware that **GitAddonsManager and any other git-based update tool will delete or overwrite files not tracked by the repository** on each update, and you will need to re-add your sound file after every update.

To register your sound, open `UI.lua` and add an entry to the `UI.SOUNDS` table:

```lua
MySound = "Interface\\Sounds\\FlightTimer\\myfile.wav",
```

Then add `"MySound"` to the `soundNames` list in `RouteUI.lua`. Your chosen sound name is saved in `FlightTimerDB` (SavedVariables), so the selection persists across updates — only the file itself needs to be kept in place.

---

## Compatibility

- **Client:** WotLK 3.3.5a (Interface version 30300)
- **Factions:** Horde and Alliance data stored separately per route
- **Private servers:** Tested on 3.3.5a repacks. The addon detects flight start via a polling watcher rather than unreliable control-loss events, making it robust across different server implementations.
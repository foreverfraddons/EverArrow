# EverArrow

> **All rights reserved.** You may install EverArrow and use it for your own play. Copying, changing or reusing its code, designs, artwork or texts, or uploading it anywhere else, is not allowed without written permission. See [LICENSE](LICENSE). Parts made by others stay under their own licences, listed there.

One pathfinding arrow for every target, for WoW Forever. Put a pin on the map, track a quest, or let Questie, TomTom-style addons, Questicus or EyeKneed set one: EverArrow finds the way round walls and along known ground (ForeverDB's navmesh when installed), with flights, boats and your hearthstone, points an arrow, shows a heads up, draws the line on the world map and the minimap and marks the spot in the world. Its windows can be placed in EllesmereUI's Unlock Mode.

- `EverArrow/` - the addon (what goes in `Interface\AddOns\EverArrow`).
- Needs ForeverDB; ForeverDB_Nav (navmesh) is used when present.
- Keys (none is set; the game's Options > Keybindings > AddOns, a controller's buttons too): skip step, another way, stop / lead again, next waypoint, my waypoints, the see-through dungeon map.
- Your own waypoints: `/way [zone] 45.2 61.0 name` (when no other addon has `/way`, else `/eway`), `list`, `next`, `paste`, `clear`. Several at once; the nearest comes next.
- New here? A one-minute first walk shows how it works. `/everarrow guide` plays it again.
- Other commands: `/everarrow help`. Among them `wrong` (this way is wrong), `portals` (your party's mage), `ships`, `perf`.
- In ten languages: the steps, the bar, the settings and the chat lines (translated by machine). The dungeon maps are in English.

## Known limits

- The way on foot comes from ForeverDB's walking map. A few places are cut off on it (a crate, a ledge, a hole): there you are led to the ground beside it, or straight at it.
- Very long walks (thousands of yards without a flight) are led in stretches from zone to zone, partly in a straight line.
- Inside dungeons the game doesn't say where you are. EverArrow works it out from bosses, loot, doors and area names, so your place can lag behind.
- Eight WoW Forever dungeons have a map with their bosses but no walking map yet: no route is drawn inside them.
- A boat or zeppelin's time is known once somebody with EverArrow (you, your guild or your group) has ridden it. Its alarm rings only then.
- Flight paths are learned when you open a flight master's map. Until then no flight is planned from there.
- Nobody can see which portals a mage in your party has: you tick them.
- The warning before towns and high zones only warns, the way isn't changed. Guards on patrol outside a town aren't known.
- Guidelime, OpenXP, Dugi and Zygor are followed by what their own arrow shows. If one of them changes how it stores that, it stops being followed until EverArrow is updated.

- Public API: `EverArrow:SetTarget{ source, map, x, y | i, wx, wy, title, key, npcName, icon, data, priority, stay, quiet }`, `:ClearTarget(source)`, `:GetTarget()`, `:TargetInfo()`, `:Route(from, to)`, `:RegisterProvider(name, priority)`, `EverArrow.Points.Add / Lead / List`, `:RegisterCallback("TARGET_CHANGED" | "ARRIVED" | "STOPPED", fn)`, `:Resume()`, `EverArrow.HeadsUp:Suppress(owner, on)`, `EverArrow.Nav.WantRoads(key)`.

The author's dev tools (wall / zone / floor editors) are not part of this repository.

All rights Fatedfr. Data: ForeverDB (GPL-3.0, its own addon).

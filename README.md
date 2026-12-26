# EverArrow

> **All rights reserved.** You may install EverArrow and use it for your own play. Copying, changing or reusing its code, designs, artwork or texts, or uploading it anywhere else, is not allowed without written permission. See [LICENSE](LICENSE). Parts made by others stay under their own licences, listed there.

One pathfinding arrow for every target, for WoW Forever. Put a pin on the map, track a quest, or let Questie, TomTom-style addons, Questicus or EyeKneed set one: EverArrow finds the way round walls and along known ground (ForeverDB's navmesh when installed), with flights, boats and your hearthstone, points an arrow, shows a heads up, draws the line on the world map and the minimap and marks the spot in the world. Its windows can be placed in EllesmereUI's Unlock Mode.

- `EverArrow/` - the addon (what goes in `Interface\AddOns\EverArrow`).
- Needs ForeverDB; ForeverDB_Nav (navmesh) is used when present.
- Public API: `EverArrow:SetTarget{ source, map, x, y | i, wx, wy, title, key, npcName, icon, data, priority, stay, quiet }`, `:ClearTarget(source)`, `:GetTarget()`, `:TargetInfo()`, `:Route(from, to)`, `:RegisterProvider(name, priority)`, `:RegisterCallback("TARGET_CHANGED" | "ARRIVED" | "STOPPED", fn)`, `:Resume()`, `EverArrow.HeadsUp:Suppress(owner, on)`, `EverArrow.Nav.WantRoads(key)`.

The author's dev tools (wall / zone / floor editors) are not part of this repository.

All rights Fatedfr. Data: ForeverDB (GPL-3.0, its own addon).

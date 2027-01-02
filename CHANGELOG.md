# EverArrow

## Unreleased
- New: when your way goes through a town of the other faction, EverArrow asks whether you'd like to go around it, and says how much longer that is. Tick "Avoid all Alliance locations in future paths" (Horde, if you play Alliance) and it goes around them by itself from then on. You can change it in Settings > Getting there > "Enemy towns on the way".
- It doesn't ask when the town is where you're going, or when there is no other road.
- Ready for the game's 1.60.2 patch, and still works on 1.60.1. From 1.60.2 on the game no longer lets addons put a marker on a spot in the world, so EverArrow's own marker won't show there, and the light on your target only works on a visible name plate. The arrow, the lines on the maps and the steps stay as they are.
- "Here" over the person you're led to stands higher, clear of the game's own ! or ? and the tags of other addons.

## 0.6.135

- The first full release. The same as the 0.6.134 beta.

## 0.6.134 (beta)

- **The marker in the world reads the same for every quest:** the quest's name on top, and what it asks for (the creature, the item, the place) under it. Nothing known to ask for: just the quest's name, no more "Objectives".
- **A quest's place says what to do there.** Under "Valuable Vantages" the marker now names the vial ("Western vial placed") instead of "Objectives". The same for other quests that count by a place, wherever it's certain which line of the quest log it is.

## 0.6.130 (beta)

- **No more "Credit - ..." on a quest's place.** Some quests count through an invisible helper of the game's, and its internal name was shown. Now it's just the quest's name.
- Fixed: such a place was passed over from 40 yards away ("nobody here") when enemy name plates are on and EverArrow follows the quest by itself. It leads all the way there now.
- **Roads or shortest way: "Remember my choice".** Tick the box in the question and your answer counts from now on, without being asked again. Settings > Getting there changes it.
- Gathering along the way: picking something else in the middle of a bend past a herb or ore (a place in EyeKneed, say) leads there at once.
- **Fixed: stuck on a dock.** After a click on a dock in the timetable, a place picked in EyeKneed (or a quest, a pin, another waypoint) didn't take over. What you pick last leads now.
- Fixed: reaching such a dock ticked off a waypoint of your own `/way` list.
- **Public Transportation is part of the first walk:** a page of its own, where you pick the button's place (minimap, screen or no button) and see it at once. Skipped the walk, or took it before? A small card asks at the first dock.
- **New icons in Public Transportation:** gear, close, zeppelin, boat and tram, drawn anew and smooth at every size.
- On the timetable the line no longer runs across the ships, and zeppelins fly nose first.

## 0.6.125 (beta)

- **New: Public Transportation.** A button, on the screen or on the minimap, that shows where every boat, zeppelin and the Deeprun Tram is and when it comes and leaves. Point at it for the timetable, click to keep it open, click a dock to be led there. At a dock and on board the button counts down by itself. Off at first: Settings > Public Transportation, or `/everarrow transport`.
- Most times are there without riding first, worked out from the server's clock ("~"). One ride makes that ship exact, for you and your guild.
- Ship times you learned are kept now. On WoW: Forever they were lost, because its realms have no name.
- **Blackrock Depths leads to the real portal:** over the chain to the middle, down through the tomb and the second chain, and through the quarry. It used to lead out of the mountain, to its outer gate or onto the hill above the portal. The same for Molten Core and Blackwing Lair.
- **Portals under the ground:** the arrow knows how deep the entrances of the old dungeons lie, so it no longer leads onto the hill or roof above them. Gnomeregan goes down the lift, the Stockade to its door.
- **Wailing Caverns** has a way in: through the skull's mouth, down the cave, round the broken ramp's hole and on to the portal.
- **Deadmines:** through the hideout, down its stairs and through the mine to the portal. It used to end on the hill above.
- In caves the arrow no longer hangs on a corner you're standing on.
- A few ways across the ground are a little better: places where the ground goes on from one piece of the map to the next were taken for walls.

## 0.6.121 (beta)

- **Blackrock Spire: up the chain.** The arrow takes the shortcut now: up the chain, along the ledge and down onto the balcony, and tells you where to jump. 174 yards from the ring road instead of 442.
- **Upper Blackrock Spire** leads to the real portal, the one Lower and Upper share, and no longer to the mountain's outer gate.
- Inside Blackrock Mountain the arrow no longer takes the mountain's outer slopes for your floor after a /reload.
- **City of Dalaran has its floors:** the Violet Hold's cells, the Underbelly, the city and the Purple Parlor, each on a map of its own. Up and Down go through them.
- **It knows which one you are on,** by the area the game names, whether you are indoors, and the boss you fight. The map changes floor with you.
- The three ways between the sewers and the city are marked. Click one to see the floor it leads to.
- Each boss says which part he is in, as far as the published guides agree.

## 0.6.118 (beta): first release on CurseForge

One arrow for everything you track in WoW: Forever, and it finds the real way there.

**New in this version**
- **A first walk for new players.** Follow the arrow once, see what its buttons do, pick how it looks. It takes about a minute and can be skipped.
- **Tips when they matter.** Flights, hearthstone, ships, stairs, herbs, roads and dungeon maps are each explained with one question, the first time they come up. Never in a fight, never two in a row.
- **One setup at a time.** If another addon is still setting itself up, EverArrow waits until it is done.
- **Settings > Guide and tips:** play the walk again, turn tips on or off, or open any of them. Also `/everarrow guide`.
- The question about staying on the roads has the same look as everything else.
- Maps for eight more dungeons, and every dungeon map checked again.

**Good to know**
- Needs ForeverDB. The CurseForge app installs it for you.
- Eight of WoW: Forever's own dungeons have a map with their bosses, but no route is drawn inside them yet.
- Used EverArrow before? Your settings stay as they are, and the first walk doesn't start by itself.

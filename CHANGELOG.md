# Gear Autopilot

## 0.5.4

- Two-handers for players who wear one weapon (priests, mages, warlocks, druids, shamans...): when you already wear GearQuest's #1 one-hander, the best two-hander is now suggested if it is worth more than your main hand and off hand together.
  - GearQuest ranks a caster's one-hander together with the best off-hand. With "hide lower ranks", its two-handers then drop out of the Weapons list even when you don't have that off-hand yet. Gear Autopilot now looks for them in GearQuest's full weapon list.
  - Two-handers your GearQuest filters hide are left out, like before.
- Random-suffix items ("of the Owl"): when the game gives no stats for the suffix of the link built from GearQuest, they are now taken from GearQuest's suffix text ("+4-5 Intellect, +4-5 Spirit"), at the low end of the range. Before, such an item was worth 0 points and never suggested (Buccaneer's Orb for a priest).
- `/autopilot mains` (or `hands`): shows how the off hand and two-handers were worked out, item by item, to report a problem.

## 0.5.3

- Quest chain guide: quests needed before the first step are now added in front of it, from QuestieDB.
  - GearQuest's chain sometimes starts too late. For Relic Hunter Belt it started at "The Absent Minded Prospector" from Prospector Remtravel, who only gives it once the earlier quest of the same name (from Archaeologist Hollee in Auberdine) is done. The guide now starts with Hollee.
  - Optional lead-in quests are left out (here, "Trouble In Darkshore?"). When any one of several quests will do, none is added rather than guessing.
  - The quest chain level check counts these quests too.
- Without QuestieDB, nothing changes.

## 0.5.2

- Professions: items that need a profession to be worn ("Requires Engineering (100)", like Flying Tiger Goggles) are no longer suggested when that profession is not one of yours, even when they bind when equipped.
  - Gathering professions (Mining, Herbalism...) are not in the Professions window: for them, the ones this character knows count.
  - "Why not GearQuest's #1?" says when an item was skipped for this.

## 0.5.1

- Fixes 0.5.0, which did not load at all (too many local variables in the file for the game's Lua). Nothing else changes.

## 0.5.0

- Drop chances from AtlasLoot Forever (optional):
  - in the description, for the recommended item: "Drop chance: 3.9% (Rhahk'Zor)";
  - in the quest chain guide, after each name on the "Dropped by" lines.
- Gear Autopilot loads AtlasLoot's Dungeons and Raids module for this when needed. Without AtlasLoot, or when it has no drop chance for the item (most new Forever dungeons, most normal creatures), no number is shown. CurseForge lists AtlasLoot Classic Forever as an optional dependency.
- Professions: crafted items that bind when picked up are no longer suggested when they come from a profession you don't have.
  - By default, the professions this character knows (read by GearQuest). They update when you learn or drop one.
  - **Professions** button in the title bar (or `/autopilot professions`): untick "automatic" to pick them yourself, for example a profession you plan to learn. The choice is kept per character.
  - "Why not GearQuest's #1?" says when an item was skipped for this.

## 0.4.2

- CurseForge lists GearQuest Forever as a required dependency again (0.4.1 only listed the optional ones).

## 0.4.1

- Questie and TomTom are now listed as optional dependencies (Forever Dungeon Journal too, in the addon list). Gear Autopilot still works without them:
  - Questie (with QuestieDB): who gives and takes each quest, who drops the items, coordinates, the Arrow and Map buttons, dungeon entrances, and the quest chain level check.
  - TomTom: the direction arrow (without it, the Arrow button puts a pin on the game map).
  - Forever Dungeon Journal: the dungeon level range.

## 0.4.0

- Items from a quest chain: two new sections under the points box.
  - DO THIS NOW: the one thing to do right now, with who to see or kill and where (zone and coordinates). It follows your progress by itself: item to loot, item to right-click, quest to accept, objectives left (from your quest log), quest to turn in, reward to choose. Dungeon quests say which dungeon, its levels, and where its entrance is.
  - HOW TO GET IT: every step of the chain, ticked when done, with an arrow on the current one.
  - Arrow button: points TomTom at the place of the step, or puts a pin on the map without TomTom.
  - Map button: opens the world map on the zone of the step, with a pin on the place (not during combat).
  - Both buttons only show when the step has a place on a map (for a dungeon, its entrance).
- Needs QuestieDB (installed with Questie) for who gives the quests and where they are; Questie for the arrow and dungeon entrances; Forever Dungeon Journal for dungeon levels. Without them the steps stay simpler.
- The quest chain lines of GearQuest's description are no longer repeated below.

## 0.3.1

- New points calculation, the same as GearQuest's ranking (its catalogue rules and your spec's weights), from the stats the game gives for the item. GearQuest's live score, used until now, had several errors:
  - mana and health per 5 sec gave 0 (Shard of the Splithooves, Theka's Last Breath... were never picked);
  - crit and hit chance counted as rating with a per-percent weight: 14 and 10 times too many points (Cleansed Vilebranch Icon: +44.7 instead of 12.85);
  - dodge, parry, block, defense and resistances gave 0.
- Defense is counted in defense points, as the game gives it and as GearQuest scores it (it was divided by 1.5).
- The GAIN section shows, on the right of each stat gained or lost, the points it brings or costs; the column adds up to the gain. It also shows the percent next to a rating (+7 Critical Strike Rating (0.5 %)).
- `/autopilot status` lists the stats the game gave that Gear Autopilot does not know yet.
- Quest chains: an item is skipped while a quest of its chain needs a higher level than yours (Shard of the Splithooves: Heroes of Old needs level 45, but Petty Squabbles, the first quest, needs level 50). Needs QuestieDB (installed with Questie). `/autopilot status` says whether it is found.
- When the objective is not GearQuest's #1, the window says why, item by item: removed, already worn, quest chain level, no better than what you wear, objective of the other ring or trinket place, two-hander against two weapons.

## 0.3.0

- English interface. French is used when GearQuest Forever (or the game) is in French.
- Works in the background: the minimap icon tooltip always shows your main objective.
- Chat alert and a glowing minimap icon when your main objective changes (`/autopilot alerts` to turn the alert off).
- Item tooltips show the points you would gain by equipping the item (`/autopilot tooltip` to turn it off).
- The window remembers where you put it (`/autopilot reset` to bring it back).
- Minimap icon through LibDBIcon when another addon loads it (minimap button bags, ElvUI...), plus a LibDataBroker feed for info bars.
- Right-click the minimap icon: open the main objective in GearQuest.
- Warns once if a GearQuest update removed a function Gear Autopilot uses. `/autopilot status` shows versions and errors, for bug reports.
- `/obj` removed (too short, could clash with other addons). Use `/autopilot`, `/gearautopilot` or `/objectif`.

## 0.2.5 – 0.2.6

- Rings, trinkets and dual-wield weapons: each of the two places gets its own objective.
- Remove button (same as Remove in GearQuest).

# Gear Autopilot

## 0.8.0

- **Start a dungeon's quest route from the window.** When your objective comes from a dungeon and you still have at least one of its quests to pick up, the DUNGEON part has a new button, **Start the quest route**. It starts the route of Dungeon Journal: its arrow leads you to each quest, then to the dungeon.
  - The button shows how many quests there are to pick up; hover it to see their names.
  - While the route is on, the same button stops it. Dungeon Journal follows one route at a time: starting a new one replaces the other.
  - No button when there is nothing to pick up before going in: quests already taken or done, or your level or reputation is too low.
  - Needs a recent Forever Dungeon Journal.

## 0.7.1

- **Armor type no longer changes the points.** GearQuest counts the stats of lighter armor for less (cloth × 0.18 and mail × 0.55 for a Protection paladin), and Gear Autopilot did the same: Mastrogonde's Sinister Gown (cloth) against Splintsteel Armor (mail) could show "+5 Spirit" and "-0.2 pts". Now a stat is worth the same on cloth, leather, mail and plate. The armor value itself still counts, with its own weight. Points can therefore differ from GearQuest's.
- **Armor: the best of GearQuest's first items is suggested, not always its #1.** For head, shoulders, chest, wrists, hands, waist, legs and feet, the first 10 items GearQuest offers are compared by points, without the armor type, and the best one becomes the objective. Items GearQuest ranks below the one you wear count too, even with "hide lower ranks" on. Your other GearQuest filters and the items you removed are respected.
  - When the objective is not GearQuest's #1, the window says why for each item ranked above it.
- **Special effects now count in the points.** "Chance on hit" and "Use" effects are estimated with GearQuest's own rules, for the item suggested and for the one you wear. The Chief's Enforcer ("Chance on hit: Deal 294 Physical damage") was below Limb Cleaver; for an Enhancement shaman its effect is worth about 176 points, so it now comes well ahead, like in GearQuest.
  - The effect has its own line, "Special effect (estimate)", in item tooltips and in the GAIN part. It is an estimate: when the text gives no rate, GearQuest counts 2 triggers per minute. Stuns count for nothing.
  - The effect of the item you wear has its own line too, as points lost: Kang the Decapitator +300 pts, The Chief's Enforcer -176.4 pts.
- Attack power against some creatures ("+9 Attack Power against Humanoids") now counts for a third of attack power with every spec, like in GearQuest. Before, it only counted with custom specs.
- **The random suffix of the item you wear counts again.** Forever stores the suffix ("of Strength") in a new place in the item link, and Gear Autopilot only looked at the old one: Righteous Spaulders of Strength counted as if it had no stats, so Kaylari Shoulders showed its full "+11 Strength" as a gain. The same goes for items with a suffix you hover, in your bags or elsewhere.
- **Items with a random suffix are suggested with the stats of their suffix.** GearQuest has no number for about two suffixes out of three; when it could not find one, Gear Autopilot counted the item without its suffix, so it was almost never suggested. The stats now come from GearQuest's catalogue, by the name of the suffix ("of the Bear"), at the top of the range like in GearQuest.
- **Item tooltips now show points on every piece of gear.** Before, nothing showed for an item you wear, or when the game's tooltip had red text.
  - **Item you wear**: its points for your spec, then each stat with its weight. An item without any counted stat, like Carrot on a Stick, shows 0 pts and says so.
  - **Item you don't wear**: the comparison with what you wear, as before. If the game's tooltip has red text (wrong class, armor type...), a line warns you that you may not be able to use it.
  - A shield or off-hand is now compared too when you wear a two-hander.
  - Shirts, tabards, bags and ammo have no points: nothing shows for them.
- The settings are the same two boxes in Esc > Options > AddOns > Gear Autopilot, renamed "Points in item tooltips" and "Show how the points are calculated".
- Fixed: with dual wield and a two-hander equipped, the tooltip of a one-hander compared it to an empty left hand, so it showed all its points as a gain.

## 0.7.0

- **Dungeon quest chains with quests outside now wait for the recommended level.** Engraved Band ends in Blackmaw Hold, but its chain starts with level 53-55 quests in Azshara: it was suggested at level 49. It now waits for the level GearQuest recommends (58), like any quest outside a dungeon.
  - Once the outside quests are done, the item is suggested again. Optional quests and quests where you only talk to someone don't count. Needs QuestieDB (installed with Questie).
  - To see these items anyway, untick "Hide too hard quests outside dungeons" in Esc > Options > AddOns > Gear Autopilot.
- **Quest chains show the reputation you need.** When a quest is only offered from a certain reputation, the chain has a new step before "Take", and DO THIS NOW tells you the rank to reach, your current rank and the points to go. It updates as you gain reputation.
  - "Report to Rageroar" (Engraved Band, Azshara) needs Neutral with Timbermaw Hold. The window also names the repeatable quest that gives this reputation: "Legashi Horns", from Ekkal.
  - For other quests, the requirement comes from QuestieDB (installed with Questie), when it knows it.
- **Item tooltips show how the gain is calculated.** Hover an item: under the points gained or lost, you now see the points of this item, the points of what you wear in its place, then each stat gained or lost with its weight for your spec ("+10 Intellect × 0.32", "+3.2 pts").
  - To keep only the total, untick "Show how the gain is calculated" in Esc > Options > AddOns > Gear Autopilot.
- An item worth 0 points for your spec now shows the points you would lose. Before, its tooltip showed nothing.

## 0.6.0

- **Dungeon part in the window, with Dungeon Journal.** When your objective drops from a boss in a dungeon or a raid, or the current quest step is done in one, a new DUNGEON part shows below the description: the dungeon and its levels, the boss that drops the item, and how to get in ("Dungeon entrance north of Pyrewood Village"). It has two buttons:
  - **Location**: the world map opens on the dungeon entrance, with Dungeon Journal's pin and arrow. The same as "Show Location" in Dungeon Journal.
  - **Journal**: Dungeon Journal opens on the boss that drops the item (or on the quest that gives it, or on the dungeon page).
  - Needs Forever Dungeon Journal. Without it, the part does not show.
- The **Arrow** and **Map** buttons of a quest step done in a dungeon now also work when Questie does not know the dungeon entrance (the new Forever dungeons): they use the entrance from Dungeon Journal.

## 0.5.9

- **Points now come from GearQuest's own item stats.** Gear Autopilot read the stats the game gives and had to know each stat's name: a stat it did not know counted 0. Staff of the Shade (+37 Shadow spell damage) was worth 1.5 points to a Shadow priest instead of about 37, so the two-hander always lost to a one-hander and an off-hand. Now each item's stats are read in the catalogue GearQuest ranks its lists with: every stat GearQuest counts, Gear Autopilot counts too, and both add-ons give an item the same points (procs aside).
  - The catalogue is "GearQuest Forever: Item Stats", installed with GearQuest. Keep it on in the AddOns list of the character screen. If it is off, the window says so.
  - Random suffixes ("of the Owl") of an objective count like in GearQuest: the top of the range. Before, Gear Autopilot took the bottom. For the item you wear, its real roll counts.
  - An item missing from the catalogue still uses the game's stats. Spell damage of one school (Shadow, Fire, Frost, Nature, Arcane, Holy) and resistances now count there too.
  - If the game gives a stat Gear Autopilot does not know, the window now says which one, under the item, and points to the speech bubble to tell the author. Before, it only showed in the bug report.
- **Two-hander or one-hander + off-hand, not both.** For a class that does not wear two weapons, the window could suggest a two-hander and an off-hand at the same time. Now the two-hander is compared to the one-hander and the off-hand together, and only the best choice stays. The GAIN part says why, with the points of each choice.
- In the GAIN lines, critical strike, hit, dodge and the like show as a percentage ("+1 % Critical strike").

## 0.5.8

- **Feedback**: a bug, a wrong suggestion, an idea? Click the new speech bubble at the top of the window (next to **Options**), or "Give my feedback or report a bug" in Esc > Options > AddOns > Gear Autopilot. A window opens with:
  - a link to the CurseForge comments, and a GitHub link that opens an issue with the report already filled in. Click a link, Ctrl+C, then paste it in your web browser.
  - a report ready to paste: versions of the game, Gear Autopilot, GearQuest and the add-ons that help it (Questie, TomTom, AtlasLoot...), your level, race and class, your main objective, your settings and the errors. Nothing personal: no character name, no realm.
  - "Copied!" shows when you press Ctrl+C.
- Errors of Gear Autopilot itself are now kept for this report, not only the GearQuest calls that fail. The first one shows a message in the chat that points to the speech bubble.
- "Show versions and errors in the chat" is replaced by this window in the options panel (the `/autopilot status` shortcut still prints them in the chat). Shortcut: `/autopilot feedback`.

## 0.5.6

- Options panel: Esc > Options > AddOns > Gear Autopilot, or the new **Options** button at the top left of the window. Every setting is there, no command to remember:
  - "Hide too hard quests outside dungeons" (added in 0.5.5)
  - "Upgrade alerts", "Gain in item tooltips" and "Minimap icon", which only had chat commands before
  - buttons to open the window, choose your professions, put the window back in the middle, and show versions and errors in the chat to report a bug
  - Messages that told you to type a command now point to this panel.
- Quest rewards that GearQuest knows only by the quest's name now get the full step-by-step guide. Before, Gravestone Scepter only said "Reward from the quest 'Blackfathom Villainy'" with a map point in Darnassus, but that quest is not given there: Argent Guard Thaelrid gives it inside Blackfathom Deeps.
  - The quest is found in QuestieDB from the item itself, for your faction: Blackfathom Villainy is a different quest for the Alliance and for the Horde. When it cannot tell which one, nothing changes.
  - These items now also wait until you reach the level the quest asks for, like the other quest chains.
- Optional lead-in quests now show in the guide, marked "(optional)". For Blackfathom Villainy: "Optional: accept "In Search of Thaelrid" from Dawnwatcher Shaedlass.", then "It leads to "Blackfathom Villainy": turn it in before you accept that quest." and "You can also skip it and accept "Blackfathom Villainy" from Argent Guard Thaelrid."
  - Only when a single lead-in is open to your race and class. Once you have taken the next quest, the lead-in is ticked.
  - Their level does not count to decide whether a chain is too high for you.
  - Needs QuestieDB (installed with Questie), like the rest of the guide.
- The steps of the guide now have one line per action, with a label in front: "Take", "Do", "Turn in", then "Choose" for the reward ("Get" for an item that starts a quest). Each line is ticked on its own. For Gravestone Scepter:
  1. Take: In Search of Thaelrid (optional) – Dawnwatcher Shaedlass
  2. Turn in: In Search of Thaelrid (optional) – Argent Guard Thaelrid
  3. Take: Blackfathom Villainy – Argent Guard Thaelrid
  4. Do: Blackfathom Villainy – dungeon Blackfathom Deeps (24-32)
  5. Turn in: Blackfathom Villainy – Dawnwatcher Selgorm
  6. Choose: Gravestone Scepter
  - No "Do" line for a quest that only asks you to talk to someone.

## 0.5.5

- Rare dungeon bosses (Deathsworn Captain, Ironspine, Blind Hunter...): an item that only drops from rare creatures inside a dungeon now counts for a tenth of its gain, since the boss is only there about 1 run in 10. Its slot drops in the list of objectives, and another item can win a ring, trinket or weapon place.
  - When GearQuest's #1 for a slot comes from a rare boss, the next items of its list are compared too, down to the first one that does not, and the one worth the most wins. "Why not GearQuest's #1?" then says: "#1 Phantom Armor: rare boss, its gain counts ÷10: +1.2 pts, less than this item (+4.5 pts)."
  - The GAIN section says so and gives the full gain once worn: "Rare boss, in the dungeon about 1 time in 10: the gain counts ÷10 (+12.3 pts once worn)."
  - "Why not GearQuest's #1?" adds "(rare boss: gain ÷10)" to the gains it lists.
  - Rares from the open world, and items that also drop from a normal creature, are not divided. Needs QuestieDB (installed with Questie) to know the rank of the creatures; without it, nothing changes.
  - The gain shown in item tooltips stays the full gain.
- New option "Hide too hard quests outside dungeons", on by default. A quest reward waits until you are 4 levels under the item's level, like GearQuest's "Manageable Quests", but quests done in a dungeon (in a group) are always suggested. With "Manageable Quests" off in GearQuest, Gravestone Scepter (Blackfathom Villainy, item level 29) is suggested from level 18, while a hard quest in the open world still waits.
  - "Why not GearQuest's #1?" says so: "#1 ...: quest outside a dungeon, too hard before level 25."
  - Checkbox in the options panel since 0.5.6 (also `/autopilot quests`).
  - GearQuest tells which quests enter a dungeon; when it cannot tell, the item is kept.
- Random suffix items now show their full name, as in GearQuest: "Ivycloth Cloak of Shadow Wrath" instead of "Ivycloth Cloak". The game only gives the base name, so the suffix comes from GearQuest. Also in the chat link, a shift-click on the objective, and "Replaces:" for a worn suffix item.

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

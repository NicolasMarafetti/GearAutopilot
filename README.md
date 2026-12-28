# Gear Autopilot

**Your next upgrade, already picked.**

GearQuest Forever tells you the best item for each slot. Gear Autopilot goes one step further: it compares GearQuest's top picks with what you are wearing, works out the real gain in points (item stats × your spec's stat weights in GearQuest), and shows the one upgrade worth the most.

## Features

- A window in the GearQuest style: the item, the stats you gain and lose, and where to get it
- **Quest chain guide**: for an item from a quest or a quest chain, what to do right now (who to see or kill, and where) and every step of the chain, ticked as you go, with **Arrow** (TomTom) and **Map** buttons. Optional lead-in quests are marked "(optional)", with the quest they lead to and who gives it if you skip them. When a quest needs a reputation, it is a step of its own, with your current rank and the points to go
- ◀ ▶ to browse the next upgrades, ranked by gain
- **Track**, **Remove** and **Open in GearQuest** buttons
- **Alerts**: when your main objective changes, a chat message and a glowing minimap icon
- **Item tooltips**: hover any piece of gear. If you don't wear it: the points you would gain (or lose, in red) by equipping it. If you wear it: its points. Both come with the calculation, stat by stat
- Minimap icon (LibDBIcon supported) and a LibDataBroker feed for info bars
- Follows GearQuest's Active list: items you removed in GearQuest are skipped
- Rings, trinkets and dual-wield weapons: each of the two places gets its own objective
- Two-handers are compared to a one-hander + off-hand pair: only the better choice is suggested, and the window says why
- **Armor**: the first 10 items GearQuest offers for the slot are compared by points, and the best one is suggested. Stats are worth the same on cloth, leather, mail and plate (GearQuest counts lighter armor for less)
- When the objective is not GearQuest's #1, the window explains why
- Skips items whose quest chain starts above your level (with QuestieDB, installed with Questie)
- **Too hard quests**: a reward from a quest outside a dungeon waits until you are 4 levels under the item's level; dungeon quests, done in a group, are suggested earlier, unless their chain still has quests to do outside (on by default, can be turned off in the options)
- **Professions**: crafted items that bind when picked up, and items that need a profession to be worn ("Requires Engineering (100)"), are only suggested for your professions (the ones this character knows, or the ones you pick)
- Drop chances of boss loot (with AtlasLoot Forever)
- **Dungeon part**: for a boss drop or a quest step in a dungeon, the dungeon, its levels, the boss and how to get in, with **Location** (the entrance on the world map, like "Show Location" in Dungeon Journal) and **Journal** (opens Dungeon Journal on the boss) buttons, and **Start the quest route** when you still have quests of this dungeon to pick up: Dungeon Journal's arrow leads you to each of them (with Forever Dungeon Journal)
- **Options panel**: every setting in Esc > Options > AddOns > Gear Autopilot, or with the **Options** button of the window
- **Feedback in two clicks**: the speech bubble at the top of the window gives you a link to paste in your browser and a report already written (versions, settings, errors; nothing personal)
- English and French

Item stats are read in GearQuest's own catalogue ("GearQuest Forever: Item Stats"), the one GearQuest ranks its lists with. The points can differ from GearQuest's for armor: GearQuest counts lighter armor for less, Gear Autopilot does not. Procs and "Use:" effects are estimated with GearQuest's rules (for example, 2 triggers per minute when the text gives no rate) and have their own line; the window says when an effect is worth no points. Mana and health per 5 sec are. If a stat is not counted, the window says so under the item.

## Options

Esc > Options > AddOns > Gear Autopilot, or the **Options** button at the top left of the window:

- Hide too hard quests outside dungeons (on by default)
- Upgrade alerts, points in item tooltips, show how the points are calculated, minimap icon
- Open the window, choose my professions, put the window back in the middle
- Give my feedback or report a bug (also the speech bubble at the top of the window)

Minimap icon: left-click opens the window, right-click opens the main objective in GearQuest.

### Chat shortcuts (optional)

Everything above is in the options panel; these are only shortcuts.

| Command | |
|---|---|
| `/autopilot` | open or close the window (also `/gearautopilot`, `/objectif`) |
| `/autopilot minimap` | hide or show the minimap icon |
| `/autopilot alerts` | turn the chat alert on or off |
| `/autopilot tooltip` | turn the tooltip gain on or off |
| `/autopilot quests` | hide or show too hard quests outside dungeons (also `/autopilot quetes`) |
| `/autopilot professions` | choose your professions (also `/autopilot metiers`, or the **Professions** button of the window) |
| `/autopilot reset` | put the window back in the middle |
| `/autopilot status` | versions and errors in the chat |
| `/autopilot feedback` | the feedback window (also `/autopilot avis`) |

## Requirements

[GearQuest Forever](https://www.curseforge.com/wow/addons/gearquest-forever), with "GearQuest Forever: Item Stats" turned on in the AddOns list (it comes with GearQuest). Not affiliated with GearQuest.

### Recommended (optional)

Gear Autopilot works without them; they make the quest chain guide more precise and add drop chances.

| Addon | Adds |
|---|---|
| [Questie](https://www.curseforge.com/wow/addons/questie) (with QuestieDB) | who gives and takes each quest, who drops the items, coordinates, the **Arrow** and **Map** buttons, dungeon entrances; also skips items whose quest chain starts above your level |
| [TomTom](https://www.curseforge.com/wow/addons/tomtom) | the direction arrow (without it, the Arrow button puts a pin on the game map) |
| Forever Dungeon Journal | the DUNGEON part of the window: levels, boss, how to get in, the **Location** button (the entrance on the world map, with its pin and arrow) and the **Journal** button (opens the boss page), the **Start the quest route** button (its arrow leads you to the quests to pick up before the dungeon); the dungeon entrance for the **Arrow** and **Map** buttons when Questie does not know it |
| [AtlasLoot Classic Forever](https://www.curseforge.com/wow/addons/atlasloot-forever) (with its Dungeons and Raids module) | boss drop chances, after the boss name and below the description (needs QuestieDB too, to know which creatures drop the item) |

## Feedback

A bug, a wrong suggestion, an idea? Every message is read.

- In game: click the **speech bubble** at the top of the Gear Autopilot window. Copy a link into your browser and paste the report that comes with it.
- Or directly: [comments on CurseForge](https://www.curseforge.com/wow/addons/gear-autopilot/comments) or [an issue on GitHub](https://github.com/NicolasMarafetti/GearAutopilot/issues/new).

Made for WoW: Forever.

---

**Français** : Gear Autopilot compare les premiers objets de GearQuest Forever à ce que tu portes, calcule le vrai gain en points et t'indique l'amélioration qui rapporte le plus. L'interface est en français quand GearQuest (ou le jeu) est en français.

Un bug, une idée ? Clique sur la **bulle** en haut de la fenêtre : un lien à coller dans ton navigateur et un rapport déjà écrit.

Seul GearQuest Forever est obligatoire. Add-ons recommandés (optionnels) : Questie (avec QuestieDB) et TomTom pour le guide des suites de quêtes (qui voir, où aller, flèche et carte), Forever Dungeon Journal pour les donjons (niveaux, boss, boutons **Lieu** pour l'entrée sur la carte et **Journal** pour ouvrir la page du boss, **Lancer la route des quêtes** pour aller prendre les quêtes du donjon), AtlasLoot Classic Forever pour les chances de drop des boss.

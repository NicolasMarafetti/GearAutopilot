# Gear Autopilot

**Your fastest path to your best gear: purchases, enchants, dungeons, PvP and quests, ranked by points per hour.**

GearQuest Forever tells you the best items for each slot. Gear Autopilot goes one step further: it works out the real gain in points of each one (item stats × your spec's stat weights in GearQuest) and the time it takes, then shows the dungeon, purchase, battleground or quest that gives the most **points per hour**.

## Features

- **A window that shows what matters at a glance**: your whole path on the left, the step you picked on the right. Each type of step has its color and icon: item you already have, purchase, enchantment, dungeon, raid, battleground, quest, reputation, crafting, rare monster, vendor
- For each step: its gain, its time, its points per hour, what it costs or your chances, then what to do, in order, and the stats you gain and lose
- **Points per hour**: every useful item of GearQuest's lists is compared, with its time (see below)
- **Dungeons and raids as a whole**: all their useful items are added up, wing by wing, with drop chances and your share of the loot
- **Enchantments, armor kits and arcanums**: objectives like the others, at their rank in points per hour. On an item you will replace, only if they pay for themselves before that; on an item you keep, the best one is always part of your final gear. What is already on your items is counted
- **PvP items**: which battleground to play for marks, then for honor, with this week's bonus and a tip for each
- **Quest chain guide**: for an item from a quest or a quest chain, what to do right now (who to see or kill, and where) and every step of the chain, ticked as you go, with **Arrow** (TomTom) and **Map** buttons. Optional lead-in quests are marked "(optional)", with the quest they lead to and who gives it if you skip them. When a quest needs a reputation, it is a step of its own, with your current rank and the points to go
- Click any step of the path to see it, or browse with the arrows at the bottom right
- **Track**, **Remove** and **Open in GearQuest** buttons
- **Alerts**: when your main objective changes, a chat message and a glowing minimap icon
- **Item tooltips**: hover any piece of gear. If you don't wear it: the points you would gain (or lose, in red) by equipping it. If you wear it: its points. Both come with the calculation, stat by stat
- Minimap icon (LibDBIcon supported) and a LibDataBroker feed for info bars
- Follows GearQuest's Active list: items you removed in GearQuest are skipped
- Rings, trinkets and dual-wield weapons: an item is compared to the weaker of the two you wear. A two-hander is compared to both hands
- Stats are worth the same on cloth, leather, mail and plate (GearQuest counts lighter armor for less)
- **Better, but slower**: the items worth more points for the same slot, with their time
- Skips items whose quest chain starts above your level (with QuestieDB, installed with Questie)
- **Too hard quests**: a reward from a quest outside a dungeon waits until you are 4 levels under the item's level; dungeon quests, done in a group, are suggested earlier, unless their chain still has quests to do outside (on by default, can be turned off in the options)
- **Professions**: crafted items that bind when picked up, and items that need a profession to be worn ("Requires Engineering (100)"), are only suggested for your professions (the ones this character knows, or the ones you pick)
- Drop chances of boss loot (with AtlasLoot Forever)
- **Dungeon part**: for a boss drop or a quest step in a dungeon, the dungeon, its levels, the boss and how to get in, with **Location** (the entrance on the world map, like "Show Location" in Dungeon Journal) and **Journal** (opens Dungeon Journal on the boss) buttons (with Forever Dungeon Journal)
- **Quests of a dungeon**: when the objective is a dungeon, **Start the quest route** is at the top of the window as long as something is left to do before you go in: Dungeon Journal's arrow leads you to each quest, then to the dungeon
- **Options panel**: every setting in Esc > Options > AddOns > Gear Autopilot, or with the **Options** button of the window
- **Feedback in two clicks**: the speech bubble at the top of the window gives you a link to paste in your browser and a report already written (versions, settings, errors; nothing personal)
- English and French

## How the time is estimated

| Source | Time |
|---|---|
| Dungeon, raid | the median of your finished runs in Forever Dungeon Journal + 10 min, otherwise 60 min (20 for a Scarlet Monastery wing, 3 h for Blackrock Depths, Barrow Deeps and Hyjal Summit). Your share of the loot is 50 % in dungeons, 33 % in Barrow Deeps, 20 % in Hyjal Summit and 10 % at Onyxia. A finished raid is hidden until the reset. With GearScore Forever, a raid is only suggested from a GearScore of 700 (Onyxia) or 750 (Barrow Deeps, Hyjal Summit) |
| Item in your bags or your bank | 1 min: you only have to equip it |
| Tier 1 piece | the raid until you win its token (55 % chance for the shoulders, one in three for the gloves...), then the dungeons of Loren Ravenlock's quest. With the token in your bags: those dungeons only. Set bonuses are not counted |
| Auction house | the lowest price in TradeSkillMaster ÷ the gold you earn per hour |
| Craft that binds when picked up, or that nobody sells | with the profession: the reputation asked by the pattern + (the price of the pattern + the materials) ÷ your gold per hour. Without it: the average sale price in your region (TradeSkillMaster) ÷ your gold per hour |
| Enchantment, armor kit, arcanum | the price of the materials you don't have ÷ your gold per hour, plus the time to gather what can't be bought and the quest of an arcanum. The enchanter's tip counts for 20 % of the price of the materials |
| Reputation | the points you still need ÷ an average per hour for each faction |
| PvP vendor | marks in the battleground asked, then honor in the one that gives the most this week |
| Tarnished Undermine Reals vendor (Booty Bay) | Reals still missing, from the best dungeons for you, each once a day |
| Quest outside dungeons | 15 min per quest left in the chain |
| Dungeon quest | the reward counts in full for its dungeon |
| Rare monster outside | one kill per hour ÷ drop chance |

These are estimates: the window says how reliable each one is. An item whose time is unknown is listed in the orange card at the top left, where you can enter its price or report it. A purchase never counts for less than 5 minutes.

Item stats are read in GearQuest's own catalogue ("GearQuest Forever: Item Stats"), the one GearQuest ranks its lists with. The points can differ from GearQuest's for armor: GearQuest counts lighter armor for less, Gear Autopilot does not. Procs and "Use:" effects have their own line. Those that deal damage are calculated from their text, the same way at every level: their damage per second × what 1 DPS is worth to your spec, with 2 triggers per minute when the text gives no rate. The others take the points of GearQuest's own list, or are estimated with its rules when they are not in it; the window says when an effect is worth no points. Mana and health per 5 sec are. If a stat is not counted, the window says so under the item.

One of GearQuest's weights is corrected: for an Enhancement shaman, 1 weapon DPS counts as 14 attack power (7.7 points instead of 18), because 14 attack power give 1 DPS. Damage procs and weapon damage enchantments follow. A weight you set yourself in a GearQuest custom spec is kept.

## Options

Esc > Options > AddOns > Gear Autopilot, or the **Options** button at the top of the window:

- Hide too hard quests outside dungeons (on by default)
- Points per hour: gold you earn per hour, share of the loot, dungeons done alone, durations of dungeons and quests, battleground with bonus honor
- Tell me at login when a recommended add-on is missing, and see the list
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

Gear Autopilot works without them, but its estimates are less precise. A window lists the missing ones at login; "Don't remind me again" hides it.

| Addon | Adds |
|---|---|
| [TradeSkillMaster](https://www.curseforge.com/wow/addons/tradeskill-master) (with its desktop app) | the price of items: without it, no purchase at the auction house is estimated, except at a price you enter |
| [Questie](https://www.curseforge.com/wow/addons/questie) (with QuestieDB) | who gives and takes each quest, who drops the items, coordinates, the **Arrow** and **Map** buttons, dungeon entrances; also skips items whose quest chain starts above your level |
| [TomTom](https://www.curseforge.com/wow/addons/tomtom) | the direction arrow (without it, the Arrow button puts a pin on the game map) |
| [DungeonJournal](https://www.curseforge.com/wow/addons/dungeonjournal) (Forever Dungeon Journal) | the real duration of your dungeons; the DUNGEON part of the window: levels, boss, how to get in, the **Location** button (the entrance on the world map, with its pin and arrow) and the **Journal** button (opens the boss page), the **Start the quest route** button (its arrow leads you to the quests to pick up before the dungeon); the dungeon entrance for the **Arrow** and **Map** buttons when Questie does not know it |
| [AtlasLoot Classic Forever](https://www.curseforge.com/wow/addons/atlasloot-forever) (with its Dungeons and Raids module) | boss drop chances, after the boss name and below the description (needs QuestieDB too, to know which creatures drop the item) |
| [GearScore Forever](https://www.curseforge.com/wow/addons/gearscore-forever) | your GearScore: Onyxia is not suggested below 700, Barrow Deeps and Hyjal Summit below 750 (without this addon, raids are suggested whatever your gear) |

## Feedback

A bug, a wrong suggestion, an idea? Every message is read.

- In game: click the **speech bubble** at the top of the Gear Autopilot window. Copy a link into your browser and paste the report that comes with it.
- Or directly: [comments on CurseForge](https://www.curseforge.com/wow/addons/gear-autopilot/comments) or [an issue on GitHub](https://github.com/NicolasMarafetti/GearAutopilot/issues/new).

Made for WoW: Forever.

---

**Français** : Gear Autopilot calcule le gain en points de chaque objet utile de GearQuest Forever et le temps qu'il demande, puis t'indique quoi faire : le donjon, l'achat, le champ de bataille ou la quête qui rapporte le plus de points par heure. L'interface est en français quand GearQuest (ou le jeu) est en français.

Un bug, une idée ? Clique sur la **bulle** en haut de la fenêtre : un lien à coller dans ton navigateur et un rapport déjà écrit.

Seul GearQuest Forever est obligatoire. Add-ons recommandés (optionnels) : TradeSkillMaster pour les prix, Questie (avec QuestieDB) et TomTom pour le guide des suites de quêtes (qui voir, où aller, flèche et carte), Forever Dungeon Journal pour les donjons (durée réelle, niveaux, boss, boutons **Lieu** pour l'entrée sur la carte et **Journal** pour ouvrir la page du boss, **Lancer la route des quêtes** pour aller prendre les quêtes du donjon), AtlasLoot Classic Forever pour les chances de drop des boss, GearScore Forever pour ne proposer les raids qu'avec un GearScore suffisant (700 pour Onyxia, 750 pour Barrow Deeps et Hyjal Summit).

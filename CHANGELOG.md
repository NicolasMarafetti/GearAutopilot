# Gear Autopilot

## 1.0.9

- **Tier 1 pieces now have a realistic time**, for every class. They come from a token ("Corrupted Pauldrons of the Harbinger"...) that Loren Ravenlock trades for the piece, but Gear Autopilot counted them as ordinary raid drops.
  - The token's own drop chance is used: about 60% for the helm, 55% for the shoulders, 53% for the boots, one in three for the gloves and leggings, instead of 10% for all. With your share of the loot, the shoulders take about 10 weeks instead of 50. The chest has no recorded rate yet: it uses that of the other Hyjal Summit tokens.
  - Loren's quest is counted and explained: where to take it, and the dungeons to run for it (both sides of Stratholme for the shoulders).
  - **Once the token is in your bags, you are sent to the dungeons of its quest**, no longer to the raid. Quest items you already have are taken into account.
  - The gloves and leggings now warn you that their boss is behind the locked door of Barrow Deeps.
  - Set bonuses are still not counted.

## 1.0.8

- **Raids are no longer suggested before your gear is ready**: a GearScore of 700 for Onyxia, 750 for Barrow Deeps and Hyjal Summit. Until then, your path and your final gear are made of items you can get elsewhere. As soon as you reach the score, the raid's items come back by themselves.
  - The game itself asks for no GearScore: these are recommended scores.
  - The rings of The Watchers wait too, since their reputation is earned in Barrow Deeps.
  - Your GearScore is read from [GearScore Forever](https://www.curseforge.com/wow/addons/gearscore-forever), a new optional addon, added to the list of recommended addons. Without it, raids are suggested as before.

## 1.0.7

- **The cost of the enchantment is now announced with the item.** A cheap necklace could be suggested for 7 gold, followed by a 22 gold enchantment you only discovered afterwards. The item's page now says which enchantment comes next, its price, and the total.
- **Replacing an enchanted item is no longer seen as free.** Its enchantment is lost, so Gear Autopilot now counts the cost of a similar one on the new item, or the points you lose if it is not worth paying again. Small upgrades over an enchanted item drop in the ranking, or are no longer suggested as a temporary step.
- **Items that are not in the game yet are no longer suggested, nor listed in "Items to fill in".** They will come back in an update, once they can be obtained.
  - Rewards of quests whose phase is not open: Drudge Boots and Drake Tooth Necklace (The Nightmare Manifests), Band of Icy Depths and Darkwater Robes (The Wrath of Neptulon), Ocean's Breeze (A Hero's Reward). Band of Icy Depths and Darkwater Robes even had a time, as if their two quests could be done today.
  - Band of the Better Half: nobody has found it yet.
  - Abyssal War Beads: the Abyssal Council of Silithus is not open.
  - Test items left in the game's data.
  - Items that exist but have no known time or price are still listed.

## 1.0.6

- **The Tier 0.5 armor now has a time estimate**, for every class: The Five Thunders, Feralheart, Heroism, Darkmantle... and Falrin's rewards (Beads of Ogre Might). These items were listed as "without a time estimate". The time counts what is left of the quest chain: the Tier 0 pieces you don't have, the materials, the gold to pay, the dungeons and the other quests.
  - The Hallowed Brazier's price is unknown, so only its reputation (Honored with the Argent Dawn) is counted.
- **Alliance shamans see their own Tier 0.5 quests.** GearQuest only has the Horde ones for shamans, so Gear Autopilot sent them to Mokvar, in Orgrimmar.
- **Darkmoon Faire prizes paid in tickets have a time too** (Amulet and Orb of the Darkmoon): the cheapest turn-in at the auction house, minus the tickets you already have. The wait for the next Faire is not counted.

## 1.0.5

- **The rewards of the Head of Onyxia are no longer counted as rare drops.** The head drops every time, but Dragonslayer's Signet and Onyxia Tooth Pendant were given a 10% drop chance, so they looked 10 times too long to get. Only your share of the loot (10% at Onyxia) counts now, and only one of these rewards, since the quest makes you choose.
- A quest reward you are not sure to get now shows its chance, instead of "quest".

## 1.0.4

- **Items sold for Tarnished Undermine Reals no longer show a made-up gold price.** Howler's Furs costs 75 Reals at Pix Xizzix, but Gear Autopilot showed 15 gold and 22 minutes: it mistook the currency for an item with the same number, sold at the auction house. This changes about 35 belts, cloaks, rings, trinkets and relics. The window now shows the price in Reals, how many you are missing, the best dungeons to collect them, and a realistic time: each boss gives Reals once a day, so it counts your own run durations and the hours you play per week.
- Plain stats ("Improves your chance to hit by 1%") are no longer listed as a "special effect not counted in the points". They were always counted, on their own line.

## 1.0.3

- Bonus damage that only works in some areas ("In Snowy areas, also deals an additional 1 to 167 Fire damage") is no longer counted all the time. This only changes Yjn'raathma, Sword of the Still Wind: its effect was worth twice too much.

## 1.0.2

- **Damage effects are no longer almost ignored before level 60.** GearQuest's list has two notes per effect, one for levels 1-59 and one for level 60, and the first one is far too low: Brain Hacker ("dealing 200 to 300 Physical damage") was worth 4 pts until level 59. Gear Autopilot now calculates damage effects itself, from their text: damage per second × what 1 DPS is worth to your spec. Brain Hacker is worth about 64 pts to an Enhancement shaman, at every level. This changes the points of many weapons, and of some trinkets, for every spec that fights with a weapon.
- **Damage effects are read in full.**
  - Direct damage and the damage over time that follows are added up (Fiery War Axe, Taran Icebreaker).
  - Repeated damage counts every tick ("42 Nature damage every 3 sec for 12 sec" is 168).
  - "Heals wielder of 78 damage" no longer counts as damage.
  - Effects triggered by your spells no longer count as if your weapon hits triggered them.
- Level 60 items have their effect counted before level 60 too, instead of 0.
- When the text gives no rate, 2 triggers per minute are assumed, as in GearQuest: these points are still an estimate. An effect that hits several enemies counts for one.

## 1.0.1

- **Special effects count again with GearQuest 1.6.1.** GearQuest now has its own list of points for about 600 effects, and Gear Autopilot counted all of them as 0: Heart of Wyrmthalak ("chance to deal 112 to 168 Fire damage") was worth 0.3 pts, so weaker trinkets were suggested in its place. Gear Autopilot now reads this list. For an Enhancement shaman, damage effects keep the correction of 1.0.0 (7.7 points for 1 DPS): about 36 points for this one, instead of 70.

## 1.0.0

**The biggest update so far.** Gear Autopilot no longer shows only your next upgrade: it gives you the whole path to your best gear, fastest steps first, in a brand new window. Purchases, enchantments, dungeons, raids, PvP, quests, reputations and crafting are all compared in points per hour.

- **A brand new window**, larger and in two parts.
  - On the left, **your whole path**: one line per step, with the color and icon of its type (purchase, enchantment, dungeon, raid, battleground, quest, reputation, crafting, rare monster, vendor), its gain and its time. Click a step to see it.
  - On the right, **the step you picked**: what it is, then four figures (gain, time, points per hour, and what matters for this type: the gold you are missing, the drop chance, the marks, the quests left...), then what to do, in order.
  - The main action is always in the same place, in gold: search at the auction house, start the dungeon's quest route, or follow the arrow.
  - What you gain and what you lose are side by side.
  - The add-on asks for the prices and times it is missing in an orange card at the top left. Your final gear, with its progress, is at the bottom left.
- **The best objective is now the one that gives the most points per hour.** Until now, Gear Autopilot suggested the item with the biggest gain, even if it took 15 hours to get. It now estimates the time each item takes, and puts first what improves your gear the fastest.
  - **Every useful item of GearQuest's lists counts**, not only the first ones of each slot. Your GearQuest filters, removed items, professions and level still apply.
  - **A dungeon or raid is one objective**, with all its useful items added up: gain × drop chance × your share of the loot, divided by the duration of a run. Click an item in the list to see its details. Wings (Dire Maul, Scarlet Monastery, Stratholme, Blackrock Spire) are separate.
  - **Purchases**: the price in TradeSkillMaster divided by the gold you earn per hour. The window asks for this figure the first time you open it.
  - **Crafted items that nobody sells, or that bind when picked up,** count the way to make them yourself, if you have the profession: the reputation asked by the pattern, the price of the pattern, then the materials. Without the profession, they count the average sale price in your region (TradeSkillMaster).
  - **Reputation and PvP vendors**: the reputation, marks and honor you still need, with the battleground to play, this week's bonus honor and a short tip for each. Items above your PvP rank are not suggested. After 3 matches, your own results replace the averages.
  - **A dungeon's quests come first.** When the objective is a dungeon, the first thing in the window is the button that starts the quest route of Dungeon Journal, as long as something is left to do before you go in. It no longer depends on the item selected in the list.
  - **Quests**: 15 minutes for each quest left outside dungeons. A dungeon quest reward counts in full for its dungeon. The epics made by Malyfous Darkhammer and Jeziba count everything they ask for: the runs to gather the materials, the price of the others and the gold to pay.
  - The new TIME part of the window shows the steps, the time of each, how reliable the estimate is, and the next objective.
- **The shortest path to your final gear.** The destination is the best item of each slot. A lesser item is only suggested if it gets you there sooner: more points mean faster fights (1% more points = 1% faster fights), and the time saved until the next item of that slot must be longer than the time spent getting it. No more leggings at 6, then 8, then 10 gold; and no 500-hour weapon as your first objective either.
  - The objectives follow each other: each one is calculated as if you already had the previous ones.
- **Enchantments, armor kits and arcanums** are now objectives too, at their rank in points per hour, with GearQuest's points for each effect. The window lists the materials (click one to search for it at the auction house) and what to ask an enchanter. The tip counts for 20% of the price of the materials.
  - On an item you will replace, an enchantment is only suggested if it saves you more time than it costs before that. On an item you keep, the best one is part of your final gear. A cheap one may come first while you save for the best.
  - Only the difference with what is already on your item counts. An enchantment the add-on can't read is left alone. Items are still compared without their enchantments.
  - Formulas that trainers don't teach are marked as rare: the add-on can't know if an enchanter has them. Oils, stones and potions are not included.
- **Items you already have.** A useful item waiting in your bags or your bank is now a step of its own, usually the first one, with an **Equip** button when it is in your bags. No more advice to buy something you already own.
- **Your next levels count.** The add-on estimates the play time left before each level, from your level, your experience bar and the time real players needed (median measured by Icy Veins). Items of the next three levels are listed with the time left, and the final gear is the one of level 60. At 90% of a level, it may tell you to wait for the next one instead of buying now.
- **Enhancement shaman: weapons no longer count too much.** 14 attack power give 1 DPS, but GearQuest gives 18 points to 1 weapon DPS and only 7.7 to 14 attack power. Gear Autopilot now uses 7.7 for both, also for damage procs and weapon damage enchantments. A weight you set yourself in a GearQuest custom spec is kept, and the correction has no effect once GearQuest changes its own.
- **Raids are once a week.** The points per hour of a raid only count its loot and its duration, but the steps before a raid item are chosen for all the weeks you will wait for it. New setting: the hours you play per week (20 by default).
- **Gold to spend**, below the gold per hour: the gold this character carries, or the amount you enter if another character pays. What you spend is deducted. It is shared between your slots, and what a slot doesn't use goes to the others. The window tells you if you can buy the item now, or how much gold is missing. The time of a purchase is always its price divided by your gold per hour.
- **Your final gear**: the window shows how close you are to the best items of every slot. "See" lists them, with the time each one takes.
- **Items without a time estimate come first**, above the best objective, all of them. "Report to the developer" opens the feedback window with their list already written, so their time can be added. For an item with a random suffix, the window asks for its price at the auction house, because price add-ons only know one price for all suffixes. The price you enter is kept 7 days. "Not for sale" sets the item aside for 24 hours.
- **Real dungeon durations** with Forever Dungeon Journal: the median of your finished runs, shared by all your characters, plus 10 minutes to form the group.
- **Missing add-ons**: at login, a window lists the recommended add-ons you don't have and what each one brings. "Don't remind me again" hides it for the whole account.
- New settings in Esc > Options > AddOns > Gear Autopilot: gold per hour, share of the loot, dungeons done alone, default durations, battleground with bonus honor, reminder of missing add-ons. The panel now scrolls.
- "Why not GearQuest's #1?" is replaced by "Better, but slower": the items worth more points for the same slot, with their time.
- **Nothing is calculated when you log in or reload.** The first estimate starts when you open the window, with a loading message, and runs in small pieces so the game stays smooth. Later, with the window closed, nothing runs in combat, in dungeons or in raids.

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

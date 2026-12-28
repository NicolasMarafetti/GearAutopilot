-- Gear Autopilot : textes.
-- L["English text"] renvoie la traduction de la langue choisie, ou le texte
-- anglais s'il n'y en a pas. La langue suit celle de GearQuest Forever (son
-- réglage de langue, sinon celle du jeu).

local _, ns = ...

local translations = {}

translations.frFR = {
    -- Messages d'état
    ["GearQuest Forever is not loaded."] = "GearQuest Forever n'est pas chargé.",
    ["GearQuest has changed (function %s not found). Gear Autopilot needs an update."] = "GearQuest a changé (fonction %s introuvable). Il faut mettre à jour Gear Autopilot.",
    ["Item %d"] = "Objet %d",

    -- Fenêtre
    ["Points gained"] = "Points gagnés",
    ["Item stats × your spec's weights in GearQuest, minus the points of the item you wear."] = "Stats de l'objet × poids de ta spé dans GearQuest, moins les points de l'objet que tu portes.",
    ["GAIN"] = "GAIN",
    ["DESCRIPTION"] = "DESCRIPTION",
    ["REWARD"] = "RÉCOMPENSE",
    ["Track"] = "Suivre",
    ["Tracked"] = "Suivi",
    ["Remove"] = "Retirer",
    ["The objective is removed, like “Remove” in GearQuest. You can bring it back with “Restore” in GearQuest."] = "L'objectif est retiré, comme avec « Remove » dans GearQuest. Tu peux le remettre avec « Restore » dans GearQuest.",
    ["Open in GearQuest"] = "Voir dans GearQuest",
    ["GEARQUEST NOT FOUND"] = "GEARQUEST INTROUVABLE",
    ["Loading…"] = "Chargement…",
    ["LOADING"] = "CHARGEMENT",
    ["GearQuest's recommended items are loading. The window updates by itself."] = "Les objets recommandés par GearQuest sont en cours de chargement. La fenêtre se met à jour toute seule.",
    ["No objective"] = "Aucun objectif",
    ["ALL UP TO DATE"] = "TOUT EST À JOUR",
    ["None of GearQuest's top items beats your current gear."] = "Aucun des premiers objets de GearQuest n'est meilleur que ton équipement actuel.",
    ["Main objective (1 / %d)"] = "Objectif principal (1 / %d)",
    ["Objective %d / %d"] = "Objectif %d / %d",
    ["Replaces: %s"] = "Remplace : %s",
    ["Empty slot"] = "Emplacement vide",
    ["(stats loading)"] = "(stats en cours de chargement)",
    ["Special effect (estimate)"] = "Passif (estimation)",
    ["Special effect of what you wear (estimate)"] = "Passif de ce que tu portes (estimation)",
    ["Special effect, estimated at %s pts with GearQuest's rules:"] = "Effet spécial, estimé à %s pts avec les règles de GearQuest :",
    ["Special effect not counted in the points:"] = "Effet spécial non compté dans les points :",
    ["Stats not counted in the points (unknown to Gear Autopilot): %s. Click the speech bubble at the top of the window to tell the author."] = "Stats non comptées dans les points (inconnues de Gear Autopilot) : %s. Clique sur la bulle en haut de la fenêtre pour le signaler à l’auteur.",
    ["GearQuest's item stats are not loaded: the points come from the game's stats, and some may be missing. Turn on “GearQuest Forever: Item Stats” in the AddOns list of the character screen."] = "Les stats des objets de GearQuest ne sont pas chargées : les points viennent des stats du jeu, et certaines peuvent manquer. Active « GearQuest Forever: Item Stats » dans la liste des AddOns de l’écran des personnages.",

    -- Noms des stats (lignes de GAIN)
    ["Strength"] = "Force",
    ["Agility"] = "Agilité",
    ["Stamina"] = "Endurance",
    ["Intellect"] = "Intelligence",
    ["Spirit"] = "Esprit",
    ["Armor"] = "Armure",
    ["Damage per second"] = "Dégâts par seconde",
    ["Attack power"] = "Puissance d'attaque",
    ["Ranged attack power"] = "Puissance d'attaque à distance",
    ["Attack power in animal forms"] = "Puissance d'attaque en forme animale",
    ["Attack power against some creatures"] = "Puissance d'attaque contre certaines créatures",
    ["Spell damage and healing"] = "Dégâts et soins des sorts",
    ["Spell damage"] = "Dégâts des sorts",
    ["Healing"] = "Soins",
    ["Shadow spell damage"] = "Dégâts des sorts d'Ombre",
    ["Fire spell damage"] = "Dégâts des sorts de Feu",
    ["Frost spell damage"] = "Dégâts des sorts de Givre",
    ["Nature spell damage"] = "Dégâts des sorts de Nature",
    ["Arcane spell damage"] = "Dégâts des sorts des Arcanes",
    ["Holy spell damage"] = "Dégâts des sorts du Sacré",
    ["Spell penetration"] = "Pénétration des sorts",
    ["Mana per 5 sec"] = "Mana toutes les 5 s",
    ["Health per 5 sec"] = "Vie toutes les 5 s",
    ["Critical strike"] = "Coup critique",
    ["Spell critical strike"] = "Coup critique des sorts",
    ["Hit"] = "Toucher",
    ["Spell hit"] = "Toucher des sorts",
    ["Haste"] = "Hâte",
    ["Spell haste"] = "Hâte des sorts",
    ["Dodge"] = "Esquive",
    ["Parry"] = "Parade",
    ["Block"] = "Blocage",
    ["Block value"] = "Valeur de blocage",
    ["Defense"] = "Défense",
    ["Expertise"] = "Expertise",
    ["Feral combat skill"] = "Combat farouche",
    ["Holy resistance"] = "Résistance au Sacré",
    ["Fire resistance"] = "Résistance au Feu",
    ["Nature resistance"] = "Résistance à la Nature",
    ["Frost resistance"] = "Résistance au Givre",
    ["Shadow resistance"] = "Résistance à l'Ombre",
    ["Arcane resistance"] = "Résistance aux Arcanes",
    ["WHY NOT GEARQUEST'S #1?"] = "POURQUOI PAS LE #1 DE GEARQUEST ?",
    ["GearQuest ranks this item #%d."] = "GearQuest classe cet objet #%d.",
    ["#%d %s: removed in GearQuest."] = "#%d %s : retiré dans GearQuest.",
    ["#%d %s: binds when picked up and is made with %s, not one of your professions."] = "#%d %s : lié quand ramassé, et fabriqué avec le métier %s, qui n'est pas un des tiens.",
    ["#%d %s: binds when picked up and is made with a profession you don't have."] = "#%d %s : lié quand ramassé, et fabriqué avec un métier que tu n'as pas.",

    -- Métiers
    ["Professions"] = "Métiers",
    ["Crafted items that bind when picked up, and items that need a profession to be worn, are only suggested for these professions."] = "Les objets fabriqués liés quand ramassés, et ceux qui demandent un métier pour être portés, ne sont proposés que pour ces métiers.",
    ["This character's professions (automatic)"] = "Métiers de ce personnage (automatique)",
    ["Choose your professions: crafted items that bind when picked up, and items that need a profession to be worn, are only suggested for them."] = "Choisis tes métiers : les objets fabriqués liés quand ramassés, et ceux qui demandent un métier pour être portés, ne sont proposés que pour eux.",
    ["Alchemy"] = "Alchimie",
    ["Blacksmithing"] = "Forge",
    ["Enchanting"] = "Enchantement",
    ["Engineering"] = "Ingénierie",
    ["Leatherworking"] = "Travail du cuir",
    ["Tailoring"] = "Couture",
    ["#%d %s: needs %s to be worn, not one of your professions."] = "#%d %s : il faut le métier %s pour le porter, et ce n'est pas un des tiens.",
    ["#%d %s: quest outside a dungeon, too hard before level %d."] = "#%d %s : quête hors donjon, trop dure avant le niveau %d.",
    ["#%d %s: its quest chain has quests outside a dungeon (%s), too hard before level %d."] = "#%d %s : sa suite a des quêtes hors donjon (%s), trop dures avant le niveau %d.",
    ["#%d %s: quest outside a dungeon, too hard for your level."] = "#%d %s : quête hors donjon, trop dure pour ton niveau.",
    ["Mining"] = "Minage",
    ["Herbalism"] = "Herboristerie",
    ["Skinning"] = "Dépeçage",
    ["Fishing"] = "Pêche",
    ["First Aid"] = "Secourisme",
    ["Cooking"] = "Cuisine",
    ["#%d %s: you already wear it."] = "#%d %s : tu le portes déjà.",
    ["#%d %s: still loading."] = "#%d %s : pas encore chargé.",
    ["#%d %s: +%s pts, less than the objectives chosen."] = "#%d %s : +%s pts, moins que les objectifs retenus.",
    ["#%d %s: rare boss, its gain counts ÷%d: +%s pts, less than this item (+%s pts)."] = "#%d %s : boss rare, son gain compte ÷%d : +%s pts, moins que cet objet (+%s pts).",
    ["#%d %s: +%s pts, less than this item (+%s pts)."] = "#%d %s : +%s pts, moins que cet objet (+%s pts).",
    ["#%d %s: no free place for it."] = "#%d %s : aucune place libre pour lui.",
    ["#%d %s: another two-hander ranks higher in GearQuest."] = "#%d %s : une autre arme à deux mains est mieux classée dans GearQuest.",
    ["#%d %s: its quest chain needs level %d (%s)."] = "#%d %s : sa suite de quêtes demande le niveau %d (%s).",
    ["#%d %s: its quest chain needs level %d."] = "#%d %s : sa suite de quêtes demande le niveau %d.",
    ["#%d %s: objective of the other place (+%s pts)."] = "#%d %s : objectif de l'autre emplacement (+%s pts).",
    ["#%d %s: %s pts, no better than what you wear (%s pts)."] = "#%d %s : %s pts, pas mieux que ce que tu portes (%s pts).",
    ["#%d %s: with your other hand, +%s pts in all, less than this two-hander (+%s pts)."] = "#%d %s : avec ton autre main, +%s pts en tout, moins que cette arme à deux mains (+%s pts).",
    ["Better than %s + %s (+%s pts in all)."] = "Mieux que %s + %s (+%s pts en tout).",
    ["Better than %s (+%s pts) with your other hand as it is."] = "Mieux que %s (+%s pts) avec ton autre main telle quelle.",
    ["Two-hander %s: +%s pts, less than %s + %s (+%s pts in all)."] = "Arme à deux mains %s : +%s pts, moins que %s + %s (+%s pts en tout).",
    ["Two-hander %s: +%s pts, less than this item (+%s pts)."] = "Arme à deux mains %s : +%s pts, moins que cet objet (+%s pts).",
    ["#%d %s: two-hander, +%s pts, less than your two weapons (+%s pts)."] = "#%d %s : arme à deux mains, +%s pts, moins que tes deux armes (+%s pts).",

    -- Suite de quêtes : à faire maintenant, comment l'obtenir
    ["DO THIS NOW"] = "À FAIRE MAINTENANT",
    ["HOW TO GET IT"] = "COMMENT L'OBTENIR",
    ["Arrow"] = "Flèche",
    ["Points an arrow at the place of this step (TomTom if installed, otherwise a pin on the map)."] = "Pose une flèche vers le lieu de cette étape (TomTom s'il est installé, sinon un repère sur la carte).",
    ["entrance in %s"] = "entrée à %s",
    ["Dungeon %s (%s): go in a group."] = "Donjon %s (%s) : vas-y en groupe.",
    ["Dungeon %s: go in a group."] = "Donjon %s : vas-y en groupe.",
    ["dungeon %s"] = "donjon %s",
    ["%s: %s"] = "%s : %s",
    ["Get"] = "Obtenir",
    ["Take"] = "Prendre",
    ["Do"] = "Faire",
    ["Turn in"] = "Rendre",
    ["Choose"] = "Choisir",
    ["Reputation"] = "Réputation",
    ["%s with %s"] = "%s auprès de : %s",
    ["you: %s, %d points to go"] = "toi : %s, encore %d points",
    ['Reach %s with %s: "%s" is not offered before that.'] = "Atteins le rang %s auprès de la faction %s : « %s » n'est pas proposée avant.",
    ["Your reputation: %s, %d points to go."] = "Ta réputation : %s, encore %d points.",
    ['Repeatable quest "%s" from %s: +%d reputation each time.'] = "Quête répétable « %s » auprès de %s : +%d de réputation à chaque fois.",
    ['Repeatable quest "%s": +%d reputation each time.'] = "Quête répétable « %s » : +%d de réputation à chaque fois.",
    ["Then:"] = "Ensuite :",
    ["Quest chain done."] = "Suite de quêtes terminée.",
    ["Where: %s"] = "Où : %s",
    ["Dropped by: %s"] = "Butin de : %s",
    ["Drop chance: %s (%s)"] = "Taux de drop : %s (%s)",
    ["Rare boss, in the dungeon about 1 time in %d: the gain counts ÷%d (+%s pts once worn)."] = "Boss rare, présent environ 1 fois sur %d dans le donjon : le gain compte ÷%d (+%s pts une fois porté).",
    ["(rare boss: gain ÷%d)"] = "(boss rare : gain ÷%d)",
    ['Right-click %s in your bags to start "%s".'] = "Fais un clic droit sur %s dans tes sacs pour lancer « %s ».",
    ['Get %s, then right-click it to start "%s".'] = "Obtiens %s, puis fais un clic droit dessus pour lancer « %s ».",
    ['Start "%s" at %s.'] = "Lance « %s » à : %s.",
    ['Accept "%s" from %s.'] = "Prends « %s » auprès de %s.",
    ['Accept the quest "%s".'] = "Prends la quête « %s ».",
    ["%s (optional)"] = "%s (facultative)",
    ['Optional: accept "%s" from %s.'] = "Facultatif : prends « %s » auprès de %s.",
    ['It leads to "%s": turn it in before you accept that quest.'] = "Elle mène à « %s » : rends-la avant de prendre cette quête.",
    ['You can also skip it and accept "%s" from %s.'] = "Tu peux aussi la sauter et prendre « %s » auprès de %s.",
    ['Do "%s":'] = "Fais « %s » :",
    ['Turn in "%s" to %s.'] = "Rends « %s » à %s.",
    ['Turn in "%s".'] = "Rends « %s ».",
    ["Then choose %s as your reward."] = "Puis choisis %s comme récompense.",
    ["No map position for this step."] = "Pas de position sur la carte pour cette étape.",
    ["Arrow to: %s"] = "Flèche vers : %s",
    ["Map pin on: %s"] = "Repère sur la carte : %s",
    ["Go to: %s"] = "Va à : %s",
    ["Map"] = "Carte",
    ["Opens the world map on the place of this step, with a pin on it."] = "Ouvre la carte du monde sur le lieu de cette étape, avec un repère dessus.",
    ["The map can't be opened during combat."] = "La carte ne peut pas s'ouvrir pendant un combat.",
    ["Map: %s"] = "Carte : %s",

    -- Donjon (Dungeon Journal)
    ["DUNGEON"] = "DONJON",
    ["Boss: %s"] = "Boss : %s",
    ["%s entrance, %s"] = "Entrée de %s, %s",
    ["Location"] = "Lieu",
    ["Shows the dungeon entrance on the world map, like “Show Location” in Dungeon Journal."] = "Montre l'entrée du donjon sur la carte du monde, comme « Afficher le lieu » dans Dungeon Journal.",
    ["Journal"] = "Journal",
    ["Opens Dungeon Journal on the boss that drops this item."] = "Ouvre Dungeon Journal sur le boss qui laisse tomber cet objet.",
    ["Opens Dungeon Journal on this dungeon."] = "Ouvre Dungeon Journal sur ce donjon.",
    ["Dungeon Journal doesn't know where this dungeon is."] = "Dungeon Journal ne sait pas où est ce donjon.",
    ["Dungeon Journal couldn't show this place."] = "Dungeon Journal n'a pas pu montrer ce lieu.",
    ["Dungeon Journal couldn't open this dungeon."] = "Dungeon Journal n'a pas pu ouvrir ce donjon.",
    ["Start the quest route"] = "Lancer la route des quêtes",
    ["Start the quest route (%d)"] = "Lancer la route des quêtes (%d)",
    ["Stop the quest route"] = "Arrêter la route des quêtes",
    ["Dungeon Journal's arrow guides you to pick up the quests of this dungeon before you go in. It replaces the route in progress, if any."] = "La flèche de Dungeon Journal te guide pour prendre les quêtes de ce donjon avant d'y entrer. Elle remplace la route en cours, s'il y en a une.",
    ["Dungeon Journal's arrow stops guiding you."] = "La flèche de Dungeon Journal arrête de te guider.",
    ["Quests to pick up:"] = "Quêtes à prendre :",
    ["Dungeon Journal couldn't start this route."] = "Dungeon Journal n'a pas pu lancer cette route.",

    -- Icône de la minimap
    ["Objective: %s (+%s pts)"] = "Objectif : %s (+%s pts)",
    ["No upgrade right now."] = "Aucune amélioration pour l'instant.",
    ["New objective!"] = "Nouvel objectif !",
    ["Click: open / close the window"] = "Clic : ouvrir / fermer la fenêtre",
    ["Right-click: main objective in GearQuest"] = "Clic droit : objectif principal dans GearQuest",
    ["Drag: move the icon"] = "Glisser : déplacer l'icône",
    ["Up to date"] = "À jour",

    -- Chat
    ["Minimap icon hidden (to bring it back: Esc > Options > AddOns > Gear Autopilot)."] = "Icône de la minimap masquée (pour la remettre : Échap > Options > AddOns > Gear Autopilot).",
    ["Minimap icon shown."] = "Icône de la minimap affichée.",
    ["New main objective: %s (+%s pts, %s)."] = "Nouvel objectif principal : %s (+%s pts, %s).",
    ["Upgrade alerts on."] = "Alertes d'amélioration activées.",
    ["Upgrade alerts off."] = "Alertes d'amélioration désactivées.",
    ["Gain in item tooltips on."] = "Gain dans les info-bulles activé.",
    ["Gain in item tooltips off."] = "Gain dans les info-bulles désactivé.",
    ["Too hard quests outside dungeons: hidden."] = "Quêtes hors donjon trop dures : cachées.",
    ["Too hard quests outside dungeons: shown."] = "Quêtes hors donjon trop dures : proposées.",
    ["Window position reset."] = "Position de la fenêtre remise à zéro.",
    ["GearQuest %s may not work with this version of Gear Autopilot (tested with %s). Missing: %s. Details in Esc > Options > AddOns > Gear Autopilot."] = "GearQuest %s ne marche peut-être pas avec cette version de Gear Autopilot (testé avec %s). Manque : %s. Détails dans Échap > Options > AddOns > Gear Autopilot.",
    ["A GearQuest call failed (%s). Click the speech bubble at the top of the Gear Autopilot window to send it to the author: the report is already written."] = "Un appel à GearQuest a échoué (%s). Clique sur la bulle en haut de la fenêtre de Gear Autopilot pour l’envoyer à l’auteur : le rapport est déjà écrit.",

    -- /autopilot status
    ["Gear Autopilot version: %s"] = "Version de Gear Autopilot : %s",
    ["GearQuest version: %s (tested with %s)"] = "Version de GearQuest : %s (testé avec %s)",
    ["All GearQuest functions found."] = "Toutes les fonctions de GearQuest sont présentes.",
    ["Missing GearQuest functions: %s"] = "Fonctions GearQuest manquantes : %s",
    ["QuestieDB found: quest chains are checked against your level."] = "QuestieDB trouvé : le niveau des suites de quêtes est vérifié.",
    ["Stats not counted (unknown to Gear Autopilot): %s"] = "Stats non comptées (inconnues de Gear Autopilot) : %s",
    ["GearQuest item stats: loaded."] = "Stats des objets de GearQuest : chargées.",
    ["GearQuest item stats: not loaded (the game's stats are used)."] = "Stats des objets de GearQuest : non chargées (les stats du jeu sont utilisées).",
    ["QuestieDB not found: quest chains are not checked against your level."] ="QuestieDB absent : le niveau des suites de quêtes n'est pas vérifié.",
    ["No error."] = "Aucune erreur.",
    ["Errors:"] = "Erreurs :",
    ["Upgrade alerts: %s · Tooltip gain: %s"] = "Alertes : %s · Gain dans les info-bulles : %s",
    ["on"] = "oui",
    ["off"] = "non",
    ["Too hard quests outside dungeons: %s"] = "Quêtes hors donjon trop dures : %s",
    ["hidden"] = "cachées",
    ["shown"] = "proposées",

    -- /autopilot help
    ["Commands:"] = "Commandes :",
    ["/autopilot: open or close the window"] = "/autopilot : ouvrir ou fermer la fenêtre",
    ["/autopilot minimap: hide or show the minimap icon"] = "/autopilot minimap : masquer ou afficher l'icône de la minimap",
    ["/autopilot alerts: chat alert when the main objective changes"] = "/autopilot alerts : message dans le chat quand l'objectif principal change",
    ["/autopilot tooltip: points gained in item tooltips"] = "/autopilot tooltip : points gagnés dans les info-bulles des objets",
    ["/autopilot quests: hide or show too hard quests outside dungeons"] = "/autopilot quetes : cacher ou proposer les quêtes hors donjon trop dures",
    ["/autopilot professions: choose your professions (crafted items that bind when picked up)"] = "/autopilot metiers : choisir tes métiers (objets fabriqués liés quand ramassés)",
    ["/autopilot reset: put the window back in the middle"] = "/autopilot reset : remettre la fenêtre au milieu",
    ["/autopilot status: versions and errors, to report a bug"] = "/autopilot status : versions et erreurs, pour signaler un bug",

    -- Panneau d'options (Échap > Options > AddOns > Gear Autopilot)
    ["Options"] = "Options",
    ["All settings of Gear Autopilot. Also in Esc > Options > AddOns."] = "Tous les réglages de Gear Autopilot. Aussi dans Échap > Options > AddOns.",
    ["Shows your best next upgrade among GearQuest Forever's top picks, ranked by real stat gain."] = "Parmi les premiers objets de GearQuest Forever, indique l'objet qui rapporte le plus de points.",
    ["Objectives"] = "Objectifs",
    ["Hide too hard quests outside dungeons"] = "Cacher les quêtes hors donjon trop dures",
    ["A quest reward waits until you are 4 levels under the item's level. Quests done in a dungeon, in a group, are suggested earlier, unless their chain still has quests to do outside."] = "Une récompense de quête attend que tu sois 4 niveaux sous le niveau de l'objet. Les quêtes qui se font dans un donjon, en groupe, sont proposées plus tôt, sauf s'il reste dans leur suite des quêtes à faire dehors.",
    ["Display"] = "Affichage",
    ["Upgrade alerts"] = "Alertes d'amélioration",
    ["When your main objective changes: a message in the chat and a glowing minimap icon."] = "Quand ton objectif principal change : un message dans le chat et l'icône de la minimap qui brille.",
    ["Points in item tooltips"] = "Points dans les info-bulles des objets",
    ["Item you don't wear: the points you would gain or lose by equipping it. Item you wear: its points."] = "Objet non porté : les points que tu gagnerais ou perdrais en l'équipant. Objet porté : ses points.",
    ["Show how the points are calculated"] = "Montrer le détail du calcul",
    ["Under the points in item tooltips: the points of each stat, and of the item you wear when comparing. Needs the box above."] = "Sous les points, dans les info-bulles : les points de chaque stat, et ceux de l'objet porté pour une comparaison. Il faut cocher la case du dessus.",

    -- Info-bulle des objets : détail du calcul
    ["This item"] = "Cet objet",
    ["equipped: %s pts"] = "équipé : %s pts",
    ["Its points (stat × its weight for your spec):"] = "Ses points (stat × son poids pour ta spé) :",
    ["No stat that Gear Autopilot counts."] = "Aucune stat comptée par Gear Autopilot.",
    ["You may not be able to use it: see the red text above."] = "Tu ne peux peut-être pas l'utiliser : voir le texte rouge au-dessus.",
    ["It takes off your two-hander: the one-hander to add is not counted."] = "Il fait retirer ton arme à deux mains : l'arme à une main à ajouter n'est pas comptée.",
    ["Worn: %s"] = "Porté : %s",
    ["Worn: nothing"] = "Porté : rien",
    ["Difference (stat × its weight for your spec):"] = "Différence (stat × son poids pour ta spé) :",
    ["Other (GearQuest score)"] = "Autre (score de GearQuest)",

    ["Minimap icon"] = "Icône de la minimap",
    ["Left-click opens the window, right-click opens the main objective in GearQuest."] = "Clic gauche : ouvre la fenêtre. Clic droit : ouvre l'objectif principal dans GearQuest.",
    ["Window"] = "Fenêtre",
    ["Open the window"] = "Ouvrir la fenêtre",
    ["Choose my professions"] = "Choisir mes métiers",
    ["Put the window back in the middle"] = "Remettre la fenêtre au milieu",
    ["Feedback"] = "Donner mon avis",
    ["Give my feedback or report a bug"] = "Donner mon avis ou signaler un bug",
    ["Links to copy, and a report already written with your versions and errors. Also the speech bubble at the top of the window."] = "Des liens à copier, et un rapport déjà écrit avec tes versions et tes erreurs. Aussi avec la bulle en haut de la fenêtre.",

    -- Donner son avis (bulle de la fenêtre)
    ["A bug, a wrong suggestion, an idea? Tell the author in two clicks."] = "Un bug, une mauvaise suggestion, une idée ? Dis-le à l'auteur en deux clics.",
    ["A bug, a wrong suggestion, an idea? Tell me, every message is read. Two steps:"] = "Un bug, une mauvaise suggestion, une idée ? Dis-le-moi, je lis tous les messages. En deux étapes :",
    ["1. Click a link, press Ctrl+C, then paste it in your web browser (Ctrl+V)."] = "1. Clique sur un lien, fais Ctrl+C, puis colle-le dans ton navigateur web (Ctrl+V).",
    ["CurseForge: leave a comment"] = "CurseForge : laisser un commentaire",
    ["GitHub: open an issue (needs a GitHub account, the report is already filled in)"] = "GitHub : ouvrir un ticket (il faut un compte GitHub, le rapport est déjà rempli)",
    ["2. On CurseForge, also paste this report: click it, Ctrl+C, then Ctrl+V in your comment. It tells me your versions, settings and errors. Nothing personal: no character name, no realm."] = "2. Sur CurseForge, colle aussi ce rapport : clique dessus, Ctrl+C, puis Ctrl+V dans ton commentaire. Il m'indique tes versions, tes réglages et tes erreurs. Rien de personnel : ni nom de personnage, ni royaume.",
    ["Copied!"] = "Copié !",
    ["Update the report"] = "Mettre à jour le rapport",
    ["Close"] = "Fermer",
    ["Describe here what happened, or your idea:"] = "Décris ici ce qui s'est passé, ou ton idée :",
    ["Game: %s (%s), language %s"] = "Jeu : %s (%s), langue %s",
    ["Character: level %d %s %s (%s)"] = "Personnage : niveau %d %s %s (%s)",
    ["Other add-ons: %s"] = "Autres add-ons : %s",
    ["Main objective: %s (item %d, %s, +%s pts)"] = "Objectif principal : %s (objet %d, %s, +%s pts)",
    ["Main objective: %s"] = "Objectif principal : %s",
    ["Professions: %s"] = "Métiers : %s",
    ["automatic"] = "automatique",
    ["none"] = "aucun",
    ["Gear Autopilot hit an error. Click the speech bubble at the top of its window to send it to the author: the report is already written."] = "Gear Autopilot a rencontré une erreur. Clique sur la bulle en haut de sa fenêtre pour l'envoyer à l'auteur : le rapport est déjà écrit.",
    ["/autopilot feedback: give your feedback or report a bug"] = "/autopilot avis : donner ton avis ou signaler un bug",
}

-- Même choix de langue que GearQuest (Locales/Locale.lua de GearQuest).
local function WantedLocale()
    local gq = _G.GearQuest
    local db = _G.GearQuestForeverDB
    local settings = type(db) == "table" and type(db.settings) == "table" and db.settings or nil
    local chosen = settings and settings.locale
    if chosen == "enUS" or chosen == "enGB" then
        return "enUS"
    end
    if type(chosen) == "string" and chosen ~= "" then
        return chosen
    end
    if settings and settings.englishInterface then
        return "enUS"
    end
    if gq and type(gq.ActiveLocale) == "string" then
        return gq.ActiveLocale
    end
    return (GetLocale and GetLocale()) or "enUS"
end

local resolved
local function ActiveTable()
    if resolved then
        return translations[resolved]
    end
    local locale = WantedLocale()
    -- Les réglages de GearQuest sont lus à la connexion : on fige la langue
    -- à partir de là.
    if IsLoggedIn and IsLoggedIn() then
        resolved = locale
    end
    return translations[locale]
end

ns.L = setmetatable({}, {
    __index = function(_, key)
        local tr = ActiveTable()
        return (tr and tr[key]) or key
    end,
})

function ns.IsFrench()
    return ActiveTable() == translations.frFR
end

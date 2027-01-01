-- Gear Autopilot : les enchantements, renforts d'armure et arcanes.
-- Ils ne changent pas le choix des objets : Hours.lua calcule le chemin, puis
-- ce fichier y place les améliorations, à leur rang en points par heure.
--   - sur un objet qui sera remplacé : seulement si les points gagnés
--     jusque-là font gagner plus de temps que l'amélioration n'en coûte ;
--   - sur un objet gardé jusqu'au bout : la meilleure amélioration fait
--     partie de l'équipement final, elle est toujours proposée.
-- Les points viennent de GearQuest (Enchant.lua), effets spéciaux compris. Sa
-- liste n'est pas lisible par un autre add-on : elle est recopiée ici, avec les
-- composants. Sans composants connus, une amélioration n'est pas proposée :
-- Insight, Grand Crusader, Grand Sorcerer, Mighty Healing Power, Wild Leather.

local _, ns = ...
local core, Hours = ns.core, ns.Hours
local shared = Hours.shared

local Enchants = {}
ns.Enchants = Enchants

-- { numéro, nom anglais (le jeu donne le nom dans sa langue) }
local MATERIALS = {
    strange = { 10940, "Strange Dust" },
    soul = { 11083, "Soul Dust" },
    vision = { 11137, "Vision Dust" },
    dream = { 11176, "Dream Dust" },
    illusion = { 16204, "Illusion Dust" },
    lMagic = { 10938, "Lesser Magic Essence" },
    lAstral = { 10998, "Lesser Astral Essence" },
    gAstral = { 11082, "Greater Astral Essence" },
    lMystic = { 11134, "Lesser Mystic Essence" },
    gMystic = { 11135, "Greater Mystic Essence" },
    lNether = { 11174, "Lesser Nether Essence" },
    gNether = { 11175, "Greater Nether Essence" },
    lEternal = { 16202, "Lesser Eternal Essence" },
    gEternal = { 16203, "Greater Eternal Essence" },
    sGlimmering = { 10978, "Small Glimmering Shard" },
    lGlimmering = { 11084, "Large Glimmering Shard" },
    sGlowing = { 11138, "Small Glowing Shard" },
    lGlowing = { 11139, "Large Glowing Shard" },
    sRadiant = { 11177, "Small Radiant Shard" },
    lRadiant = { 11178, "Large Radiant Shard" },
    sBrilliant = { 14343, "Small Brilliant Shard" },
    lBrilliant = { 14344, "Large Brilliant Shard" },
    nexus = { 20725, "Nexus Crystal" },
    orb = { 12811, "Righteous Orb" },
    fire = { 7078, "Essence of Fire" },
    water = { 7080, "Essence of Water" },
    earth = { 7076, "Essence of Earth" },
    air = { 7082, "Essence of Air" },
    undeath = { 12808, "Essence of Undeath" },
    living = { 12803, "Living Essence" },
    pearl = { 13926, "Golden Pearl" },
    arcaneCrystal = { 12363, "Arcane Crystal" },
    acid = { 249410, "Sulfuric Acid" },
    bauxite = { 249425, "Bauxite" },
    torbernite = { 248820, "Torbernite" },
    felCrystal = { 248819, "Fel Crystal" },
    magenta = { 249430, "Magenta Dye" },
    cerulean = { 249409, "Cerulean Dye" },
    pyrite = { 249391, "Pyrite" },
    rosecap = { 249424, "Rosecap" },
    silver = { 2775, "Silver Ore" },
    deathLotus = { 248822, "Death Lotus" },
    wintersbite = { 3819, "Wintersbite" },
    wildvine = { 8153, "Wildvine" },
    aquamarine = { 7909, "Aquamarine" },
    guardian = { 12809, "Guardian Stone" },
    mote = { 247786, "Mote of Magic" },
    holyWater = { 13180, "Stratholme Holy Water" },
    stitching = { 12735, "Frayed Abomination Stitching" },
    shadow = { 12753, "Skin of Shadow" },
    blood = { 12938, "Blood of Heroes" },
    diamond = { 11754, "Black Diamond" },
    pristine = { 18335, "Pristine Black Diamond" },
    tuber = { 11951, "Whipper Root Tuber" },
    crystalForce = { 11563, "Crystal Force" },
    crystalWard = { 11564, "Crystal Ward" },
    kajal = { 11753, "Eye of Kajal" },
    breath = { 11952, "Night Dragon's Breath" },
    cocktail = { 8411, "Lung Juice Cocktail" },
    blackBlood = { 11752, "Black Blood of the Tormented" },
    gum = { 8424, "Gizzard Gum" },
}

-- { emplacements, compétence, nom et effet dans GearQuest }
-- wpn, rng : dégâts de l'arme ; roles : points d'un effet spécial par rôle.
-- rare : la formule ne s'apprend pas chez un maître. alsoTwo : aussi sur une
-- arme à deux mains. kit : l'objet à acheter et à poser soi-même.
-- libram, giver : arcane, contre une quête.
local ROWS = {
    { "wrist", 20, "Enchant Bracer - Inferior Stamina", "+1 Stamina", stats = { sta = 1 }, mats = { mote = 1 } },
    { "wrist", 100, "Enchant Bracer - Minor Stamina", "+3 Stamina", stats = { sta = 3 }, mats = { strange = 2 } },
    { "wrist", 105, "Enchant Bracer - Minor Spirit", "+3 Spirit", stats = { spi = 3 }, mats = { lMagic = 1 }, rare = true },
    { "wrist", 110, "Enchant Bracer - Minor Intellect", "+3 Intellect", stats = { int = 3 }, mats = { lMagic = 1 }, rare = true },
    { "wrist", 115, "Enchant Bracer - Minor Agility", "+3 Agility", stats = { agi = 3 }, mats = { lMagic = 2, strange = 1 } },
    { "wrist", 115, "Enchant Bracer - Minor Strength", "+3 Strength", stats = { str = 3 }, mats = { strange = 3 }, rare = true },
    { "wrist", 120, "Enchant Bracer - Minor Healing Power", "+8 Healing and +3 Spell Damage", stats = { heal = 8, damageDone = 3 }, mats = { lMagic = 2 }, rare = true },
    { "wrist", 145, "Enchant Bracer - Lesser Spirit", "+4 Spirit", stats = { spi = 4 }, mats = { lAstral = 1 }, rare = true },
    { "wrist", 155, "Enchant Bracer - Lesser Stamina", "+4 Stamina", stats = { sta = 4 }, mats = { soul = 1 } },
    { "wrist", 165, "Enchant Bracer - Lesser Agility", "+4 Agility", stats = { agi = 4 }, mats = { lMystic = 1 }, rare = true },
    { "wrist", 165, "Enchant Bracer - Lesser Strength", "+4 Strength", stats = { str = 4 }, mats = { soul = 1 }, rare = true },
    { "wrist", 175, "Enchant Bracer - Lesser Intellect", "+5 Intellect", stats = { int = 5 }, mats = { gAstral = 1 } },
    { "wrist", 185, "Enchant Bracer - Spirit", "+5 Spirit", stats = { spi = 5 }, mats = { lMystic = 1 } },
    { "wrist", 190, "Enchant Bracer - Stamina", "+5 Stamina", stats = { sta = 5 }, mats = { soul = 3 } },
    { "wrist", 200, "Enchant Bracer - Strength", "+5 Strength", stats = { str = 5 }, mats = { vision = 1 } },
    { "wrist", 225, "Enchant Bracer - Agility", "+5 Agility", stats = { agi = 5 }, mats = { vision = 1 }, rare = true },
    { "wrist", 225, "Enchant Bracer - Lesser Healing Power", "+16 Healing and +6 Spell Damage", stats = { heal = 16, damageDone = 6 }, mats = { lMystic = 2 }, rare = true },
    { "wrist", 230, "Enchant Bracer - Intellect", "+5 Intellect", stats = { int = 5 }, mats = { lNether = 1 } },
    { "wrist", 240, "Enchant Bracer - Greater Spirit", "+7 Spirit", stats = { spi = 7 }, mats = { lNether = 1, vision = 1 }, rare = true },
    { "wrist", 255, "Enchant Bracer - Deflection", "+7 Defense", stats = { defense = 7 }, mats = { lNether = 2, dream = 1 }, rare = true },
    { "wrist", 260, "Enchant Bracer - Greater Agility", "+7 Agility", stats = { agi = 7 }, mats = { dream = 3, lNether = 1 }, rare = true },
    { "wrist", 260, "Enchant Bracer - Greater Strength", "+7 Strength", stats = { str = 7 }, mats = { lNether = 2, dream = 1 } },
    { "wrist", 265, "Enchant Bracer - Greater Stamina", "+7 Stamina", stats = { sta = 7 }, mats = { dream = 3 }, rare = true },
    { "wrist", 275, "Enchant Bracer - Greater Intellect", "+7 Intellect", stats = { int = 7 }, mats = { lEternal = 2 }, rare = true },
    { "wrist", 290, "Enchant Bracer - Superior Spirit", "+9 Spirit", stats = { spi = 9 }, mats = { lEternal = 2, dream = 7 }, rare = true },
    { "wrist", 310, "Enchant Bracer - Mana Regeneration", "+4 Mana per 5 sec", stats = { mp5 = 4 }, mats = { illusion = 16, gEternal = 4, water = 2 }, rare = true },
    { "wrist", 315, "Enchant Bracer - Superior Agility", "+9 Agility", stats = { agi = 9 }, mats = { illusion = 3, gEternal = 3, lBrilliant = 1 }, rare = true },
    { "wrist", 315, "Enchant Bracer - Superior Strength", "+9 Strength", stats = { str = 9 }, mats = { illusion = 6, gEternal = 6 }, rare = true },
    { "wrist", 320, "Enchant Bracer - Healing Power", "+24 Healing and +8 Spell Damage", stats = { heal = 24, damageDone = 8 }, mats = { lBrilliant = 2, illusion = 20, gEternal = 4, living = 6 }, rare = true },
    { "wrist", 320, "Enchant Bracer - Superior Intellect", "+9 Intellect", stats = { int = 9 }, mats = { gEternal = 10 }, rare = true },
    { "wrist", 320, "Enchant Bracer - Superior Stamina", "+9 Stamina", stats = { sta = 9 }, mats = { illusion = 15 }, rare = true },
    { "wrist", 320, "Enchant Bracer - Superior Deflection", "+9 Defense", stats = { defense = 9 }, mats = { lBrilliant = 3 }, rare = true },

    { "chest", 70, "Enchant Chest - Inferior Stamina", "+1 Stamina", stats = { sta = 1 }, mats = { strange = 1 } },
    { "chest", 80, "Enchant Chest - Minor Intellect", "+1 Intellect", stats = { int = 1 }, mats = { lMagic = 1 }, rare = true },
    { "chest", 105, "Enchant Chest - Lesser Stamina", "+3 Stamina", stats = { sta = 3 }, mats = { lMagic = 1, strange = 1 } },
    { "chest", 115, "Enchant Chest - Lesser Intellect", "+3 Intellect", stats = { int = 3 }, mats = { lMagic = 2 }, rare = true },
    { "chest", 145, "Enchant Chest - Stamina", "+4 Stamina", stats = { sta = 4 }, mats = { strange = 2, lAstral = 1 } },
    { "chest", 170, "Enchant Chest - Intellect", "+4 Intellect", stats = { int = 4 }, mats = { gAstral = 1 } },
    { "chest", 175, "Enchant Chest - Minor Stats", "+2 All Stats", stats = { str = 2, agi = 2, sta = 2, int = 2, spi = 2 }, mats = { lAstral = 1, soul = 1, lGlimmering = 1 } },
    { "chest", 180, "Enchant Chest - Greater Stamina", "+6 Stamina", stats = { sta = 6 }, mats = { soul = 2 } },
    { "chest", 205, "Enchant Chest - Greater Intellect", "+6 Intellect", stats = { int = 6 }, mats = { lMystic = 1 } },
    { "chest", 240, "Enchant Chest - Superior Stamina", "+8 Stamina", stats = { sta = 8 }, mats = { vision = 3 } },
    { "chest", 250, "Enchant Chest - Superior Intellect", "+8 Intellect", stats = { int = 8 }, mats = { gNether = 1 } },
    { "chest", 265, "Enchant Chest - Stats", "+3 All Stats", stats = { str = 3, agi = 3, sta = 3, int = 3, spi = 3 }, mats = { lRadiant = 1, dream = 1, gNether = 1 } },
    { "chest", 295, "Enchant Chest - Major Stamina", "+10 Stamina", stats = { sta = 10 }, mats = { illusion = 6, sBrilliant = 1 }, rare = true },
    { "chest", 310, "Enchant Chest - Major Intellect", "+10 Intellect", stats = { int = 10 }, mats = { gEternal = 3, sBrilliant = 1 }, rare = true },
    { "chest", 320, "Enchant Chest - Greater Stats", "+4 All Stats", stats = { str = 4, agi = 4, sta = 4, int = 4, spi = 4 }, mats = { lBrilliant = 4, illusion = 15, gEternal = 10 }, rare = true },

    { "hands", 230, "Enchant Gloves - Agility", "+7 Agility", stats = { agi = 7 }, mats = { vision = 1 } },
    { "hands", 245, "Enchant Gloves - Strength", "+7 Strength", stats = { str = 7 }, mats = { vision = 2, lNether = 1 } },
    { "hands", 270, "Enchant Gloves - Minor Haste", "+1% Attack and Casting Speed", stats = { haste = 1 }, mats = { lRadiant = 1, wildvine = 1 } },
    { "hands", 290, "Enchant Gloves - Greater Agility", "+10 Agility", stats = { agi = 10 }, mats = { lEternal = 2, illusion = 2 }, rare = true },
    { "hands", 315, "Enchant Gloves - Greater Strength", "+10 Strength", stats = { str = 10 }, mats = { gEternal = 4, illusion = 4 }, rare = true },
    { "hands", 320, "Enchant Gloves - Superior Agility", "+15 Agility", stats = { agi = 15 }, mats = { nexus = 3, lBrilliant = 8, air = 4 }, rare = true },
    { "hands", 320, "Enchant Gloves - Superior Strength", "+15 Strength", stats = { str = 15 }, mats = { nexus = 4, gEternal = 8, earth = 2 }, rare = true },
    { "hands", 320, "Enchant Gloves - Healing Power", "+35 Healing and +12 Spell Damage", stats = { heal = 35, damageDone = 12 }, mats = { nexus = 3, lBrilliant = 8, orb = 1 }, rare = true },
    { "hands", 320, "Enchant Gloves - Fire Power", "+20 Fire Spell Damage", stats = { spFire = 20 }, mats = { nexus = 2, lBrilliant = 10, fire = 4 }, rare = true },
    { "hands", 320, "Enchant Gloves - Frost Power", "+20 Frost Spell Damage", stats = { spFrost = 20 }, mats = { nexus = 3, lBrilliant = 10, water = 4 }, rare = true },
    { "hands", 320, "Enchant Gloves - Shadow Power", "+20 Shadow Spell Damage", stats = { spShadow = 20 }, mats = { nexus = 3, lBrilliant = 10, undeath = 6 }, rare = true },
    { "hands", 320, "Enchant Gloves - Arcane Power", "+20 Arcane Spell Damage", stats = { spArcane = 20 }, mats = { shadow = 1, lBrilliant = 5, nexus = 2 }, rare = true },
    { "hands", 320, "Enchant Gloves - Holy Power", "+20 Holy Spell Damage", stats = { spHoly = 20 }, mats = { nexus = 2, lBrilliant = 5, holyWater = 2, stitching = 1 }, rare = true },
    { "hands", 320, "Enchant Gloves - Natural Power", "+20 Nature Spell Damage", stats = { spNature = 20 }, mats = { lBrilliant = 5, nexus = 2, deathLotus = 4 }, rare = true },

    { "feet", 150, "Enchant Boots - Minor Agility", "+3 Agility", stats = { agi = 3 }, mats = { strange = 3, lAstral = 1 }, rare = true },
    { "feet", 150, "Enchant Boots - Minor Stamina", "+3 Stamina", stats = { sta = 3 }, mats = { strange = 4 } },
    { "feet", 180, "Enchant Boots - Lesser Agility", "+4 Agility", stats = { agi = 4 }, mats = { soul = 1 } },
    { "feet", 190, "Enchant Boots - Lesser Stamina", "+4 Stamina", stats = { sta = 4 }, mats = { soul = 2 } },
    { "feet", 210, "Enchant Boots - Lesser Spirit", "+4 Spirit", stats = { spi = 4 }, mats = { lMystic = 2 }, rare = true },
    { "feet", 235, "Enchant Boots - Stamina", "+5 Stamina", stats = { sta = 5 }, mats = { vision = 2 } },
    { "feet", 245, "Enchant Boots - Minor Speed", "Slight increase to movement speed", pace = 3, mats = { aquamarine = 1, lNether = 1, sRadiant = 1 } },
    { "feet", 255, "Enchant Boots - Agility", "+5 Agility", stats = { agi = 5 }, mats = { gNether = 1 } },
    { "feet", 280, "Enchant Boots - Greater Stamina", "+7 Stamina", stats = { sta = 7 }, mats = { dream = 6 }, rare = true },
    { "feet", 295, "Enchant Boots - Spirit", "+5 Spirit", stats = { spi = 5 }, mats = { lEternal = 1, gEternal = 2 }, rare = true },
    { "feet", 315, "Enchant Boots - Greater Agility", "+7 Agility", stats = { agi = 7 }, mats = { gEternal = 8 }, rare = true },

    { "cloak", 135, "Enchant Cloak - Minor Agility", "+3 Agility", stats = { agi = 3 }, mats = { lAstral = 1 }, rare = true },
    { "cloak", 175, "Enchant Cloak - Defense", "+30 Armor", stats = { armor = 30 }, mats = { sGlowing = 1, soul = 1 } },
    { "cloak", 225, "Enchant Cloak - Greater Defense", "+60 Armor", stats = { armor = 60 }, mats = { vision = 1 } },
    { "cloak", 245, "Enchant Cloak - Lesser Agility", "+3 Agility", stats = { agi = 3 }, mats = { lNether = 1 }, rare = true },
    { "cloak", 305, "Enchant Cloak - Superior Defense", "+70 Armor", stats = { armor = 70 }, mats = { illusion = 8 }, rare = true },
    { "cloak", 320, "Enchant Cloak - Dodge", "+1% Dodge", stats = { dodge = 1 }, mats = { nexus = 3, lBrilliant = 8, guardian = 8 }, rare = true },

    { "neck", 210, "Enchant Necklace - Agility", "+5 Agility", stats = { agi = 5 }, mats = { gNether = 2, lRadiant = 2, dream = 6, acid = 4, magenta = 2 }, rare = true },
    { "neck", 210, "Enchant Necklace - Strength", "+5 Strength", stats = { str = 5 }, mats = { gNether = 4, lRadiant = 2, dream = 10, acid = 4, bauxite = 4 }, rare = true },
    { "neck", 210, "Enchant Necklace - Deflection", "+5 Defense", stats = { defense = 5 }, mats = { gNether = 8, lRadiant = 2, dream = 2, cerulean = 2, magenta = 2 }, rare = true },
    { "neck", 210, "Enchant Necklace - Healing Power", "+11 Healing and +4 Spell Damage", stats = { heal = 11, damageDone = 4 }, mats = { gNether = 3, lRadiant = 2, dream = 4, pyrite = 4, rosecap = 4 }, rare = true },
    { "neck", 210, "Enchant Necklace - Spell Power", "+6 Spell Damage and Healing", stats = { sp = 6, heal = 6 }, mats = { gNether = 5, lRadiant = 2, dream = 8, cerulean = 2, magenta = 2 }, rare = true },

    { "shield", 130, "Enchant Shield - Minor Stamina", "+3 Stamina", stats = { sta = 3 }, mats = { strange = 1, lAstral = 1 } },
    { "shield", 140, "Enchant Shield - Lesser Protection", "+30 Armor", stats = { armor = 30 }, mats = { strange = 1, sGlimmering = 1 }, rare = true },
    { "shield", 155, "Enchant Shield - Lesser Spirit", "+3 Spirit", stats = { spi = 3 }, mats = { strange = 2, lAstral = 1 } },
    { "shield", 175, "Enchant Shield - Lesser Stamina", "+5 Stamina", stats = { sta = 5 }, mats = { lMystic = 1 } },
    { "shield", 200, "Enchant Shield - Spirit", "+5 Spirit", stats = { spi = 5 }, mats = { lMystic = 1, vision = 1 }, rare = true },
    { "shield", 230, "Enchant Shield - Stamina", "+7 Stamina", stats = { sta = 7 }, mats = { vision = 2 } },
    { "shield", 250, "Enchant Shield - Greater Spirit", "+7 Spirit", stats = { spi = 7 }, mats = { lNether = 2, dream = 1 }, rare = true },
    { "shield", 285, "Enchant Shield - Greater Stamina", "+9 Stamina", stats = { sta = 9 }, mats = { dream = 6 }, rare = true },
    { "shield", 300, "Enchant Shield - Superior Spirit", "+9 Spirit", stats = { spi = 9 }, mats = { gEternal = 2, illusion = 4 }, rare = true },

    { "weapon", 120, "Enchant Weapon - Minor Striking", "+1 Weapon Damage", wpn = 1, alsoTwo = true, mats = { lMagic = 1, strange = 1, sGlimmering = 1 } },
    { "weapon", 140, "Enchant Weapon - Revelation", "Chance when a spell fails to crit: your next spell is a critical strike", roles = { caster = 14, healer = 8 }, alsoTwo = true, mats = { gAstral = 2, soul = 8, lGlimmering = 6, cerulean = 2, acid = 4 }, rare = true },
    { "weapon", 140, "Enchant Weapon - Recovery", "When you are parried or dodged: heal for 5% of your health", roles = { melee = 6, tank = 10 }, alsoTwo = true, mats = { silver = 4, gAstral = 6, soul = 6, lGlimmering = 4, pyrite = 4 }, rare = true },
    { "weapon", 165, "Enchant Weapon - Lesser Striking", "+2 Weapon Damage", wpn = 2, alsoTwo = true, mats = { soul = 1, lGlimmering = 1 } },
    { "weapon", 210, "Enchant Weapon - Winter's Might", "+15 Frost Spell Damage", stats = { spFrost = 15 }, alsoTwo = true, mats = { wintersbite = 1, gMystic = 1, vision = 1, lGlowing = 1 }, rare = true },
    { "weapon", 215, "Enchant Weapon - Striking", "+3 Weapon Damage", wpn = 3, alsoTwo = true, mats = { gMystic = 1, lGlowing = 1 } },
    { "weapon", 265, "Enchant Weapon - Greater Striking", "+4 Weapon Damage", wpn = 4, alsoTwo = true, mats = { gNether = 1, lRadiant = 1 } },
    { "weapon", 285, "Enchant Weapon - Fiery Weapon", "Often strikes for extra Fire damage", roles = { melee = 18, tank = 8 }, alsoTwo = true, mats = { fire = 1, sRadiant = 2 }, rare = true },
    { "weapon", 310, "Enchant Weapon - Agility", "+15 Agility", stats = { agi = 15 }, alsoTwo = true, mats = { air = 2, lBrilliant = 6, gEternal = 6, illusion = 4 }, rare = true },
    { "weapon", 310, "Enchant Weapon - Strength", "+15 Strength", stats = { str = 15 }, alsoTwo = true, mats = { earth = 2, lBrilliant = 6, gEternal = 6, illusion = 4 }, rare = true },
    { "weapon", 320, "Enchant Weapon - Crusader", "Often heals you and increases Strength", roles = { melee = 36, tank = 28 }, alsoTwo = true, mats = { lBrilliant = 4, orb = 2 }, rare = true },
    { "weapon", 320, "Enchant Weapon - Lifestealing", "Often steals health from the target", roles = { melee = 20, tank = 24 }, alsoTwo = true, mats = { living = 6, undeath = 6, lBrilliant = 6 }, rare = true },
    { "weapon", 320, "Enchant Weapon - Healing Power", "+55 Healing and +19 Spell Damage", stats = { heal = 55, damageDone = 19 }, alsoTwo = true, mats = { water = 6, living = 6, orb = 1, lBrilliant = 4, gEternal = 8 }, rare = true },
    { "weapon", 320, "Enchant Weapon - Spell Power", "+30 Spell Damage", stats = { sp = 30 }, alsoTwo = true, mats = { fire = 4, water = 4, air = 4, pearl = 2, lBrilliant = 4, gEternal = 12 }, rare = true },
    { "weapon", 320, "Enchant Weapon - Mighty Intellect", "+22 Intellect", stats = { int = 22 }, alsoTwo = true, mats = { lBrilliant = 15, gEternal = 12, illusion = 20 }, rare = true },
    { "weapon", 320, "Enchant Weapon - Mighty Spirit", "+22 Spirit", stats = { spi = 22 }, alsoTwo = true, mats = { lBrilliant = 10, gEternal = 8, illusion = 15 }, rare = true },
    { "weapon", 320, "Enchant Weapon - Superior Striking", "+5 Weapon Damage", wpn = 5, alsoTwo = true, mats = { lBrilliant = 2, gEternal = 10 }, rare = true },

    { "two", 130, "Enchant 2H Weapon - Lesser Intellect", "+5 Intellect", stats = { int = 5 }, mats = { lMagic = 4 } },
    { "two", 130, "Enchant 2H Weapon - Minor Impact", "+4 Weapon Damage", wpn = 4, mats = { strange = 1, sGlimmering = 1 } },
    { "two", 135, "Enchant 2H Weapon - Lesser Spirit", "+5 Spirit", stats = { spi = 5 }, mats = { strange = 3, lAstral = 1 }, rare = true },
    { "two", 170, "Enchant 2H Weapon - Lesser Impact", "+5 Weapon Damage", wpn = 5, mats = { soul = 1, lGlimmering = 1 } },
    { "two", 220, "Enchant 2H Weapon - Impact", "+6 Weapon Damage", wpn = 6, mats = { vision = 2, lGlowing = 1 } },
    { "two", 230, "Enchant 2H Weapon - Lesser Agility", "+15 Agility", stats = { agi = 15 }, mats = { vision = 2, lGlowing = 1, lNether = 1 }, rare = true },
    { "two", 240, "Enchant 2H Weapon - Lesser Strength", "+15 Strength", stats = { str = 15 }, mats = { vision = 1, lGlowing = 1, lNether = 2 }, rare = true },
    { "two", 260, "Enchant 2H Weapon - Greater Impact", "+7 Weapon Damage", wpn = 7, mats = { dream = 1, lRadiant = 1 } },
    { "two", 290, "Enchant 2H Weapon - Strength", "+25 Strength", stats = { str = 25 }, mats = { arcaneCrystal = 4, lBrilliant = 8, gEternal = 10, illusion = 8 }, rare = true },
    { "two", 310, "Enchant 2H Weapon - Agility", "+25 Agility", stats = { agi = 25 }, mats = { air = 4, lBrilliant = 10, gEternal = 6, illusion = 14 }, rare = true },
    { "two", 315, "Enchant 2H Weapon - Superior Impact", "+9 Weapon Damage", wpn = 9, mats = { lBrilliant = 4, illusion = 10 }, rare = true },
    { "two", 320, "Enchant 2H Weapon - Major Intellect", "+9 Intellect", stats = { int = 9 }, mats = { lBrilliant = 2, gEternal = 12 }, rare = true },
    { "two", 320, "Enchant 2H Weapon - Major Spirit", "+9 Spirit", stats = { spi = 9 }, mats = { lBrilliant = 2, gEternal = 12 }, rare = true },
    { "two", 320, "Enchant 2H Weapon - Mighty Spell Power", "+55 Spell Damage and Healing", stats = { sp = 55, heal = 55 }, mats = { earth = 4, undeath = 4, gEternal = 6, nexus = 2, felCrystal = 2, torbernite = 2 }, rare = true },

    { "chest hands feet legs", 30, "Light Armor Kit", "+1 Stamina and +8 Armor", stats = { sta = 1, armor = 8 }, kit = 2304 },
    { "chest hands feet legs", 80, "Forceful Medium Armor Kit", "+4 Attack Power and +16 Armor", stats = { ap = 4, armor = 16 }, level = 15, kit = 252437 },
    { "chest hands feet legs", 80, "Mystic Medium Armor Kit", "+2 Spell Power and +16 Armor", stats = { sp = 2, armor = 16 }, level = 15, kit = 252436 },
    { "chest hands feet legs", 90, "Medium Armor Kit", "+2 Stamina and +16 Armor", stats = { sta = 2, armor = 16 }, level = 5, kit = 2313 },
    { "chest hands feet legs", 145, "Heavy Armor Kit", "+3 Stamina and +24 Armor", stats = { sta = 3, armor = 24 }, level = 20, minIlvl = 15, kit = 4265 },
    { "chest hands feet legs", 155, "Forceful Heavy Armor Kit", "+6 Attack Power and +24 Armor", stats = { ap = 6, armor = 24 }, level = 30, minIlvl = 15, kit = 252453 },
    { "chest hands feet legs", 155, "Mystic Heavy Armor Kit", "+4 Spell Power and +24 Armor", stats = { sp = 4, armor = 24 }, level = 30, minIlvl = 15, kit = 252452 },
    { "chest hands feet legs", 195, "Thick Armor Kit", "+4 Stamina and +32 Armor", stats = { sta = 4, armor = 32 }, level = 30, minIlvl = 25, kit = 8173 },
    { "chest hands feet legs", 205, "Forceful Thick Armor Kit", "+8 Attack Power and +32 Armor", stats = { ap = 8, armor = 32 }, level = 40, minIlvl = 25, kit = 252463 },
    { "chest hands feet legs", 205, "Mystic Thick Armor Kit", "+5 Spell Power and +32 Armor", stats = { sp = 5, armor = 32 }, level = 40, minIlvl = 25, kit = 252462 },
    { "chest hands feet legs", 225, "Rugged Armor Kit", "+5 Stamina and +40 Armor", stats = { sta = 5, armor = 40 }, level = 40, minIlvl = 35, kit = 15564 },
    { "chest hands feet legs", 235, "Forceful Rugged Armor Kit", "+10 Attack Power and +40 Armor", stats = { ap = 10, armor = 40 }, level = 50, minIlvl = 35, kit = 252488 },
    { "chest hands feet legs", 235, "Mystic Rugged Armor Kit", "+6 Spell Power and +40 Armor", stats = { sp = 6, armor = 40 }, level = 50, minIlvl = 35, kit = 252487 },
    { "chest hands feet legs", 300, "Core Armor Kit", "+3 Defense", stats = { defense = 3 }, level = 50, kit = 18251 },

    { "head legs", 1, "Lesser Arcanum of Voracity", "+8 Agility", stats = { agi = 8 }, level = 55, libram = 11737, mats = { diamond = 1, tuber = 4, crystalForce = 4 }, giver = "lesser" },
    { "head legs", 1, "Lesser Arcanum of Voracity", "+8 Strength", stats = { str = 8 }, level = 55, libram = 11737, mats = { diamond = 1, tuber = 4, crystalForce = 4 }, giver = "lesser" },
    { "head legs", 1, "Lesser Arcanum of Voracity", "+8 Stamina", stats = { sta = 8 }, level = 55, libram = 11737, mats = { diamond = 1, tuber = 4, crystalForce = 4 }, giver = "lesser" },
    { "head legs", 1, "Lesser Arcanum of Voracity", "+8 Intellect", stats = { int = 8 }, level = 55, libram = 11737, mats = { diamond = 1, tuber = 4, crystalForce = 4 }, giver = "lesser" },
    { "head legs", 1, "Lesser Arcanum of Voracity", "+8 Spirit", stats = { spi = 8 }, level = 55, libram = 11737, mats = { diamond = 1, tuber = 4, crystalForce = 4 }, giver = "lesser" },
    { "head legs", 1, "Lesser Arcanum of Constitution", "+150 Health", stats = { health = 150 }, level = 55, libram = 11733, mats = { diamond = 1, breath = 4, cocktail = 1 }, giver = "lesser" },
    { "head legs", 1, "Lesser Arcanum of Rumination", "+150 Mana", stats = { mana = 150 }, level = 55, libram = 11732, mats = { diamond = 1, blackBlood = 1, gum = 1 }, giver = "lesser" },
    { "head legs", 1, "Lesser Arcanum of Tenacity", "+125 Armor", stats = { armor = 125 }, level = 55, libram = 11734, mats = { diamond = 1, crystalWard = 4, kajal = 1 }, giver = "lesser" },
    { "head legs", 1, "Arcanum of Rapidity", "+1% Haste", stats = { haste = 1 }, level = 55, libram = 18332, mats = { pristine = 1, lBrilliant = 2, blood = 2 }, giver = "lydros" },
    { "head legs", 1, "Arcanum of Focus", "+12 Spell Damage and Healing", stats = { sp = 12, heal = 12 }, level = 55, libram = 18333, mats = { pristine = 1, lBrilliant = 4, shadow = 2 }, giver = "lydros" },
    { "head legs", 1, "Arcanum of Protection", "+1% Dodge", stats = { dodge = 1 }, level = 55, libram = 18334, mats = { pristine = 1, lBrilliant = 2, stitching = 1 }, giver = "lydros" },

    { "ranged", 30, "Crude Scope", "+1 Ranged Weapon Damage", rng = 1, level = 5, kit = 4405 },
    { "ranged", 90, "Standard Scope", "+2 Ranged Weapon Damage", rng = 2, level = 10, kit = 4406 },
    { "ranged", 180, "Accurate Scope", "+3 Ranged Weapon Damage", rng = 3, level = 20, kit = 4407 },
    { "ranged", 210, "Deadly Scope", "+5 Ranged Weapon Damage", rng = 5, level = 30, kit = 10546 },
    { "ranged", 240, "Sniper Scope", "+7 Ranged Weapon Damage", rng = 7, level = 40, kit = 10548 },
}

-- Ce qui ne s'achète pas, en plus de ce que Hours.lua connaît déjà : le donjon
-- et combien on en rapporte par run, sinon la durée d'une quête en extérieur.
local GATHERED = {
    [13180] = { instance = "Stratholme: Living", each = 2 },
    [11752] = { instance = "Blackrock Depths", each = 1 },
    [11753] = { instance = "Blackrock Depths", each = 1 },
    [11563] = { tip = "Quests of the pylons in Un'Goro Crater. Rough estimate." },
    [11564] = { tip = "Quests of the pylons in Un'Goro Crater. Rough estimate." },
    [11951] = { tip = "On the healed plants of Felwood. Rough estimate." },
    [11952] = { tip = "On the healed plants of Felwood. Rough estimate." },
    [8411] = { tip = "Quests of the Bloodmages in the Blasted Lands. Rough estimate." },
    [8424] = { tip = "Quests of the Bloodmages in the Blasted Lands. Rough estimate." },
}

-- À qui rendre un arcane. fee : en cuivre.
local GIVERS = {
    lesser = { text = "Turn in the libram to Mathredis Firestar, in the Burning Steppes", fee = 30 * 10000 },
    -- Elven Legends (Horde, Alliance) ouvre ces quêtes.
    lydros = { text = "Turn in the libram to Lorekeeper Lydros, in the library of Dire Maul", before = { 7481, 7482 },
        tip = "He only takes it after the quest Elven Legends, in Feralas." },
}

-- Le rôle de chaque spé, pour les effets spéciaux (table privée de GearQuest).
local ROLE = {
    PALADIN = { holy = "healer", protection = "tank", retribution = "melee", shockadin = "caster", levelling_1_9 = "melee" },
    PRIEST = { holy = "healer", discipline = "healer", shadow = "caster", levelling_1_9 = "caster" },
    DRUID = { restoration = "healer", balance = "caster", feral = "melee", bear = "tank", levelling_1_9 = "melee" },
    SHAMAN = { restoration = "healer", elemental = "caster", enhancement = "melee", enhancement_tank = "tank", levelling_1_9 = "melee" },
    MAGE = setmetatable({}, { __index = function() return "caster" end }),
    WARLOCK = setmetatable({}, { __index = function() return "caster" end }),
    ROGUE = setmetatable({}, { __index = function() return "melee" end }),
    WARRIOR = { arms = "melee", fury = "melee", protection = "tank", levelling_1_9 = "melee" },
    HUNTER = setmetatable({}, { __index = function() return "ranged" end }),
}

local MIN_GAIN = 0.05
-- Le pourboire de l'enchanteur : une part du prix de tous les composants, y
-- compris ceux que le joueur a déjà.
local TIP = 0.2

for _, row in ipairs(ROWS) do
    row.slots, row.skill, row.name, row.effect = {}, row[2], row[3], row[4]
    for slot in row[1]:gmatch("%a+") do
        row.slots[slot] = true
    end
    row.slots.two = row.slots.two or row.alsoTwo
    -- « Enchant Weapon - Crusader » : Crusader.
    row.short = row.name:match(" %- (.+)$") or row.name
end

---------------------------------------------------------------------------
-- Les points
---------------------------------------------------------------------------

-- Lus une fois par calcul : les poids de la spé, les points de chaque ligne et
-- son coût.
local spec, points, costs, lists = nil, {}, {}, {}

local function Reset()
    spec, points, costs, lists = nil, {}, {}, {}
    local gq = _G.GearQuest
    local enchant = gq and gq.Enchant
    if type(enchant) ~= "table" or type(enchant.Weights) ~= "function" or type(enchant.Score) ~= "function" then
        return
    end
    local ok, weights, dps, dpsRanged, level, classFile, specId = pcall(enchant.Weights, enchant)
    if ok and type(weights) == "table" then
        -- Le poids de l'arme : celui des objets, corrigé pour certaines spés.
        spec = { weights = weights, dps = ns.SpecWeights().dps or dps or 0, ranged = dpsRanged or 0, level = level or 1,
            role = ROLE[classFile] and ROLE[classFile][specId] }
    end
end

local function Points(row)
    if not points[row] then
        points[row] = tonumber((core.GQCall("Enchant", "Score", row, spec.weights, spec.dps, spec.ranged, spec.role))) or 0
    end
    return points[row]
end

-- Le nom affiché : celui de GearQuest dans la langue du joueur.
function Enchants.Name(row)
    -- Lue sur un objet porté : elle n'a que le texte de l'info-bulle.
    if not row.name then
        return row.short
    end
    if row.kit then
        return GetItemInfo(row.kit) or row.name
    end
    local gq = _G.GearQuest
    local ok, name = pcall(gq and gq.TN or tostring, "enchant", row.name)
    return ok and type(name) == "string" and name ~= "enchant" and name ~= "" and name or row.name
end

function Enchants.ShortName(row)
    local name = Enchants.Name(row)
    return name:match(" %- (.+)$") or name
end

---------------------------------------------------------------------------
-- L'amélioration déjà posée. Le lien ne donne que son numéro : on compare
-- l'info-bulle de l'objet avec et sans elle, et on lit la ligne en plus.
---------------------------------------------------------------------------

-- Le lien sans enchantement, et son numéro.
local function Bare(link)
    local id = tonumber(link:match("item:%d+:(%d+)"))
    return (link:gsub("(item:%d+:)%d+", "%1", 1)), id and id > 0 and id or nil
end

local scanner
local function Lines(link)
    if not scanner then
        scanner = CreateFrame("GameTooltip", "GearAutopilotEnchantTooltip", UIParent, "GameTooltipTemplate")
    end
    scanner:SetOwner(UIParent, "ANCHOR_NONE")
    scanner:ClearLines()
    local lines = {}
    if pcall(scanner.SetHyperlink, scanner, link) then
        for i = 2, scanner:NumLines() do
            local line = _G["GearAutopilotEnchantTooltipTextLeft" .. i]
            local text = line and line:GetText()
            if type(text) == "string" then
                lines[#lines + 1] = (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            end
        end
    end
    scanner:Hide()
    return lines
end

-- Les mots des lignes « +9 Strength » ou « Strength +9 ». Les cinq stats de
-- base prennent aussi le nom du jeu dans sa langue. Le plus long d'abord.
local WORDS = {
    { "attack and casting speed", "haste" }, { "vitesse d'attaque et d'incantation", "haste" }, { "attack speed", "haste" },
    { "vitesse d'attaque", "haste" }, { "haste", "haste" }, { "hâte", "haste" },
    { "damage and healing", "sp", "heal" }, { "dégâts et soins", "sp", "heal" }, { "spell power", "sp", "heal" }, { "puissance des sorts", "sp", "heal" },
    { "fire", "spFire" }, { "frost", "spFrost" }, { "shadow", "spShadow" }, { "arcane", "spArcane" }, { "holy", "spHoly" }, { "nature", "spNature" },
    { "spell damage", "damageDone" }, { "dégâts des sorts", "damageDone" }, { "healing", "heal" }, { "soins", "heal" },
    { "ranged weapon damage", "rng" }, { "scope", "rng" }, { "weapon damage", "wpn" }, { "dégâts de l'arme", "wpn" }, { "damage", "wpn" }, { "dégâts", "wpn" },
    { "all stats", "all" }, { "toutes les caract", "all" }, { "stats", "all" },
    { "attack power", "ap" }, { "puissance d'attaque", "ap" }, { "mana per 5", "mp5" }, { "mana regen", "mp5" }, { "mana every 5", "mp5" },
    { "defense", "defense" }, { "défense", "defense" }, { "dodge", "dodge" }, { "esquive", "dodge" }, { "armor", "armor" }, { "armure", "armor" },
    { "health", "health" }, { "points de vie", "health" }, { "mana", "mana" },
    { "strength", "str" }, { "force", "str" }, { "agility", "agi" }, { "agilité", "agi" }, { "stamina", "sta" }, { "endurance", "sta" },
    { "intellect", "int" }, { "intelligence", "int" }, { "spirit", "spi" }, { "esprit", "spi" },
}
for i, key in ipairs({ "str", "agi", "sta", "int", "spi" }) do
    local name = _G["SPELL_STAT" .. i .. "_NAME"]
    if type(name) == "string" and name ~= "" then
        table.insert(WORDS, { name:lower(), key })
    end
end

local function AddStat(row, word, amount)
    for _, entry in ipairs(WORDS) do
        if word:find(entry[1], 1, true) then
            for i = 2, #entry do
                local key = entry[i]
                if key == "wpn" or key == "rng" then
                    row[key] = amount
                elseif key == "all" then
                    for _, stat in ipairs({ "str", "agi", "sta", "int", "spi" }) do
                        row.stats[stat] = amount
                    end
                else
                    row.stats[key] = amount
                end
            end
            return true
        end
    end
end

-- La ligne du tableau (ou une ligne fabriquée) que décrit ce texte.
local function Parse(text, slotKey)
    local lower = text:lower()
    -- D'abord les effets spéciaux : ils n'ont qu'un nom.
    local named
    for _, row in ipairs(ROWS) do
        if row.roles and row.slots[slotKey] and (not named or #row.short > #named.short)
            and (lower:find(row.short:lower(), 1, true) or lower:find(Enchants.ShortName(row):lower(), 1, true)) then
            named = row
        end
    end
    if named then
        return named
    end
    -- « Enchanted: +7 Strength » : le jeu met parfois un mot devant.
    local row, found = { stats = {}, short = text:match("^[^:+]+:%s*(.+)$") or text }, false
    -- « Reinforced (+10 Attack Power, +40 Armor) » : une part à la fois.
    local plain = lower:gsub("damage and healing", "spell power"):gsub("dégâts et soins", "puissance des sorts")
        :gsub("attack and casting", "attack"):gsub(" and ", ","):gsub(" et ", ","):gsub("[%(%)&/]", ",")
    for part in plain:gmatch("[^,]+") do
        local amount = tonumber(part:match("%+%s*(%d+)") or part:match("(%d+)%s*%%"))
        if amount and AddStat(row, part, amount) then
            found = true
        end
    end
    return found and row or nil
end

local reads = {}
Enchants.unread = {}

-- Les points de l'amélioration posée et son nom : 0 s'il n'y en a pas, nil si
-- on n'a pas su la lire (mieux vaut ne rien conseiller que la faire perdre).
local function Applied(link, slotKey)
    local bare, id = Bare(link)
    if not id then
        return 0
    end
    local key = id .. ":" .. slotKey
    if reads[key] == nil then
        local without, extra = {}, {}
        for _, text in ipairs(Lines(bare)) do
            without[text] = (without[text] or 0) + 1
        end
        local lines = Lines(link)
        for _, text in ipairs(lines) do
            if (without[text] or 0) > 0 then
                without[text] = without[text] - 1
            else
                extra[#extra + 1] = text
            end
        end
        -- Info-bulle vide : l'objet n'est pas encore chargé, on relira.
        if #lines == 0 then
            return nil
        end
        for _, text in ipairs(extra) do
            reads[key] = reads[key] or Parse(text, slotKey)
        end
        reads[key] = reads[key] or false
        Enchants.unread[id] = not reads[key] and (table.concat(extra, " / ") .. " [" .. slotKey .. "]") or nil
    end
    local row = reads[key]
    if not row then
        return nil
    end
    return Points(row), row
end

-- Les améliorations de l'équipement porté : si elles changent, le calcul est
-- à refaire.
function Enchants.Key()
    local ids = {}
    for slot = 1, 18 do
        local link = GetInventoryItemLink("player", slot)
        ids[slot] = link and select(2, Bare(link)) or 0
    end
    return table.concat(ids, ".")
end

---------------------------------------------------------------------------
-- Le coût
---------------------------------------------------------------------------

-- Un composant qui ne s'achète pas.
local function GatherStep(itemId, name, missing)
    local source = GATHERED[itemId] or shared.GATHERED[itemId]
    if not source then
        return nil
    end
    local step = { kind = "collect", name = GetItemInfo(itemId) or name, count = missing, tip = source.tip }
    if source.instance then
        step.instance, step.runs = source.instance, math.ceil(missing / source.each)
        step.hours = step.runs * (Hours.RunHours(source.instance))
    else
        step.hours = source.hours and missing * source.hours or Hours.Options().quest / 60
    end
    return step
end

-- Le temps, l'or et les étapes d'une amélioration, ou nil si un composant n'a
-- pas de prix. Les composants que le joueur a déjà ne coûtent rien.
local function Cost(row)
    if costs[row] ~= nil then
        return costs[row] or nil
    end
    costs[row] = false
    local list, steps, copper, extra, onSale, value = {}, {}, 0, 0, true, 0
    local function Need(itemId, count, name)
        local missing = math.max(0, count - shared.OwnedCount(itemId))
        local price, listed = shared.MarketPrice(itemId)
        value = value + count * (price or 0)
        local gather = missing > 0 and not price and GatherStep(itemId, name, missing)
        if gather then
            steps[#steps + 1], extra = gather, extra + gather.hours
        elseif missing > 0 and not price then
            return false
        else
            copper = copper + missing * (price or 0)
            onSale = onSale and (listed or missing == 0)
            list[#list + 1] = { itemId = itemId, name = name, count = count, missing = missing, copper = missing * (price or 0) }
        end
        return true
    end
    if row.kit or row.libram then
        if not Need(row.kit or row.libram, 1, row.kit and row.name or "Libram of " .. row.name:match("Arcanum of (.+)")) then
            return nil
        end
    end
    for key, count in pairs(row.mats or {}) do
        if not Need(MATERIALS[key][1], count, MATERIALS[key][2]) then
            return nil
        end
    end
    table.sort(list, function(a, b)
        if a.copper ~= b.copper then
            return a.copper > b.copper
        end
        return a.itemId < b.itemId
    end)
    table.sort(steps, function(a, b)
        return a.name < b.name
    end)
    local gold = shared.GoldPerHour()
    if not gold then
        return nil
    end
    local tip = (row.kit or row.libram) and 0 or math.floor(value * TIP + 0.5)
    local tipHours = tip / Hours.COPPER_PER_GOLD / gold
    -- Cinq minutes au moins pour l'ensemble, pourboire compris.
    local buying = math.max(shared.MIN_HOURS, copper / Hours.COPPER_PER_GOLD / gold + tipHours) - tipHours
    if copper > 0 then
        table.insert(steps, 1, { kind = "materials", kit = row.kit ~= nil, copper = copper, hours = buying, onSale = onSale })
    end
    local giver = GIVERS[row.giver]
    if giver then
        local quest = Hours.Options().quest / 60
        local fee = giver.fee or 0
        local hours, tip = quest + fee / Hours.COPPER_PER_GOLD / gold, giver.tip
        if giver.before then
            if core.IsQuestDone(giver.before[1]) or core.IsQuestDone(giver.before[2]) then
                tip = nil
            else
                hours = hours + quest
            end
        end
        extra, copper = extra + hours, copper + fee
        steps[#steps + 1] = { kind = "arcanum", text = giver.text, copper = fee > 0 and fee or nil, tip = tip, hours = hours }
    elseif row.kit then
        steps[#steps + 1] = { kind = "applykit" }
    else
        steps[#steps + 1] = { kind = "enchanter", row = row, copper = tip, hours = tipHours >= 1 / 60 and tipHours or nil }
        extra, copper = extra + tipHours, copper + tip
    end
    costs[row] = { hours = buying + extra, copper = copper, steps = steps, list = list,
        reliability = giver and "low" or onSale and "good" or "average" }
    return costs[row]
end

---------------------------------------------------------------------------
-- Ce qui va sur un objet
---------------------------------------------------------------------------

local function ItemLevel(link)
    local _, _, _, level = GetItemInfo(link)
    if type(level) == "number" and level > 1 then
        return level
    end
    local fact = core.GQCall("Data", "GetItemFact", tonumber(link:match("item:(%d+)")))
    return type(fact) == "table" and tonumber(fact.ilvl) or nil
end

-- Les améliorations utiles à cet objet, les plus fortes d'abord.
local function RowsFor(piece)
    local entry, link = piece.cand and piece.cand.entry, piece.link
    local slotKey = spec and link and core.GQCall("Enchant", "SlotKey", entry, link)
    if type(slotKey) ~= "string" then
        return {}, nil
    end
    local level = math.max(spec.level, piece.cand and piece.cand.level or 0)
    local itemLevel = ItemLevel(link)
    local key = ("%s:%d:%s"):format(slotKey, level, tostring(itemLevel))
    if not lists[key] then
        local list = {}
        for _, row in ipairs(ROWS) do
            if row.slots[slotKey] and Points(row) > MIN_GAIN and core.GQCall("Enchant", "Usable", row, level, itemLevel) and Cost(row) then
                list[#list + 1] = { row = row, points = Points(row), cost = Cost(row) }
            end
        end
        table.sort(list, function(a, b)
            if a.points ~= b.points then
                return a.points > b.points
            elseif a.cost.hours ~= b.cost.hours then
                return a.cost.hours < b.cost.hours
            elseif a.cost.copper ~= b.cost.copper then
                return a.cost.copper < b.cost.copper
            end
            return a.row.name .. a.row.effect < b.row.name .. b.row.effect
        end)
        lists[key] = list
    end
    return lists[key], slotKey
end

---------------------------------------------------------------------------
-- L'enchantement perdu avec l'objet remplacé
---------------------------------------------------------------------------

-- Changer un objet enchanté fait perdre son enchantement. Le moins coûteux des
-- deux choix est compté pour chaque objet :
--   - redo : le temps et l'or pour en remettre un au moins aussi bon ;
--   - lost : les points perdus, s'il vaut mieux s'en passer.
-- Un objet de l'équipement final est toujours enchanté : toujours redo.
function Enchants.Replace(candidates, destination, options)
    Reset()
    if not spec or not shared.GoldPerHour() then
        return
    end
    local final = {}
    for _, line in ipairs(destination.rows) do
        if line.cand then
            final[line.cand] = true
        end
    end
    for _, cand in ipairs(candidates) do
        shared.Pause()
        local old = 0
        for i = 1, 2 do
            local link = cand.baseLinks[i]
            if link and select(2, Bare(link)) then
                local _, slotKey = RowsFor({ link = link })
                old = old + (slotKey and Applied(link, slotKey) or 0)
            end
        end
        if old > MIN_GAIN then
            local rows, best = RowsFor({ cand = cand, link = cand.targetLink }), nil
            for _, option in ipairs(rows) do
                if option.points >= old - MIN_GAIN and (not best or option.cost.hours < best.cost.hours) then
                    best = option
                end
            end
            best = best or rows[1]
            local hours, lost = options[cand].hours, old
            if best then
                local missing = math.max(0, old - best.points)
                if final[cand] or (cand.gain - missing) / (hours + best.cost.hours) >= (cand.gain - old) / hours then
                    cand.redo, lost = { hours = best.cost.hours, copper = best.cost.copper }, missing
                end
            end
            if not final[cand] and lost > 0 then
                cand.lost = lost
                for slotName, score in pairs(cand.scores) do
                    cand.scores[slotName] = score - lost
                end
                cand.gain, cand.rawGain = cand.gain - lost, cand.rawGain - lost
            end
        end
    end
end

---------------------------------------------------------------------------
-- La place dans le chemin
---------------------------------------------------------------------------

-- segment : un objet porté pendant une partie du chemin (Hours.lua, BuildPath)
-- { piece, slotName, after et gone = rang des étapes qui le donnent et le
-- remplacent, till = heure de son remplacement, nil s'il est gardé }.
local function Choose(segment, index, clock, path, score)
    local speed = shared.FIGHT_SHARE / score
    -- Le but : la meilleure pour un objet gardé, sinon celle qui fait gagner
    -- le plus de temps d'ici à son remplacement.
    local goal, goalNet
    if not segment.till then
        goal = segment.rows[1]
        if goal.points - segment.points <= MIN_GAIN then
            return nil
        end
    else
        for _, option in ipairs(segment.rows) do
            local net = speed * (option.points - segment.points) * (segment.till - clock) - option.cost.hours
            if option.points - segment.points > MIN_GAIN and net > (goalNet or 0) then
                goal, goalNet = option, net
            end
        end
        if not goal then
            return nil
        end
    end
    -- Une moins chère peut servir en attendant que le tour du but arrive.
    local rate = (goal.points - segment.points) / goal.cost.hours
    local best, bestNet = goal, 0
    for _, option in ipairs(segment.rows) do
        local gain = option.points - segment.points
        if gain > MIN_GAIN and option.points < goal.points and gain / option.cost.hours > rate then
            local later, wait = (goal.points - option.points) / goal.cost.hours, 0
            for i = index + 1, #path do
                if path[i].rate > later then
                    wait = wait + path[i].spend
                end
            end
            if segment.till then
                wait = math.min(wait, segment.till - clock)
            end
            local net = speed * gain * wait - option.cost.hours
            if net > bestNet then
                best, bestNet = option, net
            end
        end
    end
    return best
end

local function BuildStep(segment, option)
    local piece = segment.piece
    local entry = piece.cand and piece.cand.entry
    local gain = option.points - segment.points
    local cost = option.cost
    local way = { kind = "single", hours = cost.hours, copper = cost.copper, steps = cost.steps, list = cost.list }
    local cand = {
        entry = { itemId = tonumber(piece.link:match("item:(%d+)")), suffix = entry and entry.suffix },
        targetLink = piece.link, baseLinks = {}, slotName = segment.slotName, listSlot = segment.slotName,
        gain = gain, rawGain = gain, scores = {},
    }
    local level = piece.cand and piece.cand.level
    return {
        kind = "single", key = "enchant:" .. segment.key .. ":" .. cand.entry.itemId .. ":" .. option.row.name, hours = cost.hours, way = way, rate = gain / cost.hours,
        items = { { cand = cand, way = way } }, reliability = cost.reliability, level = level, unlock = level and piece.cand.unlock or nil,
        enchant = { row = option.row, old = segment.old, lost = segment.points, points = option.points,
            itemName = entry and core.ItemName(entry, piece.link) or core.Suffix.WornName(piece.link) or "?" },
    }
end

-- Le chemin avec ses améliorations. Chaque étape passe quand son rang en
-- points par heure arrive, une fois l'objet obtenu.
function Enchants.Insert(path, segments, score)
    Reset()
    if not spec or not shared.GoldPerHour() then
        return path
    end
    local open = {}
    for _, segment in ipairs(segments) do
        shared.Pause()
        local rows, slotKey = RowsFor(segment.piece)
        if #rows > 0 then
            segment.rows, segment.points = rows, 0
            if not segment.piece.cand then
                segment.points, segment.old = Applied(segment.piece.link, slotKey)
            end
            if segment.points then
                open[#open + 1] = segment
            end
        end
    end
    local out, clock = {}, 0
    for index = 0, #path do
        local step, after = path[index], path[index + 1]
        if step then
            out[#out + 1] = step
            clock = math.max(clock + step.spend, step.done)
            score = score + step.won
        end
        while true do
            shared.Pause()
            local best, bestRate, bestSegment
            for _, segment in ipairs(open) do
                if segment.after <= index and index < (segment.gone or math.huge) and (not segment.till or segment.till > clock) then
                    local option = Choose(segment, index, clock, path, score)
                    local rate = option and (option.points - segment.points) / option.cost.hours
                    if rate and (not best or rate > bestRate) then
                        best, bestRate, bestSegment = option, rate, segment
                    end
                end
            end
            -- En attendant un niveau, tout ce qui sert peut se faire.
            if not best or after and bestRate < after.rate and not (after.unlock and after.unlock > clock) then
                break
            end
            out[#out + 1] = BuildStep(bestSegment, best)
            -- L'étape qui donne l'objet annonce ce qu'il faudra dépenser ensuite.
            local giver = bestSegment.piece.cand and path[bestSegment.after]
            if giver then
                local itemId = bestSegment.piece.cand.entry.itemId
                giver.follow = giver.follow or {}
                local follow = giver.follow[itemId] or { names = {}, copper = 0 }
                follow.names[#follow.names + 1] = Enchants.ShortName(best.row)
                follow.copper = follow.copper + best.cost.copper
                giver.follow[itemId] = follow
            end
            score = score + best.points - bestSegment.points
            bestSegment.points, bestSegment.old = best.points, best.row
            clock = clock + best.cost.hours
        end
    end
    return out
end

-- L'équipement final avec ses améliorations : ses points, et le nom de chacune.
function Enchants.Finish(destination, start)
    if not spec or not shared.GoldPerHour() then
        return
    end
    for _, piece in ipairs(start) do
        local _, slotKey = RowsFor(piece)
        destination.now = destination.now + (slotKey and Applied(piece.link, slotKey) or 0)
    end
    for _, line in ipairs(destination.rows) do
        local rows, slotKey = RowsFor(line)
        local worn, row = 0, nil
        if slotKey and not line.cand then
            worn, row = Applied(line.link, slotKey)
        end
        if worn and rows[1] and rows[1].points > worn + MIN_GAIN then
            worn, row = rows[1].points, rows[1].row
        end
        destination.goal = destination.goal + (worn or 0)
        line.enchant = row
    end
end

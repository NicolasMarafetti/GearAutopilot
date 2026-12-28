-- Gear Autopilot
-- Prend les premiers objets de GearQuest Forever par emplacement, calcule le vrai
-- gain en points (stats x poids de la spé, via GearQuest) par rapport à
-- l'objet porté, et affiche dans une fenêtre au style GearQuest l'objet qui
-- rapporte le plus.
--
-- S'appuie sur des fonctions internes de GearQuest Forever (voir
-- GQ_FUNCTIONS plus bas, testé avec TESTED_GQ_VERSION).

local ADDON_NAME, ns = ...
local L = ns.L

local TESTED_GQ_VERSION = "1.4.8"
local MAX_RETRIES = 6
local MAX_INFO_REFRESHES = 10

-- Apparence reprise de GearQuest (Log.lua).
local GQ_PATH = "Interface\\AddOns\\GearQuestForever\\"
local PARCHMENT_TEXTURE = GQ_PATH .. "Textures\\GQ-Parchment.png"
local LOGO_TEXTURE = "Interface\\AddOns\\GearAutopilot\\Logo.png"
local METAL_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local GOLD = { 0.90, 0.75, 0.28 }
local PANEL_BG = { 0.14, 0.10, 0.06, 1 }
local TITLE_FONTS = { "QuestTitleFont", "QuestFont_Super_Huge", "QuestFont_Huge", "QuestFont_Large" }
local HEADER_FONTS = { "QuestTitleFont", "QuestFont_Large", "QuestFont" }
local BODY_FONTS = { "QuestFont", "QuestFontNormalSmall", "QuestFont_Large" }
local REWARD_ICON_SIZE = 44

local FRAME_WIDTH = 420
local FRAME_HEIGHT = 540

local getItemStats = (C_Item and C_Item.GetItemStats) or GetItemStats
local getItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local getAddOnMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local getItemCountRaw = (C_Item and C_Item.GetItemCount) or GetItemCount
local function getItemCount(itemId)
    local ok, count = pcall(getItemCountRaw, itemId)
    return ok and tonumber(count) or 0
end

local state = {
    results = nil,
    pending = false,
    index = 1,
    message = nil,
    infoRefreshes = 0,
}
local refreshScheduled = false
local UI

local function Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Gear Autopilot|r : " .. text)
end

---------------------------------------------------------------------------
-- Réglages
---------------------------------------------------------------------------

local DEFAULT_MINIMAP_ANGLE = 215

local function DB()
    GearAutopilotDB = GearAutopilotDB or {}
    local db = GearAutopilotDB
    db.minimap = db.minimap or {}
    if db.minimap.angle == nil then
        db.minimap.angle = DEFAULT_MINIMAP_ANGLE
    end
    if db.notify == nil then
        db.notify = true
    end
    if db.tooltip == nil then
        db.tooltip = true
    end
    if db.tooltipDetail == nil then
        db.tooltipDetail = true
    end
    if db.hideHardQuests == nil then
        db.hideHardQuests = true
    end
    return db
end

---------------------------------------------------------------------------
-- Accès à GearQuest
---------------------------------------------------------------------------

-- Toutes les fonctions de GearQuest qu'on utilise. Les "required" sont
-- indispensables : sans elles, la fenêtre affiche un message d'erreur.
local GQ_FUNCTIONS = {
    { nil, "GetEffectiveClass", required = true },
    { "Data", "GetSlotsForClass", required = true },
    { "Data", "GetTopUpgradesForSlot", required = true },
    { "Data", "GetInventorySlots", required = true },
    { "Compare", "ScoreItemLinkStats", required = true },
    { nil, "GetEffectiveSpec" },
    { nil, "GetEffectiveLevel" },
    { nil, "GetSourceLabel" },
    { nil, "TL" },
    { "Data", "MakeSuffixTargetLink" },
    { "Data", "EnsureItemStats" },
    { "Data", "GetItemFact" },
    { "Custom", "Consume" },
    { "Data", "EntrySuffixMatchesLink" },
    { "Data", "ShowEntryItemTooltip" },
    { "Data", "SlotLabel" },
    { "Data", "ShownEntryName" },
    { "Data", "GetEntryDisplayName" },
    { "Data", "CanDualWield" },
    { "Data", "SanitizeText" },
    { "Data", "EntryListKey" },
    { "Data", "LinkFromTooltipData" },
    { "Data", "QuestChainSteps" },
    { "Data", "QuestStepTitle" },
    { "Log", "CraftedProfession" },
    { "Log", "CraftBindsOnPickup" },
    { "Log", "ReadProfessionRanks" },
    { "Equip", "IsItemDataCached" },
    { "Log", "FilteredWeaponEntries" },
    { "Log", "UnfilteredWeaponList" },
    { "Log", "WeaponShownInHunt" },
    { "Log", "HeldOffHandEntries" },
    { "Log", "GetActiveSlotListEntries" },
    { "Log", "GetSlotRankList" },
    { "Log", "ShouldHideFromActiveList" },
    { "Log", "EntrySourceAllowed" },
    { "Log", "EntryMatchesPlayStyle" },
    { "Log", "ArmorPassesFilter" },
    { "Log", "StatPassesFilter" },
    { "Log", "IsHuntRemoved" },
    { "Log", "RemoveHunt" },
    { "Log", "TrackHunt" },
    { "Log", "SelectHunt" },
    { "Log", "Show" },
    { "Log", "BuildDetailLines" },
    { "Log", "QuestRewardTooHard" },
    { "Log", "EntryRequiresInstance" },
    { "Log", "QuestRewardRecommendedLevel" },
}

local function FunctionName(part, method)
    return (part and (part .. ":") or "GearQuest:") .. method
end

local function HasGQ(part, method)
    local gq = _G.GearQuest
    local owner = gq and (part and gq[part] or gq)
    return type(owner) == "table" and type(owner[method]) == "function"
end

-- Erreurs des appels à GearQuest : gardées pour /autopilot status. Après le
-- chargement, la première erreur est signalée une fois dans le chat.
local errors, errorOrder = {}, {}
local warmedUp = false
local errorHintShown = false

local function NoteError(name, message)
    if not errors[name] then
        errorOrder[#errorOrder + 1] = name
    end
    errors[name] = tostring(message)
    if warmedUp and not errorHintShown then
        errorHintShown = true
        Print(L["A GearQuest call failed (%s). Click the speech bubble at the top of the Gear Autopilot window to send it to the author: the report is already written."]:format(name))
    end
end

-- Appelle GearQuest[part]:method(...) sans jamais propager d'erreur.
local function GQCall(part, method, ...)
    local gq = _G.GearQuest
    local owner = gq and (part and gq[part] or gq)
    local fn = type(owner) == "table" and owner[method]
    if type(fn) ~= "function" then
        return nil
    end
    local ok, a, b = pcall(fn, owner, ...)
    if ok then
        return a, b
    end
    NoteError(FunctionName(part, method), a)
    return nil
end

-- GearQuest.TL est une fonction simple (pas une méthode).
local function TL(text)
    local gq = _G.GearQuest
    if gq and type(gq.TL) == "function" then
        local ok, result = pcall(gq.TL, text)
        if ok and type(result) == "string" then
            return result
        end
        if not ok then
            NoteError("GearQuest.TL", result)
        end
    end
    return text
end

local function MissingFunctions()
    local missing = {}
    for _, f in ipairs(GQ_FUNCTIONS) do
        if not HasGQ(f[1], f[2]) then
            missing[#missing + 1] = FunctionName(f[1], f[2])
        end
    end
    return missing
end

local function GQVersion()
    local gq = _G.GearQuest
    return (gq and gq.VERSION) or (getAddOnMetadata and getAddOnMetadata("GearQuestForever", "Version")) or "?"
end

local function GetGQ()
    local gq = _G.GearQuest
    if not gq or not gq.Data or not gq.Compare then
        return nil, L["GearQuest Forever is not loaded."]
    end
    for _, f in ipairs(GQ_FUNCTIONS) do
        if f.required and not HasGQ(f[1], f[2]) then
            return nil, L["GearQuest has changed (function %s not found). Gear Autopilot needs an update."]:format(f[2])
        end
    end
    return gq
end

-- Une fois après la connexion : prévient si GearQuest a changé.
local function CheckCompatibility()
    if not _G.GearQuest then
        return
    end
    local missing = MissingFunctions()
    if #missing > 0 then
        Print(L["GearQuest %s may not work with this version of Gear Autopilot (tested with %s). Missing: %s. Details in Esc > Options > AddOns > Gear Autopilot."]
            :format(GQVersion(), TESTED_GQ_VERSION, table.concat(missing, ", ")))
    end
end

local function FormatNumber(value)
    local text = string.format("%.1f", value)
    if ns.IsFrench() then
        text = text:gsub("%.", ",")
    end
    return text
end

-- Objets à suffixe aléatoire ("of the Owl") : pour le lien fabriqué à partir
-- de GearQuest, le jeu ne donne pas toujours les stats du suffixe
-- (Buccaneer's Orb : 0 pt, donc jamais proposé). On les prend alors dans le
-- texte du suffixe de GearQuest ("+4-5 Intellect, +4-5 Spirit"), au bas de
-- la fourchette : le gain qu'on est sûr d'avoir avec ce suffixe.
local Suffix = {
    -- Noms anglais des données GearQuest -> clé du jeu (comme GetItemStats).
    STAT = {
        ["Strength"] = "ITEM_MOD_STRENGTH_SHORT",
        ["Agility"] = "ITEM_MOD_AGILITY_SHORT",
        ["Stamina"] = "ITEM_MOD_STAMINA_SHORT",
        ["Intellect"] = "ITEM_MOD_INTELLECT_SHORT",
        ["Spirit"] = "ITEM_MOD_SPIRIT_SHORT",
        ["Healing"] = "ITEM_MOD_SPELL_HEALING_DONE_SHORT",
        ["Spell Damage"] = "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
        ["Spell Damage and Healing"] = "ITEM_MOD_SPELL_POWER_SHORT",
        ["Arcane Spell Power"] = "ITEM_MOD_ARCANE_SPELL_POWER_SHORT",
        ["Fire Spell Power"] = "ITEM_MOD_FIRE_SPELL_POWER_SHORT",
        ["Frost Spell Power"] = "ITEM_MOD_FROST_SPELL_POWER_SHORT",
        ["Nature Spell Power"] = "ITEM_MOD_NATURE_SPELL_POWER_SHORT",
        ["Shadow Spell Power"] = "ITEM_MOD_SHADOW_SPELL_POWER_SHORT",
        ["Holy Damage"] = "ITEM_MOD_HOLY_SPELL_POWER_SHORT",
        ["Attack Power"] = "ITEM_MOD_ATTACK_POWER_SHORT",
        ["rap"] = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
        ["Mana per 5"] = "ITEM_MOD_MANA_REGENERATION_SHORT",
        ["Defense"] = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
        ["Nature Resistance"] = "RESISTANCE3_NAME",
        ["Shadow Resistance"] = "RESISTANCE5_NAME",
    },
    -- Lien fabriqué -> texte du suffixe dans GearQuest.
    byLink = {},
    -- Lien fabriqué -> nom anglais du suffixe ("of Shadow Wrath"), pour
    -- trouver ses stats dans le catalogue de GearQuest (voir Catalog).
    nameByLink = {},
    -- Suffixe sans numéro dans GearQuest -> notre numéro (voir TargetLink).
    marks = {},
    lastMark = 900000,
}

-- Les stats du jeu pour ce lien, complétées par le suffixe si le jeu ne l'a
-- pas compté (mêmes stats que l'objet sans suffixe).
function Suffix.Fill(link, stats)
    local range = type(link) == "string" and Suffix.byLink[link]
    local itemId = range and tonumber(link:match("item:(%d+)"))
    if not itemId then
        return stats
    end
    stats = type(stats) == "table" and stats or {}
    local ok, base = pcall(getItemStats, "item:" .. itemId)
    base = ok and type(base) == "table" and base or {}
    for key, value in pairs(stats) do
        if base[key] ~= value then
            return stats -- le jeu a compté le suffixe
        end
    end
    local filled = {}
    for key, value in pairs(stats) do
        filled[key] = value
    end
    for part in range:gmatch("[^,]+") do
        local low, name = part:match("^%s*%+(%d+)%-?%d*%s+(.-)%s*$")
        local key = name and Suffix.STAT[name]
        if key then
            filled[key] = (filled[key] or 0) + tonumber(low)
        end
    end
    return filled
end

local function TargetLink(entry)
    local link = GQCall("Data", "MakeSuffixTargetLink", entry)
    if not link then
        if type(entry.suffix) ~= "string" or entry.suffix == "" then
            return "item:" .. entry.itemId
        end
        -- GearQuest n'a pas le numéro de ce suffixe (deux sur trois). Le lien
        -- simple serait le même pour "of the Bear" et "of the Owl" : on met
        -- notre propre numéro dans le champ "exemplaire unique" (le 8e), qui
        -- ne change rien pour le jeu. Les stats viennent du catalogue.
        local key = entry.suffix .. "|" .. tostring(entry.suffixRange or "")
        if not Suffix.marks[key] then
            Suffix.lastMark = Suffix.lastMark + 1
            Suffix.marks[key] = Suffix.lastMark
        end
        link = ("item:%d:0:0:0:0:0:0:%d:0"):format(entry.itemId, Suffix.marks[key])
    end
    if type(entry.suffixRange) == "string" and entry.suffixRange ~= "" then
        Suffix.byLink[link] = entry.suffixRange
    end
    if type(entry.suffix) == "string" and entry.suffix ~= "" then
        Suffix.nameByLink[link] = entry.suffix
    end
    return link
end

local function IsCached(itemId)
    if HasGQ("Equip", "IsItemDataCached") then
        return GQCall("Equip", "IsItemDataCached", itemId) == true
    end
    return GetItemInfo(itemId) ~= nil
end

-- Les points d'un objet ne changent qu'avec la spé ou le niveau : on les garde
-- jusqu'au prochain calcul complet (utile pour les info-bulles). Un score de
-- 0 n'est pas gardé : l'objet n'est peut-être pas encore chargé.
local scoreCache = {}

-- Le score de Gear Autopilot suit les règles du catalogue de GearQuest
-- (CustomSpec.lua : Fold, StatScore, ScorePiece), avec les poids de ta spé,
-- et prend les stats dans ce catalogue quand l'objet y est (voir Catalog).
-- On ne prend plus le score en direct de GearQuest (ScoreItemLinkStats,
-- testé en 1.4.8) : il ignore le mana et la vie toutes les 5 s, la défense,
-- l'esquive, la parade et le blocage, et compte le critique et le toucher en
-- score (7 pour 0,5 %) avec un poids prévu pour des pourcentages.

-- Points de score pour 1 % au niveau 60. Mesurés en jeu : critique 14,
-- toucher 10, esquive 12. Les autres suivent la même table. La défense n'y est
-- pas : le jeu la donne déjà en points de défense, comme le catalogue
-- (Fingerbreaker Stamp : 6 dans le jeu et dans GearQuest).
local RATING_PER_UNIT = {
    crit = 14, spellCrit = 14,
    hit = 10, spellHit = 8,
    haste = 10, spellHaste = 10,
    dodge = 12, parry = 15, blockRating = 5,
    expertise = 2.5,
}

-- Clés de GetItemStats (sans ITEM_MOD_ ni _SHORT) -> clés du catalogue.
-- false : stat connue mais sans poids dans GearQuest.
local API_STAT = {
    STRENGTH = "str", AGILITY = "agi", STAMINA = "sta", INTELLECT = "int", SPIRIT = "spi",
    ATTACK_POWER = "ap", RANGED_ATTACK_POWER = "rap", FERAL_ATTACK_POWER = "feralAp",
    CRIT_RATING = "crit", CRIT_MELEE_RATING = "crit", CRIT_RANGED_RATING = "crit",
    CRIT_SPELL_RATING = "spellCrit",
    HIT_RATING = "hit", HIT_MELEE_RATING = "hit", HIT_RANGED_RATING = "hit",
    HIT_SPELL_RATING = "spellHit",
    HASTE_RATING = "haste", HASTE_MELEE_RATING = "haste", HASTE_RANGED_RATING = "haste",
    HASTE_SPELL_RATING = "spellHaste",
    DODGE_RATING = "dodge", PARRY_RATING = "parry", BLOCK_RATING = "blockRating",
    BLOCK_VALUE = "blockValue", DEFENSE_SKILL_RATING = "defense", EXPERTISE_RATING = "expertise",
    SPELL_POWER = "spellPower", SPELLPOWER = "spellPower",
    SPELL_HEALING_DONE = "heal", SPELL_DAMAGE_DONE = "damageDone",
    SHADOW_SPELL_POWER = "spShadow", FIRE_SPELL_POWER = "spFire", FROST_SPELL_POWER = "spFrost",
    NATURE_SPELL_POWER = "spNature", ARCANE_SPELL_POWER = "spArcane", HOLY_SPELL_POWER = "spHoly",
    -- Dégâts d'une école ("Augmente les dégâts des sorts d'Ombre de 37").
    SHADOW_DAMAGE_DONE = "spShadow", FIRE_DAMAGE_DONE = "spFire", FROST_DAMAGE_DONE = "spFrost",
    NATURE_DAMAGE_DONE = "spNature", ARCANE_DAMAGE_DONE = "spArcane", HOLY_DAMAGE_DONE = "spHoly",
    -- Résistances sous leur propre nom (le jeu les donne aussi en RESISTANCEn_NAME).
    SHADOW_RESISTANCE = "resShadow", FIRE_RESISTANCE = "resFire", FROST_RESISTANCE = "resFrost",
    NATURE_RESISTANCE = "resNature", ARCANE_RESISTANCE = "resArcane", HOLY_RESISTANCE = "resHoly",
    MANA_REGENERATION = "mp5", POWER_REGEN0 = "mp5",
    HEALTH_REGEN = "hp5", HEALTH_REGENERATION = "hp5",
    DAMAGE_PER_SECOND = "dps", ARMOR = "armor",
    SPELL_PENETRATION = false, ATTACK_POWER_VS_DEMON = "apVs", ATTACK_POWER_VS_UNDEAD = "apVs",
}

-- Clés que le jeu a renvoyées et qu'on ne connaît pas (pour /autopilot status).
local unknownStats, unknownOrder = {}, {}

local function CatalogKey(apiKey)
    if apiKey == "RESISTANCE0_NAME" then
        return "armor"
    end
    -- 1 sacré, 2 feu, 3 nature, 4 givre, 5 ombre, 6 arcanes : les clés des
    -- poids de GearQuest (resShadow...).
    local school = tonumber(apiKey:match("^RESISTANCE(%d)_NAME$"))
    if school then
        return ({ "resHoly", "resFire", "resNature", "resFrost", "resShadow", "resArcane" })[school] or false
    end
    local short = apiKey:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", "")
    local key = API_STAT[short]
    if key == nil and not apiKey:find("SOCKET", 1, true) and not unknownStats[apiKey] then
        unknownStats[apiKey] = true
        unknownOrder[#unknownOrder + 1] = apiKey
    end
    return key
end

-- Un texte de GlobalStrings ("%s Armor") en motif Lua qui capture le nombre.
local function GlobalPattern(name)
    local text = _G[name]
    if type(text) ~= "string" or not text:find("%%[sd]") then
        return nil
    end
    return "^" .. text:lower():gsub("[%%%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%%%[sd]", "%%+?(%%d+)")
end

-- Lignes de l'info-bulle, en secours quand le jeu ne les donne pas dans ses
-- stats : armure, valeur de blocage du bouclier, mana et vie toutes les 5 s.
local TOOLTIP_TEXT = {
    armor = { "^(%d+) armor" },
    blockValue = { "^(%d+) block$" },
    mp5 = { "(%d+) mana per 5 sec", "(%d+) mana every 5 sec" },
    hp5 = { "(%d+) health per 5 sec", "(%d+) health every 5 sec" },
}
for key, global in pairs({
    armor = "ARMOR_TEMPLATE",
    blockValue = "SHIELD_BLOCK_TEMPLATE",
    mp5 = "ITEM_MOD_MANA_REGENERATION",
    hp5 = "ITEM_MOD_HEALTH_REGENERATION",
}) do
    local pattern = GlobalPattern(global)
    if pattern then
        -- Les phrases de régénération peuvent suivre "Équipé :".
        if key == "mp5" or key == "hp5" then
            pattern = pattern:sub(2)
        end
        table.insert(TOOLTIP_TEXT[key], 1, pattern)
    end
end

-- Passifs lus dans l'info-bulle ("Chance on hit: ..."), par objet : en secours
-- pour un objet que GearQuest ne connaît pas (voir ns.ProcPoints).
ns.procText = {}

local scanner
local function TooltipExtras(link)
    if not scanner then
        scanner = CreateFrame("GameTooltip", "GearAutopilotScanTooltip", UIParent, "GameTooltipTemplate")
    end
    scanner:SetOwner(UIParent, "ANCHOR_NONE")
    scanner:ClearLines()
    if not pcall(scanner.SetHyperlink, scanner, link) then
        return {}
    end
    local found = {}
    local procs = {}
    local plus = {}
    for i = 2, scanner:NumLines() do
        local line = _G["GearAutopilotScanTooltipTextLeft" .. i]
        local text = line and line:GetText()
        if type(text) == "string" then
            local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local lower = plain:lower()
            local plusKey, plusAmount = ns.PlusLine(plain)
            if plusKey then
                plus[plusKey] = math.max(plus[plusKey] or 0, plusAmount)
            end
            if lower:find("^chance on hit") or lower:find("^use:") or (lower:find("^equip:")
                and (lower:find("chance on ", 1, true) or lower:find("a chance to", 1, true) or lower:find("%% chance"))) then
                procs[#procs + 1] = plain
            end
            -- Pas les auras de groupe, les effets "Utiliser :" ni les procs.
            if not lower:find("party", 1, true) and not lower:find("groupe", 1, true)
                and not lower:find("^use") and not lower:find("^utiliser")
                and not lower:find("chance", 1, true) then
                for key, patterns in pairs(TOOLTIP_TEXT) do
                    for _, pattern in ipairs(patterns) do
                        local amount = tonumber(lower:match(pattern))
                        if amount then
                            found[key] = math.max(found[key] or 0, amount)
                            break
                        end
                    end
                end
            end
        end
    end
    scanner:Hide()
    local itemId = tonumber(link:match("item:(%d+)"))
    if itemId then
        ns.procText[itemId] = #procs > 0 and table.concat(procs, " ") or nil
    end
    return found, plus
end

-- Les poids de la spé choisie dans GearQuest, comme le catalogue les prend :
-- la spé perso par GQ.Custom:Weights, sinon la ligne GQ.ScoringWeights.
-- Gardés jusqu'au prochain calcul complet (spé ou niveau changés).
local weightsCache

local function SpecWeights()
    if weightsCache then
        return weightsCache
    end
    local gq = _G.GearQuest
    local classFile = GQCall(nil, "GetEffectiveClass")
    local specId = GQCall(nil, "GetEffectiveSpec")
    local result = { weights = {}, dps = 0, dpsRanged = 0, speed = 0 }
    if gq and classFile and specId then
        -- Pour les passifs (ns.ProcPoints) : la classe et la spé de base.
        result.classFile, result.base = classFile, specId
        local custom = gq.Custom and GQCall("Custom", "Get", classFile, specId)
        if type(custom) == "table" and type(gq.Custom.Weights) == "function" then
            result.base = custom.base or specId
            local level = GQCall(nil, "GetEffectiveLevel") or UnitLevel("player")
            local ok, weights, dps, dpsRanged, speed = pcall(gq.Custom.Weights, gq.Custom, classFile, custom, level)
            if ok and type(weights) == "table" then
                result.weights, result.dps, result.dpsRanged, result.speed = weights, dps or 0, dpsRanged or 0, speed or 0
            elseif not ok then
                NoteError("GearQuest.Custom:Weights", weights)
            end
        else
            local classTable = type(gq.ScoringWeights) == "table" and gq.ScoringWeights[classFile]
            local row = type(classTable) == "table" and classTable[specId]
            if type(row) == "table" then
                for key, value in pairs(type(row.weights) == "table" and row.weights or {}) do
                    result.weights[key] = value
                end
                -- Puissance d'attaque contre un type de créature : un tiers de
                -- la puissance d'attaque. GearQuest l'ajoute lui-même pour une
                -- spé perso (Custom:Weights), pas dans cette table.
                if result.weights.apVs == nil then
                    result.weights.apVs = (result.weights.ap or 0) / 3
                end
                result.dps = row.dpsWeight or 0
                result.dpsRanged = row.dpsWeightRanged or 0
                result.speed = row.speedWeight or 0
            end
        end
    end
    weightsCache = result
    return result
end

---------------------------------------------------------------------------
-- Catalogue de GearQuest : la ligne de stats de chaque objet de ses listes
-- (add-on GearQuestForever_ItemStats, chargé à la demande), déjà écrite avec
-- les clés de ses poids (spShadow = 37, sta = 15...). C'est avec elle que
-- GearQuest classe ses listes. Lue en premier : toute stat que GearQuest
-- compte, Gear Autopilot la compte aussi, sans table de correspondance à
-- tenir à jour. Les stats du jeu (API_STAT) ne servent plus qu'aux objets
-- absents du catalogue, et aux suffixes des objets portés.
-- Table plutôt que variables locales : Lua limite le fichier à 200.
---------------------------------------------------------------------------
local Catalog = {
    -- Ce qui n'est pas une stat (CustomSpec.lua SKIP_STAT et DEAD_STAT ;
    -- spSchool double spShadow, spFire... ; c et id dans les suffixes).
    SKIP = {
        spd = true, kind = true, ilvl = true, armorPen = true, resilience = true,
        spSchool = true, c = true, id = true,
    },
    -- Stats en pourcentage dans le catalogue (le jeu les donne en points,
    -- voir RATING_PER_UNIT).
    PERCENT = {
        crit = true, spellCrit = true, hit = true, spellHit = true, haste = true, spellHaste = true,
        dodge = true, parry = true, blockRating = true, blockPct = true,
        hitRanged = true, critRanged = true,
    },
    -- Nom affiché de chaque clé : le texte du jeu s'il existe, sinon le nôtre.
    LABEL = {
        str = { "ITEM_MOD_STRENGTH_SHORT", "Strength" },
        agi = { "ITEM_MOD_AGILITY_SHORT", "Agility" },
        sta = { "ITEM_MOD_STAMINA_SHORT", "Stamina" },
        int = { "ITEM_MOD_INTELLECT_SHORT", "Intellect" },
        spi = { "ITEM_MOD_SPIRIT_SHORT", "Spirit" },
        armor = { "ARMOR", "Armor" },
        dps = { "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "Damage per second" },
        ap = { "ITEM_MOD_ATTACK_POWER_SHORT", "Attack power" },
        rap = { "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "Ranged attack power" },
        feralAp = { "ITEM_MOD_FERAL_ATTACK_POWER_SHORT", "Attack power in animal forms" },
        apVs = { nil, "Attack power against some creatures" },
        spellPower = { nil, "Spell damage and healing" },
        sp = { nil, "Spell damage" },
        damageDone = { nil, "Spell damage" },
        heal = { nil, "Healing" },
        sp_from_heal = { nil, "Healing" },
        spShadow = { nil, "Shadow spell damage" },
        spFire = { nil, "Fire spell damage" },
        spFrost = { nil, "Frost spell damage" },
        spNature = { nil, "Nature spell damage" },
        spArcane = { nil, "Arcane spell damage" },
        spHoly = { nil, "Holy spell damage" },
        spellPen = { nil, "Spell penetration" },
        mp5 = { nil, "Mana per 5 sec" },
        hp5 = { nil, "Health per 5 sec" },
        crit = { nil, "Critical strike" },
        critRanged = { nil, "Critical strike" },
        spellCrit = { nil, "Spell critical strike" },
        hit = { nil, "Hit" },
        hitRanged = { nil, "Hit" },
        spellHit = { nil, "Spell hit" },
        haste = { nil, "Haste" },
        spellHaste = { nil, "Spell haste" },
        dodge = { nil, "Dodge" },
        parry = { nil, "Parry" },
        blockRating = { nil, "Block" },
        blockPct = { nil, "Block" },
        blockValue = { nil, "Block value" },
        defense = { nil, "Defense" },
        expertise = { nil, "Expertise" },
        proc = { nil, "Special effect (estimate)" },
        wornProc = { nil, "Special effect of what you wear (estimate)" },
        feralCombat = { nil, "Feral combat skill" },
        resHoly = { "RESISTANCE1_NAME", "Holy resistance" },
        resFire = { "RESISTANCE2_NAME", "Fire resistance" },
        resNature = { "RESISTANCE3_NAME", "Nature resistance" },
        resFrost = { "RESISTANCE4_NAME", "Frost resistance" },
        resShadow = { "RESISTANCE5_NAME", "Shadow resistance" },
        resArcane = { "RESISTANCE6_NAME", "Arcane resistance" },
    },
}

-- La ligne du catalogue pour cet objet, ou nil. Le premier appel charge
-- l'add-on du catalogue (GearQuest le fait aussi pour ses spés perso).
function Catalog.Row(itemId)
    local data = _G.GearQuest and _G.GearQuest.Data
    if type(data) ~= "table" or not itemId then
        return nil
    end
    if data.itemStats == nil then
        GQCall("Data", "EnsureItemStats")
    end
    Catalog.loaded = type(data.itemStats) == "table"
    local row = Catalog.loaded and data.itemStats[itemId]
    return type(row) == "table" and row or nil
end

-- Le suffixe de ce nom pour cet objet, dans le catalogue ("of the Owl" :
-- int = 11, spi = 11). Comme GearQuest : le haut de la fourchette.
function Catalog.Roll(itemId, name)
    local data = _G.GearQuest and _G.GearQuest.Data
    local rolls = name and type(data) == "table" and type(data.itemRolls) == "table" and data.itemRolls[itemId]
    if type(rolls) ~= "table" then
        return nil
    end
    for _, roll in ipairs(rolls) do
        if type(roll) == "table" and roll.n == name then
            return roll
        end
    end
    return nil
end

-- Le lien porte un suffixe aléatoire. Dans Forever, il est dans la liste de
-- bonus et l'ancien champ du suffixe est vide : Righteous Spaulders of Strength
-- = item:10075::::::::49:1489::1:1:12732:... (1 bonus, le 12732). Les liens
-- fabriqués par GearQuest gardent l'ancien champ. Un bonus qui n'est pas un
-- suffixe ne gêne pas : on ne compte que ce que le jeu ajoute à l'objet de base.
function Catalog.HasSuffix(link)
    local fields = {}
    for field in ((link:match("item:([%-%d:]+)") or "") .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = tonumber(field) or 0
    end
    -- 1 objet, 2 enchantement, 3-6 gemmes, 7 suffixe... 13 nombre de bonus.
    return (fields[7] or 0) ~= 0 or (fields[13] or 0) > 0
end

-- Les lignes "+15 Strength" de l'info-bulle, en clés du jeu. En secours quand
-- le jeu ne donne pas les stats du suffixe.
function ns.PlusLine(text)
    local amount, name = text:match("^%+(%d+) (.-)%s*$")
    if not amount then
        return nil
    end
    local apiKey = Suffix.STAT[name]
    if not apiKey then
        for _, key in pairs(Suffix.STAT) do
            if _G[key] == name then
                apiKey = key
                break
            end
        end
    end
    return apiKey, tonumber(amount)
end

-- Les stats que le suffixe ajoute, d'après le jeu : celles du lien moins
-- celles de l'objet de base. Sert aux objets portés (leur vrai tirage).
function Catalog.SuffixStats(link, itemId)
    if not getItemStats then
        return {}
    end
    local okFull, full = pcall(getItemStats, link)
    local okBase, base = pcall(getItemStats, "item:" .. itemId)
    full = okFull and type(full) == "table" and Suffix.Fill(link, full) or {}
    base = okBase and type(base) == "table" and base or {}
    local delta = {}
    for key, value in pairs(full) do
        if type(value) == "number" and value ~= (base[key] or 0) then
            delta[key] = value - (type(base[key]) == "number" and base[key] or 0)
        end
    end
    return delta
end

-- Le nom affiché d'une ligne de stats (clé du catalogue ou clé du jeu).
function Catalog.Label(key)
    local label = Catalog.LABEL[key]
    local global = label and label[1] and _G[label[1]]
    if type(global) == "string" and global ~= "" and not global:find("%", 1, true) then
        return global
    end
    if label then
        return L[label[2]]
    end
    local text = _G[key]
    return type(text) == "string" and text or key
end

-- Les stats d'un objet en clés du catalogue (pourcentages, points de
-- défense). source : la ligne affichée dans la fenêtre (en général la clé
-- elle-même ; "spellPower" pour des dégâts et soins égaux).
-- others : les stats du jeu qui ne comptent pas (inconnues ou sans poids).
local function CatalogEntries(link)
    local byKey, others = {}, {}
    -- sum : s'ajoute à ce qui est déjà là (suffixe). Sinon, une même stat
    -- donnée sous deux noms (mêlée, distance) garde la plus grande.
    local function add(catKey, amount, source, sum)
        local current = byKey[catKey]
        if current and sum then
            current.amount = current.amount + amount
        elseif not current or math.abs(amount) > math.abs(current.amount) then
            byKey[catKey] = { amount = amount, source = source }
        end
    end
    local function addGame(stats, sum)
        for apiKey, value in pairs(stats) do
            if type(apiKey) == "string" and type(value) == "number" and value ~= 0 then
                local key = CatalogKey(apiKey)
                if key == "spellPower" then
                    -- "Dégâts et soins des sorts" : soins et dégâts, comme le catalogue.
                    add("heal", value, "spellPower", sum)
                    add("damageDone", value, "spellPower", sum)
                elseif key then
                    add(key, value / (RATING_PER_UNIT[key] or 1), key, sum)
                elseif not apiKey:find("SOCKET", 1, true) then
                    others[apiKey] = (others[apiKey] or 0) + value
                end
            end
        end
    end

    local itemId = tonumber(link:match("item:(%d+)"))
    local row = Catalog.Row(itemId)
    local extras, plus = TooltipExtras(link)
    if row then
        for key, value in pairs(row) do
            if type(value) == "number" and value ~= 0 and not Catalog.SKIP[key] then
                add(key, value, key)
            end
        end
        -- Suffixe : celui de l'objectif dans le catalogue, sinon le vrai
        -- tirage de l'objet porté.
        local roll = Catalog.Roll(itemId, Suffix.nameByLink[link])
        if roll then
            for key, value in pairs(roll) do
                if type(value) == "number" and value ~= 0 and not Catalog.SKIP[key] then
                    add(key, value, key, true)
                end
            end
        elseif Catalog.HasSuffix(link) then
            local delta = Catalog.SuffixStats(link, itemId)
            local counted = false
            for apiKey in pairs(delta) do
                counted = counted or CatalogKey(apiKey) ~= "armor"
            end
            addGame(delta, true)
            if not counted then
                -- Le jeu n'a pas compté le suffixe : ce que l'info-bulle
                -- montre en plus du catalogue.
                local missing = {}
                for apiKey, amount in pairs(plus or {}) do
                    local key = CatalogKey(apiKey)
                    local known = key and byKey[key]
                    known = known and known.amount * (RATING_PER_UNIT[key] or 1) or 0
                    if amount > known then
                        missing[apiKey] = amount - known
                    end
                end
                addGame(missing, true)
            end
        elseif Suffix.byLink[link] then
            -- Suffixe sans numéro, absent du catalogue : le texte de GearQuest.
            addGame(Suffix.Fill(link, {}), true)
        end
        if byKey.heal and byKey.damageDone and byKey.heal.amount == byKey.damageDone.amount then
            byKey.heal.source, byKey.damageDone.source = "spellPower", "spellPower"
        end
    elseif getItemStats then
        local ok, stats = pcall(getItemStats, link)
        if ok and type(stats) == "table" then
            addGame(Suffix.Fill(link, stats))
        end
    end
    -- Mana et vie toutes les 5 s (absents du catalogue), armure et blocage :
    -- lus dans l'info-bulle quand ils manquent.
    for key, amount in pairs(extras) do
        if not byKey[key] then
            byKey[key] = { amount = amount, source = key }
        end
    end
    return byKey, others
end

-- CustomSpec.lua FOLD_INTO et Fold : ces stats prennent le poids d'une autre.
local FOLD_INTO = {
    spellHit = "hit", hitRanged = "hit", spellCrit = "crit", critRanged = "crit",
    spellHaste = "haste", damageDone = "sp",
}

-- Les points du passif d'un objet ("Chance on hit: Deal 294 damage"), avec les
-- règles de GearQuest : 2 déclenchements par minute si le texte ne dit rien,
-- les dégâts comptés comme des DPS, un étourdissement compté 0... Son calcul
-- (CustomSpec.lua ProcPoints) est privé. On fait donc noter à GearQuest un objet
-- fictif avec le passif, puis sans : la différence est le passif. 0 si l'objet
-- n'en a pas, ou s'il ne rapporte rien à la spé.
function ns.ProcPoints(itemId, slotName, dps)
    local fact = GQCall("Data", "GetItemFact", itemId)
    local text
    if type(fact) == "table" then
        text = fact.proc
    else
        text = ns.procText[itemId]
    end
    local spec = SpecWeights()
    if type(text) ~= "string" or text == "" or not spec.classFile then
        return 0
    end
    local facts = Catalog.Row(itemId)
    local _, _, _, equipLoc = getItemInfoInstant(itemId)
    local function score(proc)
        local job = {
            classFile = spec.classFile,
            specId = "GearAutopilot",
            record = { base = spec.base },
            weightsAt = function()
                return spec.weights, spec.dps, spec.dpsRanged, spec.speed
            end,
            stats = { [itemId] = { dps = dps, spd = facts and facts.spd } },
            bands = {},
        }
        GQCall("Custom", "Consume", job, {
            id = "GearAutopilot",
            itemId = itemId,
            slot = slotName,
            hand = equipLoc == "INVTYPE_2HWEAPON" and "two" or "one",
            classes = { [spec.classFile] = true },
            minLevel = GQCall(nil, "GetEffectiveLevel") or UnitLevel("player"),
            proc = proc,
        })
        for _, band in pairs(job.bands) do
            for _, list in pairs(band.slots) do
                return list[1] and list[1].pipelineScore
            end
        end
    end
    local with, without = score(text), score(nil)
    if type(with) ~= "number" or type(without) ~= "number" then
        return 0
    end
    return with - without
end

-- Les points de chaque stat de l'objet, avec les règles du catalogue
-- (CustomSpec.lua Fold, StatScore, ScorePiece), et ceux de son passif
-- (parts.proc). Leur somme est le score de l'objet. parts[ligne affichée] = { value = quantité,
-- points = points } : la ligne est une clé du catalogue ("sta", "spShadow",
-- "spellPower"), ou la clé du jeu d'une stat qui ne compte pas. nil si
-- l'objet n'a aucune stat reconnue.
-- Pas de coefficient de type d'armure, contrairement à GearQuest (qui compte
-- moins le tissu que les mailles...) : une stat vaut pareil sur tout objet.
local function ItemParts(link, slotName, itemId)
    local byKey, others = CatalogEntries(link)
    local procPoints = ns.ProcPoints(itemId, slotName, byKey.dps and byKey.dps.amount)
    if not next(byKey) and procPoints == 0 then
        return nil
    end
    local spec = SpecWeights()
    local function weightOf(key)
        local weight = spec.weights[key]
        return type(weight) == "number" and weight or 0
    end
    -- Des soins sans puissance des sorts valent aussi un tiers en puissance
    -- (sp_from_heal). Le catalogue l'écrit parfois lui-même : on garde le
    -- plus grand des deux, comme Fold.
    local hasSpellPower = byKey.sp ~= nil or byKey.damageDone ~= nil
    local healToSp = byKey.heal and not hasSpellPower and byKey.heal.amount / 3

    local parts = {}
    for key, entry in pairs(byKey) do
        local points = 0
        local source, value = entry.source, entry.amount
        if key == "dps" then
            local weaponWeight = spec.dps or 0
            if slotName == "Ranged" then
                weaponWeight = spec.dpsRanged or weaponWeight
            end
            if entry.amount > 0 then
                points = entry.amount * weaponWeight
                if spec.speed ~= 0 and slotName ~= "Ranged" and slotName ~= "SecondaryHand" then
                    local facts = Catalog.Row(itemId)
                    local speed = facts and facts.spd
                    if type(speed) == "number" then
                        points = points + spec.speed * speed
                    end
                end
            end
        else
            local amount = entry.amount
            if key == "sp_from_heal" then
                -- Compté sur la ligne des soins, dont il vient.
                amount = math.max(amount, healToSp or 0)
                source = byKey.heal and byKey.heal.source or source
                value = nil
            end
            points = amount * weightOf(FOLD_INTO[key] or key)
            if key == "heal" and healToSp and not byKey.sp_from_heal then
                points = points + healToSp * weightOf("sp_from_heal")
            end
        end
        local part = parts[source]
        if not part then
            part = { points = 0 }
            parts[source] = part
        end
        if part.value == nil then
            part.value = value
        end
        part.points = part.points + points
    end
    if procPoints ~= 0 then
        parts.proc = { value = 1, points = procPoints }
    end
    for apiKey, value in pairs(others) do
        parts[apiKey] = { value = value, points = 0 }
    end
    for _, part in pairs(parts) do
        part.value = part.value or 0
    end
    return parts
end

local function CatalogScore(link, slotName, itemId)
    local parts = ItemParts(link, slotName, itemId)
    if not parts then
        return nil
    end
    local total = 0
    for _, part in pairs(parts) do
        total = total + part.points
    end
    return total
end

local function Score(link, slotName)
    if not link then
        return 0
    end
    local key = slotName .. "|" .. link
    local cached = scoreCache[key]
    if cached then
        return cached
    end
    local itemId = tonumber(link:match("item:(%d+)"))
    local score
    -- Un objet pas encore chargé vaut 0 : on attendra qu'il le soit.
    if itemId and IsCached(itemId) then
        local ok, value = pcall(CatalogScore, link, slotName, itemId)
        if ok then
            score = value
        else
            NoteError("CatalogScore", value)
        end
    end
    -- Aucune stat reconnue : le score en direct de GearQuest, faute de mieux.
    if score == nil then
        score = GQCall("Compare", "ScoreItemLinkStats", link, slotName) or 0
    end
    if score > 0 then
        scoreCache[key] = score
    end
    return score
end

local function IsTwoHand(itemIdOrLink)
    if not itemIdOrLink or not getItemInfoInstant then
        return false
    end
    local _, _, _, equipLoc = getItemInfoInstant(itemIdOrLink)
    return equipLoc == "INVTYPE_2HWEAPON"
end

local function IsWorn(entry, invSlots)
    local canMatch = HasGQ("Data", "EntrySuffixMatchesLink")
    for _, invSlot in ipairs(invSlots) do
        local link = GetInventoryItemLink("player", invSlot)
        if link then
            local same
            if canMatch then
                same = GQCall("Data", "EntrySuffixMatchesLink", entry, link)
            else
                same = tonumber(link:match("item:(%d+)")) == entry.itemId
            end
            if same then
                return true
            end
        end
    end
    return false
end

local function SlotLabel(slotName)
    local label = GQCall("Data", "SlotLabel", slotName)
    if type(label) == "string" and label ~= "" then
        return label
    end
    return slotName
end

-- Les fonctions de nom vont dans la table Suffix : Lua limite le fichier à
-- 200 variables locales.
function Suffix.Has(entry)
    return type(entry) == "table" and type(entry.suffix) == "string" and entry.suffix ~= ""
end

function Suffix.GQName(entry)
    return GQCall("Data", "ShownEntryName", entry) or GQCall("Data", "GetEntryDisplayName", entry)
end

-- Nom complet, comme dans GearQuest. Pour un objet à suffixe, le jeu ne donne
-- que le nom de base ("Ivycloth Cloak") : le suffixe ("of Shadow Wrath") vient
-- de GearQuest.
local function ItemName(entry, link)
    if Suffix.Has(entry) then
        local name = Suffix.GQName(entry)
        if name then
            return name
        end
    end
    local name = GetItemInfo(link)
    if name then
        return name
    end
    return Suffix.GQName(entry) or GetItemInfo(entry.itemId) or L["Item %d"]:format(entry.itemId)
end

-- Le lien du jeu, avec le nom complet entre crochets pour un objet à suffixe.
function Suffix.EntryLink(entry, link)
    local _, gameLink = GetItemInfo(link)
    if gameLink and Suffix.Has(entry) then
        local name = ItemName(entry, link)
        gameLink = gameLink:gsub("%[.-%]", function()
            return "[" .. name .. "]"
        end, 1)
    end
    return gameLink
end

-- Lien cliquable dans le chat (couleur de qualité), ou le nom à défaut.
local function ItemChatLink(entry, link)
    return Suffix.EntryLink(entry, link) or ("[" .. ItemName(entry, link) .. "]")
end

-- Nom d'un objet porté : celui entre crochets dans son lien, suffixe compris.
function Suffix.WornName(link)
    local name = type(link) == "string" and link:match("|h%[(.-)%]|h")
    if name and name ~= "" then
        return name
    end
    return GetItemInfo(link)
end

---------------------------------------------------------------------------
-- Calcul
---------------------------------------------------------------------------

-- La liste de GearQuest pour un emplacement, dans l'ordre de son onglet
-- "Active" : armes fusionnées (une et deux mains), main gauche tenue, et la
-- liste filtrée (objets déjà obtenus ou cachés exclus) pour le reste.
local function SlotEntries(slotName)
    local list
    if slotName == "MainHand" then
        list = GQCall("Log", "FilteredWeaponEntries")
    elseif slotName == "SecondaryHand" then
        list = GQCall("Log", "HeldOffHandEntries")
    else
        list = GQCall("Log", "GetActiveSlotListEntries", slotName)
    end
    if type(list) ~= "table" then
        list = GQCall("Data", "GetTopUpgradesForSlot", slotName, 5)
    end
    return type(list) == "table" and list or {}
end

local function IsRemoved(entry)
    return GQCall("Log", "IsHuntRemoved", entry) == true
end

-- Les pièces d'armure. GearQuest y compte moins les stats des armures
-- légères, Gear Autopilot non (voir ItemParts) : on ne prend donc pas son
-- premier objet, on compare les ARMOR_DEPTH premiers avec nos points.
ns.ARMOR_SLOTS = {
    Head = true, Shoulder = true, Chest = true, Wrist = true,
    Hands = true, Waist = true, Legs = true, Feet = true,
}
ns.ARMOR_DEPTH = 10

-- La liste complète de GearQuest pour une pièce d'armure, dans son ordre. Pas
-- la liste "Active" : avec "cacher les rangs inférieurs", elle s'arrête à
-- l'objet porté. Les objets suivis qui n'y sont pas viennent à la fin.
function ns.ArmorEntries(slotName)
    local entries, seen = {}, {}
    local ranked = GQCall("Log", "GetSlotRankList", slotName)
    for _, list in ipairs({ type(ranked) == "table" and ranked or {}, SlotEntries(slotName) }) do
        for _, entry in ipairs(list) do
            local key = entry.id or entry
            if not seen[key] then
                seen[key] = true
                entries[#entries + 1] = entry
            end
        end
    end
    return entries
end

-- Caché par les filtres du joueur dans GearQuest, ou déjà obtenu : les mêmes
-- tests que sa liste "Active", sauf "cacher les rangs inférieurs".
function ns.HiddenInGearQuest(entry, slotName)
    return GQCall("Log", "ShouldHideFromActiveList", entry, slotName) == true
        or GQCall("Log", "EntrySourceAllowed", entry) == false
        or GQCall("Log", "EntryMatchesPlayStyle", entry) == false
        or GQCall("Log", "ArmorPassesFilter", entry, slotName) == false
        or GQCall("Log", "StatPassesFilter", entry) == false
end

---------------------------------------------------------------------------
-- Métiers du joueur. Un objet fabriqué qui se lie quand ramassé ne sert
-- qu'à qui sait le fabriquer : on l'écarte s'il vient d'un autre métier.
-- Par défaut, les métiers appris par ce personnage ; le joueur peut aussi
-- les choisir lui-même (fenêtre Métiers), par exemple pour un métier qu'il
-- compte apprendre. Le choix est gardé par personnage.
---------------------------------------------------------------------------

-- Les métiers qui fabriquent de l'équipement (noms anglais, comme dans les
-- données de GearQuest).
-- Tout dans une table : Lua limite le fichier à 200 variables locales.
local Prof = {}

Prof.CRAFT = { "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring" }

function Prof.CharacterKey()
    local name = UnitName("player") or "?"
    local realm = GetRealmName and GetRealmName() or ""
    return name .. "-" .. realm
end

-- Les métiers choisis à la main pour ce personnage ({ Tailoring = true }),
-- ou nil en automatique.
function Prof.Chosen()
    local db = DB()
    local chosen = type(db.professions) == "table" and db.professions[Prof.CharacterKey()]
    return type(chosen) == "table" and chosen or nil
end

function Prof.SetChosen(chosen)
    local db = DB()
    if type(db.professions) ~= "table" then
        db.professions = {}
    end
    db.professions[Prof.CharacterKey()] = chosen
end

-- Les métiers appris par ce personnage, lus par GearQuest (noms anglais).
function Prof.Learned()
    local learned = {}
    local ranks = GQCall("Log", "ReadProfessionRanks")
    if type(ranks) == "table" then
        for name, rank in pairs(ranks) do
            if type(name) == "string" and type(rank) == "number" and rank > 0 then
                learned[name] = true
            end
        end
    end
    return learned
end

-- Les métiers qui comptent : ceux choisis à la main, sinon ceux appris.
function Prof.Player()
    return Prof.Chosen() or Prof.Learned()
end

-- Si l'objet se fabrique avec un métier absent de "professions" et se lie
-- quand ramassé : ce métier ("" si GearQuest ne le connaît pas), sinon nil.
function Prof.ForeignBoPCraft(entry, professions)
    local prof = GQCall("Log", "CraftedProfession", entry)
    if type(prof) ~= "string" or (professions and professions[prof]) then
        return nil
    end
    if GQCall("Log", "CraftBindsOnPickup", entry) ~= true then
        return nil
    end
    return prof
end

Prof.IS_CRAFT = {}
for _, prof in ipairs(Prof.CRAFT) do
    Prof.IS_CRAFT[prof] = true
end

-- Si l'objet demande un métier pour être porté (ligne "Requires Engineering
-- (100)", reqSkills dans GearQuest), et que ce métier n'est pas dans
-- "professions" : ce métier, sinon nil. Vaut aussi pour un objet lié quand
-- équipé (Flying Tiger Goggles). Les métiers de récolte (Mining...) ne sont
-- pas dans la fenêtre Métiers : pour eux, ceux appris ("learned") comptent.
function Prof.ForeignWearSkill(entry, professions, learned)
    local skills = type(entry) == "table" and entry.reqSkills
    if type(skills) ~= "table" then
        return nil
    end
    for _, row in ipairs(skills) do
        local prof = type(row) == "table" and row[1]
        if type(prof) == "string" and prof ~= "" then
            local has
            if Prof.IS_CRAFT[prof] then
                has = professions and professions[prof]
            else
                has = (professions and professions[prof]) or (learned and learned[prof])
            end
            if not has then
                return prof
            end
        end
    end
    return nil
end

-- Les métiers du joueur pendant un calcul (lus une fois par Evaluate) :
-- ceux qui comptent, et ceux appris par le personnage.
Prof.current = {}
Prof.learned = {}

-- Suites de quêtes : GearQuest place l'objet selon le niveau de la dernière
-- quête, mais la première peut demander plus (Shard of the Splithooves :
-- Heroes of Old niveau 45, Petty Squabbles niveau 50). Le niveau requis de
-- chaque étape vient de QuestieDB, s'il est installé.
local QUESTIEDB_CONTRACT = 6
local questDB, questDBTried, questDBMessage

local function QuestDB()
    if questDBTried then
        return questDB
    end
    questDBTried = true
    local getLib = _G.GetLibQuestieDB
    if type(getLib) ~= "function" then
        return nil
    end
    local ok, lib, message = pcall(getLib, QUESTIEDB_CONTRACT, ADDON_NAME, function(text)
        questDBMessage = tostring(text)
    end)
    if ok and type(lib) == "table" and type(lib.Quest) == "table" and type(lib.Quest.Get) == "function" then
        questDB = lib
    else
        questDBMessage = tostring(ok and message or lib)
    end
    return questDB
end

-- Les étapes de la suite de quêtes, prérequis compris (voir plus bas). Le
-- reste est dans un bloc do ... end : Lua limite le fichier à 200 variables
-- locales.
local ChainSteps
do

-- Un champ d'une quête dans QuestieDB (nil sans QuestieDB).
local function QuestField(questId, key)
    local db = QuestDB()
    if not db or type(questId) ~= "number" then
        return nil
    end
    local ok, value = pcall(db.Quest.Get, questId, key)
    if ok then
        return value
    end
    return nil
end

-- La quête est-elle ouverte à ta race et à ta classe ? Les masques de
-- QuestieDB dépassent 32 bits : on calcule sans la bibliothèque bit.
local function MaskHas(mask, id)
    if type(mask) ~= "number" or mask <= 0 or type(id) ~= "number" or id <= 0 then
        return true
    end
    return math.floor(mask / 2 ^ (id - 1)) % 2 == 1
end

local function QuestFitsPlayer(questId)
    local _, _, raceId = UnitRace("player")
    local _, _, classId = UnitClass("player")
    return MaskHas(QuestField(questId, "requiredRaces"), raceId)
        and MaskHas(QuestField(questId, "requiredClasses"), classId)
end

local function QuestIds(value)
    local ids = {}
    if type(value) == "table" then
        for _, id in ipairs(value) do
            if type(id) == "number" and id > 0 then
                ids[#ids + 1] = id
            end
        end
    end
    return ids
end

-- Les quêtes à faire avant celle-ci, d'après QuestieDB : toutes celles de
-- preQuestGroup ; pour preQuestSingle (une seule suffit), celle déjà dans la
-- suite, sinon la seule ouverte au joueur. S'il y a le choix, on n'en
-- ajoute aucune plutôt que de deviner. Jamais une quête d'introduction :
-- elle est facultative (Trouble In Darkshore? avant la 729) et s'ajoute à
-- part, marquée facultative (voir PlaceBreadcrumb).
local function QuestPrerequisites(questId, inChain)
    local function usable(id)
        return QuestField(id, "breadcrumbForQuestId") ~= questId and QuestFitsPlayer(id)
    end
    local list = {}
    for _, id in ipairs(QuestIds(QuestField(questId, "preQuestGroup"))) do
        if usable(id) then
            list[#list + 1] = id
        end
    end
    local single = QuestIds(QuestField(questId, "preQuestSingle"))
    local picked, choices = nil, {}
    for _, id in ipairs(single) do
        if inChain[id] then
            picked = id
            break
        end
        if usable(id) then
            choices[#choices + 1] = id
        end
    end
    if not picked and #choices == 1 then
        picked = choices[1]
    end
    if picked then
        list[#list + 1] = picked
    end
    return list
end

-- Les étapes de la suite de quêtes : celles de GearQuest, plus les quêtes
-- qu'elles demandent et que GearQuest n'a pas. GearQuest suit la "série" de
-- Wowhead, qui peut commencer trop tard : pour Relic Hunter Belt, la série
-- commence à la 731, qui demande la 729 (d'une autre série). Chaque étape
-- est { id, nom, requires = { ids des quêtes de la liste qu'elle demande } },
-- plus optional = true et leadsTo = id pour une quête d'introduction.
local MAX_ADDED_QUESTS = 12
local chainStepsCache = setmetatable({}, { __mode = "k" })
local rewardStepsCache = {}

-- Le nom anglais d'une quête (QuestieDB traduit Get, pas GetRaw).
local function QuestEnglishName(questId)
    local db = QuestDB()
    if db and type(db.Quest.GetRaw) == "function" then
        local ok, name = pcall(db.Quest.GetRaw, questId, "name")
        if ok and type(name) == "string" then
            return name
        end
    end
    return QuestField(questId, "name")
end

-- La quête qui donne l'objet, d'après QuestieDB (champ questRewards de
-- l'objet), quand GearQuest n'a pas sa suite de quêtes : pour Gravestone
-- Scepter, GearQuest ne donne que le nom "Blackfathom Villainy". L'objet
-- peut venir de plusieurs quêtes (1200 pour l'Alliance, 6561 pour la
-- Horde) : on garde celle ouverte au joueur ; s'il en reste plusieurs,
-- celle qui porte le nom donné par GearQuest, sinon aucune.
local function RewardQuest(entry)
    local db = QuestDB()
    local items = db and db.Item
    if type(items) ~= "table" or type(items.Get) ~= "function" or type(entry.itemId) ~= "number" then
        return nil
    end
    local ok, rewards = pcall(items.Get, entry.itemId, "questRewards")
    local fits, seen = {}, {}
    for _, id in ipairs(QuestIds(ok and rewards)) do
        if not seen[id] and QuestFitsPlayer(id) then
            seen[id] = true
            fits[#fits + 1] = id
        end
    end
    if #fits > 1 and type(entry.questName) == "string" then
        local named = {}
        for _, id in ipairs(fits) do
            if QuestEnglishName(id) == entry.questName then
                named[#named + 1] = id
            end
        end
        fits = named
    end
    if #fits ~= 1 then
        return nil
    end
    local id = fits[1]
    local name = entry.questName
    if type(name) ~= "string" or QuestEnglishName(id) ~= name then
        name = QuestField(id, "name")
    end
    return id, type(name) == "string" and name or nil
end

-- Les étapes de GearQuest, sinon la quête trouvée dans QuestieDB (une
-- seule étape, gardée par objet pour que les caches restent valables).
local function BaseSteps(entry)
    local steps = GQCall("Data", "QuestChainSteps", entry, 1)
    if type(steps) == "table" and #steps > 0 then
        return steps
    end
    if not entry.itemId or QuestDB() == nil then
        return nil
    end
    local cached = rewardStepsCache[entry.itemId]
    if cached == nil then
        local questId, name = RewardQuest(entry)
        cached = questId and { { questId, name } } or false
        rewardStepsCache[entry.itemId] = cached
    end
    return cached or nil
end

function ChainSteps(entry)
    local steps = BaseSteps(entry)
    if type(steps) ~= "table" or #steps == 0 then
        return nil
    end
    if chainStepsCache[steps] then
        return chainStepsCache[steps]
    end
    local list, inChain, added = {}, {}, 0
    for _, step in ipairs(steps) do
        local questId = type(step) == "table" and tonumber(step[1])
        if questId then
            inChain[questId] = true
        end
    end
    local hasDB = QuestDB() ~= nil
    local PlaceBreadcrumb
    -- Place d'abord ce que la quête demande, puis renvoie ce qu'elle demande.
    local function PlaceBefore(questId)
        local requires = {}
        if not hasDB then
            return requires
        end
        for _, pre in ipairs(QuestPrerequisites(questId, inChain)) do
            if not inChain[pre] and added < MAX_ADDED_QUESTS then
                inChain[pre] = true
                added = added + 1
                local preRequires = PlaceBefore(pre)
                PlaceBreadcrumb(pre, preRequires)
                local name = QuestField(pre, "name")
                list[#list + 1] = { pre, type(name) == "string" and name or nil, requires = preRequires }
            end
            requires[#requires + 1] = pre
        end
        return requires
    end
    -- La quête d'introduction (facultative) d'une quête qui n'en demande
    -- aucune autre : In Search of Thaelrid, à Darnassus, mène à Argent
    -- Guard Thaelrid qui donne Blackfathom Villainy dans le donjon. Ajoutée
    -- seulement s'il n'y en a qu'une ouverte au joueur. Elle compte dans
    -- requires : la quête prise ou faite, l'introduction ne sert plus.
    function PlaceBreadcrumb(questId, requires)
        if not hasDB or #requires > 0 or added >= MAX_ADDED_QUESTS then
            return
        end
        local choices = {}
        for _, id in ipairs(QuestIds(QuestField(questId, "breadcrumbs"))) do
            if not inChain[id] and QuestFitsPlayer(id) then
                choices[#choices + 1] = id
            end
        end
        if #choices ~= 1 then
            return
        end
        local id = choices[1]
        inChain[id] = true
        added = added + 1
        local idRequires = PlaceBefore(id)
        local name = QuestField(id, "name")
        list[#list + 1] = { id, type(name) == "string" and name or nil, requires = idRequires, optional = true, leadsTo = questId }
        requires[#requires + 1] = id
    end
    local previous
    for _, step in ipairs(steps) do
        local questId = type(step) == "table" and tonumber(step[1])
        if questId then
            local requires = PlaceBefore(questId)
            if not previous then
                PlaceBreadcrumb(questId, requires)
            end
            if previous then
                requires[#requires + 1] = previous
            end
            list[#list + 1] = { questId, step[2], requires = requires }
            previous = questId
        end
    end
    if #list == 0 then
        return nil
    end
    -- QuestDB() ne change plus après le premier essai : on garde le résultat
    -- même sans QuestieDB (les caches suivants se basent sur cette table).
    chainStepsCache[steps] = list
    return list
end

end

local chainLevelCache = {}

-- Le niveau qu'il faut pour faire toute la suite de quêtes, et la quête qui
-- le demande (nil si inconnu).
local function ChainRequiredLevel(entry)
    local db = QuestDB()
    if not db or not entry.itemId then
        return nil
    end
    local steps = ChainSteps(entry)
    if type(steps) ~= "table" then
        return nil
    end
    local key = entry.itemId .. "|" .. tostring(steps)
    local cached = chainLevelCache[key]
    if cached ~= nil then
        if cached then
            return cached[1], cached[2]
        end
        return nil
    end
    local needed, questName
    for _, step in ipairs(steps) do
        -- Une quête d'introduction se saute : son niveau ne compte pas.
        local questId = type(step) == "table" and not step.optional and tonumber(step[1])
        if questId then
            local ok, level = pcall(db.Quest.Get, questId, "requiredLevel")
            if ok and type(level) == "number" and (not needed or level > needed) then
                needed = level
                questName = GQCall("Data", "QuestStepTitle", questId, step[2]) or step[2]
            end
        end
    end
    chainLevelCache[key] = needed and { needed, questName } or false
    return needed, questName
end

-- Si la suite de quêtes demande un niveau plus haut que le tien : ce niveau
-- et la quête, sinon nil.
local function ChainTooHigh(entry)
    local needed, questName = ChainRequiredLevel(entry)
    if not needed then
        return nil
    end
    local level = GQCall(nil, "GetEffectiveLevel") or UnitLevel("player")
    if type(level) == "number" and needed > level then
        return needed, questName
    end
    return nil
end

-- Option "Cacher les quêtes hors donjon trop dures" (activée par défaut) :
-- une récompense de quête est cachée jusqu'au niveau de l'objet moins 4,
-- comme le fait "Manageable Quests" de GearQuest, sauf si la quête se fait
-- dans un donjon (en groupe). Si la suite mène à un donjon mais qu'il reste
-- des quêtes à faire dehors avant, on attend aussi. Renvoie le niveau où
-- l'objet apparaîtra, ou nil, et la quête hors donjon de la suite. Dans ns : Lua limite le fichier à 200 variables locales.
function ns.HardOutdoorQuest(entry)
    if not entry or not entry.itemId or not DB().hideHardQuests then
        return nil
    end
    if GQCall("Log", "QuestRewardTooHard", entry) ~= true then
        return nil
    end
    -- Quête de donjon, ou GearQuest ne sait pas le dire : on garde, sauf s'il
    -- reste une quête à faire hors donjon dans la suite.
    local outdoorQuest
    if GQCall("Log", "EntryRequiresInstance", entry) ~= false then
        outdoorQuest = ns.OutdoorChainQuest(entry)
        if not outdoorQuest then
            return nil
        end
    end
    local level = GQCall("Log", "QuestRewardRecommendedLevel", entry)
    return type(level) == "number" and level or true, outdoorQuest
end

-- Le joueur porte-t-il deux armes ? GearQuest dit si la classe/spé le peut,
-- et on vérifie qu'il a bien appris Ambidextrie (sort 674, niveau 10 pour un
-- voleur, 20 pour un chasseur ou un guerrier).
local DUAL_WIELD_SPELL = 674
local function UsesDualWield()
    if GQCall("Data", "CanDualWield") ~= true then
        return false
    end
    if IsPlayerSpell then
        return IsPlayerSpell(DUAL_WIELD_SPELL) == true
    end
    if IsSpellKnown then
        return IsSpellKnown(DUAL_WIELD_SPELL) == true
    end
    return true
end

-- Dans quelles mains une arme peut aller (16 = main droite, 17 = main gauche).
local function HandsFor(itemId)
    if not getItemInfoInstant then
        return { [16] = true, [17] = true }
    end
    local _, _, _, equipLoc = getItemInfoInstant(itemId)
    if equipLoc == "INVTYPE_WEAPON" then
        return { [16] = true, [17] = true }
    elseif equipLoc == "INVTYPE_WEAPONMAINHAND" then
        return { [16] = true }
    elseif equipLoc == "INVTYPE_WEAPONOFFHAND" then
        return { [17] = true }
    elseif equipLoc == "INVTYPE_2HWEAPON" then
        return { two = true }
    end
    return {}
end

-- Emplacements à deux places (anneaux, bijoux, et armes pour qui en porte
-- deux) : parmi les premiers objets de la liste GearQuest, chaque place va à
-- l'objet qui y rapporte le plus. Chaque place peut donc donner son propre
-- objectif.
local MULTI_PLACE_DEPTH = 6

local function EvaluateMultiPlace(list, places, fits, results)
    local pending = false
    for _, place in ipairs(places) do
        place.link = GetInventoryItemLink("player", place.inv)
        place.score = Score(place.link, place.scoreSlot)
        place.free = true
    end
    local allInv = {}
    for _, place in ipairs(places) do
        allInv[#allInv + 1] = place.inv
    end

    -- 1) Les premiers objets de GearQuest, dans son ordre. Pour chaque objet
    -- écarté, on note pourquoi (voir SkippedLines).
    local single = {}
    local candidates = {}
    local twoHand
    local looked = 0
    local notes = {}
    local function note(rank, entry, reason, a, b)
        notes[#notes + 1] = { rank = rank, entry = entry, reason = reason, a = a, b = b }
    end
    for rank, entry in ipairs(list) do
        if looked >= MULTI_PLACE_DEPTH then
            break
        end
        if entry.itemId then
            local chainLevel, chainQuest = ChainTooHigh(entry)
            local craftProf = not chainLevel and Prof.ForeignBoPCraft(entry, Prof.current)
            local wearProf = not chainLevel and not craftProf
                and Prof.ForeignWearSkill(entry, Prof.current, Prof.learned)
            if IsRemoved(entry) then
                note(rank, entry, "removed")
            elseif chainLevel then
                note(rank, entry, "chain", chainLevel, chainQuest)
            elseif craftProf then
                note(rank, entry, "craftBoP", craftProf)
            elseif wearProf then
                note(rank, entry, "wearSkill", wearProf)
            elseif ns.HardOutdoorQuest(entry) then
                note(rank, entry, "hardQuest", ns.HardOutdoorQuest(entry))
            elseif IsWorn(entry, allInv) then
                note(rank, entry, "worn")
            else
                looked = looked + 1
                local targetLink = TargetLink(entry)
                if not IsCached(entry.itemId) and Score(targetLink, places[1].scoreSlot) <= 0 then
                    pending = true
                    note(rank, entry, "loading")
                else
                    local allowed = fits(entry)
                    if allowed.two then
                        -- 2) Première arme à deux mains : on la garde de côté.
                        if not twoHand and places[2] then
                            local rawGain = Score(targetLink, "MainHand") - places[1].score - places[2].score
                            twoHand = {
                                slotName = "MainHand",
                                entry = entry,
                                rank = rank,
                                targetLink = targetLink,
                                baseLinks = { places[1].link, places[2].link },
                                gain = ns.ExpectedGain(rawGain, entry),
                                rawGain = rawGain,
                            }
                        else
                            note(rank, entry, "twoHandAbove")
                        end
                    else
                        candidates[#candidates + 1] = {
                            rank = rank, entry = entry, targetLink = targetLink, allowed = allowed,
                        }
                    end
                end
            end
        end
    end

    -- Les places vont aux plus gros gains parmi ces candidats, pas seulement
    -- dans l'ordre de GearQuest : son classement peut se tromper (Cleansed
    -- Vilebranch Icon : une ligne de stats manque dans son catalogue). À gain
    -- égal, le mieux classé dans GearQuest passe devant.
    -- Un objet de boss rare compte pour un dixième (ns.RareBossOdds).
    local function GainAt(cand, place)
        return ns.ExpectedGain(Score(cand.targetLink, place.scoreSlot) - place.score, cand.entry)
    end
    while true do
        local bestCand, bestPlace, bestGain
        for _, cand in ipairs(candidates) do
            if not cand.placed then
                for _, place in ipairs(places) do
                    if place.free and cand.allowed[place.inv] then
                        local gain = GainAt(cand, place)
                        if not bestGain or gain > bestGain then
                            bestCand, bestPlace, bestGain = cand, place, gain
                        end
                    end
                end
            end
        end
        if not bestCand or bestGain <= 0.05 then
            break
        end
        bestPlace.free = false
        bestCand.placed = true
        single[#single + 1] = {
            slotName = bestPlace.label,
            entry = bestCand.entry,
            rank = bestCand.rank,
            targetLink = bestCand.targetLink,
            baseLinks = { bestPlace.link },
            gain = bestGain,
            rawGain = Score(bestCand.targetLink, bestPlace.scoreSlot) - bestPlace.score,
        }
        note(bestCand.rank, bestCand.entry, "otherPlace", bestGain)
    end
    -- Ceux qui n'ont pas eu de place : pourquoi.
    for _, cand in ipairs(candidates) do
        if not cand.placed then
            local best, bestGain
            for _, place in ipairs(places) do
                if cand.allowed[place.inv] then
                    local gain = GainAt(cand, place)
                    if not bestGain or gain > bestGain then
                        best, bestGain = place, gain
                    end
                end
            end
            if not best then
                note(cand.rank, cand.entry, "noPlace")
            elseif Score(cand.targetLink, best.scoreSlot) - best.score <= 0.05 then
                note(cand.rank, cand.entry, "noGain", Score(cand.targetLink, best.scoreSlot), best.score)
            else
                note(cand.rank, cand.entry, "outscored", bestGain)
            end
        end
    end

    -- 3) Deux mains contre deux armes : on garde ce qui rapporte le plus au total.
    local singleTotal = 0
    for _, result in ipairs(single) do
        singleTotal = singleTotal + result.gain
    end
    local chosen
    if twoHand and twoHand.gain > 0.05 and twoHand.gain > singleTotal then
        chosen = { twoHand }
        for _, result in ipairs(single) do
            note(result.rank, result.entry, "pairLess", singleTotal, twoHand.gain)
        end
    else
        chosen = single
        if twoHand then
            if twoHand.gain > 0.05 then
                note(twoHand.rank, twoHand.entry, "twoHandLess", twoHand.gain, singleTotal)
            else
                note(twoHand.rank, twoHand.entry, "noGain", twoHand.rawGain + places[1].score + places[2].score,
                    places[1].score + places[2].score)
            end
        end
    end
    for _, result in ipairs(chosen) do
        -- Une raison "pairLess" remplace "otherPlace" pour le même objet.
        local byRank = {}
        for _, n in ipairs(notes) do
            if n.rank < result.rank then
                byRank[n.rank] = n
            end
        end
        local skipped = {}
        for rank = 1, result.rank - 1 do
            if byRank[rank] then
                skipped[#skipped + 1] = byRank[rank]
            end
        end
        result.skipped = skipped
        results[#results + 1] = result
    end
    return pending
end

local function Evaluate()
    local classFile = GQCall(nil, "GetEffectiveClass")
    if not classFile then
        return {}, false
    end
    local slots = GQCall("Data", "GetSlotsForClass", classFile) or {}
    local results = {}
    local pending = false
    local dualWield = UsesDualWield()
    Prof.learned = Prof.Learned()
    Prof.current = Prof.Chosen() or Prof.learned

    -- Trace du calcul des mains, pour "/autopilot mains" (diagnostic).
    local handTrace = {}
    ns.handTrace = handTrace
    local function T(...)
        local parts = {}
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if type(v) == "number" and v ~= math.floor(v) then
                v = string.format("%.1f", v)
            end
            parts[#parts + 1] = tostring(v)
        end
        handTrace[#handTrace + 1] = table.concat(parts, " ")
    end
    local function N(itemIdOrLink)
        return tostring(itemIdOrLink and GetItemInfo(itemIdOrLink) or itemIdOrLink)
    end
    -- Les stats lues pour un lien (stat = valeur (points)), et les lignes
    -- "Équipé :" de son info-bulle.
    local function TS(link, slotName)
        if type(link) ~= "string" then
            return
        end
        local itemId = tonumber(link:match("item:(%d+)"))
        local ok, parts = pcall(ItemParts, link, slotName, itemId)
        local list = {}
        if ok and type(parts) == "table" then
            for key, part in pairs(parts) do
                list[#list + 1] = key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", "") .. "=" .. tostring(part.value)
                    .. "(" .. string.format("%.1f", part.points) .. ")"
            end
        end
        T("      stats :", #list > 0 and table.concat(list, " ") or "aucune",
            Suffix.byLink[link] and ("- suffixe : " .. Suffix.byLink[link]) or "")
        local tip = _G.GearAutopilotScanTooltip
        if tip and pcall(tip.SetHyperlink, tip, link) then
            for i = 2, tip:NumLines() do
                local line = _G["GearAutopilotScanTooltipTextLeft" .. i]
                local text = line and line:GetText()
                if type(text) == "string" and (text:find("^Équipé") or text:find("^Equip")) then
                    T("      info-bulle :", text)
                end
            end
            tip:Hide()
        end
    end
    T("Classe", classFile, "- deux armes :", dualWield, "- emplacements :", table.concat(slots, ","))
    T("Porté : main droite", N(GetInventoryItemLink("player", 16)), "/ main gauche", N(GetInventoryItemLink("player", 17)))
    TS(GetInventoryItemLink("player", 16), "MainHand")
    TS(GetInventoryItemLink("player", 17), "SecondaryHand")

    -- Arme à deux mains, pour qui ne porte pas deux armes. GearQuest classe
    -- une arme à une main avec la meilleure main gauche à côté (lanceurs de
    -- sorts). Si tu portes son #1 sans cette main gauche, ses deux-mains,
    -- classées plus bas, sont cachées de sa liste "Active" ("cacher les rangs
    -- inférieurs") : on les cherche dans sa liste complète et on les compare
    -- à ce que tu portes dans les deux mains. Fonction locale ici : Lua
    -- limite le fichier à 200 variables locales.
    local function AddTwoHandAlternative()
        local list = GQCall("Log", "UnfilteredWeaponList")
        if type(list) ~= "table" then
            T("Deux-mains : liste complète de GearQuest introuvable", type(list))
            return false
        end
        local mainLink = GetInventoryItemLink("player", 16)
        local offLink = GetInventoryItemLink("player", 17)
        if IsTwoHand(mainLink) then
            -- Tu portes déjà une deux-mains : la liste "Active" s'en occupe.
            T("Deux-mains : tu en portes déjà une")
            return false
        end
        local canFilter = HasGQ("Log", "WeaponShownInHunt")
        local baseScore = Score(mainLink, "MainHand") + Score(offLink, "SecondaryHand")
        local notes, best = {}, nil
        local looked, waiting = 0, false
        T("Deux-mains : liste complète de GearQuest,", #list, "armes. Tes deux mains valent", baseScore, "pts.")
        local function note(rank, entry, reason, a, b)
            notes[#notes + 1] = { rank = rank, entry = entry, reason = reason, a = a, b = b }
            T("  #" .. rank, N(entry.itemId), ":", reason, a, b)
        end
        local twoHandsSeen = 0
        for rank, entry in ipairs(list) do
            if looked >= MULTI_PLACE_DEPTH then
                break
            end
            local twoHand = entry.itemId and IsTwoHand(entry.itemId)
            if twoHand then
                twoHandsSeen = twoHandsSeen + 1
            end
            if not entry.itemId then
                -- rien
            elseif IsWorn(entry, { 16, 17 }) then
                note(rank, entry, "worn")
            elseif twoHand and canFilter and GQCall("Log", "WeaponShownInHunt", entry) ~= true then
                T("  #" .. rank, N(entry.itemId), ": cachée par tes filtres GearQuest (ou déjà obtenue)")
            elseif twoHand then
                -- Les armes à une main passent par la liste "Active" (plus
                -- haut) ; celles que tes filtres GearQuest cachent sont laissées.
                do
                    local chainLevel, chainQuest = ChainTooHigh(entry)
                    local craftProf = not chainLevel and Prof.ForeignBoPCraft(entry, Prof.current)
                    local wearProf = not chainLevel and not craftProf
                        and Prof.ForeignWearSkill(entry, Prof.current, Prof.learned)
                    if IsRemoved(entry) then
                        note(rank, entry, "removed")
                    elseif chainLevel then
                        note(rank, entry, "chain", chainLevel, chainQuest)
                    elseif craftProf then
                        note(rank, entry, "craftBoP", craftProf)
                    elseif wearProf then
                        note(rank, entry, "wearSkill", wearProf)
                    elseif ns.HardOutdoorQuest(entry) then
                        note(rank, entry, "hardQuest", ns.HardOutdoorQuest(entry))
                    else
                        looked = looked + 1
                        local targetLink = TargetLink(entry)
                        local score = Score(targetLink, "MainHand")
                        if score <= 0 and not IsCached(entry.itemId) then
                            waiting = true
                            note(rank, entry, "loading")
                        else
                            local cand = { rank = rank, entry = entry, targetLink = targetLink, score = score }
                            cand.rawGain = score - baseScore
                            cand.gain = ns.ExpectedGain(cand.rawGain, entry)
                            if not best or cand.gain > best.gain then
                                best = cand
                            end
                            notes[#notes + 1] = { rank = rank, entry = entry, cand = cand }
                            T("  #" .. rank, N(entry.itemId), ":", score, "pts, gain", cand.gain)
                            TS(targetLink, "MainHand")
                        end
                    end
                end
            end
        end
        T("Deux-mains vues :", twoHandsSeen, "- meilleure :", best and N(best.entry.itemId), best and best.gain)
        if not best or best.gain <= 0.05 then
            return waiting
        end
        -- Pourquoi pas les armes mieux classées : une ligne par arme.
        local skipped = {}
        for _, n in ipairs(notes) do
            if n.rank < best.rank then
                if n.cand then
                    if n.cand.rawGain <= 0.05 then
                        skipped[#skipped + 1] = { rank = n.rank, entry = n.entry, reason = "noGain", a = n.cand.score, b = baseScore }
                    else
                        skipped[#skipped + 1] = { rank = n.rank, entry = n.entry, reason = "outscored", a = n.cand.gain }
                    end
                else
                    skipped[#skipped + 1] = n
                end
            end
        end
        results[#results + 1] = {
            slotName = "MainHand",
            entry = best.entry,
            rank = best.rank,
            skipped = skipped,
            targetLink = best.targetLink,
            baseLinks = { mainLink, offLink },
            gain = best.gain,
            rawGain = best.rawGain,
        }
        return waiting
    end

    for _, slotName in ipairs(slots) do
        local invSlots = GQCall("Data", "GetInventorySlots", slotName) or {}

        if slotName == "SecondaryHand" and dualWield then
            -- Pour qui porte deux armes, la main gauche est traitée avec la
            -- liste Weapons de GearQuest (voir MainHand).
        elseif slotName == "MainHand" and dualWield then
            local places = {
                { inv = 16, scoreSlot = "MainHand", label = "MainHand" },
                { inv = 17, scoreSlot = "SecondaryHand", label = "SecondaryHand" },
            }
            local fits = function(entry)
                return HandsFor(entry.itemId)
            end
            if EvaluateMultiPlace(SlotEntries(slotName), places, fits, results) then
                pending = true
            end
        elseif #invSlots > 1 then
            local places = {}
            for _, inv in ipairs(invSlots) do
                places[#places + 1] = { inv = inv, scoreSlot = slotName, label = slotName }
            end
            local fits = function()
                local all = {}
                for _, inv in ipairs(invSlots) do
                    all[inv] = true
                end
                return all
            end
            if EvaluateMultiPlace(SlotEntries(slotName), places, fits, results) then
                pending = true
            end
        else
            -- Une seule place : le premier objet de la liste "Active" de
            -- GearQuest, sans ceux que tu as retirés ni ceux dont la suite de
            -- quêtes demande un niveau plus haut. Si tu le portes déjà,
            -- l'emplacement est fait. S'il vient d'un boss rare (son gain
            -- compte pour un dixième), on regarde aussi les suivants, jusqu'au
            -- premier qui ne vient pas d'un boss rare, et on garde celui qui
            -- rapporte le plus.
            -- Pièces d'armure : on compare les premiers objets de sa liste
            -- complète, même sous celui que tu portes (ns.ArmorEntries).
            local armor = ns.ARMOR_SLOTS[slotName]
            local picks = {}
            local skipped = {}
            local hand = slotName == "MainHand" or slotName == "SecondaryHand"
            local entries = armor and ns.ArmorEntries(slotName) or SlotEntries(slotName)
            if hand then
                T(slotName .. " : liste \"Active\" de GearQuest,", #entries, "objets")
            end
            for rank, entry in ipairs(entries) do
                if armor and #picks >= ns.ARMOR_DEPTH then
                    break
                end
                if not entry.itemId then
                    -- rien
                elseif armor and IsWorn(entry, invSlots) then
                    skipped[#skipped + 1] = { rank = rank, entry = entry, reason = "worn" }
                elseif armor and not IsRemoved(entry) and ns.HiddenInGearQuest(entry, slotName) then
                    -- Caché par tes filtres GearQuest, ou déjà obtenu.
                else
                    local chainLevel, chainQuest = ChainTooHigh(entry)
                    local craftProf = not chainLevel and Prof.ForeignBoPCraft(entry, Prof.current)
                    local wearProf = not chainLevel and not craftProf
                        and Prof.ForeignWearSkill(entry, Prof.current, Prof.learned)
                    if IsRemoved(entry) then
                        skipped[#skipped + 1] = { rank = rank, entry = entry, reason = "removed" }
                    elseif chainLevel then
                        skipped[#skipped + 1] = { rank = rank, entry = entry, reason = "chain", a = chainLevel, b = chainQuest }
                    elseif craftProf then
                        skipped[#skipped + 1] = { rank = rank, entry = entry, reason = "craftBoP", a = craftProf }
                    elseif wearProf then
                        skipped[#skipped + 1] = { rank = rank, entry = entry, reason = "wearSkill", a = wearProf }
                    elseif ns.HardOutdoorQuest(entry) then
                        local hardLevel, outdoorQuest = ns.HardOutdoorQuest(entry)
                        skipped[#skipped + 1] = { rank = rank, entry = entry, reason = "hardQuest", a = hardLevel, b = outdoorQuest }
                    else
                        if IsWorn(entry, invSlots) then
                            if hand then
                                T("  #" .. rank, N(entry.itemId), ": worn")
                            end
                            break
                        end
                        picks[#picks + 1] = { entry = entry, rank = rank }
                        if not armor and (ns.RareBossOdds(entry) >= 1 or #picks >= MULTI_PLACE_DEPTH) then
                            break
                        end
                        if hand then
                            T("  #" .. rank, N(entry.itemId), ": boss rare, on regarde aussi le suivant")
                        end
                    end
                    if hand and skipped[#skipped] and skipped[#skipped].rank == rank then
                        local s = skipped[#skipped]
                        T("  #" .. rank, N(entry.itemId), ":", s.reason, s.a, s.b)
                    end
                end
            end

            -- Gain de chaque objet retenu ; le meilleur devient l'objectif.
            local best, skip, waiting
            local mainHandLink = GetInventoryItemLink("player", 16)
            for _, pick in ipairs(picks) do
                local entry = pick.entry
                local targetLink = TargetLink(entry)
                local targetScore = Score(targetLink, slotName)
                if hand then
                    T("  #" .. pick.rank, N(entry.itemId), ": retenu,", targetScore, "pts, lien", tostring(targetLink):gsub("|", "||"),
                        "- en cache :", IsCached(entry.itemId))
                    TS(targetLink, slotName)
                end
                if targetScore <= 0 and not IsCached(entry.itemId) then
                    pending = true
                    if armor then
                        -- Un objet lent à charger ne bloque pas les autres. GearQuest
                        -- n'a peut-être jamais affiché celui-ci : on le demande.
                        if C_Item and C_Item.RequestLoadItemDataByID then
                            pcall(C_Item.RequestLoadItemDataByID, entry.itemId)
                        end
                        skipped[#skipped + 1] = { rank = pick.rank, entry = entry, reason = "loading" }
                    else
                        waiting = true
                    end
                else
                    local baseScore, baseLinks = 0, {}
                    if slotName == "MainHand" and IsTwoHand(entry.itemId) then
                        -- Arme à deux mains : remplace main droite + main gauche.
                        local offLink = GetInventoryItemLink("player", 17)
                        baseScore = Score(mainHandLink, "MainHand") + Score(offLink, "SecondaryHand")
                        baseLinks = { mainHandLink, offLink }
                    elseif slotName == "SecondaryHand" and IsTwoHand(mainHandLink) then
                        skip = true
                    else
                        local link = invSlots[1] and GetInventoryItemLink("player", invSlots[1])
                        baseScore = Score(link, slotName)
                        baseLinks = { link }
                    end
                    pick.targetLink, pick.baseLinks = targetLink, baseLinks
                    pick.baseScore = baseScore
                    pick.rawGain = targetScore - baseScore
                    -- Un objet de boss rare compte pour un dixième (ns.RareBossOdds).
                    pick.gain = ns.ExpectedGain(pick.rawGain, entry)
                    if hand then
                        T("  porté :", baseScore, "pts - gain :", pick.gain, skip and "(écarté : tu portes une deux-mains)" or "")
                    end
                    if not best or pick.gain > best.gain then
                        best = pick
                    end
                end
            end

            -- En attente d'un objet pas encore chargé : on ne choisit pas encore.
            if best and not waiting and not skip and best.gain > 0.05 then
                -- Les objets mieux classés que l'objectif : ceux écartés par
                -- GearQuest, et les objets de boss rares qui rapportent moins.
                local shown = {}
                for _, n in ipairs(skipped) do
                    if n.rank < best.rank then
                        shown[#shown + 1] = n
                    end
                end
                for _, pick in ipairs(picks) do
                    if pick.rank < best.rank and pick.rawGain then
                        if pick.rawGain <= 0.05 then
                            shown[#shown + 1] = { rank = pick.rank, entry = pick.entry, reason = "noGain",
                                a = pick.rawGain + pick.baseScore, b = pick.baseScore }
                        elseif ns.RareBossOdds(pick.entry) >= 1 then
                            shown[#shown + 1] = { rank = pick.rank, entry = pick.entry, reason = "lessGain",
                                a = pick.gain, b = best.gain }
                        else
                            shown[#shown + 1] = { rank = pick.rank, entry = pick.entry, reason = "rareBoss",
                                a = pick.gain, b = best.gain }
                        end
                    end
                end
                table.sort(shown, function(a, b)
                    return a.rank < b.rank
                end)
                results[#results + 1] = {
                    slotName = slotName,
                    entry = best.entry,
                    rank = best.rank,
                    skipped = shown,
                    targetLink = best.targetLink,
                    baseLinks = best.baseLinks,
                    gain = best.gain,
                    rawGain = best.rawGain,
                }
            end
            local top = (best and best.entry) or (picks[1] and picks[1].entry)

            if slotName == "MainHand" and not (top and IsTwoHand(top.itemId)) then
                if AddTwoHandAlternative() then
                    pending = true
                end
            end
        end
    end

    -- Deux-mains contre paire (sans deux armes) : la deux-mains remplace les
    -- deux mains, l'arme à une main et la main gauche se complètent. Chaque
    -- gain est compté par rapport à ce que tu portes : on compare la
    -- deux-mains au total de la paire et on ne garde que le meilleur choix,
    -- avec une ligne qui dit pourquoi.
    if not dualWield then
        local twoHand, oneHand, off
        for _, result in ipairs(results) do
            if result.slotName == "SecondaryHand" then
                off = result
            elseif result.slotName == "MainHand" and IsTwoHand(result.entry.itemId) then
                if not twoHand or result.gain > twoHand.gain then
                    twoHand = result
                end
            elseif result.slotName == "MainHand" then
                oneHand = result
            end
        end
        local pair = {}
        local pairGain = 0
        for _, result in pairs({ one = oneHand, off = off }) do
            pair[#pair + 1] = result
            pairGain = pairGain + result.gain
        end
        if twoHand and #pair > 0 then
            local twoName = ItemName(twoHand.entry, twoHand.targetLink)
            local drop = {}
            if twoHand.gain > pairGain then
                for _, result in ipairs(pair) do
                    drop[result] = true
                end
                if #pair == 2 then
                    twoHand.handNote = L["Better than %s + %s (+%s pts in all)."]:format(ItemName(oneHand.entry, oneHand.targetLink),
                        ItemName(off.entry, off.targetLink), FormatNumber(pairGain))
                else
                    twoHand.handNote = L["Better than %s (+%s pts) with your other hand as it is."]
                        :format(ItemName(pair[1].entry, pair[1].targetLink), FormatNumber(pairGain))
                end
                T("Deux-mains", twoName, twoHand.gain, "> paire", pairGain)
            else
                drop[twoHand] = true
                for _, result in ipairs(pair) do
                    if #pair == 2 then
                        result.handNote = L["Two-hander %s: +%s pts, less than %s + %s (+%s pts in all)."]:format(twoName,
                            FormatNumber(twoHand.gain), ItemName(oneHand.entry, oneHand.targetLink),
                            ItemName(off.entry, off.targetLink), FormatNumber(pairGain))
                    else
                        result.handNote = L["Two-hander %s: +%s pts, less than this item (+%s pts)."]
                            :format(twoName, FormatNumber(twoHand.gain), FormatNumber(pairGain))
                    end
                end
                T("Deux-mains", twoName, twoHand.gain, "<= paire", pairGain)
            end
            for i = #results, 1, -1 do
                if drop[results[i]] then
                    table.remove(results, i)
                end
            end
        end
    end

    table.sort(results, function(a, b)
        return a.gain > b.gain
    end)
    return results, pending
end

-- Pourquoi l'objectif n'est pas le #1 de GearQuest : une ligne par objet
-- mieux classé que lui, avec la raison pour laquelle il a été écarté.
local SKIP_TEXT = {
    removed = "#%d %s: removed in GearQuest.",
    worn = "#%d %s: you already wear it.",
    loading = "#%d %s: still loading.",
    noPlace = "#%d %s: no free place for it.",
    twoHandAbove = "#%d %s: another two-hander ranks higher in GearQuest.",
}

local function SkippedLines(result)
    local lines = {}
    if not result.rank or result.rank <= 1 then
        return lines
    end
    lines[1] = L["GearQuest ranks this item #%d."]:format(result.rank)
    for _, n in ipairs(result.skipped or {}) do
        local name = ItemName(n.entry, TargetLink(n.entry))
        local text
        if n.reason == "chain" then
            if n.b then
                text = L["#%d %s: its quest chain needs level %d (%s)."]:format(n.rank, name, n.a, n.b)
            else
                text = L["#%d %s: its quest chain needs level %d."]:format(n.rank, name, n.a)
            end
        elseif n.reason == "craftBoP" then
            if type(n.a) == "string" and n.a ~= "" then
                text = L["#%d %s: binds when picked up and is made with %s, not one of your professions."]
                    :format(n.rank, name, L[n.a])
            else
                text = L["#%d %s: binds when picked up and is made with a profession you don't have."]:format(n.rank, name)
            end
        elseif n.reason == "wearSkill" then
            text = L["#%d %s: needs %s to be worn, not one of your professions."]:format(n.rank, name, L[n.a])
        elseif n.reason == "hardQuest" then
            if type(n.a) == "number" and n.b then
                text = L["#%d %s: its quest chain has quests outside a dungeon (%s), too hard before level %d."]
                    :format(n.rank, name, n.b, n.a)
            elseif type(n.a) == "number" then
                text = L["#%d %s: quest outside a dungeon, too hard before level %d."]:format(n.rank, name, n.a)
            else
                text = L["#%d %s: quest outside a dungeon, too hard for your level."]:format(n.rank, name)
            end
        elseif n.reason == "otherPlace" then
            text = L["#%d %s: objective of the other place (+%s pts)."]:format(n.rank, name, FormatNumber(n.a))
        elseif n.reason == "outscored" then
            text = L["#%d %s: +%s pts, less than the objectives chosen."]:format(n.rank, name, FormatNumber(n.a))
        elseif n.reason == "rareBoss" then
            text = L["#%d %s: rare boss, its gain counts ÷%d: +%s pts, less than this item (+%s pts)."]
                :format(n.rank, name, math.floor(1 / ns.RareBossOdds(n.entry) + 0.5), FormatNumber(n.a), FormatNumber(n.b))
        elseif n.reason == "lessGain" then
            text = L["#%d %s: +%s pts, less than this item (+%s pts)."]
                :format(n.rank, name, FormatNumber(n.a), FormatNumber(n.b))
        elseif n.reason == "noGain" then
            text = L["#%d %s: %s pts, no better than what you wear (%s pts)."]
                :format(n.rank, name, FormatNumber(n.a), FormatNumber(n.b))
        elseif n.reason == "pairLess" then
            text = L["#%d %s: with your other hand, +%s pts in all, less than this two-hander (+%s pts)."]
                :format(n.rank, name, FormatNumber(n.a), FormatNumber(n.b))
        elseif n.reason == "twoHandLess" then
            text = L["#%d %s: two-hander, +%s pts, less than your two weapons (+%s pts)."]
                :format(n.rank, name, FormatNumber(n.a), FormatNumber(n.b))
        elseif SKIP_TEXT[n.reason] then
            text = L[SKIP_TEXT[n.reason]]:format(n.rank, name)
        end
        -- Un gain d'objet de boss rare a été divisé : on le dit.
        local gainReason = n.reason == "otherPlace" or n.reason == "outscored"
            or n.reason == "pairLess" or n.reason == "twoHandLess"
        if text and gainReason and ns.RareBossOdds(n.entry) < 1 then
            text = text .. " " .. L["(rare boss: gain ÷%d)"]:format(math.floor(1 / ns.RareBossOdds(n.entry) + 0.5))
        end
        if text then
            lines[#lines + 1] = text
        end
    end
    return lines
end

-- Lignes de GAIN : à gauche la stat gagnée ou perdue ("+10 Intellect"), à
-- droite les points qu'elle rapporte ou coûte. Couleurs lisibles sur le
-- parchemin. La colonne de droite fait le total du gain.
-- Renvoie nil si une stat n'est pas encore chargée. Deuxième retour : les
-- stats du jeu que Gear Autopilot ne connaît pas (comptées 0), noms affichés.
-- inTooltip : couleurs pour fond sombre, et le poids de chaque stat
-- ("+10 Intellect × 0,32"). Troisième retour : le total de toutes les lignes,
-- même celles trop petites pour être affichées.
local function StatDiffRows(result, inTooltip)
    local slots = result.baseSlots or {}
    if result.slotName == "MainHand" and #result.baseLinks == 2 then
        -- Arme à deux mains contre main droite + main gauche.
        slots = { "MainHand", "SecondaryHand" }
    end
    local diff = {}
    local loading = false
    local function add(link, slotName, sign)
        if not link then
            return
        end
        local itemId = tonumber(link:match("item:(%d+)"))
        if not itemId or not IsCached(itemId) then
            loading = true
            return
        end
        local ok, parts = pcall(ItemParts, link, slotName, itemId)
        if not ok then
            NoteError("ItemParts", parts)
            return
        end
        for key, part in pairs(parts or {}) do
            -- Deux passifs différents ne se soustraient pas dans une même ligne :
            -- celui de l'objet porté a la sienne, en négatif.
            if key == "proc" and sign < 0 then
                key = "wornProc"
            end
            local row = diff[key]
            if not row then
                row = { key = key, value = 0, points = 0 }
                diff[key] = row
            end
            row.value = row.value + sign * part.value
            row.points = row.points + sign * part.points
            -- Points par unité. Pas les mêmes sur les deux objets (vitesse de
            -- l'arme...) : pas de poids unique à montrer.
            local unit = part.value ~= 0 and part.points / part.value or 0
            if row.unit and math.abs(row.unit - unit) > 0.0005 then
                row.mixed = true
            end
            row.unit = row.unit or unit
        end
    end
    add(result.targetLink, result.slotName, 1)
    for i = 1, #result.baseLinks do
        add(result.baseLinks[i], slots[i] or result.slotName, -1)
    end
    if loading then
        return nil
    end

    local rows = {}
    local unknown = {}
    local total = 0
    for key, row in pairs(diff) do
        total = total + row.points
        -- Points de dégâts par seconde et pourcentages (critique, toucher...) :
        -- avec une décimale.
        row.decimal = key == "dps" or Catalog.PERCENT[key]
        if (row.decimal and math.abs(row.value) >= 0.1) or math.abs(row.value) >= 1 or math.abs(row.points) >= 0.05 then
            rows[#rows + 1] = row
        end
        if unknownStats[key] then
            unknown[#unknown + 1] = Catalog.Label(key)
        end
    end
    table.sort(unknown)
    -- Ce qui rapporte le plus en haut, ce qui coûte le plus en bas.
    table.sort(rows, function(a, b)
        if math.abs(a.points - b.points) >= 0.005 then
            return a.points > b.points
        end
        return a.value > b.value
    end)

    local up = inTooltip and "|cff20ff20" or "|cff0b5d0b"
    local down = inTooltip and "|cffff4040" or "|cff8b1010"
    local none = inTooltip and "|cffaaaaaa" or "|cff6b5a45"
    local lines = {}
    for _, row in ipairs(rows) do
        local label = Catalog.Label(row.key)
        local isProc = row.key == "proc" or row.key == "wornProc"
        if inTooltip and not isProc and not row.mixed and math.abs(row.points) >= 0.05 and math.abs(row.value) > 0 then
            local weight = string.format(math.abs(row.unit) < 0.1 and "%.3f" or "%.2f", row.unit)
            if ns.IsFrench() then
                weight = weight:gsub("%.", ",")
            end
            label = label .. " × " .. weight
        end
        local amount = row.decimal and FormatNumber(math.abs(row.value)) or tostring(math.floor(math.abs(row.value) + 0.5))
        if Catalog.PERCENT[row.key] then
            amount = amount .. " %"
        end
        local left
        if isProc then
            -- Le passif n'a pas de quantité : seulement ses points.
            left = (row.points >= 0 and up or down) .. label .. "|r"
        elseif row.value >= 0 then
            left = up .. "+" .. amount .. " " .. label .. "|r"
        else
            left = down .. "-" .. amount .. " " .. label .. "|r"
        end
        local right
        if row.points >= 0.05 then
            right = up .. "+" .. FormatNumber(row.points) .. " pts|r"
        elseif row.points <= -0.05 then
            right = down .. "-" .. FormatNumber(-row.points) .. " pts|r"
        else
            right = none .. "0 pts|r"
        end
        lines[#lines + 1] = { left = left, right = right }
    end
    return lines, unknown, total
end

-- Le texte "comment l'obtenir" de GearQuest, tel qu'il l'affiche dans son journal.
-- Les lignes de suite de quêtes de GearQuest ("Part of a quest chain." puis
-- une ligne par quête) : leur position dans la description, pour les
-- retirer quand le bloc "comment l'obtenir" les remplace.
local function ChainLineRange(entry, lines)
    local gq = _G.GearQuest
    local gqL = gq and gq.L
    if type(gqL) ~= "table" then
        return nil
    end
    local ok, header = pcall(function()
        return gqL["\nPart of a quest chain."]
    end)
    if not ok or type(header) ~= "string" then
        return nil
    end
    local steps = GQCall("Data", "QuestChainSteps", entry)
    if type(steps) ~= "table" then
        return nil
    end
    local count = 0
    for _, step in ipairs(steps) do
        if type(step) == "table" and type(step[2]) == "string" and step[2] ~= "" then
            count = count + 1
        end
    end
    for i = 1, #lines do
        if lines[i] == header then
            return i, math.min(#lines, i + count)
        end
    end
    return nil
end

local function DescriptionText(entry, skipChain)
    local lines = GQCall("Log", "BuildDetailLines", entry)
    if type(lines) == "table" and #lines > 0 then
        local parts = {}
        local skipFrom, skipTo
        if skipChain then
            skipFrom, skipTo = ChainLineRange(entry, lines)
        end
        for i = 1, #lines do
            local line = lines[i]
            if skipFrom and i >= skipFrom and i <= skipTo then
                line = nil
            end
            if type(line) == "string" then
                if i == 1 then
                    line = TL(line)
                end
                parts[#parts + 1] = line
            end
        end
        local text = table.concat(parts, "\n"):gsub("^\n+", "")
        text = GQCall("Data", "SanitizeText", text) or text
        if text ~= "" then
            return text
        end
    end
    -- Repli : source brute.
    local parts = {}
    if type(entry.sourceType) == "string" then
        parts[#parts + 1] = GQCall(nil, "GetSourceLabel", entry.sourceType)
    end
    for _, field in ipairs({ "npc", "questName", "profession", "zone" }) do
        if type(entry[field]) == "string" and entry[field] ~= "" then
            parts[#parts + 1] = entry[field]
        end
    end
    return table.concat(parts, " – ")
end

local function IsTracked(entry)
    local db = _G.GearQuestForeverCharDB
    local id = entry and entry.id
    local record = id and type(db) == "table" and type(db.hunts) == "table" and db.hunts[id]
    return type(record) == "table" and (record.status == "tracked" or record.status == "active")
end

local function OpenInGearQuest(result)
    if result and result.entry and result.entry.id then
        GQCall("Log", "Show")
        GQCall("Log", "SelectHunt", result.entry.id, true, result.entry)
    end
end

---------------------------------------------------------------------------
-- Comment obtenir l'objet : les étapes de sa suite de quêtes, et ce qu'il
-- faut faire maintenant. L'ordre des quêtes vient de GearQuest ; qui donne
-- et reprend chaque quête, où sont les PNJ et qui laisse tomber les objets
-- viennent de QuestieDB ; les cartes et les entrées des donjons viennent de
-- Questie s'il est là ; la tranche de niveau des donjons vient de Forever
-- Dungeon Journal s'il est là. Une donnée manquante donne une phrase plus
-- simple, jamais une fausse indication.
---------------------------------------------------------------------------

local function Safe(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, a, b = pcall(fn, ...)
    if ok then
        return a, b
    end
    return nil
end

-- Un champ de QuestieDB : kind = "Quest", "Npc", "Item" ou "Object".
local function DBGet(kind, id, key)
    local db = QuestDB()
    local entity = db and db[kind]
    if type(entity) ~= "table" or type(id) ~= "number" then
        return nil
    end
    return Safe(entity.Get, id, key)
end

local function IdList(value)
    return type(value) == "table" and value or {}
end

-- Le module des zones de Questie (cartes, donjons). nil sans Questie, ou
-- tant que Questie n'a pas fini de se préparer.
local questieZonesReady = false
local function QuestieZones()
    local loader = _G.QuestieLoader
    if not _G.Questie or type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then
        return nil
    end
    local zones = Safe(loader.ImportModule, loader, "ZoneDB")
    if type(zones) ~= "table" or type(zones.GetUiMapIdByAreaId) ~= "function" then
        return nil
    end
    -- Prêt quand Dun Morogh (zone 1) a bien une carte.
    if not questieZonesReady then
        questieZonesReady = Safe(zones.GetUiMapIdByAreaId, zones, 1) ~= nil
    end
    return questieZonesReady and zones or nil
end

local function UiMapForArea(areaId)
    local zones = QuestieZones()
    local uiMapId = zones and Safe(zones.GetUiMapIdByAreaId, zones, areaId)
    if type(uiMapId) == "number" and uiMapId > 0 then
        return uiMapId
    end
    return nil
end

local function AreaName(areaId)
    if type(areaId) ~= "number" or areaId <= 0 then
        return nil
    end
    local name = C_Map and Safe(C_Map.GetAreaInfo, areaId)
    if type(name) == "string" and name ~= "" then
        return name
    end
    local zones = QuestieZones()
    name = zones and Safe(zones.GetLocalizedDungeonName, zones, areaId)
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

local function IsDungeonArea(areaId)
    local zones = QuestieZones()
    return zones and Safe(zones.IsDungeonZone, areaId) == true or false
end

-- Boss rares de donjon : ils ne sont là qu'environ une fois sur 10. Le gain
-- d'un objet qu'on ne trouve que sur eux compte donc pour un dixième
-- (ns.RareBossOdds, ns.ExpectedGain : dans ns, Lua limite le fichier à 200
-- variables locales).
do
-- Chance qu'un boss rare soit dans le donjon (aucun chiffre publié pour
-- Forever ; en Classic, on le trouve en gros une fois sur 5 à 10).
local RARE_BOSS_ODDS = 0.1
-- Rangs de QuestieDB : 2 = rare élite, 4 = rare.
local RARE_RANKS = { [2] = true, [4] = true }
-- Les sources où l'objet vient d'une créature.
local DROP_SOURCES = { boss_drop = true, raid_trash = true, rare_npc = true, world_drop = true }
local rareCache = {}

-- 0.1 si l'objet ne tombe que sur des créatures rares d'un donjon, sinon 1.
function ns.RareBossOdds(entry)
    local itemId = entry and entry.itemId
    if type(itemId) ~= "number" or (entry.sourceType and not DROP_SOURCES[entry.sourceType]) then
        return 1
    end
    if rareCache[itemId] then
        return rareCache[itemId]
    end
    if not QuestDB() or not QuestieZones() then
        return 1
    end
    local count, inDungeon = 0, false
    for _, id in ipairs(IdList(DBGet("Item", itemId, "npcDrops"))) do
        if type(id) == "number" then
            -- Une seule créature qui n'est pas rare (ou de rang inconnu) suffit :
            -- on peut l'avoir à chaque fois.
            if not RARE_RANKS[DBGet("Npc", id, "rank")] then
                count = 0
                break
            end
            count = count + 1
            for areaId in pairs(IdList(DBGet("Npc", id, "spawns"))) do
                if type(areaId) == "number" and IsDungeonArea(areaId) then
                    inDungeon = true
                end
            end
        end
    end
    local odds = (count > 0 and inDungeon) and RARE_BOSS_ODDS or 1
    rareCache[itemId] = odds
    return odds
end

-- Un gain positif, compté selon la chance de trouver le boss.
function ns.ExpectedGain(gain, entry)
    if gain > 0 then
        return gain * ns.RareBossOdds(entry)
    end
    return gain
end
end

-- Donjon de Forever Dungeon Journal qui contient cette quête : nom et niveaux.
local journalIndex
local function JournalDungeon(questId)
    if not journalIndex then
        journalIndex = {}
        local fdj = _G.ForeverDungeonJournal_NS
        local db = type(fdj) == "table" and type(fdj.DB) == "table" and fdj.DB or nil
        if db then
            for name, dungeon in pairs(db) do
                if type(dungeon) == "table" and type(dungeon.quests) == "table" then
                    for _, quest in ipairs(dungeon.quests) do
                        if type(quest) == "table" and type(quest.id) == "number" then
                            journalIndex[quest.id] = { name = name, level = dungeon.level }
                        end
                    end
                end
            end
        end
    end
    return journalIndex[questId]
end

-- Dungeon Journal (Forever Dungeon Journal) : le donjon d'un objectif, son
-- entrée sur la carte (la même chose que son bouton « Afficher le lieu ») et
-- sa page dans le journal. Dans un bloc do ... end : Lua limite le fichier à
-- 200 variables locales ; seul ns.Journal sert ailleurs.
do
local Journal = {}
ns.Journal = Journal

local function FDJ()
    local fdj = _G.ForeverDungeonJournal_NS
    return type(fdj) == "table" and type(fdj.DB) == "table" and fdj or nil
end

local function Text(fn, value)
    local text = Safe(fn, value)
    return type(text) == "string" and text ~= "" and text or value
end

-- Le nom du donjon dans la langue du jeu.
function Journal.Name(key)
    local fdj = FDJ()
    return fdj and Text(fdj.LocalizeDungeonName, key) or key
end

-- Le nom du donjon dans le journal, à partir de son nom anglais, de celui
-- d'une zone ou de son nom traduit. false dans le cache : nom inconnu.
local keyCache = {}

function Journal.Key(name)
    local fdj = FDJ()
    if not fdj or type(name) ~= "string" or name == "" then
        return nil
    end
    if type(fdj.DB[name]) == "table" then
        return name
    end
    if keyCache[name] ~= nil then
        return keyCache[name] or nil
    end
    local key = Safe(fdj.DungeonFromInstanceName, name)
    if not (type(key) == "string" and type(fdj.DB[key]) == "table") then
        key = nil
        local wanted = name:lower():gsub("[%s%p]", "")
        for k, dungeon in pairs(fdj.DB) do
            if type(k) == "string" and type(dungeon) == "table" and Journal.Name(k):lower():gsub("[%s%p]", "") == wanted then
                key = k
                break
            end
        end
    end
    keyCache[name] = key or false
    return key
end

-- Le donjon d'un objectif : celui de l'étape en cours si elle s'y fait,
-- sinon celui où le journal place l'objet (boss ou quête). nil si le journal
-- n'est pas là ou ne connaît pas l'objet.
function Journal.ForEntry(entry, stepDungeon)
    local fdj = FDJ()
    if not fdj then
        return nil
    end
    local itemId = entry and tonumber(entry.itemId)
    local shared = itemId and type(fdj.SHARED_LOOT_IDS) == "table" and fdj.SHARED_LOOT_IDS[itemId]
    local source = itemId and not shared and Safe(fdj.GetItemSource, itemId)
    if type(source) ~= "table" or type(fdj.DB[source.dungeonName]) ~= "table" then
        source = nil
    end
    local key = stepDungeon and (Journal.Key(stepDungeon.journal) or Journal.Key(stepDungeon.name))
    if not key and source then
        key = source.dungeonName
    end
    if not key then
        return nil
    end
    local info = { key = key }
    if source and source.dungeonName == key then
        info.itemId = itemId
        if source.mode == "bosses" and not source.trash and type(source.bossName) == "string" then
            info.boss = Text(fdj.LocalizeBossName, source.bossName)
        end
    end
    return info
end

-- L'entrée du donjon notée par le journal : carte, x et y (de 0 à 1).
function Journal.Entrance(key)
    local fdj = FDJ()
    local dungeon = fdj and fdj.DB[key]
    local entrance = type(dungeon) == "table" and dungeon.entrance
    if type(entrance) == "table" and type(entrance.mapID) == "number"
        and type(entrance.x) == "number" and type(entrance.y) == "number" then
        return entrance
    end
    return nil
end

-- Le texte de la section DONJON : nom, niveaux, boss, accès.
function Journal.Lines(info)
    local fdj = FDJ()
    local dungeon = fdj and fdj.DB[info.key]
    if type(dungeon) ~= "table" then
        return {}
    end
    local name = Journal.Name(info.key)
    local level = dungeon.level
    if (type(level) == "string" and level ~= "") or type(level) == "number" then
        name = name .. " (" .. tostring(level) .. ")"
    end
    local lines = { name }
    if info.boss then
        lines[#lines + 1] = L["Boss: %s"]:format(info.boss)
    end
    local entrance = Journal.Entrance(info.key)
    if entrance and type(entrance.detail) == "string" and entrance.detail ~= "" then
        lines[#lines + 1] = Text(fdj.LocalizeFreeText, entrance.detail)
    end
    return lines
end

-- Une cible pour la flèche et la carte de Gear Autopilot : l'entrée du
-- donjon, quand Questie ne la connaît pas.
function Journal.ArrowTarget(key, title)
    local entrance = Journal.Entrance(key)
    if not entrance then
        return nil
    end
    local where = Journal.Name(key)
    local mapInfo = C_Map and Safe(C_Map.GetMapInfo, entrance.mapID)
    if type(mapInfo) == "table" and type(mapInfo.name) == "string" and mapInfo.name ~= "" then
        where = L["%s entrance, %s"]:format(where, mapInfo.name)
    end
    return { uiMapId = entrance.mapID, x = entrance.x * 100, y = entrance.y * 100, title = title, where = where }
end

-- Le bouton « Afficher le lieu » du journal : la carte du monde s'ouvre sur
-- l'entrée, avec son repère et sa flèche.
function Journal.ShowLocation(key)
    local fdj = FDJ()
    local entrance = Journal.Entrance(key)
    local markers = fdj and fdj.MapMarkers
    if not (entrance and type(markers) == "table" and type(markers.ShowRecordedLocationOnMap) == "function") then
        Print(L["Dungeon Journal doesn't know where this dungeon is."])
        return
    end
    local ok = pcall(markers.ShowRecordedLocationOnMap, entrance, Journal.Name(key))
    if not ok then
        Print(L["Dungeon Journal couldn't show this place."])
    end
end

-- Ouvre le journal sur le boss qui laisse tomber l'objet (ou la quête qui
-- le donne), sinon sur la page du donjon.
function Journal.Open(info)
    local fdj = FDJ()
    if not (fdj and info) then
        return
    end
    if info.itemId and Safe(fdj.OpenItemSource, info.itemId) then
        return
    end
    local frame = _G.ForeverDungeonJournalFrame
    if type(frame) == "table" and type(fdj.OpenSearchResult) == "function" then
        if not frame:IsShown() then
            if type(fdj.ToggleJournal) == "function" then
                pcall(fdj.ToggleJournal)
            else
                frame:Show()
            end
        end
        if pcall(fdj.OpenSearchResult, { dungeonName = info.key }) then
            return
        end
    end
    Print(L["Dungeon Journal couldn't open this dungeon."])
end

-- La route des quêtes du journal (le bouton en forme de flèche de sa page
-- Quêtes) : sa flèche mène de quête en quête, puis au donjon.
-- Les ailes d'un même donjon (Hache-Tripes) partent ensemble.
local function Wings(fdj, key)
    local wings = type(fdj.ROUTE_WINGS) == "table" and fdj.ROUTE_WINGS[key]
    return type(wings) == "table" and wings or { key }
end

local function RouteIsOn(fdj, key)
    for _, wing in ipairs(Wings(fdj, key)) do
        if Safe(fdj.IsRouteOn, wing) then
            return true
        end
    end
    return false
end

-- Vrai si cette étape de la route attend l'entrée dans le donjon.
local function AfterEntrance(task, byId, seen)
    for id in pairs(type(task.after) == "table" and task.after or {}) do
        if id == "entrance" then
            return true
        end
        if byId[id] and not seen[id] then
            seen[id] = true
            if AfterEntrance(byId[id], byId, seen) then
                return true
            end
        end
    end
    return false
end

-- La route d'un donjon : { on = en cours, quests = noms des quêtes à prendre
-- avant d'y entrer }. nil s'il n'y a rien à proposer : pas de route en cours
-- et aucune quête à prendre (déjà prises, faites, niveau ou réputation trop
-- bas), ou journal trop ancien. Le tri est fait par le journal lui-même.
function Journal.Route(key)
    local fdj = FDJ()
    if not (fdj and type(fdj.ToggleRoute) == "function" and type(fdj.IsRouteOn) == "function"
        and type(fdj.RouteTasks) == "function" and type(fdj.ROUTE_DUNGEONS) == "table") then
        return nil
    end
    local quests, seenQuests = {}, {}
    local faction = UnitFactionGroup("player")
    for _, wing in ipairs(Wings(fdj, key)) do
        local sides = fdj.ROUTE_DUNGEONS[wing]
        local tasks = type(sides) == "table" and sides[faction] and Safe(fdj.RouteTasks, wing)
        if type(tasks) == "table" then
            local byId = {}
            for _, task in ipairs(tasks) do
                byId[task.id] = task
            end
            for _, task in ipairs(tasks) do
                if type(task.id) == "string" and task.id:find("^take:") and not seenQuests[task.id]
                    and not task.repLate and not AfterEntrance(task, byId, {}) then
                    seenQuests[task.id] = true
                    quests[#quests + 1] = type(task.title) == "string" and task.title or "?"
                end
            end
        end
    end
    local on = RouteIsOn(fdj, key)
    if not on and #quests == 0 then
        return nil
    end
    return { on = on, quests = quests }
end

-- Lance ou arrête la route, comme le bouton du journal (il peut d'abord poser
-- une question : quêtes de trop haut niveau, suite à inclure ou non).
function Journal.ToggleRoute(key)
    local fdj = FDJ()
    if not (fdj and pcall(fdj.ToggleRoute, key)) then
        Print(L["Dungeon Journal couldn't start this route."])
    end
end

-- Prévient quand une route commence ou s'arrête, d'ici ou depuis le journal.
function Journal.OnRouteChange(callback)
    local fdj = FDJ()
    for _, name in ipairs({ "StartRoute", "StopRoute", "ToggleQuestTracking" }) do
        if fdj and type(fdj[name]) == "function" then
            hooksecurefunc(fdj, name, callback)
        end
    end
end
end

local function NpcName(id)
    local name = DBGet("Npc", id, "name")
    return type(name) == "string" and name ~= "" and name or nil
end

local function ObjectName(id)
    local name = DBGet("Object", id, "name")
    return type(name) == "string" and name ~= "" and name or nil
end

local function ItemNameById(id)
    local name = GetItemInfo(id)
    if not name then
        name = DBGet("Item", id, "name")
    end
    return type(name) == "string" and name ~= "" and name or L["Item %d"]:format(id)
end

local function QuestTitle(questId, fallback)
    return GQCall("Data", "QuestStepTitle", questId, fallback) or fallback or ("#" .. tostring(questId))
end

-- La zone où une créature (ou un objet du décor) apparaît le plus, et le
-- point le plus proche du centre de ses apparitions. Questie note
-- {-1, -1} pour ce qui est dans un donjon.
local function BestSpot(spawns)
    if type(spawns) ~= "table" then
        return nil, 0
    end
    local bestArea, bestList, total = nil, nil, 0
    for areaId, list in pairs(spawns) do
        if type(list) == "table" then
            total = total + #list
            if #list > 0 and (not bestList or #list > #bestList or (#list == #bestList and tostring(areaId) < tostring(bestArea))) then
                bestArea, bestList = areaId, list
            end
        end
    end
    if not bestList then
        return nil, 0
    end
    local sx, sy, n = 0, 0, 0
    for _, p in ipairs(bestList) do
        if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and p[1] >= 0 then
            sx, sy, n = sx + p[1], sy + p[2], n + 1
        end
    end
    if n == 0 then
        return { areaId = bestArea }, total
    end
    local cx, cy = sx / n, sy / n
    local best, bestDistance
    for _, p in ipairs(bestList) do
        if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and p[1] >= 0 then
            local distance = (p[1] - cx) ^ 2 + (p[2] - cy) ^ 2
            if not bestDistance or distance < bestDistance then
                best, bestDistance = p, distance
            end
        end
    end
    return { areaId = bestArea, x = best[1], y = best[2] }, total
end

-- Transforme un point de QuestieDB en lieu affichable. Dans un donjon, le
-- lieu devient l'entrée du donjon (si Questie la connaît).
local function MakePlace(spot)
    if not spot or type(spot.areaId) ~= "number" then
        return nil
    end
    local place = { areaId = spot.areaId, x = spot.x, y = spot.y }
    if IsDungeonArea(spot.areaId) then
        place.dungeonArea = spot.areaId
        place.x, place.y = nil, nil
        local zones = QuestieZones()
        local entrances = zones and Safe(zones.GetDungeonLocation, zones, spot.areaId)
        local entrance = type(entrances) == "table" and entrances[1]
        if type(entrance) == "table" and type(entrance[1]) == "number" and type(entrance[2]) == "number" then
            place.areaId, place.x, place.y = entrance[1], entrance[2], entrance[3]
            place.entrance = true
        end
    end
    if place.x and place.x < 0 then
        place.x, place.y = nil, nil
    end
    return place
end

-- Parmi des créatures (ou des objets du décor) : leurs noms, les plus
-- fréquentes d'abord, et où trouver la plus fréquente.
local function FindAmong(ids, kind)
    local found = {}
    for i = 1, math.min(#ids, 25) do
        local id = ids[i]
        if type(id) == "number" then
            local spot, count = BestSpot(DBGet(kind, id, "spawns"))
            found[#found + 1] = { id = id, spot = spot, count = count }
        end
    end
    table.sort(found, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.id < b.id
    end)
    -- nameIds[i] : les numéros qui portent le nom names[i].
    local names, seen, place, nameIds = {}, {}, nil, {}
    for _, f in ipairs(found) do
        local name = kind == "Npc" and NpcName(f.id) or ObjectName(f.id)
        if name and seen[name] then
            local list = nameIds[seen[name]]
            list[#list + 1] = f.id
        elseif name and #names < 3 then
            names[#names + 1] = name
            seen[name] = #names
            nameIds[#names] = { f.id }
        end
        if not place and f.spot then
            place = MakePlace(f.spot)
        end
    end
    return names, place, nameIds
end

-- Qui laisse tomber un objet, et où. Le troisième résultat donne les
-- numéros de créature de chaque nom (rien pour les objets du décor).
local function DropInfo(itemId)
    local names, place, nameIds = FindAmong(IdList(DBGet("Item", itemId, "npcDrops")), "Npc")
    if #names == 0 then
        names, place = FindAmong(IdList(DBGet("Item", itemId, "objectDrops")), "Object")
        nameIds = nil
    end
    return names, place, nameIds
end

---------------------------------------------------------------------------
-- Taux de drop : ceux d'AtlasLoot (module Donjons et raids, chargé à la
-- demande), par créature et par objet. Sans AtlasLoot, ou sans taux connu,
-- on n'affiche pas de chiffre.
---------------------------------------------------------------------------

-- Seules DropNamesText et MainDropLine servent ailleurs : le reste reste
-- dans ce bloc (Lua limite le fichier à 200 variables locales).
local DropNamesText, MainDropLine
do
local ATLASLOOT_RATES_MODULE = "AtlasLootClassic_DungeonsAndRaids"
local atlasLootLoadAsked = false

local function AddOnLoaded(name)
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    return Safe(fn, name) and true or false
end

local function AddOnLoadable(name)
    local fn = (C_AddOns and C_AddOns.GetAddOnInfo) or _G.GetAddOnInfo
    if type(fn) ~= "function" then
        return false
    end
    local ok, _, _, _, loadable = pcall(fn, name)
    return ok and loadable and true or false
end

local function AtlasLootRates()
    local al = _G.AtlasLoot
    local rates = type(al) == "table" and type(al.Data) == "table" and al.Data.Droprate
    if type(rates) ~= "table" or type(rates.GetData) ~= "function" then
        return nil
    end
    -- Les taux sont dans un module qu'AtlasLoot ne charge qu'à la demande.
    -- On le lui demande une fois ; s'il est désactivé, on n'insiste pas
    -- (AtlasLoot écrirait un message dans le chat à chaque fois).
    if not atlasLootLoadAsked and not AddOnLoaded(ATLASLOOT_RATES_MODULE) then
        local loader = al.Loader
        if not AddOnLoadable(ATLASLOOT_RATES_MODULE) then
            atlasLootLoadAsked = true
        elseif type(loader) == "table" and type(loader.LoadModule) == "function" then
            local ok, state = pcall(loader.LoadModule, loader, ATLASLOOT_RATES_MODULE)
            -- nil sans chargement : AtlasLoot n'est pas encore prêt, on
            -- redemandera la prochaine fois.
            if ok and (state ~= nil or AddOnLoaded(ATLASLOOT_RATES_MODULE)) then
                atlasLootLoadAsked = true
            end
        end
    end
    return rates
end

-- Taux de drop (en %) d'un objet sur une créature, ou nil.
local function DropRateOn(npcId, itemId)
    if type(npcId) ~= "number" or type(itemId) ~= "number" then
        return nil
    end
    local rates = AtlasLootRates()
    local rate = rates and Safe(rates.GetData, rates, npcId, itemId)
    return type(rate) == "number" and rate > 0 and rate or nil
end

-- "3.9%", ou "3,9 %" en français.
local function RateText(rate)
    local text = ("%.1f"):format(rate):gsub("%.0$", "")
    if ns.IsFrench() then
        return (text:gsub("%.", ",")) .. " %"
    end
    return text .. "%"
end

-- Les noms de ceux qui laissent tomber un objet, chacun suivi de son taux
-- de drop quand AtlasLoot le connaît : "Rhahk'Zor (3,9 %)".
function DropNamesText(names, nameIds, itemId)
    local parts = {}
    for i, name in ipairs(names) do
        local best
        for _, id in ipairs(IdList(nameIds and nameIds[i])) do
            local rate = DropRateOn(id, itemId)
            if rate and (not best or rate > best) then
                best = rate
            end
        end
        parts[i] = best and (name .. " (" .. RateText(best) .. ")") or name
    end
    return table.concat(parts, ", ")
end

-- La ligne du taux de drop de l'objet conseillé : sur le boss que nomme
-- GearQuest s'il a un taux, sinon le meilleur taux connu. nil sans taux.
local mainDropCache = {}

function MainDropLine(entry)
    local itemId = entry and entry.itemId
    if type(itemId) ~= "number" or not AtlasLootRates() then
        return nil
    end
    local pick = mainDropCache[itemId]
    if pick == nil then
        local named, best
        for _, id in ipairs(IdList(DBGet("Item", itemId, "npcDrops"))) do
            local rate = DropRateOn(id, itemId)
            local name = rate and NpcName(id)
            if name then
                if name == entry.npc and (not named or rate > named.rate) then
                    named = { rate = rate, name = name }
                end
                if not best or rate > best.rate then
                    best = { rate = rate, name = name }
                end
            end
        end
        pick = named or best or false
        -- Gardé seulement une fois les taux chargés (et QuestieDB prêt).
        if AddOnLoaded(ATLASLOOT_RATES_MODULE) and QuestDB() then
            mainDropCache[itemId] = pick
        end
    end
    if not pick then
        return nil
    end
    return L["Drop chance: %s (%s)"]:format(RateText(pick.rate), pick.name)
end
end

-- Un PNJ ou un objet du décor qui donne ou reprend une quête.
local function QuestGiver(list)
    list = IdList(list)
    local npcs, objects = IdList(list[1]), IdList(list[2])
    if #npcs > 0 then
        local names, place = FindAmong(npcs, "Npc")
        if names[1] then
            return { name = names[1], place = place }
        end
    end
    if #objects > 0 then
        local names, place = FindAmong(objects, "Object")
        if names[1] then
            return { name = names[1], place = place, object = true }
        end
    end
    return nil
end

-- Où faire les objectifs d'une quête : créatures à tuer, objets à
-- ramasser (et qui les laisse tomber), point d'arrivée, sinon la zone.
local function ObjectiveInfo(questId)
    local info = {}
    local objectives = IdList(DBGet("Quest", questId, "objectives"))
    local creatures, objects, items, killCredit = IdList(objectives[1]), IdList(objectives[2]), IdList(objectives[3]), IdList(objectives[5])
    for _, row in ipairs(items) do
        local itemId = type(row) == "table" and row[1]
        if type(itemId) == "number" then
            local names, place, nameIds = DropInfo(itemId)
            if #names > 0 then
                info.dropItem, info.dropNames, info.dropIds, info.place = itemId, names, nameIds, place
                break
            end
        end
    end
    if not info.place then
        local ids = {}
        for _, row in ipairs(creatures) do
            ids[#ids + 1] = type(row) == "table" and row[1] or nil
        end
        for _, row in ipairs(killCredit) do
            for _, id in ipairs(IdList(type(row) == "table" and row[1])) do
                ids[#ids + 1] = id
            end
        end
        if #ids > 0 then
            local names, place = FindAmong(ids, "Npc")
            info.targetNames, info.place = names, place
        end
    end
    if not info.place and #objects > 0 then
        local ids = {}
        for _, row in ipairs(objects) do
            ids[#ids + 1] = type(row) == "table" and row[1] or nil
        end
        local names, place = FindAmong(ids, "Object")
        info.objectNames, info.place = names, place
    end
    if not info.place then
        local trigger = DBGet("Quest", questId, "triggerEnd")
        if type(trigger) == "table" then
            info.place = MakePlace((BestSpot(trigger[2])))
        end
    end
    local zoneOrSort = DBGet("Quest", questId, "zoneOrSort")
    if not info.place and type(zoneOrSort) == "number" and zoneOrSort > 0 then
        info.place = MakePlace({ areaId = zoneOrSort })
    end
    -- Le donjon : par le lieu, sinon par la zone de la quête, sinon par le
    -- journal des donjons.
    local dungeonArea = info.place and info.place.dungeonArea
    if not dungeonArea and type(zoneOrSort) == "number" and zoneOrSort > 0 and IsDungeonArea(zoneOrSort) then
        dungeonArea = zoneOrSort
    end
    local journal = JournalDungeon(questId)
    if dungeonArea or journal then
        info.dungeon = {
            name = (dungeonArea and AreaName(dungeonArea)) or (journal and journal.name),
            level = journal and journal.level,
            journal = journal and journal.name,
        }
    end
    return info
end

-- Réputation demandée pour prendre une quête : tant qu'elle manque, le PNJ ne
-- la propose pas. Vient de QuestieDB, sinon de la petite liste ci-dessous.
-- Dans un bloc do ... end (limite de 200 variables locales).
do
local Reputation = {}
ns.Reputation = Reputation

-- Quêtes de Forever dont on connaît la condition (commentaires de Wowhead et
-- note de Dungeon Journal). farm : la quête répétable qui fait monter cette
-- réputation, ce qu'elle rapporte et qui la donne.
local KNOWN = {
    -- Report to Rageroar : Neutre avec les Grumegueules.
    [86752] = {
        faction = 576, value = 0, name = "Timbermaw Hold",
        farm = { quest = 86747, name = "Legashi Horns", gain = 100, npc = 235903 },
    },
}

-- Réputation de départ de chaque rang, de Haï (1) à Exalté (8).
local RANKS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }

-- Factions qui commencent sous Neutre (comme dans Questie) : si le joueur ne
-- les a pas encore rencontrées, Neutre n'est pas atteint.
local START_BELOW_NEUTRAL = { [87] = true, [576] = true, [910] = true }

local function RankOf(value)
    local rank = 1
    for i, from in ipairs(RANKS) do
        if value >= from then
            rank = i
        end
    end
    return rank
end

local function RankName(rank)
    local name = _G["FACTION_STANDING_LABEL" .. rank]
    return type(name) == "string" and name or tostring(rank)
end

-- Nom de la faction dans la langue du jeu, et réputation du joueur (0 = début
-- de Neutre). nil pour ce que le jeu ne donne pas.
local function FactionInfo(factionId)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = Safe(C_Reputation.GetFactionDataByID, factionId)
        if type(data) == "table" then
            return data.name, tonumber(data.currentStanding)
        end
    elseif GetFactionInfoByID then
        local ok, name, _, _, _, _, value = pcall(GetFactionInfoByID, factionId)
        if ok then
            return name, tonumber(value)
        end
    end
    return nil
end

-- Ce que la quête demande : { faction, value, name, farm }, ou nil.
function Reputation.Required(questId)
    local known = KNOWN[questId]
    local pair = DBGet("Quest", questId, "requiredMinRep")
    if type(pair) == "table" and type(pair[1]) == "number" and type(pair[2]) == "number" then
        local same = known and known.faction == pair[1]
        return { faction = pair[1], value = pair[2], name = same and known.name, farm = same and known.farm or nil }
    end
    return known
end

-- Où en est le joueur : met (atteinte ou non), faction, rank (rang demandé),
-- et si on les connaît : have (rang actuel), missing (points qui manquent).
function Reputation.State(required)
    local name, value = FactionInfo(required.faction)
    local result = {
        faction = type(name) == "string" and name ~= "" and name or required.name or ("#" .. required.faction),
        rank = RankName(RankOf(required.value)),
    }
    -- Demande au milieu d'un rang (Dresseurs de sabres-d'hiver : Neutre + 1500).
    local extra = required.value - RANKS[RankOf(required.value)]
    if extra > 0 then
        result.rank = result.rank .. " + " .. extra
    end
    if value then
        result.met = value >= required.value
        result.have = RankName(RankOf(value))
        result.missing = math.max(0, required.value - value)
    else
        result.met = required.value <= 0 and not START_BELOW_NEUTRAL[required.faction]
    end
    return result
end
end

-- Les données fixes d'une suite de quêtes, gardées par objet.
local pathCache = {}

local function StaticPath(entry)
    if not entry or not entry.itemId then
        return nil
    end
    local src = entry.sourceType
    if _G.GearQuest and type(_G.GearQuest.NormalizeSourceType) == "function" then
        src = Safe(_G.GearQuest.NormalizeSourceType, _G.GearQuest, src or "") or src
    end
    if src ~= "quest_reward" then
        return nil
    end
    local steps = ChainSteps(entry)
    if type(steps) ~= "table" or #steps == 0 then
        return nil
    end
    local key = entry.itemId .. "|" .. tostring(steps)
    if pathCache[key] then
        return pathCache[key]
    end
    local quests = {}
    for _, step in ipairs(steps) do
        local questId = type(step) == "table" and tonumber(step[1])
        if questId then
            local startedBy = IdList(DBGet("Quest", questId, "startedBy"))
            -- Objectifs à faire (sinon il suffit de rendre la quête, comme
            -- In Search of Thaelrid : aller voir Thaelrid).
            local hasObjectives = DBGet("Quest", questId, "triggerEnd") ~= nil
            for _, list in pairs(IdList(DBGet("Quest", questId, "objectives"))) do
                if type(list) == "table" and next(list) ~= nil then
                    hasObjectives = true
                end
            end
            local quest = {
                hasObjectives = hasObjectives,
                id = questId,
                name = type(step[2]) == "string" and step[2] or nil,
                starter = QuestGiver(startedBy),
                finisher = QuestGiver(DBGet("Quest", questId, "finishedBy")),
                objective = ObjectiveInfo(questId),
                requires = step.requires,
                optional = step.optional,
                leadsTo = step.leadsTo,
                reputation = ns.Reputation.Required(questId),
            }
            local startItem = IdList(startedBy[3])[1]
            if type(startItem) == "number" then
                local names, place, nameIds = DropInfo(startItem)
                quest.startItem = { id = startItem, dropNames = names, dropIds = nameIds, place = place }
            end
            quests[#quests + 1] = quest
        end
    end
    if #quests == 0 then
        return nil
    end
    local path = { quests = quests }
    -- Questie prépare ses cartes après la connexion : tant qu'il n'est pas
    -- prêt, on ne garde pas le résultat (les donjons seraient mal placés).
    if QuestieZones() or not _G.Questie then
        pathCache[key] = path
    end
    return path
end

-- Où en est le joueur pour une quête : faite, dans le journal, prête à
-- être rendue, objectifs qui restent.
local completedCache

local function IsQuestDone(questId)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return Safe(C_QuestLog.IsQuestFlaggedCompleted, questId) == true
    end
    if not completedCache and GetQuestsCompleted then
        completedCache = Safe(GetQuestsCompleted) or {}
    end
    return completedCache and completedCache[questId] and true or false
end

-- La première quête de la suite qui reste à faire hors donjon (son nom), ou
-- nil. Ne comptent pas : les quêtes faites, facultatives, sans objectif (il
-- suffit d'aller parler à quelqu'un) et celles de donjon. Sans QuestieDB, on
-- ne connaît pas les objectifs : nil. Dans ns : voir HardOutdoorQuest.
do
local function HasObjectives(questId)
    if DBGet("Quest", questId, "triggerEnd") ~= nil then
        return true
    end
    for _, list in pairs(IdList(DBGet("Quest", questId, "objectives"))) do
        if type(list) == "table" and next(list) ~= nil then
            return true
        end
    end
    return false
end

-- Quête de donjon d'après la liste de GearQuest, son nom ou Dungeon Journal.
local function IsInstanceQuest(questId, name)
    local gq = GetGQ()
    local known = gq and gq.Data.instanceQuest
    return (type(known) == "table" and known[questId])
        or GQCall("Log", "TextNamesInstance", name) == true
        or JournalDungeon(questId) ~= nil
end

function ns.OutdoorChainQuest(entry)
    local steps = ChainSteps(entry)
    if type(steps) ~= "table" then
        return nil
    end
    local anyInstance = false
    for _, step in ipairs(steps) do
        anyInstance = anyInstance or IsInstanceQuest(step[1], step[2])
    end
    for i, step in ipairs(steps) do
        local questId = step[1]
        -- Le donjon n'est reconnu à aucune étape : c'est celui de la quête
        -- qui donne l'objet, la dernière.
        local isInstance = IsInstanceQuest(questId, step[2]) or (i == #steps and not anyInstance)
        if not isInstance and not step.optional and not IsQuestDone(questId) and HasObjectives(questId)
            and not (QuestieZones() and ObjectiveInfo(questId).dungeon) then
            return QuestTitle(questId, step[2])
        end
    end
    return nil
end
end

local function QuestLogIndex(questId)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local index = Safe(C_QuestLog.GetLogIndexForQuestID, questId)
        if type(index) == "number" and index > 0 then
            return index
        end
        if C_QuestLog.IsOnQuest then
            return nil
        end
    end
    local count = (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and Safe(C_QuestLog.GetNumQuestLogEntries))
        or (GetNumQuestLogEntries and Safe(GetNumQuestLogEntries)) or 0
    for i = 1, count do
        local id
        if C_QuestLog and C_QuestLog.GetInfo then
            local info = Safe(C_QuestLog.GetInfo, i)
            id = type(info) == "table" and not info.isHeader and info.questID
        elseif GetQuestLogTitle then
            local _, _, _, isHeader, _, _, _, questIdAt = GetQuestLogTitle(i)
            id = not isHeader and questIdAt
        end
        if id == questId then
            return i
        end
    end
    return nil
end

-- Objectifs pas encore faits (textes du journal de quêtes).
local function OpenObjectives(questId, logIndex)
    local left, total = {}, 0
    local list = C_QuestLog and C_QuestLog.GetQuestObjectives and Safe(C_QuestLog.GetQuestObjectives, questId)
    if type(list) == "table" then
        for _, objective in ipairs(list) do
            if type(objective) == "table" and type(objective.text) == "string" and objective.text ~= "" then
                total = total + 1
                if not objective.finished then
                    left[#left + 1] = objective.text
                end
            end
        end
    elseif logIndex and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
        for i = 1, (Safe(GetNumQuestLeaderBoards, logIndex) or 0) do
            local text, _, finished = GetQuestLogLeaderBoard(i, logIndex)
            if type(text) == "string" and text ~= "" then
                total = total + 1
                if not finished then
                    left[#left + 1] = text
                end
            end
        end
    end
    return left, total
end

local function QuestReady(questId, logIndex)
    if C_QuestLog then
        if C_QuestLog.ReadyForTurnIn and Safe(C_QuestLog.ReadyForTurnIn, questId) == true then
            return true
        end
        if C_QuestLog.IsComplete and Safe(C_QuestLog.IsComplete, questId) == true then
            return true
        end
    end
    if logIndex and GetQuestLogTitle and not (C_QuestLog and C_QuestLog.GetInfo) then
        local _, _, _, _, _, isComplete = GetQuestLogTitle(logIndex)
        if isComplete == 1 then
            return true
        end
    end
    local left, total = OpenObjectives(questId, logIndex)
    return total == 0 or #left == 0
end

local function Coords(x, y)
    if ns.IsFrench() then
        return FormatNumber(x) .. " ; " .. FormatNumber(y)
    end
    return FormatNumber(x) .. ", " .. FormatNumber(y)
end

-- "Dun Morogh (64.9, 58.5)", ou "entrée à Ironforge (27.6, 47.8)".
local function PlaceText(place)
    if not place then
        return nil
    end
    local zone = AreaName(place.areaId)
    if not zone then
        return nil
    end
    local text = zone
    if place.x and place.y then
        text = text .. " (" .. Coords(place.x, place.y) .. ")"
    end
    if place.entrance then
        text = L["entrance in %s"]:format(text)
    end
    return text
end

-- Une cible pour la flèche, si on connaît la carte et les coordonnées.
local function ArrowTarget(place, title)
    if not (place and place.x and place.y) then
        return nil
    end
    local uiMapId = UiMapForArea(place.areaId)
    if not uiMapId then
        return nil
    end
    return { uiMapId = uiMapId, x = place.x, y = place.y, title = title, where = PlaceText(place) }
end

local function DungeonLine(dungeon)
    if not (dungeon and dungeon.name) then
        return nil
    end
    if type(dungeon.level) == "string" and dungeon.level ~= "" then
        return L["Dungeon %s (%s): go in a group."]:format(dungeon.name, dungeon.level)
    end
    return L["Dungeon %s: go in a group."]:format(dungeon.name)
end

-- Ce qu'il faut faire maintenant, et la liste des étapes avec leur état.
-- Renvoie nil si l'objet ne vient pas d'une suite de quêtes connue.
local function BuildPath(entry, link)
    local path = StaticPath(entry)
    if not path then
        return nil
    end
    completedCache = nil
    local quests = path.quests
    local rewardName = ItemName(entry, link)

    -- État de chaque quête. Une quête faite ou en cours veut dire que celles
    -- qu'elle demande sont faites (l'étape d'avant dans la suite, et les
    -- prérequis ajoutés depuis QuestieDB).
    local states, indexById = {}, {}
    for i, quest in ipairs(quests) do
        states[i] = { done = IsQuestDone(quest.id), logIndex = QuestLogIndex(quest.id) }
        indexById[quest.id] = i
    end
    local function MarkRequiresDone(i)
        for _, id in ipairs(quests[i].requires or {}) do
            local j = indexById[id]
            if j and j ~= i and not states[j].done then
                states[j].done = true
                states[j].logIndex = nil
                MarkRequiresDone(j)
            end
        end
    end
    for i = #quests, 1, -1 do
        if states[i].done or states[i].logIndex then
            MarkRequiresDone(i)
        end
    end

    local current
    for i = 1, #quests do
        if not states[i].done then
            current = i
            break
        end
    end

    -- Liste des étapes : une ligne par action, avec son libellé devant
    -- ("Prendre : ...", "Faire : ...", "Rendre : ..."). Pas de "Faire" pour
    -- une quête sans objectif.
    local lines = {}
    local function AddLine(label, text, suffix, status)
        text = L["%s: %s"]:format(label, text)
        if suffix then
            text = text .. " – " .. suffix
        end
        lines[#lines + 1] = { text = text, status = status }
    end
    for i, quest in ipairs(quests) do
        local title = QuestTitle(quest.id, quest.name)
        if quest.optional then
            title = L["%s (optional)"]:format(title)
        end
        local st = states[i]
        local isCurrent = i == current
        local ready = not st.done and st.logIndex and QuestReady(quest.id, st.logIndex)
        local function Status(done, now)
            return ((st.done or done) and "done") or (isCurrent and now and "current") or "todo"
        end
        local taken = st.logIndex ~= nil
        local takeNow = not taken
        -- Réputation demandée : une étape de plus avant de prendre la quête.
        local reputation = quest.reputation and ns.Reputation.State(quest.reputation)
        if reputation then
            local met = taken or reputation.met
            local suffix
            if not st.done and not met and reputation.have then
                suffix = L["you: %s, %d points to go"]:format(reputation.have, reputation.missing)
            end
            AddLine(L["Reputation"], L["%s with %s"]:format(reputation.rank, reputation.faction), suffix, Status(met, not met))
            takeNow = takeNow and met
        end
        if quest.startItem then
            local have = getItemCount(quest.startItem.id) > 0
            AddLine(L["Get"], ItemNameById(quest.startItem.id), nil, Status(taken or have, takeNow and not have))
            takeNow = takeNow and have
        end
        local starter = quest.starter and quest.starter.name
            or (quest.startItem and ItemNameById(quest.startItem.id))
        AddLine(L["Take"], title, starter, Status(taken, takeNow))
        local hasObjectives = quest.hasObjectives
        if not hasObjectives and taken then
            local _, total = OpenObjectives(quest.id, st.logIndex)
            hasObjectives = total > 0
        end
        if hasObjectives then
            local suffix
            local dungeon = quest.objective and quest.objective.dungeon
            if dungeon and dungeon.name then
                suffix = L["dungeon %s"]:format(dungeon.name)
                if type(dungeon.level) == "string" and dungeon.level ~= "" then
                    suffix = suffix .. " (" .. dungeon.level .. ")"
                end
            end
            AddLine(L["Do"], title, suffix, Status(ready, taken))
        end
        AddLine(L["Turn in"], title, quest.finisher and quest.finisher.name, Status(false, ready))
    end
    local lastState = states[#quests]
    AddLine(L["Choose"], rewardName, nil, lastState.done and "done" or "todo")

    -- Ce qu'il faut faire maintenant.
    local now, target, stepDungeon = {}, nil, nil
    if not current then
        now[#now + 1] = L["Quest chain done."]
        return { now = now, lines = lines }
    end
    local quest = quests[current]
    local st = states[current]
    local title = QuestTitle(quest.id, quest.name)
    local function Where(place, label)
        local text = PlaceText(place)
        if text then
            now[#now + 1] = L["Where: %s"]:format(text)
            target = target or ArrowTarget(place, label)
        end
    end

    if not st.logIndex then
        -- La quête n'est pas encore prise. D'abord la réputation demandée.
        local reputation = quest.reputation and ns.Reputation.State(quest.reputation)
        if reputation and not reputation.met then
            now[#now + 1] = L['Reach %s with %s: "%s" is not offered before that.']:format(reputation.rank, reputation.faction, title)
            if reputation.have then
                now[#now + 1] = L["Your reputation: %s, %d points to go."]:format(reputation.have, reputation.missing)
            end
            local farm = quest.reputation.farm
            if farm then
                local giver = QuestGiver({ { farm.npc } })
                local farmTitle = QuestTitle(farm.quest, farm.name)
                if giver then
                    now[#now + 1] = L['Repeatable quest "%s" from %s: +%d reputation each time.']:format(farmTitle, giver.name, farm.gain)
                else
                    now[#now + 1] = L['Repeatable quest "%s": +%d reputation each time.']:format(farmTitle, farm.gain)
                end
            end
            now[#now + 1] = L["Then:"]
        end
        local item = quest.startItem
        if item then
            local itemName = ItemNameById(item.id)
            if getItemCount(item.id) > 0 then
                now[#now + 1] = L['Right-click %s in your bags to start "%s".']:format(itemName, title)
            else
                now[#now + 1] = L['Get %s, then right-click it to start "%s".']:format(itemName, title)
                if #item.dropNames > 0 then
                    now[#now + 1] = L["Dropped by: %s"]:format(DropNamesText(item.dropNames, item.dropIds, item.id))
                    Where(item.place, item.dropNames[1])
                end
            end
        elseif quest.starter then
            if quest.starter.object then
                now[#now + 1] = L['Start "%s" at %s.']:format(title, quest.starter.name)
            elseif quest.optional then
                now[#now + 1] = L['Optional: accept "%s" from %s.']:format(title, quest.starter.name)
            else
                now[#now + 1] = L['Accept "%s" from %s.']:format(title, quest.starter.name)
            end
            Where(quest.starter.place, quest.starter.name)
        else
            now[#now + 1] = L['Accept the quest "%s".']:format(title)
        end
    elseif not QuestReady(quest.id, st.logIndex) then
        -- Objectifs à faire.
        now[#now + 1] = L['Do "%s":']:format(title)
        local left = OpenObjectives(quest.id, st.logIndex)
        for _, text in ipairs(left) do
            now[#now + 1] = "  - " .. text
        end
        local objective = quest.objective or {}
        if objective.dropNames and #objective.dropNames > 0 then
            now[#now + 1] = L["Dropped by: %s"]:format(DropNamesText(objective.dropNames, objective.dropIds, objective.dropItem))
        end
        local dungeonLine = DungeonLine(objective.dungeon)
        if dungeonLine then
            now[#now + 1] = dungeonLine
        end
        local label = (objective.dropNames and objective.dropNames[1])
            or (objective.targetNames and objective.targetNames[1])
            or (objective.objectNames and objective.objectNames[1])
            or (objective.dungeon and objective.dungeon.name) or title
        local before = #now
        Where(objective.place, label)
        stepDungeon = objective.dungeon
        -- Donjon dont Questie ne connaît pas l'entrée : celle de Dungeon
        -- Journal remplace la ligne "Où" sans coordonnées.
        if not target and stepDungeon then
            local key = ns.Journal.Key(stepDungeon.journal) or ns.Journal.Key(stepDungeon.name)
            target = key and ns.Journal.ArrowTarget(key, label)
            if target then
                now[before + 1] = L["Where: %s"]:format(target.where)
            end
        end
    else
        -- Prête à être rendue.
        if quest.finisher then
            now[#now + 1] = L['Turn in "%s" to %s.']:format(title, quest.finisher.name)
            Where(quest.finisher.place, quest.finisher.name)
        else
            now[#now + 1] = L['Turn in "%s".']:format(title)
        end
        if current == #quests then
            now[#now + 1] = L["Then choose %s as your reward."]:format(rewardName)
        end
    end

    -- Quête d'introduction : vers quelle quête elle mène, la rendre avant
    -- de prendre celle-ci, et qui donne cette quête si on la saute.
    local leadsTo = quest.optional and indexById[quest.leadsTo] and quests[indexById[quest.leadsTo]]
    if leadsTo then
        local nextTitle = QuestTitle(leadsTo.id, leadsTo.name)
        now[#now + 1] = L['It leads to "%s": turn it in before you accept that quest.']:format(nextTitle)
        if not st.logIndex and leadsTo.starter and not leadsTo.starter.object then
            now[#now + 1] = L['You can also skip it and accept "%s" from %s.']:format(nextTitle, leadsTo.starter.name)
            Where(leadsTo.starter.place, leadsTo.starter.name)
        end
    end
    return { now = now, lines = lines, target = target, dungeon = stepDungeon }
end

-- Repère sur le lieu d'une étape : un point TomTom s'il est là (avec la
-- flèche si withArrow), sinon le repère de la carte du jeu. Un seul repère
-- de Gear Autopilot à la fois. Renvoie "tomtom", "pin" ou nil.
local markerUid

local function AddMarker(target, withArrow)
    local tomtom = _G.TomTom
    if type(tomtom) == "table" and type(tomtom.AddWaypoint) == "function" then
        if markerUid and type(tomtom.RemoveWaypoint) == "function" then
            pcall(tomtom.RemoveWaypoint, tomtom, markerUid)
        end
        local ok, uid = pcall(tomtom.AddWaypoint, tomtom, target.uiMapId, target.x / 100, target.y / 100, {
            title = target.title,
            from = "Gear Autopilot",
            persistent = false,
            minimap = true,
            world = true,
            crazy = withArrow and true or false,
        })
        if ok and uid then
            markerUid = uid
            return "tomtom"
        end
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok = pcall(function()
            C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(target.uiMapId, target.x / 100, target.y / 100))
            if withArrow and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                C_SuperTrack.SetSuperTrackedUserWaypoint(true)
            end
        end)
        if ok then
            return "pin"
        end
    end
    return nil
end

local function PointArrow(target)
    if not target then
        Print(L["No map position for this step."])
        return
    end
    local where = target.where or ""
    local kind = AddMarker(target, true)
    if kind == "tomtom" then
        Print(L["Arrow to: %s"]:format(where))
    elseif kind == "pin" then
        Print(L["Map pin on: %s"]:format(where))
    else
        Print(L["Go to: %s"]:format(where))
    end
end

-- Ouvre la carte du monde sur la zone de l'étape, avec un repère au lieu.
local function OpenMapAt(target)
    if not target then
        Print(L["No map position for this step."])
        return
    end
    -- La carte du monde ne s'ouvre pas par un add-on pendant un combat.
    if InCombatLockdown and InCombatLockdown() then
        Print(L["The map can't be opened during combat."])
        return
    end
    AddMarker(target, false)
    local map = _G.WorldMapFrame
    local opened = false
    if type(_G.OpenWorldMap) == "function" then
        opened = pcall(_G.OpenWorldMap, target.uiMapId)
    end
    if not opened and type(map) == "table" then
        opened = pcall(function()
            if not map:IsShown() then
                if ShowUIPanel then
                    ShowUIPanel(map)
                else
                    map:Show()
                end
            end
            map:SetMapID(target.uiMapId)
        end)
    end
    if opened and type(map) == "table" and map.IsShown and map:IsShown() then
        -- La carte au-dessus de la fenêtre de Gear Autopilot.
        if UI and UI:IsShown() and type(map.Raise) == "function" then
            pcall(map.Raise, map)
        end
        Print(L["Map: %s"]:format(target.where or ""))
    else
        Print(L["Go to: %s"]:format(target.where or ""))
    end
end

local PATH_MARKS = {
    done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t ",
    current = "|TInterface\\Buttons\\UI-SpellbookIcon-NextPage-Up:16:16:0:0|t ",
}

local function PathLinesText(lines)
    local out = {}
    for i, line in ipairs(lines) do
        local text = i .. ". " .. line.text
        if line.status == "done" then
            text = PATH_MARKS.done .. "|cff1a5e1a" .. text .. "|r"
        elseif line.status == "current" then
            text = PATH_MARKS.current .. text
        else
            text = "|cff6b5a45" .. text .. "|r"
        end
        out[#out + 1] = text
    end
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
-- Fenêtre (même habillage que le journal GearQuest)
---------------------------------------------------------------------------

local function CreateFontWithFallback(parent, fonts)
    for _, font in ipairs(fonts) do
        local ok, fs = pcall(parent.CreateFontString, parent, nil, "ARTWORK", font)
        if ok and fs then
            return fs
        end
    end
    return parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
end

local function ApplyMetalEdge(frame, edgeSize)
    if not frame.SetBackdrop and Mixin and BackdropTemplateMixin then
        Mixin(frame, BackdropTemplateMixin)
        if frame.OnBackdropLoaded then
            pcall(frame.OnBackdropLoaded, frame)
        end
    end
    if frame.SetBackdrop then
        frame:SetBackdrop({
            edgeFile = METAL_EDGE,
            tile = true,
            tileSize = 16,
            edgeSize = edgeSize,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        frame:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1)
    end
end

local function Region(value)
    return type(value) == "table" and value or nil
end

local function HideRegion(region)
    region = Region(region)
    if region and region.Hide then
        region:Hide()
    end
end

local function SetupChrome(frame)
    local name = frame:GetName()
    for _, key in ipairs({ "Bg", "TitleBg", "TopTileStreaks", "Inset" }) do
        HideRegion(frame[key])
        HideRegion(_G[name .. key])
    end
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(PANEL_BG[1], PANEL_BG[2], PANEL_BG[3], PANEL_BG[4])

    local nineSlice = Region(frame.NineSlice)
    if nineSlice then
        nineSlice:Show()
        nineSlice:SetFrameLevel(frame:GetFrameLevel() + 2)
        if Region(nineSlice.Center) then
            nineSlice.Center:SetAlpha(0)
        end
    end

    -- Titre doré, comme GearQuest.
    local titleContainer = Region(frame.TitleContainer)
    local title = (titleContainer and Region(titleContainer.TitleText)) or Region(frame.TitleText) or Region(_G[name .. "TitleText"])
    if not title then
        title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", 0, -8)
    end
    title:SetText("Gear Autopilot")
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

    -- Portrait : le logo Gear Autopilot.
    local portraitContainer = Region(frame.PortraitContainer)
    local portrait = Region(frame.portrait)
        or (portraitContainer and Region(portraitContainer.portrait))
        or Region(_G[name .. "Portrait"])
    if portrait then
        -- Logo de l'add-on (PNG, déjà dans le bon sens). On retire le masque
        -- rond le temps de régler les coordonnées, puis on le remet.
        local masks = {}
        if portrait.GetNumMaskTextures and portrait.GetMaskTexture then
            for i = 1, portrait:GetNumMaskTextures() do
                masks[#masks + 1] = portrait:GetMaskTexture(i)
            end
            for _, mask in ipairs(masks) do
                pcall(portrait.RemoveMaskTexture, portrait, mask)
            end
        end
        portrait:SetTexture(LOGO_TEXTURE)
        pcall(portrait.SetTexCoord, portrait, 0, 1, 0, 1)
        for _, mask in ipairs(masks) do
            pcall(portrait.AddMaskTexture, portrait, mask)
        end
        portrait:Show()
    end

    local close = Region(frame.CloseButton) or Region(_G[name .. "CloseButton"])
    if close then
        close:SetFrameLevel(frame:GetFrameLevel() + 10)
    end
end

local function CreateRewardButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(REWARD_ICON_SIZE + 150, REWARD_ICON_SIZE)

    local iconFrame = CreateFrame("Frame", nil, button)
    iconFrame:SetSize(REWARD_ICON_SIZE, REWARD_ICON_SIZE)
    iconFrame:SetPoint("LEFT")
    iconFrame:EnableMouse(false)

    button.icon = iconFrame:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(iconFrame)

    button.iconBorder = iconFrame:CreateTexture(nil, "OVERLAY")
    button.iconBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
    button.iconBorder:SetAllPoints(iconFrame)

    button.nameBg = button:CreateTexture(nil, "BACKGROUND")
    button.nameBg:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 0, 0)
    button.nameBg:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    button.nameBg:SetColorTexture(0, 0, 0, 0.68)

    button.name = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    button.name:SetPoint("LEFT", button.nameBg, "LEFT", 8, 0)
    button.name:SetPoint("RIGHT", button.nameBg, "RIGHT", -10, 0)
    button.name:SetJustifyH("LEFT")
    button.name:SetTextColor(1, 1, 1)

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.gearAutopilotReward = true
    button:SetScript("OnEnter", function(self)
        if not self.result then
            return
        end
        local shown = GQCall("Data", "ShowEntryItemTooltip", GameTooltip, self, self.result.entry, "ANCHOR_RIGHT")
        if not GameTooltip:IsShown() or shown == false then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(self.result.targetLink)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function(self)
        if self.result and HandleModifiedItemClick then
            local link = Suffix.EntryLink(self.result.entry, self.result.targetLink)
            if link then
                HandleModifiedItemClick(link)
            end
        end
    end)
    return button
end

local function CreateHeader(parent, text)
    local fs = CreateFontWithFallback(parent, HEADER_FONTS)
    fs:SetText(text)
    fs:SetTextColor(0, 0, 0)
    fs:SetJustifyH("LEFT")
    return fs
end

local function CreateBody(parent)
    local fs = CreateFontWithFallback(parent, BODY_FONTS)
    fs:SetTextColor(0, 0, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    return fs
end

local function NavButton(parent, kind)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(26, 26)
    b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-Up")
    b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-Down")
    b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    return b
end

-- Position de la fenêtre, gardée dans GearAutopilotDB.
local function ApplyPosition(frame)
    frame:ClearAllPoints()
    local pos = DB().pos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 220, 0)
    end
end

local function SavePosition(frame)
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    if point then
        DB().pos = { point, relativePoint, x, y }
    end
end

local Render, Refresh, SetGlow

-- Fenêtre Métiers, collée à droite de la fenêtre principale : automatique
-- (métiers appris par ce personnage) ou choix à la main.

function Prof.RefreshPanel()
    local panel = Prof.panel
    if not (panel and panel:IsShown()) then
        return
    end
    local chosen = Prof.Chosen()
    local shown = chosen or Prof.Learned()
    panel.auto:SetChecked(chosen == nil)
    for _, box in ipairs(panel.boxes) do
        box:SetChecked(shown[box.profession] == true)
        if chosen then
            box:Enable()
            box.label:SetTextColor(1, 1, 1)
        else
            box:Disable()
            box.label:SetTextColor(0.5, 0.5, 0.5)
        end
    end
end

function Prof.BuildPanel(parent)
    if Prof.panel then
        return Prof.panel
    end
    local panel = CreateFrame("Frame", "GearAutopilotProfessions", parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetSize(240, 1)
    panel:SetPoint("TOPLEFT", parent, "TOPRIGHT", 2, 0)
    panel:SetFrameStrata("HIGH")
    panel:EnableMouse(true)
    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(PANEL_BG[1], PANEL_BG[2], PANEL_BG[3], PANEL_BG[4])
    ApplyMetalEdge(panel, 16)

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText(L["Professions"])
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

    local textWidth = 240 - 28
    local intro = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetWidth(textWidth)
    intro:SetJustifyH("LEFT")
    intro:SetText(L["Crafted items that bind when picked up, and items that need a profession to be worn, are only suggested for these professions."])

    local function MakeBox(anchor, x, y, text)
        local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        box:SetSize(24, 24)
        box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
        -- Notre propre texte : le nom du texte du modèle change selon les versions.
        for _, key in ipairs({ "text", "Text" }) do
            if Region(box[key]) then
                box[key]:SetText("")
            end
        end
        box.label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        box.label:SetPoint("LEFT", box, "RIGHT", 2, 0)
        box.label:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
        box.label:SetJustifyH("LEFT")
        box.label:SetText(text)
        return box
    end

    panel.auto = MakeBox(intro, 0, -8, L["This character's professions (automatic)"])
    panel.auto:SetScript("OnClick", function(self)
        if self:GetChecked() then
            Prof.SetChosen(nil)
        else
            -- On part des métiers appris, à modifier ensuite.
            Prof.SetChosen(Prof.Learned())
        end
        Prof.RefreshPanel()
        Refresh()
    end)

    panel.boxes = {}
    local anchor = panel.auto
    for i, prof in ipairs(Prof.CRAFT) do
        local box = MakeBox(anchor, i == 1 and 16 or 0, i == 1 and -6 or 0, L[prof])
        box.profession = prof
        box:SetScript("OnClick", function(self)
            local chosen = Prof.Chosen() or {}
            chosen[self.profession] = self:GetChecked() and true or nil
            Prof.SetChosen(chosen)
            Refresh()
        end)
        panel.boxes[i] = box
        anchor = box
    end

    panel:SetScript("OnShow", Prof.RefreshPanel)
    -- Hauteur : du haut jusqu'à la dernière case, plus la marge.
    local introHeight = math.max(intro:GetStringHeight() or 0, 26)
    panel:SetHeight(12 + 14 + 8 + introHeight + 8 + 24 * (#Prof.CRAFT + 1) + 6 + 14)
    panel:Hide()
    Prof.panel = panel
    return panel
end

function Prof.TogglePanel()
    if not UI then
        return
    end
    local panel = Prof.BuildPanel(UI)
    panel:SetShown(not panel:IsShown())
end

local function BuildUI()
    if UI then
        return UI
    end

    local ok, frame = pcall(CreateFrame, "Frame", "GearAutopilotFrame", UIParent, "PortraitFrameTemplate")
    if not ok or not frame then
        frame = CreateFrame("Frame", "GearAutopilotFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        ApplyMetalEdge(frame, 16)
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -6, 1)
    end
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        -- La position est gardée par l'add-on, pas par le cache du jeu.
        if self.SetUserPlaced then
            pcall(self.SetUserPlaced, self, false)
        end
        SavePosition(self)
    end)
    ApplyPosition(frame)
    frame:SetFrameStrata("HIGH")
    frame:Hide()
    tinsert(UISpecialFrames, frame:GetName())
    SetupChrome(frame)

    -- Métiers : dans la barre de titre, à gauche du bouton de fermeture.
    frame.profBtn = CreateFrame("Button", "GearAutopilotProfessionsButton", frame, "UIPanelButtonTemplate")
    frame.profBtn:SetSize(80, 18)
    frame.profBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -26, -2)
    frame.profBtn:SetFrameLevel(frame:GetFrameLevel() + 10)
    frame.profBtn:SetText(L["Professions"])
    frame.profBtn:SetScript("OnClick", Prof.TogglePanel)
    frame.profBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Professions"])
        GameTooltip:AddLine(L["Choose your professions: crafted items that bind when picked up, and items that need a profession to be worn, are only suggested for them."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.profBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Options : dans la barre de titre, à gauche (le titre est au milieu).
    frame.optionsBtn = CreateFrame("Button", "GearAutopilotOptionsButton", frame, "UIPanelButtonTemplate")
    frame.optionsBtn:SetSize(70, 18)
    frame.optionsBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", 60, -2)
    frame.optionsBtn:SetFrameLevel(frame:GetFrameLevel() + 10)
    frame.optionsBtn:SetText(L["Options"])
    frame.optionsBtn:SetScript("OnClick", function()
        if ns.OpenOptions then
            ns.OpenOptions()
        end
    end)
    frame.optionsBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Options"])
        GameTooltip:AddLine(L["All settings of Gear Autopilot. Also in Esc > Options > AddOns."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.optionsBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Donner son avis : une bulle à droite du bouton Options (la barre de
    -- titre n'a pas la place pour un texte).
    frame.feedbackBtn = CreateFrame("Button", "GearAutopilotFeedbackButton", frame, "UIPanelButtonTemplate")
    frame.feedbackBtn:SetSize(28, 18)
    frame.feedbackBtn:SetPoint("LEFT", frame.optionsBtn, "RIGHT", 4, 0)
    frame.feedbackBtn:SetFrameLevel(frame:GetFrameLevel() + 10)
    frame.feedbackBtn:SetText("")
    local bubble = frame.feedbackBtn:CreateTexture(nil, "OVERLAY")
    bubble:SetSize(14, 14)
    bubble:SetPoint("CENTER", 0, 0)
    bubble:SetTexture("Interface\\GossipFrame\\GossipGossipIcon")
    frame.feedbackBtn:SetScript("OnClick", function()
        if ns.OpenFeedback then
            ns.OpenFeedback()
        end
    end)
    frame.feedbackBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Feedback"])
        GameTooltip:AddLine(L["A bug, a wrong suggestion, an idea? Tell the author in two clicks."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.feedbackBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Navigation entre les objectifs (1 = le meilleur).
    frame.prev = NavButton(frame, "Prev")
    frame.prev:SetPoint("TOPLEFT", frame, "TOPLEFT", 66, -28)
    frame.next = NavButton(frame, "Next")
    frame.next:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -28)
    frame.navText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.navText:SetPoint("LEFT", frame.prev, "RIGHT", 6, 0)
    frame.navText:SetPoint("RIGHT", frame.next, "LEFT", -6, 0)
    frame.navText:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    frame.prev:SetScript("OnClick", function()
        state.index = math.max(1, state.index - 1)
        Render()
    end)
    frame.next:SetScript("OnClick", function()
        state.index = math.min(#(state.results or {}), state.index + 1)
        Render()
    end)

    -- Parchemin.
    local detailBg = CreateFrame("Frame", nil, frame)
    detailBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -62)
    detailBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 42)
    local parchment = detailBg:CreateTexture(nil, "BACKGROUND", nil, 0)
    parchment:SetTexture(PARCHMENT_TEXTURE)
    parchment:SetAllPoints()
    ApplyMetalEdge(detailBg, 12)
    frame.detailBg = detailBg

    local scroll = CreateFrame("ScrollFrame", "GearAutopilotScroll", detailBg, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", detailBg, "TOPLEFT", 4, -6)
    scroll:SetPoint("BOTTOMRIGHT", detailBg, "BOTTOMRIGHT", -28, 6)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetWidth(FRAME_WIDTH - 28 - 4 - 28 - 4)
    child:SetHeight(1)
    scroll:SetScrollChild(child)
    frame.scroll, frame.child = scroll, child
    local textWidth = child:GetWidth() - 16

    frame.title = CreateFontWithFallback(child, TITLE_FONTS)
    frame.title:SetPoint("TOPLEFT", child, "TOPLEFT", 8, -8)
    frame.title:SetWidth(textWidth)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetTextColor(0, 0, 0)

    -- Encadré noir comme le rang de GearQuest : emplacement + points gagnés.
    frame.rankBox = CreateFrame("Frame", nil, child)
    frame.rankBox:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -8)
    frame.rankBox:SetHeight(22)
    local rankBg = frame.rankBox:CreateTexture(nil, "BACKGROUND")
    rankBg:SetAllPoints()
    rankBg:SetColorTexture(0, 0, 0, 1)
    frame.rankBox.text = frame.rankBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.rankBox.text:SetPoint("LEFT", 8, 0)
    frame.rankBox:EnableMouse(true)
    frame.rankBox:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Points gained"])
        GameTooltip:AddLine(L["Item stats × your spec's weights in GearQuest, minus the points of the item you wear."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.rankBox:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Suite de quêtes : ce qu'il faut faire maintenant, puis toutes les étapes.
    frame.nowHeader = CreateHeader(child, L["DO THIS NOW"])
    frame.nowHeader:SetPoint("TOPLEFT", frame.rankBox, "BOTTOMLEFT", 0, -14)
    frame.nowBody = CreateBody(child)
    frame.nowBody:SetPoint("TOPLEFT", frame.nowHeader, "BOTTOMLEFT", 0, -6)
    frame.nowBody:SetWidth(textWidth)

    frame.arrowBtn = CreateFrame("Button", "GearAutopilotArrowButton", child, "UIPanelButtonTemplate")
    frame.arrowBtn:SetSize(76, 20)
    frame.arrowBtn:SetPoint("LEFT", frame.nowHeader, "LEFT", textWidth - 76, 0)
    frame.arrowBtn:SetText(L["Arrow"])
    frame.arrowBtn:SetScript("OnClick", function(self)
        PointArrow(self.target)
    end)
    frame.arrowBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Arrow"])
        GameTooltip:AddLine(L["Points an arrow at the place of this step (TomTom if installed, otherwise a pin on the map)."], 1, 1, 1, true)
        if self.target and self.target.where then
            GameTooltip:AddLine(self.target.where, 1, 0.82, 0, true)
        end
        GameTooltip:Show()
    end)
    frame.arrowBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame.mapBtn = CreateFrame("Button", "GearAutopilotMapButton", child, "UIPanelButtonTemplate")
    frame.mapBtn:SetSize(76, 20)
    frame.mapBtn:SetPoint("RIGHT", frame.arrowBtn, "LEFT", -4, 0)
    frame.mapBtn:SetText(L["Map"])
    frame.mapBtn:SetScript("OnClick", function(self)
        OpenMapAt(self.target)
    end)
    frame.mapBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Map"])
        GameTooltip:AddLine(L["Opens the world map on the place of this step, with a pin on it."], 1, 1, 1, true)
        if self.target and self.target.where then
            GameTooltip:AddLine(self.target.where, 1, 0.82, 0, true)
        end
        GameTooltip:Show()
    end)
    frame.mapBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame.pathHeader = CreateHeader(child, L["HOW TO GET IT"])
    frame.pathHeader:SetPoint("TOPLEFT", frame.nowBody, "BOTTOMLEFT", 0, -14)
    frame.pathBody = CreateBody(child)
    frame.pathBody:SetPoint("TOPLEFT", frame.pathHeader, "BOTTOMLEFT", 0, -6)
    frame.pathBody:SetWidth(textWidth)
    frame.pathBody:SetSpacing(3)

    frame.gainHeader = CreateHeader(child, L["GAIN"])
    frame.gainHeader:SetPoint("TOPLEFT", frame.rankBox, "BOTTOMLEFT", 0, -14)
    frame.gainBody = CreateBody(child)
    frame.gainBody:SetPoint("TOPLEFT", frame.gainHeader, "BOTTOMLEFT", 0, -6)
    frame.gainBody:SetWidth(textWidth)
    -- Une ligne par stat : la stat à gauche, ses points à droite.
    frame.gainRows = CreateFrame("Frame", nil, child)
    frame.gainRows:SetPoint("TOPLEFT", frame.gainBody, "BOTTOMLEFT", 0, -2)
    frame.gainRows:SetSize(textWidth, 1)
    frame.gainRows.rows = {}

    -- Pourquoi pas le #1 de GearQuest (seulement quand l'objectif n'est pas le #1).
    frame.whyHeader = CreateHeader(child, L["WHY NOT GEARQUEST'S #1?"])
    frame.whyHeader:SetPoint("TOPLEFT", frame.gainRows, "BOTTOMLEFT", 0, -14)
    frame.whyBody = CreateBody(child)
    frame.whyBody:SetPoint("TOPLEFT", frame.whyHeader, "BOTTOMLEFT", 0, -6)
    frame.whyBody:SetWidth(textWidth)

    frame.descHeader = CreateHeader(child, L["DESCRIPTION"])
    frame.descHeader:SetPoint("TOPLEFT", frame.gainRows, "BOTTOMLEFT", 0, -14)
    frame.descBody = CreateBody(child)
    frame.descBody:SetPoint("TOPLEFT", frame.descHeader, "BOTTOMLEFT", 0, -6)
    frame.descBody:SetWidth(textWidth)

    -- Donjon (Dungeon Journal) : le lieu sur la carte et la page du journal.
    frame.dungeonHeader = CreateHeader(child, L["DUNGEON"])
    frame.dungeonHeader:SetPoint("TOPLEFT", frame.descBody, "BOTTOMLEFT", 0, -14)
    frame.dungeonBody = CreateBody(child)
    frame.dungeonBody:SetPoint("TOPLEFT", frame.dungeonHeader, "BOTTOMLEFT", 0, -6)
    frame.dungeonBody:SetWidth(textWidth)

    frame.journalBtn = CreateFrame("Button", "GearAutopilotJournalButton", child, "UIPanelButtonTemplate")
    frame.journalBtn:SetSize(76, 20)
    frame.journalBtn:SetPoint("LEFT", frame.dungeonHeader, "LEFT", textWidth - 76, 0)
    frame.journalBtn:SetText(L["Journal"])
    frame.journalBtn:SetScript("OnClick", function(self)
        ns.Journal.Open(self.info)
    end)
    frame.journalBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Journal"])
        if self.info and self.info.boss then
            GameTooltip:AddLine(L["Opens Dungeon Journal on the boss that drops this item."], 1, 1, 1, true)
        else
            GameTooltip:AddLine(L["Opens Dungeon Journal on this dungeon."], 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    frame.journalBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame.placeBtn = CreateFrame("Button", "GearAutopilotPlaceButton", child, "UIPanelButtonTemplate")
    frame.placeBtn:SetSize(76, 20)
    frame.placeBtn:SetPoint("RIGHT", frame.journalBtn, "LEFT", -4, 0)
    frame.placeBtn:SetText(L["Location"])
    frame.placeBtn:SetScript("OnClick", function(self)
        if self.info then
            ns.Journal.ShowLocation(self.info.key)
        end
    end)
    frame.placeBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Location"])
        GameTooltip:AddLine(L["Shows the dungeon entrance on the world map, like “Show Location” in Dungeon Journal."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.placeBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Route des quêtes du donjon : seulement s'il reste une quête à prendre.
    frame.routeBtn = CreateFrame("Button", "GearAutopilotRouteButton", child, "UIPanelButtonTemplate")
    frame.routeBtn:SetSize(210, 22)
    frame.routeBtn:SetPoint("TOPLEFT", frame.dungeonBody, "BOTTOMLEFT", 0, -8)
    frame.routeBtn:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        if self.key then
            ns.Journal.ToggleRoute(self.key)
        end
    end)
    frame.routeBtn:SetScript("OnEnter", function(self)
        local route = self.route
        if not route then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if route.on then
            GameTooltip:SetText(L["Stop the quest route"])
            GameTooltip:AddLine(L["Dungeon Journal's arrow stops guiding you."], 1, 1, 1, true)
        else
            GameTooltip:SetText(L["Start the quest route"])
            GameTooltip:AddLine(L["Dungeon Journal's arrow guides you to pick up the quests of this dungeon before you go in. It replaces the route in progress, if any."], 1, 1, 1, true)
        end
        if #route.quests > 0 then
            GameTooltip:AddLine(L["Quests to pick up:"], 1, 0.82, 0)
            for _, name in ipairs(route.quests) do
                GameTooltip:AddLine("- " .. name, 1, 1, 1, true)
            end
        end
        GameTooltip:Show()
    end)
    frame.routeBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    ns.Journal.OnRouteChange(function()
        C_Timer.After(0, Render)
    end)

    frame.rewardHeader = CreateHeader(child, L["REWARD"])
    frame.rewardHeader:SetPoint("TOPLEFT", frame.descBody, "BOTTOMLEFT", 0, -14)
    frame.reward = CreateRewardButton(child)
    frame.reward:SetPoint("TOPLEFT", frame.rewardHeader, "BOTTOMLEFT", 0, -8)
    frame.reward:SetWidth(textWidth)

    frame.note = CreateBody(child)
    frame.note:SetPoint("TOPLEFT", frame.reward, "BOTTOMLEFT", 0, -10)
    frame.note:SetWidth(textWidth)
    frame.note:SetTextColor(0.25, 0.18, 0.1)

    frame.empty = CreateBody(child)
    frame.empty:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -10)
    frame.empty:SetWidth(textWidth)

    -- Boutons du bas.
    frame.trackBtn = CreateFrame("Button", "GearAutopilotTrackButton", frame, "UIPanelButtonTemplate")
    frame.trackBtn:SetSize(100, 22)
    frame.trackBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 12)
    frame.trackBtn:SetText(L["Track"])
    frame.trackBtn:SetScript("OnClick", function()
        local result = state.results and state.results[state.index]
        if result and result.entry.id then
            GQCall("Log", "TrackHunt", result.entry.id)
            Render()
        end
    end)

    -- Retirer : même fonction que le bouton "Remove" de GearQuest. L'objet
    -- est ajouté à la liste des objets retirés de GearQuest, et on passe au
    -- suivant de sa liste. Pour le remettre : bouton "Restore" dans GearQuest.
    frame.removeBtn = CreateFrame("Button", "GearAutopilotRemoveButton", frame, "UIPanelButtonTemplate")
    frame.removeBtn:SetSize(96, 22)
    frame.removeBtn:SetPoint("LEFT", frame.trackBtn, "RIGHT", 4, 0)
    frame.removeBtn:SetText(L["Remove"])
    frame.removeBtn:SetScript("OnClick", function()
        local result = state.results and state.results[state.index]
        if not (result and HasGQ("Log", "RemoveHunt")) then
            return
        end
        local index = state.index
        GQCall("Log", "RemoveHunt", result.entry)
        Refresh()
        -- Reste à la même position dans la liste des objectifs.
        state.index = math.max(1, math.min(index, #(state.results or {})))
        Render()
    end)
    frame.removeBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Remove"])
        GameTooltip:AddLine(L["The objective is removed, like “Remove” in GearQuest. You can bring it back with “Restore” in GearQuest."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.removeBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame.openBtn = CreateFrame("Button", "GearAutopilotOpenButton", frame, "UIPanelButtonTemplate")
    frame.openBtn:SetSize(170, 22)
    frame.openBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 12)
    frame.openBtn:SetText(L["Open in GearQuest"])
    frame.openBtn:SetScript("OnClick", function()
        OpenInGearQuest(state.results and state.results[state.index])
    end)

    frame:SetScript("OnShow", function()
        state.index = 1
        state.infoRefreshes = 0
        SetGlow(false)
        Refresh()
    end)

    UI = frame
    return frame
end

local function SetDetailShown(frame, shown)
    for _, key in ipairs({ "rankBox", "gainHeader", "gainBody", "gainRows", "descHeader", "descBody", "rewardHeader", "reward", "note" }) do
        frame[key]:SetShown(shown)
    end
    frame.empty:SetShown(not shown)
    if not shown then
        frame.whyHeader:Hide()
        frame.whyBody:Hide()
        for _, key in ipairs({ "nowHeader", "nowBody", "arrowBtn", "mapBtn", "pathHeader", "pathBody", "dungeonHeader", "dungeonBody", "placeBtn", "journalBtn", "routeBtn" }) do
            frame[key]:Hide()
        end
    end
end

-- Les blocs "à faire maintenant" et "comment l'obtenir", entre l'encadré des
-- points et GAIN. path = nil : rien à montrer, GAIN remonte.
local function SetPath(frame, path)
    local shown = path ~= nil
    for _, key in ipairs({ "nowHeader", "nowBody", "pathHeader", "pathBody" }) do
        frame[key]:SetShown(shown)
    end
    frame.gainHeader:ClearAllPoints()
    -- Flèche et carte : seulement quand l'étape a un lieu sur une carte.
    local target = shown and path.target or nil
    for _, button in ipairs({ frame.arrowBtn, frame.mapBtn }) do
        button.target = target
        button:SetShown(target ~= nil)
    end
    if not shown then
        frame.gainHeader:SetPoint("TOPLEFT", frame.rankBox, "BOTTOMLEFT", 0, -14)
        return
    end
    frame.nowBody:SetText(table.concat(path.now, "\n"))
    frame.pathBody:SetText(PathLinesText(path.lines))
    frame.gainHeader:SetPoint("TOPLEFT", frame.pathBody, "BOTTOMLEFT", 0, -14)
end

-- Les lignes de stats de GAIN : texte à gauche, points alignés à droite.
local GAIN_POINTS_WIDTH = 74

local function SetGainRows(frame, lines)
    local box = frame.gainRows
    local width = box:GetWidth()
    local y = 0
    for i, line in ipairs(lines) do
        local row = box.rows[i]
        if not row then
            row = { left = CreateBody(box), right = CreateBody(box) }
            row.right:SetJustifyH("RIGHT")
            row.right:SetWordWrap(false)
            box.rows[i] = row
        end
        row.left:SetWidth(width - GAIN_POINTS_WIDTH - 6)
        row.right:SetWidth(GAIN_POINTS_WIDTH)
        row.left:ClearAllPoints()
        row.left:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -y)
        row.right:ClearAllPoints()
        row.right:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -y)
        row.left:SetText(line.left)
        row.right:SetText(line.right or "")
        row.left:Show()
        row.right:Show()
        y = y + math.max(row.left:GetStringHeight() or 0, row.right:GetStringHeight() or 0, 12) + 2
    end
    for i = #lines + 1, #box.rows do
        box.rows[i].left:Hide()
        box.rows[i].right:Hide()
    end
    box:SetHeight(math.max(1, y))
end

-- La section "pourquoi pas le #1" s'affiche entre GAIN et DESCRIPTION.
local function SetWhyLines(frame, lines)
    local shown = #lines > 0
    frame.whyHeader:SetShown(shown)
    frame.whyBody:SetShown(shown)
    frame.whyBody:SetText(shown and table.concat(lines, "\n") or "")
    frame.descHeader:ClearAllPoints()
    frame.descHeader:SetPoint("TOPLEFT", shown and frame.whyBody or frame.gainRows, "BOTTOMLEFT", 0, -14)
end

local function FitChildHeightNow(frame, lastRegion)
    local top = frame.child:GetTop()
    local bottom = lastRegion:GetBottom()
    if top and bottom then
        frame.child:SetHeight(math.max(1, top - bottom + 12))
    else
        frame.child:SetHeight(600)
    end
end

local function FitChildHeight(frame, lastRegion)
    FitChildHeightNow(frame, lastRegion)
    -- La mise en page des textes n'est pas toujours finie dans la même image.
    C_Timer.After(0, function()
        FitChildHeightNow(frame, lastRegion)
    end)
end

Render = function()
    local frame = UI
    if not frame or not frame:IsShown() then
        return
    end
    local results = state.results or {}
    local count = #results

    if state.message or count == 0 then
        SetDetailShown(frame, false)
        frame.prev:Disable()
        frame.next:Disable()
        frame.trackBtn:Disable()
        frame.removeBtn:Disable()
        frame.openBtn:Disable()
        if state.message then
            frame.navText:SetText("")
            frame.title:SetText(L["GEARQUEST NOT FOUND"])
            frame.empty:SetText(state.message)
        elseif state.pending then
            frame.navText:SetText(L["Loading…"])
            frame.title:SetText(L["LOADING"])
            frame.empty:SetText(L["GearQuest's recommended items are loading. The window updates by itself."])
        else
            frame.navText:SetText(L["No objective"])
            frame.title:SetText(L["ALL UP TO DATE"])
            frame.empty:SetText(L["None of GearQuest's top items beats your current gear."])
        end
        FitChildHeight(frame, frame.empty)
        return
    end

    state.index = math.max(1, math.min(state.index, count))
    local result = results[state.index]
    local entry = result.entry

    frame.prev:SetEnabled(state.index > 1)
    frame.next:SetEnabled(state.index < count)
    if state.index == 1 then
        frame.navText:SetText(L["Main objective (1 / %d)"]:format(count))
    else
        frame.navText:SetText(L["Objective %d / %d"]:format(state.index, count))
    end

    SetDetailShown(frame, true)
    frame.title:SetText(ItemName(entry, result.targetLink):upper())

    frame.rankBox.text:SetText(SlotLabel(result.slotName) .. "  ·  |cffffd100+" .. FormatNumber(result.gain) .. " pts|r")
    frame.rankBox:SetWidth((frame.rankBox.text:GetStringWidth() or 120) + 16)

    local path = BuildPath(entry, result.targetLink)
    SetPath(frame, path)

    -- Gain : ce qu'il remplace, puis les stats gagnées et perdues.
    local replaced = {}
    for i = 1, #result.baseLinks do
        local link = result.baseLinks[i]
        if link then
            replaced[#replaced + 1] = Suffix.WornName(link) or "?"
        end
    end
    local gainText = #replaced > 0 and L["Replaces: %s"]:format(table.concat(replaced, " + ")) or L["Empty slot"]
    -- Boss rare : le gain affiché est divisé, on donne aussi le gain réel.
    local odds = ns.RareBossOdds(entry)
    if odds < 1 and result.rawGain then
        local times = math.floor(1 / odds + 0.5)
        gainText = gainText .. "\n" .. L["Rare boss, in the dungeon about 1 time in %d: the gain counts ÷%d (+%s pts once worn)."]
            :format(times, times, FormatNumber(result.rawGain))
    end
    -- Deux-mains contre arme à une main + main gauche : le choix fait.
    if result.handNote then
        gainText = gainText .. "\n" .. result.handNote
    end
    frame.gainBody:SetText(gainText)
    local statRows, unknownLabels = StatDiffRows(result)
    local statsLoading = statRows == nil
    if statsLoading then
        statRows = { { left = L["(stats loading)"] } }
    end
    SetGainRows(frame, statRows)

    SetWhyLines(frame, SkippedLines(result))

    local description = DescriptionText(entry, path ~= nil)
    local dropLine = MainDropLine(entry)
    if dropLine then
        description = description ~= "" and (description .. "\n" .. dropLine) or dropLine
    end
    frame.descBody:SetText(description)

    -- Donjon connu de Dungeon Journal : section DONJON avant la récompense.
    local journal = ns.Journal.ForEntry(entry, path and path.dungeon)
    for _, key in ipairs({ "dungeonHeader", "dungeonBody", "journalBtn" }) do
        frame[key]:SetShown(journal ~= nil)
    end
    frame.placeBtn:SetShown(journal ~= nil and ns.Journal.Entrance(journal.key) ~= nil)
    frame.placeBtn.info, frame.journalBtn.info = journal, journal
    frame.dungeonBody:SetText(journal and table.concat(ns.Journal.Lines(journal), "\n") or "")
    local route = journal and ns.Journal.Route(journal.key)
    frame.routeBtn.key, frame.routeBtn.route = journal and journal.key, route
    frame.routeBtn:SetShown(route ~= nil)
    if route then
        frame.routeBtn:SetText(route.on and L["Stop the quest route"] or L["Start the quest route (%d)"]:format(#route.quests))
    end
    frame.rewardHeader:ClearAllPoints()
    frame.rewardHeader:SetPoint("TOPLEFT", route and frame.routeBtn or journal and frame.dungeonBody or frame.descBody, "BOTTOMLEFT", 0, -14)

    -- Récompense : icône + nom, bordure à la couleur de la qualité.
    local reward = frame.reward
    reward.result = result
    reward.name:SetText(ItemName(entry, result.targetLink))
    local icon = (GetItemIcon and GetItemIcon(entry.itemId))
        or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(entry.itemId))
    reward.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local _, _, quality = GetItemInfo(result.targetLink)
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then
        reward.iconBorder:SetVertexColor(color.r, color.g, color.b)
        reward.iconBorder:Show()
    else
        reward.iconBorder:Hide()
    end

    -- Ce que les points ne comptent pas : effet spécial, stats inconnues,
    -- catalogue de GearQuest absent.
    local notes = {}
    if type(entry.proc) == "string" and entry.proc ~= "" then
        local ok, parts = pcall(ItemParts, result.targetLink, result.slotName, entry.itemId)
        local proc = ok and parts and parts.proc
        local title = L["Special effect not counted in the points:"]
        if proc then
            title = L["Special effect, estimated at %s pts with GearQuest's rules:"]:format(FormatNumber(proc.points))
        end
        notes[#notes + 1] = title .. "\n" .. TL(entry.proc)
    end
    if unknownLabels and #unknownLabels > 0 then
        notes[#notes + 1] = L["Stats not counted in the points (unknown to Gear Autopilot): %s. Click the speech bubble at the top of the window to tell the author."]
            :format(table.concat(unknownLabels, ", "))
    end
    if Catalog.loaded == false then
        notes[#notes + 1] = L["GearQuest's item stats are not loaded: the points come from the game's stats, and some may be missing. Turn on “GearQuest Forever: Item Stats” in the AddOns list of the character screen."]
    end
    frame.note:SetText(table.concat(notes, "\n\n"))

    local tracked = IsTracked(entry)
    frame.trackBtn:SetText(tracked and L["Tracked"] or L["Track"])
    frame.trackBtn:SetEnabled(not tracked and entry.id ~= nil and HasGQ("Log", "TrackHunt"))
    frame.removeBtn:SetEnabled(HasGQ("Log", "RemoveHunt") and HasGQ("Data", "EntryListKey"))
    frame.openBtn:SetEnabled(HasGQ("Log", "SelectHunt") and entry.id ~= nil)

    state.incomplete = GetItemInfo(result.targetLink) == nil or statsLoading
    for i = 1, #result.baseLinks do
        if result.baseLinks[i] and not GetItemInfo(result.baseLinks[i]) then
            state.incomplete = true
        end
    end
    local key = result.slotName .. ":" .. result.targetLink
    if key ~= state.renderedKey then
        state.renderedKey = key
        frame.scroll:SetVerticalScroll(0)
    end
    FitChildHeight(frame, frame.note:GetText() ~= "" and frame.note or frame.reward)
end

---------------------------------------------------------------------------
-- Icône de la minimap (LibDBIcon si un autre add-on la charge, sinon un
-- bouton maison) et objet LibDataBroker pour les barres d'infos.
---------------------------------------------------------------------------

-- Dans un bloc do ... end : Lua limite le fichier à 200 variables locales.
do
local minimapButton
local usingDBIcon = false
local ldbObject
local glowing = false

local function ResultKey(result)
    return result and (result.slotName .. ":" .. result.targetLink) or nil
end

local function FillLauncherTooltip(tooltip)
    tooltip:AddLine("Gear Autopilot")
    local best = state.results and state.results[1]
    if best then
        tooltip:AddLine(L["Objective: %s (+%s pts)"]:format(ItemName(best.entry, best.targetLink), FormatNumber(best.gain)), 1, 0.82, 0)
        if glowing then
            tooltip:AddLine(L["New objective!"], 0.2, 1, 0.2)
        end
    elseif state.results then
        tooltip:AddLine(L["No upgrade right now."], 0.7, 0.7, 0.7)
    end
    tooltip:AddLine(L["Click: open / close the window"], 1, 1, 1)
    tooltip:AddLine(L["Right-click: main objective in GearQuest"], 1, 1, 1)
    if not usingDBIcon then
        tooltip:AddLine(L["Drag: move the icon"], 1, 1, 1)
    end
end

local function Toggle()
    local frame = BuildUI()
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

local function OnLauncherClick(button)
    if button == "RightButton" then
        local best = state.results and state.results[1]
        if best then
            SetGlow(false)
            OpenInGearQuest(best)
            return
        end
    end
    Toggle()
end

local function UpdateLauncherText()
    if not ldbObject then
        return
    end
    local best = state.results and state.results[1]
    if best then
        ldbObject.text = "+" .. FormatNumber(best.gain) .. " pts"
    elseif state.results then
        ldbObject.text = L["Up to date"]
    else
        ldbObject.text = "Gear Autopilot"
    end
end

-- Halo qui pulse autour de l'icône quand un nouvel objectif apparaît.
SetGlow = function(on)
    glowing = on and true or false
    local button = minimapButton
    if not button then
        return
    end
    if not button.gearAutopilotGlow then
        if not on then
            return
        end
        local glow = button:CreateTexture(nil, "OVERLAY", nil, 7)
        glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(0.3, 1, 0.3)
        glow:SetSize(58, 58)
        glow:SetPoint("CENTER", button, "CENTER", 0, 0)
        local anim = glow:CreateAnimationGroup()
        anim:SetLooping("BOUNCE")
        local fade = anim:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.25)
        fade:SetDuration(0.8)
        button.gearAutopilotGlow = glow
        button.gearAutopilotGlowAnim = anim
    end
    button.gearAutopilotGlow:SetShown(glowing)
    if glowing then
        button.gearAutopilotGlowAnim:Play()
    else
        button.gearAutopilotGlowAnim:Stop()
    end
end

local function PlaceMinimapButton()
    if not minimapButton or usingDBIcon then
        return
    end
    local angle = math.rad(DB().minimap.angle)
    local radius = (Minimap:GetWidth() / 2) + 5
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function CreateMinimapButton()
    if minimapButton or not Minimap then
        return
    end
    local button = CreateFrame("Button", "GearAutopilotMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(LOGO_TEXTURE)
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 6, -5)
    -- Logo en rond, comme les autres icônes de la minimap.
    if button.CreateMaskTexture and icon.AddMaskTexture then
        local mask = button:CreateMaskTexture()
        local ok = mask and pcall(mask.SetTexture, mask, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        if ok then
            mask:SetAllPoints(icon)
            icon:AddMaskTexture(mask)
        end
    end
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", function(_, mouseButton)
        OnLauncherClick(mouseButton)
    end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            DB().minimap.angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
            PlaceMinimapButton()
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:UnlockHighlight()
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        FillLauncherTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    minimapButton = button
    PlaceMinimapButton()
    button:SetShown(not DB().minimap.hide)
end

local function GetLib(name)
    local libStub = _G.LibStub
    if not libStub then
        return nil
    end
    local ok, lib = pcall(libStub, name, true)
    return ok and lib or nil
end

local function SetupLauncher()
    local ldb = GetLib("LibDataBroker-1.1")
    if ldb and not ldbObject then
        local ok, object = pcall(ldb.NewDataObject, ldb, "GearAutopilot", {
            type = "data source",
            label = "Gear Autopilot",
            text = "Gear Autopilot",
            icon = LOGO_TEXTURE,
            OnClick = function(_, mouseButton)
                OnLauncherClick(mouseButton)
            end,
            OnTooltipShow = function(tooltip)
                FillLauncherTooltip(tooltip)
            end,
        })
        ldbObject = ok and object or nil
    end

    local dbIcon = ldbObject and GetLib("LibDBIcon-1.0")
    if dbIcon and pcall(dbIcon.Register, dbIcon, "GearAutopilot", ldbObject, DB().minimap) then
        usingDBIcon = true
        if dbIcon.GetMinimapButton then
            minimapButton = dbIcon:GetMinimapButton("GearAutopilot")
        end
    else
        CreateMinimapButton()
    end
    UpdateLauncherText()
end

local function ToggleMinimapButton()
    local db = DB().minimap
    db.hide = not db.hide
    local dbIcon = usingDBIcon and GetLib("LibDBIcon-1.0")
    if dbIcon then
        if db.hide then
            dbIcon:Hide("GearAutopilot")
        else
            dbIcon:Show("GearAutopilot")
        end
    elseif minimapButton then
        minimapButton:SetShown(not db.hide)
    end
    Print(db.hide and L["Minimap icon hidden (to bring it back: Esc > Options > AddOns > Gear Autopilot)."] or L["Minimap icon shown."])
end

ns.ResultKey = ResultKey
ns.Toggle = Toggle
ns.UpdateLauncherText = UpdateLauncherText
ns.SetupLauncher = SetupLauncher
ns.ToggleMinimapButton = ToggleMinimapButton
end

---------------------------------------------------------------------------
-- Rafraîchissement (aussi fenêtre fermée, pour l'icône et les alertes)
---------------------------------------------------------------------------

local function Announce(best)
    SetGlow(true)
    if DB().notify then
        Print(L["New main objective: %s (+%s pts, %s)."]:format(
            ItemChatLink(best.entry, best.targetLink), FormatNumber(best.gain), SlotLabel(best.slotName)))
    end
end

-- Compare le nouvel objectif principal au précédent. Le premier calcul après
-- la connexion sert de point de départ, sans alerte.
local function CheckNewObjective()
    if state.pending or state.message then
        return
    end
    local best = state.results and state.results[1]
    local key = ns.ResultKey(best)
    if not state.baselined then
        state.baselined = true
        state.bestKey = key
        return
    end
    if key and key ~= state.bestKey then
        state.bestKey = key
        -- Pas d'alerte si la fenêtre est ouverte : le joueur la voit déjà.
        if not (UI and UI:IsShown()) then
            Announce(best)
        end
    elseif not key then
        state.bestKey = nil
        SetGlow(false)
    end
end

Refresh = function(attempt, chain)
    if not attempt then
        -- Nouveau calcul : les essais en attente d'un calcul précédent s'arrêtent.
        attempt = 1
        state.chain = (state.chain or 0) + 1
        chain = state.chain
    end
    local gq, err = GetGQ()
    if not gq then
        state.results, state.pending, state.message = {}, false, err
        Render()
        ns.UpdateLauncherText()
        return
    end
    state.message = nil
    if attempt == 1 then
        scoreCache = {}
        weightsCache = nil
    end

    local previous = state.results and state.results[state.index]
    local results, pending = Evaluate()
    state.results, state.pending = results, pending

    -- Garde l'objet affiché s'il est toujours dans la liste.
    state.index = 1
    if previous then
        for i, result in ipairs(results) do
            if result.targetLink == previous.targetLink and result.slotName == previous.slotName then
                state.index = i
                break
            end
        end
    end
    Render()
    ns.UpdateLauncherText()
    CheckNewObjective()

    if pending and attempt < MAX_RETRIES then
        C_Timer.After(1.5, function()
            if chain == state.chain then
                Refresh(attempt + 1, chain)
            end
        end)
    end
end

local function ScheduleRefresh(delay)
    if refreshScheduled then
        return
    end
    refreshScheduled = true
    C_Timer.After(delay or 1, function()
        refreshScheduled = false
        Refresh()
    end)
end

---------------------------------------------------------------------------
-- Gain dans les info-bulles des objets
---------------------------------------------------------------------------

-- Dans un bloc do ... end : Lua limite le fichier à 200 variables locales.
do
local EQUIP_LOC_SLOT = {
    INVTYPE_HEAD = "Head",
    INVTYPE_NECK = "Neck",
    INVTYPE_SHOULDER = "Shoulder",
    INVTYPE_CLOAK = "Back",
    INVTYPE_CHEST = "Chest",
    INVTYPE_ROBE = "Chest",
    INVTYPE_WRIST = "Wrist",
    INVTYPE_HAND = "Hands",
    INVTYPE_WAIST = "Waist",
    INVTYPE_LEGS = "Legs",
    INVTYPE_FEET = "Feet",
    INVTYPE_FINGER = "Finger",
    INVTYPE_TRINKET = "Trinket",
    INVTYPE_WEAPON = "MainHand",
    INVTYPE_WEAPONMAINHAND = "MainHand",
    INVTYPE_2HWEAPON = "MainHand",
    INVTYPE_SHIELD = "SecondaryHand",
    INVTYPE_WEAPONOFFHAND = "SecondaryHand",
    INVTYPE_HOLDABLE = "SecondaryHand",
    INVTYPE_RANGED = "Ranged",
    INVTYPE_RANGEDRIGHT = "Ranged",
    INVTYPE_THROWN = "Ranged",
    INVTYPE_RELIC = "Ranged",
}

-- Emplacement du personnage -> nom d'emplacement de GearQuest. Sans la chemise
-- (4) ni le tabard (19), qui n'ont pas de points.
local INV_SLOT = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist",
    [7] = "Legs", [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Finger",
    [12] = "Finger", [13] = "Trinket", [14] = "Trinket", [15] = "Back",
    [16] = "MainHand", [17] = "SecondaryHand", [18] = "Ranged",
}

-- L'emplacement où l'objet survolé est porté, ou nil. guid : l'exemplaire
-- survolé, quand le jeu le donne. Il distingue l'anneau porté du même anneau
-- dans un sac. Sinon (lien dans le chat...), le lien de l'objet.
local function WornSlot(link, guid)
    if guid and not (issecretvalue and issecretvalue(guid))
        and C_Item and C_Item.GetItemGUID and ItemLocation and ItemLocation.CreateFromEquipmentSlot then
        local known = false
        for inv in pairs(INV_SLOT) do
            if GetInventoryItemLink("player", inv) then
                local ok, worn = pcall(function()
                    return C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(inv))
                end)
                if ok and worn and not (issecretvalue and issecretvalue(worn)) then
                    known = true
                    if worn == guid then
                        return inv
                    end
                end
            end
        end
        if known then
            return nil
        end
    end
    local wanted = link:match("item:[%-%d:]+")
    for inv in pairs(INV_SLOT) do
        local worn = GetInventoryItemLink("player", inv)
        if worn and (worn == link or worn:match("item:[%-%d:]+") == wanted) then
            return inv
        end
    end
    return nil
end

-- Points gagnés si on équipait cet objet à la place de ce qu'on porte (même
-- logique que la fenêtre), négatif si on y perd. Pour un objet déjà porté
-- (wornSlot) : ses points. nil si ce n'est pas un objet qui s'équipe, ou s'il
-- n'est pas encore chargé.
-- Deuxième retour : de quoi montrer le calcul (voir DetailLines).
local function GainForLink(link, wornSlot)
    local itemId, _, _, equipLoc = getItemInfoInstant(link)
    local slotName = equipLoc and EQUIP_LOC_SLOT[equipLoc]
    if not slotName then
        return nil
    end

    if wornSlot then
        local score = Score(link, INV_SLOT[wornSlot])
        if score <= 0 and not IsCached(itemId) then
            return nil
        end
        return score, {
            equipped = true, slotName = INV_SLOT[wornSlot], targetLink = link, score = score,
            baseLinks = {}, worn = {},
        }
    end

    local mainHand = GetInventoryItemLink("player", 16)
    if equipLoc == "INVTYPE_2HWEAPON" then
        local score = Score(link, "MainHand")
        if score <= 0 and not IsCached(itemId) then
            return nil
        end
        local offHand = GetInventoryItemLink("player", 17)
        local gain = score - Score(mainHand, "MainHand") - Score(offHand, "SecondaryHand")
        return gain, {
            slotName = "MainHand", targetLink = link, score = score,
            -- Une main vide ne doit pas décaler la main gauche.
            baseLinks = mainHand and { mainHand, offHand } or { offHand },
            baseSlots = not mainHand and { "SecondaryHand" } or nil,
            worn = { { mainHand, "MainHand" }, { offHand, "SecondaryHand" } },
        }
    end

    -- { emplacement, nom pour l'objet survolé, nom pour l'objet porté }
    local places
    local twoHand = IsTwoHand(mainHand)
    if slotName == "Finger" then
        places = { { 11, "Finger" }, { 12, "Finger" } }
    elseif slotName == "Trinket" then
        places = { { 13, "Trinket" }, { 14, "Trinket" } }
    elseif equipLoc == "INVTYPE_WEAPON" and UsesDualWield() and not twoHand then
        places = { { 16, "MainHand" }, { 17, "SecondaryHand" } }
    elseif slotName == "SecondaryHand" and twoHand then
        -- Un objet de main gauche fait retirer l'arme à deux mains.
        places = { { 16, "SecondaryHand", "MainHand" } }
    else
        for inv, name in pairs(INV_SLOT) do
            if name == slotName then
                places = { { inv, slotName } }
                break
            end
        end
    end

    local best, detail
    for _, place in ipairs(places) do
        local worn = GetInventoryItemLink("player", place[1])
        local wornName = place[3] or place[2]
        local score = Score(link, place[2])
        -- Un objet chargé qui vaut 0 pour ta spé est une perte : on la montre.
        if score <= 0 and not IsCached(itemId) then
            return nil
        end
        local gain = score - Score(worn, wornName)
        if not best or gain > best then
            best = gain
            detail = {
                slotName = place[2], targetLink = link, score = score,
                baseLinks = { worn }, baseSlots = { wornName }, worn = { { worn, wornName } },
                replacesTwoHand = place[3] ~= nil,
            }
        end
    end
    return best, detail
end

-- Le calcul sous la ligne de gain : les points de l'objet, ceux de ce qu'il
-- remplace, puis la différence stat par stat. Le jeu refait l'info-bulle
-- plusieurs fois par seconde : le dernier calcul sert pendant une seconde.
local lastKey, lastTime, lastLines
local function DetailLines(gain, detail)
    local key = table.concat({ detail.targetLink, detail.slotName, tostring(detail.baseLinks[1]),
        tostring(detail.baseLinks[2]), tostring(gain), tostring(detail.equipped) }, "|")
    if key == lastKey and GetTime() - lastTime < 1 then
        return lastLines
    end
    local lines = {}
    if not detail.equipped then
        lines[1] = { left = L["This item"], right = FormatNumber(detail.score) .. " pts" }
        local anyWorn = false
        for _, worn in ipairs(detail.worn) do
            if worn[1] then
                anyWorn = true
                lines[#lines + 1] = {
                    left = L["Worn: %s"]:format(Suffix.WornName(worn[1]) or "?"),
                    right = FormatNumber(Score(worn[1], worn[2])) .. " pts",
                }
            end
        end
        if not anyWorn then
            lines[#lines + 1] = { left = L["Worn: nothing"], right = "0 pts" }
        end
        if detail.replacesTwoHand then
            lines[#lines + 1] = { left = L["It takes off your two-hander: the one-hander to add is not counted."] }
        end
    end
    local rows, _, total = StatDiffRows(detail, true)
    if rows then
        if #rows > 0 then
            lines[#lines + 1] = { left = detail.equipped and L["Its points (stat × its weight for your spec):"]
                or L["Difference (stat × its weight for your spec):"] }
        elseif detail.equipped and math.abs(gain - total) < 0.05 then
            lines[#lines + 1] = { left = L["No stat that Gear Autopilot counts."] }
        end
        for _, row in ipairs(rows) do
            lines[#lines + 1] = row
        end
        -- Objet sans stat reconnue : ses points viennent directement de GearQuest.
        local rest = gain - total
        if math.abs(rest) >= 0.05 then
            lines[#lines + 1] = {
                left = L["Other (GearQuest score)"],
                right = (rest > 0 and "|cff20ff20+" or "|cffff4040-") .. FormatNumber(math.abs(rest)) .. " pts|r",
            }
        end
    end
    lastKey, lastTime, lastLines = key, GetTime(), lines
    return lines
end

-- Une ligne rouge (mauvaise classe, type d'armure ou d'arme non maîtrisé...)
-- veut souvent dire que le joueur ne peut pas porter l'objet : l'info-bulle le
-- signale à côté de la comparaison. Le niveau requis ne compte pas : l'objet
-- reste un objectif pour plus tard.
local LEVEL_PATTERN
if type(ITEM_MIN_LEVEL) == "string" then
    LEVEL_PATTERN = "^" .. ITEM_MIN_LEVEL:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%d", "%%d+") .. "$"
end

local function IsRed(fontString)
    if not fontString or not fontString:IsShown() then
        return false
    end
    local text = fontString:GetText()
    if not text or text == "" then
        return false
    end
    local r, g, b = fontString:GetTextColor()
    if not (r and r > 0.9 and g < 0.2 and b < 0.2) then
        return false
    end
    return not (LEVEL_PATTERN and text:match(LEVEL_PATTERN))
end

local function TooltipSaysUnusable(tooltip)
    local name = tooltip:GetName()
    if not name or not tooltip.NumLines then
        return false
    end
    for i = 2, tooltip:NumLines() do
        if IsRed(_G[name .. "TextLeft" .. i]) or IsRed(_G[name .. "TextRight" .. i]) then
            return true
        end
    end
    return false
end

local function AddGainLine(tooltip, link, guid)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
        return
    end
    if tooltip.gearAutopilotDone or not DB().tooltip then
        return
    end
    if type(link) ~= "string" or link == "" or not getItemInfoInstant or not GetGQ() then
        return
    end
    -- Récompense de la fenêtre : le lien de l'info-bulle peut perdre le suffixe,
    -- celui de l'objectif l'a toujours.
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    local result = owner and owner.gearAutopilotReward and owner.result
    if result and tonumber(link:match("item:(%d+)")) == result.entry.itemId then
        link = result.targetLink
    end
    local gain, detail = GainForLink(link, WornSlot(link, guid))
    if not gain then
        return
    end
    -- Lu avant d'ajouter nos lignes, dont certaines sont rouges.
    local unusable = not detail.equipped and TooltipSaysUnusable(tooltip)
    tooltip.gearAutopilotDone = true
    local text
    if detail.equipped then
        text = "|cffffffff" .. L["equipped: %s pts"]:format(FormatNumber(gain)) .. "|r"
    elseif gain > 0.05 then
        text = "|cff20ff20+" .. FormatNumber(gain) .. " pts|r"
    elseif gain < -0.05 then
        text = "|cffff4040-" .. FormatNumber(-gain) .. " pts|r"
    else
        text = "|cffaaaaaa0 pts|r"
    end
    tooltip:AddDoubleLine("|cff33ff99Gear Autopilot|r", text)
    if unusable then
        tooltip:AddLine("  " .. L["You may not be able to use it: see the red text above."], 1, 0.5, 0.25)
    end
    if DB().tooltipDetail then
        for _, line in ipairs(DetailLines(gain, detail)) do
            if line.right then
                tooltip:AddDoubleLine("  " .. line.left, line.right, 0.85, 0.85, 0.85, 0.85, 0.85, 0.85)
            else
                tooltip:AddLine("  " .. line.left, 0.6, 0.6, 0.6)
            end
        end
    end
end

local function HookTooltips()
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tip and tip.HookScript then
            tip:HookScript("OnTooltipCleared", function(self)
                self.gearAutopilotDone = nil
            end)
        end
    end

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
                return
            end
            local link = GQCall("Data", "LinkFromTooltipData", data)
            if not link and tooltip.GetItem then
                local _, itemLink = tooltip:GetItem()
                link = itemLink
            end
            AddGainLine(tooltip, link, type(data) == "table" and data.guid or nil)
        end)
        return
    end

    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tip and tip.HookScript then
            pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self)
                local _, link = self:GetItem()
                AddGainLine(self, link)
            end)
        end
    end
end

ns.HookTooltips = HookTooltips
end

---------------------------------------------------------------------------
-- Commandes
---------------------------------------------------------------------------

local function ResetPosition()
    DB().pos = nil
    if UI then
        ApplyPosition(UI)
    end
    Print(L["Window position reset."])
end

local function ShowStatus()
    local version = getAddOnMetadata and getAddOnMetadata(ADDON_NAME, "Version") or "?"
    Print(L["Gear Autopilot version: %s"]:format(version))
    Print(L["GearQuest version: %s (tested with %s)"]:format(GQVersion(), TESTED_GQ_VERSION))
    local missing = MissingFunctions()
    if #missing == 0 then
        Print(L["All GearQuest functions found."])
    else
        Print(L["Missing GearQuest functions: %s"]:format(table.concat(missing, ", ")))
    end
    if QuestDB() then
        Print(L["QuestieDB found: quest chains are checked against your level."])
    else
        Print(L["QuestieDB not found: quest chains are not checked against your level."])
    end
    if questDBMessage then
        DEFAULT_CHAT_FRAME:AddMessage("  QuestieDB : " .. questDBMessage)
    end
    Print(Catalog.loaded and L["GearQuest item stats: loaded."] or L["GearQuest item stats: not loaded (the game's stats are used)."])
    if #unknownOrder > 0 then
        Print(L["Stats not counted (unknown to Gear Autopilot): %s"]:format(table.concat(unknownOrder, ", ")))
    end
    if #errorOrder == 0 then
        Print(L["No error."])
    else
        Print(L["Errors:"])
        for _, name in ipairs(errorOrder) do
            DEFAULT_CHAT_FRAME:AddMessage("  " .. name .. " : " .. errors[name])
        end
    end
    local db = DB()
    Print(L["Upgrade alerts: %s · Tooltip gain: %s"]:format(db.notify and L["on"] or L["off"], db.tooltip and L["on"] or L["off"]))
    Print(L["Too hard quests outside dungeons: %s"]:format(db.hideHardQuests and L["hidden"] or L["shown"]))
end

local function ShowHelp()
    Print(L["Commands:"])
    for _, line in ipairs({
        L["/autopilot: open or close the window"],
        L["/autopilot minimap: hide or show the minimap icon"],
        L["/autopilot alerts: chat alert when the main objective changes"],
        L["/autopilot tooltip: points gained in item tooltips"],
        L["/autopilot quests: hide or show too hard quests outside dungeons"],
        L["/autopilot professions: choose your professions (crafted items that bind when picked up)"],
        L["/autopilot reset: put the window back in the middle"],
        L["/autopilot status: versions and errors, to report a bug"],
        L["/autopilot feedback: give your feedback or report a bug"],
    }) do
        DEFAULT_CHAT_FRAME:AddMessage("  " .. line)
    end
end

---------------------------------------------------------------------------
-- Donner son avis : une fenêtre avec des liens à copier (CurseForge, GitHub
-- déjà rempli) et un rapport prêt à coller (versions, réglages, erreurs, rien
-- de personnel). Le jeu ne peut pas ouvrir de page web ni écrire dans le
-- presse-papiers : le joueur sélectionne et fait Ctrl+C.
---------------------------------------------------------------------------

do
local CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/gear-autopilot/comments"
local GITHUB_URL = "https://github.com/NicolasMarafetti/GearAutopilot/issues/new"
local OTHER_ADDONS = { "Questie", "QuestieDB", "TomTom", "AtlasLootClassic", "ForeverDungeonJournal" }
local MAX_LUA_ERRORS = 5
local MAX_REPORT_IN_URL = 1800
local isAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded

-- Erreurs Lua de Gear Autopilot lui-même (pas seulement des appels à
-- GearQuest) : gardées pour le rapport, sans rien changer à l'affichage du jeu.
local luaErrors, luaErrorOrder = {}, {}

local function NoteLuaError(message)
    local text = tostring(message)
    if not text:find("GearAutopilot", 1, true) then
        return
    end
    if luaErrors[text] then
        luaErrors[text] = luaErrors[text] + 1
        return
    end
    if #luaErrorOrder >= MAX_LUA_ERRORS then
        return
    end
    luaErrors[text] = 1
    luaErrorOrder[#luaErrorOrder + 1] = text
    if not errorHintShown then
        errorHintShown = true
        C_Timer.After(2, function()
            Print(L["Gear Autopilot hit an error. Click the speech bubble at the top of its window to send it to the author: the report is already written."])
        end)
    end
end

if geterrorhandler and seterrorhandler then
    local previous = geterrorhandler()
    seterrorhandler(function(message, ...)
        pcall(NoteLuaError, message)
        if previous then
            return previous(message, ...)
        end
    end)
end

-- Texte brut : sans couleurs ni liens, et sans "|" (le champ de saisie les
-- prendrait pour des codes).
local function Plain(text)
    text = tostring(text or "")
    text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "/")
    return text
end

local function OnOff(value)
    return value and L["on"] or L["off"]
end

local function Report()
    local lines = {}
    local function Add(text)
        lines[#lines + 1] = Plain(text)
    end
    local db = DB()

    local version = getAddOnMetadata and getAddOnMetadata(ADDON_NAME, "Version") or "?"
    Add(L["Gear Autopilot version: %s"]:format(version))
    Add(L["GearQuest version: %s (tested with %s)"]:format(GQVersion(), TESTED_GQ_VERSION))
    local gameVersion, build = GetBuildInfo()
    Add(L["Game: %s (%s), language %s"]:format(tostring(gameVersion), tostring(build), GetLocale()))
    local _, raceToken = UnitRace("player")
    local _, classToken = UnitClass("player")
    Add(L["Character: level %d %s %s (%s)"]:format(UnitLevel("player") or 0, tostring(raceToken),
        tostring(classToken), tostring(UnitFactionGroup("player"))))

    local others = {}
    for _, name in ipairs(OTHER_ADDONS) do
        if isAddOnLoaded and isAddOnLoaded(name) then
            local v = getAddOnMetadata and getAddOnMetadata(name, "Version")
            others[#others + 1] = v and (name .. " " .. v) or name
        end
    end
    Add(L["Other add-ons: %s"]:format(#others > 0 and table.concat(others, ", ") or L["none"]))

    local best = state.results and state.results[1]
    if best and best.entry and best.entry.itemId then
        Add(L["Main objective: %s (item %d, %s, +%s pts)"]:format(ItemName(best.entry, best.targetLink or best.entry.itemId),
            best.entry.itemId, tostring(best.slotName), FormatNumber(best.gain or 0)))
    else
        Add(L["Main objective: %s"]:format(state.message or L["none"]))
    end

    local chosen = Prof.Chosen()
    local profs = {}
    for prof in pairs(chosen or {}) do
        profs[#profs + 1] = prof
    end
    table.sort(profs)
    Add(L["Professions: %s"]:format(chosen and (#profs > 0 and table.concat(profs, ", ") or L["none"]) or L["automatic"]))
    Add(L["Upgrade alerts: %s · Tooltip gain: %s"]:format(OnOff(db.notify), OnOff(db.tooltip)))
    Add(L["Too hard quests outside dungeons: %s"]:format(db.hideHardQuests and L["hidden"] or L["shown"]))

    local missing = MissingFunctions()
    if #missing == 0 then
        Add(L["All GearQuest functions found."])
    else
        Add(L["Missing GearQuest functions: %s"]:format(table.concat(missing, ", ")))
    end
    if QuestDB() then
        Add(L["QuestieDB found: quest chains are checked against your level."])
    else
        Add(L["QuestieDB not found: quest chains are not checked against your level."])
    end
    if questDBMessage then
        Add("  QuestieDB : " .. questDBMessage)
    end
    Add(Catalog.loaded and L["GearQuest item stats: loaded."] or L["GearQuest item stats: not loaded (the game's stats are used)."])
    if #unknownOrder > 0 then
        Add(L["Stats not counted (unknown to Gear Autopilot): %s"]:format(table.concat(unknownOrder, ", ")))
    end
    if #errorOrder == 0 and #luaErrorOrder == 0 then
        Add(L["No error."])
    else
        Add(L["Errors:"])
        for _, name in ipairs(errorOrder) do
            Add("  " .. name .. " : " .. errors[name])
        end
        for _, text in ipairs(luaErrorOrder) do
            local count = luaErrors[text]
            Add("  Lua : " .. text .. (count > 1 and (" (x" .. count .. ")") or ""))
        end
    end
    return table.concat(lines, "\n"), version
end

local function UrlEncode(text)
    text = text:gsub("\n", "\r\n"):gsub("([^%w%-%.%_%~ ])", function(c)
        return ("%%%02X"):format(c:byte())
    end)
    return (text:gsub(" ", "+"))
end

-- Lien GitHub qui ouvre un ticket déjà rempli avec le rapport.
local function GitHubLink(report, version)
    if #report > MAX_REPORT_IN_URL then
        report = report:sub(1, MAX_REPORT_IN_URL) .. "\n…"
    end
    local body = L["Describe here what happened, or your idea:"] .. "\n\n\n\n```\n" .. report .. "\n```"
    return GITHUB_URL .. "?title=" .. UrlEncode("Gear Autopilot " .. version .. " : ") .. "&body=" .. UrlEncode(body)
end

local feedbackFrame
local copiedToken = 0

-- « Copié ! » en bas de la fenêtre, pendant 2 secondes.
local function ShowCopied()
    copiedToken = copiedToken + 1
    local token = copiedToken
    feedbackFrame.copied:Show()
    C_Timer.After(2, function()
        if token == copiedToken then
            feedbackFrame.copied:Hide()
        end
    end)
end

-- Un champ qu'on ne peut pas modifier : un clic sélectionne tout, Ctrl+C
-- copie et affiche « Copié ! ».
local function CopyBox(box)
    box:SetAutoFocus(false)
    if box.SetMaxLetters then
        box:SetMaxLetters(0)
    end
    box:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)
    box:SetScript("OnMouseUp", function(self)
        self:HighlightText()
    end)
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(self.value or "")
            self:HighlightText()
        end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        feedbackFrame:Hide()
    end)
    if box:HasScript("OnKeyDown") then
        box:SetScript("OnKeyDown", function(_, key)
            if key == "C" and IsControlKeyDown() then
                ShowCopied()
            end
        end)
    end
end

local function SetCopyText(box, text)
    box.value = text
    box:SetText(text)
    box:SetCursorPosition(0)
end

local function Note(frame, anchor, y, text, template, x)
    local note = frame:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    note:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x or 0, y)
    note:SetWidth(480)
    note:SetJustifyH("LEFT")
    note:SetText(text)
    return note
end

local function LinkRow(frame, anchor, y, label, x)
    local text = Note(frame, anchor, y, label, "GameFontNormal", x)
    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetSize(474, 20)
    box:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 6, -4)
    box:SetFontObject("GameFontHighlightSmall")
    CopyBox(box)
    return box
end

local function BuildFeedbackFrame()
    local frame = CreateFrame("Frame", "GearAutopilotFeedback", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(510, 470)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(PANEL_BG[1], PANEL_BG[2], PANEL_BG[3], PANEL_BG[4])
    ApplyMetalEdge(frame, 16)
    tinsert(UISpecialFrames, frame:GetName())

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText(L["Feedback"])
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

    local intro = Note(frame, title, -8,
        L["A bug, a wrong suggestion, an idea? Tell me, every message is read. Two steps:"])

    local step1 = Note(frame, intro, -12,
        L["1. Click a link, press Ctrl+C, then paste it in your web browser (Ctrl+V)."])
    frame.curseBox = LinkRow(frame, step1, -8,
        L["CurseForge: leave a comment"])
    frame.githubBox = LinkRow(frame, frame.curseBox, -10,
        L["GitHub: open an issue (needs a GitHub account, the report is already filled in)"], -6)

    local step2 = Note(frame, frame.githubBox, -16,
        L["2. On CurseForge, also paste this report: click it, Ctrl+C, then Ctrl+V in your comment. It tells me your versions, settings and errors. Nothing personal: no character name, no realm."],
        nil, -6)

    local reportBg = CreateFrame("Frame", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    reportBg:SetPoint("TOPLEFT", step2, "BOTTOMLEFT", 0, -8)
    reportBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 44)
    local reportTex = reportBg:CreateTexture(nil, "BACKGROUND")
    reportTex:SetAllPoints()
    reportTex:SetColorTexture(0, 0, 0, 0.45)

    local scroll = CreateFrame("ScrollFrame", "GearAutopilotFeedbackScroll", reportBg, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local report = CreateFrame("EditBox", nil, scroll)
    report:SetMultiLine(true)
    report:SetFontObject("GameFontHighlightSmall")
    report:SetWidth(440)
    scroll:SetScrollChild(report)
    CopyBox(report)
    frame.report = report

    local refresh = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    refresh:SetSize(150, 22)
    refresh:SetPoint("BOTTOMLEFT", 14, 14)
    refresh:SetText(L["Update the report"])
    refresh:SetScript("OnClick", function()
        ns.FillFeedback()
    end)
    local done = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    done:SetSize(100, 22)
    done:SetPoint("BOTTOMRIGHT", -14, 14)
    done:SetText(CLOSE or L["Close"])
    done:SetScript("OnClick", function()
        frame:Hide()
    end)
    frame.copied = frame:CreateFontString(nil, "OVERLAY", "GameFontGreen")
    frame.copied:SetPoint("BOTTOM", 0, 19)
    frame.copied:SetText(L["Copied!"])
    frame.copied:Hide()

    frame:SetScript("OnShow", function()
        ns.FillFeedback()
    end)
    frame:Hide()
    return frame
end

function ns.FillFeedback()
    if not feedbackFrame then
        return
    end
    local ok, report, version = pcall(Report)
    if not ok then
        report, version = "Report failed: " .. Plain(report), "?"
    end
    SetCopyText(feedbackFrame.curseBox, CURSEFORGE_URL)
    SetCopyText(feedbackFrame.githubBox, GitHubLink(report, version))
    SetCopyText(feedbackFrame.report, report)
end

-- Ouvre la fenêtre (bulle de la fenêtre, panneau d'options).
function ns.OpenFeedback()
    if not feedbackFrame then
        feedbackFrame = BuildFeedbackFrame()
    end
    if feedbackFrame:IsShown() then
        ns.FillFeedback()
    else
        feedbackFrame:Show()
    end
    feedbackFrame:Raise()
end
end

---------------------------------------------------------------------------
-- Panneau d'options : Échap > Options > AddOns > Gear Autopilot. Chaque
-- réglage doit y être : les joueurs ne devinent pas les commandes. Dans un
-- bloc do ... end et dans ns : Lua limite le fichier à 200 variables locales.
---------------------------------------------------------------------------

do
local optionsPanel, optionsCategory

local function CloseGameOptions()
    if SettingsPanel and SettingsPanel:IsShown() then
        HideUIPanel(SettingsPanel)
    elseif InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then
        HideUIPanel(InterfaceOptionsFrame)
    end
end

-- Une case à cocher avec son texte et, dessous, une explication.
local function OptionBox(panel, anchor, y, text, help, get, set)
    local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
    -- Notre propre texte : le nom du texte du modèle change selon les versions.
    for _, key in ipairs({ "text", "Text" }) do
        if Region(box[key]) then
            box[key]:SetText("")
        end
    end
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", box, "RIGHT", 4, 0)
    label:SetText(text)
    local note = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    note:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
    note:SetWidth(560)
    note:SetJustifyH("LEFT")
    note:SetTextColor(0.8, 0.8, 0.8)
    note:SetText(help)
    box.note = note
    box.get = get
    box:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    return box
end

local function PanelButton(panel, text, width, onClick)
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function Heading(panel, anchor, y, text)
    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
    heading:SetText(text)
    return heading
end

local function BuildOptionsPanel()
    local panel = CreateFrame("Frame", "GearAutopilotOptionsPanel")
    panel.name = "Gear Autopilot"
    panel.boxes = {}

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    local version = getAddOnMetadata and getAddOnMetadata(ADDON_NAME, "Version")
    title:SetText(version and ("Gear Autopilot " .. version) or "Gear Autopilot")

    local intro = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetWidth(590)
    intro:SetJustifyH("LEFT")
    intro:SetText(L["Shows your best next upgrade among GearQuest Forever's top picks, ranked by real stat gain."])

    local function Add(box)
        panel.boxes[#panel.boxes + 1] = box
        return box
    end

    -- Objectifs
    local heading = Heading(panel, intro, -18, L["Objectives"])
    local quests = Add(OptionBox(panel, heading, -6,
        L["Hide too hard quests outside dungeons"],
        L["A quest reward waits until you are 4 levels under the item's level. Quests done in a dungeon, in a group, are suggested earlier, unless their chain still has quests to do outside."],
        function() return DB().hideHardQuests end,
        function(on)
            DB().hideHardQuests = on
            Refresh()
        end))

    -- Affichage
    heading = Heading(panel, quests.note, -18, L["Display"])
    local alerts = Add(OptionBox(panel, heading, -6,
        L["Upgrade alerts"],
        L["When your main objective changes: a message in the chat and a glowing minimap icon."],
        function() return DB().notify end,
        function(on)
            DB().notify = on
        end))
    local tooltip = Add(OptionBox(panel, alerts.note, -10,
        L["Points in item tooltips"],
        L["Item you don't wear: the points you would gain or lose by equipping it. Item you wear: its points."],
        function() return DB().tooltip end,
        function(on)
            DB().tooltip = on
        end))
    local detail = Add(OptionBox(panel, tooltip.note, -10,
        L["Show how the points are calculated"],
        L["Under the points in item tooltips: the points of each stat, and of the item you wear when comparing. Needs the box above."],
        function() return DB().tooltipDetail end,
        function(on)
            DB().tooltipDetail = on
        end))
    local minimap = Add(OptionBox(panel, detail.note, -10,
        L["Minimap icon"],
        L["Left-click opens the window, right-click opens the main objective in GearQuest."],
        function() return not DB().minimap.hide end,
        function(on)
            if (not DB().minimap.hide) ~= on then
                ns.ToggleMinimapButton()
            end
        end))

    -- Fenêtre
    heading = Heading(panel, minimap.note, -18, L["Window"])
    local open = PanelButton(panel, L["Open the window"], 190, function()
        CloseGameOptions()
        if not (UI and UI:IsShown()) then
            ns.Toggle()
        end
    end)
    open:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
    local profs = PanelButton(panel, L["Choose my professions"], 190, function()
        CloseGameOptions()
        if not (UI and UI:IsShown()) then
            ns.Toggle()
        end
        if UI then
            Prof.BuildPanel(UI):Show()
            Prof.RefreshPanel()
        end
    end)
    profs:SetPoint("LEFT", open, "RIGHT", 8, 0)
    local reset = PanelButton(panel, L["Put the window back in the middle"], 220, ResetPosition)
    reset:SetPoint("LEFT", profs, "RIGHT", 8, 0)

    -- Donner son avis, signaler un bug
    heading = Heading(panel, open, -18, L["Feedback"])
    local feedback = PanelButton(panel, L["Give my feedback or report a bug"], 290, function()
        CloseGameOptions()
        ns.OpenFeedback()
    end)
    feedback:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
    local feedbackNote = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    feedbackNote:SetPoint("TOPLEFT", feedback, "BOTTOMLEFT", 0, -4)
    feedbackNote:SetWidth(560)
    feedbackNote:SetJustifyH("LEFT")
    feedbackNote:SetTextColor(0.8, 0.8, 0.8)
    feedbackNote:SetText(L["Links to copy, and a report already written with your versions and errors. Also the speech bubble at the top of the window."])

    -- Les réglages ont pu changer ailleurs (icône, commande) : on relit tout.
    panel:SetScript("OnShow", function(self)
        for _, box in ipairs(self.boxes) do
            box:SetChecked(box.get() and true or false)
        end
    end)
    return panel
end

-- À la connexion : la langue des textes (celle de GearQuest) est connue.
local function RegisterOptionsPanel()
    if optionsPanel then
        return
    end
    local ok, err = pcall(function()
        optionsPanel = BuildOptionsPanel()
        if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
            optionsCategory = Settings.RegisterCanvasLayoutCategory(optionsPanel, optionsPanel.name)
            Settings.RegisterAddOnCategory(optionsCategory)
        elseif InterfaceOptions_AddCategory then
            InterfaceOptions_AddCategory(optionsPanel)
        end
    end)
    if not ok then
        NoteError("GearAutopilot:Options", err)
    end
end

if IsLoggedIn and IsLoggedIn() then
    RegisterOptionsPanel()
else
    local loginFrame = CreateFrame("Frame")
    loginFrame:RegisterEvent("PLAYER_LOGIN")
    loginFrame:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        RegisterOptionsPanel()
    end)
end

-- Ouvre le panneau d'options (bouton Options de la fenêtre).
function ns.OpenOptions()
    if optionsCategory and Settings and Settings.OpenToCategory then
        local id = optionsCategory.GetID and optionsCategory:GetID() or optionsCategory.ID
        Settings.OpenToCategory(id)
    elseif optionsPanel and InterfaceOptionsFrame_OpenToCategory then
        -- Ancienne interface : il faut souvent l'appeler deux fois.
        InterfaceOptionsFrame_OpenToCategory(optionsPanel)
        InterfaceOptionsFrame_OpenToCategory(optionsPanel)
    end
end
end

SLASH_GEARAUTOPILOT1 = "/autopilot"
SLASH_GEARAUTOPILOT2 = "/gearautopilot"
SLASH_GEARAUTOPILOT3 = "/objectif"
SlashCmdList.GEARAUTOPILOT = function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "" then
        ns.Toggle()
    elseif msg == "minimap" then
        ns.ToggleMinimapButton()
    elseif msg == "alerts" or msg == "alertes" or msg == "notify" then
        local db = DB()
        db.notify = not db.notify
        Print(db.notify and L["Upgrade alerts on."] or L["Upgrade alerts off."])
    elseif msg == "tooltip" or msg == "infobulle" then
        local db = DB()
        db.tooltip = not db.tooltip
        Print(db.tooltip and L["Gain in item tooltips on."] or L["Gain in item tooltips off."])
    elseif msg == "quests" or msg == "quetes" or msg == "quêtes" then
        local db = DB()
        db.hideHardQuests = not db.hideHardQuests
        Print(db.hideHardQuests and L["Too hard quests outside dungeons: hidden."]
            or L["Too hard quests outside dungeons: shown."])
        Refresh()
    elseif msg == "professions" or msg == "metiers" or msg == "métiers" then
        if UI and UI:IsShown() then
            Prof.TogglePanel()
        else
            ns.Toggle()
            if UI then
                Prof.BuildPanel(UI):Show()
            end
        end
    elseif msg == "reset" then
        ResetPosition()
    elseif msg == "status" or msg == "statut" then
        ShowStatus()
    elseif msg == "feedback" or msg == "avis" or msg == "bug" then
        ns.OpenFeedback()
    elseif msg == "mains" or msg == "hands" then
        -- Diagnostic : le détail du calcul de la main gauche et des deux-mains.
        ns.handTrace = nil
        Refresh()
        if not ns.handTrace then
            Print("Pas de calcul (GearQuest pas prêt ?).")
            return
        end
        Print("Calcul des mains :")
        for _, line in ipairs(ns.handTrace) do
            DEFAULT_CHAT_FRAME:AddMessage("  " .. line)
        end
    else
        ShowHelp()
    end
end

---------------------------------------------------------------------------
-- Événements
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
-- Changement de talents ou de spé : les poids de GearQuest changent.
for _, event in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do
    pcall(events.RegisterEvent, events, event)
end
-- Métier appris ou oublié : les objets fabriqués liés changent (mode automatique).
pcall(events.RegisterEvent, events, "SKILL_LINES_CHANGED")
-- Quêtes, sacs et réputation : seule l'étape de la suite de quêtes change, on redessine
-- la fenêtre (si elle est ouverte) sans tout recalculer.
local PATH_EVENTS = {
    QUEST_ACCEPTED = true,
    QUEST_TURNED_IN = true,
    QUEST_REMOVED = true,
    QUEST_LOG_UPDATE = true,
    BAG_UPDATE_DELAYED = true,
    UPDATE_FACTION = true,
}
for event in pairs(PATH_EVENTS) do
    pcall(events.RegisterEvent, events, event)
end
local pathRenderScheduled = false
local function SchedulePathRender()
    if pathRenderScheduled or not (UI and UI:IsShown()) then
        return
    end
    pathRenderScheduled = true
    C_Timer.After(0.5, function()
        pathRenderScheduled = false
        Render()
    end)
end

events:SetScript("OnEvent", function(_, event)
    if PATH_EVENTS[event] then
        SchedulePathRender()
        -- Une quête rendue peut finir la partie hors donjon d'une suite :
        -- l'objet n'a plus à attendre (ns.OutdoorChainQuest).
        if event == "QUEST_TURNED_IN" and DB().hideHardQuests then
            ScheduleRefresh(2)
        end
        return
    end
    if event ~= "GET_ITEM_INFO_RECEIVED" then
        state.infoRefreshes = 0
    end
    if event == "PLAYER_LOGIN" then
        ns.SetupLauncher()
        ns.HookTooltips()
        -- GearQuest finit de se préparer après la connexion.
        C_Timer.After(5, function()
            Refresh()
        end)
        C_Timer.After(6, CheckCompatibility)
        C_Timer.After(30, function()
            warmedUp = true
        end)
    elseif event == "PLAYER_LEVEL_UP" then
        -- GearQuest recalcule ses listes au changement de niveau.
        ScheduleRefresh(4)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        ScheduleRefresh(1)
    elseif event == "SKILL_LINES_CHANGED" then
        -- Arrive aussi à chaque point de compétence : on ne recalcule que si
        -- la liste des métiers appris change, et seulement en automatique.
        -- Les métiers de récolte (objets à porter qui en demandent un)
        -- comptent aussi quand les métiers sont choisis à la main.
        local learned = Prof.Learned()
        local key = {}
        for _, prof in ipairs(Prof.CRAFT) do
            key[#key + 1] = learned[prof] and prof or ""
        end
        key = table.concat(key, ",")
        local other = {}
        for prof in pairs(learned) do
            if not Prof.IS_CRAFT[prof] then
                other[#other + 1] = prof
            end
        end
        table.sort(other)
        other = table.concat(other, ",")
        local first = state.learnedKey == nil
        local craftChanged = key ~= state.learnedKey
        local otherChanged = other ~= state.learnedOtherKey
        state.learnedKey, state.learnedOtherKey = key, other
        if craftChanged then
            Prof.RefreshPanel()
        end
        if not first and ((craftChanged and not Prof.Chosen()) or otherChanged) then
            ScheduleRefresh(2)
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if (state.pending or state.incomplete) and state.infoRefreshes < MAX_INFO_REFRESHES then
            state.infoRefreshes = state.infoRefreshes + 1
            ScheduleRefresh(1.5)
        end
    else
        ScheduleRefresh(2)
    end
end)

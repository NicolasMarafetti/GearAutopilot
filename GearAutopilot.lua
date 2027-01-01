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

local TESTED_GQ_VERSION = "1.6.0"
local MAX_RETRIES = 6
local MAX_INFO_REFRESHES = 10

local LOGO_TEXTURE = "Interface\\AddOns\\GearAutopilot\\Logo.png"
local GOLD = { 0.945, 0.79, 0.43 }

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
-- pour un objet dont GearQuest n'a pas le texte (voir ns.ProcPoints).
ns.procText = {}

local scanner
local function TooltipExtras(link)
    -- Premier tri (ns.QuickScore) : les stats du catalogue suffisent, sans
    -- faire charger au jeu l'info-bulle de centaines d'objets.
    if ns.noTooltip then
        return {}
    end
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
                and (lower:find("chance on ", 1, true) or lower:find("a chance to", 1, true) or lower:find("%% chance")
                or lower:find("attacks with this weapon deal", 1, true))) then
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

-- GearQuest 1.6.0 surestime l'arme de ces spés : pour l'Amélioration, 1 DPS
-- d'arme y vaut 18 points, alors que les 14 de puissance d'attaque qui donnent
-- 1 DPS n'en valent que 7,7. On ne dépasse donc pas 14 x la puissance d'attaque.
-- Les effets qui font des dégâts et les enchantements de dégâts suivent, car ils
-- se comptent avec ce même poids. Sans effet dès que GearQuest sera corrigé.
local WEAPON_CAP = { SHAMAN = { enhancement = true } }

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
        -- Le poids de GearQuest, avant correction (voir ns.ProcPoints).
        result.rawDps = result.dps
        -- Un poids que le joueur a réglé lui-même dans GearQuest reste le sien.
        local own = type(custom) == "table" and type(custom.overrides) == "table" and custom.overrides.dpsWeight
        if not own and WEAPON_CAP[classFile] and WEAPON_CAP[classFile][result.base] then
            local cap = 14 * (result.weights.ap or 0)
            result.dps = math.min(result.dps, cap)
        end
    end
    weightsCache = result
    return result
end
ns.SpecWeights = SpecWeights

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
    -- Sans l'enchantement posé : on compare les objets seuls (Enchants.lua
    -- compte les enchantements à part).
    local bare = link:gsub("(item:%d+:)%d+", "%1", 1)
    local extras, plus = TooltipExtras(bare)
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
            local delta = Catalog.SuffixStats(bare, itemId)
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
        local ok, stats = pcall(getItemStats, bare)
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

-- La valeur d'1 DPS pour un effet de dégâts, selon l'objet qui le porte. nil
-- pour une spé qui ne se bat pas à l'arme (moins d'1 point par DPS).
local function EffectWeight(spec, slotName)
    local weight = spec.dps or 0
    if slotName == "Ranged" then
        weight = spec.dpsRanged or weight
    elseif spec.classFile == "HUNTER" and slotName ~= "MainHand" and slotName ~= "SecondaryHand" then
        weight = math.max(weight, spec.dpsRanged or 0)
    end
    return weight >= 1 and weight or nil
end

-- Les points du passif d'un objet. 0 si l'objet n'en a pas, ou s'il ne rapporte
-- rien à la spé.
-- 1. Un effet qui fait des dégâts : son DPS (Effects.lua) x la valeur d'1 DPS,
--    comme les dégâts de l'arme, donc pareil à tous les niveaux.
-- 2. Les autres (bonus de stat, armure...) : la liste de GearQuest,
--    GQ.EffectScores : [objet][classe][spé] = { niveaux 1-59, niveau 60 }.
-- 3. Un effet absent de cette liste : les règles de GearQuest (CustomSpec.lua
--    ProcPoints), qui sont privées. On lui fait noter un objet fictif avec le
--    passif, puis sans : la différence est le passif.
function ns.ProcPoints(itemId, slotName, dps)
    local fact = GQCall("Data", "GetItemFact", itemId)
    local text = type(fact) == "table" and fact.proc
    if type(text) ~= "string" or text == "" then
        text = ns.procText[itemId]
    end
    local spec = SpecWeights()
    if not spec.classFile then
        return 0
    end
    local level = GQCall(nil, "GetEffectiveLevel") or UnitLevel("player")
    local facts = Catalog.Row(itemId)
    local effects = _G.GearQuest and _G.GearQuest.EffectScores
    local listed = type(effects) == "table" and effects[itemId]
    local pair
    if type(listed) == "table" then
        pair = listed[spec.classFile] and listed[spec.classFile][spec.base]
        if type(pair) ~= "table" then
            -- GearQuest a écarté cet effet pour cette spé.
            return 0
        end
    end
    local weight = EffectWeight(spec, slotName)
    local notHits
    if weight then
        local effectDps
        effectDps, notHits = ns.EffectDps(text, dps, facts and facts.spd)
        if effectDps then
            return effectDps * weight
        end
    end
    if pair then
        local before, after = pair[1] or 0, pair[2] or 0
        if notHits then
            -- Sorts ou soins, que GearQuest note au niveau 60 comme des coups de
            -- l'arme : sa note d'avant, sinon celle du niveau 60 sans ce poids.
            return before > 0 and before or after / math.max(spec.rawDps or 1, 1)
        elseif before == 0 then
            -- Objet de niveau 60 : GearQuest ne le note pas avant.
            return after
        end
        return level >= 60 and after or before
    end
    if type(text) ~= "string" or text == "" or notHits then
        return 0
    end
    local FAKE_ID = -1
    local _, _, _, equipLoc = getItemInfoInstant(itemId)
    local function score(proc)
        local job = {
            classFile = spec.classFile,
            specId = "GearAutopilot",
            record = { base = spec.base },
            weightsAt = function()
                return spec.weights, spec.dps, spec.dpsRanged, spec.speed
            end,
            stats = { [FAKE_ID] = { dps = dps, spd = facts and facts.spd } },
            bands = {},
        }
        GQCall("Custom", "Consume", job, {
            id = "GearAutopilot",
            itemId = FAKE_ID,
            slot = slotName,
            hand = equipLoc == "INVTYPE_2HWEAPON" and "two" or "one",
            classes = { [spec.classFile] = true },
            minLevel = level,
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

-- Le score d'un objet des listes de GearQuest, sans attendre que le jeu l'ait
-- chargé et sans lire son info-bulle : avec des centaines d'objets à comparer,
-- le jeu ralentirait. Sert à trier (Hours.lua) ; le score complet suit pour
-- les meilleurs. Gardé tant que les poids de la spé ne changent pas.
do
local quickCache, quickKey = {}, nil

local function WeightsKey()
    local spec = SpecWeights()
    local parts = { tostring(spec.classFile), tostring(spec.dps), tostring(spec.dpsRanged), tostring(spec.speed),
        tostring(GQCall(nil, "GetEffectiveLevel")) }
    for key, weight in pairs(spec.weights) do
        parts[#parts + 1] = key .. "=" .. tostring(weight)
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

function ns.QuickScoreReset()
    local key = WeightsKey()
    if key ~= quickKey then
        quickCache, quickKey = {}, key
    end
end

function ns.QuickScore(link, slotName)
    local key = slotName .. "|" .. link
    local score = quickCache[key]
    if score then
        return score
    end
    local itemId = tonumber(link:match("item:(%d+)"))
    if not Catalog.Row(itemId) then
        -- Absent du catalogue : les stats du jeu, quand l'objet est chargé.
        return Score(link, slotName)
    end
    ns.noTooltip = true
    local ok, value = pcall(CatalogScore, link, slotName, itemId)
    ns.noTooltip = nil
    if not ok then
        NoteError("QuickScore", value)
        value = nil
    end
    score = value or 0
    quickCache[key] = score
    return score
end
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
        return ns.QuestRules.Steps(steps)
    end
    if not entry.itemId or QuestDB() == nil then
        return nil
    end
    local cached = rewardStepsCache[entry.itemId]
    if cached == nil then
        local questId, name = RewardQuest(entry)
        cached = questId and ns.QuestRules.Steps({ { questId, name } }) or false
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

    -- Dans la fenêtre, c'est elle qui donne la couleur (Window.lua).
    local up, down, none, stop = "", "", "", ""
    if inTooltip then
        up, down, none, stop = "|cff20ff20", "|cffff4040", "|cffaaaaaa", "|r"
    end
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
            left = (row.points >= 0 and up or down) .. label .. stop
        elseif row.value >= 0 then
            left = up .. "+" .. amount .. " " .. label .. stop
        else
            left = down .. "-" .. amount .. " " .. label .. stop
        end
        local right
        if row.points >= 0.05 then
            right = up .. "+" .. FormatNumber(row.points) .. " pts" .. stop
        elseif row.points <= -0.05 then
            right = down .. "-" .. FormatNumber(-row.points) .. " pts" .. stop
        else
            right = none .. "0 pts" .. stop
        end
        lines[#lines + 1] = { left = left, right = right, points = row.points }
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
-- (ns.RareBossOdds : dans ns, Lua limite le fichier à 200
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
-- avant d'y entrer }. nil s'il n'y a rien à faire avant d'entrer (quêtes déjà
-- prises, faites, niveau ou réputation trop bas), ou journal trop ancien. Le
-- tri est fait par le journal lui-même.
function Journal.Route(key)
    local fdj = FDJ()
    if not (fdj and type(fdj.ToggleRoute) == "function" and type(fdj.IsRouteOn) == "function"
        and type(fdj.RouteTasks) == "function" and type(fdj.ROUTE_DUNGEONS) == "table") then
        return nil
    end
    local quests, seenQuests, before = {}, {}, false
    local faction = UnitFactionGroup("player")
    for _, wing in ipairs(Wings(fdj, key)) do
        local sides = fdj.ROUTE_DUNGEONS[wing]
        local tasks = type(sides) == "table" and sides[faction] and Safe(fdj.RouteTasks, wing)
        if type(tasks) == "table" then
            local byId = {}
            for _, task in ipairs(tasks) do
                byId[task.id] = task
            end
            -- Une étape à finir avant d'entrer, même sans quête à prendre.
            before = before or byId.entrance ~= nil and type(byId.entrance.after) == "table" and next(byId.entrance.after) ~= nil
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
    if not on and #quests == 0 and not before then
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

-- Le bouton qui lance ou arrête la route. button:SetRoute(donjon, route).
function Journal.CreateRouteButton(parent, name, make)
    local button = make(parent, name)
    function button:SetRoute(key, route)
        self.key, self.route = key, route
        self:SetShown(route ~= nil)
        if route then
            self:SetText(route.on and L["Stop the quest route"]
                or #route.quests > 0 and L["Start the quest route (%d)"]:format(#route.quests) or L["Start the quest route"])
        end
    end
    button:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        if self.key then
            Journal.ToggleRoute(self.key)
        end
    end)
    button:SetScript("OnEnter", function(self)
        self:OnHover(true)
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
            for i, title in ipairs(route.quests) do
                -- Une suite de même nom ne s'écrit qu'une fois.
                if title ~= route.quests[i - 1] then
                    GameTooltip:AddLine("- " .. title, 1, 1, 1, true)
                end
            end
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self:OnHover(false)
        GameTooltip:Hide()
    end)
    return button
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

function ns.AtlasLootReady()
    return AtlasLootRates() ~= nil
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

ns.DropRateOn = DropRateOn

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

local function MainDrop(entry)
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
    return pick or nil
end

function MainDropLine(entry)
    local pick = MainDrop(entry)
    return pick and L["Drop chance: %s (%s)"]:format(RateText(pick.rate), pick.name) or nil
end

-- Le même taux (en %), pour le gain par heure.
function ns.BestDropRate(entry)
    local pick = MainDrop(entry)
    return pick and pick.rate or nil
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

Reputation.FactionInfo = FactionInfo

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

ns.IsInstanceQuest = IsInstanceQuest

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

local function Region(value)
    return type(value) == "table" and value or nil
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

-- Fenêtre Métiers, sous son bouton : automatique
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
    panel:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, -48)
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    ns.Theme.Dress(panel)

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
        box.label:SetWidth(textWidth - 26 - math.max(0, x))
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

-- La fenêtre est dans Window.lua : voici ce qu'elle utilise d'ici.
ns.view = {
    state = state, StatDiffRows = StatDiffRows, DescriptionText = DescriptionText, MainDropLine = MainDropLine,
    BuildPath = BuildPath, IsTracked = IsTracked, PointArrow = PointArrow, OpenMapAt = OpenMapAt,
    ApplyPosition = ApplyPosition, SavePosition = SavePosition, ToggleProfessions = Prof.TogglePanel,
    -- Les points du passif de l'objet montré, s'ils sont comptés.
    ProcPart = function(result)
        local ok, parts = pcall(ItemParts, result.targetLink, result.slotName, result.entry.itemId)
        return ok and parts and parts.proc and parts.proc.points or nil
    end,
    StatsMissing = function()
        return Catalog.loaded == false
    end,
    OnShow = function()
        state.started = true
        state.index = 1
        state.infoRefreshes = 0
        SetGlow(false)
        -- Rien n'a changé depuis le dernier calcul : on montre son résultat.
        if state.signature == ns.Signature() and state.bags == ns.Hours.BagKey() and not state.waiting and not state.message and (state.results or state.job) then
            Render()
        else
            Refresh()
        end
    end,
}

local function BuildUI()
    UI = UI or ns.Window.Build()
    return UI
end

Render = function()
    ns.Window.Render()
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
    return result and result.key or nil
end

local function FillLauncherTooltip(tooltip)
    tooltip:AddLine("Gear Autopilot")
    local best = state.results and state.results[1]
    if best then
        tooltip:AddLine(L["Objective: %s (%s)"]:format(ns.HoursUI.Title(best), ns.HoursUI.RateText(best.rate)), 1, 0.82, 0)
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
        if best and not best.enchant then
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
        ldbObject.text = ns.HoursUI.RateText(best.rate)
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
        Print(L["New main objective: %s (%s)."]:format(
            (best.kind == "run" or best.enchant) and ns.HoursUI.Title(best) or ItemChatLink(best.entry, best.targetLink),
            ns.HoursUI.RateText(best.rate)))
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

-- Le niveau et l'expérience du joueur : s'ils n'ont pas bougé, ouvrir la
-- fenêtre ne relance pas le calcul. L'équipement, les prix, les quêtes et les
-- réglages le relancent déjà eux-mêmes. Au niveau maximum, l'expérience ne bouge
-- plus : la réputation et la sortie d'un donjon la remplacent (state.moves).
function ns.Signature()
    return ("%s:%s:%s:%s"):format(tostring(UnitLevel("player")), tostring(UnitXP and UnitXP("player")), state.moves or 0,
        ns.Enchants and ns.Enchants.Key() or "")
end

-- En combat, en donjon ou en raid : rien en arrière-plan.
local function Busy()
    return InCombatLockdown and InCombatLockdown() or IsInInstance and IsInInstance() or false
end

local function FinishRefresh(ok, results, pending)
    if not ok then
        NoteError("GearAutopilot:Hours", results)
        state.results, state.pending = {}, false
        state.message = L["The time estimate failed. Click the speech bubble at the top of the window to send the error to the author: the report is already written."]
        Render()
        ns.UpdateLauncherText()
        return
    end
    -- Garde l'objet affiché s'il est toujours dans la liste.
    local previous = not state.toFirst and state.results and state.results[state.index]
    state.results, state.pending, state.toFirst = results, pending, false
    state.bags = ns.Hours.BagKey()
    state.index = 1
    if previous then
        for i, result in ipairs(results) do
            if result.key == previous.key then
                state.index = i
                -- Dans un donjon, garde aussi l'objet choisi.
                for j, item in ipairs(result.items) do
                    if item.cand.targetLink == previous.targetLink then
                        ns.Hours.Select(result, j)
                        break
                    end
                end
                break
            end
        end
    end
    Render()
    ns.UpdateLauncherText()
    CheckNewObjective()
end

-- Rien n'est calculé avant la première ouverture de la fenêtre : se connecter
-- ou recharger l'interface ne ralentit pas le jeu, même en plein raid. Ensuite,
-- le calcul se fait par petits morceaux, et attend la fin du combat ou du donjon
-- si la fenêtre est fermée.
Refresh = function(attempt, chain)
    if not state.started then
        return
    end
    local shown = UI and UI:IsShown()
    if Busy() and not shown then
        state.job, state.waiting = nil, true
        return
    end
    state.waiting = false
    if not attempt then
        -- Nouveau calcul : les essais en attente d'un calcul précédent s'arrêtent.
        attempt = 1
        state.chain = (state.chain or 0) + 1
        chain = state.chain
    end
    local gq, err = GetGQ()
    if not gq then
        state.job = nil
        state.results, state.pending, state.message = {}, false, err
        Render()
        ns.UpdateLauncherText()
        return
    end
    state.message = nil
    state.signature = ns.Signature()
    if attempt == 1 then
        scoreCache = {}
        weightsCache = nil
    end
    ns.QuickScoreReset()

    local job = coroutine.create(ns.Hours.Evaluate)
    state.job = job
    local function Step()
        if state.job ~= job then
            return
        end
        -- Le premier calcul, que le joueur attend, va plus vite.
        ns.Hours.StartSlice(not state.results and 14 or 5)
        local ok, results, pending = coroutine.resume(job)
        if ok and coroutine.status(job) ~= "dead" then
            if not state.results then
                Render()
            end
            C_Timer.After(0, Step)
            return
        end
        state.job = nil
        FinishRefresh(ok, results, pending)
        if ok and pending and attempt < MAX_RETRIES then
            C_Timer.After(1.5, function()
                if chain == state.chain then
                    Refresh(attempt + 1, chain)
                end
            end)
        end
    end
    if state.results then
        Step()
    else
        -- D'abord afficher la fenêtre et son message, puis calculer.
        ns.Hours.progress = 0
        Render()
        -- Puis charger les deux gros modules, un par image, hors du calcul.
        C_Timer.After(0.05, function()
            if state.job ~= job then
                return
            end
            Catalog.Row(6948)
            C_Timer.After(0, function()
                if state.job == job then
                    ns.AtlasLootReady()
                    C_Timer.After(0, Step)
                end
            end)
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
local OTHER_ADDONS = { "Questie", "QuestieDB", "TomTom", "AtlasLootClassic", "ForeverDungeonJournal", "TradeSkillMaster",
    "Gearscore_Forever" }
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

-- Ouvert depuis un objet sans estimation : leur liste passe en premier.
local itemsFirst = false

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

    local function AddItems()
        local rows = {}
        for _, row in ipairs(ns.Hours.unknown or {}) do
            if not row.ask then
                local entry = row.cand.entry
                local fact = GQCall("Data", "GetItemFact", entry.itemId)
                rows[#rows + 1] = ("  %d %s (%s)"):format(entry.itemId, type(fact) == "table" and fact.name or ItemName(entry, row.cand.targetLink),
                    tostring(entry.questName or entry.npc or entry.zone or entry.sourceType))
            end
        end
        if #rows > 0 then
            Add(L["Items without a time estimate: %d"]:format(#rows))
            for _, text in ipairs(rows) do
                Add(text)
            end
        end
    end
    if itemsFirst then
        AddItems()
    end

    local best = state.results and state.results[1]
    if best and best.entry and best.entry.itemId then
        Add(L["Main objective: %s (item %d, %s, +%s pts)"]:format(ns.HoursUI.Title(best),
            best.entry.itemId, tostring(best.slotName), FormatNumber(best.gain or 0)) .. " – " .. ns.HoursUI.RateText(best.rate))
        local options = ns.Hours.Options()
        Add(("%s %s - %d%%%s - %d/%d/%d/%d min - %s"):format(L["Gold per hour:"], tostring(options.gold or "?"), options.share,
            options.solo and " (solo)" or "", options.dungeon, options.monastery, options.depths, options.quest, ns.Hours.BonusBG()))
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
    if not itemsFirst then
        AddItems()
    end

    -- Les étapes proposées et l'équipement final : de quoi juger les conseils.
    local steps = state.results or {}
    if #steps > 0 then
        Add(L["Steps: %d"]:format(#steps))
        for i, step in ipairs(steps) do
            local names = {}
            for j, item in ipairs(step.items) do
                if j > 4 then
                    names[#names + 1] = "+" .. (#step.items - 4)
                    break
                end
                names[#names + 1] = ("%s [%s] +%s"):format(step.enchant and ns.HoursUI.Title(step) or ItemName(item.cand.entry, item.cand.targetLink),
                    item.cand.slotName, FormatNumber(item.cand.gain))
            end
            local copper = step.kind == "single" and step.way and step.way.copper
            local worn = step.kind == "single" and step.items[1].cand.baseLinks[1]
            Add(("  %d. %s%s%s - %s - %s%s%s"):format(i, step.level and ("(%d) "):format(step.level) or "", step.kind == "run" and ns.HoursUI.Title(step) .. ": " or "", table.concat(names, ", "),
                ns.HoursUI.RateText(step.rate), ns.HoursUI.Duration(step.hours), copper and " - " .. ns.HoursUI.Gold(copper) or "",
                worn and " <- " .. (Suffix.WornName(worn) or "?") or ""))
        end
        local goal = ns.Hours.destination
        if goal then
            Add(L["Final gear: %s / %s points (%d%%)."]:format(FormatNumber(goal.now), FormatNumber(goal.goal),
                goal.goal > 0 and math.floor(goal.now / goal.goal * 100) or 0))
            for _, row in ipairs(goal.rows) do
                Add(("  %s: %s%s"):format(row.slotName, row.cand and ItemName(row.cand.entry, row.cand.targetLink)
                    .. (row.enchant and " + " .. ns.Enchants.ShortName(row.enchant) or "")
                    or row.link and Suffix.WornName(row.link) or "-", row.cand and " - " .. ns.HoursUI.Duration(row.hours) or " (=)"))
            end
            for id, text in pairs(ns.Enchants and ns.Enchants.unread or {}) do
                Add(("  Enchant %d ? %s"):format(id, text))
            end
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
    ns.Theme.Dress(frame)
    tinsert(UISpecialFrames, frame:GetName())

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

    local refresh = ns.Theme.Button(frame, L["Update the report"], { height = 24 }, function()
        ns.FillFeedback()
    end)
    refresh:SetPoint("BOTTOMLEFT", 14, 12)
    local done = ns.Theme.Button(frame, CLOSE or L["Close"], { height = 24, primary = true }, function()
        frame:Hide()
    end)
    done:SetPoint("BOTTOMRIGHT", -14, 12)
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

-- Ouvre la fenêtre (bulle de la fenêtre, panneau d'options, signalement d'un
-- objet sans estimation).
function ns.OpenFeedback(items)
    itemsFirst = items == true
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
    -- Trop de réglages pour la hauteur du panneau : ils défilent.
    local outer = CreateFrame("Frame", "GearAutopilotOptionsPanel")
    outer.name = "Gear Autopilot"
    local scroll = CreateFrame("ScrollFrame", "GearAutopilotOptionsScroll", outer, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    local panel = CreateFrame("Frame", nil, scroll)
    panel:SetSize(620, 900)
    scroll:SetScrollChild(panel)
    panel.boxes = {}

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    local version = getAddOnMetadata and getAddOnMetadata(ADDON_NAME, "Version")
    title:SetText(version and ("Gear Autopilot " .. version) or "Gear Autopilot")

    local intro = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetWidth(590)
    intro:SetJustifyH("LEFT")
    intro:SetText(L["Shows what to do next to improve your gear the fastest: the dungeon, purchase, battleground or quest that gives the most points per hour."])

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

    -- Gain par heure (HoursUI.lua)
    heading = Heading(panel, quests.note, -18, L["Points per hour"])
    local lastHours = ns.HoursUI.BuildOptions(panel, heading, OptionBox, Add)

    -- Affichage
    heading = Heading(panel, lastHours, -18, L["Display"])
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

    -- Add-ons recommandés (Recommended.lua)
    heading = Heading(panel, minimap.note, -18, L["Recommended add-ons"])
    local remind = Add(OptionBox(panel, heading, -6,
        L["Tell me at login when one is missing"],
        L["They make the estimates more precise: prices, drop chances, durations."],
        ns.Recommended.Reminding, ns.Recommended.SetReminding))
    local seeList = PanelButton(panel, L["See the list"], 190, function()
        CloseGameOptions()
        ns.Recommended.Open()
    end)
    seeList:SetPoint("TOPLEFT", remind.note, "BOTTOMLEFT", 0, -6)

    -- Fenêtre
    heading = Heading(panel, seeList, -18, L["Window"])
    heading:SetPoint("TOPLEFT", seeList, "BOTTOMLEFT", -30, -18)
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
    outer:SetScript("OnShow", function()
        for _, box in ipairs(panel.boxes) do
            box:SetChecked(box.get() and true or false)
        end
        panel.RefreshHours()
        local top, bottom = panel:GetTop(), feedbackNote:GetBottom()
        if top and bottom then
            panel:SetHeight(math.max(1, top - bottom + 20))
        end
    end)
    return outer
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
    else
        ShowHelp()
    end
end

---------------------------------------------------------------------------
-- Événements
---------------------------------------------------------------------------

-- Ce que les autres fichiers de l'add-on utilisent (Hours.lua, HoursUI.lua,
-- Recommended.lua, chargés après celui-ci).
ns.core = {
    ADDON_NAME = ADDON_NAME, DB = DB, GQCall = GQCall, HasGQ = HasGQ, Safe = Safe, TL = TL, Print = Print,
    FormatNumber = FormatNumber, Suffix = Suffix, TargetLink = TargetLink, IsCached = IsCached,
    Score = Score, QuickScore = ns.QuickScore, ItemName = ItemName, SlotLabel = SlotLabel, SlotEntries = SlotEntries,
    IsRemoved = IsRemoved, IsWorn = IsWorn, IsTwoHand = IsTwoHand, HandsFor = HandsFor, UsesDualWield = UsesDualWield,
    Prof = Prof, ChainSteps = ChainSteps, ChainTooHigh = ChainTooHigh, IsQuestDone = IsQuestDone,
    QuestLogIndex = QuestLogIndex, JournalDungeon = JournalDungeon, QuestObjective = ObjectiveInfo,
    AtlasLootReady = ns.AtlasLootReady, DropRateOn = ns.DropRateOn, BestDropRate = ns.BestDropRate,
    getItemInfoInstant = getItemInfoInstant, 
    OpenInGearQuest = OpenInGearQuest,
    Refresh = function()
        Refresh()
    end,
    -- Un réglage qui change le classement : retour au meilleur objectif.
    RefreshFromFirst = function()
        state.toFirst = true
        Refresh()
    end,
    Render = function()
        Render()
    end,
    DarkPanel = ns.Theme.Dress,
}

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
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
        -- Un enchantement posé sur un objet porté : ses composants quittent les
        -- sacs, l'équipement, lui, ne change pas.
        if event == "BAG_UPDATE_DELAYED" and ns.Enchants and UI and UI:IsShown() then
            local key = ns.Enchants.Key()
            if state.enchants and state.enchants ~= key then
                ScheduleRefresh(1)
            end
            state.enchants = key
        end
        -- Un objet utile vient d'arriver dans les sacs (achat, butin, quête).
        if event == "BAG_UPDATE_DELAYED" and UI and UI:IsShown() and state.bags and state.bags ~= ns.Hours.BagKey() then
            ScheduleRefresh(1)
        end
        if event == "UPDATE_FACTION" and ns.Hours.UntilLevel(60) == 0 then
            state.moves = (state.moves or 0) + 1
        end
        -- Une quête rendue raccourcit sa suite, et peut finir sa partie hors
        -- donjon : l'objet n'a plus à attendre (ns.OutdoorChainQuest).
        if event == "QUEST_TURNED_IN" then
            ScheduleRefresh(2)
        end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" then
        local inside = IsInInstance and IsInInstance() or false
        if state.inside and not inside and ns.Hours.UntilLevel(60) == 0 then
            state.moves = (state.moves or 0) + 1
        end
        state.inside = inside
        -- Fin du combat, ou sortie de donjon : le calcul remis à plus tard.
        if state.waiting then
            ScheduleRefresh(3)
        end
        return
    end
    if event ~= "GET_ITEM_INFO_RECEIVED" then
        state.infoRefreshes = 0
    end
    if event == "PLAYER_LOGIN" then
        ns.SetupLauncher()
        ns.HookTooltips()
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
        if (state.pending or state.incomplete or ns.Hours.scoreMissing) and state.infoRefreshes < MAX_INFO_REFRESHES then
            state.infoRefreshes = state.infoRefreshes + 1
            ScheduleRefresh(1.5)
        end
    else
        ScheduleRefresh(2)
    end
end)

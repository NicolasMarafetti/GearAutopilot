-- Gear Autopilot : le gain par heure.
-- Pour chaque objet utile des listes de GearQuest, le temps qu'il demande,
-- selon sa source (donjon, hôtel des ventes, réputation, JcJ, quête...). Les
-- objets d'un même donjon sont comptés ensemble : c'est l'activité qui est
-- conseillée, pas l'objet. Une source sans règle donne un objet « sans
-- estimation », jamais un chiffre inventé.
-- Fichier à part : GearAutopilot.lua est proche des 200 variables locales.
-- Les fonctions communes viennent de ns.core (fin de GearAutopilot.lua).

local _, ns = ...
local L = ns.L
local core = ns.core
local DB, GQCall, HasGQ, Safe = core.DB, core.GQCall, core.HasGQ, core.Safe

local Hours = {}
ns.Hours = Hours

local COPPER_PER_GOLD = 10000
local WEEK = 7 * 24 * 3600

---------------------------------------------------------------------------
-- Réglages (tous dans le panneau d'options)
---------------------------------------------------------------------------

local DEFAULTS = {
    share = 50,       -- part du butin en donjon, en %
    solo = false,     -- donjons faits seul
    dungeon = 60,     -- durée d'un donjon jamais fait, en minutes
    monastery = 20,   -- idem pour une aile du Monastère écarlate
    depths = 180,     -- idem pour Blackrock Depths
    quest = 15,       -- une quête en extérieur, en minutes
    week = 20,        -- heures de jeu par semaine, pour l'attente des raids
    bonus = "auto",   -- semaine bonus JcJ : auto, wsg, ab ou dsi
}
Hours.DEFAULTS = DEFAULTS

-- Le calcul tourne dans une coroutine, par petits morceaux : le jeu continue
-- pendant ce temps. Pause() rend la main quand le morceau a assez duré. Ne pas
-- l'appeler sous un pcall ni dans un tri : Lua 5.1 ne sait pas y rendre la main.
local sliceStart, sliceBudget = 0, 8

function Hours.StartSlice(budget)
    sliceStart, sliceBudget = debugprofilestop and debugprofilestop() or 0, budget
end

local function Pause()
    if coroutine.running() and debugprofilestop and debugprofilestop() - sliceStart > sliceBudget then
        coroutine.yield()
    end
end

-- gold (or par heure) n'a pas de valeur par défaut : le joueur la donne.
function Hours.Options()
    local db = DB()
    if type(db.hours) ~= "table" then
        db.hours = {}
    end
    local options = db.hours
    for key, value in pairs(DEFAULTS) do
        if type(options[key]) ~= type(value) then
            options[key] = value
        end
    end
    for _, key in ipairs({ "prices", "absent", "runs", "matches", "purse" }) do
        if type(options[key]) ~= "table" then
            options[key] = {}
        end
    end
    -- Ancienne mesure de l'expérience du joueur, abandonnée.
    options.xp = nil
    return options
end

local function GoldPerHour()
    local gold = Hours.Options().gold
    return type(gold) == "number" and gold > 0 and gold or nil
end
Hours.GoldPerHour = GoldPerHour

-- L'or à dépenser, en cuivre, propre à chaque personnage. Sans valeur saisie :
-- l'or en poche. Le joueur peut compter l'or d'un autre personnage. Le temps
-- d'un achat reste toujours son prix divisé par l'or par heure.
local function PurseKey()
    return UnitGUID and UnitGUID("player") or "?"
end

function Hours.Purse()
    local typed = Hours.Options().purse[PurseKey()]
    return typed or GetMoney and tonumber(GetMoney()) or 0, typed ~= nil
end

function Hours.SetPurse(gold)
    Hours.Options().purse[PurseKey()] = gold and math.floor(gold * COPPER_PER_GOLD + 0.5) or nil
end

-- L'or dépensé baisse la valeur saisie. L'or reçu ne la monte pas : il vient
-- souvent du personnage déjà compté dedans.
do
    local money
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_MONEY")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:SetScript("OnEvent", function()
        local now = GetMoney and tonumber(GetMoney()) or 0
        local purse = Hours.Options().purse
        local typed = purse[PurseKey()]
        if money and typed and now < money then
            purse[PurseKey()] = math.max(0, typed - (money - now))
        end
        money = now
    end)
end

local function Now()
    return (GetServerTime and GetServerTime()) or time()
end

-- Une valeur que le jeu cache (en champ de bataille) ne se lit pas.
local function Known(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return value
end

---------------------------------------------------------------------------
-- Le temps avant les prochains niveaux
---------------------------------------------------------------------------

local MAX_LEVEL = 60
-- Heures de jeu qui restent avant le niveau 60, au début de chaque niveau.
-- Médiane de vrais joueurs de WoW Forever, suivis par Icy Veins du 4 novembre
-- au 2 décembre 2026. Fixe : ce que fait le joueur varie trop d'un jour à
-- l'autre (hôtel des ventes, pauses...).
local HOURS_LEFT = {
    177, 177, 177, 176, 176, 176, 175, 175, 174, 173, 173, 172, 171, 169, 168, 166, 165, 163, 161, 160,
    157, 155, 153, 150, 148, 146, 143, 140, 138, 135, 132, 129, 126, 122, 119, 114, 110, 107, 102, 98,
    94, 90, 85, 81, 77, 72, 68, 63, 58, 53, 47, 42, 37, 31, 26, 20, 15, 10, 5, 0,
}

-- Les heures de jeu avant ce niveau, selon le niveau et la barre d'expérience
-- du joueur. 0 : déjà atteint.
function Hours.UntilLevel(target)
    local level = math.max(1, math.min(UnitLevel("player") or MAX_LEVEL, MAX_LEVEL))
    target = math.min(target, MAX_LEVEL)
    if target <= level then
        return 0
    end
    local xpMax = UnitXPMax and tonumber(UnitXPMax("player")) or 0
    local done = xpMax > 0 and UnitXP and (tonumber(UnitXP("player")) or 0) / xpMax or 0
    local left = HOURS_LEFT[level] - math.min(1, done) * (HOURS_LEFT[level] - HOURS_LEFT[level + 1])
    return math.max(0, left - HOURS_LEFT[target])
end

---------------------------------------------------------------------------
-- Donjons et raids
---------------------------------------------------------------------------

-- Les noms sont ceux de Dungeon Journal, ailes comprises. Les raids : durée
-- (minutes) et part du butin (1 joueur intéressé sur 3, 5 ou 10). gearScore : pas
-- proposé avant ce score. Le jeu n'en demande aucun : 750 est le conseil d'une
-- étude de Timesaver (décembre 2026) pour un premier raid. Onyxia, un seul boss,
-- est plus accessible : 700, le score médian avant tout raid.
local RAIDS = {
    ["Barrow Deeps"] = { minutes = 180, share = 1 / 3, gearScore = 750 },
    ["Hyjal Summit"] = { minutes = 180, share = 1 / 5, gearScore = 750 },
    ["Onyxia's Lair"] = { minutes = 60, share = 1 / 10, gearScore = 700 },
}

-- GearQuest range toutes les ailes sous un seul nom.
local WINGS = {
    ["Dire Maul"] = { "Dire Maul: East", "Dire Maul: West", "Dire Maul: North" },
    ["Blackrock Spire"] = { "Lower Blackrock Spire", "Upper Blackrock Spire" },
    ["Scarlet Monastery"] = {
        "Scarlet Monastery: Graveyard", "Scarlet Monastery: Library",
        "Scarlet Monastery: Armory", "Scarlet Monastery: Cathedral",
    },
    ["Stratholme"] = { "Stratholme: Living", "Stratholme: Undead" },
}

local PLAIN = {
    "Hall of Thanes", "Ragefire Chasm", "Ruins of Lordaeron", "The Deadmines", "Wailing Caverns",
    "Shadowfang Keep", "The Stockade", "Blackfathom Deeps", "Gnomeregan", "Razorfen Kraul",
    "City of Dalaran", "Excavation Site", "Razorfen Downs", "Uldaman", "Zul'Farrak", "Maraudon",
    "Sunken Temple", "Scholomance", "Blackrock Depths", "The Drowned City", "Krol'dok Stronghold",
    "Alcaz Prison", "Blackmaw Hold", "Shaper's Terrace",
}

local INSTANCE = {}
for _, name in ipairs(PLAIN) do
    INSTANCE[name] = true
end
for name in pairs(RAIDS) do
    INSTANCE[name] = true
end
local WING_OF = {}
for zone, wings in pairs(WINGS) do
    for _, wing in ipairs(wings) do
        INSTANCE[wing] = true
        WING_OF[wing] = zone
    end
end

local ALIAS = {
    ["Excavation Site: Wetlands"] = "Excavation Site",
    ["Mount Hyjal"] = "Hyjal Summit",
    ["Onyxia"] = "Onyxia's Lair",
}

-- Dans quelle aile est chaque boss ou monstre (noms anglais, en minuscules).
local NPC_WING = {}
for wing, names in pairs({
    ["Dire Maul: East"] = "pusillin|zevrim thornhoof|hydrospawn|lethtendris|pimgib|alzzin the wildshaper|isalien|"
        .. "warpwood treant|warpwood guardian|warpwood tangler|warpwood stomper|warpwood crusher|whip lasher|phase lasher|fel lash|"
        .. "wildspawn imp|wildspawn satyr|wildspawn rogue|wildspawn trickster|wildspawn betrayer|wildspawn felsworn|"
        .. "wildspawn shadowstalker|wildspawn hellcaller",
    ["Dire Maul: West"] = "tendris warpwood|illyanna ravenoak|ferra|magister kalendris|tsu'zee|immol'thar|prince tortheldrin|"
        .. "lord hel'nurath|petrified treant|ironbark protector|eldreth seether|eldreth sorcerer|eldreth apparition|"
        .. "eldreth spirit|eldreth spectre|eldreth phantasm|arcane aberration|arcane torrent|mana remnant|residual monstrosity",
    ["Dire Maul: North"] = "guard mol'dar|guard slip'kik|guard fengus|stomper kreeg|captain kromcrush|cho'rush the observer|"
        .. "king gordok|knot thimblejack's cache|gordok brute|gordok mage-lord|gordok captain|gordok warlock|gordok reaver|gordok mastiff",
    ["Lower Blackrock Spire"] = "highlord omokk|shadow hunter vosh'gajin|war master voone|mor grayhoof|mother smolderweb|"
        .. "crystal fang|urok doomhowl|quartermaster zigris|halycon|gizrul the slavener|overlord wyrmthalak|bannok grimaxe|"
        .. "ghok bashguud|spirestone butcher|spirestone lord magus|spirestone battle lord|burning felguard|smolderthorn witch doctor",
    ["Upper Blackrock Spire"] = "pyroguard emberseer|solakar flamewreath|jed runewatcher|goraluk anvilcrack|gyth|"
        .. "warchief rend blackhand|the beast|general drakkisath|lord valthalak|blackhand iron guard|blackhand assassin",
    ["Scarlet Monastery: Graveyard"] = "interrogator vishas|bloodmage thalnos|ironspine|fallen champion|azshir the sleepless",
    ["Scarlet Monastery: Library"] = "houndmaster loksey|arcanist doan|scarlet gallant|scarlet beastmaster|scarlet diviner|scarlet adept",
    ["Scarlet Monastery: Armory"] = "herod|scarlet myrmidon|scarlet protector|scarlet defender|scarlet guardsman|scarlet evoker",
    ["Scarlet Monastery: Cathedral"] = "high inquisitor fairbanks|scarlet commander mograine|high inquisitor whitemane|"
        .. "scarlet champion|scarlet centurion|scarlet wizard|scarlet abbot",
    ["Stratholme: Living"] = "postmaster malown|skul|hearthsinger forresten|timmy the cruel|the unforgiven|malor the zealous|"
        .. "cannon master willey|crimson hammersmith|archivist galford|grand crusader dathrohan|balnazzar|the great fras siabi|"
        .. "fras siabi|ezra grimm|jarien|sothos|crimson monk|crimson gallant|spectral citizen",
    ["Stratholme: Undead"] = "magistrate barthilas|stonespine|baroness anastari|black guard swordsmith|nerub'enkan|"
        .. "maleki the pallid|ramstein the gorger|baron rivendare|patchwork horror",
}) do
    for name in names:gmatch("[^|]+") do
        NPC_WING[name] = wing
    end
end

-- Les boss de Barrow Deeps derrière la porte verrouillée.
local LOCKED_BOSSES = { "ravus", "darlissa", "del'lynar", "darkhallow", "umbrinoth" }

-- Un nom de donjon (GearQuest, Dungeon Journal, langue du jeu) -> le nôtre.
-- Pour un donjon à ailes sans l'aile : nil, et le nom du donjon.
local function InstanceKey(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    name = ALIAS[name] or name
    if INSTANCE[name] then
        return name
    end
    if WINGS[name] then
        return nil, name
    end
    local key = ns.Journal.Key(name)
    key = key and (ALIAS[key] or key)
    if key and INSTANCE[key] then
        return key
    end
    return nil
end
Hours.InstanceKey = InstanceKey

function Hours.IsRaid(key)
    return RAIDS[key] ~= nil
end

local WING_LABEL = {
    ["East"] = "East", ["West"] = "West", ["North"] = "North",
    ["Graveyard"] = "Graveyard", ["Library"] = "Library", ["Armory"] = "Armory", ["Cathedral"] = "Cathedral",
    ["Living"] = "Living side", ["Undead"] = "Undead side",
}

-- Le nom affiché : celui de Dungeon Journal, sinon celui de GearQuest.
function Hours.InstanceName(key)
    local journal = ns.Journal.Key(key)
    local name = journal and ns.Journal.Name(journal)
    if type(name) == "string" and name ~= "" then
        return name
    end
    local zone, wing = key:match("^(.-): (.+)$")
    if zone and WING_LABEL[wing] then
        return L["%s: %s"]:format(core.TL(zone), L[WING_LABEL[wing]])
    end
    if WING_OF[key] then
        return L[key]
    end
    return core.TL(key)
end

---------------------------------------------------------------------------
-- Durées : la médiane des runs finis dans Dungeon Journal, plus la formation
-- du groupe, sinon la valeur des options. Le journal est par personnage : on
-- garde une copie commune au compte.
---------------------------------------------------------------------------

local GROUP_MINUTES = 10
local MAX_RUNS = 15

local function RunMinutes(run)
    if type(run) ~= "table" or not run.completed then
        return nil
    end
    local start = tonumber(run.startedAt) or tonumber(run.firstTrash) or tonumber(run.firstKill)
    local stop = tonumber(run.finalKill) or tonumber(run.lastBoss)
    if start and stop and stop < start then
        start = tonumber(run.firstKill)
    end
    if not start or not stop or stop <= start then
        return nil
    end
    local minutes = (stop - start) / 60
    -- Moins de 3 minutes ou plus de 6 heures : pas un vrai run.
    if minutes < 3 or minutes > 360 then
        return nil
    end
    return minutes, start
end

function Hours.CopyRuns()
    local fdj = _G.ForeverDungeonJournal_NS
    local log = type(fdj) == "table" and fdj.RunLog
    local runs = type(log) == "table" and Safe(log.Runs)
    if type(runs) ~= "table" then
        return
    end
    local kept = Hours.Options().runs
    for _, run in ipairs(runs) do
        local minutes, start = RunMinutes(run)
        local key = minutes and InstanceKey(run.dungeon)
        if key then
            local list = kept[key]
            if type(list) ~= "table" then
                list = {}
                kept[key] = list
            end
            local known = false
            for _, row in ipairs(list) do
                known = known or row[1] == start
            end
            if not known then
                list[#list + 1] = { start, math.floor(minutes + 0.5) }
                table.sort(list, function(a, b)
                    return a[1] > b[1]
                end)
                list[MAX_RUNS + 1] = nil
            end
        end
    end
end

local function Median(values)
    table.sort(values)
    local n = #values
    if n % 2 == 1 then
        return values[(n + 1) / 2]
    end
    return (values[n / 2] + values[n / 2 + 1]) / 2
end

-- Durée d'un run en heures, et le nombre de runs mesurés (0 : par défaut).
function Hours.RunHours(key)
    local options = Hours.Options()
    local list = options.runs[key]
    if type(list) == "table" and #list > 0 then
        local minutes = {}
        for _, row in ipairs(list) do
            minutes[#minutes + 1] = row[2]
        end
        return (Median(minutes) + GROUP_MINUTES) / 60, #list
    end
    if RAIDS[key] then
        return RAIDS[key].minutes / 60, 0
    end
    if WING_OF[key] == "Scarlet Monastery" then
        return options.monastery / 60, 0
    end
    if key == "Blackrock Depths" then
        return options.depths / 60, 0
    end
    return options.dungeon / 60, 0
end

function Hours.Share(key)
    if RAIDS[key] then
        return RAIDS[key].share
    end
    local options = Hours.Options()
    return options.solo and 1 or options.share / 100
end

-- Raid déjà fini cette semaine : le jeu donne son nom dans sa langue.
local function Plain(text)
    return (text:lower():gsub("[%s%p]", ""))
end

local function RaidDone(key)
    if not RAIDS[key] or type(GetNumSavedInstances) ~= "function" then
        return false
    end
    local names = { [Plain(key)] = true, [Plain(core.TL(key))] = true, [Plain(Hours.InstanceName(key))] = true }
    for i = 1, tonumber((Safe(GetNumSavedInstances))) or 0 do
        local ok, name, _, reset, _, locked, _, _, _, _, _, total, progress = pcall(GetSavedInstanceInfo, i)
        if ok and locked and type(name) == "string" and names[Plain(name)] and (tonumber(reset) or 0) > 0 then
            -- Commencé sans être fini : il reste du butin à prendre.
            if type(total) == "number" and type(progress) == "number" and total > 0 then
                return progress >= total
            end
            return true
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Le GearScore du joueur, donné par l'add-on GearScore Forever (optionnel). Il
-- n'a pas de fonction pour les autres add-ons : on lit la ligne qu'il ajoute à
-- l'info-bulle du joueur, ouverte et refermée avant que l'écran soit dessiné.
---------------------------------------------------------------------------

do
local ADDON = "Gearscore_Forever"
-- late : l'info-bulle servait au joueur, le score est à relire.
local score, late, reading, hooked

local function Installed()
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    return type(loaded) == "function" and Safe(loaded, ADDON) and true or false
end

local function ReadScore()
    local tooltip = GameTooltip
    if tooltip:IsShown() then
        late = true
        return
    end
    late, reading = false, true
    -- La ligne peut être décochée dans ses options : remise juste pour lire.
    local db = _G.GearscoreForeverDB
    local shown = type(db) == "table" and db.showUnitTooltip
    if shown == false then
        db.showUnitTooltip = true
    end
    tooltip:SetOwner(UIParent, "ANCHOR_NONE")
    pcall(tooltip.SetUnit, tooltip, "player")
    local line = tooltip.gsfScoreLine and _G["GameTooltipTextLeft" .. tooltip.gsfScoreLine]
    local text = line and Known(line:GetText())
    tooltip:Hide()
    if shown == false then
        db.showUnitTooltip = false
    end
    reading = false
    score = type(text) == "string" and tonumber(text:match("GearScore%s*:%s*(%d+)")) or score
end

local function Open(raid)
    return not raid.gearScore or not Installed() or score ~= nil and score >= raid.gearScore
end

-- Lu une fois par calcul. Sans GearScore Forever, aucun raid n'est fermé.
local closed = {}
function Hours.ReadGearScore()
    Hours.scoreMissing = false
    if Installed() then
        if not hooked then
            hooked = true
            GameTooltip:HookScript("OnHide", function()
                if not late or reading then
                    return
                end
                C_Timer.After(0, function()
                    if not late then
                        return
                    end
                    ReadScore()
                    for key, raid in pairs(RAIDS) do
                        if Open(raid) == (closed[key] or false) then
                            core.Refresh()
                            return
                        end
                    end
                end)
            end)
        end
        ReadScore()
        -- Un objet porté pas encore chargé manque au total : à refaire.
        for slot = 1, 18 do
            local itemId = GetInventoryItemID("player", slot)
            if itemId and not core.IsCached(itemId) then
                Hours.scoreMissing = true
            end
        end
    end
    closed = {}
    for key, raid in pairs(RAIDS) do
        closed[key] = not Open(raid) or nil
    end
end

-- Les façons d'avoir un objet, sans celles qui passent par un raid fermé.
-- « locked » : il en existe une, l'objet n'est donc pas « sans estimation ».
function Hours.OpenWays(ways)
    if not ways or not next(closed) then
        return ways
    end
    local open, locked = {}, false
    for _, way in ipairs(ways) do
        local shut = way.kind == "run" and closed[way.key]
        for key in pairs(way.instances or {}) do
            shut = shut or closed[key]
        end
        -- Une réputation qui se gagne dans le raid.
        for _, step in ipairs(way.steps or {}) do
            local known = step.need and step.need.known
            shut = shut or known and known.raid and closed[known.raid]
        end
        if shut then
            locked = true
        else
            open[#open + 1] = way
        end
    end
    if locked then
        open[#open + 1] = { kind = "locked" }
    end
    return open
end
end

---------------------------------------------------------------------------
-- Tables d'AtlasLoot : dans quels donjons et sur quels boss tombe un objet.
---------------------------------------------------------------------------

local ATLAS_MODULE = "AtlasLootClassic_DungeonsAndRaids"
local ATLAS_KEYS = {
    Ragefire = "Ragefire Chasm", WailingCaverns = "Wailing Caverns", TheDeadmines = "The Deadmines",
    ShadowfangKeep = "Shadowfang Keep", BlackfathomDeeps = "Blackfathom Deeps", TheStockade = "The Stockade",
    Gnomeregan = "Gnomeregan", RazorfenKraul = "Razorfen Kraul", RazorfenDowns = "Razorfen Downs",
    ScarletMonasteryGraveyard = "Scarlet Monastery: Graveyard", ScarletMonasteryLibrary = "Scarlet Monastery: Library",
    ScarletMonasteryArmory = "Scarlet Monastery: Armory", ScarletMonasteryCathedral = "Scarlet Monastery: Cathedral",
    Uldaman = "Uldaman", ["Zul'Farrak"] = "Zul'Farrak", Maraudon = "Maraudon",
    ["TheTempleOfAtal'Hakkar"] = "Sunken Temple", BlackrockDepths = "Blackrock Depths",
    LowerBlackrockSpire = "Lower Blackrock Spire", UpperBlackrockSpire = "Upper Blackrock Spire",
    DireMaulEast = "Dire Maul: East", DireMaulWest = "Dire Maul: West", DireMaulNorth = "Dire Maul: North",
    Scholomance = "Scholomance", TheHallOfThanes = "Hall of Thanes", TheRuinsOfLordaeron = "Ruins of Lordaeron",
    ExcavationSiteWetlands = "Excavation Site", TheCityOfDalaran = "City of Dalaran", TheDrownedCity = "The Drowned City",
    TheKrolDokStronghold = "Krol'dok Stronghold", TheAlcazPrison = "Alcaz Prison", TheBlackmawHold = "Blackmaw Hold",
    ShapersTerrace = "Shaper's Terrace", MountHyjal = "Hyjal Summit", BarrowDeepsRaid = "Barrow Deeps",
    OnyxiasLairNew = "Onyxia's Lair",
    -- Une seule table pour les deux côtés : l'aile vient du nom du boss.
    Stratholme = "Stratholme",
}

-- Boss de l'invasion du Fléau : absents du donjon en temps normal.
local EVENT_BOSS = {
    [14682] = true, [14684] = true, [14686] = true, [14690] = true, [14693] = true, [14695] = true,
}

local atlasIndex

local function NpcIds(value)
    if type(value) == "number" then
        return { value }
    end
    return type(value) == "table" and value or {}
end

-- itemId -> liste de { key = donjon, npcs = ids, size = nombre d'objets }.
local function AtlasIndex()
    if atlasIndex then
        return atlasIndex
    end
    -- Demande à AtlasLoot de charger ses tables, comme pour les taux.
    core.AtlasLootReady()
    local al = _G.AtlasLoot
    local storage = type(al) == "table" and type(al.ItemDB) == "table" and type(al.ItemDB.Storage) == "table"
        and al.ItemDB.Storage[ATLAS_MODULE]
    if type(storage) ~= "table" then
        return {}
    end
    local index = {}
    local found = false
    for content, instance in pairs(ATLAS_KEYS) do
        local data = rawget(storage, content)
        for _, boss in pairs(type(data) == "table" and type(data.items) == "table" and data.items or {}) do
            if type(boss) == "table" and not boss.IgnoreAsSource and not EVENT_BOSS[boss.npcID]
                and not (type(boss.name) == "string" and boss.name:find("Quest", 1, true)) then
                local npcs = NpcIds(boss.npcID)
                -- Liste annexe sans boss : un coffre, ou les monstres ordinaires.
                local loose = boss.ExtraList and #npcs == 0 and not boss.ObjectID
                local key = instance
                if instance == "Stratholme" then
                    local name = type(boss.name) == "string" and boss.name:lower()
                    key = name and NPC_WING[name] or "Stratholme"
                end
                for difficulty, rows in pairs(boss) do
                    if type(difficulty) == "number" and type(rows) == "table" then
                        local ids = {}
                        for _, row in pairs(rows) do
                            if type(row) == "table" and type(row[2]) == "number" then
                                ids[row[2]] = true
                            end
                        end
                        local size = 0
                        for _ in pairs(ids) do
                            size = size + 1
                        end
                        for itemId in pairs(ids) do
                            found = true
                            index[itemId] = index[itemId] or {}
                            table.insert(index[itemId], { key = key, npcs = npcs, size = size, loose = loose })
                        end
                    end
                end
            end
        end
    end
    if found then
        atlasIndex = index
    end
    return index
end

---------------------------------------------------------------------------
-- Taux de drop
---------------------------------------------------------------------------

-- Ce que laisse tomber un monstre selon GearQuest : taux connu de l'objet (en
-- %, ou nil), et nombre d'objets de sa liste de boss.
local function MobDrop(npc, itemId)
    local drops = _G.GearQuest and _G.GearQuest.Data and _G.GearQuest.Data.mobDrops
    local rows = type(drops) == "table" and type(npc) == "string" and drops[npc:lower()]
    if type(rows) ~= "table" then
        return nil, 0
    end
    local chance, size = nil, 0
    for _, row in ipairs(rows) do
        if type(row) == "table" then
            if row[3] == "b" or row[3] == "r" then
                size = size + 1
            end
            -- 100 % : une valeur de remplissage (toute la liste d'un boss l'a).
            if row[1] == itemId and type(row[2]) == "number" and row[2] > 0 and row[2] < 99 then
                chance = row[2]
            end
        end
    end
    return chance, size
end

local BOSS_TOTAL = 0.85       -- chance qu'un boss de donjon laisse un objet de sa liste
local RAID_CHANCE = 0.10
local RAID_BEST_CHANCE = 0.03 -- objets de raid de niveau 75
local TRASH_CHANCE = 0.01     -- monstres ordinaires, par run
local RARE_CHANCE = { [2] = 0.5, [3] = 0.3 } -- monstre rare en extérieur, par qualité

-- La récompense d'une quête que commence la tête d'un boss. La tête tombe à
-- chaque fois : seule compte la part du butin.
local function FromHead(entry)
    return entry.questName and type(entry.instructions) == "string"
        and entry.instructions:find("drops the Head of .- and it starts the quest") ~= nil
end

-- La chance que l'objet tombe pendant un run de ce donjon (0 à 1), et si elle
-- vient d'un relevé. nil : on ne sait pas.
local function RunChance(entry, fact, key, bosses)
    local itemId = entry.itemId
    local source = entry.sourceType
    if FromHead(entry) then
        return 1, true
    end
    -- 1) Un relevé : AtlasLoot (boss par boss), sinon GearQuest.
    local miss, known = 1, false
    local seen = {}
    for _, boss in ipairs(bosses) do
        for _, npc in ipairs(boss.npcs) do
            local rate = not seen[npc] and core.DropRateOn(npc, itemId)
            seen[npc] = true
            if rate then
                miss, known = miss * (1 - math.min(rate, 100) / 100), true
            end
        end
    end
    if known then
        return 1 - miss, true
    end
    local chance, mobSize = MobDrop(entry.npc, itemId)
    if chance and source ~= "raid_trash" then
        return math.min(chance, 100) / 100, true
    end
    if source == "boss_drop" then
        local best = core.BestDropRate(entry)
        if best then
            return math.min(best, 100) / 100, true
        end
    end
    -- 2) Raid.
    if RAIDS[key] then
        local level = type(fact) == "table" and tonumber(fact.ilvl) or 0
        return level >= 75 and RAID_BEST_CHANCE or RAID_CHANCE, false
    end
    -- 4) Monstres ordinaires d'un donjon.
    if source == "raid_trash" then
        return TRASH_CHANCE, false
    end
    -- 3) Boss (ou coffre) de donjon : les objets de sa liste se partagent.
    local size = mobSize
    local chest = source == "object_drop" or source == "container"
    for _, boss in ipairs(bosses) do
        if chest or not boss.loose then
            size = math.max(size, boss.size)
        end
    end
    if size > 0 then
        return BOSS_TOTAL / size, false
    end
    return nil
end

-- Les donjons où tombe l'objet : { [donjon] = liste de boss d'AtlasLoot }.
-- Deuxième retour : true si le donjon est connu, mais pas l'aile.
local function InstancesOf(entry)
    local found, any = {}, false
    local function add(key, boss)
        if key and INSTANCE[key] then
            found[key] = found[key] or {}
            any = true
            if boss then
                table.insert(found[key], boss)
            end
        end
    end
    for _, boss in ipairs(AtlasIndex()[entry.itemId] or {}) do
        add(boss.key, boss)
    end
    local npcWing = type(entry.npc) == "string" and NPC_WING[entry.npc:lower()]
    if npcWing and (WING_OF[npcWing] == entry.zone or not entry.zone or entry.npc == "Mor Grayhoof") then
        add(npcWing)
    end
    if any then
        return found, false
    end
    local key, winged = InstanceKey(entry.zone)
    if key then
        add(key)
    elseif entry.sourceType ~= "rare_npc" or winged then
        if not winged then
            key, winged = InstanceKey(GQCall("Log", "BossDungeonKey", entry))
            add(key)
        end
        if not any then
            local journal = ns.Journal.ForEntry(entry)
            local wing = journal and InstanceKey(journal.key)
            if wing and (not winged or WING_OF[wing] == winged) then
                add(wing)
            end
        end
    end
    return found, winged ~= nil and not any
end

---------------------------------------------------------------------------
-- Prix : TradeSkillMaster, ou le prix saisi par le joueur (gardé 7 jours).
---------------------------------------------------------------------------

local PRICE_DAYS = 7
local priceCache, priceCacheAt = {}, 0

function Hours.HasTSM()
    return type(_G.TSM_API) == "table" and type(_G.TSM_API.GetCustomPriceValue) == "function"
end

local function TSMValue(source, itemId)
    local ok, value = pcall(_G.TSM_API.GetCustomPriceValue, source, "i:" .. itemId)
    return ok and type(value) == "number" and value > 0 and value or nil
end

-- Le prix moyen de la région, quand le royaume n'en a pas.
function Hours.RegionPrice(itemId)
    return Hours.HasTSM() and TSMValue("DBRegionMarketAvg", itemId) or nil
end

-- Prix d'un objet en cuivre, et s'il est en vente en ce moment.
local function MarketPrice(itemId)
    if not Hours.HasTSM() then
        return nil
    end
    if Now() - priceCacheAt > 60 then
        priceCache, priceCacheAt = {}, Now()
    end
    local row = priceCache[itemId]
    if not row then
        -- Rien en vente : le prix moyen du marché, sinon l'historique.
        local lowest = TSMValue("DBMinBuyout", itemId)
        row = { lowest or TSMValue("DBMarket", itemId) or TSMValue("DBHistorical", itemId), lowest ~= nil }
        priceCache[itemId] = row
    end
    return row[1], row[2]
end

function Hours.ItemKey(entry)
    return core.Suffix.Has(entry) and (entry.itemId .. "|" .. entry.suffix) or tostring(entry.itemId)
end

local function TypedPrice(entry)
    local prices = Hours.Options().prices
    local row = prices[Hours.ItemKey(entry)]
    if type(row) ~= "table" or type(row.copper) ~= "number" then
        return nil
    end
    if Now() - (tonumber(row.at) or 0) > PRICE_DAYS * 24 * 3600 then
        prices[Hours.ItemKey(entry)] = nil
        return nil
    end
    return row.copper
end

-- « Pas en vente » : l'objet n'est plus demandé pendant 24 h.
local ABSENT_HOURS = 24

function Hours.SetAbsent(entry)
    Hours.Options().absent[Hours.ItemKey(entry)] = Now()
end

local function IsAbsent(entry)
    local absent = Hours.Options().absent
    local at = tonumber(absent[Hours.ItemKey(entry)])
    if at and Now() - at < ABSENT_HOURS * 3600 then
        return true
    end
    absent[Hours.ItemKey(entry)] = nil
    return false
end

function Hours.SetPrice(entry, gold)
    Hours.Options().absent[Hours.ItemKey(entry)] = nil
    Hours.Options().prices[Hours.ItemKey(entry)] = gold and { copper = gold * COPPER_PER_GOLD, at = Now() } or nil
end

-- Le coût des composants d'une recette, ou nil s'il en manque un.
local function CraftCost(itemId)
    local recipe = _G.GearQuest and type(_G.GearQuest.CraftSkills) == "table" and _G.GearQuest.CraftSkills[itemId]
    if type(recipe) ~= "table" or type(recipe.reagents) ~= "table" or #recipe.reagents == 0 or not Hours.HasTSM() then
        return nil
    end
    local total = 0
    for _, row in ipairs(recipe.reagents) do
        local id, count = tonumber(row[1]), tonumber(row[2]) or 1
        -- Les composants se vendent souvent pour toute la région : le prix
        -- moyen de la région en dernier recours.
        local price = id and (TSMValue("VendorBuy", id) or MarketPrice(id) or TSMValue("DBRegionMarketAvg", id))
        if not price then
            return nil
        end
        total = total + price * count
    end
    return total
end

---------------------------------------------------------------------------
-- JcJ : champs de bataille, semaine bonus, gains mesurés
---------------------------------------------------------------------------

-- Par heure, file d'attente comprise : 50 % de victoires, 2,5 matchs (2 en
-- Alterac). mark : l'objet demandé par les vendeurs. map : la carte du jeu,
-- pour son nom dans la langue du joueur.
local BG = {
    wsg = { name = "Warsong Gulch", map = 1460, instance = { [489] = true, [2106] = true }, level = 10,
        mark = 20558, marks = 5, honor = 750, bonus = 850,
        tip = "Queue with at least one friend. Play the flag: each capture gives 180 honor to the whole team. Escort your carrier and defend your flag." },
    ab = { name = "Arathi Basin", map = 1461, instance = { [529] = true, [2107] = true }, level = 20,
        mark = 20559, marks = 5, honor = 500, bonus = 1500,
        tip = "Hold three bases and defend them, don't fight on the roads. Honor comes every 200 points, even if you lose." },
    dsi = { name = "Darkspear Islands", map = 2524, instance = {}, level = 30,
        mark = 274895, marks = 5, honor = 500, bonus = 1500,
        tip = "Hold your bases. Only take the central flag if you have a base to bring it to." },
    av = { name = "Alterac Valley", map = 1459, instance = { [30] = true, [2197] = true }, level = 51,
        mark = 20560, marks = 4, honor = 500, bonus = 500,
        tip = "Follow the main group. Burn towers, kill the captain and the lieutenants, hold graveyards and mines. Don't rush the general, and stay until the end." },
}
local BG_ORDER = { "wsg", "ab", "dsi", "av" }
local MARK_BG = {}
for key, bg in pairs(BG) do
    MARK_BG[bg.mark] = key
end
Hours.BG, Hours.BG_ORDER = BG, BG_ORDER

local HONOR_CURRENCY = 1792
local HONOR_CAP = 25000
-- Au-delà de 10 h d'honneur, le bonus de la semaine finit avant : la moyenne
-- du meilleur choix sur les trois semaines du cycle.
local LONG_HONOR_HOURS, LONG_HONOR_RATE = 10, 1300

function Hours.BGName(key)
    local info = C_Map and Safe(C_Map.GetMapInfo, BG[key].map)
    return type(info) == "table" and type(info.name) == "string" and info.name ~= "" and info.name or L[BG[key].name]
end

-- L'ordre connu, une semaine chacun, à partir de la semaine du 29 décembre
-- 2026 (mardi en Amérique, mercredi ailleurs).
local ROTATION = { "dsi", "ab", "wsg" }

local function RotationBonus()
    local america = type(GetCurrentRegion) == "function" and Safe(GetCurrentRegion) == 1
    local start = america and 1798556400 or 1798603200
    local week = math.floor((Now() - start) / WEEK)
    return ROTATION[week % 3 + 1], start + (week + 1) * WEEK
end

-- Le calendrier du jeu annonce la semaine bonus (« Appel aux armes »). On ne
-- le lit que hors instance, et on garde la réponse jusqu'au changement.
local function CalendarBonus()
    local cal = C_Calendar
    if type(cal) ~= "table" or type(cal.GetNumDayEvents) ~= "function" or type(cal.GetDayEvent) ~= "function"
        or not (C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime) or (IsInInstance and IsInInstance()) then
        return nil
    end
    local today = Safe(C_DateAndTime.GetCurrentCalendarTime)
    local shown = Safe(cal.GetMonthInfo, 0)
    if type(today) ~= "table" or type(shown) ~= "table" or not Known(today.monthDay) or not Known(shown.month) then
        return nil
    end
    -- Le calendrier peut être ouvert sur un autre mois.
    local offset = (today.year - shown.year) * 12 + today.month - shown.month
    for i = 1, tonumber(Known(Safe(cal.GetNumDayEvents, offset, today.monthDay))) or 0 do
        local event = Safe(cal.GetDayEvent, offset, today.monthDay, i)
        local title = type(event) == "table" and Known(event.title)
        if type(title) == "string" and Known(event.calendarType) == "HOLIDAY" then
            title = title:lower()
            for _, key in ipairs(ROTATION) do
                if title:find(BG[key].name:lower(), 1, true) or title:find(Hours.BGName(key):lower(), 1, true) then
                    return key
                end
            end
        end
    end
    return nil
end

-- Le champ de bataille en bonus cette semaine.
function Hours.BonusBG()
    local options = Hours.Options()
    if BG[options.bonus] then
        return options.bonus
    end
    local guess, ends = RotationBonus()
    local kept = options.bonusSeen
    if type(kept) == "table" and BG[kept.bg] and kept.ends == ends then
        return kept.bg
    end
    local read = CalendarBonus()
    if read then
        options.bonusSeen = { bg = read, ends = ends }
        return read
    end
    return guess
end

-- Matchs mesurés : { minutes, honneur, marques, semaine bonus }. À partir de
-- 3 matchs, ils remplacent les moyennes.
local MIN_MATCHES, MAX_MATCHES = 3, 12

local function Measured(key, bonus)
    local list = Hours.Options().matches[key]
    local minutes, honor, count = 0, 0, 0
    local allMinutes, marks, all = 0, 0, 0
    for _, match in ipairs(type(list) == "table" and list or {}) do
        allMinutes, marks, all = allMinutes + match[1], marks + match[3], all + 1
        if (match[4] and true or false) == bonus then
            minutes, honor, count = minutes + match[1], honor + match[2], count + 1
        end
    end
    return count >= MIN_MATCHES and honor > 0 and honor / (minutes / 60) or nil,
        all >= MIN_MATCHES and marks > 0 and marks / (allMinutes / 60) or nil
end

-- Honneur et marques par heure, et si l'honneur est mesuré.
local function BGRates(key)
    local bonus = key ~= "av" and Hours.BonusBG() == key
    local honor, marks = Measured(key, bonus)
    return honor or (bonus and BG[key].bonus or BG[key].honor), marks or BG[key].marks, honor ~= nil
end
Hours.BGRates = BGRates

-- Le champ de bataille qui donne le plus d'honneur, à ton niveau.
local function BestHonorBG()
    local level = UnitLevel("player") or 60
    local best, bestRate, bestMeasured
    for _, key in ipairs(BG_ORDER) do
        if level >= BG[key].level then
            local rate, _, measured = BGRates(key)
            if not bestRate or rate > bestRate then
                best, bestRate, bestMeasured = key, rate, measured
            end
        end
    end
    return best, bestRate, bestMeasured
end

local function OwnedCount(itemId)
    local count = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
    return tonumber(Known((Safe(count, itemId, true)))) or 0
end

local function CurrencyCount(id)
    local info = C_CurrencyInfo and Safe(C_CurrencyInfo.GetCurrencyInfo, id)
    return type(info) == "table" and tonumber(Known(info.quantity)) or 0
end

local function Honor()
    return CurrencyCount(HONOR_CURRENCY)
end

-- Mesure de tes matchs : de l'entrée en file à la sortie.
do
local queuedAt, purse, match

local function Purse()
    local marks = {}
    for key, bg in pairs(BG) do
        marks[key] = OwnedCount(bg.mark)
    end
    return { honor = Honor(), marks = marks }
end

local function CurrentBG()
    local inInstance, kind = IsInInstance()
    if not inInstance or kind ~= "pvp" then
        return nil
    end
    local ok, name, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    for key, bg in pairs(BG) do
        if ok and (bg.instance[id] or name == bg.name or name == Hours.BGName(key)) then
            return key
        end
    end
    return nil
end

local function Finish()
    local now, before = Purse(), match.purse
    local minutes = (Now() - match.at) / 60
    local honor = now.honor - before.honor
    local marks = now.marks[match.bg] - before.marks[match.bg]
    -- Un achat entre-temps, ou un match quitté : on n'apprend rien.
    if minutes >= 4 and minutes <= 120 and honor > 0 and marks >= 0 then
        local matches = Hours.Options().matches
        matches[match.bg] = type(matches[match.bg]) == "table" and matches[match.bg] or {}
        local list = matches[match.bg]
        table.insert(list, 1, { math.floor(minutes * 10 + 0.5) / 10, honor, marks, match.bonus })
        list[MAX_MATCHES + 1] = nil
    end
    match = nil
end

local function OnEnterWorld()
    local bg = CurrentBG()
    if bg then
        if purse and not match then
            match = {
                bg = bg, purse = purse, bonus = Hours.BonusBG() == bg,
                at = queuedAt and Now() - queuedAt < 3600 and queuedAt or Now(),
            }
        end
        queuedAt = nil
    elseif not IsInInstance() then
        if match then
            Finish()
        end
        purse = Purse()
    end
end

local frame = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_BATTLEFIELD_STATUS" }) do
    pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        if RequestRaidInfo then
            pcall(RequestRaidInfo)
        end
        if C_Calendar and C_Calendar.OpenCalendar and not (IsInInstance and IsInInstance()) then
            pcall(C_Calendar.OpenCalendar)
        end
        -- Les sacs et la monnaie arrivent un peu après l'écran de chargement.
        C_Timer.After(4, OnEnterWorld)
        return
    end
    for i = 1, (GetMaxBattlefieldID and GetMaxBattlefieldID()) or 3 do
        local status = GetBattlefieldStatus and Safe(GetBattlefieldStatus, i)
        if status == "queued" and not queuedAt then
            queuedAt = Now()
        elseif status == "confirm" and not (IsInInstance and IsInInstance()) then
            purse = Purse()
        end
    end
end)
end

---------------------------------------------------------------------------
-- Réputations
---------------------------------------------------------------------------

-- rate : points par heure. bg : gagnée dans ce champ de bataille, en même
-- temps que l'honneur et les marques. cap : le taux s'arrête à ce rang.
-- week : limitée par semaine. side : camp de la faction.
local REPUTATION = {
    ["Silverwing Sentinels"] = { id = 890, rate = 310, bg = "wsg", side = "Alliance" },
    ["Warsong Outriders"] = { id = 889, rate = 310, bg = "wsg", side = "Horde" },
    ["The League of Arathor"] = { id = 509, rate = 350, bg = "ab", side = "Alliance" },
    ["The Defilers"] = { id = 510, rate = 350, bg = "ab", side = "Horde" },
    ["Theramore Expeditionary Force"] = { rate = 340, bg = "dsi", side = "Alliance" },
    ["Darkspear Raiders"] = { rate = 340, bg = "dsi", side = "Horde" },
    ["Stormpike Guard"] = { id = 730, rate = 1500, bg = "av", side = "Alliance" },
    ["Frostwolf Clan"] = { id = 729, rate = 1500, bg = "av", side = "Horde" },
    ["Timbermaw Hold"] = { id = 576, rate = 900, how = "Kill hostile furbolgs. Keep the feathers and beads they drop until Revered." },
    ["Barkskin Burrow"] = { rate = 1000, how = "Do its quests, then turn in the beads of the Deadwood furbolgs." },
    ["Argent Dawn"] = { id = 529, rate = 500, how = "Run Stratholme and Scholomance." },
    ["Cenarion Circle"] = { id = 609, rate = 500, cap = 9000, how = "Do the quests of Cenarion Hold first (about 5,500 points), then bring back Silithyst and kill Twilight cultists." },
    ["Thorium Brotherhood"] = { id = 59, rate = 3000, cap = 9000, how = "At Thorium Point, turn in Incendosaur Scales until Friendly, then Dark Iron Residue." },
    ["Everlook"] = { id = 577, rate = 300, cap = 9000, how = "Kill the monsters that give reputation with Ratchet or Gadgetzan." },
    ["The Watchers"] = { rate = 3500 / 3, week = 3500, raid = "Barrow Deeps", how = "Kill the first five bosses of Barrow Deeps, once a week." },
}
local FACTION_BY_ID = {}
for name, row in pairs(REPUTATION) do
    if row.id then
        FACTION_BY_ID[row.id] = name
    end
end

local STANDING = { Neutral = 0, Friendly = 3000, Honored = 9000, Revered = 21000, Exalted = 42000 }
local RANK_VALUE = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }

-- Le nom de la faction dans la langue de GearQuest.
local function FactionName(faction)
    local gq = _G.GearQuest
    local name = gq and Safe(gq.TN, "faction", faction)
    return type(name) == "string" and name ~= "" and name or faction
end

-- Ta réputation (0 = début de Neutre). Une faction jamais rencontrée : 0.
local function FactionValue(faction)
    local row = REPUTATION[faction]
    if row and row.id then
        local _, value = ns.Reputation.FactionInfo(row.id)
        if value then
            return value
        end
    end
    local gq = _G.GearQuest
    local wanted = { [faction:lower()] = true, [(faction:lower():gsub("^the ", ""))] = true }
    for _, fn in ipairs({ "TClient", "TN" }) do
        local name = gq and Safe(gq[fn], "faction", faction)
        if type(name) == "string" then
            wanted[name:lower()] = true
        end
    end
    if C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex then
        for i = 1, tonumber((Safe(C_Reputation.GetNumFactions))) or 0 do
            local data = Safe(C_Reputation.GetFactionDataByIndex, i)
            if type(data) == "table" and type(data.name) == "string" and wanted[data.name:lower()] then
                return tonumber(data.currentStanding) or 0
            end
        end
    end
    -- Rangée sous un titre replié : GearQuest connaît au moins son rang.
    local standings = GQCall("Log", "PlayerFactionStandings")
    local rank = standings and GQCall("Log", "FactionStandingId", standings, faction)
    return RANK_VALUE[tonumber(rank) or 4] or 0
end

-- Ce qu'il manque de réputation pour cet objet : liste de { faction, rank,
-- missing, hours, bg... }. Deuxième retour : false si une faction n'a pas de
-- taux connu.
local function ReputationNeeds(rows)
    local needs = {}
    if type(rows) ~= "table" then
        return needs, true
    end
    local side = UnitFactionGroup("player")
    local mine = false
    for _, row in ipairs(rows) do
        local known = REPUTATION[row[1]]
        mine = mine or (known and known.side == side)
    end
    for _, row in ipairs(rows) do
        local faction, rank = row[1] or row.faction, row[2] or row.standing
        local known = REPUTATION[faction]
        local other = known and known.side and known.side ~= side and mine
        if type(faction) == "string" and not other then
            local wanted = STANDING[rank]
            local value = FactionValue(faction)
            if not wanted then
                return needs, false
            end
            if value < wanted then
                if not known or (known.cap and wanted > known.cap) then
                    return needs, false
                end
                needs[#needs + 1] = {
                    faction = faction, rank = rank, missing = wanted - value, known = known,
                    hours = (wanted - value) / known.rate, bg = known.bg,
                    weeks = known.week and math.ceil((wanted - value) / known.week) or nil,
                }
            end
        end
    end
    return needs, true
end

---------------------------------------------------------------------------
-- Quêtes
---------------------------------------------------------------------------

-- Le donjon nommé dans un texte de GearQuest, ou l'aile d'un boss qui y est
-- nommé. nil s'il n'y en a aucun, ou plusieurs.
local function InstanceInText(text, zone)
    if type(text) ~= "string" then
        return nil
    end
    local lower = text:lower()
    local found, several
    local function see(key)
        several = several or (found ~= nil and found ~= key)
        found = key
    end
    if WINGS[zone] then
        for npc, wing in pairs(NPC_WING) do
            if WING_OF[wing] == zone and lower:find(npc, 1, true) then
                see(wing)
            end
        end
    else
        for key in pairs(INSTANCE) do
            if lower:find(key:lower(), 1, true) then
                see(key)
            end
        end
    end
    return not several and found or nil
end

-- Le donjon d'une quête : notre nom, ou false (quête en extérieur). nil :
-- quête de donjon, sans savoir lequel.
local questCache = {}

local function QuestInstance(questId, name, entry)
    local cached = questCache[questId]
    if cached ~= nil then
        return cached or false
    end
    local key
    local journal = core.JournalDungeon(questId)
    if journal then
        key = InstanceKey(journal.name)
    end
    local objective = not key and core.QuestObjective(questId)
    if objective and objective.dungeon then
        key = InstanceKey(objective.dungeon.journal) or InstanceKey(objective.dungeon.name)
    end
    local inside = key ~= nil or ns.IsInstanceQuest(questId, name)
    if inside and not key then
        key = InstanceKey(entry.zone) or InstanceInText(name, entry.zone) or InstanceInText(entry.instructions, entry.zone)
    end
    if inside and not key then
        -- Pas gardé : Questie finit de se préparer après la connexion.
        return nil
    end
    questCache[questId] = key or false
    return key or false
end

-- Le nombre de quêtes de la suite, quand GearQuest ne connaît que lui.
local function QuestCount(entry)
    local data = _G.GearQuest and _G.GearQuest.Data
    local count = type(data) == "table" and type(data.questChain) == "table" and data.questChain[entry.itemId]
    return type(count) == "number" and count >= 1 and math.floor(count) or nil
end

-- Échanges répétables : des dizaines d'objets à ramasser, pas une quête.
-- Leur durée est inconnue.
local EXCHANGES = { "Armaments of Battle", "^Argent Dawn Gloves$" }

-- Les objets dont la source a été cherchée à la main, avec la marche à suivre :
-- par nom de quête ou par numéro d'objet.
--   hours : le temps total ; quests : autant de quêtes à la durée réglée.
-- Les Armaments épiques, depuis Neutre 0/3000 chez l'Argent Dawn, à 120
-- monstres par heure, échangés dès Honoré (150 insignes). La même quête donne
-- six objets au choix, au même prix.
-- Un monstre rare se tue une fois par heure ; à cinq, la moitié du butin.
local GUIDES = {
    {
        quest = "^Epic Armaments of Battle", hours = 32, reliability = "average",
        steps = {
            { kind = "guide", hours = 5, text = "Kill undead in Eastern Plaguelands until you are Friendly with the Argent Dawn",
                tip = "Wear the Argent Dawn Commission, keep the Bone Fragments and turn in the scourgestones." },
            { kind = "guide", hours = 3, text = "Do Scholomance twice, for the reputation" },
            { kind = "guide", hours = 24, text = "Gather about 3900 Savage Fronds on the plants of Un'Goro Crater" },
            { kind = "guide", text = "Go to Light's Hope Chapel: every 30 Bone Fragments or 30 Savage Fronds give you an insignia",
                tip = "These turn-ins bring you to Honored. Then give 75 Insignias of the Dawn and 75 Insignias of the Crusade to Quartermaster Miranda Breechlock." },
        },
    },
    {
        quest = "^Summit Sentries$", quests = 2, choice = true, reliability = "average",
        steps = {
            { kind = "guide", text = "A Thorn in the Paw: take it from Tiala Whitemane (Mount Hyjal 69, 51) and gather 18 Thorn Seeds at the summit" },
            { kind = "guide", text = "Summit Sentries: take it from Tiala Whitemane and activate the three sentinel stones",
                tip = "West (68, 27), north (83, 27) and south (85, 37)." },
        },
    },
    {
        item = 284100, hours = 6.3, reliability = "low",
        steps = { { kind = "guide", text = "Find and kill Baron Bloodbane, one per hour",
            tip = "Rare undead of the Plaguewood, in Eastern Plaguelands (32, 20). Drop chance: about 16%." } },
    },
    {
        item = 282027, hours = 10, reliability = "low",
        steps = { { kind = "guide", text = "Find and kill Teremus the Devourer with a group of five, one per hour",
            tip = "Black dragon flying around the Dark Portal, in the Blasted Lands (51, 50). Drop chance: about 20%, shared with the group." } },
    },
}

local function GuideFor(entry)
    for _, guide in ipairs(GUIDES) do
        if guide.item == entry.itemId and guide.item
            or guide.quest and type(entry.questName) == "string" and entry.questName:find(guide.quest) then
            local each = guide.quests and Hours.Options().quest / 60
            local steps = guide.steps
            if each then
                steps = {}
                for i, step in ipairs(guide.steps) do
                    steps[i] = { kind = step.kind, text = step.text, tip = step.tip, hours = each }
                end
            end
            return { kind = "single", hours = each and each * guide.quests or guide.hours, reliability = guide.reliability,
                steps = steps, quest = guide.choice and entry.questName or nil }
        end
    end
    return nil
end

-- Sans source dans GearQuest, l'info-bulle qu'il a gardée de l'objet dit
-- parfois quel monstre le donne, et avec quelle chance.
local function TipDrop(itemId)
    local data = _G.GearQuest and _G.GearQuest.Data
    local audit = type(data) == "table" and type(data.foreverAudit) == "table" and data.foreverAudit[itemId]
    local tip = type(audit) == "table" and audit.tip
    if type(tip) ~= "string" then
        return nil
    end
    local npc = tip:match("Dropped by: ([^\n]+)")
    local chance = tonumber(tip:match("Drop Chance: ([%d%.]+)%%"))
    return npc, chance and chance > 0 and chance / 100 or nil
end

local function IsExchange(entry)
    for _, pattern in ipairs(EXCHANGES) do
        if type(entry.questName) == "string" and entry.questName:find(pattern) then
            return true
        end
    end
    return false
end

-- Les quêtes qu'il reste à faire : nombre en extérieur, donjons, dernier
-- donjon. nil si la suite n'est pas connue.
local function QuestPlan(entry)
    local steps = core.ChainSteps(entry)
    local plan = { outdoor = 0, instances = {}, reputation = {}, known = true,
        id = entry.questName or entry.instructions }
    if IsExchange(entry) then
        plan.known = false
        return plan
    end
    if type(steps) ~= "table" or #steps == 0 then
        -- Suite inconnue : au mieux, GearQuest dit combien de quêtes elle a.
        -- Sinon on ne peut pas compter.
        local count = QuestCount(entry)
        local key = InstanceKey(entry.zone) or InstanceInText(entry.instructions, entry.zone)
        if key then
            plan.last = key
            plan.outdoor = (count or 1) - 1
            -- Une suite qui commence par un objet à trouver : autant de chances
            -- que pour un objet du même donjon.
            if type(entry.instructions) == "string" and entry.instructions:find("chain starts when .- drops from") then
                plan.chance = RAIDS[key] and RAID_CHANCE or TRASH_CHANCE
            end
        elseif GQCall("Log", "EntryRequiresInstance", entry) ~= true and count then
            plan.outdoor = count
        else
            plan.known = false
        end
        return plan
    end
    plan.id = steps[#steps][1]
    -- Une quête faite ou en cours veut dire que celles d'avant sont faites.
    local index, done = {}, {}
    for i, step in ipairs(steps) do
        index[step[1]] = i
        done[i] = core.IsQuestDone(step[1])
    end
    local function DoneBefore(i)
        for _, id in ipairs(steps[i].requires or {}) do
            local j = index[id]
            if j and j ~= i and not done[j] then
                done[j] = true
                DoneBefore(j)
            end
        end
    end
    for i = #steps, 1, -1 do
        if done[i] or core.QuestLogIndex(steps[i][1]) then
            DoneBefore(i)
        end
    end
    for i, step in ipairs(steps) do
        if not done[i] and not step.optional then
            local key = QuestInstance(step[1], step[2], entry)
            if key == nil then
                plan.known = false
            elseif key then
                plan.last = key
                plan.instances[key] = true
            else
                plan.outdoor = plan.outdoor + 1
            end
            local required = ns.Reputation.Required(step[1])
            local state = required and ns.Reputation.State(required)
            if state and not state.met and not core.QuestLogIndex(step[1]) then
                local faction = FACTION_BY_ID[required.faction]
                local known = REPUTATION[faction]
                if not known or not state.missing or (known.cap and required.value > known.cap) then
                    plan.known = false
                elseif not plan.reputation[faction] or plan.reputation[faction].missing < state.missing then
                    plan.reputation[faction] = {
                        faction = faction, rankText = state.rank, missing = state.missing, known = known,
                        hours = state.missing / known.rate, bg = known.bg,
                    }
                end
            end
        end
    end
    return plan
end

---------------------------------------------------------------------------
-- Le temps d'un objet, selon sa source
---------------------------------------------------------------------------

-- Le moins qu'un objet puisse demander : aller l'acheter.
local MIN_HOURS = 5 / 60

-- Vendeurs JcJ : le rang demandé (1 à 14), ou nil.
local function RankNeeded(entry, fact)
    local label = type(fact) == "table" and fact.pvpRank
    if type(label) ~= "string" or label == "" then
        if GQCall("Data", "RarePvpSetBoughtWithHonor", entry.name or (type(fact) == "table" and fact.name)) == true then
            return nil
        end
        label = GQCall("Data", "PvpRankLabel", type(fact) == "table" and fact.name or entry.name)
    end
    return type(label) == "string" and tonumber(label:match("Rank (%d+)")) or nil
end

-- Les réaux de Terremine ternis. C'est une monnaie : dans les prix de GearQuest,
-- 3469 est son numéro, pas celui d'un objet (l'objet 3469 est une paire de
-- bottes en vente à l'hôtel des ventes).
local REAL_CURRENCY = 3469
-- Ce que donnent les boss de chaque donjon, une fois par jour. Guide de Method
-- du 16 décembre 2026 ; Dungeon Journal a les mêmes valeurs pour les boss qui
-- en donnent 2 ou 3. Blackrock Depths : les boss confirmés seulement.
local REALS = {
    ["Scholomance"] = 13, ["Blackrock Depths"] = 11, ["Lower Blackrock Spire"] = 10, ["Shaper's Terrace"] = 10,
    ["Stratholme: Living"] = 8, ["Stratholme: Undead"] = 7, ["Blackmaw Hold"] = 7, ["Upper Blackrock Spire"] = 6,
    ["Sunken Temple"] = 6, ["Dire Maul: East"] = 5, ["Dire Maul: West"] = 5, ["Dire Maul: North"] = 3,
}

-- Réaux par heure, et les donjons à faire. Chacun ne compte qu'une fois par
-- jour : les plus rentables d'abord, jusqu'à remplir une journée de jeu.
local function RealRate()
    local list = {}
    for key, count in pairs(REALS) do
        list[#list + 1] = { key = key, count = count, hours = (Hours.RunHours(key)) }
    end
    table.sort(list, function(a, b)
        local rateA, rateB = a.count / a.hours, b.count / b.hours
        if rateA ~= rateB then
            return rateA > rateB
        end
        return a.key < b.key
    end)
    local day = Hours.Options().week / 7
    local total, hours, dungeons = 0, 0, {}
    for _, row in ipairs(list) do
        if hours >= day and #dungeons > 0 then
            break
        end
        total, hours = total + row.count, hours + row.hours
        dungeons[#dungeons + 1] = row
    end
    return total / hours, dungeons
end

-- Le plan d'un achat : réputation, marques, honneur, réaux et or. Ce qui se gagne
-- dans le même champ de bataille se gagne en même temps.
-- Renvoie steps, heures, or manquant (true si l'or par heure manque), mesuré.
local function PurchasePlan(cost, needs)
    local steps, hours = {}, 0
    local byBG = {}
    for _, need in ipairs(needs) do
        if need.bg then
            byBG[need.bg] = byBG[need.bg] or {}
            byBG[need.bg].reputation = need
        else
            hours = hours + need.hours
            steps[#steps + 1] = { kind = "reputation", need = need, hours = need.hours }
        end
    end
    for key, count in pairs(cost.marks) do
        local missing = count - OwnedCount(BG[key].mark)
        if missing > 0 then
            byBG[key] = byBG[key] or {}
            byBG[key].marks, byBG[key].markGoal = missing, count
        end
    end
    local honorLeft = math.max(0, cost.honor - Honor())
    local measured = true
    for _, key in ipairs(BG_ORDER) do
        local part = byBG[key]
        if part then
            local honorRate, markRate, isMeasured = BGRates(key)
            measured = measured and isMeasured
            local stepHours = math.max(part.marks and part.marks / markRate or 0,
                part.reputation and part.reputation.hours or 0)
            hours = hours + stepHours
            honorLeft = math.max(0, honorLeft - stepHours * honorRate)
            steps[#steps + 1] = { kind = "battleground", bg = key, marks = part.markGoal, reputation = part.reputation, hours = stepHours }
        end
    end
    if honorLeft > 0 then
        local key, rate, isMeasured = BestHonorBG()
        if not key then
            return nil
        end
        measured = measured and isMeasured
        if honorLeft / rate > LONG_HONOR_HOURS and not isMeasured then
            rate = LONG_HONOR_RATE
        end
        hours = hours + honorLeft / rate
        steps[#steps + 1] = { kind = "honor", bg = key, honor = cost.honor, hours = honorLeft / rate,
            bonus = Hours.BonusBG() == key }
    end
    if cost.reals > 0 then
        local missing = math.max(0, cost.reals - CurrencyCount(REAL_CURRENCY))
        local rate, dungeons = RealRate()
        hours = hours + missing / rate
        steps[#steps + 1] = { kind = "reals", count = cost.reals, missing = missing, dungeons = dungeons, hours = missing / rate }
    end
    if cost.copper > 0 then
        local gold = GoldPerHour()
        if not gold then
            return steps, hours, true
        end
        local goldHours = cost.copper / COPPER_PER_GOLD / gold
        hours = hours + goldHours
        steps[#steps + 1] = { kind = "gold", copper = cost.copper, hours = goldHours }
    end
    return steps, math.max(hours, MIN_HOURS), false, measured
end

-- Le prix d'un vendeur : or, honneur, marques, réaux. nil si une monnaie n'a pas de
-- règle.
local function VendorCost(itemId, depth)
    local data = _G.GearQuest and _G.GearQuest.Data
    local row = type(data) == "table" and type(data.vendorCost) == "table" and data.vendorCost[itemId]
    if type(row) ~= "table" then
        return nil
    end
    local cost = { copper = tonumber(row.copper) or 0, honor = tonumber(row.honor) or 0, reals = 0, marks = {} }
    for _, token in ipairs(type(row.tokens) == "table" and row.tokens or {}) do
        local count, id = tonumber(token[1]) or 0, tonumber(token[3])
        if MARK_BG[id] then
            cost.marks[MARK_BG[id]] = (cost.marks[MARK_BG[id]] or 0) + count
        elseif id == REAL_CURRENCY then
            cost.reals = cost.reals + count
        else
            local missing = id and math.max(0, count - OwnedCount(id)) or count
            local price = missing > 0 and id and MarketPrice(id)
            if missing > 0 and not price then
                return nil
            end
            cost.copper = cost.copper + missing * (price or 0)
        end
    end
    -- Pièce épique : le prix est celui du sceau, il faut aussi la pièce bleue.
    local upgrade = not depth and type(data.sealUpgrade) == "table" and data.sealUpgrade[itemId]
    if type(upgrade) == "table" and OwnedCount(upgrade[1]) == 0 then
        local base = VendorCost(upgrade[1], 1)
        if not base then
            return nil
        end
        cost.copper, cost.honor = cost.copper + base.copper, cost.honor + base.honor
        cost.reals = cost.reals + base.reals
        for key, count in pairs(base.marks) do
            cost.marks[key] = (cost.marks[key] or 0) + count
        end
    end
    return cost
end

local NO_COST = { copper = 0, honor = 0, reals = 0, marks = {} }

-- Acheter à l'hôtel des ventes. Renvoie une « façon » d'avoir l'objet, ou nil.
-- Deuxième retour : true si on sait qu'il n'est pas en vente.
local function AuctionWay(entry)
    local typed = TypedPrice(entry)
    local price, onSale = MarketPrice(entry.itemId)
    if not typed and IsAbsent(entry) then
        return nil, true
    end
    if core.Suffix.Has(entry) and not typed then
        -- Aucune variante en vente : inutile de demander un prix.
        if Hours.HasTSM() and not onSale then
            return nil, true
        end
        -- Un seul prix pour tous les suffixes : au joueur de lire le vrai.
        return { kind = "price", floor = price }
    end
    price = typed or price
    if not price then
        -- Un seul modèle, et TradeSkillMaster n'en a jamais vu : pas en vente.
        return nil, Hours.HasTSM()
    end
    local gold = GoldPerHour()
    if not gold then
        return { kind = "nogold" }
    end
    local hours = math.max(price / COPPER_PER_GOLD / gold, MIN_HOURS)
    return {
        kind = "single", hours = hours, reliability = "good", copper = price,
        steps = { { kind = "auction", copper = price, hours = hours, typed = typed ~= nil, onSale = typed ~= nil or onSale } },
    }
end

-- Les objets faits par un artisan contre des composants. Une quête les donne,
-- mais presque tout le temps passe à réunir ce qu'elle demande.
local ForgedWay
do
-- Ce qui ne s'achète pas : le donjon, et combien on en rapporte par run en
-- moyenne (chance : partagée avec le groupe), ou les heures pour un seul.
local GATHERED = {
    [12735] = { name = "Frayed Abomination Stitching", instance = "Stratholme: Undead", each = 2 },
    [12734] = { name = "Enchanted Scarlet Thread", instance = "Stratholme: Living", each = 1.5 },
    [12753] = { name = "Skin of Shadow", instance = "Scholomance", each = 1 },
    [12736] = { name = "Frostwhisper's Embalming Fluid", instance = "Scholomance", each = 1 },
    [12871] = { name = "Chromatic Carapace", instance = "Upper Blackrock Spire", chance = 0.0392 },
    [12812] = { name = "Unfired Plate Gauntlets", instance = "Lower Blackrock Spire", each = 1 },
    [12938] = { name = "Blood of Heroes", hours = 0.4 },
}
Hours.shared = { GATHERED = GATHERED }
local BOUGHT = {
    [12731] = "Pristine Hide of the Beast", [12360] = "Arcanite Bar", [12363] = "Arcane Crystal",
    [12607] = "Brilliant Chromatic Scale", [12655] = "Enchanted Thorium Bar", [7078] = "Essence of Fire", [7910] = "Star Ruby",
}
local BEAST = { quest = 5047, instance = "Upper Blackrock Spire",
    text = "Kill The Beast in Upper Blackrock Spire, have it skinned, then take Pip Quickwit's quest",
    tip = "Skinning it takes a skill of 310: ask for a skinner in the group." }
local MALYFOUS = "Bring everything to Malyfous Darkhammer, in Everlook"
local JEZIBA = "Bring everything to Jeziba, in the Western Plaguelands"
local WAYWARD = { 5160, 5161, 5162, 5164 }
local FORGED = {
    [12757] = { first = BEAST, gold = 50, last = MALYFOUS, { 12731, 1 }, { 12360, 5 }, { 12735, 10 }, { 12753, 5 } },
    [12752] = { first = BEAST, gold = 50, last = MALYFOUS, { 12731, 1 }, { 12363, 8 }, { 12735, 5 }, { 12734, 5 } },
    [12756] = { first = BEAST, gold = 50, last = MALYFOUS, { 12731, 1 }, { 12360, 5 }, { 12735, 5 }, { 12736, 5 } },
    [12903] = { chain = WAYWARD, last = JEZIBA, { 12871, 1 }, { 12607, 10 }, { 12938, 10 }, { 12753, 5 } },
    [12895] = { chain = WAYWARD, last = JEZIBA, { 12871, 1 }, { 12607, 10 }, { 12938, 10 }, { 12735, 10 } },
    [12631] = { sold = true, profession = "Blacksmithing", last = MALYFOUS,
        { 12812, 1 }, { 12655, 6 }, { 7078, 2 }, { 7910, 4 } },
}
FORGED[12945] = FORGED[12903]

local function ComponentName(itemId, name)
    return C_Item and C_Item.GetItemInfo and (C_Item.GetItemInfo(itemId)) or name
end

local function Started(questId)
    return core.IsQuestDone(questId) or core.QuestLogIndex(questId) ~= nil
end

-- Renvoie si l'objet est de ceux-là, puis la façon de l'avoir (nil : pas
-- d'estimation).
function ForgedWay(entry)
    local forged = FORGED[entry.itemId]
    if not forged then
        return false
    end
    if forged.sold then
        local way, absent = AuctionWay(entry)
        if way and (way.kind ~= "single" or way.steps[1].onSale or not core.Prof.current[forged.profession]) then
            return true, way
        elseif not core.Prof.current[forged.profession] then
            return true, { kind = absent and "absent" or "price" }
        end
    end
    local gold = GoldPerHour()
    if not gold then
        return true, { kind = "nogold" }
    end
    local steps, hours, copper, bought = {}, 0, 0, {}
    local function step(row)
        hours = hours + (row.hours or 0)
        steps[#steps + 1] = row
    end
    if forged.first and not Started(forged.first.quest) then
        step({ kind = "guide", text = forged.first.text, tip = forged.first.tip, hours = (Hours.RunHours(forged.first.instance)) })
    end
    for _, need in ipairs(forged) do
        local itemId = need[1]
        local missing = math.max(0, need[2] - OwnedCount(itemId))
        local source = GATHERED[itemId]
        if missing > 0 and source then
            local name = ComponentName(itemId, source.name)
            if source.instance then
                local each = source.each or source.chance * Hours.Share(source.instance)
                local runs = math.ceil(missing / each)
                step({ kind = "collect", name = name, count = missing, runs = runs, instance = source.instance, chance = source.chance,
                    hours = runs * (Hours.RunHours(source.instance)) })
            else
                step({ kind = "collect", name = name, count = missing, hours = missing * source.hours })
            end
        elseif missing > 0 then
            local price = MarketPrice(itemId)
            if not price then
                return true, nil
            end
            copper = copper + price * missing
            bought[#bought + 1] = missing .. " × " .. ComponentName(itemId, BOUGHT[itemId])
        end
    end
    local quests = 0
    for _, questId in ipairs(forged.chain or {}) do
        quests = quests + (core.IsQuestDone(questId) and 0 or 1)
    end
    if quests > 0 then
        step({ kind = "guide", text = "Finish the quests that start with Awbee, in Upper Blackrock Spire",
            hours = quests * Hours.Options().quest / 60 })
    end
    if copper > 0 then
        step({ kind = "recipe", name = table.concat(bought, ", "), auction = true, copper = copper, hours = copper / COPPER_PER_GOLD / gold })
    end
    step({ kind = "forge", text = forged.last, copper = forged.gold and forged.gold * COPPER_PER_GOLD, hours = forged.gold and forged.gold / gold })
    return true, { kind = "single", hours = math.max(hours, MIN_HOURS), reliability = "low", steps = steps, quest = entry.questName }
end
end

local DROPS = {
    boss_drop = true, raid_trash = true, object_drop = true, container = true, unsourced = true, rare_npc = true,
}

-- Les patrons vendus contre une réputation, puis les autres patrons de
-- vendeur : objet fabriqué = prix du patron en or.
local PATTERN = {}
do
local GATED = {
    ["Cenarion Circle"] = {
        Friendly = { [275604] = 7.5, [275607] = 7.5, [275610] = 7.5, [275613] = 7.5, [275616] = 7.5, [275619] = 7.5,
            [275622] = 7.5, [275625] = 7.5 },
        Honored = { [275605] = 7.5, [275606] = 7.5, [275608] = 7.5, [275609] = 7.5, [275611] = 7.5, [275612] = 7.5,
            [275614] = 7.5, [275615] = 7.5, [275617] = 7.5, [275618] = 7.5, [275620] = 7.5, [275621] = 7.5,
            [275623] = 7.5, [275624] = 7.5, [275626] = 7.5, [275627] = 7.5 },
        Revered = { [22198] = 0, [22660] = 9 },
        Exalted = { [22191] = 0 },
    },
    ["Thorium Brotherhood"] = {
        Friendly = { [17014] = 7, [16982] = 15, [16983] = 16 },
        Honored = { [19148] = 6, [19149] = 6, [19156] = 6, [16989] = 9, [16984] = 16 },
        Revered = { [19166] = 7, [19167] = 7, [19164] = 8, [19157] = 9, [19162] = 9, [19163] = 9, [19165] = 9,
            [17013] = 18, [16988] = 20 },
        Exalted = { [19168] = 12, [19169] = 12, [19170] = 12 },
    },
    ["Zandalar Tribe"] = {
        Friendly = { [19684] = 5, [19687] = 5, [19692] = 5, [19695] = 5 },
        Honored = { [19683] = 5, [19689] = 5, [19691] = 5, [19694] = 5 },
        Revered = { [19682] = 5, [19685] = 5, [19688] = 5, [19693] = 5 },
    },
    ["Timbermaw Hold"] = {
        Friendly = { [15064] = 1.6 },
        Honored = { [19043] = 2.2, [19044] = 2.2, [19047] = 2.2 },
        Revered = { [250617] = 4, [250618] = 4, [19048] = 4, [19049] = 4, [19050] = 4 },
    },
    ["Argent Dawn"] = {
        Honored = { [19051] = 2.2, [19052] = 2.2, [19056] = 2.2 },
        Revered = { [19057] = 4, [19058] = 4, [19059] = 4 },
    },
}
local SOLD = {
    [7947] = 1, [15077] = 1.2, [15083] = 1.2, [15045] = 1.2, [15061] = 1.4, [15067] = 1.4, [15057] = 1.6,
    [12773] = 1.6, [13863] = 1.6, [15048] = 2, [12775] = 2, [13864] = 2, [15094] = 2.2, [15063] = 2.2,
    [15050] = 2.2, [15080] = 2.5, [18486] = 4,
}
for faction, ranks in pairs(GATED) do
    for rank, rows in pairs(ranks) do
        for itemId, gold in pairs(rows) do
            PATTERN[itemId] = { faction = faction, rank = rank, copper = gold * COPPER_PER_GOLD }
        end
    end
end
for itemId, gold in pairs(SOLD) do
    PATTERN[itemId] = { copper = gold * COPPER_PER_GOLD }
end
end

-- Ton niveau dans un métier, nil si GearQuest ne le connaît pas.
function Hours.ProfessionRank(profession)
    local ranks = GQCall("Log", "PlayerProfessionRanks")
    return type(ranks) == "table" and tonumber(ranks[profession]) or nil
end

local function KnowsRecipe(itemId, recipeId)
    if recipeId and OwnedCount(recipeId) > 0 then
        return true
    end
    local craft = _G.GearQuest.CraftSkills[itemId]
    local spell = type(craft) == "table" and craft.spellId
    if not spell then
        return false
    end
    local info = C_TradeSkillUI and Safe(C_TradeSkillUI.GetRecipeInfo, spell)
    return Safe(_G.IsPlayerSpell, spell) == true or type(info) == "table" and info.learned == true
end

-- Fabriquer l'objet soi-même : la réputation du patron, son prix, puis les
-- composants. Deuxième retour : true si la réputation n'a pas de taux connu.
local function RecipeWay(entry, cost, boundCraft)
    local itemId, gold = entry.itemId, GoldPerHour()
    local recipes = _G.GearQuest.CraftRecipes
    local recipe = type(recipes) == "table" and recipes[itemId]
    local pattern = PATTERN[itemId]
    local steps, hours, copper, reputation = {}, 0, cost, false
    if (pattern or recipe) and not KnowsRecipe(itemId, recipe and recipe[1]) then
        local price = pattern and pattern.copper or recipe and MarketPrice(recipe[1])
        if not price then
            return nil
        end
        if pattern and pattern.faction then
            local needs, known = ReputationNeeds({ { pattern.faction, pattern.rank } })
            if not known then
                return nil, true
            end
            for _, need in ipairs(needs) do
                reputation = true
                hours = hours + need.hours
                steps[#steps + 1] = { kind = "reputation", need = need, hours = need.hours }
            end
        end
        copper = copper + price
        steps[#steps + 1] = { kind = "recipe", recipe = recipe and recipe[1], name = recipe and recipe[2], copper = price,
            faction = pattern and pattern.faction, auction = not pattern, hours = price / COPPER_PER_GOLD / gold }
    end
    local craft = _G.GearQuest.CraftSkills[itemId]
    steps[#steps + 1] = { kind = "craft", copper = cost, hours = cost / COPPER_PER_GOLD / gold, own = boundCraft, self = true,
        profession = craft.profession, skill = craft.skill }
    hours = math.max(hours + copper / COPPER_PER_GOLD / gold, MIN_HOURS)
    return { kind = "single", hours = hours, steps = steps, copper = not reputation and copper or nil,
        reliability = reputation and "average" or "good" }
end

---------------------------------------------------------------------------
-- Les objets déjà à toi : il suffit de les équiper
---------------------------------------------------------------------------

do
-- Le temps d'ouvrir ses sacs, en heures.
local EQUIP_HOURS = 1 / 60
-- itemId -> liens trouvés dans les sacs, au dernier calcul.
local carried = {}
-- Les objets utiles au dernier calcul : eux seuls le relancent en arrivant dans
-- les sacs.
local useful = {}

local function EachBagLink(visit)
    local api = C_Container
    if not (api and api.GetContainerNumSlots and api.GetContainerItemLink) then
        return
    end
    for bag = 0, (NUM_BAG_SLOTS or 4) + 1 do
        for slot = 1, tonumber(Known((Safe(api.GetContainerNumSlots, bag)))) or 0 do
            local link = Known((Safe(api.GetContainerItemLink, bag, slot)))
            local itemId = type(link) == "string" and tonumber(link:match("item:(%d+)"))
            if itemId then
                visit(itemId, link)
            end
        end
    end
end

function Hours.ReadBags()
    carried, useful = {}, {}
    EachBagLink(function(itemId, link)
        carried[itemId] = carried[itemId] or {}
        table.insert(carried[itemId], link)
    end)
end

function Hours.BagKey()
    local ids = {}
    EachBagLink(function(itemId)
        if useful[itemId] then
            ids[#ids + 1] = itemId
        end
    end)
    table.sort(ids)
    return table.concat(ids, ".")
end

-- "bag" et le lien, "bank", ou nil si le joueur ne l'a pas.
local function Owned(entry)
    for _, link in ipairs(carried[entry.itemId] or {}) do
        if not core.Suffix.Has(entry) or GQCall("Data", "EntrySuffixMatchesLink", entry, link) then
            return "bag", link
        end
    end
    -- La banque ne donne que des quantités : la variante d'un objet à suffixe
    -- reste inconnue.
    if not core.Suffix.Has(entry) and not carried[entry.itemId] and OwnedCount(entry.itemId) > 0 then
        return "bank"
    end
end

-- Un autre objet dont l'arrivée change le calcul (jetons du palier 1).
function Hours.Watch(itemId)
    useful[itemId] = true
end

function Hours.OwnedWay(entry)
    useful[entry.itemId] = true
    local place = Owned(entry)
    return place and { kind = "single", hours = EQUIP_HOURS, reliability = "good",
        steps = { { kind = "equip", place = place, hours = EQUIP_HOURS } } } or nil
end

-- Équipe l'objet, à la place du moins bon des deux pour une bague ou un bijou.
function Hours.Equip(cand)
    local place, link = Owned(cand.entry)
    local equip = C_Item and C_Item.EquipItemByName or EquipItemByName
    if place ~= "bag" or not equip or InCombatLockdown and InCombatLockdown() then
        return false
    end
    local slots = cand.listSlot == "MainHand" and { cand.slotName == "SecondaryHand" and 17 or 16 }
        or GQCall("Data", "GetInventorySlots", cand.listSlot) or {}
    local target, lowest
    for _, slot in ipairs(slots) do
        local score = core.Score(GetInventoryItemLink("player", slot), cand.listSlot)
        if not lowest or score < lowest then
            target, lowest = slot, score
        end
    end
    return (pcall(equip, link, target))
end
end

-- Toutes les façons d'avoir un objet. Une par donjon, plus l'achat s'il se
-- vend. Une liste vide : sans estimation. nil : hors de portée (rang JcJ, ou
-- pas encore dans le jeu).
local function WaysFor(entry)
    local ways = {}
    local function add(way)
        if way then
            ways[#ways + 1] = way
        end
    end
    local itemId = entry.itemId
    local source = GQCall(nil, "NormalizeSourceType", entry.sourceType or "") or entry.sourceType
    local fact = GQCall("Data", "GetItemFact", itemId)

    local owned = Hours.OwnedWay(entry)
    if owned then
        add(owned)
        return ways
    end
    if ns.QuestRules.NotYet(entry, source) then
        return nil
    end
    local guide = GuideFor(entry)
    if guide then
        add(guide)
        return ways
    end
    local isToken, token = ns.QuestRules.TokenWay(entry)
    if isToken then
        add(token)
        return ways
    end
    local isForged, forged = ForgedWay(entry)
    if isForged then
        add(forged)
        return ways
    end
    -- Les suites et les échanges qui ont leur propre règle (QuestRules.lua).
    for _, rule in ipairs(source == "quest_reward" and { ns.QuestRules.Tier05Way, ns.QuestRules.TicketWay } or {}) do
        local mine, way = rule(entry)
        if mine then
            add(way)
            return ways
        end
    end

    if source == "quest_reward" then
        local plan = QuestPlan(entry)
        if not plan.known then
            return ways
        end
        local steps, hours = {}, 0
        for _, need in pairs(plan.reputation) do
            hours = hours + need.hours
            steps[#steps + 1] = { kind = "reputation", need = need, hours = need.hours }
        end
        if plan.outdoor > 0 then
            local questHours = plan.outdoor * Hours.Options().quest / 60
            hours = hours + questHours
            steps[#steps + 1] = { kind = "quests", count = plan.outdoor, hours = questHours }
        end
        if plan.last then
            -- Récompense sûre du donjon. Les quêtes d'avant et les autres
            -- donjons de la suite s'ajoutent à la durée du run.
            for key in pairs(plan.instances) do
                if key ~= plan.last then
                    hours = hours + Hours.RunHours(key)
                end
            end
            add({ kind = "run", key = plan.last, quest = plan.id or itemId, chance = plan.chance or 1,
                share = plan.chance and Hours.Share(plan.last) or 1, known = not plan.chance, before = hours, steps = steps,
                instances = plan.instances })
        else
            add({ kind = "single", quest = plan.id or itemId, hours = math.max(hours, MIN_HOURS), reliability = "low", steps = steps })
        end
        return ways
    end

    if source == "vendor" then
        local rank = RankNeeded(entry, fact)
        if rank and rank > (tonumber((GQCall("Log", "PlayerPvpRank"))) or 0) then
            return nil
        end
        local needs, known = ReputationNeeds(entry.reqRep)
        local cost = VendorCost(itemId)
        if not known or (not cost and #needs == 0) or (cost and cost.honor > HONOR_CAP * 2) then
            return ways
        end
        local steps, hours, noGold, measured = PurchasePlan(cost or NO_COST, needs)
        if noGold then
            add({ kind = "nogold" })
        elseif steps then
            local pvp, rep, weeks = false, false, nil
            for _, step in ipairs(steps) do
                pvp = pvp or step.kind == "battleground" or step.kind == "honor"
                rep = rep or step.kind == "reputation" or step.kind == "reals"
                weeks = weeks or (step.need and step.need.weeks)
            end
            add({
                kind = "single", hours = hours, steps = steps, weeks = weeks,
                copper = #steps <= 1 and cost and cost.copper or nil,
                reliability = pvp and (measured and "average" or "low") or rep and "average" or "good",
            })
        end
        return ways
    end

    if source == "profession" then
        -- En vente : son prix. Sinon, avec le métier : réputation, patron et
        -- composants. Sans le métier : le prix de vente moyen de la région.
        local boundCraft = GQCall("Log", "CraftBindsOnPickup", entry) == true
        local way, absent
        if not boundCraft then
            way, absent = AuctionWay(entry)
        end
        if way and (way.kind ~= "single" or way.steps[1].onSale) then
            add(way)
            return ways
        end
        local crafts = _G.GearQuest.CraftSkills
        local craft = type(crafts) == "table" and crafts[itemId]
        local gold = GoldPerHour()
        if not boundCraft and not core.Prof.current[craft and craft.profession or entry.profession or ""] then
            local price = Hours.HasTSM() and TSMValue("DBRegionSaleAvg", itemId)
            if price and not gold then
                add({ kind = "nogold" })
            elseif price then
                local hours = math.max(price / COPPER_PER_GOLD / gold, MIN_HOURS)
                add({ kind = "single", hours = hours, copper = price, reliability = "average",
                    steps = { { kind = "auction", copper = price, hours = hours, region = true } } })
            else
                add(way or { kind = absent and "absent" or "price" })
            end
            return ways
        end
        local cost = CraftCost(itemId)
        if cost and not gold then
            add({ kind = "nogold" })
        elseif cost then
            local own, unknown = RecipeWay(entry, cost, boundCraft)
            if own or way then
                add(own or way)
            elseif not unknown then
                local hours = math.max(cost / COPPER_PER_GOLD / gold, MIN_HOURS)
                add({ kind = "single", hours = hours, copper = cost, reliability = "good",
                    steps = { { kind = "craft", copper = cost, hours = hours, own = boundCraft } } })
            end
        elseif way then
            add(way)
        elseif not boundCraft then
            add({ kind = absent and "absent" or "price" })
        end
        return ways
    end

    if DROPS[source] then
        local instances, wingUnknown = InstancesOf(entry)
        for key, bosses in pairs(instances) do
            local chance, known = RunChance(entry, fact, key, bosses)
            if chance then
                add({ kind = "run", key = key, chance = chance * ns.RareBossOdds(entry), share = Hours.Share(key), known = known, before = 0,
                    -- Une seule récompense au choix par tête.
                    quest = FromHead(entry) and entry.questName or nil })
            end
        end
        local sold, absent = AuctionWay(entry)
        if sold and (sold.kind ~= "price" or sold.floor) then
            add(sold)
        end
        if next(instances) == nil and not wingUnknown and source == "rare_npc" and #ways == 0 then
            -- Monstre rare en extérieur : un par heure.
            local chance = MobDrop(entry.npc, itemId)
            chance = chance and chance / 100 or RARE_CHANCE[type(fact) == "table" and fact.quality or 0]
            if chance and chance > 0 then
                add({ kind = "single", hours = 1 / chance, reliability = "low",
                    steps = { { kind = "rare", npc = entry.npc, chance = chance, hours = 1 / chance } } })
            end
        end
        if #ways == 0 and source == "unsourced" then
            local npc, chance = TipDrop(itemId)
            if npc and chance then
                add({ kind = "single", hours = 1 / chance, reliability = "low",
                    steps = { { kind = "rare", npc = npc, chance = chance, hours = 1 / chance } } })
            end
        end
        -- Un butin sans variante ne se vend peut-être pas du tout : il reste
        -- « sans estimation ».
        if #ways == 0 and absent and core.Suffix.Has(entry) then
            add({ kind = "absent" })
        end
        return ways
    end

    if source == "world_drop" then
        local way, absent = AuctionWay(entry)
        add(way or { kind = absent and "absent" or "price" })
    end
    return ways
end
function Hours.WaysFor(entry)
    return Hours.OpenWays(WaysFor(entry))
end

---------------------------------------------------------------------------
-- Les objets utiles : tous ceux des listes de GearQuest qui rapportent des
-- points, sans ceux que tes réglages écartent.
---------------------------------------------------------------------------

local OFF_HAND = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }

local function FullList(slotName, dualWield)
    local lists = {}
    if slotName == "MainHand" then
        lists[1] = GQCall("Log", "UnfilteredWeaponList")
    elseif slotName == "SecondaryHand" and dualWield then
        return {}
    else
        lists[1] = GQCall("Log", "GetSlotRankList", slotName)
    end
    lists[2] = core.SlotEntries(slotName)
    local entries, seen = {}, {}
    for i = 1, 2 do
        for _, entry in ipairs(type(lists[i]) == "table" and lists[i] or {}) do
            local key = type(entry) == "table" and entry.itemId and Hours.ItemKey(entry)
            if key and not seen[key] then
                seen[key] = true
                entries[#entries + 1] = entry
            end
        end
    end
    return entries
end

-- Écarté : retiré, caché dans GearQuest, déjà obtenu, métier ou niveau.
local function Discarded(entry, slotName)
    if core.IsRemoved(entry) then
        return true
    end
    if slotName == "MainHand" and HasGQ("Log", "WeaponShownInHunt") then
        if GQCall("Log", "WeaponShownInHunt", entry) ~= true then
            return true
        end
    elseif ns.HiddenInGearQuest(entry, slotName) then
        return true
    end
    local prof = core.Prof
    return core.ChainTooHigh(entry) ~= nil or prof.ForeignBoPCraft(entry, prof.current) ~= nil
        or prof.ForeignWearSkill(entry, prof.current, prof.learned) ~= nil or ns.HardOutdoorQuest(entry) ~= nil
end

-- Les objets des prochains niveaux : les trois suivants et le niveau 60.
-- GearQuest sait donner la liste d'un autre niveau (il le fait pour marquer les
-- nouveautés).
local AHEAD = 3
local ahead = { lists = {} }

local function LevelsAhead()
    local level = UnitLevel("player") or MAX_LEVEL
    local levels = {}
    for l = level + 1, math.min(level + AHEAD, MAX_LEVEL) do
        levels[#levels + 1] = l
    end
    if level + AHEAD < MAX_LEVEL then
        levels[#levels + 1] = MAX_LEVEL
    end
    return levels
end

-- Appelle fn comme si le personnage avait ce niveau. Les caches de GearQuest
-- pour le vrai niveau sont remis en place après.
local function AtLevel(level, fn)
    local gq = _G.GearQuest
    local data, log = gq and gq.Data, gq and gq.Log
    if type(data) ~= "table" or type(log) ~= "table" or gq._listProbeLevel then
        return nil
    end
    local query, band = data._queryCache, data._activeBandCache
    local rankBand, rankCache = log._slotRankBand, log._slotRankCache
    local own = ahead.lists[level]
    gq._listProbeLevel = level
    data._queryCache, data._activeBandCache = own and own.query, own and own.band
    local ok, result = pcall(fn)
    if own then
        own.query, own.band = data._queryCache, data._activeBandCache
    end
    gq._listProbeLevel = nil
    data._queryCache, data._activeBandCache = query, band
    log._slotRankBand, log._slotRankCache = rankBand, rankCache
    return ok and result or nil
end

local function LoadAhead()
    local key = tostring(GQCall("Data", "GetActiveBandCacheKey")) .. ":" .. tostring(UnitLevel("player"))
    if ahead.key ~= key then
        ahead = { key = key, lists = {}, queue = {} }
        local slots = GQCall("Data", "GetSlotsForClass", GQCall(nil, "GetEffectiveClass")) or {}
        for _, level in ipairs(LevelsAhead()) do
            ahead.lists[level] = { slots = {}, shown = {} }
            for _, slotName in ipairs(slots) do
                table.insert(ahead.queue, { level = level, slotName = slotName })
            end
        end
    end
    local dualWield = core.UsesDualWield()
    local total = #ahead.queue
    while #ahead.queue > 0 do
        local job = table.remove(ahead.queue, 1)
        ahead.lists[job.level].slots[job.slotName] = AtLevel(job.level, function()
            return FullList(job.slotName, dualWield)
        end) or {}
        Hours.progress = 0.6 * (1 - #ahead.queue / total)
        Pause()
    end
end

-- Écarté à ce niveau ? Les filtres de GearQuest sont lents : gardé en mémoire.
local function DiscardedAt(level, entry, slotName)
    local shown = ahead.lists[level].shown
    local key = slotName .. ":" .. Hours.ItemKey(entry)
    if shown[key] == nil then
        shown[key] = AtLevel(level, function()
            return Discarded(entry, slotName) and "hidden" or "shown"
        end) or "hidden"
    end
    return shown[key] == "hidden" or core.IsRemoved(entry)
end

function Hours.Candidates()
    local classFile = GQCall(nil, "GetEffectiveClass")
    local slots = classFile and GQCall("Data", "GetSlotsForClass", classFile) or {}
    local dualWield = core.UsesDualWield()
    core.Prof.learned = core.Prof.Learned()
    core.Prof.current = core.Prof.Chosen() or core.Prof.learned
    local mainLink, offLink = GetInventoryItemLink("player", 16), GetInventoryItemLink("player", 17)
    local mainTwo = core.IsTwoHand(mainLink)
    local candidates, listed = {}, 0
    local worn = {
        main = { score = core.Score(mainLink, "MainHand"), link = mainLink },
        off = { score = core.Score(offLink, "SecondaryHand"), link = offLink },
        two = mainTwo and true or false, places = {}, taken = {}, purse = Hours.Purse(),
    }

    for _, slotName in ipairs(slots) do
        local invSlots = GQCall("Data", "GetInventorySlots", slotName) or {}
        -- Ce que l'objet remplacerait : { score, liens }.
        local places = {}
        if slotName == "MainHand" then
            places[1] = { hand = 16, score = core.Score(mainLink, "MainHand"), links = { mainLink }, scoreSlot = "MainHand" }
            if dualWield and not mainTwo then
                places[2] = { hand = 17, score = core.Score(offLink, "SecondaryHand"), links = { offLink }, scoreSlot = "SecondaryHand" }
            end
        elseif slotName ~= "SecondaryHand" or not mainTwo then
            for _, inv in ipairs(invSlots) do
                local link = GetInventoryItemLink("player", inv)
                places[#places + 1] = { score = core.Score(link, slotName), links = { link }, scoreSlot = slotName }
            end
            if slotName ~= "SecondaryHand" and places[1] then
                worn.places[slotName] = {
                    { score = places[1].score, link = places[1].links[1] },
                    places[2] and { score = places[2].score, link = places[2].links[1] } or nil,
                }
            end
        end
        -- level : le niveau où l'objet devient utilisable, nil si c'est déjà
        -- le cas.
        local function Consider(rank, entry, level)
            Pause()
            local twoHand = slotName == "MainHand" and core.IsTwoHand(entry.itemId)
            local allowed = slotName == "MainHand" and dualWield and not twoHand and core.HandsFor(entry.itemId)
            local usable = true
            if slotName == "SecondaryHand" then
                local _, _, _, equipLoc = core.getItemInfoInstant(entry.itemId)
                usable = OFF_HAND[equipLoc] or false
            end
            local link = usable and core.TargetLink(entry)
            local best
            local scores = {}
            if twoHand then
                local base = core.Score(mainLink, "MainHand") + core.Score(offLink, "SecondaryHand")
                scores.MainHand = core.QuickScore(link, "MainHand")
                best = { gain = scores.MainHand - base, links = { mainLink, offLink }, base = base, scoreSlot = "MainHand" }
            elseif usable then
                for _, place in ipairs(places) do
                    if not allowed or allowed[place.hand] then
                        scores[place.scoreSlot] = core.QuickScore(link, place.scoreSlot)
                        local gain = scores[place.scoreSlot] - place.score
                        if not best or gain > best.gain then
                            best = { gain = gain, links = place.links, base = place.score, scoreSlot = place.scoreSlot }
                        end
                    end
                end
            end
            -- Le gain d'abord : les filtres de GearQuest sont plus lents.
            if best and best.gain > 0.05 and not core.IsWorn(entry, slotName == "MainHand" and dualWield and { 16, 17 } or invSlots)
                and not (level and DiscardedAt(level, entry, slotName) or not level and Discarded(entry, slotName)) then
                candidates[#candidates + 1] = {
                    entry = entry, rank = rank, slotName = best.scoreSlot, listSlot = slotName, targetLink = link,
                    baseLinks = best.links, base = best.base, gain = best.gain, rawGain = best.gain, twoHand = twoHand,
                    scores = scores, level = level, unlock = level and Hours.UntilLevel(level) or nil,
                }
            end
        end
        local seen = {}
        for rank, entry in ipairs(#places > 0 and FullList(slotName, dualWield) or {}) do
            listed = listed + 1
            seen[Hours.ItemKey(entry)] = true
            Consider(rank, entry)
        end
        for _, level in ipairs(#places > 0 and LevelsAhead() or {}) do
            local list = ahead.lists[level]
            for rank, entry in ipairs(list and list.slots[slotName] or {}) do
                local key = Hours.ItemKey(entry)
                if not seen[key] then
                    seen[key] = true
                    Consider(rank, entry, level)
                end
            end
        end
    end
    return candidates, listed, worn
end

-- Le score complet (info-bulle comprise) d'un objet déjà chargé. Demande au
-- jeu ceux qui manquent. Renvoie true si son score a changé.
local function Refine(cand)
    cand.asked = true
    if core.IsCached(cand.entry.itemId) then
        local changed = false
        for slotName, quick in pairs(cand.scores) do
            local score = core.Score(cand.targetLink, slotName)
            if score > 0 then
                score = score - (cand.lost or 0)
                cand.scores[slotName] = score
                cand.refined = true
                changed = changed or math.abs(score - quick) > 0.001
            end
        end
        cand.gain = (cand.scores[cand.slotName] or 0) - cand.base
        cand.rawGain = cand.gain
        return changed
    elseif C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, cand.entry.itemId)
    end
end

---------------------------------------------------------------------------
-- Les activités, classées par points par heure
---------------------------------------------------------------------------

local MAX_ACTIVITIES = 40

-- L'objet montré par une activité : ses champs servent à toute la fenêtre.
function Hours.Select(activity, index)
    local item = activity.items[index] or activity.items[1]
    activity.selected = activity.items[index] and index or 1
    local cand = item.cand
    activity.entry, activity.rank, activity.slotName = cand.entry, cand.rank, cand.slotName
    activity.targetLink, activity.baseLinks = cand.targetLink, cand.baseLinks
    activity.gain, activity.rawGain = cand.gain, cand.rawGain
end

---------------------------------------------------------------------------
-- Le chemin : chaque étape est calculée comme si les précédentes étaient
-- faites. « worn » est l'équipement à ce moment : un score et un lien par
-- emplacement ({ main, off, two, places, purse, taken }).
---------------------------------------------------------------------------

local MIN_GAIN = 0.05
-- Le score complet d'un objet coûte environ 1 ms : pas plus par calcul.
local MAX_REFINED = 72

local function CopyWorn(worn)
    local copy = { main = worn.main, off = worn.off, two = worn.two, purse = worn.purse, clock = worn.clock, places = {}, taken = {} }
    for slot, places in pairs(worn.places) do
        copy.places[slot] = { places[1], places[2] }
    end
    for itemId in pairs(worn.taken) do
        copy.taken[itemId] = true
    end
    return copy
end

-- Le gain d'un objet sur cet équipement, et la place qu'il prendrait.
local function GainOn(cand, worn)
    if worn.taken[cand.entry.itemId] then
        return 0
    end
    -- Pas encore le niveau à ce moment du chemin.
    if cand.unlock and worn.clock and cand.unlock > worn.clock then
        return 0
    end
    if cand.twoHand then
        return cand.scores.MainHand - worn.main.score - worn.off.score, "two"
    elseif cand.listSlot == "MainHand" then
        local gain, place = 0, nil
        if cand.scores.MainHand then
            gain, place = cand.scores.MainHand - worn.main.score, "main"
        end
        if cand.scores.SecondaryHand and not worn.two then
            local other = cand.scores.SecondaryHand - worn.off.score
            if not place or other > gain then
                gain, place = other, "off"
            end
        end
        return gain, place
    elseif cand.listSlot == "SecondaryHand" then
        if worn.two then
            return 0
        end
        return cand.scores.SecondaryHand - worn.off.score, "off"
    end
    local places = worn.places[cand.listSlot]
    local index = places[2] and places[2].score < places[1].score and 2 or 1
    return cand.scores[cand.listSlot] - places[index].score, index
end

-- L'objet est obtenu : il prend sa place.
local function Wear(cand, worn)
    local gain, place = GainOn(cand, worn)
    if gain <= MIN_GAIN then
        return
    end
    worn.taken[cand.entry.itemId] = true
    local slotName = place == "off" and "SecondaryHand" or place == "main" and "MainHand" or cand.slotName
    local piece = { score = cand.scores[slotName], link = cand.targetLink, cand = cand }
    if place == "two" then
        worn.main, worn.off, worn.two = piece, { score = 0 }, true
    elseif place == "main" then
        worn.main, worn.two = piece, false
    elseif place == "off" then
        worn.off = piece
    else
        worn.places[cand.listSlot][place] = piece
    end
end

-- L'objet tel qu'une étape le montre : son gain et ce qu'il remplace alors.
local function CandOn(cand, worn)
    local gain, place = GainOn(cand, worn)
    local shown = {}
    for key, value in pairs(cand) do
        shown[key] = value
    end
    shown.gain, shown.rawGain = gain, gain
    if place == "two" then
        shown.baseLinks = { worn.main.link, worn.off.link }
    elseif place == "main" or place == "off" then
        shown.slotName = place == "off" and "SecondaryHand" or "MainHand"
        shown.baseLinks = { worn[place].link }
    elseif place then
        shown.baseLinks = { worn.places[cand.listSlot][place].link }
    end
    return shown
end

-- Le temps pour remettre un enchantement comme celui de l'objet remplacé
-- (Enchants.Replace).
local function RedoHours(cand)
    return cand.redo and cand.redo.hours or 0
end

-- Les objets d'un donjon qui rapportent encore, une seule récompense par quête.
-- Et, par run, le temps à prévoir pour les enchanter à nouveau.
local function RunItems(run, worn, quests)
    local items, best = {}, {}
    for _, item in ipairs(run.items) do
        local gain = GainOn(item.cand, worn)
        local quest = item.way.quest
        if gain > MIN_GAIN and not (quest and quests[quest]) then
            local chance = item.way.chance * item.way.share
            -- Des quêtes à faire une seule fois, avant ou après : la récompense
            -- compte sur tout ce temps (les runs, plus ces quêtes).
            local part = chance * run.hours / (run.hours + chance * item.way.before)
            local row = { item = item, chance = chance, points = gain * part, redo = RedoHours(item.cand) * part }
            if quest and best[quest] then
                if gain > best[quest].gain then
                    items[best[quest].index] = row
                    best[quest].gain = gain
                end
            else
                items[#items + 1] = row
                if quest then
                    best[quest] = { index = #items, gain = gain }
                end
            end
        end
    end
    local points, redo = 0, 0
    for _, row in ipairs(items) do
        points, redo = points + row.points, redo + row.redo
    end
    return items, points, redo
end

local function RateOn(activity, worn, quests)
    if activity.kind == "run" then
        local _, points, redo = RunItems(activity, worn, quests)
        return points / (activity.hours + redo)
    end
    local gain = GainOn(activity.items[1].cand, worn)
    if gain <= MIN_GAIN or activity.way.quest and quests[activity.way.quest] then
        return 0
    end
    return gain / (activity.hours + RedoHours(activity.items[1].cand))
end

local function BuildStep(activity, worn, quests)
    local step = {}
    for key, value in pairs(activity) do
        step[key] = value
    end
    step.worn, step.items = CopyWorn(worn), {}
    if activity.kind == "run" then
        local items, points, redo = RunItems(activity, worn, quests)
        for i, row in ipairs(items) do
            step.items[i] = { cand = CandOn(row.item.cand, worn), way = row.item.way, chance = row.chance, points = row.points }
        end
        table.sort(step.items, function(a, b)
            if a.points ~= b.points then
                return a.points > b.points
            end
            return Hours.ItemKey(a.cand.entry) < Hours.ItemKey(b.cand.entry)
        end)
        step.points, step.rate = points, points / (activity.hours + redo)
    else
        local cand = CandOn(activity.items[1].cand, worn)
        step.items[1] = { cand = cand, way = activity.way }
        step.rate = cand.gain / (activity.hours + RedoHours(cand))
    end
    return step
end

-- L'ordre des activités : la plus rentable d'abord, à chaque étape. Un donjon
-- dure jusqu'à l'objet voulu le plus long à obtenir. wanted : les objets que
-- le chemin garde. emit reçoit chaque activité avant que ses objets soient pris,
-- et renvoie sa durée : un objet d'un prochain niveau attend son heure.
local function WalkPath(activities, start, wanted, emit)
    local worn, quests, left = CopyWorn(start), {}, {}
    worn.clock = 0
    for _, activity in ipairs(activities) do
        for _, item in ipairs(activity.items) do
            if wanted[item.cand] and wanted[item.cand].activity == activity then
                left[#left + 1] = activity
                break
            end
        end
    end
    while #left > 0 do
        Pause()
        local best, bestRate, bestIndex
        for i, activity in ipairs(left) do
            local rate = RateOn(activity, worn, quests)
            if rate > 0 and (not best or rate > bestRate or rate == bestRate and activity.key < best.key) then
                best, bestRate, bestIndex = activity, rate, i
            end
        end
        if not best then
            -- Plus rien à ce niveau : on avance jusqu'au prochain déblocage.
            local nextUnlock
            for _, activity in ipairs(left) do
                for _, item in ipairs(activity.items) do
                    local unlock = item.cand.unlock
                    if unlock and unlock > worn.clock and wanted[item.cand] and (not nextUnlock or unlock < nextUnlock) then
                        nextUnlock = unlock
                    end
                end
            end
            if not nextUnlock then
                break
            end
            worn.clock = nextUnlock
        else
            table.remove(left, bestIndex)
            local taken = {}
            for _, item in ipairs(best.items) do
                local want = wanted[item.cand]
                if want and want.activity == best and GainOn(item.cand, worn) > MIN_GAIN then
                    taken[#taken + 1] = want
                end
            end
            if #taken > 0 then
                local hours = emit(best, bestRate, taken, worn, quests)
                for _, want in ipairs(taken) do
                    Wear(want.cand, worn)
                    if want.way.quest then
                        quests[want.way.quest] = true
                    end
                end
                worn.clock = worn.clock + hours
            end
        end
    end
    return worn
end

-- Le meilleur équipement possible avec ces objets.
local function BestWorn(candidates, start)
    local worn = CopyWorn(start)
    while true do
        Pause()
        local best, bestGain = nil, MIN_GAIN
        for _, cand in ipairs(candidates) do
            local gain = GainOn(cand, worn)
            if gain > bestGain then
                best, bestGain = cand, gain
            end
        end
        if not best then
            return worn
        end
        Wear(best, worn)
    end
end

-- La destination : le meilleur objet de chaque emplacement, quel que soit le
-- temps qu'il demande.
local function Destination(candidates, start, options)
    local worn = BestWorn(candidates, start)
    -- Une deuxième fois, avec le score complet de ces objets.
    for _, piece in ipairs(Hours.Pieces(worn)) do
        if piece.cand and not piece.cand.asked then
            Refine(piece.cand)
        end
    end
    worn = BestWorn(candidates, start)
    local result = { now = 0, goal = 0, rows = {} }
    for _, piece in ipairs(Hours.Pieces(start)) do
        result.now = result.now + piece.score
    end
    for _, piece in ipairs(Hours.Pieces(worn)) do
        result.goal = result.goal + piece.score
        local option = piece.cand and options[piece.cand]
        result.rows[#result.rows + 1] = { slotName = piece.slotName, link = piece.link, cand = piece.cand,
            hours = option and option.hours }
    end
    return result
end

---------------------------------------------------------------------------
-- Les étapes à garder. Pour chaque emplacement, la destination est le meilleur
-- objet. Un objet moins bon ne sert que s'il fait arriver plus vite : ses
-- points accélèrent les combats jusqu'à l'objet suivant, et ce temps gagné
-- doit dépasser celui passé à l'obtenir.
---------------------------------------------------------------------------

-- 1 % de points = 1 % de vitesse de combat. Les combats prennent environ 80 %
-- du temps de jeu, le reste étant des trajets et des pauses.
local FIGHT_SHARE = 0.8
local PASSES = 4

-- Les places de l'équipement qui peuvent s'améliorer : leur score, leur
-- destination et les objets possibles en attendant.
local function BuildSpots(start, options)
    local candidates = {}
    for cand in pairs(options) do
        candidates[#candidates + 1] = cand
    end
    table.sort(candidates, function(a, b)
        return Hours.ItemKey(a.entry) < Hours.ItemKey(b.entry)
    end)
    local goal = BestWorn(candidates, start)
    local spots = {}
    local function Add(key, slotName, base, final, value)
        if not final then
            return
        end
        local spot = { key = key, base = base, final = options[final], list = {} }
        spot.finalValue = value(final)
        for _, cand in ipairs(candidates) do
            local score = cand ~= final and value(cand)
            if score and score > base + MIN_GAIN and (not spot.finalValue or score < spot.finalValue - MIN_GAIN) then
                spot.list[#spot.list + 1] = { option = options[cand], value = score }
            end
        end
        -- Un objet moins bon et plus long qu'un autre ne sert jamais.
        local function Ready(row)
            return row.option.hours + RedoHours(row.option.cand) + (row.option.cand.unlock or 0)
        end
        table.sort(spot.list, function(a, b)
            if Ready(a) ~= Ready(b) then
                return Ready(a) < Ready(b)
            elseif a.value ~= b.value then
                return a.value > b.value
            end
            return Hours.ItemKey(a.option.cand.entry) < Hours.ItemKey(b.option.cand.entry)
        end)
        local kept, best = {}, 0
        for _, row in ipairs(spot.list) do
            if row.value > best then
                kept[#kept + 1] = row
                best = row.value
            end
        end
        spot.list = kept
        spots[#spots + 1] = spot
    end
    Add("main", "MainHand", start.main.score, goal.main.cand, function(cand)
        if cand.listSlot ~= "MainHand" or not cand.scores.MainHand then
            return nil
        end
        -- Une arme à deux mains prend aussi la place de la main gauche.
        return cand.scores.MainHand - (cand.twoHand and start.off.score or 0)
    end)
    if not start.two then
        -- Si la destination est une arme à deux mains, la main gauche sert
        -- jusqu'à elle.
        Add("off", "SecondaryHand", start.off.score, goal.off.cand or goal.two and goal.main.cand, function(cand)
            return not cand.twoHand and cand.scores.SecondaryHand or nil
        end)
    end
    for slotName, places in pairs(start.places) do
        for i, piece in ipairs(places) do
            Add(slotName .. i, slotName, piece.score, goal.places[slotName][i].cand, function(cand)
                return cand.listSlot == slotName and cand.scores[slotName] or nil
            end)
        end
    end
    table.sort(spots, function(a, b)
        return a.key < b.key
    end)
    return spots
end

-- Les réglages lus une fois par calcul : ils servent des milliers de fois.
local settings = {}

-- Le temps d'un achat une fois l'or disponible retiré.
local function HoursWith(option, gold)
    local copper = option.way.copper or 0
    local perHour = settings.gold
    local used = math.min(copper, gold)
    if used <= 0 or not perHour then
        return option.hours, 0
    end
    return math.max(MIN_HOURS, option.hours - used / COPPER_PER_GOLD / perHour), used
end

-- De même pour l'enchantement à remettre sur l'objet.
local function RedoWith(option, gold)
    local redo = option.cand.redo
    if not redo then
        return 0, 0
    end
    local used = settings.gold and math.min(redo.copper, gold) or 0
    if used <= 0 then
        return redo.hours, 0
    end
    return math.max(0, redo.hours - used / COPPER_PER_GOLD / settings.gold), used
end

-- Les points de l'équipement à ce moment du chemin.
local function ScoreAt(plan, time)
    if plan.scoreAt[time] then
        return plan.scoreAt[time]
    end
    local score, now = plan.score, 0
    for _, step in ipairs(plan.steps) do
        now = now + step.hours
        if now > time then
            break
        end
        score = score + step.gain
    end
    plan.scoreAt[time] = score
    return score
end

-- Quand on commence à chercher l'objet : les activités plus rentables passent
-- avant lui, et il faut avoir le niveau.
local function TurnOf(option, gain, plan)
    local rate = math.max(gain / (option.hours + RedoHours(option.cand)), plan.rates[option.activity] or 0)
    local turn = 0
    for _, step in ipairs(plan.steps) do
        if step.rate > rate and step.activity ~= option.activity then
            turn = turn + step.hours
        end
    end
    return math.max(turn, option.cand.unlock or 0)
end

-- L'attente avant d'avoir l'objet. Un raid ne se fait qu'une fois par semaine :
-- les étapes d'avant servent pendant toutes ces semaines de jeu.
local function WaitFor(option, hours)
    local weeks = option.way.weeks
    if option.activity.kind == "run" and Hours.IsRaid(option.activity.instance) then
        weeks = (option.hours - option.way.before) / option.activity.hours
    end
    return weeks and math.max(hours, (weeks - 1) * settings.week) or hours
end

-- Ce que coûte une étape. Un achat : son prix en entier, or disponible ou non.
-- Un donjon sert à tous ses objets : chacun paie sa part, et rien pour le temps
-- que les autres emplacements y passent déjà.
local function StepCost(option, index, plan)
    if option.activity.kind ~= "run" then
        return option.hours
    end
    local planned = 0
    for other, hours in pairs(plan.runs[option.activity] or {}) do
        if other ~= index then
            planned = math.max(planned, hours)
        end
    end
    return math.max(0, option.hours - planned) * option.part
end

-- Le meilleur chemin d'une place : la destination seule, ou jusqu'à trois
-- étapes avant elle. L'or disponible ne change que l'attente.
local function BestChain(spot, index, gold, plan, busy)
    local finalGain = (spot.finalValue or spot.base) - spot.base
    -- Calculés une fois par place : on essaie des centaines de chemins.
    local finalTurn = TurnOf(spot.final, finalGain, plan)
    for _, row in ipairs(spot.list) do
        row.turn = TurnOf(row.option, row.value - spot.base, plan)
        row.cost = StepCost(row.option, index, plan) + RedoHours(row.option.cand)
    end
    local function Try(chain)
        local left, net, spent = gold, 0, 0
        local before, gain
        for i = 1, #chain + 1 do
            local row = chain[i]
            local option = row and row.option or spot.final
            local own, used = HoursWith(option, left)
            local redo, paid = RedoWith(option, left - used)
            left, spent = left - used - paid, spent + used + paid
            local value = row and row.value - spot.base or finalGain
            local at = (row and row.turn or finalTurn) + WaitFor(option, own) + redo
            if before then
                if at <= before then
                    -- L'objet suivant arrive avant : cette étape ne sert pas.
                    return nil, spent
                end
                -- Les points portés pendant l'attente accélèrent les combats.
                net = net + FIGHT_SHARE * gain / ScoreAt(plan, before) * (at - before)
            end
            if row then
                net = net - row.cost
            end
            before, gain = at, value
        end
        return net, spent
    end
    local best, bestNet = {}, 0
    local _, bestSpent = Try(best)
    local function Extend(chain, from)
        for i = from, #spot.list do
            if not busy[spot.list[i].option.cand] then
                local longer = { chain[1], chain[2], chain[3] }
                longer[#chain + 1] = spot.list[i]
                local net, spent = Try(longer)
                if net and net > bestNet + 0.0001 then
                    best, bestNet, bestSpent = longer, net, spent
                end
                if #longer < 3 then
                    Extend(longer, i + 1)
                end
            end
        end
    end
    Extend({}, 1)
    return best, bestSpent
end

-- L'or se partage entre les emplacements, à parts égales. Ce qu'une place
-- n'utilise pas profite aux autres.
local function ShareGold(wants, gold)
    local shares, open = {}, {}
    for i, want in ipairs(wants) do
        shares[i] = 0
        if want > 0 then
            open[#open + 1] = i
        end
    end
    table.sort(open, function(a, b)
        return wants[a] < wants[b]
    end)
    for n, i in ipairs(open) do
        shares[i] = math.min(wants[i], gold / (#open - n + 1))
        gold = gold - shares[i]
    end
    return shares
end

-- Choisit les étapes de toutes les places. Chaque passage utilise l'attente
-- calculée par le précédent.
local function ChooseSteps(activities, start, options, score)
    local spots = BuildSpots(start, options)
    local chains, shares = {}, {}
    for pass = 1, PASSES do
        local wanted = {}
        for i, spot in ipairs(spots) do
            wanted[spot.final.cand] = wanted[spot.final.cand] or spot.final
            for _, row in ipairs(chains[i] or {}) do
                wanted[row.option.cand] = row.option
            end
        end
        local plan = { steps = {}, rates = {}, runs = {}, score = score, scoreAt = {} }
        local left = {}
        local spotOf = {}
        for i, spot in ipairs(spots) do
            left[i] = shares[i] or 0
            spotOf[spot.final.cand] = spotOf[spot.final.cand] or i
            for _, row in ipairs(chains[i] or {}) do
                spotOf[row.option.cand] = i
            end
        end
        WalkPath(activities, start, wanted, function(activity, rate, taken, worn)
            local hours, gain, redo = 0, 0, 0
            for _, want in ipairs(taken) do
                local i = spotOf[want.cand]
                local own, used = HoursWith(want, left[i])
                local more, paid = RedoWith(want, left[i] - used)
                left[i], redo = left[i] - used - paid, redo + more
                hours = math.max(hours, own)
                if activity.kind == "run" then
                    plan.runs[activity] = plan.runs[activity] or {}
                    plan.runs[activity][i] = math.max(plan.runs[activity][i] or 0, own)
                end
                gain = gain + GainOn(want.cand, worn)
            end
            hours = hours + redo
            plan.steps[#plan.steps + 1] = { activity = activity, rate = rate, hours = hours, gain = gain }
            plan.rates[activity] = rate
            return hours
        end)
        if pass == PASSES then
            return { wanted = wanted }
        end
        -- Ce que chaque place dépenserait avec tout l'or, puis avec sa part.
        local wants = {}
        for i, spot in ipairs(spots) do
            Pause()
            local _, spent = BestChain(spot, i, start.purse, plan, {})
            wants[i] = spent
        end
        shares, chains = ShareGold(wants, start.purse), {}
        local busy = {}
        for _, spot in ipairs(spots) do
            busy[spot.final.cand] = true
        end
        for i, spot in ipairs(spots) do
            Pause()
            chains[i] = BestChain(spot, i, shares[i], plan, busy)
            for _, row in ipairs(chains[i]) do
                busy[row.option.cand] = true
            end
        end
    end
end

-- Les objets portés, place par place.
local function Places(worn)
    local places = { main = { worn.main, "MainHand" } }
    if not worn.two then
        places.off = { worn.off, "SecondaryHand" }
    end
    for slotName, list in pairs(worn.places) do
        for i, piece in ipairs(list) do
            places[slotName .. i] = { piece, slotName }
        end
    end
    return places
end

local function BuildPath(activities, start, options, score)
    settings.gold, settings.week = GoldPerHour(), Hours.Options().week
    local refined, plan = 0, nil
    for _ = 1, 3 do
        plan = ChooseSteps(activities, start, options, score)
        local changed = false
        for cand in pairs(plan.wanted) do
            if not cand.asked and refined < MAX_REFINED then
                Pause()
                refined = refined + 1
                changed = Refine(cand) or changed
            end
        end
        if not changed then
            break
        end
    end
    local open, path, purse = {}, {}, start.purse
    for _, activity in ipairs(activities) do
        -- Un raid déjà fait cette semaine compte dans l'attente, mais n'est pas
        -- proposé.
        if not activity.locked then
            open[#open + 1] = activity
        end
    end
    -- Quel objet est porté, et de quand à quand : Enchants.lua s'en sert.
    local segments, current, arrivals, last = {}, {}, {}, { index = 0, done = 0 }
    local function Follow(worn)
        local places = Places(worn)
        for key, segment in pairs(current) do
            local place = places[key]
            if not place or place[1] ~= segment.piece then
                segment.till = place and place[1].cand and arrivals[place[1].cand] or last.done
                segment.gone = last.index
                current[key] = nil
            end
        end
        for key, place in pairs(places) do
            if not current[key] then
                current[key] = { key = key, slotName = place[2], piece = place[1], after = last.index, from = last.done, hidden = last.hidden }
                segments[#segments + 1] = current[key]
            end
        end
    end
    local final = WalkPath(open, start, plan.wanted, function(activity, _, taken, worn, quests)
        Follow(worn)
        local step = BuildStep(activity, worn, quests)
        step.won = 0
        for _, want in ipairs(taken) do
            step.won = step.won + GainOn(want.cand, worn)
        end
        -- L'or qu'il restera après les étapes précédentes. Les parts par
        -- emplacement ne servent qu'à choisir les étapes.
        step.purse = purse
        -- La durée jusqu'aux objets voulus, et le niveau s'ils l'attendent tous.
        local hours, level = 0, MAX_LEVEL
        for _, want in ipairs(taken) do
            hours = math.max(hours, (HoursWith(want, purse)))
            level = math.min(level, want.cand.level or 0)
        end
        if level > 0 then
            step.level, step.unlock = level, taken[1].cand.unlock
            for _, want in ipairs(taken) do
                step.unlock = math.min(step.unlock, want.cand.unlock)
            end
        end
        if activity.kind == "single" then
            purse = math.max(0, purse - (activity.way.copper or 0))
        end
        -- Les objets du niveau 60 servent au calcul, mais ne sont montrés que
        -- lorsqu'il est proche.
        local hidden = step.level and step.level > (UnitLevel("player") or MAX_LEVEL) + AHEAD
        if not hidden then
            path[#path + 1] = step
        end
        for _, want in ipairs(taken) do
            local wait = HoursWith(want, step.purse)
            arrivals[want.cand] = worn.clock + WaitFor(want, wait)
        end
        step.done, step.spend = worn.clock + hours, hours
        last = { index = #path, done = step.done, hidden = hidden }
        return hours
    end)
    Follow(final)
    -- Listes de GearQuest pas encore prêtes : on ne sait pas ce qui sera remplacé.
    if not ns.Enchants or #activities == 0 then
        return path
    end
    -- Un raid déjà fait cette semaine remplacera l'objet plus tard.
    local everything = Places(WalkPath(activities, start, plan.wanted, function(_, _, taken)
        local hours = 0
        for _, want in ipairs(taken) do
            hours = math.max(hours, (HoursWith(want, start.purse)))
        end
        return hours
    end))
    -- Avant le niveau 57, on ne connaît que les objets des trois prochains
    -- niveaux et du niveau 60 : une amélioration doit servir d'ici là.
    local level = (UnitLevel("player") or MAX_LEVEL) + AHEAD
    local horizon = level < MAX_LEVEL and Hours.UntilLevel(level) or nil
    local shown = {}
    for _, segment in ipairs(segments) do
        local place = everything[segment.key]
        if not segment.till and not (place and place[1].cand == segment.piece.cand) then
            segment.till = segment.from + settings.week
        end
        if horizon then
            segment.till = math.min(segment.till or horizon, horizon)
        end
        if not segment.hidden and segment.piece.link then
            shown[#shown + 1] = segment
        end
    end
    path = ns.Enchants.Insert(path, shown, score)
    purse = start.purse
    for _, step in ipairs(path) do
        step.purse = purse
        if step.kind == "single" then
            purse = math.max(0, purse - (step.way.copper or 0))
        end
    end
    return path
end

-- Toutes les pièces d'un équipement, dans l'ordre des emplacements.
function Hours.Pieces(worn)
    local pieces = {}
    local function Add(piece, slotName)
        pieces[#pieces + 1] = { score = piece.score, link = piece.link, cand = piece.cand, slotName = slotName }
    end
    for _, slotName in ipairs(GQCall("Data", "GetSlotsForClass", GQCall(nil, "GetEffectiveClass")) or {}) do
        if slotName == "MainHand" then
            Add(worn.main, slotName)
        elseif slotName == "SecondaryHand" then
            if not worn.two then
                Add(worn.off, slotName)
            end
        else
            for _, piece in ipairs(worn.places[slotName] or {}) do
                Add(piece, slotName)
            end
        end
    end
    return pieces
end

-- Tout calculer. Renvoie les activités, en attente (liste de GearQuest pas
-- encore prête), et range dans Hours.unknown les objets sans estimation.
function Hours.Evaluate()
    Hours.CopyRuns()
    Hours.progress = 0
    LoadAhead()
    Hours.progress = 0.6
    Hours.ReadBags()
    Hours.ReadGearScore()
    local candidates, listed, worn = Hours.Candidates()
    -- Publiés à la fin seulement : la fenêtre garde l'ancien résultat pendant
    -- le calcul.
    local listUnknown = {}
    local runs, singles, unknown, asks = {}, {}, {}, {}
    local bySlot = {}

    -- La façon la plus rapide d'avoir chaque objet.
    local options = {}

    local function Reach(cand, hours, way, activity)
        if not cand.level then
            local slot = cand.listSlot
            bySlot[slot] = bySlot[slot] or {}
            table.insert(bySlot[slot], { gain = cand.gain, hours = hours, cand = cand })
        end
        if not options[cand] or hours < options[cand].hours then
            options[cand] = { cand = cand, hours = hours, way = way, activity = activity, part = 1 }
        end
    end

    Hours.progress = 0.8
    for _, cand in ipairs(candidates) do
        Pause()
        local ways = Hours.WaysFor(cand.entry)
        local known, noGold, ask = false, false, nil
        local goldRate = GoldPerHour()
        for _, way in ipairs(ways or {}) do
            -- Le prix d'un objet d'un prochain niveau n'est pas demandé tout de
            -- suite : on prend le plus bas connu, toutes variantes confondues.
            if cand.level and way.kind == "price" and way.floor and goldRate then
                local hours = math.max(way.floor / COPPER_PER_GOLD / goldRate, MIN_HOURS)
                way = { kind = "single", hours = hours, copper = way.floor, reliability = "low",
                    steps = { { kind = "auction", copper = way.floor, hours = hours, onSale = true } } }
            end
            if way.kind == "run" then
                known = true
                local run = runs[way.key]
                if not run then
                    local hours, measured = Hours.RunHours(way.key)
                    run = { kind = "run", key = "run:" .. way.key, instance = way.key, hours = hours, measured = measured,
                        items = {}, locked = RaidDone(way.key) }
                    runs[way.key] = run
                end
                table.insert(run.items, { cand = cand, way = way })
                if way.chance * way.share > 0 then
                    Reach(cand, run.hours / (way.chance * way.share) + way.before, way, run)
                end
            elseif way.kind == "single" then
                known = true
                local single = {
                    kind = "single", key = cand.listSlot .. ":" .. Hours.ItemKey(cand.entry), hours = way.hours, way = way,
                    items = { { cand = cand, way = way } }, reliability = way.reliability, rate = cand.gain / way.hours,
                }
                singles[#singles + 1] = single
                Reach(cand, way.hours, way, single)
            elseif way.kind == "absent" or way.kind == "locked" then
                -- Pas en vente en ce moment, ou raid pas encore à la portée du
                -- joueur : ni estimé, ni demandé.
                known = true
            elseif way.kind == "nogold" then
                noGold = true
            elseif way.kind == "price" then
                ask = way
            end
        end
        if ways and not known and not noGold and not cand.level then
            local row = { cand = cand, gain = cand.gain, ask = ask ~= nil, floor = ask and ask.floor }
            table.insert(row.ask and asks or unknown, row)
        end
    end

    Hours.progress = 0.9
    local activities = singles
    for _, run in pairs(runs) do
        activities[#activities + 1] = run
    end
    -- Seulement les objets que l'add-on sait estimer : la fenêtre montre ainsi
    -- la même destination que le chemin.
    local reachable = {}
    for _, cand in ipairs(candidates) do
        if options[cand] then
            reachable[#reachable + 1] = cand
        end
    end
    local destination = Destination(reachable, worn, options)
    -- Après la destination : elle compare les objets seuls.
    if ns.Enchants then
        ns.Enchants.Replace(reachable, destination, options)
    end
    -- La part de chaque objet dans les points d'un donjon.
    for _, run in pairs(runs) do
        local _, points = RunItems(run, worn, {})
        for _, item in ipairs(run.items) do
            local option = options[item.cand]
            if option.activity == run and points > 0 then
                option.part = math.min(1, math.max(0, item.cand.gain) * item.way.chance * item.way.share / points)
            end
        end
    end
    -- Un personnage presque nu : la moindre pièce ne double pas sa vitesse. On
    -- le compare au meilleur équipement de son niveau.
    local current, best = {}, 0
    for _, cand in ipairs(reachable) do
        if not cand.level then
            current[#current + 1] = cand
        end
    end
    for _, piece in ipairs(Hours.Pieces(BestWorn(current, worn))) do
        best = best + piece.score
    end
    local results = BuildPath(activities, worn, options, math.max(destination.now, best / 4, 1))
    if ns.Enchants then
        ns.Enchants.Finish(destination, Hours.Pieces(worn))
    end
    for _, activity in ipairs(results) do
        Hours.Select(activity, 1)
        if activity.kind == "run" then
            local known = activity.items[1].way.known
            activity.reliability = activity.measured > 0 and known and "good"
                or (activity.measured > 0 or known) and "average" or "low"
        end
    end

    -- Les prix à saisir : tous les objets utiles dont TradeSkillMaster ne
    -- connaît pas le prix (ceux à variantes). Le plus prometteur d'abord, au
    -- prix de départ : le joueur peut s'arrêter quand il veut.
    local gold = GoldPerHour()
    for _, row in ipairs(asks) do
        row.rate = gold and row.floor and row.gain / math.max(row.floor / COPPER_PER_GOLD / gold, MIN_HOURS) or 0
        table.insert(listUnknown, row)
    end
    -- Regroupés par suffixe, le joueur garde le même dans sa recherche. Le
    -- groupe de l'objet le plus prometteur passe en premier.
    local groupRate = {}
    for _, row in ipairs(asks) do
        row.suffix = row.cand.entry.suffix or ""
        groupRate[row.suffix] = math.max(groupRate[row.suffix] or 0, row.rate)
    end
    -- Puis les objets dont la durée est inconnue.
    for _, row in ipairs(unknown) do
        table.insert(listUnknown, row)
    end
    table.sort(listUnknown, function(a, b)
        if a.ask ~= b.ask then
            return a.ask
        elseif a.ask and a.suffix ~= b.suffix then
            if groupRate[a.suffix] ~= groupRate[b.suffix] then
                return groupRate[a.suffix] > groupRate[b.suffix]
            end
            return a.suffix < b.suffix
        elseif a.ask and a.rate ~= b.rate then
            return a.rate > b.rate
        elseif a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return Hours.ItemKey(a.cand.entry) < Hours.ItemKey(b.cand.entry)
    end)
    Hours.plannedPurse = worn.purse
    Hours.bySlot, Hours.unknown, Hours.destination, Hours.needGold = bySlot, listUnknown, destination, not GoldPerHour()
    return results, listed == 0
end

-- Les objets qui rapportent plus que celui-ci au même emplacement, mais moins
-- de points par heure : pourquoi ils ne sont pas conseillés d'abord.
function Hours.BetterItems(activity)
    local item = activity.items[activity.selected]
    local cand = item and item.cand
    if not cand or activity.enchant then
        return {}
    end
    local best = {}
    local own = Hours.ItemKey(cand.entry)
    for _, other in ipairs(Hours.bySlot and Hours.bySlot[cand.listSlot] or {}) do
        local key = Hours.ItemKey(other.cand.entry)
        local gain = GainOn(other.cand, activity.worn)
        if key ~= own and gain > cand.gain and gain / (other.hours + RedoHours(other.cand)) < activity.rate
            and (not best[key] or other.hours < best[key].hours) then
            best[key] = { cand = other.cand, gain = gain, hours = other.hours }
        end
    end
    local list = {}
    for _, other in pairs(best) do
        list[#list + 1] = other
    end
    table.sort(list, function(a, b)
        return a.gain / a.hours > b.gain / b.hours
    end)
    return list
end

-- La porte verrouillée de Barrow Deeps concerne-t-elle cet objet ?
function Hours.BehindLockedDoor(entry)
    -- GearQuest ne nomme pas les boss des jetons de mains et de jambes.
    if ns.QuestRules.TokenBehindDoor(entry) then
        return true
    end
    if entry.zone ~= "Barrow Deeps" or type(entry.npc) ~= "string" then
        return false
    end
    local npc = entry.npc:lower()
    for _, name in ipairs(LOCKED_BOSSES) do
        if npc:find(name, 1, true) then
            return true
        end
    end
    return false
end

-- Pour Enchants.lua et QuestRules.lua.
for key, value in pairs({ RegionPrice = Hours.RegionPrice, ReputationNeeds = ReputationNeeds, CurrencyCount = CurrencyCount,
    MarketPrice = MarketPrice, OwnedCount = OwnedCount, GoldPerHour = GoldPerHour, Pause = Pause,
    MIN_HOURS = MIN_HOURS, FIGHT_SHARE = FIGHT_SHARE }) do
    Hours.shared[key] = value
end
Hours.FactionName = FactionName
Hours.COPPER_PER_GOLD = COPPER_PER_GOLD

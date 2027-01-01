-- Gear Autopilot : le temps des quêtes qui demandent autre chose que d'y aller.
--   1) La suite du palier 0.5 (Deliana ou Mokvar) : donjons, pièces du palier 0,
--      composants et or.
--   2) Les prix de la foire de Sombrelune : des tickets contre des objets qui
--      s'achètent.
--   3) Les jetons du palier 1 : un raid, puis la quête de Loren Ravenlock.
--   4) Ce qui n'est pas encore dans le jeu.
-- Chargé après Hours.lua, qui l'appelle (WaysFor) ; GearAutopilot.lua s'en sert
-- pour les étapes de la suite (BaseSteps).

local _, ns = ...
local core, Hours = ns.core, ns.Hours
local shared = Hours.shared
local COPPER_PER_GOLD = Hours.COPPER_PER_GOLD

local Rules = {}
ns.QuestRules = Rules

local function Price(itemId)
    return shared.MarketPrice(itemId) or shared.RegionPrice(itemId)
end

local function ItemName(itemId, name)
    return C_Item and C_Item.GetItemInfo and (C_Item.GetItemInfo(itemId)) or name
end

---------------------------------------------------------------------------
-- 1) La suite du palier 0.5
---------------------------------------------------------------------------

-- Quatre quêtes ont un numéro par classe et par camp. La première de chaque
-- camp, dans l'ordre des classes ; les suivantes viennent 16 numéros après. Le
-- chaman de l'Alliance et le paladin de la Horde, nouveaux dans Forever, ont
-- des numéros à part.
local CLASSES = {
    Alliance = { DRUID = 84147, HUNTER = 84148, MAGE = 84149, PALADIN = 84150, PRIEST = 84151, ROGUE = 84152,
        WARLOCK = 84153, WARRIOR = 84154 },
    Horde = { DRUID = 84155, HUNTER = 84156, MAGE = 84157, PRIEST = 84158, ROGUE = 84159, SHAMAN = 84160,
        WARLOCK = 84161, WARRIOR = 84162 },
}
local APART = { Alliance = { SHAMAN = 97447 }, Horde = { PALADIN = 97411 } }

-- Les pièces du palier 0 : tête, épaules, torse, poignets, mains, taille,
-- jambes, pieds.
local PIECES = {
    WARRIOR = { 16731, 16733, 16730, 16735, 16737, 16736, 16732, 16734 },
    PALADIN = { 16727, 16729, 16726, 16722, 16724, 16723, 16728, 16725 },
    HUNTER = { 16677, 16679, 16674, 16681, 16676, 16680, 16678, 16675 },
    ROGUE = { 16707, 16708, 16721, 16710, 16712, 16713, 16709, 16711 },
    PRIEST = { 16693, 16695, 16690, 16697, 16692, 16696, 16694, 16691 },
    SHAMAN = { 16667, 16669, 16666, 16671, 16672, 16673, 16668, 16670 },
    MAGE = { 16686, 16689, 16688, 16683, 16684, 16685, 16687, 16682 },
    WARLOCK = { 16698, 16701, 16700, 16703, 16705, 16702, 16699, 16704 },
    DRUID = { 16720, 16718, 16706, 16714, 16717, 16716, 16719, 16715 },
}

-- Les quêtes, dans l'ordre. id : le numéro, ou un par camp ; class : celles à un
-- numéro par classe (1 à 4) ; any : une seule de ces quêtes, tirée au hasard
-- (absente des étapes affichées). Ce qu'elles demandent : pieces (palier 0),
-- gold, buy ({ objet, nombre, nom }), runs (donjons), reputation. Une quête sans
-- donjon compte comme une quête en extérieur.
local SUITE = {
    { class = 1, name = "An Earnest Proposition", pieces = { 4 }, gold = 20 },
    { id = { Alliance = 8922, Horde = 8923 }, name = "A Supernatural Device" },
    { id = 8921, name = "The Ectoplasmic Distiller", gold = 40, buy = {
        { 16006, 1, "Delicate Arcanite Converter" }, { 16203, 4, "Greater Eternal Essence" }, { 13423, 10, "Stonescale Oil" } } },
    { id = 8924, name = "Hunting for Ectoplasm" },
    { id = 8925, name = "A Portable Power Source" },
    { id = 8928, name = "A Shifty Merchant", gold = 40 },
    { id = { Alliance = 8977, Horde = 8978 }, name = { Alliance = "Return to Deliana", Horde = "Return to Mokvar" } },
    { class = 2, name = "Just Compensation", pieces = { 5, 6 } },
    { id = { Alliance = 8929, Horde = 8930 }, name = "In Search of Anthion" },
    { id = 8945, name = "Dead Man's Plea", runs = { "Stratholme: Undead" } },
    { id = 8946, name = "Proof of Life" },
    { id = 8947, name = "Anthion's Strange Request", buy = {
        { 11371, 3, "Dark Iron Bar" }, { 12810, 20, "Enchanted Leather" }, { 14342, 3, "Mooncloth" }, { 15407, 4, "Cured Rugged Hide" } } },
    { id = 8948, name = "Anthion's Old Friend" },
    { id = 8949, name = "Falrin's Vendetta", runs = { "Dire Maul: North" } },
    { id = 8950, name = "The Instigator's Enchantment", runs = { "Dire Maul: West" }, buy = {
        { 20520, 4, "Dark Rune" }, { 14344, 8, "Large Brilliant Shard" } } },
    { id = 9015, name = "The Challenge", runs = { "Blackrock Depths" } },
    { class = 3, name = "Anthion's Parting Words", pieces = { 8, 7, 2 } },
    { id = 8960, name = "Bodley's Unfortunate Fate" },
    { id = 8961, name = "Three Kings of Flame", runs = { "Blackrock Depths", "Upper Blackrock Spire" },
        reputation = { { "Argent Dawn", "Honored" } } },
    { any = { 8962, 8963, 8964, 8965 } },
    { any = { 8966, 8967, 8968, 8969 }, summon = true },
    { id = 8970, name = "I See Alcaz Island In Your Future...", any = { 8970 } },
    { any = { 8985, 8986, 8987, 8988 } },
    { any = { 8989, 8990, 8991, 8992 }, summon = true },
    { id = 8994, name = "Final Preparations", runs = { "Lower Blackrock Spire" }, buy = { { 13512, 1, "Flask of Supreme Power" } } },
    { id = 8995, name = "Mea Culpa, Lord Valthalak", runs = { "Upper Blackrock Spire" } },
    { id = 8996, name = "Return to Bodley" },
    { id = { Alliance = 8997, Horde = 8998 }, name = "Back to the Beginning" },
    { class = 4, name = "Saving the Best for Last", pieces = { 1, 3 } },
}
-- Les quatre esprits à invoquer : chacun dans son donjon, un seul au hasard.
local SUMMONS = { "Lower Blackrock Spire", "Dire Maul: East", "Stratholme: Living", "Scholomance" }

-- Le rang dans la suite de chaque quête, toutes classes et tous camps.
local RANK = {}
for rank, row in ipairs(SUITE) do
    if row.class then
        for _, side in pairs(CLASSES) do
            for _, id in pairs(side) do
                RANK[id + 16 * (row.class - 1)] = rank
            end
        end
        for _, side in pairs(APART) do
            for _, id in pairs(side) do
                RANK[id + row.class - 1] = rank
            end
        end
    elseif row.any then
        for _, id in ipairs(row.any) do
            RANK[id] = rank
        end
    elseif type(row.id) == "table" then
        RANK[row.id.Alliance], RANK[row.id.Horde] = rank, rank
    else
        RANK[row.id] = rank
    end
end
-- Ancien numéro (druide) par lequel GearQuest commence la suite de Falrin.
RANK[8926] = 8

-- Le numéro de cette quête pour le joueur, ou nil.
local function PlayerQuest(row)
    local side = UnitFactionGroup("player")
    if row.class then
        local _, class = UnitClass("player")
        local usual = CLASSES[side] and CLASSES[side][class]
        local apart = APART[side] and APART[side][class]
        return usual and usual + 16 * (row.class - 1) or apart and apart + row.class - 1 or nil
    end
    return type(row.id) == "table" and row.id[side] or type(row.id) == "number" and row.id or nil
end

local stepsCache = setmetatable({}, { __mode = "k" })

-- Les étapes de GearQuest, remises aux numéros du joueur et depuis le début de
-- la suite : pour un chaman de l'Alliance, GearQuest n'a que celles de la Horde.
-- Les autres suites sont rendues telles quelles.
function Rules.Steps(steps)
    local last = type(steps) == "table" and steps[#steps]
    local rank = type(last) == "table" and RANK[tonumber(last[1])]
    if not rank then
        return steps
    end
    if stepsCache[steps] then
        return stepsCache[steps]
    end
    local side = UnitFactionGroup("player")
    local list = {}
    for i = 1, rank do
        local row = SUITE[i]
        if not row.any then
            local id = PlayerQuest(row)
            if not id then
                return steps
            end
            list[#list + 1] = { id, type(row.name) == "table" and row.name[side] or row.name }
        end
    end
    stepsCache[steps] = list
    return list
end

-- Les quêtes déjà faites : en avoir fait ou pris une veut dire que celles
-- d'avant le sont. Renvoie le rang de la première qui reste.
local function FirstLeft(rank)
    for i = rank, 1, -1 do
        local row = SUITE[i]
        for _, id in ipairs(row.any or { PlayerQuest(row) }) do
            if core.IsQuestDone(id) then
                return i + 1
            elseif core.QuestLogIndex(id) then
                return i
            end
        end
    end
    return 1
end

-- La façon la plus rapide d'avoir une pièce du palier 0 : way, heures. Sinon
-- nil, et true s'il ne manque que l'or par heure.
local function PieceWay(itemId)
    local entry = (core.GQCall("Data", "GetEntriesByItemId", itemId) or {})[1]
    local best, bestHours, noGold
    for _, way in ipairs(entry and Hours.WaysFor(entry) or {}) do
        local hours
        if way.kind == "run" and way.chance * way.share > 0 then
            hours = Hours.RunHours(way.key) / (way.chance * way.share) + way.before
        elseif way.kind == "single" then
            hours = way.hours
        end
        noGold = noGold or way.kind == "nogold"
        if hours and (not bestHours or hours < bestHours) then
            best, bestHours = way, hours
        end
    end
    return best, bestHours or noGold, entry
end

-- Renvoie si l'objet vient de cette suite, puis la façon de l'avoir (nil : pas
-- d'estimation).
function Rules.Tier05Way(entry)
    local quests = core.ChainSteps(entry)
    local last = type(quests) == "table" and quests[#quests]
    local rank = last and RANK[last[1]]
    if not rank then
        return false
    end
    local gold = shared.GoldPerHour()
    if not gold then
        return true, { kind = "nogold" }
    end
    local _, class = UnitClass("player")
    local steps, hours = {}, 0
    local function step(row)
        hours = hours + row.hours
        steps[#steps + 1] = row
    end
    local copper, bought = 0, {}
    local function buy(name, price)
        copper = copper + price
        bought[#bought + 1] = name
    end

    local outdoor, pay, summons, runs, order = 0, 0, 0, {}, {}
    for i = FirstLeft(rank), rank do
        local row = SUITE[i]
        for _, slot in ipairs(row.pieces or {}) do
            local itemId = PIECES[class] and PIECES[class][slot]
            if not itemId then
                return true, nil
            end
            if shared.OwnedCount(itemId) == 0 then
                local way, time, piece = PieceWay(itemId)
                if not way then
                    return true, time and { kind = "nogold" } or nil
                end
                local name = ItemName(itemId, piece.name or "")
                if way.kind == "run" then
                    step({ kind = "collect", name = name, count = 1, instance = way.key, chance = way.chance,
                        runs = math.ceil(1 / (way.chance * way.share)), hours = time })
                elseif way.copper then
                    buy("1 × " .. name, way.copper)
                else
                    for _, part in ipairs(way.steps) do
                        step(part)
                    end
                end
            end
        end
        for _, need in ipairs(row.buy or {}) do
            local missing = math.max(0, need[2] - shared.OwnedCount(need[1]))
            if missing > 0 then
                local price = Price(need[1])
                if not price then
                    return true, nil
                end
                buy(missing .. " × " .. ItemName(need[1], need[3]), price * missing)
            end
        end
        if row.reputation then
            local needs, known = shared.ReputationNeeds(row.reputation)
            if not known then
                return true, nil
            end
            for _, need in ipairs(needs) do
                step({ kind = "reputation", need = need, hours = need.hours })
            end
        end
        for _, key in ipairs(row.runs or {}) do
            if not runs[key] then
                order[#order + 1] = key
            end
            runs[key] = (runs[key] or 0) + 1
        end
        if row.summon then
            summons = summons + 1
        elseif not row.runs then
            outdoor = outdoor + 1
        end
        pay = pay + (row.gold or 0)
    end

    if copper > 0 then
        step({ kind = "recipe", name = table.concat(bought, ", "), auction = true, copper = copper,
            hours = copper / COPPER_PER_GOLD / gold })
    end
    for _, key in ipairs(order) do
        step({ kind = "runs", instance = key, count = runs[key], hours = runs[key] * Hours.RunHours(key) })
    end
    if summons > 0 then
        local total = 0
        for _, key in ipairs(SUMMONS) do
            total = total + Hours.RunHours(key)
        end
        step({ kind = "guide", text = summons == 1 and "Summon the last spirit for Bodley" or "Summon two spirits for Bodley",
            tip = "Each one is in Lower Blackrock Spire, Dire Maul East, Stratholme or Scholomance, at random.",
            hours = summons * total / #SUMMONS })
    end
    if outdoor > 0 then
        step({ kind = "quests", count = outdoor, hours = outdoor * Hours.Options().quest / 60 })
    end
    if pay > 0 then
        step({ kind = "forge", text = "Hand in the quests as you go", copper = pay * COPPER_PER_GOLD, hours = pay / gold })
    end
    -- Pas de « quest » : ceinture et gants viennent de la même quête, ensemble.
    return true, { kind = "single", hours = math.max(hours, shared.MIN_HOURS), reliability = "low", steps = steps }
end

---------------------------------------------------------------------------
-- 2) Les tickets de la foire de Sombrelune
---------------------------------------------------------------------------

local TICKET_CURRENCY = 515
-- Les échanges sans limite, ouverts jusqu'à 1200 tickets et plus.
local TICKETS_EACH = 20
local BATCHES = {
    { 12644, 8, "Dense Grinding Stone" }, { 15564, 8, "Rugged Armor Kit" }, { 15994, 6, "Thorium Widget" },
    { 11404, 10, "Evil Bat Eye" }, { 19933, 10, "Glowing Scorpid Blood" },
}

-- Pareil : si l'objet se paie en tickets, puis la façon de l'avoir.
function Rules.TicketWay(entry)
    local cost = type(entry.questName) == "string" and tonumber(entry.questName:match("^(%d+) Tickets"))
    if not cost then
        return false
    end
    local gold = shared.GoldPerHour()
    if not gold then
        return true, { kind = "nogold" }
    end
    local batches = math.ceil(math.max(0, cost - shared.CurrencyCount(TICKET_CURRENCY)) / TICKETS_EACH)
    local copper, count, name
    for _, row in ipairs(BATCHES) do
        local missing = math.max(0, batches * row[2] - shared.OwnedCount(row[1]))
        local price = missing == 0 and 0 or Price(row[1])
        if price and (not copper or price * missing < copper) then
            copper, count, name = price * missing, missing, ItemName(row[1], row[3])
        end
    end
    if not copper then
        return true, nil
    end
    local steps, hours = {}, copper / COPPER_PER_GOLD / gold
    if copper > 0 then
        steps[1] = { kind = "recipe", name = count .. " × " .. name, auction = true, copper = copper, hours = hours }
    end
    steps[#steps + 1] = { kind = "guide", text = "Trade them for tickets at the Darkmoon Faire, then see Gelvas Grimegate",
        tip = "The Faire is open about one week a month, in Elwynn Forest or Mulgore. The wait is not counted." }
    return true, { kind = "single", hours = math.max(hours, shared.MIN_HOURS), reliability = "low", steps = steps, quest = entry.questName }
end

---------------------------------------------------------------------------
-- 3) Les jetons du palier 1
---------------------------------------------------------------------------

-- Un boss de raid laisse un jeton (« Corrupted ... »), que Loren Ravenlock
-- échange contre la pièce, avec un ou deux objets de donjon. Ces objets ne
-- tombent que pour ceux qui ont la quête : un run chacun.
--   ids : le premier des trois numéros du jeton (Warden, Sentinel, Harbinger).
--   chance : celle du jeton de la classe, relevée sur Wowhead fin décembre 2026
--   (moyenne des trois). Mains et jambes : un jeton sur les trois à chaque fois.
--   Torse : pas encore de relevé (known = false), on reprend le taux des deux
--   autres jetons de Hyjal Summit.
--   door : le boss est derrière la porte verrouillée de Barrow Deeps.
local TOKENS = {
    { ids = 279024, raid = "Hyjal Summit", chance = 0.55, known = false, quest = "Heart of Flesh, Heart of Stone",
        runs = { { "Shaper's Terrace", 285951, 285952 } } },
    { ids = 279028, raid = "Hyjal Summit", chance = 0.55, known = true, quest = "The Weight of the World",
        runs = { { "Stratholme: Living", 285872 }, { "Stratholme: Undead", 285873 } } },
    { ids = 279031, raid = "Onyxia's Lair", chance = 0.60, known = true, quest = "The Eyes of the Spire",
        runs = { { "Upper Blackrock Spire", 285808, 285868 } } },
    { ids = 279034, raid = "Barrow Deeps", chance = 1 / 3, known = true, door = true, quest = "Blood Pact",
        runs = { { "Dire Maul: West", 285949 } } },
    { ids = 279037, raid = "Barrow Deeps", chance = 1 / 3, known = true, door = true, quest = "A Kingly Tribute",
        runs = { { "Dire Maul: North", 285953 } } },
    { ids = 279040, raid = "Hyjal Summit", chance = 0.53, known = true, quest = "The Path of Frost",
        runs = { { "Scholomance", 285960, 285962 } } },
}
local TOKEN_ROW = {}
for _, row in ipairs(TOKENS) do
    for i = 0, 2 do
        TOKEN_ROW[row.ids + i] = row
    end
end

-- Le jeton d'une pièce, lu dans la suite de quêtes de GearQuest : sa règle, son
-- numéro, et la quête si GearQuest la connaît. nil pour tout autre objet.
local function TokenOf(entry)
    local steps = core.GQCall("Data", "QuestChainSteps", entry, 1)
    local first = type(steps) == "table" and steps[1]
    local tokenId = type(first) == "table" and tonumber(first.item)
    local row = tokenId and TOKEN_ROW[tokenId]
    if not row then
        return nil
    end
    return row, tokenId, type(steps[2]) == "table" and tonumber(steps[2][1]) or nil
end

-- Le jeton est encore à gagner derrière la porte verrouillée de Barrow Deeps.
function Rules.TokenBehindDoor(entry)
    local row, tokenId = TokenOf(entry)
    return row ~= nil and row.door == true and shared.OwnedCount(tokenId) == 0
end

-- Pareil que Tier05Way. Sans le jeton : le raid, et la quête ensuite (after).
-- Avec : les donjons de la quête.
function Rules.TokenWay(entry)
    local row, tokenId, questId = TokenOf(entry)
    if not row then
        return false
    end
    -- L'arrivée du jeton ou d'un objet de quête relance le calcul.
    Hours.Watch(tokenId)
    local left, hours = {}, 0
    for _, run in ipairs(row.runs) do
        local missing = false
        for i = 2, #run do
            Hours.Watch(run[i])
            missing = missing or shared.OwnedCount(run[i]) == 0
        end
        if missing then
            left[#left + 1] = run[1]
            hours = hours + Hours.RunHours(run[1])
        end
    end
    local take = { kind = "token", quest = row.quest }
    local hand = { kind = "token" }
    local function RunStep(key)
        return { kind = "runs", instance = key, count = 1, hours = Hours.RunHours(key) }
    end
    if shared.OwnedCount(tokenId) == 0 then
        local after = { take }
        for _, key in ipairs(left) do
            after[#after + 1] = RunStep(key)
        end
        after[#after + 1] = hand
        -- Un jeton, une seule pièce au choix : « quest » les relie. noToken : la
        -- suite de quêtes ne peut pas encore commencer.
        return true, { noToken = true,  kind = "run", key = row.raid, quest = "token:" .. tokenId, chance = row.chance, share = Hours.Share(row.raid),
            known = row.known, before = hours, after = after }
    end
    local steps = {}
    if not (questId and core.QuestLogIndex(questId)) and #left > 0 then
        steps[1] = take
    end
    if #left == 0 then
        steps[1] = hand
        return true, { kind = "single", quest = "token:" .. tokenId, hours = shared.MIN_HOURS, reliability = "good", steps = steps }
    end
    -- Le dernier donjon porte la récompense, comme pour une quête de donjon.
    local last = table.remove(left)
    for _, key in ipairs(left) do
        steps[#steps + 1] = RunStep(key)
    end
    return true, { kind = "run", key = last, quest = "token:" .. tokenId, chance = 1, share = 1, known = true,
        before = hours - Hours.RunHours(last), steps = steps, after = { hand } }
end

---------------------------------------------------------------------------
-- 4) Ce qui n'est pas encore dans le jeu
---------------------------------------------------------------------------

-- Les quêtes d'une phase à venir de Forever (Questie les cache aussi : voir
-- ContentPhases/Forever.lua) : la suite du sceptre d'Ahn'Qiraj et celle des
-- Hydraxiens, dans le Cœur du Magma. À retirer quand leur phase ouvre.
local CLOSED_QUESTS = {
    ["The Nightmare Manifests"] = 8736, ["The Wrath of Neptulon"] = 8729, ["A Hero's Reward"] = 7486,
}
-- Les autres objets, avec la source que GearQuest leur donne aujourd'hui : quand
-- elle change, c'est qu'ils ont été trouvés, et ils reviennent.
local CLOSED_ITEMS = {
    [284716] = "unsourced", -- Band of the Better Half, attendu dans le raid des pirates
    [20695] = "container",  -- Abyssal War Beads : seigneurs abyssaux de Silithus
}
-- Les objets de test laissés dans les données du jeu.
local TEST_NAMES = { "^%[TMP%]", "^Template Item$" }

-- L'objet ne peut pas encore s'obtenir : ni conseillé, ni « à compléter ». Un
-- objet qui existe mais dont le temps est inconnu, lui, reste affiché.
function Rules.NotYet(entry, source)
    if source == "quest_reward" then
        local quest = CLOSED_QUESTS[entry.questName or ""]
        return quest ~= nil and not core.QuestLogIndex(quest)
    end
    for _, pattern in ipairs(source == "unsourced" and TEST_NAMES or {}) do
        if type(entry.name) == "string" and entry.name:find(pattern) then
            return true
        end
    end
    return CLOSED_ITEMS[entry.itemId] == source
end

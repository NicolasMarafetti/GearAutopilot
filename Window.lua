-- Gear Autopilot : la fenêtre principale.
-- À gauche, tout le chemin : une ligne par étape, avec la couleur et l'icône de
-- son type. À droite, l'étape choisie : ce que c'est, ce qu'elle rapporte, ce
-- qu'elle coûte, puis ce qu'il faut faire.
-- Les calculs viennent de Hours.lua, les textes de HoursUI.lua, les quêtes et
-- les stats de GearAutopilot.lua (ns.view).

local _, ns = ...
local L, Theme, Hours, Text, core = ns.L, ns.Theme, ns.Hours, ns.HoursUI, ns.core
local Color, Hex = Theme.color, Theme.hex

local Window = {}
ns.Window = Window

local WIDTH, HEIGHT, SIDE, HEAD = 900, 640, 296, 46
local PAD = 18
local PANE = WIDTH - SIDE
-- La largeur des textes de droite : marges et barre de défilement en moins.
local INNER = PANE - 2 * PAD - 8
local HERO, TILES, FOOT = 92, 62, 44
local ROW = 46
-- Un raid peut avoir 50 objets utiles : les premiers suffisent.
local SHORT_LIST = 6
local LONG_CHAIN = 9

local frame
-- Ce que montre la partie droite : « step », « unknown » ou « goal ».
local screen = "step"

---------------------------------------------------------------------------
-- Le type d'une étape : ce que le joueur doit reconnaître d'un coup d'œil
---------------------------------------------------------------------------

local KIND = {
    equip = { icon = "check", color = { 0.42, 0.82, 0.38 }, label = "ALREADY YOURS" },
    purchase = { icon = "purchase", color = { 0.93, 0.68, 0.22 }, label = "PURCHASE" },
    vendor = { icon = "vendor", color = { 0.93, 0.68, 0.22 }, label = "VENDOR" },
    enchant = { icon = "enchant", color = { 0.67, 0.44, 0.98 }, label = "ENCHANTMENT" },
    kit = { icon = "enchant", color = { 0.67, 0.44, 0.98 }, label = "ARMOR KIT" },
    arcanum = { icon = "enchant", color = { 0.67, 0.44, 0.98 }, label = "ARCANUM" },
    dungeon = { icon = "dungeon", color = { 0.30, 0.60, 0.98 }, label = "DUNGEON" },
    raid = { icon = "raid", color = { 0.96, 0.43, 0.20 }, label = "RAID" },
    pvp = { icon = "pvp", color = { 0.90, 0.27, 0.30 }, label = "BATTLEGROUND" },
    quest = { icon = "quest", color = { 0.30, 0.76, 0.54 }, label = "QUEST" },
    reputation = { icon = "reputation", color = { 0.22, 0.70, 0.78 }, label = "REPUTATION" },
    craft = { icon = "craft", color = { 0.80, 0.54, 0.32 }, label = "CRAFTING" },
    hunt = { icon = "hunt", color = { 0.92, 0.44, 0.68 }, label = "RARE MONSTER" },
    unknown = { icon = "unknown", color = { 1.00, 0.60, 0.20 }, label = "TO FILL IN" },
    wait = { icon = "clock", color = { 0.86, 0.70, 0.36 }, label = "GEAR AUTOPILOT" },
    goal = { icon = "helm", color = { 0.86, 0.70, 0.36 }, label = "YOUR GOAL" },
}

local function StepOf(activity, ...)
    for _, step in ipairs(activity.items[1].way.steps or {}) do
        for i = 1, select("#", ...) do
            if step.kind == select(i, ...) then
                return step
            end
        end
    end
end

function Window.Kind(activity)
    if activity.enchant then
        local row = activity.enchant.row
        return row.kit and KIND.kit or row.libram and KIND.arcanum or KIND.enchant
    elseif activity.kind == "run" then
        return Hours.IsRaid(activity.instance) and KIND.raid or KIND.dungeon
    elseif StepOf(activity, "equip") then
        return KIND.equip
    elseif StepOf(activity, "battleground", "honor") then
        return KIND.pvp
    elseif StepOf(activity, "rare") then
        return KIND.hunt
    elseif StepOf(activity, "guide") then
        return type(activity.items[1].cand.entry.questName) == "string" and KIND.quest or KIND.hunt
    elseif StepOf(activity, "quests", "forge", "token") then
        return KIND.quest
    elseif StepOf(activity, "craft") then
        return KIND.craft
    elseif StepOf(activity, "reputation") then
        return KIND.reputation
    elseif StepOf(activity, "gold", "reals") then
        return KIND.vendor
    end
    return KIND.purchase
end

-- Le titre court : l'objet obtenu, le donjon, ou l'amélioration.
local function Title(activity)
    if activity.enchant then
        return ns.Enchants.ShortName(activity.enchant.row)
    end
    return Text.Title(activity)
end

-- « Pix Xizzix, Strangleronce » : qui vend, et où.
local function Seller(entry)
    local parts = {}
    for _, field in ipairs({ "npc", "zone" }) do
        if type(entry[field]) == "string" and entry[field] ~= "" then
            parts[#parts + 1] = core.TL(entry[field])
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- Où et comment, en quelques mots, sous le titre.
local function Place(activity)
    if activity.enchant then
        return L["On %s"]:format(activity.enchant.itemName)
    elseif activity.kind == "run" then
        local text = #activity.items > 1 and L["%d useful items for you"]:format(#activity.items)
            or core.ItemName(activity.items[1].cand.entry, activity.items[1].cand.targetLink)
        return Hours.IsRaid(activity.instance) and L["Once a week"] .. "  ·  " .. text or text
    end
    local entry = activity.items[1].cand.entry
    local where
    local kind = Window.Kind(activity)
    if kind == KIND.equip then
        where = StepOf(activity, "equip").place == "bag" and L["In your bags"] or L["In your bank"]
    elseif kind == KIND.pvp then
        where = Hours.BGName(StepOf(activity, "battleground", "honor").bg)
    elseif kind == KIND.hunt then
        where = type(entry.npc) == "string" and core.TL(entry.npc) or L["Outside dungeons"]
    elseif kind == KIND.quest then
        where = type(entry.questName) == "string" and entry.questName ~= "" and core.TL(entry.questName) or L["Quest reward"]
    elseif kind == KIND.craft then
        local craft = StepOf(activity, "craft")
        where = (craft.own or craft.self) and L["Craft it yourself"] or L["Have it crafted"]
    elseif kind == KIND.reputation then
        where = Hours.FactionName(StepOf(activity, "reputation").need.faction)
    elseif kind == KIND.vendor then
        where = Seller(entry) or L["Sold by a vendor"]
    else
        where = L["At the auction house"]
    end
    return core.SlotLabel(activity.items[1].cand.slotName) .. "  ·  " .. where
end

-- Les points d'une étape : ceux de l'objet, ou la moyenne par run.
local function Points(activity)
    return activity.kind == "run" and activity.points or activity.items[1].cand.gain
end

local function Plus(points)
    return "+" .. core.FormatNumber(points)
end

local function Quality(link)
    local _, _, quality = GetItemInfo(link)
    return quality
end

local function QualityColor(link)
    local quality = Quality(link)
    local color = quality and quality > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    -- Un peu éclaircie : le bleu et le violet du jeu se lisent mal sur du noir.
    return color and { color.r * 0.72 + 0.28, color.g * 0.72 + 0.28, color.b * 0.72 + 0.28 } or Color.text
end

-- L'or qu'il manque pour cette étape, une fois les précédentes payées. L'or
-- gagné ou dépensé depuis le calcul compte tout de suite.
local function MissingGold(activity)
    local copper = activity.items[1].way.copper
    if activity.kind ~= "single" or not copper or copper <= 0 then
        return nil
    end
    local moved = Hours.plannedPurse and (Hours.Purse()) - Hours.plannedPurse or 0
    return copper, copper - math.max(0, (activity.purse or 0) + moved)
end

-- Une récompense de quête que le joueur est sûr d'avoir. Celle de la tête d'un
-- boss se partage avec le raid : elle garde sa chance.
local function IsSure(item)
    return item.way.quest and (item.chance or 1) >= 1
end

-- La quatrième case : l'information qui compte pour ce type d'étape.
local function KeyFact(activity)
    if activity.kind == "run" then
        -- Une récompense de quête est sûre : elle ne compte pas dans la chance.
        local none, sure = 1, 0
        for _, item in ipairs(activity.items) do
            if IsSure(item) then
                sure = sure + 1
            else
                none = none * (1 - math.min(1, item.chance or 0))
            end
        end
        if sure == #activity.items then
            return L["QUEST REWARDS"], tostring(sure), L["guaranteed"]
        end
        return L["USEFUL LOOT"], Text.Percent(1 - none), L["chance per run"]
    end
    local copper, missing = MissingGold(activity)
    if copper then
        if activity.level then
            return L["COST"], Text.Gold(copper), L["when you get there"]
        end
        return L["COST"], Text.Gold(copper), missing <= 0 and L["you have the gold"] or L["%s missing"]:format(Text.Gold(missing)),
            missing <= 0 and Color.good or Color.bad
    end
    if StepOf(activity, "equip") then
        return L["COST"], L["Free"], L["it is already yours"], Color.good
    end
    local step = StepOf(activity, "rare")
    if step then
        return L["DROP CHANCE"], Text.Percent(step.chance), L["per kill"]
    end
    step = StepOf(activity, "battleground")
    if step and step.marks then
        return L["MARKS"], tostring(step.marks), L["left to win"]
    end
    step = StepOf(activity, "honor")
    if step then
        return L["HONOR"], tostring(step.honor), L["left to win"]
    end
    step = StepOf(activity, "reals")
    if step then
        return L["COST"], L["%d Reals"]:format(step.count), step.missing <= 0 and L["you have them"] or L["%s missing"]:format(step.missing),
            step.missing <= 0 and Color.good or Color.bad
    end
    step = StepOf(activity, "reputation")
    if step then
        return L["REPUTATION"], tostring(step.need.missing), L["points to go"]
    end
    step = StepOf(activity, "quests")
    if step then
        return L["QUESTS"], tostring(step.count), L["left to do"]
    end
    return nil
end

---------------------------------------------------------------------------
-- Le contenu d'une étape : une liste de blocs, mise en page ensuite
---------------------------------------------------------------------------

local RELIABILITY = { good = "reliable estimate", average = "average estimate", low = "rough estimate" }

local function ItemBlock(cand, more)
    local block = { type = "item", cand = cand, icon = Text.Icon(cand.entry.itemId), quality = Quality(cand.targetLink),
        name = core.ItemName(cand.entry, cand.targetLink), color = QualityColor(cand.targetLink) }
    for key, value in pairs(more) do
        block[key] = value
    end
    return block
end

-- Ce qu'il faut faire, dans l'ordre.
local function AddSteps(blocks, activity, path)
    local steps = {}
    local function Step(text, tip, hours, status)
        steps[#steps + 1] = { type = "step", number = #steps + 1, text = text, tip = tip,
            time = hours and Text.Duration(hours) or nil, status = status }
    end
    local way = activity.items[activity.selected or 1].way
    if activity.kind == "run" then
        local key = Text.JournalKey(activity)
        local route = key and ns.Journal.Route(key)
        if route then
            Step(L["First, do the quests of this dungeon"], route.on and L["Follow Dungeon Journal's arrow."]
                or L["The button above starts the route: an arrow leads you to each quest."])
        end
        for _, step in ipairs(way.steps or {}) do
            local text, tip = Text.StepText(step)
            Step(text, tip, step.hours)
        end
        Step(L["Run %s until you get what you need"]:format(Hours.InstanceName(activity.instance)),
            activity.measured > 0 and (activity.measured == 1 and L["Duration measured on 1 of your runs."]
                or L["Duration measured on %d of your runs."]:format(activity.measured)) or L["Default duration: it will adjust to your own runs."],
            activity.hours)
        -- Un jeton du palier 1 : sa quête vient après le raid.
        for _, step in ipairs(way.after or {}) do
            local text, tip = Text.StepText(step)
            Step(text, tip, step.hours)
        end
    else
        for _, step in ipairs(way.steps or {}) do
            -- La suite de quêtes détaillée remplace « 5 quêtes hors donjon ».
            if not (path and step.kind == "quests") then
                local text, tip = Text.StepText(step)
                Step(text, tip, step.hours)
            end
        end
        -- Le marchand, une fois l'or, la réputation ou les marques réunis.
        local entry = activity.items[1].cand.entry
        if entry.sourceType == "vendor" and not StepOf(activity, "equip") and StepOf(activity, "gold", "reputation", "battleground", "honor", "reals") and Seller(entry) then
            Step(L["Buy it from %s"]:format(Seller(entry)))
        end
    end
    local function Path()
        if not path then
            return
        end
        blocks[#blocks + 1] = { type = "header", text = L["DO THIS NOW"] }
        blocks[#blocks + 1] = { type = "notice", icon = "right", color = Color.gold, text = table.concat(path.now, "\n"), strong = true }
        -- Une longue suite : l'étape en cours et les suivantes, le reste au clic.
        local first, last = 1, #path.lines
        if last > LONG_CHAIN and frame.allSteps ~= activity.key then
            for i, line in ipairs(path.lines) do
                if line.status == "current" then
                    first = math.max(1, i - 1)
                    break
                end
            end
            last = math.min(last, first + LONG_CHAIN - 2)
        end
        blocks[#blocks + 1] = { type = "header", text = L["ALL THE STEPS"], note = L["%d steps"]:format(#path.lines) }
        for i = first, last do
            local line = path.lines[i]
            blocks[#blocks + 1] = { type = "step", number = i, text = line.text, status = line.status, small = true }
        end
        if last - first + 1 < #path.lines then
            blocks[#blocks + 1] = { type = "more", text = L["Show all the steps"], click = function()
                frame.allSteps = activity.key
                Window.Render()
            end }
        end
    end
    local function Steps(title)
        if #steps > 0 then
            blocks[#blocks + 1] = { type = "header", text = title }
            for _, step in ipairs(steps) do
                blocks[#blocks + 1] = step
            end
        end
    end
    -- Un donjon : y aller d'abord, puis la suite de quêtes de l'objet choisi.
    if activity.kind == "run" then
        Steps(L["WHAT TO DO"])
        Path()
    else
        Path()
        Steps(path and L["ALSO"] or L["WHAT TO DO"])
    end
end

-- Les notes que les cases du haut ne disent pas.
local function AddWarnings(blocks, activity)
    local way = activity.items[activity.selected or 1].way
    local function Warn(icon, color, text)
        blocks[#blocks + 1] = { type = "notice", icon = icon, color = color, text = text }
    end
    -- L'enchantement conseillé ensuite : son prix s'ajoute à celui de l'objet.
    local follow = activity.follow and activity.follow[activity.entry.itemId]
    if follow and follow.copper > 0 then
        local names = table.concat(follow.names, " + ")
        if way.copper and way.copper > 0 then
            Warn("enchant", Color.warn, L["Next, the enchantment for this item: %s, about %s. Total with the item: %s."]:format(names,
                Text.Gold(follow.copper), Text.Gold(way.copper + follow.copper)))
        else
            Warn("enchant", Color.warn, L["Next, the enchantment for this item: %s, about %s."]:format(names, Text.Gold(follow.copper)))
        end
    end
    -- Et celui de l'objet remplacé, perdu.
    local cand, enchanted = activity.items[activity.selected or 1].cand, false
    for i = 1, 2 do
        local id = activity.baseLinks[i] and tonumber(activity.baseLinks[i]:match("item:%d+:(%d+)"))
        enchanted = enchanted or id ~= nil and id > 0
    end
    if not activity.enchant and enchanted then
        if cand.redo then
            Warn("enchant", Color.warn, L["You will lose the enchantment of your current item. The time to pay for a similar one (%s) is counted in the priority."]
                :format(cand.redo.copper > 0 and Text.Gold(cand.redo.copper) or Text.Duration(cand.redo.hours)))
        end
        if cand.lost then
            Warn("enchant", Color.warn, L["You will lose the enchantment of your current item: %s pts already taken off the gain."]:format(core.FormatNumber(cand.lost)))
        end
    end
    if activity.level then
        Warn("lock", Color.warn, L["From level %d, in about %s of play."]:format(activity.level, Text.Duration(activity.unlock)))
    end
    if activity.kind == "run" and Hours.IsRaid(activity.instance) and way.chance * way.share < 1 then
        Warn("clock", Color.warn, L["Once a week: about %d weeks to get %s."]:format(math.ceil(1 / (way.chance * way.share)),
            core.ItemName(activity.entry, activity.targetLink)))
    end
    if way.weeks then
        Warn("clock", Color.warn, way.weeks == 1 and L["Limited per week: one week is enough."]
            or L["Limited per week: about %d weeks."]:format(way.weeks))
    end
    if activity.enchant and activity.enchant.row.rare then
        Warn("unknown", Color.warn, L["Rare formula: few enchanters have it."])
    end
    if not activity.enchant and Hours.BehindLockedDoor(activity.entry) then
        Warn("lock", Color.warn, L["This boss is behind a locked door. One raid member needs the Brooch of the Wardens. To get it: a fragment from each of the first five bosses, Honored with The Watchers, the Intricate Filigree (200 gold), 2 Arcanite Bars and 1 Greater Eternal Essence, turned in to Thera Duskwhisper in Winterspring."])
    end
end

local function AddItems(blocks, activity)
    if activity.enchant then
        local list = activity.way.list or {}
        if #list > 0 then
            blocks[#blocks + 1] = { type = "header", text = activity.enchant.row.kit and L["TO BUY"] or L["MATERIALS"],
                note = L["Click to search at the auction house"] }
        end
        for _, mat in ipairs(list) do
            local cand = { entry = { itemId = mat.itemId }, targetLink = "item:" .. mat.itemId }
            blocks[#blocks + 1] = ItemBlock(cand, {
                name = ("%d × %s"):format(mat.count, GetItemInfo(mat.itemId) or mat.name),
                right = mat.missing == 0 and L["you have it"] or Text.Gold(mat.copper),
                rightColor = mat.missing == 0 and Color.good or Color.gold,
                click = function() Text.SearchItem(cand) end,
            })
        end
    elseif activity.kind == "run" then
        blocks[#blocks + 1] = { type = "header", text = L["USEFUL ITEMS"], note = #activity.items > 1 and L["Click an item to see its gain"] or nil }
        local limit = frame.allItems == activity.key and #activity.items or SHORT_LIST
        for i, item in ipairs(activity.items) do
            if i > limit then
                blocks[#blocks + 1] = { type = "more", text = L["Show the %d other items"]:format(#activity.items - limit), click = function()
                    frame.allItems = activity.key
                    Window.Render()
                end }
                break
            end
            blocks[#blocks + 1] = ItemBlock(item.cand, {
                sub = core.SlotLabel(item.cand.slotName),
                right = Plus(item.cand.gain) .. " pts", rightColor = Color.good,
                rightSub = IsSure(item) and L["quest"] or L["%s chance"]:format(Text.Percent(item.chance)),
                selected = #activity.items > 1 and i == activity.selected,
                click = #activity.items > 1 and function()
                    Hours.Select(activity, i)
                    Window.Render()
                end or nil,
            })
        end
    end
end

-- Ce que l'étape change : avant, après, et les stats.
local function AddGain(blocks, activity)
    local view, enchant = ns.view, activity.enchant
    local header = activity.kind == "run" and L["GAIN: %s"]:format(core.ItemName(activity.entry, activity.targetLink)) or L["WHAT YOU GAIN"]
    blocks[#blocks + 1] = { type = "header", text = header }
    local up, down = {}, {}
    if enchant then
        blocks[#blocks + 1] = { type = "swap",
            oldName = enchant.old and ns.Enchants.ShortName(enchant.old) or L["Nothing on this item yet"],
            newName = ns.Enchants.ShortName(enchant.row), newColor = Color.text,
            icon = Text.Icon(activity.entry.itemId), quality = Quality(activity.targetLink) }
        up[1] = { left = core.TL(enchant.row.effect), right = Plus(enchant.points) .. " pts" }
        if enchant.old then
            down[1] = { left = enchant.old.effect and core.TL(enchant.old.effect) or enchant.old.short, right = "-" .. core.FormatNumber(enchant.lost) .. " pts" }
        end
    else
        local names, first = {}, nil
        for i = 1, 2 do
            local link = activity.baseLinks[i]
            if link then
                names[#names + 1] = core.Suffix.WornName(link) or "?"
                first = first or link
            end
        end
        blocks[#blocks + 1] = { type = "swap", oldName = #names > 0 and table.concat(names, " + ") or L["Empty slot"],
            oldIcon = first and Text.Icon(tonumber(first:match("item:(%d+)"))), oldQuality = first and Quality(first),
            newName = core.ItemName(activity.entry, activity.targetLink), newColor = QualityColor(activity.targetLink),
            icon = Text.Icon(activity.entry.itemId), quality = Quality(activity.targetLink) }
        local rows, unknown = view.StatDiffRows(activity)
        if not rows then
            view.state.incomplete = true
            blocks[#blocks + 1] = { type = "text", text = L["(stats loading)"], color = Color.muted }
        end
        for _, row in ipairs(rows or {}) do
            local side = row.points < -0.04 and down or up
            side[#side + 1] = row
        end
        if unknown and #unknown > 0 then
            blocks.unknown = unknown
        end
    end
    blocks[#blocks + 1] = { type = "columns", up = up, down = down }
end

local function AddDetails(blocks, activity, path, journal)
    local view, entry = ns.view, activity.entry
    if activity.enchant then
        return
    end
    local better = Hours.BetterItems(activity)
    if #better > 0 then
        blocks[#blocks + 1] = { type = "header", text = L["BETTER, BUT SLOWER"] }
        for i = 1, math.min(3, #better) do
            local other = better[i]
            blocks[#blocks + 1] = ItemBlock(other.cand, { right = Plus(other.gain) .. " pts", rightColor = Color.good,
                rightSub = Text.Duration(other.hours) })
        end
    end
    if journal then
        blocks[#blocks + 1] = { type = "header", text = L["DUNGEON"] }
        blocks[#blocks + 1] = { type = "text", text = table.concat(ns.Journal.Lines(journal), "\n") }
    end
    local description = view.DescriptionText(entry, path ~= nil)
    local drop = view.MainDropLine(entry)
    if drop then
        description = description ~= "" and (description .. "\n" .. drop) or drop
    end
    -- GearQuest l'écrit pour son parchemin : ses couleurs sont illisibles ici,
    -- et ses lignes vides prennent de la place.
    description = description:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\n%s*\n+", "\n")
    if description ~= "" then
        blocks[#blocks + 1] = { type = "header", text = L["ABOUT THIS ITEM"] }
        blocks[#blocks + 1] = { type = "text", text = description, color = Color.muted }
    end
    -- Ce que les points ne comptent pas, ou comptent à part.
    local notes = {}
    local odds = ns.RareBossOdds(entry)
    if odds < 1 then
        notes[#notes + 1] = L["Rare boss, in the dungeon about 1 time in %d: already counted in the drop chance."]:format(math.floor(1 / odds + 0.5))
    end
    if type(entry.proc) == "string" and entry.proc ~= "" then
        local points = view.ProcPart(activity)
        -- Une stat ordinaire (« Improves your chance to hit by 1% ») est déjà
        -- dans les points, à sa ligne.
        local special = ns.SpecialText(entry.proc) or points and entry.proc
        notes[#notes + 1] = special and (points and L["Special effect, estimated at %s pts:"]:format(core.FormatNumber(points))
            or L["Special effect not counted in the points:"]) .. "\n" .. core.TL(special) or nil
    end
    if blocks.unknown then
        notes[#notes + 1] = L["Stats not counted in the points (unknown to Gear Autopilot): %s. Click the speech bubble at the top of the window to tell the author."]
            :format(table.concat(blocks.unknown, ", "))
    end
    if view.StatsMissing() then
        notes[#notes + 1] = L["GearQuest's item stats are not loaded: the points come from the game's stats, and some may be missing. Turn on “GearQuest Forever: Item Stats” in the AddOns list of the character screen."]
    end
    for _, note in ipairs(notes) do
        blocks[#blocks + 1] = { type = "notice", icon = "star", color = Color.muted, text = note }
    end
end

---------------------------------------------------------------------------
-- La mise en page des blocs. Les éléments sont réutilisés d'un affichage à
-- l'autre : le jeu ne sait pas les supprimer.
---------------------------------------------------------------------------

local pools, used = {}, {}

local MAKE = {}
function MAKE.header(parent)
    local w = CreateFrame("Frame", nil, parent)
    w:SetSize(INNER, 18)
    w.text = Theme.Text(w, 12, Color.gold)
    w.text:SetPoint("LEFT")
    w.note = Theme.Text(w, 11, Color.muted)
    w.note:SetPoint("RIGHT")
    w.line = w:CreateTexture(nil, "ARTWORK")
    w.line:SetHeight(1)
    w.line:SetPoint("BOTTOMLEFT", 0, -3)
    w.line:SetPoint("BOTTOMRIGHT", 0, -3)
    Theme.Paint(w.line, Color.line)
    return w
end

function MAKE.step(parent)
    local w = CreateFrame("Frame", nil, parent)
    w:SetWidth(INNER)
    w.disc = w:CreateTexture(nil, "ARTWORK")
    w.disc:SetTexture(Theme.ART .. "Disc.png")
    w.number = Theme.Text(w, 12, { 1, 1, 1 })
    w.check = Theme.Icon(w, "check", 12, { 1, 1, 1 })
    w.text = Theme.Text(w, 13, Color.text, INNER - 110)
    w.tip = Theme.Text(w, 11, Color.muted, INNER - 110)
    w.time = Theme.Text(w, 12, Color.gold)
    w.time:SetPoint("TOPRIGHT", -2, -5)
    return w
end

function MAKE.notice(parent)
    local w = Theme.Panel(parent)
    w:SetWidth(INNER)
    w.bar = w:CreateTexture(nil, "ARTWORK")
    w.bar:SetPoint("TOPLEFT")
    w.bar:SetPoint("BOTTOMLEFT")
    w.bar:SetWidth(3)
    w.icon = Theme.Icon(w, "star", 16)
    w.icon:SetPoint("TOPLEFT", 12, -8)
    w.text = Theme.Text(w, 12, Color.text, INNER - 48)
    w.text:SetPoint("TOPLEFT", 36, -9)
    return w
end

function MAKE.text(parent)
    local w = CreateFrame("Frame", nil, parent)
    w:SetWidth(INNER)
    w.text = Theme.Text(w, 12, Color.text, INNER)
    w.text:SetPoint("TOPLEFT")
    w.text:SetSpacing(2)
    return w
end

function MAKE.item(parent)
    local w = CreateFrame("Button", nil, parent)
    w:SetSize(INNER, 34)
    w.fill = Theme.Fill(w, Color.panel)
    w.border = Theme.Border(w)
    w.icon = Theme.ItemIcon(w, 26)
    w.icon:SetPoint("LEFT", 4, 0)
    w.right = Theme.Text(w, 12)
    w.rightSub = Theme.Text(w, 11, Color.muted)
    w.name = Theme.Text(w, 13)
    w.sub = Theme.Text(w, 11, Color.muted)
    function w:Colors(hovered)
        local on = self.block and (self.block.selected or hovered and self.block.click)
        Theme.Paint(self.fill, on and Color.hover or Color.panel)
        self.border.Paint(self.block and self.block.selected and Color.gold or Color.line)
    end
    w:SetScript("OnEnter", function(self)
        self:Colors(true)
        if self.block.cand then
            Text.ItemTooltip(self, self.block.cand)
        end
    end)
    w:SetScript("OnLeave", function(self)
        self:Colors(false)
        GameTooltip:Hide()
    end)
    w:SetScript("OnClick", function(self)
        if not Text.LinkItem(self.block.cand) and self.block.click then
            self.block.click()
        end
    end)
    return w
end

function MAKE.more(parent)
    local w = CreateFrame("Frame", nil, parent)
    w:SetWidth(INNER)
    w.button = Theme.Button(w, "", { height = 24 }, function()
        w.click()
    end)
    w.button:SetPoint("LEFT")
    return w
end

function MAKE.swap(parent)
    local w = Theme.Panel(parent)
    w:SetSize(INNER, 42)
    local half = INNER / 2
    w.oldIcon = Theme.ItemIcon(w, 28)
    w.oldIcon:SetPoint("LEFT", 8, 0)
    w.old = Theme.Text(w, 12, Color.muted, half - 70)
    w.old:SetPoint("LEFT", 44, 0)
    w.old:SetMaxLines(2)
    w.arrow = Theme.Icon(w, "right", 16, Color.gold)
    w.arrow:SetPoint("CENTER", -4, 0)
    w.newIcon = Theme.ItemIcon(w, 28)
    w.newIcon:SetPoint("LEFT", half + 14, 0)
    w.new = Theme.Text(w, 13, Color.text, half - 62)
    w.new:SetPoint("LEFT", half + 50, 0)
    w.new:SetMaxLines(2)
    return w
end

function MAKE.columns(parent)
    local w = CreateFrame("Frame", nil, parent)
    w:SetWidth(INNER)
    w.cells = {}
    return w
end

local FILL = {}
function FILL.header(w, b)
    w.text:SetText(b.text)
    w.note:SetText(b.note or "")
    return 24, 14
end

function FILL.step(w, b)
    local done, current = b.status == "done", b.status == "current"
    local size = b.small and 18 or 22
    local textSize = b.small and 12 or 13
    local font, _, flags = w.text:GetFont()
    if font then
        w.text:SetFont(font, textSize, flags or "")
    end
    w.disc:SetSize(size, size)
    w.disc:ClearAllPoints()
    w.disc:SetPoint("TOPLEFT", 2, -2)
    local ink = done and { 0.24, 0.46, 0.24 } or current and Color.gold or b.status and Color.raised or frame.kind.color
    local dim = b.status and 1 or 0.85
    w.disc:SetVertexColor(ink[1] * dim, ink[2] * dim, ink[3] * dim)
    w.number:SetText(b.number)
    w.number:ClearAllPoints()
    w.number:SetPoint("CENTER", w.disc, "CENTER", 0, 0)
    Theme.Tint(w.number, current and { 0.1, 0.08, 0.03 } or { 1, 1, 1 })
    w.number:SetShown(not done)
    w.check:SetShown(done)
    w.check:ClearAllPoints()
    w.check:SetPoint("CENTER", w.disc, "CENTER")
    Theme.Tint(w.text, (done or b.status == "todo") and Color.muted or Color.text)
    local left = size + 12
    w.text:SetText(b.text)
    w.text:SetWidth(INNER - left - (b.time and 84 or 4))
    w.text:ClearAllPoints()
    w.text:SetPoint("TOPLEFT", left, -(size - textSize) / 2 - 1)
    w.tip:SetText(b.tip or "")
    w.tip:SetShown(b.tip ~= nil)
    w.tip:SetWidth(INNER - left - (b.time and 84 or 4))
    w.tip:ClearAllPoints()
    w.tip:SetPoint("TOPLEFT", w.text, "BOTTOMLEFT", 0, -3)
    w.time:SetText(b.time or "")
    local height = (size - textSize) / 2 + 1 + w.text:GetStringHeight() + (b.tip and 3 + w.tip:GetStringHeight() or 0)
    return math.max(size + 4, height + 3), b.small and 3 or 6
end

function FILL.notice(w, b)
    local color = b.color
    Theme.SetIcon(w.icon, b.icon)
    w.icon:SetVertexColor(color[1], color[2], color[3])
    Theme.Paint(w.bar, color)
    Theme.Tint(w.text, b.strong and { 1, 0.96, 0.88 } or Color.text)
    w.text:SetText(b.text)
    return math.max(32, w.text:GetStringHeight() + 18), 6
end

function FILL.text(w, b)
    Theme.Tint(w.text, b.color or Color.text)
    w.text:SetText(b.text)
    return w.text:GetStringHeight(), 6
end

function FILL.item(w, b)
    w.block = b
    w.icon:SetItem(b.icon, b.quality)
    w.right:SetText(b.right or "")
    Theme.Tint(w.right, b.rightColor or Color.text)
    w.rightSub:SetText(b.rightSub or "")
    w.right:ClearAllPoints()
    w.right:SetPoint("RIGHT", -10, b.rightSub and 7 or 0)
    w.rightSub:ClearAllPoints()
    w.rightSub:SetPoint("RIGHT", -10, -7)
    local width = INNER - 52 - math.max(w.right:GetStringWidth() or 0, w.rightSub:GetStringWidth() or 0) - 12
    w.name:SetText(b.name)
    Theme.Tint(w.name, b.color or Color.text)
    w.name:SetWidth(width)
    w.sub:SetText(b.sub or "")
    w.sub:SetWidth(width)
    w.name:ClearAllPoints()
    w.name:SetPoint("LEFT", 38, b.sub and 7 or 0)
    w.sub:ClearAllPoints()
    w.sub:SetPoint("LEFT", 38, -7)
    w:Colors(false)
    return 34, 4
end

function FILL.more(w, b)
    w.click = b.click
    w.button:SetText(b.text)
    return 24, 4
end

function FILL.swap(w, b)
    w.oldIcon:SetShown(b.oldIcon ~= nil)
    w.oldIcon:SetItem(b.oldIcon, b.oldQuality)
    w.old:ClearAllPoints()
    w.old:SetPoint("LEFT", b.oldIcon and 44 or 12, 0)
    w.old:SetText(b.oldName)
    w.newIcon:SetItem(b.icon, b.quality)
    w.new:SetText(b.newName)
    Theme.Tint(w.new, b.newColor)
    return 42, 8
end

-- Ce qui monte à gauche, ce qui baisse à droite.
function FILL.columns(w, b)
    local half = INNER / 2
    local count, height = 0, 0
    local function Side(rows, x, color)
        local y = 0
        for _, row in ipairs(rows) do
            count = count + 1
            local cell = w.cells[count]
            if not cell then
                cell = { left = Theme.Text(w, 12, Color.text, half - 90), right = Theme.Text(w, 12) }
                w.cells[count] = cell
            end
            cell.left:ClearAllPoints()
            cell.left:SetPoint("TOPLEFT", x, -y)
            cell.left:SetText(row.left)
            cell.right:ClearAllPoints()
            cell.right:SetPoint("TOPRIGHT", w, "TOPLEFT", x + half - 26, -y)
            cell.right:SetText(row.right)
            Theme.Tint(cell.left, color)
            Theme.Tint(cell.right, color)
            cell.left:Show()
            cell.right:Show()
            y = y + math.max(14, cell.left:GetStringHeight()) + 4
        end
        height = math.max(height, y)
    end
    Side(b.up, 2, Color.good)
    Side(b.down, half + 14, Color.bad)
    for i = count + 1, #w.cells do
        w.cells[i].left:Hide()
        w.cells[i].right:Hide()
    end
    return height, 4
end

local function Layout(blocks)
    local child = frame.scroll.child
    for _, w in ipairs(used) do
        w:Hide()
    end
    used = {}
    local taken, y = {}, 0
    for i, block in ipairs(blocks) do
        local kind = block.type
        taken[kind] = (taken[kind] or 0) + 1
        pools[kind] = pools[kind] or {}
        local w = pools[kind][taken[kind]]
        if not w then
            w = MAKE[kind](child)
            pools[kind][taken[kind]] = w
        end
        local height, gap = FILL[kind](w, block)
        if kind == "header" and i > 1 then
            y = y + 10
        end
        w:SetHeight(math.max(1, height))
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
        w:Show()
        used[#used + 1] = w
        y = y + height + (kind == "header" and 8 or gap)
    end
    child:SetWidth(INNER)
    frame.scroll:SetContent(y + 6)
end

-- Les hauteurs dépendent des textes : refait à l'image d'après, quand le jeu a
-- fini leur mise en page.
local layoutToken = 0
local function Show(blocks)
    frame.blocks = blocks
    layoutToken = layoutToken + 1
    local token = layoutToken
    Layout(blocks)
    C_Timer.After(0, function()
        if token == layoutToken and frame:IsShown() then
            Layout(blocks)
        end
    end)
end

---------------------------------------------------------------------------
-- La partie droite : bandeau, chiffres, actions
---------------------------------------------------------------------------

local function BuildHero(pane)
    local hero = CreateFrame("Frame", nil, pane)
    hero:SetPoint("TOPLEFT")
    hero:SetPoint("TOPRIGHT")
    hero:SetHeight(HERO)
    hero.wash = hero:CreateTexture(nil, "BACKGROUND", nil, -6)
    hero.wash:SetAllPoints()
    hero.wash:SetTexture(Theme.ART .. "Fade.png")
    hero.edge = hero:CreateTexture(nil, "ARTWORK")
    hero.edge:SetPoint("BOTTOMLEFT")
    hero.edge:SetPoint("BOTTOMRIGHT")
    hero.edge:SetHeight(2)
    hero.edge:SetTexture(Theme.ART .. "Fade.png")
    hero.badge = Theme.Badge(hero, 60)
    hero.badge:SetPoint("LEFT", PAD, 0)
    hero.kind = Theme.Text(hero, 12)
    hero.kind:SetPoint("TOPLEFT", PAD + 74, -16)
    hero.title = Theme.Text(hero, 20, { 1, 1, 1 })
    hero.title:SetPoint("TOPLEFT", hero.kind, "BOTTOMLEFT", 0, -5)
    hero.place = Theme.Text(hero, 13, Color.text)
    hero.place:SetPoint("TOPLEFT", hero.title, "BOTTOMLEFT", 0, -5)
    hero.item = CreateFrame("Button", nil, hero)
    hero.item:SetSize(48, 48)
    hero.item:SetPoint("RIGHT", -PAD, 0)
    hero.item.icon = Theme.ItemIcon(hero.item, 48)
    hero.item.icon:SetAllPoints()
    hero.item:SetScript("OnEnter", function(self)
        Text.ItemTooltip(self, self.cand)
    end)
    hero.item:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    hero.item:SetScript("OnClick", function(self)
        Text.LinkItem(self.cand)
    end)
    return hero
end

local function FillHero(kind, title, place, cand, titleColor)
    local hero = frame.hero
    frame.kind = kind
    hero.badge:Set(kind)
    hero.wash:SetVertexColor(kind.color[1], kind.color[2], kind.color[3], 0.34)
    hero.edge:SetVertexColor(kind.color[1], kind.color[2], kind.color[3], 0.9)
    hero.kind:SetText(L[kind.label])
    Theme.Tint(hero.kind, kind.color)
    hero.title:SetText(title)
    Theme.Tint(hero.title, titleColor or { 1, 1, 1 })
    hero.place:SetText(place or "")
    local width = PANE - PAD - 74 - PAD - (cand and 62 or 0)
    hero.title:SetWidth(width)
    hero.place:SetWidth(width)
    hero.item:SetShown(cand ~= nil)
    if cand then
        hero.item.cand = cand
        hero.item.icon:SetItem(Text.Icon(cand.entry.itemId), Quality(cand.targetLink))
    end
end

local function BuildTiles(pane)
    local tiles = CreateFrame("Frame", nil, pane)
    tiles:SetPoint("TOPLEFT", PAD, -(HERO + 10))
    tiles:SetSize(PANE - 2 * PAD, TILES - 10)
    for i = 1, 4 do
        local tile = Theme.Panel(tiles)
        tile.label = Theme.Text(tile, 10, Color.muted)
        tile.label:SetPoint("TOPLEFT", 9, -6)
        tile.value = Theme.Text(tile, 16, { 1, 1, 1 })
        tile.value:SetPoint("TOPLEFT", 9, -18)
        tile.sub = Theme.Text(tile, 10, Color.muted)
        tile.sub:SetPoint("BOTTOMLEFT", 9, 5)
        tiles[i] = tile
    end
    return tiles
end

local function FillTiles(list)
    local tiles = frame.tiles
    local width = (PANE - 2 * PAD - (#list - 1) * 6) / math.max(1, #list)
    for i = 1, 4 do
        local tile, fact = tiles[i], list[i]
        tile:SetShown(fact ~= nil)
        if fact then
            tile:SetSize(width, TILES - 10)
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", (i - 1) * (width + 6), 0)
            tile.label:SetText(fact[1])
            tile.value:SetText(fact[2])
            tile.sub:SetText(fact[3] or "")
            for _, key in ipairs({ "label", "value", "sub" }) do
                tile[key]:SetWidth(width - 14)
            end
            Theme.Tint(tile.value, fact.color or { 1, 1, 1 })
            Theme.Tint(tile.sub, fact[4] or Color.muted)
        end
    end
end

local function Current()
    local state = ns.view.state
    return state.results and state.results[state.index]
end

local function BuildActions(pane)
    local bar = CreateFrame("Frame", nil, pane)
    bar:SetSize(PANE - 2 * PAD, 28)
    bar.search = Theme.Button(bar, L["Search at the auction house"], { icon = "lens", primary = true, height = 28,
        tip = L["Open the auction house first, on its Buy tab."] }, function()
        local activity = Current()
        if activity then
            Text.SearchItem(activity.items[1].cand)
        end
    end)
    bar.equip = Theme.Button(bar, L["Equip"], { icon = "check", primary = true, height = 28,
        tip = L["Puts the item on. Not possible in combat."] }, function()
        local activity = Current()
        if activity then
            Hours.Equip(activity.items[1].cand)
        end
    end)
    bar.route = ns.Journal.CreateRouteButton(bar, "GearAutopilotQuestsButton", function(parent, name)
        return Theme.Button(parent, "", { name = name, icon = "arrow", primary = true, height = 28 })
    end)
    ns.Journal.OnRouteChange(function()
        C_Timer.After(0, Window.Render)
    end)
    bar.arrow = Theme.Button(bar, L["Arrow"], { icon = "arrow", primary = true, height = 28,
        tip = L["Points an arrow at the place of this step (TomTom if installed, otherwise a pin on the map)."] }, function(self)
        ns.view.PointArrow(self.target)
    end)
    bar.map = Theme.Button(bar, L["Map"], { icon = "pin", height = 28,
        tip = L["Opens the world map on the place of this step, with a pin on it."] }, function(self)
        ns.view.OpenMapAt(self.target)
    end)
    bar.place = Theme.Button(bar, L["Location"], { icon = "pin", height = 28,
        tip = L["Shows the dungeon entrance on the world map, like “Show Location” in Dungeon Journal."] }, function(self)
        if self.info then
            ns.Journal.ShowLocation(self.info.key)
        end
    end)
    bar.journal = Theme.Button(bar, L["Journal"], { icon = "book", height = 28,
        tip = L["Opens Dungeon Journal on this dungeon."] }, function(self)
        ns.Journal.Open(self.info)
    end)
    -- Un prix saisi par erreur : on l'efface, et la fenêtre le redemande.
    bar.price = Theme.Button(bar, L["Change the price"], { height = 28,
        tip = L["Forgets the price you entered: the window asks for it again."] }, function(self)
        Hours.SetPrice(self.entry, nil)
        frame.unknownBox.shownKey = nil
        core.RefreshFromFirst()
    end)
    return bar
end

-- Aligne les boutons visibles. Renvoie la hauteur prise.
local ACTIONS = { "equip", "search", "route", "arrow", "map", "place", "journal", "price" }
local function FillActions(activity, path, journal)
    local bar = frame.actions
    local shown = {}
    if activity then
        local craft, owned = StepOf(activity, "craft"), StepOf(activity, "equip")
        shown.equip = owned ~= nil and owned.place == "bag" and not activity.level
        shown.search = not activity.enchant and activity.kind == "single" and (StepOf(activity, "auction") or craft and not craft.own) and true or false
        local target = path and path.target
        bar.arrow.target, bar.map.target = target, target
        bar.arrow.tipExtra = target and target.where
        bar.map.tipExtra = target and target.where
        shown.arrow, shown.map = target ~= nil and target ~= false, target ~= nil and target ~= false
        local key = Text.JournalKey(activity) or journal and journal.key
        local route = key and ns.Journal.Route(key) or nil
        bar.route:SetRoute(key, route)
        shown.route = route ~= nil
        bar.place.info, bar.journal.info = journal, journal
        shown.journal = journal ~= nil
        shown.place = journal ~= nil and ns.Journal.Entrance(journal.key) ~= nil and not shown.map
        local first = activity.items[1].way.steps
        shown.price = first ~= nil and first[1] ~= nil and first[1].typed == true
        bar.price.entry = activity.items[1].cand.entry
    end
    local x = 0
    for _, key in ipairs(ACTIONS) do
        local button = bar[key]
        button:SetShown(shown[key] or false)
        if shown[key] then
            button:ClearAllPoints()
            button:SetPoint("LEFT", x, 0)
            x = x + button:GetWidth() + 6
        end
    end
    bar:SetShown(x > 0)
    return x > 0
end

local function BuildFoot(pane)
    local foot = CreateFrame("Frame", nil, pane)
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(FOOT)
    Theme.Fill(foot, Color.side)
    local view = ns.view
    frame.trackBtn = Theme.Button(foot, L["Track"], { height = 24, title = L["Track"], tip = L["Follows this item in GearQuest."] }, function()
        local activity = Current()
        if activity and activity.entry.id then
            core.GQCall("Log", "TrackHunt", activity.entry.id)
            Window.Render()
        end
    end)
    frame.trackBtn:SetPoint("LEFT", PAD, 0)
    -- Retirer : même fonction que le bouton « Remove » de GearQuest. Pour
    -- remettre l'objet : bouton « Restore » dans GearQuest.
    frame.removeBtn = Theme.Button(foot, L["Remove"], { height = 24,
        tip = L["The objective is removed, like “Remove” in GearQuest. You can bring it back with “Restore” in GearQuest."] }, function()
        local activity = Current()
        if activity and core.HasGQ("Log", "RemoveHunt") then
            core.GQCall("Log", "RemoveHunt", activity.entry)
            core.Refresh()
        end
    end)
    frame.removeBtn:SetPoint("LEFT", frame.trackBtn, "RIGHT", 6, 0)
    frame.openBtn = Theme.Button(foot, L["Open in GearQuest"], { height = 24 }, function()
        core.OpenInGearQuest(Current())
    end)
    frame.openBtn:SetPoint("LEFT", frame.removeBtn, "RIGHT", 6, 0)
    local function Move(step)
        return function()
            Window.Select(math.max(1, math.min(#(view.state.results or {}), view.state.index + step)))
        end
    end
    frame.next = Theme.Button(foot, "", { icon = "right", height = 24, title = L["Next step"] }, Move(1))
    frame.next:SetPoint("RIGHT", -PAD, 0)
    frame.navText = Theme.Text(foot, 12, Color.muted)
    frame.navText:SetWidth(64)
    frame.navText:SetJustifyH("CENTER")
    frame.navText:SetPoint("RIGHT", frame.next, "LEFT", -4, 0)
    frame.prev = Theme.Button(foot, "", { icon = "left", height = 24, title = L["Previous step"] }, Move(-1))
    frame.prev:SetPoint("RIGHT", frame.navText, "LEFT", -4, 0)
    return foot
end

---------------------------------------------------------------------------
-- Les objets à renseigner : sans prix connu, ou sans estimation de temps
---------------------------------------------------------------------------

local function BuildUnknown(pane)
    local box = Theme.Panel(pane, Color.panel, { 0.62, 0.40, 0.16 })
    box:SetSize(INNER, 124)
    box:SetPoint("TOPLEFT", PAD, -(HERO + 12))
    box.index = 1
    box.icon = Theme.ItemIcon(box, 38)
    box.icon:SetPoint("TOPLEFT", 12, -12)
    box.name = Theme.Text(box, 15)
    box.name:SetPoint("TOPLEFT", 60, -13)
    box.name:SetWidth(INNER - 72)
    box.sub = Theme.Text(box, 12, Color.muted, INNER - 72)
    box.sub:SetPoint("TOPLEFT", 60, -34)

    local function Row()
        return Hours.unknown and Hours.unknown[box.index]
    end
    -- Le prix : une case pour l'or, une pour l'argent. Rien n'est enregistré
    -- avant OK ou Entrée, le temps de remplir les deux.
    local function SavePrice()
        local row = Row()
        local price = (Text.ReadNumber(box.edit:GetText()) or 0) + (Text.ReadNumber(box.silver:GetText()) or 0) / 100
        if row and price > 0 then
            box.edit:ClearFocus()
            box.silver:ClearFocus()
            Hours.SetPrice(row.cand.entry, price)
            core.RefreshFromFirst()
        end
    end
    local function PriceField(width, other)
        local field = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
        field:SetSize(width, 20)
        field:SetAutoFocus(false)
        field:SetMaxLetters(7)
        field:SetFontObject("GameFontHighlight")
        field:SetJustifyH("CENTER")
        field:SetScript("OnEnterPressed", SavePrice)
        field:SetScript("OnEscapePressed", field.ClearFocus)
        field:SetScript("OnTabPressed", function()
            box[other]:SetFocus()
        end)
        return Theme.Field(field)
    end
    box.edit = PriceField(50, "silver")
    box.edit:SetPoint("BOTTOMLEFT", 18, 15)
    box.unit = Theme.Text(box, 12)
    box.unit:SetPoint("LEFT", box.edit, "RIGHT", 10, 0)
    box.unit:SetText(L["gold"])
    box.silver = PriceField(36, "edit")
    box.silver:SetPoint("LEFT", box.unit, "RIGHT", 14, 0)
    box.silverUnit = Theme.Text(box, 12)
    box.silverUnit:SetPoint("LEFT", box.silver, "RIGHT", 10, 0)
    box.silverUnit:SetText(L["silver"])
    box.ok = Theme.Button(box, L["OK"], { primary = true, height = 24 }, SavePrice)
    box.ok:SetPoint("LEFT", box.silverUnit, "RIGHT", 12, 0)
    box.absent = Theme.Button(box, L["Not for sale"], { height = 24,
        tip = L["Sets this item aside for 24 hours. It is not removed from GearQuest."] }, function()
        local row = Row()
        if row then
            Hours.SetAbsent(row.cand.entry)
            box.shownKey = nil
            core.RefreshFromFirst()
        end
    end)
    box.absent:SetPoint("LEFT", box.ok, "RIGHT", 6, 0)
    box.search = Theme.Button(box, "", { icon = "lens", height = 24, title = L["Search at the auction house"],
        tip = L["Open the auction house first, on its Buy tab."] }, function()
        if Row() then
            Text.SearchItem(Row().cand)
        end
    end)
    box.search:SetPoint("LEFT", box.absent, "RIGHT", 6, 0)
    -- Sans estimation : le développeur doit le savoir pour l'ajouter.
    box.report = Theme.Button(box, L["Report to the developer"], { icon = "bubble", primary = true, height = 24,
        tip = L["Opens the feedback window. The report already lists the items without a time estimate."] }, function()
        ns.OpenFeedback(true)
    end)
    box.report:SetPoint("BOTTOMLEFT", 12, 12)
    box.open = Theme.Button(box, "GearQuest", { height = 24, title = L["Open in GearQuest"] }, function()
        core.OpenInGearQuest(Row() and Row().cand)
    end)
    box.open:SetPoint("BOTTOMRIGHT", -12, 12)
    box.remove = Theme.Button(box, L["Remove"], { height = 24,
        tip = L["The objective is removed, like “Remove” in GearQuest. You can bring it back with “Restore” in GearQuest."] }, function()
        local row = Row()
        if row and core.HasGQ("Log", "RemoveHunt") then
            core.GQCall("Log", "RemoveHunt", row.cand.entry)
            core.Refresh()
        end
    end)
    box.remove:SetPoint("RIGHT", box.open, "LEFT", -6, 0)
    return box
end

local function RenderUnknown()
    local list, box = Hours.unknown or {}, frame.unknownBox
    box.index = math.max(1, math.min(box.index, #list))
    local row = list[box.index]
    local cand = row.cand
    local asks = 0
    for _, other in ipairs(list) do
        asks = asks + (other.ask and 1 or 0)
    end
    FillHero(KIND.unknown, asks == #list and L["Enter the missing prices"] or L["Items to fill in"],
        L["They may be better than your current path."])
    box.icon:SetItem(Text.Icon(cand.entry.itemId), Quality(cand.targetLink))
    box.name:SetText(core.ItemName(cand.entry, cand.targetLink))
    Theme.Tint(box.name, QualityColor(cand.targetLink))
    box.sub:SetText(core.SlotLabel(cand.slotName) .. "  ·  " .. Hex.good .. Plus(cand.gain) .. " pts|r\n"
        .. (row.ask and L["Search for it at the auction house, then enter its price."] or L["Its time is unknown: report it, and it will be added."]))
    for _, key in ipairs({ "edit", "unit", "silver", "silverUnit", "ok", "absent", "search" }) do
        box[key]:SetShown(row.ask)
    end
    box.report:SetShown(not row.ask)
    -- Un autre objet : on vide les cases. Le même : on garde la saisie.
    local key = Hours.ItemKey(cand.entry)
    if box.shownKey ~= key then
        box.shownKey = key
        box.edit:SetText("")
        box.silver:SetText("")
    end
    local blocks = { { type = "header", text = L["ALL THE ITEMS: %d"]:format(#list) } }
    for i, other in ipairs(list) do
        blocks[#blocks + 1] = ItemBlock(other.cand, { sub = core.SlotLabel(other.cand.slotName), right = Plus(other.gain) .. " pts",
            rightColor = Color.good, rightSub = other.ask and L["price needed"] or L["time unknown"], selected = i == box.index,
            click = function()
                box.index = i
                Window.Render()
            end })
    end
    Show(blocks)
end

---------------------------------------------------------------------------
-- L'équipement final
---------------------------------------------------------------------------

local function GoalShare()
    local goal = Hours.destination
    if not goal or goal.goal <= 0 then
        return nil
    end
    return goal.now / goal.goal, goal
end

local function RenderGoal()
    local share, goal = GoalShare()
    FillHero(KIND.goal, L["Your final gear"], L["%d of %d points"]:format(goal.now, goal.goal))
    local worn, left = 0, {}
    local blocks = { { type = "header", text = L["THE BEST ITEM OF EACH SLOT"], note = L["average time to get it"] } }
    for _, line in ipairs(goal.rows) do
        local cand = line.cand
        local link = cand and cand.targetLink or line.link
        if link then
            local name = cand and core.ItemName(cand.entry, cand.targetLink) or core.Suffix.WornName(link) or "?"
            worn = worn + (cand and 0 or 1)
            left[#left + 1] = { type = "item", cand = cand or { entry = { itemId = tonumber(link:match("item:(%d+)")) }, targetLink = link },
                icon = Text.Icon(tonumber(link:match("item:(%d+)"))), quality = Quality(link), name = name, color = QualityColor(link),
                sub = core.SlotLabel(line.slotName) .. (line.enchant and "  ·  " .. ns.Enchants.ShortName(line.enchant) or ""),
                right = cand and Text.Duration(line.hours) or L["worn"], rightColor = cand and Color.gold or Color.good,
                rightSub = cand and cand.level and L["level %d"]:format(cand.level) or nil }
        end
    end
    for _, block in ipairs(left) do
        blocks[#blocks + 1] = block
    end
    FillTiles({
        { L["PROGRESS"], ("%d %%"):format(math.floor(share * 100)), color = Color.gold },
        { L["ALREADY WORN"], ("%d / %d"):format(worn, #left) },
        { L["POINTS TO WIN"], ("+%d"):format(math.max(0, goal.goal - goal.now)), color = Color.good },
    })
    Show(blocks)
end

---------------------------------------------------------------------------
-- Une étape
---------------------------------------------------------------------------

local function RenderStep(activity)
    local view = ns.view
    local run, enchant = activity.kind == "run", activity.enchant
    local kind = Window.Kind(activity)
    local cand = activity.items[activity.selected or 1].cand
    FillHero(kind, Title(activity), Place(activity), cand, not run and not enchant and QualityColor(activity.targetLink) or nil)

    local facts = {
        { run and L["AVERAGE GAIN"] or L["GAIN"], Plus(Points(activity)) .. " pts", run and L["per run"] or core.SlotLabel(cand.slotName), color = Color.good },
        { L["TIME"], Text.Duration(activity.hours), run and L["per run"] or L[RELIABILITY[activity.reliability] or "rough estimate"] },
        { L["PRIORITY"], core.FormatNumber(activity.rate), L["points per hour"], color = Color.gold },
    }
    local label, value, sub, subColor = KeyFact(activity)
    if label then
        facts[4] = { label, value, sub, subColor }
    end
    FillTiles(facts)

    -- Un objet déjà obtenu : plus besoin de sa suite de quêtes ni de son donjon.
    local owned = StepOf(activity, "equip") ~= nil
    -- Sans le jeton du palier 1, sa quête n'est pas encore à faire.
    local noToken = activity.items[activity.selected or 1].way.noToken
    local path = not enchant and not owned and not noToken and view.BuildPath(activity.entry, activity.targetLink) or nil
    local journal = not enchant and not owned and ns.Journal.ForEntry(activity.entry, run and { name = Text.JournalKey(activity) } or path and path.dungeon) or nil
    local blocks = {}
    local actions = FillActions(activity, path, journal)
    AddWarnings(blocks, activity)
    AddSteps(blocks, activity, path)
    AddItems(blocks, activity)
    view.state.incomplete = GetItemInfo(activity.targetLink) == nil
    AddGain(blocks, activity)
    AddDetails(blocks, activity, path, journal)
    Show(blocks)

    local tracked = view.IsTracked(activity.entry)
    -- Rien de tout cela n'existe pour un enchantement.
    for _, key in ipairs({ "trackBtn", "removeBtn", "openBtn" }) do
        frame[key]:SetShown(not enchant)
    end
    frame.trackBtn:SetText(tracked and L["Tracked"] or L["Track"])
    frame.trackBtn:SetEnabled(not tracked and activity.entry.id ~= nil and core.HasGQ("Log", "TrackHunt"))
    frame.removeBtn:SetEnabled(core.HasGQ("Log", "RemoveHunt") and core.HasGQ("Data", "EntryListKey"))
    frame.openBtn:SetEnabled(activity.entry.id ~= nil and core.HasGQ("Log", "SelectHunt"))
    for i = 1, 2 do
        if activity.baseLinks[i] and not GetItemInfo(activity.baseLinks[i]) then
            view.state.incomplete = true
        end
    end
    return actions
end

---------------------------------------------------------------------------
-- La partie gauche : ce qu'il manque, le chemin, l'équipement final et l'or
---------------------------------------------------------------------------

-- Une carte orange : l'add-on a besoin du joueur.
local function BuildCard(side)
    local card = CreateFrame("Button", nil, side)
    card:SetSize(SIDE - 20, 44)
    card.fill = Theme.Fill(card, { 0.24, 0.155, 0.075, 1 })
    card.border = Theme.Border(card, { 0.72, 0.46, 0.18 })
    card.badge = Theme.Badge(card, 28)
    card.badge:SetPoint("LEFT", 8, 0)
    card.badge:Set(KIND.unknown)
    card.title = Theme.Text(card, 13, { 1, 0.90, 0.76 })
    card.title:SetPoint("TOPLEFT", 44, -7)
    card.title:SetWidth(SIDE - 88)
    card.sub = Theme.Text(card, 11, Color.muted)
    card.sub:SetPoint("BOTTOMLEFT", 44, 7)
    card.sub:SetWidth(SIDE - 88)
    card.go = Theme.Icon(card, "right", 12, Color.warn)
    card.go:SetPoint("RIGHT", -8, 0)
    card.OnHover = function(_, on)
        Theme.Paint(card.fill, on and { 0.32, 0.21, 0.10 } or { 0.24, 0.155, 0.075 })
    end
    Theme.Tooltip(card)
    card:SetScript("OnClick", function()
        Window.Go(screen == "unknown" and "step" or "unknown")
    end)
    return card
end

-- L'or par heure, tant qu'il n'est pas donné : sans lui, aucun achat.
local function BuildGoldAsk(side)
    local box = Theme.Panel(side, { 0.24, 0.155, 0.075, 1 }, { 0.72, 0.46, 0.18 })
    box:SetSize(SIDE - 20, 86)
    box.text = Theme.Text(box, 12, { 1, 0.90, 0.76 }, SIDE - 40)
    box.text:SetPoint("TOPLEFT", 10, -9)
    box.text:SetText(L["How much gold do you earn per hour of farming? Purchases can't be compared without it."])
    box.edit = Theme.Field(Text.NumberBox(box, 60, function() return Hours.Options().gold end, Text.SetGold))
    box.edit:SetPoint("BOTTOMLEFT", 16, 10)
    box.unit = Theme.Text(box, 12)
    box.unit:SetPoint("LEFT", box.edit, "RIGHT", 10, 0)
    box.unit:SetText(L["gold per hour"])
    box.ok = Theme.Button(box, L["OK"], { primary = true, height = 22 }, function()
        box.edit:ClearFocus()
    end)
    box.ok:SetPoint("BOTTOMRIGHT", -10, 9)
    return box
end

local function BuildRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(SIDE - 20, ROW - 4)
    row.fill = Theme.Fill(row, Color.panel)
    row.wash = row:CreateTexture(nil, "BACKGROUND", nil, -7)
    row.wash:SetAllPoints()
    row.wash:SetTexture(Theme.ART .. "Fade.png")
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetPoint("TOPLEFT")
    row.bar:SetPoint("BOTTOMLEFT")
    row.bar:SetWidth(3)
    row.badge = Theme.Badge(row, 28)
    row.badge:SetPoint("LEFT", 10, 0)
    row.gain = Theme.Text(row, 12, Color.good)
    row.gain:SetPoint("TOPRIGHT", -8, -6)
    row.time = Theme.Text(row, 11, Color.muted)
    row.time:SetPoint("BOTTOMRIGHT", -8, 6)
    row.title = Theme.Text(row, 13)
    row.title:SetPoint("TOPLEFT", 46, -5)
    row.sub = Theme.Text(row, 11)
    row.sub:SetPoint("BOTTOMLEFT", 46, 6)
    function row:Colors(hovered)
        local color = self.kind.color
        Theme.Paint(self.fill, (self.on or hovered) and Color.raised or Color.panel)
        self.wash:SetVertexColor(color[1], color[2], color[3], self.on and 0.38 or hovered and 0.18 or 0)
        Theme.Paint(self.bar, color, self.on and 1 or 0.55)
    end
    row.OnHover = function(self, on)
        self:Colors(on)
    end
    Theme.Tooltip(row)
    row:SetScript("OnClick", function(self)
        Window.Select(self.index)
    end)
    return row
end

local function FillList(results, selected)
    local list = frame.list
    for i, activity in ipairs(results) do
        local row = list.rows[i]
        if not row then
            row = BuildRow(list.child)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            list.rows[i] = row
        end
        local kind = Window.Kind(activity)
        row.index, row.kind, row.on = i, kind, i == selected
        row.badge:Set(kind)
        row.gain:SetText(Plus(Points(activity)) .. " pts")
        row.time:SetText(Text.Duration(activity.hours))
        row.title:SetText(Title(activity))
        row.title:SetWidth(SIDE - 20 - 46 - 14 - (row.gain:GetStringWidth() or 0))
        local detail = activity.enchant and activity.enchant.itemName
            or activity.kind == "run" and (#activity.items > 1 and L["%d items"]:format(#activity.items) or core.SlotLabel(activity.items[1].cand.slotName))
            or core.SlotLabel(activity.items[1].cand.slotName)
        local tint = ("|cff%02x%02x%02x"):format(math.min(255, kind.color[1] * 255), math.min(255, kind.color[2] * 255), math.min(255, kind.color[3] * 255))
        row.sub:SetText((activity.level and Hex.warn .. L["Lvl %d"]:format(activity.level) .. "|r " or "")
            .. tint .. L[kind.label] .. "|r" .. Hex.muted .. "  " .. detail .. "|r")
        row.sub:SetWidth(SIDE - 20 - 46 - 14 - (row.time:GetStringWidth() or 0))
        row:Colors(false)
        row:Show()
    end
    for i = #results + 1, #list.rows do
        list.rows[i]:Hide()
    end
    list:SetContent(math.max(1, #results * ROW - 4))
end

local function BuildSide()
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", 1, -HEAD)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDE - 1)
    Theme.Fill(side, Color.side)
    local edge = side:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPRIGHT")
    edge:SetPoint("BOTTOMRIGHT")
    edge:SetWidth(1)
    Theme.Paint(edge, Color.line)

    frame.goldBox = BuildGoldAsk(side)
    frame.unknownCard = BuildCard(side)
    frame.listTitle = Theme.Text(side, 12, Color.gold)
    frame.listCount = Theme.Text(side, 11, Color.muted)
    frame.list = Theme.Scroll(side, "GearAutopilotList")
    frame.list.rows = {}

    -- Les deux réglages qui changent tout le chemin, toujours sous la main.
    local gold = CreateFrame("Frame", nil, side)
    gold:SetPoint("BOTTOMLEFT", 10, 10)
    gold:SetSize(SIDE - 20, 48)
    local function Setting(y, text, box)
        local label = Theme.Text(gold, 12, Color.muted)
        label:SetPoint("BOTTOMLEFT", 0, y + 4)
        label:SetText(text)
        Theme.Field(box)
        box:SetPoint("BOTTOMRIGHT", -6, y)
        return box
    end
    frame.goldEdit = Setting(26, L["Gold per hour"], Text.NumberBox(gold, 60, function() return Hours.Options().gold end, Text.SetGold))
    frame.purseEdit = Setting(0, L["Gold to spend"], Text.PurseBox(gold, 60))

    -- L'équipement final : la progression, et la liste au clic.
    local goal = CreateFrame("Button", nil, side)
    goal:SetPoint("BOTTOMLEFT", gold, "TOPLEFT", 0, 10)
    goal:SetSize(SIDE - 20, 54)
    goal.fill = Theme.Fill(goal, Color.panel)
    goal.border = Theme.Border(goal)
    goal.icon = Theme.Icon(goal, "helm", 18, Color.gold)
    goal.icon:SetPoint("TOPLEFT", 10, -9)
    goal.title = Theme.Text(goal, 13)
    goal.title:SetPoint("TOPLEFT", 34, -10)
    goal.title:SetText(L["Final gear"])
    goal.percent = Theme.Text(goal, 14, Color.gold)
    goal.percent:SetPoint("TOPRIGHT", -26, -9)
    goal.go = Theme.Icon(goal, "right", 11, Color.muted)
    goal.go:SetPoint("TOPRIGHT", -9, -11)
    goal.bar = Theme.Bar(goal, 9)
    goal.bar:SetPoint("BOTTOMLEFT", 10, 10)
    goal.bar:SetWidth(SIDE - 40)
    goal.OnHover = function(_, on)
        Theme.Paint(goal.fill, (on or screen == "goal") and Color.raised or Color.panel)
        goal.border.Paint((on or screen == "goal") and Color.gold or Color.line)
    end
    Theme.Tooltip(goal, L["Final gear"], L["The best item of each slot, whatever the time it takes."])
    goal:SetScript("OnClick", function()
        Window.Go(screen == "goal" and "step" or "goal")
    end)
    frame.goalCard = goal
    return side
end

-- Empile les cartes du haut et donne le reste à la liste.
local function LayoutSide()
    local y = 10
    for _, box in ipairs({ frame.goldBox, frame.unknownCard }) do
        if box:IsShown() then
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", 10, -y)
            y = y + box:GetHeight() + 8
        end
    end
    frame.listTitle:ClearAllPoints()
    frame.listTitle:SetPoint("TOPLEFT", 11, -(y + 2))
    frame.listCount:ClearAllPoints()
    frame.listCount:SetPoint("TOPRIGHT", -11, -(y + 3))
    y = y + 22
    frame.list:ClearAllPoints()
    frame.list:SetPoint("TOPLEFT", 10, -y)
    -- Tout en bas : l'or (48), l'équipement final (54) et leurs marges.
    frame.list:SetSize(SIDE - 20, HEIGHT - HEAD - 1 - y - (frame.goalCard:IsShown() and 134 or 70))
end

---------------------------------------------------------------------------
-- La fenêtre
---------------------------------------------------------------------------

local function BuildHead()
    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEAD - 1)
    Theme.Fill(head, Color.raised)
    local shade = head:CreateTexture(nil, "BACKGROUND", nil, -7)
    shade:SetAllPoints()
    shade:SetTexture(Theme.ART .. "FadeDown.png")
    shade:SetVertexColor(1, 0.85, 0.6, 0.07)
    local edge = head:CreateTexture(nil, "BORDER")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetPoint("BOTTOMRIGHT")
    edge:SetHeight(1)
    Theme.Paint(edge, { 0.52, 0.42, 0.24 })
    local logo = head:CreateTexture(nil, "ARTWORK")
    logo:SetSize(34, 34)
    logo:SetPoint("LEFT", 10, 0)
    logo:SetTexture(Theme.ART .. "LogoRound.png")
    local title = Theme.Text(head, 17, Color.gold)
    title:SetPoint("LEFT", logo, "RIGHT", 10, 0)
    title:SetText("Gear Autopilot")

    local close = Theme.Button(head, "", { icon = "close", height = 24, bare = true }, function()
        frame:Hide()
    end)
    close:SetPoint("RIGHT", -8, 0)
    frame.feedbackBtn = Theme.Button(head, L["Feedback"], { icon = "bubble", height = 24,
        tip = L["A bug, a wrong suggestion, an idea? Tell the author in two clicks."] }, function()
        if ns.OpenFeedback then
            ns.OpenFeedback()
        end
    end)
    frame.feedbackBtn:SetPoint("RIGHT", close, "LEFT", -8, 0)
    frame.optionsBtn = Theme.Button(head, L["Options"], { icon = "cog", height = 24,
        tip = L["All settings of Gear Autopilot. Also in Esc > Options > AddOns."] }, function()
        if ns.OpenOptions then
            ns.OpenOptions()
        end
    end)
    frame.optionsBtn:SetPoint("RIGHT", frame.feedbackBtn, "LEFT", -6, 0)
    frame.profBtn = Theme.Button(head, L["Professions"], { icon = "craft", height = 24,
        tip = L["Choose your professions: crafted items that bind when picked up, and items that need a profession to be worn, are only suggested for them."] },
        ns.view.ToggleProfessions)
    frame.profBtn:SetPoint("RIGHT", frame.optionsBtn, "LEFT", -6, 0)
    return head
end

function Window.Build()
    if frame then
        return frame
    end
    local view = ns.view
    frame = CreateFrame("Frame", "GearAutopilotFrame", UIParent)
    Window.frame = frame
    frame:SetSize(WIDTH, HEIGHT)
    -- Un petit écran, ou une grande échelle d'interface : elle doit tenir.
    local room = UIParent:GetHeight() or 0
    if room > 0 and room < HEIGHT + 30 then
        frame:SetScale(room / (HEIGHT + 30))
    end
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
        view.SavePosition(self)
    end)
    view.ApplyPosition(frame)
    frame:SetFrameStrata("HIGH")
    frame:Hide()
    tinsert(UISpecialFrames, frame:GetName())
    Theme.Dress(frame, true)
    frame.kind = KIND.goal

    frame.head = BuildHead()
    frame.side = BuildSide()
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", SIDE, -HEAD)
    pane:SetPoint("BOTTOMRIGHT", -1, 1)
    frame.pane = pane
    frame.hero = BuildHero(pane)
    frame.tiles = BuildTiles(pane)
    frame.actions = BuildActions(pane)
    frame.unknownBox = BuildUnknown(pane)
    frame.foot = BuildFoot(pane)
    frame.bar = Theme.Bar(pane, 12)
    frame.bar:SetPoint("TOPLEFT", PAD, -(HERO + 16))
    frame.bar:SetWidth(INNER)
    frame.scroll = Theme.Scroll(pane, "GearAutopilotScroll")
    frame:SetScript("OnShow", function()
        screen = "step"
        view.OnShow()
    end)
    return frame
end

function Window.Go(name)
    screen = name
    frame.scroll:Go(0)
    Window.Render()
end

function Window.Select(index)
    ns.view.state.index = index
    Window.Go("step")
    frame.list:Reveal((index - 1) * ROW, index * ROW - 4)
end

-- Rien à montrer : chargement, GearQuest absent, ou plus rien à améliorer.
local function RenderEmpty()
    local state = ns.view.state
    local title, text, progress
    if state.message then
        title, text = L["GearQuest not found"], state.message
    elseif not state.results then
        progress = Hours.progress or 0
        title = L["Finding your fastest path…"]
        text = L["Gear Autopilot compares hundreds of items to find your fastest path. This takes a few seconds, only the first time you open this window after logging in. You can keep playing."]
    elseif state.pending then
        title, text = L["Loading…"], L["GearQuest's recommended items are loading. The window updates by itself."]
    else
        title = L["All up to date"]
        text = #(Hours.unknown or {}) > 0 and L["No objective with a known time."] or L["None of GearQuest's items beats your current gear."]
    end
    FillHero(state.results and #(Hours.unknown or {}) == 0 and KIND.goal or KIND.wait, title, progress and ("%d %%"):format(math.floor(progress * 100)) or "")
    frame.bar:SetShown(progress ~= nil)
    if progress then
        frame.bar:Set(progress, INNER)
    end
    Show({ { type = "text", text = text } })
end

function Window.Render()
    if not frame or not frame:IsShown() then
        return
    end
    local state = ns.view.state
    local results = not state.message and state.results or {}
    local ready = state.results ~= nil and not state.message and not state.pending
    local unknown = ready and #(Hours.unknown or {}) or 0
    local share = ready and GoalShare() or nil
    if screen == "unknown" and unknown == 0 or screen == "goal" and not share then
        screen = "step"
    end
    state.index = math.max(1, math.min(state.index or 1, math.max(1, #results)))
    local activity = results[state.index]
    local showing = screen == "step" and (activity and "step" or "empty") or screen

    -- À gauche.
    frame.goldBox:SetShown(ready and Hours.needGold or false)
    frame.goldBox.edit:Show_()
    frame.unknownCard:SetShown(unknown > 0)
    if unknown > 0 then
        local asks = 0
        for _, row in ipairs(Hours.unknown) do
            asks = asks + (row.ask and 1 or 0)
        end
        frame.unknownCard.title:SetText(unknown == 1 and L["1 item to fill in"] or L["%d items to fill in"]:format(unknown))
        frame.unknownCard.sub:SetText(asks == 0 and L["Their time is unknown"] or asks == unknown and L["Their price is unknown"] or L["Price or time unknown"])
        frame.unknownCard.border.Paint(screen == "unknown" and Color.warn or { 0.72, 0.46, 0.18 })
    end
    frame.goalCard:SetShown(share ~= nil)
    if share then
        frame.goalCard.percent:SetText(("%d %%"):format(math.floor(share * 100)))
        frame.goalCard.bar:Set(share, SIDE - 40)
        frame.goalCard:OnHover(false)
    end
    frame.goldEdit:Show_()
    frame.purseEdit:Show_()
    frame.listTitle:SetText(#results > 0 and L["YOUR FASTEST PATH"] or "")
    frame.listCount:SetText(#results > 0 and L["%d steps"]:format(#results) or "")
    LayoutSide()
    FillList(results, screen == "step" and state.index or 0)

    -- À droite.
    frame.tiles:SetShown(showing == "step" or showing == "goal")
    frame.unknownBox:SetShown(showing == "unknown")
    frame.bar:Hide()
    frame.foot:SetShown(showing == "step")
    local actions = false
    if showing == "step" then
        if activity.key ~= frame.shownKey then
            frame.shownKey = activity.key
            frame.scroll:Go(0)
        end
        frame.prev:SetEnabled(state.index > 1)
        frame.next:SetEnabled(state.index < #results)
        frame.navText:SetText(("%d / %d"):format(state.index, #results))
        actions = RenderStep(activity)
    else
        FillActions(nil)
        if showing == "unknown" then
            RenderUnknown()
        elseif showing == "goal" then
            RenderGoal()
        else
            RenderEmpty()
        end
    end
    local top = HERO + 14
    if showing == "step" or showing == "goal" then
        top = HERO + TILES + 12
    elseif showing == "unknown" then
        top = HERO + 12 + frame.unknownBox:GetHeight() + 14
    elseif frame.bar:IsShown() then
        top = HERO + 42
    end
    if actions then
        frame.actions:ClearAllPoints()
        frame.actions:SetPoint("TOPLEFT", PAD, -top)
        top = top + 38
    end
    frame.scroll:ClearAllPoints()
    frame.scroll:SetPoint("TOPLEFT", PAD, -top)
    frame.scroll:SetSize(INNER, HEIGHT - HEAD - 1 - top - (frame.foot:IsShown() and FOOT + 8 or 10))
    frame.scroll:Go(frame.scroll:GetVerticalScroll() or 0)
end

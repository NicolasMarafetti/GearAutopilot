-- Gear Autopilot : le gain par heure dans la fenêtre et dans les options.
-- Les textes et les cases de saisie ; la fenêtre est dans Window.lua, les
-- calculs dans Hours.lua.

local _, ns = ...
local L = ns.L
local core = ns.core
local Hours = ns.Hours

local UI = {}
ns.HoursUI = UI

---------------------------------------------------------------------------
-- Textes
---------------------------------------------------------------------------

-- « 45 min », « 6 h », « 7 h 45 ».
function UI.Duration(hours)
    local minutes = math.max(1, math.floor(hours * 60 + 0.5))
    if minutes < 60 then
        return L["%d min"]:format(minutes)
    end
    local whole, rest = math.floor(minutes / 60), minutes % 60
    -- Au-delà de 10 h, les minutes n'apprennent plus rien.
    if whole >= 10 then
        return L["%d h"]:format(math.floor(minutes / 60 + 0.5))
    end
    if rest == 0 then
        return L["%d h"]:format(whole)
    end
    return L["%d h %02d"]:format(whole, rest)
end

function UI.Gold(copper)
    local silver = math.max(1, math.floor(copper / 100 + 0.5))
    if silver >= 1000 then
        return L["%d gold"]:format(math.floor(silver / 100 + 0.5))
    end
    local gold = math.floor(silver / 100)
    silver = silver % 100
    if gold == 0 then
        return L["%d silver"]:format(silver)
    elseif silver == 0 then
        return L["%d gold"]:format(gold)
    end
    return L["%d gold %d silver"]:format(gold, silver)
end

local function Percent(chance)
    local value = chance * 100
    local text
    if value >= 10 then
        text = ("%d"):format(math.floor(value + 0.5))
    elseif value >= 0.95 then
        text = core.FormatNumber(value)
    else
        text = ("%.2f"):format(value)
        if ns.IsFrench() then
            text = text:gsub("%.", ",")
        end
    end
    return L["%s%%"]:format(text)
end

UI.Percent = Percent

local function RateText(rate)
    return L["%s pts per hour"]:format(core.FormatNumber(rate))
end
UI.RateText = RateText

-- Le nom d'une activité : le donjon, ou l'objet.
function UI.Title(activity)
    if activity.kind == "run" then
        return Hours.InstanceName(activity.instance)
    elseif activity.enchant then
        return L["%s on %s"]:format(ns.Enchants.ShortName(activity.enchant.row), activity.enchant.itemName)
    end
    return core.ItemName(activity.entry, activity.targetLink)
end

local function ReputationText(need)
    local rank = need.rankText or _G["FACTION_STANDING_LABEL" .. ({ Neutral = 4, Friendly = 5, Honored = 6, Revered = 7, Exalted = 8 })[need.rank]]
        or need.rank
    return L["%s with %s, %d points to go"]:format(rank, Hours.FactionName(need.faction), need.missing)
end

-- Une étape : son texte, et un conseil dessous.
local function StepText(step)
    if step.kind == "equip" then
        return step.place == "bag" and L["Equip it: it is in your bags"] or L["Take it out of your bank, then equip it"]
    elseif step.kind == "auction" then
        local text = L["Buy it at the auction house for %s"]:format(UI.Gold(step.copper))
        if step.region then
            return text, L["None for sale right now: this is the average sale price in your region."]
        elseif not step.onSale then
            return text, L["None for sale right now: this is the average market price."]
        end
        return text, step.typed and L["Price you entered, kept 7 days."] or nil
    elseif step.kind == "guide" then
        return L[step.text], step.tip and L[step.tip] or nil
    elseif step.kind == "token" then
        local where = L["He stands by the mailbox of the tower, in Mount Hyjal (68.6, 47.6)."]
        if step.quest then
            return L["Take the quest “%s” from Loren Ravenlock"]:format(core.TL(step.quest)),
                where .. " " .. L["Its items only drop if you have the quest."]
        end
        return L["Bring everything back to Loren Ravenlock and choose your piece"], where
    elseif step.kind == "collect" then
        if not step.instance then
            return L["Gather %d × %s"]:format(step.count, step.name), L[step.tip or "On the ground in the Plaguelands. Rough estimate."]
        end
        local where = Hours.InstanceName(step.instance)
        return step.runs == 1 and L["Gather %d × %s: one run of %s"]:format(step.count, step.name, where)
            or L["Gather %d × %s: about %d runs of %s"]:format(step.count, step.name, step.runs, where),
            step.chance and L["Drop chance: about %s"]:format(Percent(step.chance)) or nil
    elseif step.kind == "runs" then
        local where = Hours.InstanceName(step.instance)
        return step.count == 1 and L["Run %s once, for its quest"]:format(where)
            or L["Run %s %d times, for its quests"]:format(where, step.count)
    elseif step.kind == "materials" then
        return (step.kit and L["Buy it at the auction house for %s"] or L["Buy the materials at the auction house for %s"]):format(UI.Gold(step.copper)),
            not step.onSale and L["Not everything is for sale right now: average market prices."] or nil
    elseif step.kind == "applykit" then
        return L["Use it on the item"]
    elseif step.kind == "enchanter" then
        return L["Ask an enchanter for %s, tip: %s"]:format(ns.Enchants.Name(step.row), UI.Gold(step.copper))
    elseif step.kind == "arcanum" then
        return step.copper and L["%s, and pay %s"]:format(L[step.text], UI.Gold(step.copper)) or L[step.text], step.tip and L[step.tip] or nil
    elseif step.kind == "forge" then
        return step.copper and L["%s, and pay %s"]:format(L[step.text], UI.Gold(step.copper)) or L[step.text]
    elseif step.kind == "recipe" then
        local name = step.recipe and C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(step.recipe) or step.name or L["Recipe"]
        return L["Buy %s: %s"]:format(name, UI.Gold(step.copper)), step.faction and L["Sold by %s."]:format(Hours.FactionName(step.faction))
            or step.auction and L["At the auction house."] or nil
    elseif step.kind == "craft" then
        if step.own or step.self then
            local have = step.skill and Hours.ProfessionRank(step.profession)
            return L["Craft it: %s of materials"]:format(UI.Gold(step.copper)), have and have < step.skill
                and L["Needs skill %d, you have %d: this time is not counted."]:format(step.skill, have) or nil
        end
        return L["Have it crafted: %s of materials"]:format(UI.Gold(step.copper)),
            L["None at the auction house: this is the price of its materials."]
    elseif step.kind == "gold" then
        return L["Earn %s for the vendor"]:format(UI.Gold(step.copper))
    elseif step.kind == "reals" then
        if step.missing <= 0 then
            return L["You have the %d Tarnished Undermine Reals"]:format(step.count)
        end
        local names = {}
        for i = 1, math.min(4, #step.dungeons) do
            local row = step.dungeons[i]
            names[i] = L["%s (%d)"]:format(Hours.InstanceName(row.key), row.count)
        end
        return L["Collect %d Tarnished Undermine Reals (%d to go)"]:format(step.count, step.missing),
            L["From dungeon bosses, once a day each. Best for you: %s."]:format(table.concat(names, ", "))
    elseif step.kind == "reputation" then
        local tip = step.need.known.how
        return ReputationText(step.need), tip and L[tip] or nil
    elseif step.kind == "battleground" then
        local goals = {}
        if step.marks then
            goals[#goals + 1] = L["%d marks"]:format(step.marks)
        end
        if step.reputation then
            goals[#goals + 1] = ReputationText(step.reputation)
        end
        return L["%s until: %s"]:format(Hours.BGName(step.bg), table.concat(goals, ", ")), L[Hours.BG[step.bg].tip]
    elseif step.kind == "honor" then
        local name = Hours.BGName(step.bg)
        if step.bonus then
            name = L["%s, this week's bonus,"]:format(name)
        end
        return L["%s until %d honor"]:format(name, step.honor), L[Hours.BG[step.bg].tip]
    elseif step.kind == "quests" then
        if step.count == 1 then
            return L["1 quest outside dungeons"]
        end
        return L["%d quests outside dungeons"]:format(step.count)
    elseif step.kind == "rare" then
        return L["Find and kill %s, one per hour"]:format(step.npc and core.TL(step.npc) or L["the rare monster"]),
            L["Drop chance: about %s"]:format(Percent(step.chance))
    end
    return ""
end
UI.StepText = StepText

---------------------------------------------------------------------------
-- Briques
---------------------------------------------------------------------------

-- « 12,5 » ou « 12.5 » -> 12.5, sinon nil.
function UI.ReadNumber(text)
    local value = tonumber(((text or ""):gsub(",", "."):gsub("%s", "")))
    return value and value >= 0 and value < 1000000 and value or nil
end

local function NumberText(value)
    if not value then
        return ""
    end
    local text = value == math.floor(value) and ("%d"):format(value) or ("%.1f"):format(value)
    if ns.IsFrench() then
        text = text:gsub("%.", ",")
    end
    return text
end

-- Un champ de nombre : Entrée ou clic ailleurs valide, Échap annule.
function UI.NumberBox(parent, width, get, set)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(8)
    box:SetFontObject("GameFontHighlight")
    box:SetJustifyH("CENTER")
    function box:Show_()
        if not self:HasFocus() then
            self:SetText(NumberText(get()))
            self:SetCursorPosition(0)
        end
    end
    local function Save(self)
        local value = UI.ReadNumber(self:GetText())
        local before = get()
        if self.canBeEmpty and self:GetText() == "" then
            set(nil)
            return
        end
        if value and value ~= before then
            set(value)
        end
    end
    box:SetScript("OnEnterPressed", function(self)
        self.saved = true
        Save(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self.saved = true
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function(self)
        self.saved = false
        self:HighlightText()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        if not self.saved then
            Save(self)
        end
        self:Show_()
    end)
    return box
end

local function Button(parent, text, width, onClick, tooltip)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 20)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    if tooltip then
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end
    return button
end

function UI.Icon(itemId)
    return (GetItemIcon and GetItemIcon(itemId)) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemId))
        or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function UI.ItemTooltip(owner, cand)
    -- L'info-bulle peut perdre le suffixe de l'objet : GearAutopilot.lua le
    -- reprend ici pour calculer ses points.
    owner.gearAutopilotReward, owner.result = true, cand
    local shown = core.GQCall("Data", "ShowEntryItemTooltip", GameTooltip, owner, cand.entry, "ANCHOR_RIGHT")
    if not GameTooltip:IsShown() or shown == false then
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(cand.targetLink)
        GameTooltip:Show()
    end
end

-- MAJ+clic : le lien dans le chat, ou la recherche à l'hôtel des ventes (celui
-- du jeu ou celui de TradeSkillMaster), comme partout dans le jeu.
-- Le jeu ne cherche que le nom de base. Pour un objet à variantes, on écrit
-- nous-mêmes le nom complet, dans la langue du jeu.
local function TSMShown()
    local api = _G.TSM_API
    return type(api) == "table" and core.Safe(api.IsUIVisible, "AUCTION") == true
end

local function SearchFullName(cand)
    -- TradeSkillMaster garde la fenêtre du jeu ouverte, hors de l'écran.
    if TSMShown() then
        return false
    end
    local auction = _G.AuctionHouseFrame
    if not (core.Suffix.Has(cand.entry) and auction and auction:IsVisible() and auction.SetSearchText) then
        return false
    end
    local chat = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or _G.ChatEdit_GetActiveWindow
    if chat and chat() then
        return false
    end
    local base = GetItemInfo(cand.entry.itemId)
    local english = GetLocale():find("^en") ~= nil
    local name = base and english and (base .. " " .. cand.entry.suffix) or core.ItemName(cand.entry, cand.targetLink)
    return auction:SetSearchText(name) and true or false
end

function UI.LinkItem(cand)
    if not (IsModifiedClick and IsModifiedClick("CHATLINK")) then
        return false
    end
    if SearchFullName(cand) then
        return true
    end
    local link = core.Suffix.EntryLink(cand.entry, cand.targetLink)
    if link and HandleModifiedItemClick and HandleModifiedItemClick(link) then
        return true
    end
    -- Objet pas encore chargé par le jeu : son nom dans GearQuest.
    local fact = not link and core.GQCall("Data", "GetItemFact", cand.entry.itemId)
    local auction = _G.AuctionHouseFrame
    if type(fact) == "table" and type(fact.name) == "string" and auction and auction:IsVisible() and auction.SetSearchText then
        auction:SetSearchText(fact.name)
    end
    return true
end

-- Clic simple sur l'objet à acheter : le même geste, sans la touche MAJ.
function UI.SearchItem(cand)
    if SearchFullName(cand) then
        return
    end
    local auction = _G.AuctionHouseFrame
    local link = core.Suffix.EntryLink(cand.entry, cand.targetLink)
    local name = GetItemInfo(cand.entry.itemId) or core.ItemName(cand.entry, cand.targetLink)
    if TSMShown() then
        if link and HandleModifiedItemClick then
            HandleModifiedItemClick(link)
        end
    elseif not (auction and auction:IsVisible() and auction.SetSearchText and auction:SetSearchText(name)) then
        core.Print(L["Open the auction house first, on its Buy tab."])
    end
end

function UI.SetGold(value)
    Hours.Options().gold = value > 0 and value or nil
    core.RefreshFromFirst()
end

-- L'or à dépenser. Vide : l'or que ce personnage a sur lui.
function UI.PurseBox(parent, width)
    local box = UI.NumberBox(parent, width, function()
        return math.floor(Hours.Purse() / 1000) / 10
    end, function(value)
        Hours.SetPurse(value)
        core.RefreshFromFirst()
    end)
    box.canBeEmpty = true
    ns.Theme.Tooltip(box, L["Gold to spend"],
        L["You can count the gold of another character. What you spend is deducted. Empty the field to go back to the gold this character carries."])
    return box
end

local JOURNAL_NAME = { ["Excavation Site"] = "Excavation Site: Wetlands" }

-- Le nom, dans Dungeon Journal, du donjon conseillé. nil s'il ne le connaît pas.
function UI.JournalKey(activity)
    if not activity or activity.kind ~= "run" then
        return nil
    end
    return ns.Journal.Key(activity.instance) or ns.Journal.Key(JOURNAL_NAME[activity.instance])
end

---------------------------------------------------------------------------
-- Options
---------------------------------------------------------------------------

local BONUS_CHOICES = { "auto", "dsi", "ab", "wsg" }

local function BonusText()
    local choice = Hours.Options().bonus
    if choice == "auto" then
        return L["Automatic (%s)"]:format(Hours.BGName(Hours.BonusBG()))
    end
    return Hours.BGName(choice)
end

-- Ajoute la section « Gain par heure » au panneau d'options. Renvoie la
-- dernière région, sous laquelle la suite se place.
function UI.BuildOptions(panel, heading, OptionBox, Add)
    local options = Hours.Options
    local anchor, x, y = heading, 0, -8
    local function Number(text, unit, key, low, high)
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
        label:SetWidth(330)
        label:SetHeight(20)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        local box = UI.NumberBox(panel, 60, function() return options()[key] end, function(value)
            if key == "gold" then
                options().gold = value > 0 and value or nil
            else
                options()[key] = math.max(low, math.min(high, value))
            end
            core.Refresh()
        end)
        box:SetPoint("LEFT", label, "RIGHT", 10, 0)
        local unitText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        unitText:SetPoint("LEFT", box, "RIGHT", 6, 0)
        unitText:SetText(unit)
        panel.numbers = panel.numbers or {}
        table.insert(panel.numbers, box)
        anchor, x, y = label, 0, -4
        return label
    end
    Number(L["Gold you earn per hour of farming"], L["gold"], "gold")
    Number(L["Your share of the loot in dungeons"], "%", "share", 1, 100)
    local last = Number(L["Duration of a dungeon you never finished"], L["min"], "dungeon", 5, 600)
    last = Number(L["Same, for a wing of the Scarlet Monastery"], L["min"], "monastery", 5, 600)
    last = Number(L["Same, for Blackrock Depths"], L["min"], "depths", 5, 600)
    last = Number(L["Duration of a quest outside dungeons"], L["min"], "quest", 1, 600)
    last = Number(L["Hours you play per week (a raid is once a week)"], L["hours"], "week", 1, 168)
    local solo = Add(OptionBox(panel, last, -8, L["I do dungeons alone"],
        L["All the loot is for you: the share above is not used in dungeons."],
        function() return options().solo end,
        function(on)
            options().solo = on
            core.Refresh()
        end))
    local bonusLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bonusLabel:SetPoint("TOPLEFT", solo, "BOTTOMLEFT", 0, -20)
    bonusLabel:SetWidth(330)
    bonusLabel:SetHeight(20)
    bonusLabel:SetJustifyH("LEFT")
    bonusLabel:SetText(L["Battleground with bonus honor this week"])
    local bonus = Button(panel, "", 230, function(self)
        local current = 1
        for i, key in ipairs(BONUS_CHOICES) do
            if key == options().bonus then
                current = i
            end
        end
        options().bonus = BONUS_CHOICES[current % #BONUS_CHOICES + 1]
        self:SetText(BonusText())
        core.Refresh()
    end)
    bonus:SetPoint("LEFT", bonusLabel, "RIGHT", 4, 0)
    panel.RefreshHours = function()
        for _, box in ipairs(panel.numbers) do
            box:Show_()
        end
        bonus:SetText(BonusText())
    end
    return bonusLabel
end

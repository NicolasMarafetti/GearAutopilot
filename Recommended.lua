-- Gear Autopilot : les add-ons recommandés qui manquent.
-- À la connexion, une fenêtre donne leur liste et ce que chacun apporte.
-- « Ne plus me le rappeler » vaut pour tout le compte, pour ces add-ons : elle
-- ne revient que si une mise à jour en recommande un nouveau.

local _, ns = ...
local L = ns.L
local core = ns.core

local Recommended = {}
ns.Recommended = Recommended

-- folders : tous nécessaires.
local LIST = {
    { key = "tsm", name = "TradeSkillMaster", folders = { "TradeSkillMaster" },
        url = "https://www.curseforge.com/wow/addons/tradeskill-master",
        help = "Item prices, with its desktop app. Without it, no purchase at the auction house is estimated." },
    { key = "atlasloot", name = "AtlasLoot Classic Forever", folders = { "AtlasLootClassic" },
        url = "https://www.curseforge.com/wow/addons/atlasloot-forever",
        help = "Exact drop chances of bosses. Without it, averages are used." },
    { key = "journal", name = "DungeonJournal (Forever Dungeon Journal)", folders = { "ForeverDungeonJournal" },
        url = "https://www.curseforge.com/wow/addons/dungeonjournal",
        help = "The real duration of your dungeons, and their wings." },
    { key = "questie", name = "Questie", folders = { "Questie", "QuestieDB" },
        url = "https://www.curseforge.com/wow/addons/questie",
        help = "The steps of quest chains, and rare bosses." },
    { key = "tomtom", name = "TomTom", folders = { "TomTom" },
        url = "https://www.curseforge.com/wow/addons/tomtom",
        help = "The arrow that leads you to each step." },
    { key = "gearscore", name = "GearScore Forever", folders = { "Gearscore_Forever" },
        url = "https://www.curseforge.com/wow/addons/gearscore-forever",
        help = "Your GearScore. Without it, raids are suggested even if your gear is too weak." },
}
Recommended.LIST = LIST

local function AddOnCall(name, ...)
    local fn = (C_AddOns and C_AddOns[name]) or _G[name]
    if type(fn) ~= "function" then
        return nil
    end
    return select(2, pcall(fn, ...))
end

-- « ok », « disabled » (installé mais désactivé) ou « missing ».
local function FolderState(folder)
    if AddOnCall("IsAddOnLoaded", folder) == true then
        return "ok"
    end
    local info = (C_AddOns and C_AddOns.GetAddOnInfo) or _G.GetAddOnInfo
    if type(info) ~= "function" then
        return "ok"
    end
    local ok, name, _, _, _, reason = pcall(info, folder)
    if not ok or not name or reason == "MISSING" then
        return "missing"
    end
    local character = UnitName("player")
    local enabled = C_AddOns and C_AddOns.GetAddOnEnableState and AddOnCall("GetAddOnEnableState", folder, character)
        or AddOnCall("GetAddOnEnableState", character, folder)
    if reason == "DISABLED" or enabled == 0 then
        return "disabled"
    end
    return "ok"
end

function Recommended.Missing()
    local missing = {}
    for _, addon in ipairs(LIST) do
        local state, disabled = "ok", {}
        for _, folder in ipairs(addon.folders) do
            local folderState = FolderState(folder)
            if folderState == "missing" then
                state = "missing"
            elseif folderState == "disabled" then
                disabled[#disabled + 1] = folder
                state = state == "ok" and "disabled" or state
            end
        end
        if state ~= "ok" then
            missing[#missing + 1] = { addon = addon, state = state, disabled = disabled }
        end
    end
    return missing
end

---------------------------------------------------------------------------
-- Fenêtre
---------------------------------------------------------------------------

local WIDTH = 470
local frame

local function Text(parent, template, width)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    text:SetJustifyH("LEFT")
    if width then
        text:SetWidth(width)
    end
    return text
end

local function PanelButton(parent, text, width, onClick)
    return ns.Theme.Button(parent, text, { width = width, height = 24 }, onClick)
end

local function Row(parent)
    local width = WIDTH - 32
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 1)
    row.name = Text(row, "GameFontNormal")
    row.name:SetPoint("TOPLEFT")
    row.state = Text(row, "GameFontRedSmall")
    row.state:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.help = Text(row, "GameFontHighlightSmall", width)
    row.help:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
    -- Le jeu ne peut pas ouvrir de page web : un lien à copier.
    row.link = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.link:SetSize(width - 8, 18)
    row.link:SetPoint("TOPLEFT", row.help, "BOTTOMLEFT", 6, -3)
    row.link:SetFontObject("GameFontHighlightSmall")
    row.link:SetAutoFocus(false)
    row.link:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)
    row.link:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(self.value or "")
            self:HighlightText()
        end
    end)
    row.link:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    row.enable = PanelButton(row, L["Enable"], 110, function(self)
        for _, folder in ipairs(self.folders or {}) do
            AddOnCall("EnableAddOn", folder)
        end
        frame.reload = true
        Recommended.Fill()
    end)
    row.enable:SetPoint("TOPLEFT", row.help, "BOTTOMLEFT", 0, -3)
    return row
end

local function Build()
    frame = CreateFrame("Frame", "GearAutopilotRecommended", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(WIDTH, 200)
    frame:SetPoint("CENTER", 0, 80)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    core.DarkPanel(frame)
    tinsert(UISpecialFrames, frame:GetName())
    frame.title = Text(frame, "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", 16, -14)
    frame.title:SetText(L["Recommended add-ons"])
    frame.intro = Text(frame, "GameFontHighlight", WIDTH - 32)
    frame.intro:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -8)
    frame.rows = {}
    for i = 1, #LIST do
        frame.rows[i] = Row(frame)
    end
    frame.never = PanelButton(frame, L["Don't remind me again"], 200, function()
        local db = core.DB()
        db.remindersOff = type(db.remindersOff) == "table" and db.remindersOff or {}
        for _, addon in ipairs(LIST) do
            db.remindersOff[addon.key] = true
        end
        frame:Hide()
    end)
    frame.never:SetPoint("BOTTOMLEFT", 14, 14)
    frame.close = PanelButton(frame, CLOSE or L["Close"], 110, function()
        if frame.reload then
            ReloadUI()
        else
            frame:Hide()
        end
    end)
    frame.close:SetPoint("BOTTOMRIGHT", -14, 14)
    frame:Hide()
end

local function Layout()
    local y = 14 + (frame.title:GetStringHeight() or 16) + 8 + math.max(frame.intro:GetStringHeight() or 0, 12) + 12
    for _, row in ipairs(frame.rows) do
        if row:IsShown() then
            local height = math.max(row.name:GetStringHeight() or 0, 12) + 3 + math.max(row.help:GetStringHeight() or 0, 10) + 3 + 22
            row:SetHeight(height)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -y)
            y = y + height + 8
        end
    end
    frame:SetHeight(y + 14 + 22 + 8)
end

function Recommended.Fill()
    local missing = Recommended.Missing()
    frame.intro:SetText(frame.reload and L["The interface must be reloaded to finish."]
        or #missing > 0 and L["Gear Autopilot works without these add-ons, but its estimates are less precise. Click a link, press Ctrl+C, then paste it in your web browser."]
        or L["All recommended add-ons are there."])
    for i, row in ipairs(frame.rows) do
        local item = missing[i]
        row:SetShown(item ~= nil)
        if item then
            row.name:SetText(item.addon.name)
            row.state:SetText(item.state == "disabled" and L["disabled"] or "")
            row.help:SetText(L[item.addon.help])
            row.link:SetShown(item.state == "missing")
            row.link.value = item.addon.url
            row.link:SetText(item.addon.url)
            row.link:SetCursorPosition(0)
            row.enable:SetShown(item.state == "disabled")
            row.enable.folders = item.disabled
        end
    end
    frame.close:SetText(frame.reload and L["Reload"] or CLOSE or L["Close"])
    frame.never:SetShown(#missing > 0 and not frame.reload)
    Layout()
    C_Timer.After(0, Layout)
end

function Recommended.Open()
    if not frame then
        Build()
    end
    Recommended.Fill()
    frame:Show()
    frame:Raise()
end

-- Rappels : allumés tant qu'aucun add-on n'a été mis de côté.
function Recommended.Reminding()
    local off = core.DB().remindersOff
    return not (type(off) == "table" and next(off))
end

function Recommended.SetReminding(on)
    local off
    if not on then
        off = {}
        for _, addon in ipairs(LIST) do
            off[addon.key] = true
        end
    end
    core.DB().remindersOff = off
end

---------------------------------------------------------------------------
-- À la connexion (pas après un simple rechargement), hors combat et donjon
---------------------------------------------------------------------------

local function Check()
    local off = core.DB().remindersOff
    for _, item in ipairs(Recommended.Missing()) do
        if not (type(off) == "table" and off[item.addon.key]) then
            Recommended.Open()
            return
        end
    end
end

local events = CreateFrame("Frame")

local function Busy()
    return (InCombatLockdown and InCombatLockdown()) or (IsInInstance and IsInInstance())
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, isInitialLogin)
    if event == "PLAYER_ENTERING_WORLD" and not self.waiting then
        if not isInitialLogin then
            self:UnregisterAllEvents()
            return
        end
        self.waiting = true
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    -- Occupé : la fenêtre attend la fin du combat ou la sortie du donjon.
    C_Timer.After(event == "PLAYER_ENTERING_WORLD" and 8 or 1, function()
        if not self.done and not Busy() then
            self.done = true
            self:UnregisterAllEvents()
            Check()
        end
    end)
end)

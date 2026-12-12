-- Gear Autopilot (dossier ObjectifPrincipal)
-- Prend le #1 de GearQuest Forever pour chaque emplacement, calcule le vrai
-- gain en points (stats x poids de la spé, via GearQuest) par rapport à
-- l'objet porté, et affiche dans une fenêtre au style GearQuest l'objet qui
-- rapporte le plus.
--
-- S'appuie sur des fonctions internes de GearQuest Forever (testé avec 1.4.8) :
--   GearQuest.Data:GetSlotsForClass, GetTopUpgradesForSlot, GetInventorySlots,
--   MakeSuffixTargetLink, EntrySuffixMatchesLink, ShowEntryItemTooltip
--   GearQuest.Compare:ScoreItemLinkStats
--   GearQuest.Log:BuildDetailLines, TrackHunt, Show, SelectHunt

local ADDON_NAME = ...
local MAX_RETRIES = 4

-- Apparence reprise de GearQuest (Log.lua).
local GQ_PATH = "Interface\\AddOns\\GearQuestForever\\"
local PARCHMENT_TEXTURE = GQ_PATH .. "Textures\\GQ-Parchment.png"
local PORTRAIT_TEXTURE = "Interface\\AddOns\\GearAutopilot\\Logo.png"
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

local state = {
    results = nil,
    pending = false,
    index = 1,
    message = nil,
}
local refreshScheduled = false
local UI

---------------------------------------------------------------------------
-- Accès à GearQuest
---------------------------------------------------------------------------

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, a, b = pcall(fn, ...)
    if ok then
        return a, b
    end
    return nil
end

local function GetGQ()
    local gq = _G.GearQuest
    if not gq or not gq.Data or not gq.Compare then
        return nil, "GearQuest Forever n'est pas chargé."
    end
    local needed = {
        { gq.Data, "GetSlotsForClass" },
        { gq.Data, "GetTopUpgradesForSlot" },
        { gq.Data, "GetInventorySlots" },
        { gq.Compare, "ScoreItemLinkStats" },
        { gq, "GetEffectiveClass" },
    }
    for _, pair in ipairs(needed) do
        if type(pair[1][pair[2]]) ~= "function" then
            return nil, "GearQuest a changé (fonction " .. pair[2] .. " introuvable). Il faut mettre à jour Gear Autopilot."
        end
    end
    return gq
end

local function FormatNumber(value)
    local text = string.format("%.1f", value)
    return (text:gsub("%.", ","))
end

local function TargetLink(gq, entry)
    local link = SafeCall(gq.Data.MakeSuffixTargetLink, gq.Data, entry)
    return link or ("item:" .. entry.itemId)
end

local function IsCached(gq, itemId)
    if gq.Equip and gq.Equip.IsItemDataCached then
        return SafeCall(gq.Equip.IsItemDataCached, gq.Equip, itemId) == true
    end
    return GetItemInfo(itemId) ~= nil
end

local function Score(gq, link, slotName)
    if not link then
        return 0
    end
    return SafeCall(gq.Compare.ScoreItemLinkStats, gq.Compare, link, slotName) or 0
end

local function IsTwoHand(itemIdOrLink)
    if not itemIdOrLink or not getItemInfoInstant then
        return false
    end
    local _, _, _, equipLoc = getItemInfoInstant(itemIdOrLink)
    return equipLoc == "INVTYPE_2HWEAPON"
end

local function IsWorn(gq, entry, invSlots)
    for _, invSlot in ipairs(invSlots) do
        local link = GetInventoryItemLink("player", invSlot)
        if link then
            local same
            if gq.Data.EntrySuffixMatchesLink then
                same = SafeCall(gq.Data.EntrySuffixMatchesLink, gq.Data, entry, link)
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

local function SlotLabel(gq, slotName)
    local label = gq and SafeCall(gq.Data.SlotLabel, gq.Data, slotName)
    if type(label) == "string" and label ~= "" then
        return label
    end
    return slotName
end

local function ItemName(gq, entry, link)
    local name = GetItemInfo(link)
    if name then
        return name
    end
    name = gq and (SafeCall(gq.Data.ShownEntryName, gq.Data, entry) or SafeCall(gq.Data.GetEntryDisplayName, gq.Data, entry))
    return name or GetItemInfo(entry.itemId) or ("Objet " .. entry.itemId)
end

---------------------------------------------------------------------------
-- Calcul
---------------------------------------------------------------------------

-- La liste de GearQuest pour un emplacement, dans l'ordre de son onglet
-- "Active" : armes fusionnées (une et deux mains), main gauche tenue, et la
-- liste filtrée (objets déjà obtenus ou cachés exclus) pour le reste.
local function SlotEntries(gq, slotName)
    local log = gq.Log
    local list
    if log then
        if slotName == "MainHand" then
            list = SafeCall(log.FilteredWeaponEntries, log)
        elseif slotName == "SecondaryHand" then
            list = SafeCall(log.HeldOffHandEntries, log)
        else
            list = SafeCall(log.GetActiveSlotListEntries, log, slotName)
        end
    end
    if type(list) ~= "table" then
        list = SafeCall(gq.Data.GetTopUpgradesForSlot, gq.Data, slotName, 5)
    end
    return type(list) == "table" and list or {}
end

local function IsRemoved(gq, entry)
    return gq.Log and SafeCall(gq.Log.IsHuntRemoved, gq.Log, entry) == true
end


-- Le joueur porte-t-il deux armes ? GearQuest dit si la classe/spé le peut,
-- et on vérifie qu'il a bien appris Ambidextrie (sort 674, niveau 10 pour un
-- voleur, 20 pour un chasseur ou un guerrier).
local DUAL_WIELD_SPELL = 674
local function UsesDualWield(gq)
    if SafeCall(gq.Data.CanDualWield, gq.Data) ~= true then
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
-- deux) : on parcourt la liste GearQuest dans l'ordre et on donne à chaque
-- objet la place où il rapporte le plus, jusqu'à remplir les deux places.
-- Chaque place peut donc donner son propre objectif.
local MULTI_PLACE_DEPTH = 6

local function EvaluateMultiPlace(gq, list, places, fits, results)
    local pending = false
    for _, place in ipairs(places) do
        place.link = GetInventoryItemLink("player", place.inv)
        place.score = Score(gq, place.link, place.scoreSlot)
        place.free = true
    end
    local allInv = {}
    for _, place in ipairs(places) do
        allInv[#allInv + 1] = place.inv
    end

    -- 1) Objets à une place, dans l'ordre de GearQuest.
    local single = {}
    local twoHand
    local looked = 0
    for _, entry in ipairs(list) do
        if looked >= MULTI_PLACE_DEPTH then
            break
        end
        if entry.itemId and not IsRemoved(gq, entry) and not IsWorn(gq, entry, allInv) then
            looked = looked + 1
            local targetLink = TargetLink(gq, entry)
            if not IsCached(gq, entry.itemId) and Score(gq, targetLink, places[1].scoreSlot) <= 0 then
                pending = true
            else
                local allowed = fits(entry)
                if allowed.two then
                    -- 2) Première arme à deux mains : on la garde de côté.
                    if not twoHand and places[2] then
                        local gain = Score(gq, targetLink, "MainHand") - places[1].score - places[2].score
                        twoHand = {
                            slotName = "MainHand",
                            entry = entry,
                            targetLink = targetLink,
                            baseLinks = { places[1].link, places[2].link },
                            gain = gain,
                        }
                    end
                else
                    local best, bestGain
                    for _, place in ipairs(places) do
                        if place.free and allowed[place.inv] then
                            local gain = Score(gq, targetLink, place.scoreSlot) - place.score
                            if not bestGain or gain > bestGain then
                                best, bestGain = place, gain
                            end
                        end
                    end
                    if best and bestGain > 0.05 then
                        best.free = false
                        single[#single + 1] = {
                            slotName = best.label,
                            entry = entry,
                            targetLink = targetLink,
                            baseLinks = { best.link },
                            gain = bestGain,
                        }
                    end
                end
            end
        end
    end

    -- 3) Deux mains contre deux armes : on garde ce qui rapporte le plus au total.
    local singleTotal = 0
    for _, result in ipairs(single) do
        singleTotal = singleTotal + result.gain
    end
    if twoHand and twoHand.gain > 0.05 and twoHand.gain > singleTotal then
        results[#results + 1] = twoHand
    else
        for _, result in ipairs(single) do
            results[#results + 1] = result
        end
    end
    return pending
end

local function Evaluate(gq)
    local classFile = SafeCall(gq.GetEffectiveClass, gq)
    if not classFile then
        return {}, false
    end
    local slots = SafeCall(gq.Data.GetSlotsForClass, gq.Data, classFile) or {}
    local results = {}
    local pending = false
    local dualWield = UsesDualWield(gq)

    for _, slotName in ipairs(slots) do
        local invSlots = SafeCall(gq.Data.GetInventorySlots, gq.Data, slotName) or {}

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
            if EvaluateMultiPlace(gq, SlotEntries(gq, slotName), places, fits, results) then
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
            if EvaluateMultiPlace(gq, SlotEntries(gq, slotName), places, fits, results) then
                pending = true
            end
        else
            -- Une seule place : le premier objet de la liste "Active" de
            -- GearQuest, sans ceux que tu as retirés. Si tu le portes déjà,
            -- l'emplacement est fait.
            local top
            for _, entry in ipairs(SlotEntries(gq, slotName)) do
                if entry.itemId and not IsRemoved(gq, entry) then
                    if not IsWorn(gq, entry, invSlots) then
                        top = entry
                    end
                    break
                end
            end

            if top then
                local targetLink = TargetLink(gq, top)
                local targetScore = Score(gq, targetLink, slotName)
                if targetScore <= 0 and not IsCached(gq, top.itemId) then
                    pending = true
                else
                    local baseScore, baseLinks, skip = 0, {}, false
                    local mainHandLink = GetInventoryItemLink("player", 16)

                    if slotName == "MainHand" and IsTwoHand(top.itemId) then
                        -- Arme à deux mains : remplace main droite + main gauche.
                        local offLink = GetInventoryItemLink("player", 17)
                        baseScore = Score(gq, mainHandLink, "MainHand") + Score(gq, offLink, "SecondaryHand")
                        baseLinks = { mainHandLink, offLink }
                    elseif slotName == "SecondaryHand" and IsTwoHand(mainHandLink) then
                        skip = true
                    else
                        local link = invSlots[1] and GetInventoryItemLink("player", invSlots[1])
                        baseScore = Score(gq, link, slotName)
                        baseLinks = { link }
                    end

                    local gain = targetScore - baseScore
                    if not skip and gain > 0.05 then
                        results[#results + 1] = {
                            slotName = slotName,
                            entry = top,
                            targetLink = targetLink,
                            baseLinks = baseLinks,
                            gain = gain,
                        }
                    end
                end
            end
        end
    end

    table.sort(results, function(a, b)
        return a.gain > b.gain
    end)
    return results, pending
end

-- Lignes "+10 Intellect" (couleurs lisibles sur le parchemin).
local function StatDiffLines(targetLink, baseLinks)
    if not getItemStats then
        return {}
    end
    local diff = {}
    local function add(link, sign)
        if not link then
            return
        end
        local ok, stats = pcall(getItemStats, link)
        if ok and type(stats) == "table" then
            for key, value in pairs(stats) do
                if type(value) == "number" and not key:find("SOCKET") then
                    diff[key] = (diff[key] or 0) + sign * value
                end
            end
        end
    end
    add(targetLink, 1)
    for i = 1, #baseLinks do
        add(baseLinks[i], -1)
    end

    local rows = {}
    for key, value in pairs(diff) do
        local isDps = key:find("DAMAGE_PER_SECOND") ~= nil
        if (isDps and math.abs(value) >= 0.1) or math.abs(value) >= 1 then
            rows[#rows + 1] = { key = key, value = value, isDps = isDps }
        end
    end
    table.sort(rows, function(a, b)
        if (a.value >= 0) ~= (b.value >= 0) then
            return a.value >= 0
        end
        return math.abs(a.value) > math.abs(b.value)
    end)

    local lines = {}
    for _, row in ipairs(rows) do
        local label = _G[row.key] or row.key
        local amount = row.isDps and FormatNumber(math.abs(row.value)) or tostring(math.floor(math.abs(row.value) + 0.5))
        if row.value >= 0 then
            lines[#lines + 1] = "|cff0b5d0b+" .. amount .. " " .. label .. "|r"
        else
            lines[#lines + 1] = "|cff8b1010-" .. amount .. " " .. label .. "|r"
        end
    end
    return lines
end

-- Le texte "comment l'obtenir" de GearQuest, tel qu'il l'affiche dans son journal.
local function DescriptionText(gq, entry)
    if gq.Log and gq.Log.BuildDetailLines then
        local lines = SafeCall(gq.Log.BuildDetailLines, gq.Log, entry)
        if type(lines) == "table" and #lines > 0 then
            local parts = {}
            for i = 1, #lines do
                local line = lines[i]
                if type(line) == "string" then
                    if i == 1 and gq.TL then
                        line = SafeCall(gq.TL, line) or line
                    end
                    parts[#parts + 1] = line
                end
            end
            local text = table.concat(parts, "\n"):gsub("^\n+", "")
            if gq.Data.SanitizeText then
                text = SafeCall(gq.Data.SanitizeText, gq.Data, text) or text
            end
            if text ~= "" then
                return text
            end
        end
    end
    -- Repli : source brute.
    local parts = {}
    if type(entry.sourceType) == "string" and gq.GetSourceLabel then
        parts[#parts + 1] = SafeCall(gq.GetSourceLabel, gq, entry.sourceType)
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
    if title then
        title:SetText("Gear Autopilot")
        title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    else
        title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", 0, -8)
        title:SetText("Gear Autopilot")
        title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    end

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
        portrait:SetTexture(PORTRAIT_TEXTURE)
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
    button:SetScript("OnEnter", function(self)
        if not self.result then
            return
        end
        local gq = _G.GearQuest
        local shown = gq and gq.Data and SafeCall(gq.Data.ShowEntryItemTooltip, gq.Data, GameTooltip, self, self.result.entry, "ANCHOR_RIGHT")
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
            local _, link = GetItemInfo(self.result.targetLink)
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

local Render, Refresh

local function BuildUI()
    if UI then
        return UI
    end

    local ok, frame = pcall(CreateFrame, "Frame", "ObjectifPrincipalFrame", UIParent, "PortraitFrameTemplate")
    if not ok or not frame then
        frame = CreateFrame("Frame", "ObjectifPrincipalFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        ApplyMetalEdge(frame, 16)
        CreateFrame("Button", nil, frame, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -6, 1)
    end
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 220, 0)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetFrameStrata("HIGH")
    frame:Hide()
    tinsert(UISpecialFrames, frame:GetName())
    SetupChrome(frame)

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

    local scroll = CreateFrame("ScrollFrame", "ObjectifPrincipalScroll", detailBg, "UIPanelScrollFrameTemplate")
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
        GameTooltip:SetText("Points gagnés")
        GameTooltip:AddLine("Stats de l'objet × poids de ta spé dans GearQuest, moins les points de l'objet que tu portes.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.rankBox:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame.gainHeader = CreateHeader(child, "GAIN")
    frame.gainHeader:SetPoint("TOPLEFT", frame.rankBox, "BOTTOMLEFT", 0, -14)
    frame.gainBody = CreateBody(child)
    frame.gainBody:SetPoint("TOPLEFT", frame.gainHeader, "BOTTOMLEFT", 0, -6)
    frame.gainBody:SetWidth(textWidth)

    frame.descHeader = CreateHeader(child, "DESCRIPTION")
    frame.descHeader:SetPoint("TOPLEFT", frame.gainBody, "BOTTOMLEFT", 0, -14)
    frame.descBody = CreateBody(child)
    frame.descBody:SetPoint("TOPLEFT", frame.descHeader, "BOTTOMLEFT", 0, -6)
    frame.descBody:SetWidth(textWidth)

    frame.rewardHeader = CreateHeader(child, "RÉCOMPENSE")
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
    frame.trackBtn = CreateFrame("Button", "ObjectifPrincipalTrackButton", frame, "UIPanelButtonTemplate")
    frame.trackBtn:SetSize(100, 22)
    frame.trackBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 12)
    frame.trackBtn:SetText("Suivre")
    frame.trackBtn:SetScript("OnClick", function()
        local result = state.results and state.results[state.index]
        local gq = _G.GearQuest
        if result and gq and gq.Log and result.entry.id then
            SafeCall(gq.Log.TrackHunt, gq.Log, result.entry.id)
            Render()
        end
    end)

    -- Retirer : même fonction que le bouton "Remove" de GearQuest. L'objet
    -- est ajouté à la liste des objets retirés de GearQuest, et on passe au
    -- suivant de sa liste. Pour le remettre : bouton "Restore" dans GearQuest.
    frame.removeBtn = CreateFrame("Button", "ObjectifPrincipalRemoveButton", frame, "UIPanelButtonTemplate")
    frame.removeBtn:SetSize(96, 22)
    frame.removeBtn:SetPoint("LEFT", frame.trackBtn, "RIGHT", 4, 0)
    frame.removeBtn:SetText("Retirer")
    frame.removeBtn:SetScript("OnClick", function()
        local result = state.results and state.results[state.index]
        local gq = _G.GearQuest
        if not (result and gq and gq.Log and gq.Log.RemoveHunt) then
            return
        end
        local index = state.index
        SafeCall(gq.Log.RemoveHunt, gq.Log, result.entry)
        Refresh()
        -- Reste à la même position dans la liste des objectifs.
        state.index = math.max(1, math.min(index, #(state.results or {})))
        Render()
    end)
    frame.removeBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Retirer")
        GameTooltip:AddLine("L'objectif sera retiré (comme « Remove » dans GearQuest). Tu peux le remettre avec « Restore » dans GearQuest.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.removeBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame.openBtn = CreateFrame("Button", "ObjectifPrincipalOpenButton", frame, "UIPanelButtonTemplate")
    frame.openBtn:SetSize(170, 22)
    frame.openBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 12)
    frame.openBtn:SetText("Voir dans GearQuest")
    frame.openBtn:SetScript("OnClick", function()
        local result = state.results and state.results[state.index]
        local gq = _G.GearQuest
        if result and gq and gq.Log then
            SafeCall(gq.Log.Show, gq.Log)
            SafeCall(gq.Log.SelectHunt, gq.Log, result.entry.id, true, result.entry)
        end
    end)

    frame:SetScript("OnShow", function()
        state.index = 1
        Refresh()
    end)

    UI = frame
    return frame
end

local function SetDetailShown(frame, shown)
    for _, key in ipairs({ "rankBox", "gainHeader", "gainBody", "descHeader", "descBody", "rewardHeader", "reward", "note" }) do
        frame[key]:SetShown(shown)
    end
    frame.empty:SetShown(not shown)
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
    local gq = _G.GearQuest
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
            frame.title:SetText("GEARQUEST INTROUVABLE")
            frame.empty:SetText(state.message)
        elseif state.pending then
            frame.navText:SetText("Chargement…")
            frame.title:SetText("CHARGEMENT")
            frame.empty:SetText("Les objets recommandés par GearQuest sont en cours de chargement. La fenêtre se met à jour toute seule.")
        else
            frame.navText:SetText("Aucun objectif")
            frame.title:SetText("TOUT EST À JOUR")
            frame.empty:SetText("Tu portes déjà le #1 de GearQuest partout, ou aucun #1 n'est meilleur que ton équipement actuel.")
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
        frame.navText:SetText("Objectif principal (1 / " .. count .. ")")
    else
        frame.navText:SetText("Objectif " .. state.index .. " / " .. count)
    end

    SetDetailShown(frame, true)
    frame.title:SetText(ItemName(gq, entry, result.targetLink):upper())

    frame.rankBox.text:SetText(SlotLabel(gq, result.slotName) .. "  ·  |cffffd100+" .. FormatNumber(result.gain) .. " pts|r")
    frame.rankBox:SetWidth((frame.rankBox.text:GetStringWidth() or 120) + 16)

    -- Gain : ce qu'il remplace, puis les stats gagnées et perdues.
    local replaced = {}
    for i = 1, #result.baseLinks do
        local link = result.baseLinks[i]
        if link then
            replaced[#replaced + 1] = GetItemInfo(link) or "?"
        end
    end
    local gainLines = {}
    if #replaced > 0 then
        gainLines[1] = "Remplace : " .. table.concat(replaced, " + ")
    else
        gainLines[1] = "Emplacement vide"
    end
    local statLines = StatDiffLines(result.targetLink, result.baseLinks)
    if #statLines == 0 then
        statLines[1] = "(stats en cours de chargement)"
    end
    for _, line in ipairs(statLines) do
        gainLines[#gainLines + 1] = line
    end
    frame.gainBody:SetText(table.concat(gainLines, "\n"))

    frame.descBody:SetText(gq and DescriptionText(gq, entry) or "")

    -- Récompense : icône + nom, bordure à la couleur de la qualité.
    local reward = frame.reward
    reward.result = result
    reward.name:SetText(ItemName(gq, entry, result.targetLink))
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

    if type(entry.proc) == "string" and entry.proc ~= "" then
        frame.note:SetText("Effet spécial non compté dans les points :\n" .. entry.proc)
    else
        frame.note:SetText("")
    end

    local tracked = IsTracked(entry)
    frame.trackBtn:SetText(tracked and "Suivi" or "Suivre")
    frame.trackBtn:SetEnabled(not tracked and entry.id ~= nil and gq and gq.Log and gq.Log.TrackHunt ~= nil)
    frame.removeBtn:SetEnabled(gq and gq.Log and gq.Log.RemoveHunt ~= nil and gq.Data.EntryListKey ~= nil)
    frame.openBtn:SetEnabled(gq and gq.Log and gq.Log.SelectHunt ~= nil and entry.id ~= nil)

    state.incomplete = GetItemInfo(result.targetLink) == nil or statLines[1] == "(stats en cours de chargement)"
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
-- Rafraîchissement
---------------------------------------------------------------------------

Refresh = function(attempt)
    attempt = attempt or 1
    local gq, err = GetGQ()
    if not gq then
        state.results, state.pending, state.message = {}, false, err
        Render()
        return
    end
    state.message = nil

    local previous = state.results and state.results[state.index]
    local results, pending = Evaluate(gq)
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

    if pending and attempt < MAX_RETRIES then
        C_Timer.After(1.5, function()
            if UI and UI:IsShown() then
                Refresh(attempt + 1)
            end
        end)
    end
end

local function ScheduleRefresh(delay)
    if refreshScheduled or not (UI and UI:IsShown()) then
        return
    end
    refreshScheduled = true
    C_Timer.After(delay or 1, function()
        refreshScheduled = false
        if UI and UI:IsShown() then
            Refresh()
        end
    end)
end

local function Toggle()
    local frame = BuildUI()
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end


---------------------------------------------------------------------------
-- Icône autour de la minimap
---------------------------------------------------------------------------

local LOGO_TEXTURE = "Interface\\AddOns\\GearAutopilot\\Logo.png"
local DEFAULT_MINIMAP_ANGLE = 215
local minimapButton

local function MinimapDB()
    GearAutopilotDB = GearAutopilotDB or {}
    GearAutopilotDB.minimap = GearAutopilotDB.minimap or {}
    local db = GearAutopilotDB.minimap
    if db.angle == nil then
        db.angle = DEFAULT_MINIMAP_ANGLE
    end
    return db
end

local function PlaceMinimapButton()
    if not minimapButton then
        return
    end
    local angle = math.rad(MinimapDB().angle)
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
    button:SetScript("OnClick", function()
        Toggle()
    end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            MinimapDB().angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
            PlaceMinimapButton()
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:UnlockHighlight()
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Gear Autopilot")
        local best = state.results and state.results[1]
        if best then
            GameTooltip:AddLine("Objectif : " .. ItemName(_G.GearQuest, best.entry, best.targetLink)
                .. " (+" .. FormatNumber(best.gain) .. " pts)", 1, 0.82, 0)
        end
        GameTooltip:AddLine("Clic : ouvrir / fermer la fenêtre", 1, 1, 1)
        GameTooltip:AddLine("Glisser : déplacer l'icône", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    minimapButton = button
    PlaceMinimapButton()
    button:SetShown(not MinimapDB().hide)
end

local function ToggleMinimapButton()
    local db = MinimapDB()
    db.hide = not db.hide
    if minimapButton then
        minimapButton:SetShown(not db.hide)
    end
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Gear Autopilot|r : icône de la minimap "
        .. (db.hide and "masquée (/autopilot minimap pour la remettre)." or "affichée."))
end

SLASH_OBJECTIFPRINCIPAL1 = "/objectif"
SLASH_OBJECTIFPRINCIPAL2 = "/obj"
SLASH_OBJECTIFPRINCIPAL3 = "/autopilot"
SlashCmdList.OBJECTIFPRINCIPAL = function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "minimap" then
        ToggleMinimapButton()
    else
        Toggle()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        CreateMinimapButton()
    elseif event == "PLAYER_LEVEL_UP" then
        -- GearQuest recalcule ses listes au changement de niveau.
        ScheduleRefresh(4)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        ScheduleRefresh(1)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if state.pending or state.incomplete then
            ScheduleRefresh(1.5)
        end
    end
end)

-- Les dégâts par seconde (DPS) de l'effet spécial d'un objet, lus dans son
-- texte anglais ("Chance on hit: Deal 294 damage"). ns.ProcPoints
-- (GearAutopilot.lua) les multiplie par la valeur d'1 DPS pour la spé : un même
-- effet vaut donc la même chose à tous les niveaux.
--
-- GearQuest 1.6.1 a sa propre liste, mais ses notes d'avant le niveau 60 sont
-- des DPS, pas des points (Brain Hacker : 4 avant le niveau 60, 150 après).
--
-- Rien du jeu ici : seulement du texte et des nombres.
local _, ns = ...

-- Déclenchements par minute quand le texte ne dit rien : la règle de GearQuest.
local PER_MINUTE = 2
-- Vitesse supposée de l'arme quand l'effet est sur un autre objet (bijou...).
local SWING = 2.6

-- Les seuls mots possibles entre un nombre et "damage". Sans cette liste,
-- "Deals 2 times as much damage" compterait pour 2.
local DAMAGE_WORD = {
    physical = true, fire = true, frost = true, nature = true, arcane = true, shadow = true,
    holy = true, shadowflame = true, additional = true, ["or"] = true,
}
-- La vie prise à la cible est aussi des dégâts.
local LIFE_VERB = {
    steal = true, steals = true, stealing = true, transfers = true, loses = true,
}

-- "13 damage every 1 sec for 10 sec" : 10 fois 13.
local function Ticks(after)
    local every = tonumber(after:match("^[%a ]- every ([%d%.]+) sec"))
    local lasts = tonumber(after:match(" for ([%d%.]+) sec"))
    if every and lasts and every > 0 then
        return math.max(1, math.floor(lasts / every + 0.001))
    end
    return 1
end

-- Les dégâts d'un déclenchement. swing : ceux d'un coup de l'arme, nil si
-- l'objet n'est pas une arme. La deuxième valeur est vraie si le texte parle de
-- soins en "damage" ("Heals wielder of 78 damage").
local function DamageOf(line, swing)
    local total, heals = 0, false
    for start, amount, words, stop in line:gmatch("()(%d[%d%.]*) ([%a ]-)damage()") do
        local before, after = line:sub(1, start - 1), line:sub(stop)
        local heal = before:find("heal%a* [%a ]*$") ~= nil
        heals = heals or heal
        local counts = not heal and not before:find("absorb%a* [%a ]*$") and not before:find("from the next $")
        for word in words:gmatch("%a+") do
            counts = counts and DAMAGE_WORD[word]
        end
        if counts then
            local damage = (tonumber(amount) or 0) * Ticks(after)
            -- "dealing 189 Arcane damage or Wane, granting..." : une fois sur deux.
            if after:find("^ or ") then
                damage = damage / 2
            end
            total = total + damage
        end
    end
    for verb, amount, what, stop in line:gmatch("(%a+) (%d[%d%.]*) (%a+)()") do
        if LIFE_VERB[verb] and (what == "life" or what == "health") then
            total = total + (tonumber(amount) or 0) * Ticks(line:sub(stop))
        end
    end
    if swing then
        local plus, stop = line:match("weapon damage plus (%d+)()")
        if plus then
            total = total + (swing + tonumber(plus)) * Ticks(line:sub(stop))
        end
        local extra = line:match("(%d+) extra attack") or line:find("an extra attack", 1, true) and 1
        if extra then
            total = total + swing * tonumber(extra)
        end
    end
    return total, heals
end

-- Le temps de recharge écrit entre parenthèses, en secondes.
local function Cooldown(line)
    local amount, unit = line:match("([%d%.]+) ?(%a+) cooldown%)")
    amount = tonumber(amount)
    if not amount then
        return nil
    end
    if unit == "ms" then
        return amount / 1000
    elseif unit == "m" or unit == "min" then
        return amount * 60
    elseif unit == "s" or unit == "sec" then
        return amount
    elseif unit == "hour" or unit == "hours" then
        return amount * 3600
    end
end

-- Déclenchements par minute. nil : on ne sait pas les compter (coups reçus,
-- sorts, un seul type d'ennemi...), l'effet garde la note de GearQuest.
-- La deuxième valeur est vraie si l'effet vient des sorts.
local function PerMinute(line, speed)
    if line:find("^chance on hit:") then
        return PER_MINUTE
    end
    local cooldown = Cooldown(line)
    if line:find("^use:") then
        return cooldown and cooldown > 0 and not line:find("absorb", 1, true) and 60 / cooldown or nil
    end
    if line:find("spell", 1, true) then
        return nil, true
    end
    if line:find("struck", 1, true) or line:find("when damaged", 1, true) or line:find("frozen", 1, true)
        or line:find("attacks against %a+ have") then
        return nil
    end
    local swings = 60 / speed
    if line:find("attacks with this weapon deal", 1, true) then
        return swings
    end
    local rate
    local percent = tonumber(line:match("(%d+)%% chance"))
    if not percent then
        -- Le jeu donne la chance la plus haute : "2 times as likely" contre
        -- les orcs, donc la moitié contre les autres.
        percent = tonumber(line:match("proc chance: (%d+)%%"))
        local times = tonumber(line:match("(%d+) times as likely"))
        if percent and times and times > 0 then
            percent = percent / times
        end
    end
    if percent then
        rate = percent / 100 * swings
    elseif line:find("chance", 1, true) then
        rate = PER_MINUTE
    end
    if rate and cooldown and cooldown > 0 then
        rate = math.min(rate, 60 / cooldown)
    end
    return rate
end

-- text : l'effet en anglais. dps, speed : ceux de l'objet si c'est une arme.
-- Renvoie le DPS de l'effet, ou nil s'il ne fait pas de dégâts que l'on sait
-- compter ; puis vrai si la note de GearQuest compte à tort cet effet comme des
-- coups de l'arme : dégâts déclenchés par les sorts, ou soins.
function ns.EffectDps(text, dps, speed)
    if type(text) ~= "string" then
        return nil, false
    end
    local low = text:lower():gsub("%s+", " "):gsub("(%d),(%d)", "%1%2")
    -- Un bonus réservé à certaines zones ("In Snowy areas, also deals...") ne
    -- compte pas. Avant les moyennes, qui ajoutent des points dans le texte.
    low = low:gsub("in %a+ areas, [^%.]*", "")
    -- "200 to 300" devient sa moyenne.
    low = low:gsub("(%d+) to (%d+)", function(a, b)
        return tostring((tonumber(a) + tonumber(b)) / 2)
    end)
    -- Une ligne par effet.
    low = low:gsub("equip: ", "\nequip: "):gsub("use: ", "\nuse: "):gsub("chance on hit: ", "\nchance on hit: ")
    if not (type(speed) == "number" and speed > 0) then
        speed = SWING
    end
    local swing = type(dps) == "number" and dps > 0 and dps * speed or nil
    local total, notHits
    for line in low:gmatch("[^\n]+") do
        local damage, heals = DamageOf(line, swing)
        notHits = notHits or heals
        if damage > 0 then
            local rate, spell = PerMinute(line, speed)
            if rate then
                total = (total or 0) + damage * rate / 60
            elseif spell then
                notHits = true
            end
        end
    end
    return total, notHits or false
end

-- Les stats ordinaires que GearQuest range avec les effets spéciaux. Son
-- catalogue de stats les a aussi : elles sont déjà comptées, à leur ligne.
local STAT_LINES = {
    "^Equip: Increases damage and healing done by magical spells and effects by up to [%d%.]+%s*$",
    "^Equip: Improves your chance to get a critical strike by [%d%.]+%%%.?%s*$",
    "^Equip: Improves your chance to get a Critical Strike with Melee and Ranged attacks by [%d%.]+%%%.?%s*$",
    "^Equip: Improves your chance to get a Critical Strike with Spells by [%d%.]+%%%.?%s*$",
    "^Equip: Improves your chance to hit by [%d%.]+%%%.?%s*$",
    "^Equip: Improves your chance to hit with ranged weapons by [%d%.]+%%%.?%s*$",
    "^Equip: Increases your chance to Dodge an attack by [%d%.]+%%%.?%s*$",
    "^Equip: Increases your chance to Parry an attack by [%d%.]+%%%.?%s*$",
    "^Equip: Increases your chance to Block attacks with a shield by [%d%.]+%%%.?%s*$",
    "^Equip: Reduces chance to be Dodged or Parried by [%d%.]+%%%.?%s*$",
}

-- Le texte d'un passif sans ses stats ordinaires, ou nil s'il ne reste rien.
function ns.SpecialText(text)
    local marked = text:gsub("Equip: ", "\1%0"):gsub("Use: ", "\1%0"):gsub("Chance on hit: ", "\1%0")
    local kept = {}
    for part in marked:gmatch("[^\1]+") do
        local stat = false
        for _, pattern in ipairs(STAT_LINES) do
            stat = stat or part:find(pattern) ~= nil
        end
        part = part:match("^%s*(.-)%s*$")
        if not stat and part ~= "" then
            kept[#kept + 1] = part
        end
    end
    return #kept > 0 and table.concat(kept, " ") or nil
end

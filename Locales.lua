-- Gear Autopilot : textes.
-- L["English text"] renvoie la traduction de la langue choisie, ou le texte
-- anglais s'il n'y en a pas. La langue suit celle de GearQuest Forever (son
-- réglage de langue, sinon celle du jeu).

local _, ns = ...

local translations = {}

translations.frFR = {
    -- Messages d'état
    ["GearQuest Forever is not loaded."] = "GearQuest Forever n'est pas chargé.",
    ["GearQuest has changed (function %s not found). Gear Autopilot needs an update."] = "GearQuest a changé (fonction %s introuvable). Il faut mettre à jour Gear Autopilot.",
    ["Item %d"] = "Objet %d",

    -- Fenêtre
    ["Points gained"] = "Points gagnés",
    ["Item stats × your spec's weights in GearQuest, minus the points of the item you wear."] = "Stats de l'objet × poids de ta spé dans GearQuest, moins les points de l'objet que tu portes.",
    ["GAIN"] = "GAIN",
    ["DESCRIPTION"] = "DESCRIPTION",
    ["REWARD"] = "RÉCOMPENSE",
    ["Track"] = "Suivre",
    ["Tracked"] = "Suivi",
    ["Remove"] = "Retirer",
    ["The objective is removed, like “Remove” in GearQuest. You can bring it back with “Restore” in GearQuest."] = "L'objectif est retiré, comme avec « Remove » dans GearQuest. Tu peux le remettre avec « Restore » dans GearQuest.",
    ["Open in GearQuest"] = "Voir dans GearQuest",
    ["GEARQUEST NOT FOUND"] = "GEARQUEST INTROUVABLE",
    ["Loading…"] = "Chargement…",
    ["LOADING"] = "CHARGEMENT",
    ["GearQuest's recommended items are loading. The window updates by itself."] = "Les objets recommandés par GearQuest sont en cours de chargement. La fenêtre se met à jour toute seule.",
    ["No objective"] = "Aucun objectif",
    ["ALL UP TO DATE"] = "TOUT EST À JOUR",
    ["You already wear GearQuest's #1 everywhere, or no #1 beats your current gear."] = "Tu portes déjà le #1 de GearQuest partout, ou aucun #1 n'est meilleur que ton équipement actuel.",
    ["Main objective (1 / %d)"] = "Objectif principal (1 / %d)",
    ["Objective %d / %d"] = "Objectif %d / %d",
    ["Replaces: %s"] = "Remplace : %s",
    ["Empty slot"] = "Emplacement vide",
    ["(stats loading)"] = "(stats en cours de chargement)",
    ["Special effect not counted in the points:"] = "Effet spécial non compté dans les points :",

    -- Icône de la minimap
    ["Objective: %s (+%s pts)"] = "Objectif : %s (+%s pts)",
    ["No upgrade right now."] = "Aucune amélioration pour l'instant.",
    ["New objective!"] = "Nouvel objectif !",
    ["Click: open / close the window"] = "Clic : ouvrir / fermer la fenêtre",
    ["Right-click: main objective in GearQuest"] = "Clic droit : objectif principal dans GearQuest",
    ["Drag: move the icon"] = "Glisser : déplacer l'icône",
    ["Up to date"] = "À jour",

    -- Chat
    ["Minimap icon hidden (/autopilot minimap to bring it back)."] = "Icône de la minimap masquée (/autopilot minimap pour la remettre).",
    ["Minimap icon shown."] = "Icône de la minimap affichée.",
    ["New main objective: %s (+%s pts, %s)."] = "Nouvel objectif principal : %s (+%s pts, %s).",
    ["Upgrade alerts on."] = "Alertes d'amélioration activées.",
    ["Upgrade alerts off."] = "Alertes d'amélioration désactivées.",
    ["Gain in item tooltips on."] = "Gain dans les info-bulles activé.",
    ["Gain in item tooltips off."] = "Gain dans les info-bulles désactivé.",
    ["Window position reset."] = "Position de la fenêtre remise à zéro.",
    ["GearQuest %s may not work with this version of Gear Autopilot (tested with %s). Missing: %s. Type /autopilot status for details."] = "GearQuest %s ne marche peut-être pas avec cette version de Gear Autopilot (testé avec %s). Manque : %s. Tape /autopilot status pour les détails.",
    ["A GearQuest call failed (%s). Type /autopilot status and send the result to the author."] = "Un appel à GearQuest a échoué (%s). Tape /autopilot status et envoie le résultat à l'auteur.",

    -- /autopilot status
    ["Gear Autopilot version: %s"] = "Version de Gear Autopilot : %s",
    ["GearQuest version: %s (tested with %s)"] = "Version de GearQuest : %s (testé avec %s)",
    ["All GearQuest functions found."] = "Toutes les fonctions de GearQuest sont présentes.",
    ["Missing GearQuest functions: %s"] = "Fonctions GearQuest manquantes : %s",
    ["No error."] = "Aucune erreur.",
    ["Errors:"] = "Erreurs :",
    ["Upgrade alerts: %s · Tooltip gain: %s"] = "Alertes : %s · Gain dans les info-bulles : %s",
    ["on"] = "oui",
    ["off"] = "non",

    -- /autopilot help
    ["Commands:"] = "Commandes :",
    ["/autopilot: open or close the window"] = "/autopilot : ouvrir ou fermer la fenêtre",
    ["/autopilot minimap: hide or show the minimap icon"] = "/autopilot minimap : masquer ou afficher l'icône de la minimap",
    ["/autopilot alerts: chat alert when the main objective changes"] = "/autopilot alerts : message dans le chat quand l'objectif principal change",
    ["/autopilot tooltip: points gained in item tooltips"] = "/autopilot tooltip : points gagnés dans les info-bulles des objets",
    ["/autopilot reset: put the window back in the middle"] = "/autopilot reset : remettre la fenêtre au milieu",
    ["/autopilot status: versions and errors, to report a bug"] = "/autopilot status : versions et erreurs, pour signaler un bug",
}

-- Même choix de langue que GearQuest (Locales/Locale.lua de GearQuest).
local function WantedLocale()
    local gq = _G.GearQuest
    local db = _G.GearQuestForeverDB
    local settings = type(db) == "table" and type(db.settings) == "table" and db.settings or nil
    local chosen = settings and settings.locale
    if chosen == "enUS" or chosen == "enGB" then
        return "enUS"
    end
    if type(chosen) == "string" and chosen ~= "" then
        return chosen
    end
    if settings and settings.englishInterface then
        return "enUS"
    end
    if gq and type(gq.ActiveLocale) == "string" then
        return gq.ActiveLocale
    end
    return (GetLocale and GetLocale()) or "enUS"
end

local resolved
local function ActiveTable()
    if resolved then
        return translations[resolved]
    end
    local locale = WantedLocale()
    -- Les réglages de GearQuest sont lus à la connexion : on fige la langue
    -- à partir de là.
    if IsLoggedIn and IsLoggedIn() then
        resolved = locale
    end
    return translations[locale]
end

ns.L = setmetatable({}, {
    __index = function(_, key)
        local tr = ActiveTable()
        return (tr and tr[key]) or key
    end,
})

function ns.IsFrench()
    return ActiveTable() == translations.frFR
end

# Gear Autopilot : règles du projet

## Règle absolue : tout réglage se fait dans l'interface, jamais seulement par commande

Une commande de chat (`/autopilot ...`) **ne compte jamais** comme une façon d'utiliser l'add-on. Les joueurs ne devinent pas les commandes, et les retenir demande du par cœur.

- **Toute option** (case à cocher, choix, bouton) doit être **visible en jeu** : dans le panneau d'options (Échap > Options > AddOns > Gear Autopilot, bouton **Options** de la fenêtre) ou dans la fenêtre elle-même.
- Une nouvelle option n'est **pas terminée** tant qu'elle n'est pas dans ce panneau. Ne jamais écrire ni dire « j'ai ajouté une option » si elle n'existe que sous forme de commande.
- Les commandes peuvent rester en plus, comme raccourci, mais jamais seules.
- Les messages affichés aux joueurs (chat, info-bulles, erreurs) renvoient vers le panneau d'options ou un bouton, **pas** vers une commande à taper.
- Le README et le CHANGELOG présentent d'abord la case ou le bouton ; la commande, si elle existe, vient après.

Le panneau est construit dans `GearAutopilot.lua`, bloc « Panneau d'options » (`BuildOptionsPanel`, `ns.OpenOptions`).

## Autres contraintes

- Lua refuse de charger un fichier qui a plus de 200 variables locales **actives en même temps** dans sa fonction principale (la 0.5.0 et la 0.5.7 ne se chargeaient plus pour ça). Le compte à un endroit donné = les locales du premier niveau déjà déclarées **plus** celles des blocs `do ... end` ouverts à cet endroit. Un bloc `do ... end` ne suffit donc pas si le premier niveau est déjà presque plein : ses locales s'ajoutent tant qu'il est ouvert.
  - Avant chaque version : `node tools/count-locals.js GearAutopilot.lua Locales.lua Theme.lua Effects.lua Hours.lua QuestRules.lua Enchants.lua HoursUI.lua Window.lua Recommended.lua`. Il donne le pic et la marge, et renvoie une erreur au-delà de 200. La publication GitHub (`release.yml`) le lance aussi et s'arrête en cas de dépassement.
  - Pour une nouvelle section : la mettre dans un bloc `do ... end`, et ne passer par `ns` que ce qui sert ailleurs. Pour libérer de la place, faire de même avec une section existante.
  - Le jeu écrit l'erreur dans `Logs/FrameXML.log` (dossier `_forever_`), réécrit à chaque lancement : c'est là qu'il faut regarder quand l'add-on ne se charge pas.
- Fichiers, dans l'ordre du `.toc` : `Locales.lua`, `Theme.lua` (couleurs, boutons, icônes, communs à toutes les fenêtres), `Effects.lua` (dégâts des effets spéciaux, lus dans leur texte ; sans aucune fonction du jeu), `GearAutopilot.lua` (score, suites de quêtes, options), `Hours.lua` (temps par source, chemin), `QuestRules.lua` (quêtes à règle propre : suite du palier 0.5, tickets de Sombrelune), `Enchants.lua` (enchantements, renforts et arcanes, avec leurs composants), `HoursUI.lua` (textes des étapes, cases de saisie, réglages), `Window.lua` (la fenêtre principale), `Recommended.lua` (add-ons manquants). Ils passent par `ns.core` et `ns.view`, à la fin de `GearAutopilot.lua`.
- Un nouveau type d'étape a sa ligne dans `KIND` (`Window.lua`) : une couleur, une icône et un nom. Le joueur doit le reconnaître sans lire.
- Les images sont dans `Art/`, en blanc sur fond transparent : `Theme.Icon` leur donne leur couleur. Jamais de couleur écrite dans un texte pour un fond clair : le fond est sombre.
- Un objet sans règle de temps est « sans estimation » : on ajoute une règle pour sa source, jamais pour l'objet, et jamais un chiffre inventé.
- Tout texte affiché passe par `L["English text"]`, avec sa traduction française dans `Locales.lua`.
- Le CHANGELOG est écrit en anglais, pour les joueurs ; les messages de commit sont en français.

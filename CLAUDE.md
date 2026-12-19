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

- Lua limite le fichier principal à 200 variables locales au premier niveau : mettre les nouvelles fonctions dans `ns` ou dans un bloc `do ... end` (la 0.5.0 ne se chargeait plus pour ça).
- Tout texte affiché passe par `L["English text"]`, avec sa traduction française dans `Locales.lua`.
- Le CHANGELOG est écrit en anglais, pour les joueurs ; les messages de commit sont en français.

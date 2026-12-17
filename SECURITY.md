# Politique de sécurité

## Versions suivies

Seule la dernière version publiée de Notchy reçoit des correctifs de sécurité.

## Signaler une faille

Ne publie pas la faille dans une issue. Utilise le signalement privé de GitHub : [Report a vulnerability](https://github.com/JM-command/notchy/security/advisories/new).

Indique la version, les étapes pour reproduire et l'impact possible. Tu reçois une première réponse sous 7 jours, puis un suivi jusqu'au correctif. Ton nom figure dans les notes de version si tu le souhaites.

## Périmètre

Notchy tourne sans sandbox, lit `~/.claude` et `~/.codex`, installe des hooks après confirmation et écoute sur un socket Unix local (`~/Library/Application Support/Notchy/run/notchy.sock`). Sont dans le périmètre, par exemple :

- un moyen pour un autre processus ou utilisateur d'approuver une permission à ta place via le socket ou le bridge ;
- une écriture de hooks ou de fichiers hors de ce qui a été confirmé ;
- une fuite de données locales (sessions, captures, contenu du Dépôt) vers l'extérieur.

Les failles d'une dépendance tierce sont à signaler à son mainteneur. Préviens-nous aussi si Notchy est touché.

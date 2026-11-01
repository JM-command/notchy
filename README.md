# Notchy

App Mac perso "7 en 1" qui vit dans la notch : sessions Claude Code et Codex, quotas d'usage, Dépôt de fichiers, capture et enregistrement d'écran, outils d'écran, chat animé et moniteur système.

Site : https://notchy.irixiagroup.ch

![Onglet Sessions de Notchy](https://notchy.irixiagroup.ch/product/sessions.png)

## Fonctionnalités

Chaque module s'active ou se désactive dans les réglages.

- **Sessions** : liste tes sessions Claude Code et Codex actives, approuve ou refuse une permission depuis la notch, réponds aux questions interactives de Claude sans retourner au terminal. La notch clignote quand une session a besoin de toi. Un clic sur une session ouvre son app hôte (onglet exact pour Terminal et iTerm2, simple activation pour les autres).
- **Quotas et usage** : un anneau dans la notch fermée (quota restant de l'agent le plus bas), et un onglet Usage avec Claude (session de 5 heures et hebdomadaire), Codex, une courbe et une prévision au reset. Les chiffres viennent du CLI d'Agent Burn embarqué.
- **Dépôt** : glisse un fichier, une image ou un texte sur la notch, Notchy en garde une copie que tu reprends ailleurs en la glissant dehors. L'original n'est jamais touché. Nettoyage automatique (3, 7 ou 30 jours, ou jamais), plafond de 2 Go.
- **Capture** : zone vers le presse-papiers, lecture du texte (OCR), capture défilante, masquage des données sensibles.
- **Enregistreur** : écran en MP4 avec pause, minuteur dans la barre fermée, bulle caméra, micro ou son de l'ordinateur, conversion en GIF.
- **Outils d'écran** : spotlight du curseur, zoom, dessin, surlignage. Le mode enregistrement cache la notch et le chat mais garde ces overlays.
- **Chat et moniteur système** : le chat de la notch fermée court plus vite quand le CPU monte. L'onglet Chat montre le CPU (global et par cœur), la mémoire et les processus les plus gourmands.

### Ce qui n'existe pas

Notchy n'a pas de lecteur de musique ni de calendrier, contrairement à Boring Notch dont il dérive. Cette partie n'a pas été reprise. La musique pourra revenir dans une prochaine mise à jour. Pas de webcam miroir, pas de batterie, pas de mise à jour automatique.

## Installation

Prérequis : macOS 14 ou plus récent, Apple Silicon (le DMG est construit en arm64).

1. Télécharge le DMG depuis https://notchy.irixiagroup.ch (ou les [releases GitHub](https://github.com/JM-command/notchy/releases)).
2. Glisse Notchy dans Applications. Garde une seule copie à la fois.
3. L'app est signée localement et non notarisée : au premier lancement, clic droit sur Notchy puis **Ouvrir**, et confirme.
4. Si tu utilises Ping Island, quitte-le ou retire ses hooks, sinon chaque permission se déclenche deux fois.

### Permissions

- **Enregistrement de l'écran** : capture, enregistreur, zoom.
- **Accessibilité** : pour que Tab masque la barre d'outils en dehors du dessin.
- **Caméra et micro** : bulle caméra et son de l'enregistreur, seulement si tu les actives.

Les hooks de Claude Code (`~/.claude/settings.json`) et de Codex (`~/.codex/hooks.json`) ne sont installés qu'après ta confirmation dans l'app, avec un aperçu et une sauvegarde. Ils se désinstallent depuis les réglages.

### Raccourcis

Tous les raccourcis globaux par défaut sont en Option + lettre, réglables dans les réglages.

| Raccourci | Action |
|---|---|
| Option + S | Spotlight du curseur |
| Option + Z | Zoom |
| Option + D | Dessin |
| Option + H | Surligner le curseur |
| Option + X | Tout couper |
| Option + R | Mode enregistrement |
| Option + C | Capture de zone |
| Option + O | Capture et OCR |
| Option + L | Capture défilante |
| Option + V | Enregistreur vidéo |
| Option + G | Enregistrer en GIF |
| Commande + Maj + I | Ouvrir ou fermer la notch |

## Vie privée

Tout reste en local. Pas de compte, pas de télémétrie, pas de serveur. Notchy lit `~/.claude` et `~/.codex`, écrit ses données dans `~/Library/Application Support/Notchy` et `~/Movies/Notchy`, et n'envoie rien à un tiers. Seuls sortent les appels que Claude et Codex font déjà pour lire tes quotas. L'app tourne sans sandbox, car elle doit lire `~/.claude` et lancer le CLI embarqué.

## Build depuis les sources

Prérequis : Xcode récent (macOS 14 minimum pour l'app).

```bash
git clone https://github.com/JM-command/notchy.git
cd notchy/app
open boringNotch.xcodeproj   # schéma boringNotch, produit Notchy.app
```

Produire le DMG (build Release arm64, dans `dist/Notchy.dmg`). La signature utilise un certificat local auto-signé nommé « Notchy Local Signing » s'il existe dans ton trousseau (identité stable, les permissions macOS survivent aux mises à jour), sinon une signature ad hoc. Ce certificat n'est pas fourni : crée le tien, il ne remplace pas une notarisation Apple :

```bash
Scripts/make-dmg.sh
```

Pour les captures du site, un build Debug lancé avec `NOTCHY_DEMO=1` affiche des données fictives.

## Statut

Version 0.11.9. Testé par son auteur, pas à grande échelle : attends-toi à des défauts. Prochaine mise à jour : le retour de la musique.

## Crédits et licences

Notchy est sous licence **GPL-3.0** (voir `LICENSE`). Les licences tierces sont dans `THIRD_PARTY_LICENSES`.

- [Boring Notch](https://github.com/TheBoredTeam/boring.notch) (GPL-3.0) : base du fork.
- [Ping Island](https://github.com/erha19/ping-island) (Apache 2.0) : inspiration des sessions et des hooks.
- [Agent Burn](https://github.com/Melvynx/agent-burn) (MIT, Melvyn, basé sur ccusage de ryoppippi) : CLI embarquée pour les quotas.
- [macshot](https://github.com/sw33tLie/macshot) (GPL-3.0) : base du module Capture.
- RunCat, Presentify, CleanShot X, Tella : inspirations d'idées uniquement, aucun code repris.
- Analyses de référence réalisées avec REA.

## Auteur

Jaime André, https://github.com/JM-command

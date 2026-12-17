# Notchy

[![Tests](https://github.com/JM-command/notchy/actions/workflows/tests.yml/badge.svg)](https://github.com/JM-command/notchy/actions/workflows/tests.yml)
[![Licence GPL-3.0](https://img.shields.io/badge/licence-GPL--3.0-blue)](LICENSE)
[![Release](https://img.shields.io/github/v/release/JM-command/notchy)](https://github.com/JM-command/notchy/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)

App Mac open source "7 en 1" qui vit dans la notch : sessions Claude Code et Codex, quotas d'usage, Dépôt de fichiers, capture et enregistrement d'écran, outils d'écran, chat animé et moniteur système.

Site : https://notchy.irixiagroup.ch

![Onglet Sessions de Notchy](https://notchy.irixiagroup.ch/product/sessions.png)

## Fonctionnalités

Chaque module s'active ou se désactive dans les réglages.

- **Sessions** : liste tes sessions Claude Code et Codex actives, approuve ou refuse une permission depuis la notch, réponds aux questions interactives de Claude sans retourner au terminal. La notch clignote quand une session a besoin de toi. Un clic sur une session, ou sur « Répondre au terminal », ramène au bon endroit : le panneau exact dans cmux, l'onglet exact dans Terminal et iTerm2, l'app hôte pour les autres.
- **Quotas et usage** : un anneau dans la notch fermée (quota restant de l'agent le plus bas), et un onglet Usage avec Claude (session de 5 heures et hebdomadaire), Codex, une courbe et une prévision au reset. Les chiffres viennent du CLI d'Agent Burn embarqué.
- **Dépôt** : glisse un fichier, une image ou un texte sur la notch, Notchy en garde une copie que tu reprends ailleurs en la glissant dehors. L'original n'est jamais touché. Nettoyage automatique (3, 7 ou 30 jours, ou jamais), plafond de 2 Go.
- **Capture** : écran entier ou zone, copiée directement dans le presse-papiers avec une vignette dans la notch, lecture du texte (OCR), capture défilante, masquage des données sensibles.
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

Les raccourcis reprennent ceux de CleanShot X et de Presentify, pour ne pas avoir à en apprendre de nouveaux. Tous sont réglables dans les réglages.

| Raccourci | Action |
|---|---|
| Cmd + Maj + 3 | Capture de l'écran entier |
| Cmd + Maj + 4 | Capture de zone |
| Cmd + Maj + 5 | Enregistreur vidéo |
| Option + O | Capture et lecture du texte (OCR) |
| Option + L | Capture défilante |
| Option + G | Enregistrer en GIF |
| Option + R | Mode enregistrement |
| Ctrl + L | Spotlight du curseur |
| Ctrl + Z | Zoom |
| Ctrl + A | Dessin |
| Ctrl + S | Surligner le curseur |
| Ctrl + X | Tout couper |
| Cmd + Maj + I | Ouvrir ou fermer la notch |
| Échap | Annuler une capture en cours |

Si CleanShot X tourne aussi, coupe ses raccourcis ou ceux de Notchy pour éviter les doublons.

## Vie privée

Tout reste en local. Pas de compte, pas de télémétrie, pas de serveur. Notchy lit `~/.claude` et `~/.codex`, écrit ses données dans `~/Library/Application Support/Notchy` et `~/Movies/Notchy`, et n'envoie rien à un tiers. Seuls sortent les appels que Claude et Codex font déjà pour lire tes quotas. L'app tourne sans sandbox, car elle doit lire `~/.claude` et lancer le CLI embarqué.

## Build depuis les sources

Prérequis : Xcode récent (macOS 14 minimum pour l'app).

```bash
git clone https://github.com/JM-command/notchy.git
cd notchy
open boringNotch.xcodeproj   # schéma boringNotch, produit Notchy.app
```

Produire le DMG (build Release arm64, dans `dist/Notchy.dmg`). La signature utilise un certificat local auto-signé nommé « Notchy Local Signing » s'il existe dans ton trousseau (identité stable, les permissions macOS survivent aux mises à jour), sinon une signature ad hoc. Ce certificat n'est pas fourni : crée le tien, il ne remplace pas une notarisation Apple :

```bash
Scripts/make-dmg.sh
```

Pour les captures du site, un build Debug lancé avec `NOTCHY_DEMO=1` affiche des données fictives.

## Statut

Version 0.12.0. Testé par son auteur, pas à grande échelle : attends-toi à des défauts. Les changements sont dans le [CHANGELOG](CHANGELOG.md).

## Contribuer

Bugs, idées et pull requests sont bienvenus.

- [Ouvrir une issue](https://github.com/JM-command/notchy/issues/new/choose) (modèles Bug et Idée)
- [Guide de contribution](CONTRIBUTING.md) : build, signature, tests, règles du dépôt
- [Code de conduite](CODE_OF_CONDUCT.md)
- [Signaler une faille de sécurité](SECURITY.md), en privé

## Crédits et licences

Notchy est sous licence **GPL-3.0** (voir [`LICENSE`](LICENSE)). Les textes des licences tierces sont dans [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES).

Code repris ou adapté :

| Projet | Licence | Usage dans Notchy |
|---|---|---|
| [Boring Notch](https://github.com/TheBoredTeam/boring.notch) | GPL-3.0 | Base du fork : la notch, son animation, ses réglages |
| [Ping Island](https://github.com/erha19/ping-island) | Apache 2.0 | Base du module Sessions : suivi des sessions, hooks, permissions |
| [Agent Burn](https://github.com/Melvynx/agent-burn) (Melvyn, basé sur [ccusage](https://github.com/ryoppippi/ccusage) de ryoppippi) | MIT | CLI de quotas embarqué, et base du site |
| [macshot](https://github.com/sw33tLie/macshot) | GPL-3.0 | Référence du module Capture |
| MediaRemoteAdapter, Parrot et les autres composants hérités de Boring Notch | BSD-3, MPL-2.0, MIT | Voir `THIRD_PARTY_LICENSES` |

Dépendances Swift Package Manager :

| Paquet | Licence |
|---|---|
| [Defaults](https://github.com/sindresorhus/Defaults), [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts), [LaunchAtLogin-Modern](https://github.com/sindresorhus/LaunchAtLogin-Modern) (Sindre Sorhus) | MIT |
| [SkyLightWindow](https://github.com/Lakr233/SkyLightWindow) (Lakr Aream) | MIT |
| [swift-syntax](https://github.com/swiftlang/swift-syntax) (compilation des macros, non embarqué) | Apache 2.0 |

Inspirations d'idées uniquement, aucun code repris : RunCat, Presentify, CleanShot X, Tella. Analyses de référence réalisées avec REA.

Notchy n'est affilié à aucun de ces projets.

## Auteur

Jaime André, https://github.com/JM-command

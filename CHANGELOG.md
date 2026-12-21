# Changelog

Toutes les modifications notables de Notchy sont documentées ici.

## [0.13.0] - 2026-12-21

### Couper l'island

- **Ajouté**: « Couper l'island » dans le menu de la barre et les Réglages : la notch, les sessions et demandes Claude Code / Codex, les quotas, le chat et le dépôt s'arrêtent, les captures, l'enregistreur et les outils d'écran restent actifs

## [0.12.0] - 2026-12-17

### Sessions Claude, captures et raccourcis

- **Ajouté**: Focus cmux exact : clic sur une session ou « Répondre au terminal » ramène le bon espace de travail et le bon panneau (AppleScript cmux)
- **Ajouté**: Capture plein écran ⇧⌘3, copiée directement dans le presse-papier comme ⇧⌘4
- **Ajouté**: Menu de la barre complet : captures, enregistrement, outils d'écran, avec leurs raccourcis
- **Modifié**: Raccourcis alignés sur CleanShot (⇧⌘3/4/5) et Presentify (⌃A, ⌃S, ⌃L, ⌃Z, ⌃X), migration auto des raccourcis non modifiés
- **Modifié**: Titre d'une session = ta dernière demande, projet et statut en dessous
- **Corrigé**: Cartes AskUserQuestion vides ou en double, demandes non effacées quand on répond au terminal
- **Corrigé**: Les touches des outils d'écran (dessin, spotlight, zoom) ne réagissaient pas
- **Corrigé**: Échap pendant la sélection de zone partait au terminal actif
- **Corrigé**: L'island ouverte apparaît dans les captures et reste ouverte pendant la sélection
- **Corrigé**: La notch ne restait plus bloquée ouverte

## [0.11.9] - 2026-11-01 19:10

### Phase 27 : Header cohérent

- **Corrigé**: Chat uniquement à droite du header (plus d'onglet Chat en double à gauche), ordre Capture, Chat, point d'enregistrement, réglages
- **Ajouté**: Variable Debug `NOTCHY_SETTINGS_HEIGHT` pour les captures
- **Modifié**: DMG avec fond sombre, flèche lumineuse, icône du volume et icône Applications visibles
- **Modifié**: DMG signé avec un certificat local stable (« Notchy Local Signing »), les permissions macOS ne sautent plus à chaque version

## [0.11.8] - 2026-11-01 18:30

### Phase 26 : Capture dans le header et README

- **Modifié**: Onglet Capture déplacé à droite du header, avant le chat (raccourci Tab inchangé)
- **Modifié**: README réécrit pour Notchy (retrait des fonctions héritées de Boring Notch)

## [0.11.7] - 2026-11-01 17:50

### Phase 25 : À propos, mode démo et mise en page

- **Ajouté**: Page À propos complète (auteur, dépôt, site, licence GPL-3.0, vie privée, crédits)
- **Ajouté**: Mode démo Debug (`NOTCHY_DEMO=1`) avec données fictives, pour les captures du site
- **Corrigé**: Onglet Chat plus haut que la notch ouverte, barre d'onglets rognée
- **Corrigé**: Vue Capture plus large que la notch, boutons passés en icônes seules

## [0.11.6] - 2026-11-01 17:20

### Phase 24 : Chat cliquable

- **Corrigé**: Le chat du header de la notch ouverte ouvre maintenant l'onglet Chat au clic (c'était une simple image)

## [0.11.5] - 2026-11-01 16:43

### Phase 23 : Tab, Dépôt, enregistreur et onglet Chat

- **Corrigé**: Tab masque et réaffiche la barre d'outils dans tous les modes d'écran (projecteur, loupe, curseur, dessin), sans voler Tab à la saisie de texte
- **Ajouté**: Dépôt : croix sur chaque élément pour le retirer seul, avec annulation possible pendant 5 s
- **Ajouté**: Choix de la caméra de la bulle (intégrée, externe, Continuity Camera ou aucune), mémorisé, avec repli sur la caméra par défaut
- **Ajouté**: Choix de la source du son : micro précis, son de l'ordinateur (Notchy exclu), les deux mixés en une piste AAC, ou aucun
- **Modifié**: Ancien réglage « Enregistrer le micro » migré vers la source Micro
- **Ajouté**: Onglet Chat dans la notch ouverte : chat animé, CPU global et par cœur, mémoire et pression, processus les plus gourmands (relevés seulement tant que l'onglet est visible)
- **Modifié**: Notch ouverte : le chat s'affiche à droite de l'en-tête, barre fermée inchangée
- **Modifié**: Le module Chat des Réglages couvre le chat de la barre et l'onglet moniteur système
- **Modifié**: Version 0.11.5 (build 1105)

## [0.11.4] - 2026-11-01 05:51

### Phase 21 : Permission Enregistrement de l'écran

- **Ajouté**: Vue d'échec avec guide en 2 lignes et boutons « Ouvrir Réglages » et « Réessayer » quand l'autorisation écran manque
- **Ajouté**: Détection au retour dans l'app (didBecomeActive) : autorisation détectée, ou « Un redémarrage de Notchy est nécessaire » avec bouton Relancer
- **Ajouté**: Traduction en français de l'erreur -3801 et des erreurs SCStream courantes (RecorderErrorText), avec test
- **Modifié**: Page Réglages Enregistreur : statuts écran, caméra et micro rafraîchis au retour dans l'app
- **Modifié**: Version 0.11.4 (build 1104)

### Phase 22 : Barre fermée resserrée

- **Modifié**: Barre fermée resserrée : ailes dimensionnées d'après le contenu réel (chat, anneau, badge), marge extérieure 8 pt, contenu collé à l'encoche avec 6 pt de dégagement

## [0.11.3] - 2026-11-01 05:48

### Phase 20 : Raccourcis en Option+lettre

- **Modifié**: Tous les raccourcis globaux par défaut passent de Ctrl+Option+X à Option+lettre : spotlight S, zoom Z, dessin D, curseur H, tout couper X, mode enregistrement R, capture de zone C, OCR O, capture défilante L, enregistreur V, GIF G
- **Ajouté**: Migration unique des anciens défauts Ctrl+Option déjà enregistrés par KeyboardShortcuts, les raccourcis personnalisés par l'utilisateur sont conservés
- **Modifié**: Défauts du package ScreenTools alignés, nouveau test des défauts en Option+lettre
- **Modifié**: Version 0.11.3 (build 1103)

## [0.11.2] - 2026-11-01 05:33

### Phase 19 : Icône finale

- **Modifié**: Icône : chaque carte est un groupe (rectangle + glyphe) incliné d'un bloc de 0,20 rad, le glyphe garde donc les bords parallèles à ceux de sa carte
- **Modifié**: Cartes de côté en miroir exact, glyphes en coordonnées locales explicites, triangle avec léger décalage optique vers sa pointe
- **Modifié**: Script make-icon.swift : cartes décrites comme données, modes --measure et --group pour mesurer le centrage
- **Modifié**: Version 0.11.2 (build 1102)

## [0.11.1] - 2026-11-01 05:19

### Phase 18 : Nouvelle icône

- **Modifié**: Nouvelle icône : notch noire en relief avec anneau de quota et point de statut, trois cartes (capture, fichier, vidéo) qui dépassent (remplacé en 0.11.2 pour les glyphes)
- **Modifié**: Script make-icon.swift réécrit pour générer cette icône (toutes les tailles de l'AppIconSet)
- **Modifié**: Version 0.11.1 (build 1101)

## [0.11.0] - 2026-11-01 05:20

### Phase 17 : Export GIF de l'Enregistreur

- **Ajouté**: Export d'un MP4 enregistré en GIF animé via ImageIO (sans dépendance), boucle infinie, images écrites au fil de l'eau pour borner la mémoire
- **Ajouté**: Bouton GIF sur l'écran de fin avec progression annulable, puis taille, nombre d'images et dimensions du GIF, Révéler, glisser dehors et envoi au Dépôt
- **Ajouté**: Mode enregistrer en GIF (Ctrl+Option+G, réglable) : enregistre, convertit, puis met le MP4 temporaire à la corbeille
- **Ajouté**: Réglages GIF par défaut dans la page Enregistreur : 10, 15 ou 20 images par seconde, largeur maximale 480, 720 ou 960 px
- **Ajouté**: Logique pure GifPlan (délai arrondi au centième, instants des images, dimensions paires sans agrandissement, plafond de 900 images), 6 tests de plus
- **Modifié**: Décodage des réglages tolérant, les réglages enregistrés avant le GIF restent valides

## [0.10.0] - 2026-11-01 05:20

### Phase 17 : Capture défilante et masquage des données sensibles

- **Ajouté**: Capture défilante (Ctrl+Option+6, réglable) : zone, défilement libre, Entrée termine, Échap annule, bouton Terminer et Annuler, résultat dans l'onglet Capture
- **Ajouté**: Assemblage des bandes adapté de macshot (GPLv3) : décalage détecté, contenu fixe (barre latérale, bannière) gardé une seule fois, retour en arrière sans doublon
- **Ajouté**: Conversion automatique des images en gamut étendu ou 16 bits avant l'assemblage, arrêt automatique à 30 000 px de haut
- **Ajouté**: Détection d'e-mails, téléphones, IBAN (somme de contrôle) et clés ressemblant à des tokens, avec leurs positions via Vision
- **Ajouté**: Bouton Masquer : noircit les zones sensibles, remplace l'image, le presse-papiers et le texte lu (aplat opaque, pas de flou)
- **Ajouté**: 20 tests de plus sur images synthétiques (décalage, hauteur finale, pixels identiques à la page d'origine) et sur les détecteurs

## [0.9.1] - 2026-11-01 05:10

### Phase 16 : Usage, cartes de quota comme Agent Burn

- **Ajouté**: Historique du cycle importé depuis le journal local d'Agent Burn (dates et pourcentages seulement), courbe « enregistré » en marches sur toute la semaine
- **Ajouté**: Deux cartes côte à côte pour Claude (session 5 h et hebdomadaire), une carte pour Codex, avec pastille d'avance ou de retard et reset
- **Ajouté**: Surface verte ou rouge entre la courbe et le rythme régulier, marqueur Maintenant, ligne Reset pointillée, prévision au reset
- **Modifié**: Détails en deux colonnes à la place des cartes, sans défilement, hauteur de notch constante
- **Corrigé**: Étiquette Maintenant qui chevauchait le point, détails et graphique coupés

## [0.9.0] - 2026-11-01 05:00

### Phase 15 : Module Enregistreur (écran en MP4 avec bulle caméra)

- **Ajouté**: Onglet Enregistreur : démarrer, pause, arrêter, avec minuteur dans la barre fermée et raccourci global Ctrl+Option+V (réglable)
- **Ajouté**: Capture de l'écran de la notch via ScreenCaptureKit vers un MP4 H.264, micro AAC en option, pause qui recale la ligne de temps
- **Ajouté**: Bulle caméra flottante ronde et déplaçable (tailles S/M/L, miroir), capturée dans la vidéo comme une fenêtre normale ou exclue au choix
- **Ajouté**: Les fenêtres de Notchy sont exclues de la vidéo (filtre rafraîchi toutes les 2 s), sauf la bulle si elle est voulue
- **Ajouté**: Fin d'enregistrement : miniature et fichier dans la notch avec Ouvrir, Révéler, glisser dehors et envoi au Dépôt
- **Ajouté**: Dossier ~/Movies/Notchy (réglable), nommage horodaté sans doublon, page Réglages avec l'état des permissions écran, caméra et micro
- **Ajouté**: Package local NotchyRecorder (RecorderCore, RecorderKit), 10 tests sur états, chronomètre, nommage et réglages
- **Ajouté**: NSCameraUsageDescription, NSMicrophoneUsageDescription et entitlements caméra et micro
- **Modifié**: Distinct du Mode enregistrement (Ctrl+Option+R) qui masque la notch, laissé intact

## [0.8.0] - 2026-11-01 04:55

### Phase 14 : Module Capture (capture de zone et OCR)

- **Ajouté**: Module Capture : raccourci global Ctrl+Option+4 (réglable) ouvre un overlay de sélection plein écran sur chaque écran, Échap annule
- **Ajouté**: Capture ScreenCaptureKit de la zone choisie, fenêtres de Notchy exclues, image copiée dans le presse-papiers par défaut
- **Ajouté**: Lecture du texte (OCR Vision) par Ctrl+Option+5 ou bouton Texte, avec délai maximal et repli rapide pour éviter les blocages, texte copié dans le presse-papiers
- **Ajouté**: Onglet Capture dans la notch : miniature, texte reconnu, actions Copier, Enregistrer, Dépôt, glisser vers l'extérieur, six dernières captures
- **Ajouté**: Page Réglages Capture : raccourcis, format PNG ou JPEG (qualité), dossier de sortie (~/Pictures/Notchy par défaut)
- **Ajouté**: Package local NotchyCapture (CaptureCore pur, CaptureKit AppKit/Vision), 12 tests
- **Ajouté**: Crédit macshot (GPLv3, sw33tLie) dans le code ; Upload, traduction, Sparkle et éditeur non repris

## [0.7.0] - 2026-11-01 04:35

### Phase 12 : Dépôt de fichiers temporaire

- **Ajouté**: Module Dépôt (étagère) : glisser un fichier, une image ou du texte sur la notch, fermée ou ouverte, l'ouvre sur l'onglet Dépôt et en garde une copie
- **Ajouté**: Reprise par glisser-déposer hors de la notch (Finder, navigateur, mail), sélection multiple au clic avec Cmd ou Maj
- **Ajouté**: Copie dans ~/Library/Application Support/Notchy/Depot/<uuid>/ : l'élément survit à la suppression de l'original (texte en .txt, image sans fichier en .png)
- **Ajouté**: Historique persisté (JSON) avec miniature, nom, taille et heure, menu clic droit (Ouvrir, Révéler dans le Finder, Copier le chemin, Retirer) et bouton Tout vider
- **Ajouté**: Purge automatique au lancement et une fois par jour, conservation réglable (3 jours, 7 jours, 30 jours, jamais), avertissement au-delà de 2 Go
- **Ajouté**: Module activable dans Réglages > Modules et page Dépôt dédiée
- **Ajouté**: Package local NotchyDepot (DepotCore) pour la logique pure, 15 tests
- **Ajouté**: Détecteur de glisser global (adapté de Boring Notch) qui ouvre la notch quand un contenu approche de l'encoche

## [0.6.5] - 2026-11-01 05:50

### Phase 11 : Clic sur une session

- **Ajouté**: Clic sur une session Claude ou Codex : active l'app hôte (Terminal, iTerm2, VS Code, Cursor, Conductor...) en remontant les parents du process
- **Ajouté**: Sélection de l'onglet exact par TTY pour Terminal et iTerm2 (AppleScript, refus de permission toléré)
- **Ajouté**: Repli sur le dossier du projet ouvert dans Terminal, et fermeture de la notch après le clic
- **Modifié**: Carte de session avec survol et curseur main

## [0.6.4] - 2026-11-01 05:30

### Phase 10 : Contraste des boutons de la carte question

- **Corrigé**: Boutons Suivant et Envoyer désactivés lisibles (pastille grise, texte clair) au lieu de blanc sur blanc

## [0.6.3] - 2026-11-01 05:10

### Phase 9 : Design de la carte question

- **Modifié**: Carte question sobre façon Ping Island (options numérotées 1 2 3 avec raccourcis clavier, description tronquée, infobulle, bouton Envoyer clair)
- **Corrigé**: Le geste de défilement vers le haut ne ferme plus la notch tant qu'une question ou une permission attend

## [0.6.2] - 2026-11-01 04:45

### Phase 8 : Questions interactives pas à pas

- **Modifié**: Carte de question à hauteur fixe, une question à la fois (Étape n/N, Retour, Suivant, Envoyer à la fin), plus de défilement
- **Corrigé**: Tant qu'une permission ou une question attend, la notch ne se ferme plus à la sortie du pointeur (fermeture manuelle)

## [0.6.2] - 2026-11-01 04:30

### Phase 13 : Anneau de quota restant et graphique Usage au plus près d'Agent Burn

- **Modifié**: Anneau de la barre fermée : arc = quota RESTANT, vert puis orange puis rouge quand il baisse, comme la vue Usage
- **Ajouté**: Un seul anneau avec l'initiale C ou X de l'agent le plus bas, zone de 20 pt dans les 38 pt de droite
- **Ajouté**: Graphique Usage : bande du jour courant, surface d'écart au rythme, grille verticale par jour comme Agent Burn
- **Ajouté**: Tests de l'anneau (seuils de couleur, choix de l'agent le plus bas, initiales)

## [0.6.1] - 2026-11-01 04:30

### Phase 12 : Courbe Usage alignée sur Agent Burn

- **Corrigé**: Faux rouge en début de cycle : rouge seulement si le restant est à plus de 2 points sous le rythme et après 3 % de fenêtre écoulée, vert par défaut (courbe, point, légende)
- **Corrigé**: Marques de la courbe décalées par rapport aux graduations (marges du tracé)
- **Modifié**: Graduations 0, 25, 50, 75, 100 % à gauche, jours centrés sur la partie réelle de la fenêtre, repère « Dernier » neutre au-dessus du point

## [0.6.0] - 2026-11-01 04:10

### Phase 11 : Onglet Usage sur le modèle d'Agent Burn

- **Ajouté**: Sélecteur Général / Claude / Codex, en-tête avec icône, forfait et pastille « Snapshot CLI » ou « Dernière lecture réussie »
- **Ajouté**: Gros chiffre « % restant », dépense 30 jours équivalent API, forfait mensuel, verdict coloré et vide prévu
- **Ajouté**: Courbe Swift Charts du quota restant (enregistré, prévision, rythme régulier, repère « Dernier », vert en avance, rouge en retard)
- **Ajouté**: Historique local des relevés dans `~/Library/Application Support/Notchy/quota-history.json` (borné, dates et pourcentages seulement)
- **Ajouté**: Détails repliables (reset, rythme conseillé par jour ou heure, 2 premiers modèles par dépense) et pied « Mis à jour il y a X » avec rafraîchir
- **Ajouté**: Calculs purs `QuotaForecast.swift` (prévision, verdict, segments, journal) testés par `Scripts/test-quota-pace.sh`
- **Modifié**: Pas d'extrapolation avant 3 % de fenêtre écoulée, pour éviter un faux « tu risques de vider » en début de cycle
- **Modifié**: Hauteur de la notch ouverte fixe pour l'onglet Usage (340 pt avec les détails)

## [0.5.1] - 2026-11-01 06:00

### Phase 10 : Onglet Usage enrichi (rythme, vide prévu, fraîcheur)

- **Ajouté**: Barre de rythme par fenêtre (5 h Claude, hebdo) : usage réel contre part de fenêtre écoulée, vert en avance, rouge en retard
- **Ajouté**: Projection linéaire « vide vers HH:MM » seulement si le vide précède le reset, sinon « tient jusqu'au reset » (`QuotaPace.swift`)
- **Ajouté**: Tests unitaires du calcul (elapsed 0, used 0, déjà 100 %) via `Scripts/test-quota-pace.sh`
- **Ajouté**: Lecture de la fenêtre 5 h Claude depuis `summary today --value` (heure de reset du compte)
- **Modifié**: Échec de rafraîchissement : dernière lecture réussie gardée avec point orange et son âge ; « ? » seulement sans aucune lecture
- **Modifié**: Hauteur de la notch ouverte calculée pour l'onglet Usage selon le nombre de fenêtres

## [0.4.3] - 2026-11-01 06:00

### Phase 10 : Loupe sans double curseur

- **Corrigé**: Curseur affiché en double dans la loupe (celui de l'image capturée et le curseur système), la capture n'inclut plus le curseur

## [0.4.2] - 2026-11-01 05:10

### Phase 9 : Barre d'outils fidèle à Presentify

- **Modifié**: Barre d'outils refaite sur la référence : poignée 6 points, 5 pastilles, aléatoire, stylo, flèche, rectangle, cercle, texte, gomme, fermeture en débord
- **Modifié**: Épaisseur, opacité, remplissage, annuler, rétablir, tableau blanc et bascule d'outil déplacés dans un second niveau (bouton « ... »)
- **Modifié**: Palette par défaut alignée sur Presentify (bleu clair, rouge rose, vert, jaune, violet)

## [0.4.1] - 2026-11-01 03:50

### Phase 8 : Outils d'écran refaits d'après Presentify

- **Ajouté**: Barre d'outils flottante déplaçable (outils, couleurs favorites, couleur libre et aléatoire, épaisseur, opacité, annuler, rétablir, effacer)
- **Ajouté**: Outils de dessin ligne, ellipse, texte et gomme par objet, remplissage (⌥), contrainte 45° et carré (⇧), tableau blanc (W), effacement automatique
- **Ajouté**: Outil « Surligner le curseur » (halo, anneau animé au clic, visible au clic seulement), raccourci ⌃⌥H
- **Ajouté**: Projecteur et loupe avec forme (cercle, rectangle, losange, squircle), couleur, bordure; facteur de zoom à ⌥ + molette
- **Ajouté**: Analyse comportementale de Presentify dans `projects/notchy/Analyse Presentify UI.md`
- **Modifié**: Réglages « Outils d'écran » scindés en sections projecteur, zoom, curseur, dessin; réglages Codable rétrocompatibles
- **Modifié**: `circular` de la loupe remplacé par `shape`; épaisseur maximale 50 pt

## [0.5.0] - 2026-11-01 05:10

### Phase 8 : Identité visuelle, DMG et Réglages

- **Ajouté**: Icône originale (squircle, notch noire avec point vivant et égaliseur), générée par `Scripts/make-icon.swift`
- **Ajouté**: `Scripts/make-dmg.sh` produit `dist/Notchy.dmg` (Release arm64 ad hoc, fond, flèche, icône de volume)
- **Modifié**: Réglages en barre latérale à icônes, une page par fonction, page À propos avec crédits et licence
- **Modifié**: Sections Hooks et Outils d'écran isolées dans `SettingsUI/Sections/` pour limiter les conflits
- **Supprimé**: Ancienne icône issue de Boring Notch

## [0.4.0] - 2026-11-01 03:40

### Phase 7 : Sessions Codex et questions interactives

- **Ajouté**: Champ provider (Claude/Codex) sur sessions, permissions et enveloppes, badge dans la liste unifiée
- **Ajouté**: Option `--source codex` du bridge, événements Codex Interrupt/PostCompact/SubagentStart
- **Ajouté**: Carte de question AskUserQuestion (options cliquables, multiSelect) renvoyée en `updatedInput.answers` via PreToolUse
- **Ajouté**: Hook PreToolUse bloquant ciblé `AskUserQuestion` (timeout 130 s) à côté du hook non bloquant
- **Ajouté**: Installateur Codex sur `~/.codex/hooks.json` (dry-run, sauvegarde, fusion, désinstallation) et option `--target` de `notchy-install`
- **Ajouté**: Réglages Hooks : bloc Codex à côté de Claude Code, `NOTCHY_CODEX_HOOKS_PATH` pour les tests
- **Modifié**: Permissions Codex : sortie sans `interrupt` (fait échouer la décision selon la doc Codex)
- **Modifié**: Codex n'a aucun mécanisme de réponse aux questions : la notch s'ouvre et la réponse se donne dans le terminal
- **Corrigé**: Un PreToolUse non bloquant n'écrase plus l'attente d'une permission ou d'une question

## [0.3.1] - 2026-11-01 03:40

### Phase 7 : Corrections de layout

- **Corrigé**: Largeur de la notch ouverte bornée à 640 pt, l'onglet Usage ne la fait plus déborder ni se décentrer
- **Corrigé**: Barre fermée élargie (zones latérales 38 pt), chat centré verticalement sans rognage, point vert dégagé
- **Modifié**: Libellé de l'onglet Sessions vide : « 0 session » (neutre, sans mention de Claude)
- **Corrigé**: Hauteur de la notch ouverte comptant aussi les cartes de question (plafond 340 pt, défilement au-delà)
- **Modifié**: Zone du chat de la barre fermée portée à 16 pt
- **Corrigé**: Barre fermée : les côtés démarrent hors de l'encoche matérielle (chat et anneau n'y passent plus dessous)
- **Modifié**: Fin de session : mini icône de l'agent (Claude ou Codex) avec pastille verte à la place du point vert, pendant 2,5 s

## [0.3.1] - 2026-11-01 03:45

### Phase 7 : Chat CPU redessiné

- **Modifié**: Chat de la barre fermée redessiné en silhouette pleine lissée (galop 10 images, repos 8 images avec respiration et queue qui bat), remplace le pixel art 22x13
- **Modifié**: Sprites en template image avec yeux découpés, marge intégrée pour ne jamais rogner queue, pattes ni oreilles
- **Modifié**: Cadence de respiration au repos portée à 2,5 img/s pour un cycle d'environ 3 s
- **Ajouté**: Tests sur la taille des images, leur unicité, l'absence de rognage et le bouclage du cycle de course
- **Ajouté**: Planche de sprites et capture du rendu dans `Packages/NotchyCat/Docs`

## [0.3.0] - 2026-11-01 03:18

### Phase 6 : Outils d'écran, mode enregistrement et réglages

- **Ajouté**: Package local `Packages/ScreenTools` (spotlight, zoom, dessin, contrôleur), démarré au lancement avec raccourcis globaux
- **Ajouté**: Réglages des outils d'écran sauvegardés en JSON dans Defaults (rayon, opacité, zoom, couleur, épaisseur)
- **Ajouté**: Mode enregistrement (Ctrl+Option+R, configurable) : la notch est retirée de l'écran, le chat est en pause, les overlays restent visibles
- **Ajouté**: Indicateur du mode enregistrement : icône de barre de menu rouge (forcée visible pendant le mode) et point rouge dans la notch
- **Ajouté**: Réglages : activation de chaque module (Sessions, Usage, Chat, Outils d'écran) et raccourcis configurables
- **Modifié**: `sharingType = .none` est ignoré par `screencapture` et ScreenCaptureKit sur macOS 26 : repli par `orderOut` de la fenêtre de notch
- **Modifié**: Pendant l'enregistrement, les demandes de permission restent en attente au lieu d'ouvrir la notch
- **Modifié**: Raccourcis ScreenTools : ne consomment plus les raccourcis Carbon d'autres bibliothèques
- **Corrigé**: Hauteur de la notch ouverte adaptée au nombre de permissions et de sessions (plafond 340 pt, défilement au-delà)

## [0.2.0] - 2026-11-01 03:15

### Phase 5 : Sessions Claude Code et chat CPU

- **Ajouté**: Packages locaux `Packages/NotchyBridge` (NotchyShared, SessionCore, NotchyHooks, notchy-bridge) et `Packages/NotchyCat`, tests exécutables avec `swift test`
- **Ajouté**: Build phase qui compile `notchy-bridge` et l'embarque dans `Contents/Helpers`
- **Ajouté**: Serveur de socket des hooks démarré au lancement, arrêté à la sortie
- **Ajouté**: Onglet Sessions (dossier, état, dernier message) et carte Approuver/Refuser qui ouvre la notch à chaque PermissionRequest
- **Ajouté**: Flash vert discret dans la barre fermée à la fin d'une session
- **Ajouté**: Chat CPU dans la barre fermée, en pause quand aucune notch fermée n'est visible
- **Ajouté**: Section « Hooks Claude Code » dans les réglages : dry-run affiché, confirmation explicite, désinstallation
- **Modifié**: Script sandboxing désactivé pour la build phase du bridge

## [0.1.0] - 2026-11-01 03:00

### Phase 0 : Base Boring Notch

- **Ajouté**: Import de Boring Notch (GPL-3.0) comme base du fork privé
- **Modifié**: Sandbox retiré des entitlements pour lire les sessions Claude Code

### Phase 1 : Renommage Notchy

- **Modifié**: Nom d'affichage et produit Notchy, bundle id `ch.irixia.notchy`
- **Modifié**: Descriptions Info.plist `NSAppleEventsUsageDescription` et `NSScreenCaptureDescription` en français
- **Modifié**: Menus et fenêtre de réglages en français, réglages réduits à l'essentiel

### Phase 2 : Nettoyage des modules inutiles

- **Supprimé**: Musique, MediaControllers, mediaremote-adapter et visualiseurs
- **Supprimé**: Calendrier, rappels, webcam et miroir
- **Supprimé**: Shelf, drag detector et services de partage
- **Supprimé**: HUD volume et luminosité, interception des touches média, batterie, live activities
- **Supprimé**: Tips, onboarding, écran de nouveautés et animation d'accueil
- **Supprimé**: Sparkle, appcast et helper XPC (accessibilité, plus utilisés)
- **Supprimé**: Dépendances Lottie, MacroVisionKit, AsyncXPCConnection, Pow, Introspect et Collections
- **Supprimé**: Entitlements caméra, calendriers et exceptions Spotify/Music

### Phase 3 : Onglets Sessions et Usage

- **Ajouté**: Onglets Sessions et Usage vides, remplaçant Home et Shelf

### Phase 4 : Quotas et usage (Agent Burn)

- **Ajouté**: Binaire `agent-burn` v20.0.21 (MIT, arm64) embarqué dans les ressources
- **Ajouté**: `AgentBurnClient` (Process, timeout 45 s, sortie limitée à 16 Mo) et modèles JSON figés sur la sortie réelle du CLI
- **Ajouté**: `UsageStore` avec rafraîchissement au plus toutes les 60 s ; échec ou JSON invalide = état inconnu, jamais de valeur périmée
- **Ajouté**: Onglet Usage (limites Claude et Codex, temps avant reset, dépense équivalente API) et anneau de quota dans la notch fermée
- **Modifié**: Crédits ccusage et Agent Burn et licence MIT ajoutés à THIRD_PARTY_LICENSES

# Contribuer à Notchy

Merci de vouloir aider. Notchy est un projet perso maintenu par une seule personne, sur son temps libre : les réponses peuvent prendre quelques jours. Toute aide compte, du simple signalement de bug à la pull request.

## Signaler un bug ou proposer une idée

- Ouvre une [issue](https://github.com/JM-command/notchy/issues/new/choose) avec le bon modèle (Bug ou Idée).
- Une issue par sujet. Cherche d'abord si elle existe déjà.
- Une faille de sécurité ne va jamais dans une issue publique : voir [SECURITY.md](SECURITY.md).

Le projet est en français, mais les issues et PR en anglais sont bienvenues.

## Préparer son environnement

Prérequis : macOS 14 ou plus, Xcode récent, un Mac Apple Silicon.

```bash
git clone https://github.com/JM-command/notchy.git
cd notchy
open boringNotch.xcodeproj   # schéma boringNotch, produit Notchy.app
```

Le projet garde les noms hérités de Boring Notch (`boringNotch.xcodeproj`, dossier `boringNotch/`). C'est voulu, pour faciliter la reprise de correctifs en amont.

### Signature et permissions macOS

Notchy demande l'enregistrement de l'écran, l'accessibilité et l'automatisation. macOS lie ces permissions à la signature de l'app : une signature ad hoc qui change à chaque build les fait sauter.

Pour garder les permissions entre deux builds, crée dans ton trousseau un certificat de signature de code auto-signé nommé `Notchy Local Signing`, puis re-signe après chaque installation :

```bash
codesign --force --deep --sign "Notchy Local Signing" --preserve-metadata=entitlements /Applications/Notchy.app
```

`Scripts/make-dmg.sh` produit le DMG Release (`dist/Notchy.dmg`) et utilise ce certificat s'il existe.

### Structure

| Dossier | Contenu |
|---|---|
| `boringNotch/` | L'app : notch, réglages, modules, barre des menus |
| `Packages/NotchyBridge` | Le bridge appelé par les hooks Claude Code et Codex, le socket, le modèle des sessions |
| `Packages/NotchyCapture` | Capture d'écran, OCR, capture défilante |
| `Packages/NotchyRecorder` | Enregistreur vidéo et GIF |
| `Packages/ScreenTools` | Spotlight, zoom, dessin, surlignage |
| `Packages/NotchyDepot` | Dépôt de fichiers |
| `Packages/NotchyCat` | Le chat et le moniteur système |

### Tests

```bash
cd Packages/NotchyBridge && swift test
cd Packages/NotchyCapture && swift test
cd Packages/NotchyCat && swift test
```

La CI GitHub lance ces trois suites sur chaque pull request.

Pour les captures du site, un build Debug lancé avec `NOTCHY_DEMO=1` affiche des données fictives.

## Proposer une pull request

1. Forke le dépôt et crée une branche depuis `main` (`fix/...`, `feat/...`).
2. Garde la PR petite et centrée sur un seul sujet.
3. Vérifie que ça compile, que les tests passent et que tu as testé à la main.
4. Ajoute une ligne au `CHANGELOG.md` si le changement se voit côté utilisateur.
5. Remplis le modèle de PR.

`main` est protégée : tout passe par une pull request.

### Règles du dépôt

- Aucune clé, aucun token, aucun `.env`, aucune donnée perso dans le code ou les commits.
- Pas de télémétrie, pas d'appel réseau vers un serveur tiers. Notchy reste 100 % local.
- Code repris d'un autre projet : seulement sous licence compatible GPL-3.0, avec la source et la licence ajoutées dans `THIRD_PARTY_LICENSES` et la section Crédits du README.

## Licence des contributions

Notchy est sous licence GPL-3.0. En proposant une contribution, tu acceptes qu'elle soit publiée sous cette licence.

## Code de conduite

La participation au projet suit le [code de conduite](CODE_OF_CONDUCT.md).

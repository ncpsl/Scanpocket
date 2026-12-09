# ScanPocket

Scanner de documents pour iPhone : gratuit, sans publicité, sans compte, 100 % hors ligne.
Application native : Swift, SwiftUI, VisionKit, Vision, Core Image, PhotoKit, PDFKit. iOS 17 minimum.

## Fonctionnalités

| Écran | Ce qu'il fait |
|---|---|
| **Accueil** | Grand bouton « Scanner un document », import depuis Photos (jusqu'à 20 images), 5 derniers documents |
| **Scanner** | Caméra VisionKit : détection des contours en direct, capture automatique, flash, correction de perspective, plusieurs pages à la suite |
| **Édition** | Aperçu page par page, recadrage libre à 4 coins (+ détection auto Vision), rotation 90°, redressement fin ±15°, 6 filtres, luminosité / contraste / netteté, ajout et suppression de pages, « appliquer à toutes les pages » |
| **Documents** | Historique avec recherche, ouvrir, renommer, partager (JPG / PNG / PDF), enregistrer dans Photos, supprimer |

**Enregistrement dans Photos** : quand vous touchez « Valider », chaque page est ajoutée à Photos comme une image JPEG indépendante, en pleine résolution et sans filigrane. Seule l'autorisation « ajout uniquement » est demandée : l'app ne peut pas lire vos photos. L'import passe par le sélecteur système, qui ne demande aucune autorisation.

**Filtres** : Original, Document HD, Noir et blanc, Couleur +, Sans ombres, Texte HD.
Ils travaillent sur l'éclairage (le fond du papier est estimé puis divisé, ce qui efface les ombres), le contraste et la netteté. Ils ne modifient pas le contenu du document. L'édition est non destructive : l'image d'origine est conservée et les réglages restent modifiables.

Réglages : enregistrement automatique (activé/désactivé), qualité (Standard / Haute / Maximale), filtre par défaut, thème clair/sombre/système.

## Structure

```
ScanPocket.xcodeproj         projet Xcode (format Xcode 16+, dossiers synchronisés)
ScanPocket/
  App/        point d'entrée, état de navigation
  Models/     document, page, filtres, réglages
  Services/   stockage local, rendu Core Image, détection Vision, Photos, export PDF/JPG/PNG
  Views/      Accueil, Scanner, Édition, Recadrage, Documents, Réglages
  Assets.xcassets   icône et couleur bleu électrique
.github/workflows/build-ipa.yml   compilation dans le cloud (sans Mac)
```

---

## Installation sur votre iPhone

Apple impose que toute application soit **compilée sur macOS** et **signée** avant d'être installée. Avec un compte Apple gratuit, la signature est valable **7 jours** : il suffit ensuite de réinstaller (vos documents sont conservés).

### Option A : vous avez un Mac (le plus simple)

1. Installez **Xcode** (gratuit, Mac App Store), version 16 ou plus récente.
2. Ouvrez `ScanPocket.xcodeproj`.
3. Dans Xcode › Réglages › Comptes, ajoutez votre identifiant Apple.
4. Cliquez sur le projet **ScanPocket** › cible **ScanPocket** › onglet **Signing & Capabilities** :
   - Team : choisissez « Votre nom (Personal Team) » ;
   - Bundle Identifier : remplacez `com.votrenom.ScanPocket` par un identifiant unique, par exemple `com.martin.scanpocket`.
5. Branchez l'iPhone en USB et touchez « Se fier » sur le téléphone.
6. Sur l'iPhone : Réglages › Confidentialité et sécurité › **Mode développeur** › Activer (le téléphone redémarre).
7. Dans Xcode, choisissez votre iPhone en haut de la fenêtre, puis cliquez sur ▶ (Run).
8. Au premier lancement : Réglages › Général › **VPN et gestion de l'appareil** › votre identifiant › **Faire confiance**.

L'icône ScanPocket apparaît sur l'écran d'accueil. Tous les 7 jours, rebranchez l'iPhone et cliquez de nouveau sur ▶.

### Option B : sans Mac (Windows + GitHub)

Un serveur macOS de GitHub compile l'application gratuitement, puis Sideloadly l'installe depuis un PC Windows.

1. Créez un compte gratuit sur github.com, puis un nouveau dépôt (de préférence **public** : les minutes macOS y sont gratuites et illimitées ; en privé, le quota gratuit suffit pour quelques compilations par mois).
2. Envoyez tout le contenu de ce dossier dans le dépôt (bouton « Add file › Upload files », en gardant le dossier `.github`).
3. Onglet **Actions** › « Compiler ScanPocket » › **Run workflow**. Comptez environ 5 minutes.
4. Ouvrez l'exécution terminée et téléchargez l'artefact **ScanPocket-ipa** (un zip qui contient `ScanPocket.ipa`).
5. Sur le PC, installez **iTunes** (version du site d'Apple, pas celle du Microsoft Store) et **Sideloadly** (sideloadly.io).
6. Branchez l'iPhone, ouvrez Sideloadly, glissez `ScanPocket.ipa`, saisissez votre identifiant Apple, puis cliquez sur **Start**.
7. Sur l'iPhone : activez le **Mode développeur**, puis faites confiance au profil (étapes 6 et 8 de l'option A).

Limites de l'option B : il faut réinstaller tous les 7 jours (Sideloadly peut le faire automatiquement si le PC est allumé et sur le même Wi-Fi), et un compte gratuit est limité à 3 apps installées de cette façon. Il n'existe aucune méthode fiable sans ordinateur du tout.

### Option C : installation durable

Avec le programme Apple Developer (99 €/an), la signature dure 1 an et l'app peut être distribuée via TestFlight.

---

## Vérifications déjà faites et tests restants

- Vérifié automatiquement : structure du projet Xcode, schéma, catalogue d'images, syntaxe de tous les fichiers Swift.
- **Pas encore fait** : la compilation complète avec le SDK iOS ni les tests sur appareil, car ils exigent macOS. La première compilation (Xcode ou GitHub Actions) est la vraie validation. Si une erreur apparaît, envoyez le journal `build.log` (téléchargeable dans l'exécution GitHub en cas d'échec) ou copiez le message d'erreur Xcode.
- Le scanner VisionKit ne fonctionne pas dans le simulateur : testez sur un vrai iPhone.

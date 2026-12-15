# Paroles

App iPhone perso : les paroles synchronisées de ce que tu écoutes sur Apple Music, sur l'écran de verrouillage, la Dynamic Island et **CarPlay** (iOS 26).

Le tout est gratuit : compilation sur GitHub, paroles via [LRCLIB](https://lrclib.net), installation avec ton Apple ID normal.

## Comment ça marche

1. L'app lit le morceau en cours et sa position dans Apple Music, 10 fois par seconde.
2. Elle télécharge les paroles synchronisées sur LRCLIB et les garde en cache.
3. À chaque nouvelle ligne, elle met à jour une **Activité en direct**, que CarPlay affiche sur son tableau de bord.
4. Elle joue du silence, mixé avec ta musique, pour qu'iOS ne la mette pas en pause en arrière-plan.

## 1. Récupérer l'app (.ipa)

Chaque envoi sur la branche `main` lance la compilation automatiquement.

1. Sur GitHub, ouvre l'onglet **Actions** du repo.
2. Clique sur la dernière exécution « Compiler l'app (IPA) » (coche verte).
3. En bas, dans **Artifacts**, télécharge `Paroles-ipa`. C'est un zip qui contient `Paroles.ipa`.

Pour relancer une compilation à la main : Actions → « Compiler l'app (IPA) » → **Run workflow**.

## 2. Installer sur l'iPhone depuis le PC (Sideloadly)

1. Installe **iTunes** et **iCloud** depuis le site d'Apple (pas les versions du Microsoft Store), puis **Sideloadly** ([sideloadly.io](https://sideloadly.io)).
2. Branche l'iPhone en USB et accepte « Faire confiance à cet ordinateur ».
3. Dans Sideloadly : glisse `Paroles.ipa`, entre ton Apple ID, clique **Start**.
4. Sur l'iPhone : **Réglages > Confidentialité et sécurité > Mode développeur** → active-le (l'iPhone redémarre).
5. **Réglages > Général > VPN et gestion de l'appareil** → fais confiance à ton Apple ID.

L'app expire au bout de **7 jours** avec un compte gratuit : refais l'étape 3 (30 secondes). Tes réglages sont gardés.

## 3. Utiliser

1. Ouvre **Paroles** et appuie sur **Démarrer** (autorise l'accès à Apple Music et les Activités en direct).
2. Lance ta musique dans Apple Music.
3. Branche CarPlay : les paroles apparaissent sur le tableau de bord.

Si CarPlay n'affiche rien : sur l'iPhone, **Réglages > Général > CarPlay > ta voiture**, vérifie que les Activités en direct sont activées.

## Style

Dans l'app, le bouton de style permet de choisir :

- **le fond** : couleurs de la pochette (dégradé), noir ou blanc ;
- **la pochette** : image, vinyle ou aucune.

Le choix s'applique aussi à CarPlay, à l'écran verrouillé et à la Dynamic Island.

## 4. Régler la synchro au poil

Le son arrive avec un léger retard selon la sortie (surtout en CarPlay sans fil). L'app garde **deux réglages séparés** : téléphone et voiture, choisis automatiquement.

- Paroles **trop tôt** → augmente le décalage.
- Paroles **trop tard** → diminue-le.

Règle-le une fois sur un refrain que tu connais bien, c'est mémorisé.

## Limites

- Ne marche qu'avec l'app Musique d'Apple (pas Spotify).
- Si LRCLIB n'a pas les paroles synchronisées d'un morceau, rien ne s'affiche pour lui.
- Pour un usage perso uniquement : l'astuce du son silencieux serait refusée sur l'App Store.

## Structure

- `App/` : l'app (moteur de synchro, lecture d'Apple Music, paroles, écran)
- `Widget/` : l'Activité en direct (écran verrouillé, Dynamic Island, CarPlay)
- `Shared/` : les données communes aux deux
- `project.yml` : le projet Xcode, généré par XcodeGen sur GitHub

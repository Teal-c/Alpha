# Créer les applications

## Les outils

Pour tous : [Flutter](https://docs.flutter.dev/get-started/install) **3.50.4 ou plus récent** (canal stable, il apporte Dart 3.14.4), Node 24 ou plus récent, et Git (Git Bash sous Windows).

| Pour créer | Il faut aussi |
|---|---|
| Windows | Un PC sous Windows, Visual Studio ou ses Build Tools avec « Développement Desktop en C++ », le mode développeur de Windows, et Inno Setup 6 pour l'installateur |
| Android | Le SDK Android et un JDK, avec `ANDROID_HOME` et `JAVA_HOME`. La personne accepte les licences elle-même : `flutter doctor --android-licenses` |
| Linux | Linux, ou Ubuntu dans Windows (WSL) : `flatpak`, `flatpak-builder`, `ostree`, `gpg`, et Flutter pour Linux dans `~/alpha/flutter` |

Les scripts prennent d'abord ce qui est dans `outils/` (hors de git), sans rien installer dans le système : `outils/flutter`, `outils/innosetup`, `outils/android/sdk` et `outils/android/jdk`. Un projet dont le chemin est court et sans accent évite des pannes sous Windows.

Vérifier : `bash scripts/flutter.sh doctor`.

## Juste pour soi, sans clé

L'application marche, mais ne cherchera pas de mises à jour :

```sh
bash scripts/flutter.sh pub get
bash scripts/construire-windows.sh outils/alpha-windows        # ouvrir alpha.exe dans ce dossier
bash scripts/construire-android.sh outils/alpha-essai.apk      # à copier sur l'appareil
```

Un APK d'essai n'a pas la clé définitive : pour passer ensuite à un APK signé, il faudra désinstaller celui-ci. Prévenir la personne avant.

## Pour la donner à d'autres

### 1. L'adresse du site

```sh
cp publication.conf.example publication.conf
```

Écrire `SITE` (en `https://`) : l'application la proposera à la première ouverture. `SERVEUR` et `DOSSIER` servent seulement à publier : retirer l’exemple si la personne ne sait pas encore.

### 2. Le nom d'application, avant la première distribution

`local.alpha.tv` est celui du projet d'origine. Deux applications de même nom ne peuvent pas être installées ensemble, et le changer plus tard oblige à tout réinstaller. Le demander **maintenant**, puis suivre « Faire votre version » du `README.md`.

### 3. Les clés, une seule fois

```sh
bash scripts/creer-cles.sh      # Windows et Android
bash scripts/cle-flatpak.sh     # Linux (dans Ubuntu sous Windows)
```

Faire sauvegarder `cles/` ailleurs **avant** de continuer. Ne jamais refaire une clé déjà utilisée.

### 4. La version

Dans `app/pubspec.yaml`, `version: 1.0.0+1` : le nom, puis un numéro qui augmente à chaque fois. Dans `docs/versions.md`, un titre `## 1.0.0` et ses nouveautés en liste (`- …`) : sans elles, la signature s'arrête.

### 5. Construire

```sh
bash scripts/preparer-windows.sh
bash scripts/preparer-android.sh
bash scripts/preparer-linux.sh
```

Les paquets arrivent dans `outils/publication`. Installer chacun sur un vrai appareil et s'y connecter avant de le donner.

### 6. Publier, avec l'accord de la personne

```sh
bash scripts/publier.sh windows     # ou android, linux
```

Il faut un accès SSH au serveur, `SERVEUR` et `DOSSIER` (le dossier `data` du site). Toutes les Alpha reliées à ce site proposent alors la version. Sans SSH : copier d'abord le paquet, puis sa fiche `.json`, dans le dossier `versions` des données du site (Windows et Android seulement).

Le site propose ensuite les téléchargements aux comptes connectés.

## À dire à la personne

- Windows avertit au premier lancement : l'installateur n'a pas de signature payante. « Informations complémentaires », puis « Exécuter quand même ».
- Android demande d'autoriser l'installation depuis cette source.
- Les programmes gardent des chemins de l'ordinateur qui les construit, donc souvent son nom d'utilisateur.

## Pannes connues

| Ce qu'on voit | Cause |
|---|---|
| « The current Dart SDK version is… » | Flutter trop ancien : 3.50.4 au moins |
| « Building with plugins requires symlink support » | Mode développeur de Windows éteint : `start ms-settings:developers` |
| « Unable to find suitable Visual Studio toolchain » | « Développement Desktop en C++ » n'est pas installé |
| `ISCC.exe` introuvable | Inno Setup 6 absent, ou installé ailleurs : le mettre dans `outils/innosetup`, ou corriger le chemin dans `scripts/compiler-installateur.sh` |
| « Pas de clé » | Étape 3 |
| « Aucune nouveauté écrite » | Étape 4 |
| `$'\r': command not found` | Fichiers convertis par Git : cloner à nouveau, `.gitattributes` garde les bonnes fins de ligne |
| « App not installed » sur Android | Une Alpha signée avec une autre clé est déjà là : la désinstaller (ses réglages reviennent avec le compte) |
| Image noire dans la télé virtuelle d'Android | Elle ne prouve rien : essayer sur un vrai appareil |

<p align="center"><img src="ressources/logo/icone.svg" alt="Logo d’Alpha" width="112"></p>

# Alpha

Lecteur de chaînes en direct, de films et de séries pour Windows, Linux et Android (télévision, box, téléphone, tablette). Alpha lit les abonnements Xtream et les listes M3U que vous ajoutez, avec leur guide XMLTV.

**Aucune chaîne, aucun film ni aucun abonnement n’est fourni.** À vous de n’ajouter que des sources que vous avez le droit de regarder.

- Zapping, guide, replay, rappels, favoris, recherche, films et séries avec reprise
- Tout à la télécommande, au clavier, à la souris ou au doigt
- Profils, code facultatif, groupes masqués ou choisis
- Synchronisation entre vos appareils, par **votre propre site**
- DNS au choix, sous-titres et langues, bandes-annonces (sauf sous Linux)

## Comment ça marche

Alpha a deux parties, toutes deux dans ce dépôt :

| Dossier | Rôle |
|---|---|
| `site/` | Le site que vous installez : comptes, synchronisation, page web et téléchargement de l’application. Node, sans aucune dépendance. |
| `app/` | L’application (Flutter). |
| `installateur/`, `flatpak/` | De quoi l’installer sous Windows et Linux |
| `scripts/` | Construire, signer, publier, essayer |
| `ressources/logo/` | Le logo, dessiné par `scripts/logo.mjs` |

Il n’y a pas de site commun : à la première ouverture, l’application demande l’**adresse du site**, puis l’adresse e-mail et le mot de passe d’un compte de ce site. Il en faut donc un, le vôtre ou celui d’un proche.

Vos sources, favoris et lectures sont chiffrés sur vos appareils avant de partir, avec une clé tirée du mot de passe. Le site ne garde que des données illisibles pour lui. **Un mot de passe oublié ne se récupère pas.**

Ce que le site connaît tout de même : l’adresse e-mail, le nom et l’adresse réseau des appareils, et les titres demandés à TMDB, si vous l’activez.

## Se faire guider

Avec [Claude Code](https://code.claude.com/docs), ouvrez ce dossier et écrivez par exemple « aide-moi à installer Alpha ». Le dossier `.claude/` lui explique le projet : il regarde ce qui manque sur votre ordinateur, puis vous accompagne pour le site et les applications. La commande `/demarrer` fait la même chose. Sans lui, suivez les étapes ci-dessous.

## 1. Installer le site

Il faut une machine avec Docker, et un nom de domaine en HTTPS (les navigateurs refusent le chiffrement sans lui).

```sh
cd site
cp .env.example .env    # puis y écrire ADMIN_EMAIL
mkdir -p data
```

Le site écoute sur le port 3000 de la machine : mettez devant le proxy HTTPS de votre choix, qui envoie vers `http://127.0.0.1:3000`.

Si votre proxy tourne lui aussi dans Docker (Nginx Proxy Manager par exemple), activez dans `.env` la ligne `compose.proxy-network.yml` et écrivez `PROXY_NETWORK`, le nom de son réseau : il envoie alors vers `http://alpha:3000`.

Dans les deux cas, réglez `TRUST_PROXY_HOPS` : 1 pour un seul proxy.

```sh
docker compose up -d --build
```

Créez le premier compte, avec l’adresse écrite dans `ADMIN_EMAIL`. Le mot de passe (10 caractères au moins) ne s’affiche pas :

```sh
read -rs mot && echo "$mot" | docker compose exec -T app node src/add_account.ts vous@exemple.org; unset mot
```

Connectez-vous sur votre site : la page **Admin** ajoute les autres comptes. Personne ne peut s’inscrire seul.

Sauvegardez le dossier `data/` : tout y est.

### Essayer chez soi, sans domaine

L’application accepte une adresse en `http://` seulement sur le réseau de la maison (`http://192.168.1.10:3000`, avec `LISTEN=0.0.0.0:3000`). Les pages web, elles, ne marchent alors que sur la machine elle-même (`http://localhost:3000`).

## 2. Construire l’application

Il faut [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4 ou plus récent et Node 24 ou plus récent. Sous Windows, les scripts se lancent dans Git Bash.

```sh
bash scripts/flutter.sh pub get
bash scripts/flutter.sh run
```

Pour proposer l’adresse de votre site dès la première ouverture :

```sh
cp publication.conf.example publication.conf    # puis y écrire SITE
```

### Donner Alpha à d’autres

**D’abord, vos clés**, une seule fois. Elles signent les mises à jour, qui ne sont acceptées que d’elles :

```sh
bash scripts/creer-cles.sh      # Windows et Android (il faut un JDK pour Android)
bash scripts/cle-flatpak.sh     # Linux
```

Elles vont dans `cles/`, hors de git. **Sauvegardez ce dossier et ne le partagez jamais** : sans lui, les Alpha installées ne pourront plus être mises à jour.

Puis, pour chaque version :

1. montez `version` dans `app/pubspec.yaml` (le nom et le numéro après `+`) ;
2. écrivez ses nouveautés dans `docs/versions.md` ;
3. préparez les paquets, dans `outils/publication` ;
4. publiez-les sur votre site : les Alpha installées les proposent.

| Système | Préparer | Il faut |
|---|---|---|
| Windows | `bash scripts/preparer-windows.sh` | Visual Studio (C++), Inno Setup 6 |
| Android | `bash scripts/preparer-android.sh` | SDK Android, `ANDROID_HOME` et `JAVA_HOME` |
| Linux | `bash scripts/preparer-linux.sh` | `flatpak`, `flatpak-builder`, Flutter dans `~/alpha/flutter`, `SITE` dans `publication.conf` |

`bash scripts/publier.sh windows` (ou `android`, `linux`) envoie par SSH, avec `SERVEUR` et `DOSSIER` de `publication.conf`.

Sans vos clés, l’application se construit et marche, mais ne cherche pas de mises à jour, et l’APK n’est signé que pour un essai.

Les programmes construits gardent des chemins de votre ordinateur, donc souvent votre nom d’utilisateur : construisez depuis un compte ou une machine neutre si cela compte pour vous.

## Faire votre version

- **Nom d’application** : `local.alpha.tv` (Android, Linux). Changez-le avant de donner la vôtre, pour qu’elle ne se confonde pas avec une autre : `grep -rl local.alpha.tv .`, le dossier `app/android/app/src/main/kotlin/local/alpha/tv` et les fichiers de `flatpak/`. Sous Windows, changez `AppId` dans `installateur/alpha.iss`.
- **Logo et couleurs** : le début de `scripts/logo.mjs`, puis `node scripts/logo.mjs` ; `app/lib/ui/alpha_theme.dart` et `site/web/style.css`.
- **Une application et un site vont ensemble** : le chiffrement est le même des deux côtés (`app/lib/core/sync/vault.dart` et `site/web/vault.js`). Après un changement, `node scripts/vecteurs-coffre.mjs` refait l’exemple que lisent les tests.

## Vérifier

```sh
cd site && npm test                  # le site
bash scripts/flutter.sh analyze           # l’application
bash scripts/flutter.sh test
bash scripts/essai.sh                     # Windows : la vraie application, avec un faux serveur
```

## Services extérieurs

Ce produit utilise l’API de TMDB, mais n’est ni approuvé ni certifié par TMDB. Elle est facultative et demande votre propre jeton. Les bandes-annonces passent par le lecteur de YouTube.

## Licence

[GNU General Public License](LICENSE), version 3 ou toute version ultérieure (GPL-3.0-or-later).

Copyright © 2026 les contributeurs d’Alpha.

Vous pouvez utiliser, modifier et redistribuer Alpha. Si vous donnez une version modifiée, vous devez en donner aussi le code source, sous la même licence. Alpha est fourni sans aucune garantie.

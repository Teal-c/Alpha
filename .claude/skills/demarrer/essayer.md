# Essayer sur cet ordinateur

Le site et l'application tournent ici, sans Docker, sans serveur et sans clé. Il faut Node 24 ou plus récent et Flutter 3.50.4 ou plus récent, avec ce que demande le système : voir « Les outils » dans [application.md](application.md).

## 1. Le site

Depuis la racine du projet, en arrière-plan. Les données vont dans `outils/`, hors de git :

```sh
ADMIN_EMAIL=moi@exemple.org ALPHA_DATA_PATH=outils/site-essai PORT=3000 node site/src/main.ts
```

Vérifier : `curl -s http://localhost:3000/healthz` répond `{"ok":true,"service":"alpha"}`.

## 2. Un compte

À faire taper par la personne, dans son propre terminal (Git Bash sous Windows), depuis la racine du projet et avec la même adresse. Le mot de passe, 10 caractères au moins, ne s'affiche pas :

```sh
read -rs mot && echo "$mot" | ALPHA_DATA_PATH=outils/site-essai node site/src/add_account.ts moi@exemple.org; unset mot
```

« Compte ajouté. » : elle peut se connecter sur http://localhost:3000.

## 3. L'application

```sh
bash scripts/flutter.sh pub get
bash scripts/flutter.sh run -d windows      # ou linux
```

À la première ouverture : adresse du site `http://localhost:3000`, puis l'adresse e-mail et le mot de passe du compte.

## 4. De quoi regarder

Alpha ne fournit aucune chaîne. Pour voir comment elle marche, un faux serveur avec des images de test (il lui faut `ffmpeg`) :

```sh
node scripts/faux-serveur.mjs
```

Dans Alpha, ajouter une source Xtream : `http://127.0.0.1:8090`, `demo`, `demo`. Sinon, la personne ajoute sa propre source, qu'elle a le droit de regarder.

## Depuis un téléphone ou une box du même réseau

L'adresse devient `http://` suivi de celle de l'ordinateur, par exemple `http://192.168.1.10:3000`. Le pare-feu doit laisser passer le port 3000. L'application accepte `http://` seulement dans la maison ; les pages web du site, elles, ne marchent alors que sur l'ordinateur lui-même.

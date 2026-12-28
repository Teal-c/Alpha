# Installer le site

Il faut une machine allumée en permanence avec Docker, un nom de domaine, et un proxy qui fournit le HTTPS : les navigateurs refusent le chiffrement sans lui.

Demander avant d'agir sur le serveur, et regarder d'abord ce qui y tourne : port 3000 libre, proxy déjà présent, réseau Docker de ce proxy.

## 1. Régler

Copier le dossier `site/` sur le serveur, puis, dans ce dossier :

```sh
cp .env.example .env
mkdir -p data
```

Dans `.env` :

| Réglage | Valeur |
|---|---|
| `ADMIN_EMAIL` | L'adresse du compte de la personne : lui seul ajoute les autres |
| `TRUST_PROXY_HOPS` | `1` avec un proxy, `2` si Cloudflare est devant lui |
| `RUN_UID`, `RUN_GID` | Résultat de `id -u` et `id -g`, pour le propriétaire de `data` |
| `TMDB_TOKEN` | Facultatif : notes, acteurs et bandes-annonces. La personne crée le jeton sur themoviedb.org et l'écrit elle-même |

Le proxy tourne dans Docker (Nginx Proxy Manager par exemple) : activer les lignes `PROXY_NETWORK` et `COMPOSE_FILE`, avec le nom de son réseau (`docker network ls`).

## 2. Lancer

```sh
docker compose up -d --build
docker compose ps
```

La construction lance aussi les essais du site : si l'un échoue, elle s'arrête, et c'est voulu. Le service doit être « healthy », et `curl -s http://127.0.0.1:3000/healthz` répondre `{"ok":true,"service":"alpha"}`.

## 3. Le proxy

Le nom de domaine en HTTPS, vers :

- `http://127.0.0.1:3000` si le proxy tourne sur la machine ;
- `http://alpha:3000` s'il tourne dans Docker, sur le réseau choisi.

Vérifier : `https://<le domaine>/healthz` donne la même réponse.

## 4. Le premier compte

À faire taper par la personne, sur le serveur, avec l'adresse de `ADMIN_EMAIL` :

```sh
read -rs mot && echo "$mot" | docker compose exec -T app node src/add_account.ts vous@exemple.org; unset mot
```

Elle se connecte sur son site : la page **Admin** ajoute les autres comptes. Personne ne s'inscrit seul.

## Mettre à jour, sauvegarder

- Mise à jour : sauvegarder `data/`, remplacer le reste du dossier, puis `docker compose up -d --build`.
- Sauvegarde : tout est dans `data/`. Arrêter le service le temps de la copie (`docker compose stop`, puis `docker compose start`).

## Pannes connues

| Ce qu'on voit | Cause |
|---|---|
| Le service redémarre en boucle, « unable to open database file » | `data/` n'appartient pas à `RUN_UID` |
| 502 devant le site | Le proxy n'est pas sur le même réseau Docker, ou vise la mauvaise adresse |
| La page s'affiche, la connexion échoue | Pas de HTTPS |
| « port is already allocated » | Changer `LISTEN` dans `.env` |

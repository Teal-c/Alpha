# Alpha

Lecteur de chaînes en direct, de films et de séries pour Windows, Linux et Android, avec le site qui garde les comptes. Chacun installe **son** site et construit **son** application : il n'existe ni site commun, ni application toute prête.

## Au premier message

1. Lancer `bash .claude/skills/demarrer/etat.sh` : lecture seule, une seconde. Il dit ce qui est installé et ce qui est déjà fait.
2. Si le site ou l'application reste à faire et que la personne n'a pas demandé autre chose de précis, suivre le skill `demarrer` : il l'accompagne pas à pas, de l'essai sur son ordinateur jusqu'à l'application donnée à ses proches.
3. Si elle a demandé autre chose, y répondre, et signaler `/demarrer` en une ligne seulement si rien n'est encore installé.

## Où sont les choses

| Dossier | Rôle |
|---|---|
| `site/` | Comptes, synchronisation, pages web, téléchargements. Node, sans dépendance ; `site/src` (TypeScript lancé tel quel), `site/web` |
| `app/lib/core/` | Sources, guide, stockage, synchronisation. Ne dépend jamais de l'interface |
| `app/lib/playback/`, `app/lib/ui/` | Lecture ; interface (télécommande, clavier, souris, doigt) |
| `scripts/` | Construire, signer, publier, essayer. Toujours par `bash scripts/…`, dans Git Bash sous Windows |
| `installateur/`, `flatpak/` | Paquets pour Windows et Linux |
| `cles/`, `outils/`, `publication.conf`, `site/.env`, `site/data/` | Propres à chacun, hors de git |

Le `README.md` explique tout le reste.

## Règles

- **Clés (`cles/`)** : ne jamais les lire, les afficher, les envoyer, les remplacer ni les mettre dans git. Sans elles, les applications déjà données ne se mettent plus à jour : rappeler de les sauvegarder.
- **Mots de passe** : ne jamais en demander un dans la conversation. La personne le tape elle-même, dans son terminal. Un mot de passe de compte oublié ne se récupère pas.
- **Adresses des sources Xtream** : elles contiennent un mot de passe. Jamais dans un journal, un message d'erreur, une capture ni git.
- **Demander avant** d'installer un logiciel, d'agir sur un serveur, de publier une version ou d'effacer des données.
- **Aucune chaîne n'est fournie.** Ne pas chercher ni proposer d'abonnement ou de liste ; pour essayer, `node scripts/faux-serveur.mjs` (http://127.0.0.1:8090, `demo` / `demo`).
- **Le chiffrement est le même des deux côtés** : `app/lib/core/sync/vault.dart` et `site/web/vault.js`. Changer l'un sans l'autre rend les comptes illisibles.
- **Licence GPL-3.0** : qui donne une version modifiée en donne aussi le code.
- Interface et documentation en français, code et commentaires en anglais.

## Vérifier un changement

```sh
bash scripts/flutter.sh analyze     # l'application, quelques secondes
bash scripts/flutter.sh test        # ses essais, une à deux minutes
cd site && npm test                 # le site, quelques secondes
bash scripts/essai.sh               # Windows : la vraie application, une dizaine de minutes
```

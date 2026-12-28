---
name: demarrer
description: Accompagne pas à pas l'installation du site Alpha et la construction de l'application Windows, Android ou Linux, puis sa publication. À utiliser quand quelqu'un vient de récupérer ce projet, ou dit « installe », « comment on démarre », « crée l'application », « fais-moi l'APK », « mets le site en ligne », « publie une version ».
---

# Démarrer avec Alpha

But : que la personne ait **son site** et **son application**, même sans être informaticienne. Parler simplement, une étape à la fois, et faire soi-même tout ce qui peut l'être.

## 1. Voir où on en est

```sh
bash .claude/skills/demarrer/etat.sh
```

Reprendre à la première étape qui manque. Ne pas refaire ce qui est fait.

## 2. Demander ce qu'elle veut

Une seule question, avec ces choix :

- **Essayer sur cet ordinateur** (conseillé pour commencer) : ni serveur, ni nom de domaine, ni clé. Suivre [essayer.md](essayer.md).
- **Installer son site** sur un serveur, pour tous ses appareils : [site.md](site.md).
- **Créer les applications** à installer ou à donner : [application.md](application.md).
- **Tout** : dans cet ordre.

Puis, seulement si c'est utile : pour quels appareils (Windows, Android, Linux), et quelle adresse aura le site.

## 3. Avancer

- Annoncer **avant de commencer** ce qui manque, ce que cela pèse et ce que la personne devra faire elle-même. Visual Studio et le SDK Android sont de gros téléchargements : ne demander que ceux des appareils choisis.
- Demander l'accord avant chaque installation de logiciel. Prendre les outils sur leur site officiel, et vérifier le nom exact d'un paquet avant de l'installer.
- Laisser à la personne : les mots de passe, l'acceptation des licences, les droits d'administrateur, le nom de domaine.
- Après chaque étape, vérifier avec la commande donnée, et dire le résultat en une phrase.
- Lancer les constructions en arrière-plan, puis lire leur journal. La première est la plus longue.
- En cas d'échec, lire le message en entier avant de recommencer. Les pannes connues sont à la fin de chaque page.

## 4. Finir

Dire ce qui marche, ce qui n'a pas été essayé, et ce que la personne doit garder :

- le dossier `cles/`, à sauvegarder ailleurs ;
- le dossier des données du site (`site/data/`), à sauvegarder régulièrement ;
- son mot de passe, que personne ne peut retrouver.

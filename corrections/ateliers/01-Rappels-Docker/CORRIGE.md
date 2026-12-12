# Corrigé — Atelier 01 : Rappels Docker

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

Exercices repris des ateliers Docker de la formatrice (`C:\Traning\Docker` : commandes de base, publication de port, Dockerfile et couche du conteneur, volumes), avec un regard sécurité.

## Timing (50 min, en alternance avec le cours)

| Partie | Durée | Slides du cours juste avant |
| :--- | :---: | :--- |
| Étape 0 | 2 | plan « Docker : quatre allers-retours » |
| Ex. 1 lancer et lister | 12 | vocabulaire, processus isolé, architecture, Pas 1 |
| Ex. 2 publier un port | 8 | Pas 2 |
| Ex. 3 image et couches | 16 | Pas 3 à 6 |
| Ex. 4 volumes et mémoire | 12 | Pas 7, Pas 8, aide-mémoire |

## Trous à compléter (`___`)

Le stagiaire trouve chaque réponse sur la slide citée en commentaire. Ne donnez la solution qu'après lui avoir fait relire la slide.

| Exercice | Commande attendue | Slide |
| :--- | :--- | :--- |
| 1 | `docker run -d --name ping alpine:3.20 ping 127.0.0.1` | Pas 1 |
| 1 | `docker ps -a` | Pas 1 |
| 1 | `docker logs --tail 3 ping` | Pas 1 |
| 2 | `docker run -d --name web -p 8080:80 nginx:1.27-alpine` | Pas 2 |
| 2 | `docker run -d --name web -p 127.0.0.1:8080:80 nginx:1.27-alpine` | Pas 2 |
| 3 | `Dockerfile` : `FROM nginx:1.27-alpine`, `COPY index.html …`, `EXPOSE 80` (fichier complet dans `solutions/`) | Pas 3 |
| 3 | `docker build -t annonces:1.0 .` | Pas 4 |
| 3 | `docker history annonces:1.0` | Pas 4 |
| 3 | `docker diff web1` | Pas 6 |
| 4 | `docker run --rm -v donnees:/data alpine:3.20 sh -c 'echo bonjour > /data/hello.txt'` | Pas 7 |
| 4 | `docker run --name gourmand --memory 64m alpine:3.20 tail /dev/zero` | Pas 8 |
| 4 | `docker inspect gourmand \| grep OOMKilled` | Pas 8 |

Erreurs fréquentes : `-p 80:8080` (sens inversé : `curl localhost:8080` ne répond pas) ; oubli du point final de `docker build` (`requires 1 argument`) ; `-v /donnees:/data` (bind mount d'un dossier vide au lieu du volume nommé : `cat` ne trouve rien).

## Réponses

**Exercice 1**
1. `root`, l'UID 0 de la machine : sans *user namespace*, root dans le conteneur est root sur l'hôte.
2. Non. C'est un processus isolé (namespaces) et limité (cgroups) qui **partage le noyau** de la machine : une faille du noyau touche tous les conteneurs.

**Exercice 2**
1. Ne pas publier la base du tout (réseau Docker interne), ou au minimum `-p 127.0.0.1:5432:5432`.
2. Erreur `port is already allocated` : un port de la machine ne sert qu'à un conteneur.

**Exercice 3**
1. Oui : chaque instruction crée une couche ; le fichier reste dans la couche du `COPY`, le `RUN rm` ne fait que le masquer. Il se lit avec `docker save` ou `docker history`.
2. `--read-only` (système de fichiers en lecture seule), plus un `tmpfs` pour les dossiers temporaires.

**Exercice 4**
1. Tout membre du groupe `docker` (ou qui a `sudo`) : il peut monter `/` et lire ou modifier n'importe quel fichier. C'est l'équivalent de root.
2. À vérifier avec `docker inspect <conteneur> | grep '"Memory"'` (0 = aucune limite). En Kubernetes : `resources.limits.memory`.

## Résultats mesurés (k3s v1.37.3, Docker 29.10)

`"OOMKilled": true` ; `0.0.0.0:8080` puis `127.0.0.1:8080` ; `docker diff web1` : `C /usr/share/nginx/html/index.html`.

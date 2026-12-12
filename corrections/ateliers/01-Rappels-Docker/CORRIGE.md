# Corrigé — Atelier 01 : Rappels Docker

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

Exercices repris des ateliers Docker de la formatrice (`C:\Traning\Docker` : commandes de base, publication de port, Dockerfile et couche du conteneur, volumes), avec un regard sécurité.

## Timing (65 min)

| Partie | Durée |
| :--- | :---: |
| Étape 0 | 2 |
| Ex. 1 lancer et lister | 15 |
| Ex. 2 publier un port | 10 |
| Ex. 3 image et couches | 20 |
| Ex. 4 volumes et mémoire | 15 |
| Questions, marge | 3 |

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

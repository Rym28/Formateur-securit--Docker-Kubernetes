# Corrigé, atelier 04 : Durcir l'image et l'exécution des conteneurs Docker

> **Confidentiel formateur.** Durée : 70 min. Module 2, objectifs 1 et 2.

## Timing et animation

| Séquence | Durée | À surveiller |
| :--- | :---: | :--- |
| Étape 0 | 3 min | `cp -r` refait sur un dossier existant crée `~/atelier04/starter` : passer par « Repartez de zéro » |
| Exercice 1 | 17 min | `python:3` pèse environ 1 Go : le tirer la veille ou pendant l'apport (`docker pull python:3`) |
| Exercice 2 | 22 min | laisser chercher 10 min avant de renvoyer à l'annexe |
| Exercice 3 | 20 min | moment fort : l'attaque par le socket. L'attaque `--privileged` est facultative |
| Exercice 4 | 8 min | peut se faire en démonstration si le retard dépasse 10 min |

## Exercice 1

**Étape 2**

1. Non aux deux. `hadolint` vérifie l'écriture du Dockerfile ; il ne signale pas un `USER` absent (DL3002 ne réagit qu'à un `USER root` explicite en dernier), ni un secret dans `ENV` (c'est BuildKit qui avertit, avec `SecretsUsedInArgOrEnv`). Un contrôle unique laisse des trous : il faut combiner lecture du Dockerfile, scan de l'image et admission dans le cluster.
2. De l'image de base : paquets Debian, compilateurs, bibliothèques de développement. L'application n'apporte que Flask, gunicorn et leurs dépendances.

**Étape 4**

1. Les couches sont en lecture seule et empilées : `rm` ajoute un marqueur `.wh.` et ne modifie pas la couche du `COPY`. Peuvent refaire la manipulation : toute personne ayant accès en lecture au registre (tout Internet si le dépôt est public), les membres du groupe `docker` et chaque nœud qui a tiré l'image.
2. Non. L'ancienne image reste dans le registre, dans les caches et chez ceux qui l'ont tirée. Il faut **révoquer et remplacer** le secret d'abord, puis corriger la construction, supprimer les anciens tags et vérifier les journaux d'utilisation du secret.

## Exercice 2

`.dockerignore` et Dockerfile : voir l'annexe de l'énoncé. Réponses aux trous : `python:3.13-alpine3.22` (deux fois), `jeton`, puis :

```dockerfile
COPY --from=build /opt/venv /opt/venv
COPY app.py .
USER 10001:10001
```

Questions :

1. Oui, en défense en profondeur : il évite d'envoyer les secrets et les gros fichiers au daemon (parfois distant), et protège le jour où quelqu'un remet `COPY . .`.
2. Au lancement : fichier monté en lecture seule et désigné par `API_KEY_FILE`, ou à défaut `-e` / `--env-file`. Dans Kubernetes : un Secret monté en volume.
3. Il vérifie que le processus répond réellement, sans dépendre de la publication du port ni du réseau de l'hôte.

**Erreurs fréquentes**

| Symptôme | Cause |
| :--- | :--- |
| `secret jeton: not found` | `--secret` oublié, ou `id` différent dans la commande et le Dockerfile |
| `exec: "gunicorn": not found` | `/opt/venv` non copié |
| `USER app` au lieu de `10001:10001` | fonctionne avec Docker, mais Kubernetes ne peut pas vérifier `runAsNonRoot` sur un nom |

**Pourquoi `apk upgrade` ?** Le 11/12/2026, `python:3.13-alpine3.22` sans cette ligne gardait 20 failles HIGH corrigeables ; avec elle, 0. Une image minimale et épinglée n'est pas une image à jour : bonne transition vers l'atelier 13.

## Exercice 3

**Étape 3**

L'écriture dans `/app/app.py` répond `Permission denied` (fichier de root), et non `Read-only file system` : pour voir l'effet de `--read-only`, refaire le test avec `docker exec -u 0`.

1. `noexec` empêche d'exécuter un binaire déposé dans `/tmp`, seul dossier inscriptible : il casse le schéma « télécharger puis lancer ». Limite à dire : un script passé à un interpréteur présent (`sh /tmp/x`, `python /tmp/x`) s'exécute encore.
2. `--cap-add NET_BIND_SERVICE`, et seulement elle : elle n'autorise que l'écoute sous 1024. Deux nuances : Docker règle `net.ipv4.ip_unprivileged_port_start=0` dans les réseaux de conteneurs, si bien qu'elle est souvent inutile ; et le plus simple reste d'écouter sur 8443 et de publier `-p 443:8443`.
3. `-e` apparaît dans `docker inspect` (et dans `/proc/1/environ`). Le fichier monté : seul son **chemin** apparaît. Peuvent lancer `docker inspect` : root et tout membre du groupe `docker`.

**Étape 4**

1. `--group-add <GID du groupe docker>` (ou `--user 0`). Le blocage tient donc à une permission Unix, pas à une isolation : la seule protection est de ne pas monter le socket. Un montage `:ro` ne protège pas non plus, il n'empêche pas d'envoyer des requêtes.
2. Tout : le groupe `docker` équivaut à root sur l'hôte, sans mot de passe ni trace `sudo`. Sur `lab`, `ubuntu` est de toute façon `sudo` sans mot de passe.

## Exercice 4 : pièges

* **Premier redémarrage :** `live-restore` n'était pas actif dans le daemon en cours. L'énoncé fait donc `reload`, puis `restart`. Le changement de `icc` touche aussi le réseau `bridge` : il est possible que `app-durcie` soit arrêté ou perde son réseau. D'où le `docker start` suivi d'un second redémarrage. Si le port 8081 ne répond plus, recréer le conteneur.
* `icc: false` ne concerne que le réseau `bridge` par défaut : les réseaux créés par Compose ne sont pas touchés.
* `daemon.json` invalide : Docker ne démarre plus. `sudo journalctl -u docker -n 20`, puis restaurer `daemon.json.avant-atelier04`.

## Critères d'évaluation

| Acquis | Indicateur |
| :--- | :--- |
| Comprend les couches | explique pourquoi `rm` ne protège pas et parle de **révoquer** le secret |
| Écrit un Dockerfile durci | multi-stage, base épinglée, `USER` numérique, secret monté |
| Justifie les options d'exécution | associe au moins 5 options à un risque |
| Mesure le risque du daemon | dit que socket Docker = root sur l'hôte |

# Corrigé — Atelier 01 : Rappels Docker par la pratique

> Confidentiel formateur.

## Timing (60 min)

Étape 0 : 2 · Ex. 1 : 12 · Ex. 2 : 7 · Ex. 3 : 10 · Ex. 4 : 17 · Ex. 5 : 10 · nettoyage : 2. Durées estimées, non mesurées.

Trois manipulations sont facultatives : `--pids-limit`, propriétaire de `/preuve-root`, volume `notes`. **À 45 min, passez à l'exercice 5** quel que soit l'avancement : c'est le plus utile pour leurs serveurs.

## Exercice 1

1. Le namespace **`pid`** : il a sa propre numérotation. Le même processus a donc deux PID.
2. Le noyau est **partagé** : une faille du noyau de `lab` est exploitable depuis n'importe quel conteneur et touche tout l'hôte. Reconstruire les images ne corrige rien : il faut mettre à jour et redémarrer **l'hôte**.
3. **root (UID 0)**. Si le processus sort de son isolation (faille de `runc`, volume de l'hôte monté), il est root sur la machine.

## Exercice 2

1. `max` : aucune limite. Une fuite mémoire ou un mineur consomme toute la mémoire ; le noyau finit par tuer des processus de l'hôte, peut-être k3s ou la base. Un seul conteneur fait tomber le reste.
2. Le signal 9, **SIGKILL**. Dans Kubernetes : `kubectl describe pod`, *Last State: Terminated, Reason: OOMKilled, Exit Code: 137*.

## Exercice 3

1. Pour les opérations privilégiées, ce sont les **capabilities**. L'UID compte quand même : un root sans capability reste **propriétaire** des fichiers de root et peut les modifier. D'où les deux mesures ensemble : non-root **et** `drop ALL`.
2. Toutes les capabilities, plus de filtre seccomp ni de profil AppArmor, et l'accès aux périphériques de l'hôte : en pratique, root sur l'hôte. Équivalent : `securityContext.privileged: true`. À répondre à l'éditeur : « de quelles capabilities précises avez-vous besoin ? »

## Exercice 4

Dockerfile : `FROM nginx:1.27-alpine` · `COPY index.html /usr/share/nginx/html/index.html` · `EXPOSE 80`.

**Étape 2**
1. Ce qui change rarement va en premier. Dans l'ordre inverse, chaque modification de la page invaliderait aussi la couche `apk add`, réexécutée à chaque fois.
2. **Non** : ni l'instruction ni ce qui précède n'ont changé, la couche reste en cache. Il faut `docker build --pull --no-cache`, à intervalle régulier dans la CI, et un scan pour savoir quand c'est nécessaire.
3. Non. Il aide l'attaquant à télécharger ses outils, exfiltrer des données et explorer le réseau interne. (L'image Alpine garde `wget` via BusyBox : retirer `curl` réduit la surface, sans la supprimer.)

**Étape 4**
1. Le tag donne la **nouvelle** image ; le digest redonne exactement **l'ancienne**.
2. Le **digest**, s'il a été relevé avant la compromission. Contrepartie : les correctifs n'arrivent plus seuls, il faut mettre à jour le digest (Renovate, par exemple).

## Exercice 5

1. Refuser : le groupe `docker` **équivaut à root**, sans mot de passe ni trace dans le journal de `sudo`. Alternatives : règle `sudo` limitée à un script précis, Docker *rootless*, ou construction dans la CI.
2. **Oui**, si rien ne filtre en amont. Docker redirige le paquet (DNAT) : il passe par FORWARD, pas par INPUT où ufw refuse les connexions. Correct : ne rien publier et utiliser un réseau Docker, ou `-p 127.0.0.1:5432:5432` ; à défaut, la chaîne `DOCKER-USER` ou un pare-feu en amont.

## Pièges fréquents

- **`$PID` vide** : nouveau terminal, ou conteneur `isole` terminé (il ne vit qu'une heure). Relancez-le.
- **Affichage de `docker images`** : le tableau a changé avec Docker 29 (`DISK USAGE`, `CONTENT SIZE`).
- **`docker history`** montre une ligne par instruction, y compris les métadonnées de 0 octet : toutes les lignes ne sont pas des couches de fichiers.
- **La règle iptables n'apparaît pas** : vérifiez que Docker n'utilise pas nftables (`docker info`) ; le principe reste le même.
- **N'activez pas ufw sur `lab`** pour prouver le contournement : risque de couper SSH et le réseau de k3s.
- Ne lancez jamais `tail /dev/zero` sans `--memory`.

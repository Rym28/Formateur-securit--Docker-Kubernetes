# Corrigé — Atelier 01 : Rappels Docker

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Dockerfile complet : `solutions/`.

**Timing (50 min, en alternance avec le cours)** : étape 0 : 2 · ex. 1 : 12 · ex. 2 : 8 · ex. 3 : 16 · ex. 4 : 12.

---

## Exercice 1 : lancer et lister

### Corrigé étape par étape

#### a) Comprendre qu'un conteneur vit le temps de sa commande : en lancer un qui s'arrête tout de suite, un autre qui tourne en arrière-plan, puis les lister et lire leur journal.

```bash
docker run alpine:3.20 echo hello
docker run -d --name ping alpine:3.20 ping 127.0.0.1
docker ps
docker ps -a
docker logs --tail 3 ping
```

Trous complétés : `docker run -d --name ping alpine:3.20 ping 127.0.0.1` ; `docker ps -a` ; `docker logs --tail 3 ping`

#### b) Prouver qu'un conteneur est un simple processus de la machine, visible avec `ps` comme n'importe quel programme.

```bash
docker exec ping id
docker top ping
ps aux | grep "ping 127"
```

#### c) Arrêter et supprimer le conteneur.

```bash
docker stop ping
docker rm ping
```

Résultat : `uid=0(root)` ; `docker top` et `ps aux` affichent **le même PID** sous `root`.

Réponses :
1. **root**, l'UID 0 de la machine : même PID sous root dans `docker top` et `ps aux`. L'image n'a pas de `USER`.
   > *À dire :* « Regardez le numéro : c'est le même dans Docker et dans la liste de la machine. Ce n'est pas un ordinateur à part, c'est un programme de `lab`, et il tourne avec les pleins pouvoirs. Si quelqu'un s'en échappe, il est administrateur de toute la machine. »
2. **Non**. C'est un processus de la machine, isolé (namespaces) et limité (cgroups), qui **partage le noyau** : une faille du noyau touche tous les conteneurs.
   > *À dire :* « Une machine virtuelle, c'est une maison à part, avec sa propre chaudière. Un conteneur, c'est une pièce fermée à clé dans la même maison : les cloisons protègent, mais les fondations, le noyau, sont communes. »

Pièges : la ligne `ubuntu … grep ping 127` est le `grep` lui-même ; sans « 127 », une ligne Traefik apparaît (`--ping=true`).

---

## Exercice 2 : publier un port

### Corrigé étape par étape

#### a) Rendre un serveur Nginx joignable par le port 8080 de la machine, puis découvrir sur quelles adresses ce port est ouvert.

```bash
docker run -d --name web -p 8080:80 nginx:1.27-alpine
curl -s localhost:8080 | grep title
ss -tln | grep 8080
```

Trous complétés : `docker run -d --name web -p 8080:80 nginx:1.27-alpine`

#### b) Publier le même serveur pour la machine elle-même seulement, sans l'exposer au réseau.

```bash
docker rm -f web
docker run -d --name web -p 127.0.0.1:8080:80 nginx:1.27-alpine
ss -tln | grep 8080
```

Trous complétés : `docker run -d --name web -p 127.0.0.1:8080:80 nginx:1.27-alpine`

Résultat : `0.0.0.0:8080`, puis `127.0.0.1:8080`.

Réponses :
1. Ne pas publier la base du tout, ou au minimum `-p 127.0.0.1:5432:5432`.
   > *À dire :* « Sans adresse, Docker ouvre le port sur toutes les cartes réseau, y compris celle qui donne sur Internet, et il passe devant le pare-feu. Une base de données ne doit être joignable que par l'application, jamais par le monde entier. »
2. Erreur `port is already allocated` : un port de la machine ne sert qu'à un conteneur.
   > *À dire :* « Un port de la machine, c'est une seule porte : un seul conteneur peut s'y brancher. Pour en lancer deux, on change le port de gauche, celui de la machine. »

Piège : `-p 80:8080` (sens inversé) : `curl localhost:8080` ne répond pas.

---

## Exercice 3 : image et couches

### Corrigé étape par étape

#### a) Relier chaque instruction d'un Dockerfile à une couche de l'image construite.

Fichier complet (`solutions/Dockerfile`) :

```dockerfile
# Atelier 01 : image « annonces » du Campus (page statique servie par Nginx)

# Image de base : Nginx 1.27 sur Alpine Linux (tag précis, jamais latest)
FROM nginx:1.27-alpine

# Outil de diagnostic ajouté par l'équipe (change rarement : placé avant le contenu)
RUN apk add --no-cache curl

# Page d'accueil : copiée là où Nginx sert ses pages
COPY index.html /usr/share/nginx/html/index.html

# Port d'écoute de Nginx dans le conteneur (documentation)
EXPOSE 80
```

Trous complétés : `FROM nginx:1.27-alpine` ; `COPY index.html /usr/share/nginx/html/index.html` ; `EXPOSE 80`

```dockerfile
FROM nginx:1.27-alpine
RUN apk add --no-cache curl
COPY index.html /usr/share/nginx/html/index.html
EXPOSE 80
```

Trous complétés : `FROM nginx:1.27-alpine` ; `COPY index.html /usr/share/nginx/html/index.html` ; `EXPOSE 80`

```bash
micro Dockerfile
grep -c '???' Dockerfile
docker build -t annonces:1.0 .
docker history annonces:1.0
```

Trous complétés : `docker build -t annonces:1.0 .` ; `docker history annonces:1.0`

#### b) Montrer que deux conteneurs d'une même image ont chacun leur couche d'écriture : ce qu'on modifie dans l'un ne touche ni l'autre, ni l'image.

```bash
docker run -d --name web1 annonces:1.0
docker run -d --name web2 annonces:1.0
docker exec web1 sh -c 'echo "Site pirate" > /usr/share/nginx/html/index.html'
docker exec web1 curl -s localhost
docker exec web2 curl -s localhost | grep h1
docker diff web1 | grep html
docker diff web2 | grep html
```

Trous complétés : `docker diff web1 | grep html` ; `docker diff web2 | grep html`

```dockerfile
    COPY mot-de-passe.txt /app/
    RUN rm /app/mot-de-passe.txt
```

Résultat : `Site pirate` pour web1, le titre d'origine pour web2 ; `C /usr/share/nginx/html/index.html` pour web1, **rien** pour web2.

Réponses :
1. **Non, il n'a pas disparu** : le `COPY` crée une couche qui contient le fichier ; le `RUN rm` crée une couche **de plus**, qui le cache seulement. Le fichier reste dans la couche du `COPY` : quiconque a l'image peut ouvrir cette couche à part et y relire le fichier. C'est ce que fait le script `chercher-jeton.sh` à l'atelier 04. Ce qu'il faut faire : ne jamais copier un secret dans une image (secret de build, ou fichier monté à l'exécution : Atelier 04).
   > *À dire :* « Une image, c'est un mille-feuille : chaque ligne du Dockerfile ajoute une feuille, et on n'en retire jamais. Supprimer un fichier, c'est poser une feuille par-dessus qui le cache ; le fichier est toujours dessous. Un mot de passe copié dans une image est donc publié avec elle. »
2. Laisser d'abord les stagiaires proposer (droits du fichier, utilisateur non root…). Si personne ne trouve : `docker run --read-only`, avec un `tmpfs` pour les dossiers temporaires. Annoncer qu'on le mettra en pratique à l'Atelier 04.
   > *À dire :* « Ce qui ne peut pas être écrit ne peut pas être piégé : avec un système de fichiers en lecture seule, l'attaquant ne peut ni modifier la page, ni déposer un outil. On garde juste un petit espace en mémoire pour les fichiers temporaires. »

Piège : oubli du point final de `docker build` (`requires 1 argument`).

---

## Exercice 4 : volumes et mémoire

### Corrigé étape par étape

#### a) Comprendre la persistance des données : un conteneur est jetable, mais un fichier écrit dans un volume survit au conteneur qui l'a écrit.

```bash
docker volume create donnees
docker run --rm -v donnees:/data alpine:3.20 sh -c 'echo bonjour > /data/hello.txt'
docker run --rm -v donnees:/data alpine:3.20 cat /data/hello.txt
```

Trous complétés : `docker run --rm -v donnees:/data alpine:3.20 sh -c 'echo bonjour > /data/hello.txt'`

#### b) Mesurer le danger d'un montage d'un dossier de la machine : lire, sans `sudo`, le fichier des mots de passe, réservé à root.

```bash
head -1 /etc/shadow
docker run --rm -v /etc:/hote alpine:3.20 head -1 /hote/shadow
```

#### c) Limiter un conteneur à 64 Mo de mémoire, et constater que le noyau l'arrête quand il en demande plus, sans que la machine en souffre.

```bash
docker run --name gourmand --memory 64m alpine:3.20 tail /dev/zero
docker inspect gourmand | grep OOMKilled
```

Trous complétés : `docker run --name gourmand --memory 64m alpine:3.20 tail /dev/zero`

Résultat : `bonjour` ; `Permission denied`, puis la 1re ligne du fichier des mots de passe (`root:*:…`) ; `"OOMKilled": true`.

Réponses :
1. Tout membre du groupe `docker` (ou qui a `sudo`) : il monte n'importe quel dossier de la machine et lit tout. C'est l'équivalent de root.
   > *À dire :* « Vous venez de lire le fichier des mots de passe de la machine, sans `sudo`, juste avec `docker run`. Donner à quelqu'un le droit d'utiliser Docker, c'est lui donner les clés de la machine : la liste des membres du groupe `docker` est une liste d'administrateurs. »
2. À vérifier : `docker inspect <conteneur> | grep '"Memory"'` (0 = aucune limite). En Kubernetes : `resources.limits.memory`.
   > *À dire :* « Sans limite, un seul conteneur piraté, par exemple un mineur de cryptomonnaie, peut prendre toute la mémoire et faire tomber tous les autres services. La limite, c'est un fusible : le conteneur gourmand saute, la machine tient. »

Piège : `-v /donnees:/data` (dossier de la machine au lieu du volume nommé) : `cat` ne trouve rien.

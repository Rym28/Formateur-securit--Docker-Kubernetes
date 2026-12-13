# Énoncé corrigé — Atelier 01 : Rappels Docker par la pratique

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Lancer, lister et arrêter** des conteneurs avec les commandes de base.
* **Publier** un port, et voir sur quelle adresse il écoute.
* **Construire** une image et relier ses couches au Dockerfile.
* **Conserver** des données avec un volume, et **limiter** la mémoire d'un conteneur.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Les commandes sont données, **sauf quelques trous `___`** à compléter. Le commentaire `#` au-dessus de la commande dit ce qu'elle doit faire.
* Dans le Dockerfile, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Le **Résultat attendu** vous dit si votre commande est juste. Bloqué ? Ouvrez l'indice, relisez le cours, puis demandez au formateur.
* Répondez enfin aux questions.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/01-Rappels-Docker/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

L'équipe de l'Université Horizon utilise Docker, mais l'a appris seule. Avant de sécuriser quoi que ce soit, elle refait le tour des **commandes de base**, avec un regard sécurité.

| Notion | En une phrase | Le réflexe sécurité |
| :--- | :--- | :--- |
| **conteneur** | un processus de la machine, isolé | il partage le noyau de l'hôte : ce n'est pas une VM |
| **port publié** | `-p` ouvre un port de la machine vers le conteneur | par défaut, sur **toutes** les adresses |
| **image** | un empilement de couches en lecture seule | ce qui entre dans une couche y reste |
| **volume** | un dossier qui survit au conteneur | monter `/` de l'hôte donne tout l'hôte |

---

## Étape 0 : Préparer le dossier

**Objectif :** vérifier que Docker répond et préparer le dossier de l'atelier.

**Terminal `lab`**

```bash
# Affiche la version de Docker (le client et le serveur doivent répondre) (`--format` : n'affiche que le champ demandé)
docker version --format '{{.Server.Version}}'

# Copie les fichiers de l'atelier dans ~/atelier01 (`-r` : copie le dossier et tout son contenu)
cp -r ~/formation/ateliers/01-Rappels-Docker/starter ~/atelier01

# Se place dans ce dossier
cd ~/atelier01

# Liste son contenu
ls
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

un numéro de version (`29.x.x`), puis `Dockerfile  index.html`.

</div>

---

## Exercice 1 : Lancer et lister des conteneurs

**a) Objectif :** comprendre qu'un conteneur vit le temps de sa commande : en lancer un qui s'arrête tout de suite, un autre qui tourne en arrière-plan, puis les lister et lire leur journal.

**Terminal `lab`**

```bash
# Lance un conteneur alpine qui affiche « hello » puis s'arrête
docker run alpine:3.20 echo hello

# À compléter : lance EN ARRIÈRE-PLAN un conteneur nommé « ping » qui pingue sa propre adresse en boucle (`--name` : donne un nom au conteneur)
docker run -d --name ping alpine:3.20 ping 127.0.0.1

# Liste les conteneurs en cours d'exécution
docker ps

# À compléter : liste TOUS les conteneurs, y compris ceux qui sont arrêtés
docker ps -a

# À compléter : affiche les 3 dernières lignes du journal du conteneur « ping »
docker logs --tail 3 ping
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Sans option, `docker run` garde votre terminal attaché au conteneur. Une option d'**une lettre** le détache et le laisse tourner en arrière-plan.
* `docker ps` ne montre que les conteneurs qui tournent. Une option d'une lettre, l'initiale de *all* (tous), montre aussi les arrêtés.
* Pour ne lire que la **fin** d'un journal, l'option porte le même nom que la commande Linux qui affiche la fin d'un fichier (`t…`), avec deux tirets devant, puis le nombre de lignes.

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
hello
CONTAINER ID   IMAGE         COMMAND            STATUS         NAMES
3f2a…          alpine:3.20   "ping 127.0.0.1"   Up 2 seconds   ping
…              alpine:3.20   "echo hello"       Exited (0)     …
64 bytes from 127.0.0.1: seq=4 ttl=64 time=0.051 ms
```

</details>

**b) Objectif :** prouver qu'un conteneur est un simple processus de la machine, visible avec `ps` comme n'importe quel programme.

Trois points de vue sur le **même** processus, `ping 127.0.0.1` : depuis l'intérieur du conteneur, depuis Docker, puis depuis la machine.

**Terminal `lab`**

```bash
# 1. Dans le conteneur : quel utilisateur suis-je ? (uid=0 veut dire root)
docker exec ping id

# 2. Vu par Docker : les processus du conteneur, et leur utilisateur (colonne UID)
docker top ping

# 3. Vu par la machine : le même processus, parmi tous les processus de la machine
ps aux | grep "ping 127"
```

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
uid=0(root) gid=0(root) groups=0(root),…

UID      PID      PPID     C    STIME    TTY    TIME       CMD
root     38866    38841    1    17:49    ?      00:00:00   ping 127.0.0.1

root       38866  1.7  0.0   1620   888 ?        Ss   17:49   0:00 ping 127.0.0.1
ubuntu     38933  0.0  0.0   7088  2236 ?        S    17:49   0:00 grep ping 127
```

| Commande | Ce qu'il faut lire | Ce que ça prouve |
| :--- | :--- | :--- |
| `docker exec ping id` | `uid=0(root)` | dans le conteneur, le processus est **root** |
| `docker top ping` | colonne `UID` : `root`, colonne `PID` : `38866` | Docker voit le même utilisateur, et donne le **numéro du processus sur la machine** |
| `ps aux \| grep "ping 127"` | 1re colonne : `root`, 2e colonne : le **même numéro** `38866` | la machine voit ce processus comme n'importe quel programme : **c'est le même**, et il tourne en root |

La seconde ligne de `ps aux` (`ubuntu … grep ping 127`) est la commande `grep` elle-même : elle contient le texte cherché. Ignorez-la.

</details>

![Terminal lab : docker exec, docker top et ps aux montrent le même processus ping, lancé en root](images/atelier01-01-conteneur-processus.png)

**c) Objectif :** arrêter et supprimer le conteneur.

**Terminal `lab`**

```bash
# Arrête le conteneur
docker stop ping

# Supprime le conteneur arrêté
docker rm ping
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sous quel utilisateur le processus du conteneur tourne-t-il, vu de la machine ?
2. Un conteneur est-il une machine virtuelle ? Qu'est-ce qu'il partage avec la machine ?

</div>

---

## Exercice 2 : Publier un port

**a) Objectif :** rendre un serveur Nginx joignable par le port 8080 de la machine, puis découvrir sur quelles adresses ce port est ouvert.

**Terminal `lab`**

```bash
# À compléter : lance Nginx et publie son port 80 sur le port 8080 de la machine
docker run -d --name web -p 8080:80 nginx:1.27-alpine

# Teste la page d'accueil (rien ? Nginx démarre encore : attendez 2 secondes et relancez)
curl -s localhost:8080 | grep title

# Montre l'adresse d'écoute du port 8080 (`ss -tln` : les ports TCP en écoute, en chiffres)
ss -tln | grep 8080
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `-p` se lit **de gauche à droite** : d'abord le port de la machine, puis celui du conteneur, séparés par deux-points.
* Ici, Nginx écoute sur le port 80 **dans** le conteneur ; vous voulez l'atteindre par le port 8080 **de la machine** (regardez la commande `curl` qui suit).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`<title>Welcome to nginx!</title>`, puis `0.0.0.0:8080` : le port écoute sur **toutes** les adresses de la machine.

</div>

**b) Objectif :** publier le même serveur pour la machine elle-même seulement, sans l'exposer au réseau.

**Terminal `lab`**

```bash
# Supprime le premier conteneur (`-f` : arrête le conteneur s'il tourne, puis le supprime)
docker rm -f web

# À compléter : relance Nginx, joignable seulement depuis lab, pas depuis le réseau
docker run -d --name web -p 127.0.0.1:8080:80 nginx:1.27-alpine

# Montre la nouvelle adresse d'écoute
ss -tln | grep 8080
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Devant les deux ports, on peut écrire l'**adresse d'écoute**. Sans elle, Docker écoute sur toutes les adresses (`0.0.0.0`).
* L'adresse qui désigne « la machine elle-même » est l'adresse de boucle locale, celle que l'on appelle aussi `localhost`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`127.0.0.1:8080` : seule la machine elle-même peut joindre le port.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sur un serveur exposé à Internet, quelle forme de `-p` choisissez-vous pour une base de données ?
2. Que se passe-t-il si vous lancez un second conteneur avec `-p 8080:80` ? (essayez)

</div>

---

## Exercice 3 : Construire une image et voir ses couches

**a) Objectif :** relier chaque instruction d'un Dockerfile à une couche de l'image construite.

| Ligne avec `???` | Ce qu'il faut écrire |
| :--- | :--- |
| `FROM ???` | l'image de base : Nginx en version **1.27**, sur **Alpine** (tag précis, jamais `latest`) ; c'est l'image de l'exercice 2 |
| `COPY ???` | le fichier de la page d'accueil, présent dans le dossier de l'atelier |
| `EXPOSE ???` | le port sur lequel Nginx écoute **dans** le conteneur |

**À faire :** ouvrez le `Dockerfile` dans `micro`. Il ressemble à ce squelette : remplacez chaque `???`.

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

**Terminal `lab`**

```bash
# Ouvre le Dockerfile : remplacez les trois ???, puis Ctrl+S et Ctrl+Q
micro Dockerfile

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' Dockerfile

# À compléter : construit l'image nommée « annonces:1.0 » à partir du dossier courant
docker build -t annonces:1.0 .

# À compléter : affiche les couches de l'image, de la plus récente à la plus ancienne
docker history annonces:1.0
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `docker build` : une option d'**une lettre** (pour *tag*) donne le nom et la version de l'image.
* Le dernier argument est le **dossier envoyé au build**. Le dossier courant s'écrit avec un seul caractère.
* `docker history` affiche l'image couche par couche (cours, « Pas 4 · Construire »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`docker history` montre en haut `COPY index.html`, puis `RUN apk add`, puis les couches de `nginx:1.27-alpine`.

</div>

**b) Objectif :** montrer que deux conteneurs d'une même image ont chacun leur **couche d'écriture** : ce qu'on modifie dans l'un ne touche ni l'autre, ni l'image.

**Terminal `lab`**

```bash
# Lance un premier conteneur de l'image
docker run -d --name web1 annonces:1.0

# Lance un second conteneur de la même image
docker run -d --name web2 annonces:1.0

# Un « attaquant » remplace la page de web1
docker exec web1 sh -c 'echo "Site pirate" > /usr/share/nginx/html/index.html'

# Ce que sert web1
docker exec web1 curl -s localhost

# Ce que sert web2 (le titre de la page)
docker exec web2 curl -s localhost | grep h1

# À compléter : liste les fichiers changés dans la couche d'écriture de web1, en ne gardant que ceux de la page web (html)
docker diff web1 | grep html

# La même question pour web2 : rien ne s'affiche, sa page n'a pas changé
docker diff web2 | grep html
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `docker diff` montre ce qui a changé dans la couche d'écriture d'un conteneur (cours, « Pas 6 · Entrer, comparer, inspecter »).
* Elle affiche `A` (ajouté), `C` (changé) ou `D` (supprimé) devant chaque fichier.

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Site pirate
  <h1>Université Horizon - Campus Summer Portal</h1>
C /usr/share/nginx/html
C /usr/share/nginx/html/index.html
```

La dernière commande (web2) n'affiche **rien**.

| Ce que vous voyez | Ce que ça veut dire |
| :--- | :--- |
| `Site pirate` pour web1, le titre d'origine pour web2 | seul web1 a été modifié |
| `C /usr/share/nginx/html/index.html` | `C` = **changé** : la page de web1 n'est plus celle de l'image (`A` = ajouté, `D` = supprimé) |
| `C /usr/share/nginx/html` | le dossier qui contient la page a changé, puisque la page a changé |
| rien pour web2 | web2 a sa **propre** couche d'écriture : la modification de web1 ne l'a pas touché, ni l'image |

Sans `grep html`, `docker diff` liste aussi des fichiers que Nginx écrit lui-même au démarrage (`/run/nginx.pid`, `/var/cache/nginx/…`) : ils apparaissent pour les deux conteneurs et ne concernent pas l'attaque.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un développeur écrit ces deux lignes dans un Dockerfile : la première copie un fichier de mot de passe dans l'image, la seconde l'efface.

    ```dockerfile
    COPY mot-de-passe.txt /app/
    RUN rm /app/mot-de-passe.txt
    ```

    Dans l'image construite, le mot de passe a-t-il vraiment disparu ? Aidez-vous de ce que `docker history` vous a montré : une ligne du Dockerfile, une couche.
2. Quel réglage aurait empêché la modification de la page de web1 ?

</div>

---

## Exercice 4 : Volumes et limite de mémoire

**a) Objectif :** comprendre la **persistance des données** : un conteneur est jetable, mais un fichier écrit dans un volume survit au conteneur qui l'a écrit.

**Terminal `lab`**

```bash
# Crée un volume nommé « donnees »
docker volume create donnees

# À compléter : un conteneur monte le volume « donnees » sur /data, y écrit un fichier, puis est supprimé (--rm)
docker run --rm -v donnees:/data alpine:3.20 sh -c 'echo bonjour > /data/hello.txt'

# Un AUTRE conteneur lit le fichier : il a survécu au premier
docker run --rm -v donnees:/data alpine:3.20 cat /data/hello.txt
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `-v NOM:CHEMIN` : à gauche, le **nom du volume** que vous venez de créer ; à droite, le **dossier** où il apparaît dans le conteneur.
* Ce dossier, c'est celui où la commande `echo` écrit son fichier.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`bonjour`.

</div>

**b) Objectif :** mesurer le danger d'un montage d'un dossier de la machine : lire, sans `sudo`, le fichier des mots de passe, réservé à root.

**Terminal `lab`**

```bash
# Vous, sans sudo : le fichier des mots de passe de la machine (/etc/shadow) vous est interdit
head -1 /etc/shadow

# Un conteneur monte le dossier /etc de la machine sur /hote, et lit la 1re ligne du même fichier
docker run --rm -v /etc:/hote alpine:3.20 head -1 /hote/shadow
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

```text
head: cannot open '/etc/shadow' for reading: Permission denied
root:*:20798:0:99999:7:::
```

`/etc/shadow` est le fichier où Linux range les **mots de passe** (chiffrés) de tous les comptes ; seul root peut le lire. `head -1` n'en affiche que la première ligne, celle du compte `root`. Le conteneur tourne en root : il lit pour vous ce que vous n'avez pas le droit de lire. Pouvoir lancer `docker run`, c'est donc être **root** sur la machine.

</div>

![Terminal lab : /etc/shadow refusé à l'utilisateur, lu par un conteneur qui monte /etc](images/atelier01-02-montage-etc-shadow.png)

**c) Objectif :** limiter un conteneur à 64 Mo de mémoire, et constater que le noyau l'arrête quand il en demande plus, sans que la machine en souffre.

**Terminal `lab`**

```bash
# À compléter : un programme qui consomme toute la mémoire, limité à 64 Mo
docker run --name gourmand --memory 64m alpine:3.20 tail /dev/zero

# Pourquoi s'est-il arrêté ? Cherche dans le détail du conteneur l'indicateur OOMKilled (« tué faute de mémoire »)
docker inspect gourmand | grep OOMKilled
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* L'option est `--memory` (cours, « Pas 8 · Limiter mémoire, CPU, processus »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`"OOMKilled": true` : le noyau a tué le conteneur (OOM = *out of memory*).

</div>

![Terminal lab : le conteneur limité à 64 Mo est arrêté par le noyau, OOMKilled true](images/atelier01-03-limite-memoire-oom.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qui, sur vos serveurs, peut lancer `docker run` ? Que peut-il lire ?
2. Vos conteneurs de production ont-ils une limite de mémoire ?

</div>

---

## À retenir

* Un conteneur est un **processus** de la machine : il partage son noyau.
* `-p 8080:80` publie sur **toutes** les adresses ; `-p 127.0.0.1:8080:80` sur la machine seulement.
* Une image est faite de **couches** : ce qui y entre y reste. Chaque conteneur a sa couche d'écriture.
* Un **volume** garde les données ; monter `/` de la machine donne tout. Pouvoir lancer Docker, c'est être **root**.
* `--memory` protège la machine d'un conteneur gourmand.

L'Atelier 02 fait le même tour pour Kubernetes.

---

## Critères de Validation (Checklist)

- [ ] Vous avez retrouvé le processus `ping 127.0.0.1` avec `ps`, sous root.
- [ ] Vous avez vu `0.0.0.0:8080`, puis `127.0.0.1:8080`.
- [ ] `docker diff web1` montre la page modifiée ; web2 sert toujours la page d'origine.
- [ ] Le fichier `hello.txt` a survécu à son conteneur.
- [ ] Le conteneur `gourmand` affiche `"OOMKilled": true`.

---

## Nettoyage

**Objectif :** remettre la machine propre : conteneurs, image, volume et dossier de l'atelier supprimés.

**Terminal `lab`**

```bash
# Supprime les conteneurs de l'atelier
docker rm -f web web1 web2 gourmand

# Supprime l'image construite
docker rmi annonces:1.0

# Supprime le volume
docker volume rm donnees

# Revient au dossier personnel et supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
cd ~
rm -rf ~/atelier01
```

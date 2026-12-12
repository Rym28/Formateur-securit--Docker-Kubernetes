# Atelier 01 : Rappels Docker par la pratique

### Objectifs Pédagogiques :
* **Lancer, lister et arrêter** des conteneurs avec les commandes de base.
* **Publier** un port, et voir sur quelle adresse il écoute.
* **Construire** une image et relier ses couches au Dockerfile.
* **Conserver** des données avec un volume, et **limiter** la mémoire d'un conteneur.

> Programme Dawan CYB102776-F : rappels demandés par les stagiaires, prérequis des modules 1 et 2 · Durée : 50 min, en alternance avec le cours (slides « Pas 1 » à « Pas 8 »)

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.

</div>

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

## Étape 0 : Préparer le dossier (2 min)

**Résumé :** vous vérifiez que Docker répond, puis vous copiez les fichiers de l'atelier.

**Terminal `lab`**

```bash
# Affiche la version de Docker (le client et le serveur doivent répondre)
docker version --format '{{.Server.Version}}'

# Copie les fichiers de l'atelier dans ~/atelier01
cp -r ~/formation/ateliers/01-Rappels-Docker/starter ~/atelier01

# Se place dans ce dossier
cd ~/atelier01

# Liste son contenu
ls
```

Résultat attendu : un numéro de version (`29.x.x`), puis `Dockerfile  index.html`.

---

## Exercice 1 : Lancer et lister des conteneurs (12 min)

**Résumé :** vous lancez un conteneur qui s'arrête tout de suite, puis un conteneur qui tourne en arrière-plan. Vous les listez, lisez leur journal, et retrouvez le second parmi les processus de la machine.

**Terminal `lab`**

```bash
# Lance un conteneur alpine qui affiche « hello » puis s'arrête
docker run alpine:3.20 echo hello

# Lance en arrière-plan (-d) un conteneur nommé « ping » qui pingue sa propre adresse en boucle
docker run -d --name ping alpine:3.20 ping 127.0.0.1

# Liste les conteneurs en cours d'exécution
docker ps

# Liste TOUS les conteneurs, y compris ceux qui sont arrêtés
docker ps -a

# Affiche les 3 dernières lignes du journal du conteneur « ping »
docker logs --tail 3 ping
```

**Résumé :** un conteneur est un processus de la machine. Vous le retrouvez avec `ps`, comme n'importe quel programme.

**Terminal `lab`**

```bash
# Cherche le processus « ping » parmi les processus de la machine
ps -ef | grep "ping 127"

# Arrête le conteneur
docker stop ping

# Supprime le conteneur arrêté
docker rm ping
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
hello
CONTAINER ID   IMAGE         COMMAND            STATUS         NAMES
3f2a…          alpine:3.20   "ping 127.0.0.1"   Up 2 seconds   ping
…              alpine:3.20   "echo hello"       Exited (0)     …
64 bytes from 127.0.0.1: seq=4 ttl=64 time=0.051 ms
root       4321  4300  0 10:02 ?   00:00:00 ping 127.0.0.1    ← vu depuis la machine, sous root
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sous quel utilisateur le processus du conteneur tourne-t-il, vu de la machine ?
2. Un conteneur est-il une machine virtuelle ? Qu'est-ce qu'il partage avec la machine ?

</div>

---

## Exercice 2 : Publier un port (8 min)

**Résumé :** vous publiez le port 80 d'un serveur Nginx sur le port 8080 de la machine, vous le testez, puis vous regardez sur quelle adresse il écoute.

**Terminal `lab`**

```bash
# Lance Nginx et publie son port 80 sur le port 8080 de la machine
docker run -d --name web -p 8080:80 nginx:1.27-alpine

# Teste la page d'accueil
curl -s localhost:8080 | grep title

# Montre l'adresse d'écoute du port 8080
sudo ss -tlnp | grep 8080
```

Résultat attendu : `<title>Welcome to nginx!</title>`, puis `0.0.0.0:8080` : le port écoute sur **toutes** les adresses de la machine.

**Résumé :** vous recommencez en limitant la publication à la machine elle-même (`127.0.0.1`).

**Terminal `lab`**

```bash
# Supprime le premier conteneur
docker rm -f web

# Relance Nginx, publié seulement sur 127.0.0.1
docker run -d --name web -p 127.0.0.1:8080:80 nginx:1.27-alpine

# Montre la nouvelle adresse d'écoute
sudo ss -tlnp | grep 8080
```

Résultat attendu : `127.0.0.1:8080` : seule la machine elle-même peut joindre le port.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sur un serveur exposé à Internet, quelle forme de `-p` choisissez-vous pour une base de données ?
2. Que se passe-t-il si vous lancez un second conteneur avec `-p 8080:80` ? (essayez)

</div>

---

## Exercice 3 : Construire une image et voir ses couches (16 min)

**Résumé :** vous lisez un Dockerfile de 4 instructions, vous construisez l'image, puis vous affichez ses couches.

**Terminal `lab`**

```bash
# Affiche le Dockerfile (chaque instruction est commentée)
cat Dockerfile

# Construit l'image « annonces:1.0 » à partir du dossier courant (.)
docker build -t annonces:1.0 .

# Affiche les couches de l'image, de la plus récente à la plus ancienne
docker history annonces:1.0
```

Résultat attendu : `docker history` montre en haut `COPY index.html`, puis `RUN apk add`, puis les couches de `nginx:1.27-alpine`.

**Résumé :** deux conteneurs de la même image ont chacun leur **couche d'écriture**. Vous modifiez la page du premier et regardez ce qui change.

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

# Les fichiers changés dans la couche d'écriture de web1 (C = modifié)
docker diff web1
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Site pirate
  <h1>Université Horizon - Campus Summer Portal</h1>
C /usr/share/nginx/html
C /usr/share/nginx/html/index.html
…
```

web2 n'est pas touché : chaque conteneur a sa propre couche d'écriture.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un mot de passe copié dans l'image puis supprimé par un `RUN rm` suivant est-il encore dans l'image ? Pourquoi ?
2. Quel réglage aurait empêché la modification de la page de web1 ? (indice : `--read-only`, vu à l'Atelier 04)

</div>

---

## Exercice 4 : Volumes et limite de mémoire (12 min)

**Résumé :** vous écrivez un fichier dans un volume, supprimez le conteneur, et retrouvez le fichier avec un nouveau conteneur.

**Terminal `lab`**

```bash
# Crée un volume nommé « donnees »
docker volume create donnees

# Un conteneur écrit un fichier dans le volume, puis s'arrête et est supprimé (--rm)
docker run --rm -v donnees:/data alpine:3.20 sh -c 'echo bonjour > /data/hello.txt'

# Un AUTRE conteneur lit le fichier : il a survécu au premier
docker run --rm -v donnees:/data alpine:3.20 cat /data/hello.txt
```

Résultat attendu : `bonjour`.

**Résumé :** monter un dossier de la machine (`-v /:/hote`) donne au conteneur l'accès à ce dossier. Sans `sudo`, vous lisez un fichier réservé à root.

**Terminal `lab`**

```bash
# Sans sudo : lecture refusée
head -1 /etc/shadow

# Un conteneur monte la racine de la machine et lit le même fichier
docker run --rm -v /:/hote alpine:3.20 head -1 /hote/etc/shadow
```

Résultat attendu : `Permission denied`, puis la première ligne du fichier. Utiliser Docker revient à être **root** sur la machine.

**Résumé :** un conteneur limité à 64 Mo de mémoire est arrêté par le noyau s'il en demande plus. La machine, elle, ne souffre pas.

**Terminal `lab`**

```bash
# Un programme qui consomme toute la mémoire, limité à 64 Mo
docker run --name gourmand --memory 64m alpine:3.20 tail /dev/zero

# Pourquoi s'est-il arrêté ? (cherchez OOMKilled)
docker inspect gourmand | grep OOMKilled
```

Résultat attendu : `"OOMKilled": true` : le noyau a tué le conteneur (OOM = *out of memory*).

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

- [ ] Vous avez retrouvé le processus `ping 127.0.0.1` dans `ps -ef`.
- [ ] Vous avez vu `0.0.0.0:8080`, puis `127.0.0.1:8080`.
- [ ] `docker diff web1` montre la page modifiée ; web2 sert toujours la page d'origine.
- [ ] Le fichier `hello.txt` a survécu à son conteneur.
- [ ] Le conteneur `gourmand` affiche `"OOMKilled": true`.

---

## Nettoyage

**Résumé :** vous supprimez les conteneurs, l'image, le volume et le dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime les conteneurs de l'atelier
docker rm -f web web1 web2 gourmand

# Supprime l'image construite
docker rmi annonces:1.0

# Supprime le volume
docker volume rm donnees

# Revient au dossier personnel et supprime le dossier de l'atelier
cd ~
rm -rf ~/atelier01
```

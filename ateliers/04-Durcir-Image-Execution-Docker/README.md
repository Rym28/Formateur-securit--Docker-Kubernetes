# Atelier 04 : Durcir l'image et l'exécution des conteneurs Docker

### Objectifs Pédagogiques :
* **Mesurer** la surface d'attaque d'une image (taille, vulnérabilités, utilisateur, secrets) avec `hadolint`, `trivy`, `docker history` et `docker inspect`, et **retrouver** un secret « supprimé » dans une couche.
* **Réécrire** un Dockerfile non sécurisé : image minimale épinglée, multi-stage, utilisateur non root, `.dockerignore`, secret de build BuildKit, `HEALTHCHECK`.
* **Durcir** l'exécution d'un conteneur avec les options de `docker run` (système de fichiers en lecture seule, capabilities, `no-new-privileges`, limites, port lié à `127.0.0.1`).
* **Démontrer** pourquoi `--privileged` et le montage du socket Docker donnent l'hôte, puis **vérifier** que la même tentative échoue sur un conteneur durci.
* **Poser** une configuration de base du daemon Docker (`/etc/docker/daemon.json`) en s'appuyant sur le CIS Docker Benchmark.

> Programme Dawan CYB102776-F : Module 2 « Sécuriser les images, registres et exécutions Docker » · Objectifs 1 et 2 · Durée : 70 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `docker version` répond sans `sudo`, `hadolint` et `trivy` sont installés.
* **Atelier autonome :** l'étape 0 copie l'application de démonstration dans `~/atelier04`. Kubernetes n'est pas utilisé dans cet atelier.
* **Application :** une petite API Python (Flask) de démonstration, fournie dans `starter/` : trois fichiers, construction en moins d'une minute. Les secrets qu'elle contient sont **factices** (ils commencent tous par `FAUX-`).
* **Répartition conseillée :** étape 0 (3 min), exercice 1 (17 min), exercice 2 (22 min), exercice 3 (20 min), exercice 4 (8 min). Les encadrés repliés « Facultatif » et « Pour aller plus loin » sont **hors des 70 minutes**. En retard ? Faites l'attaque 2 (socket Docker) et gardez l'attaque 1 (`--privileged`) pour plus tard.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **Terminal `lab`** ou **PC (PowerShell)**.

</div>

---

## Contexte Métier

L'équipe de développement de l'Université Horizon s'est formée seule. Ses Dockerfiles ont été écrits « pour que ça marche » : image de base complète, `COPY . .`, clé d'API en dur, tout en root. Ils fonctionnent. Mais les robots d'attaque, désormais pilotés par IA, ne cherchent pas seulement des API Kubernetes exposées : ils **téléchargent les images publiées**, les fouillent couche par couche à la recherche de clés, et exploitent en quelques heures toute CVE publiée dans un paquet embarqué.

Avant de toucher au Campus (atelier 05), vous vous faites la main sur une petite API de démonstration, construite comme l'équipe construit les siennes.

```text
  IMAGE (build)                        CONTENEUR (run)                    HÔTE (daemon)
  ┌───────────────────────┐            ┌──────────────────────────┐       ┌────────────────────────┐
  │ base minimale épinglée│            │ --read-only  --tmpfs /tmp│       │ /etc/docker/daemon.json│
  │ multi-stage           │  docker    │ --cap-drop ALL           │       │ no-new-privileges      │
  │ USER 10001            │  ──run──>  │ no-new-privileges        │  sur  │ icc: false             │
  │ aucun secret          │            │ --memory --pids-limit    │       │ live-restore, logs     │
  │ HEALTHCHECK           │            │ -p 127.0.0.1:8081:8000   │       │                        │
  └───────────────────────┘            └──────────────────────────┘       └────────────────────────┘
     Exercices 1 et 2                       Exercice 3                         Exercice 4
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* Les exercices 1, 3 et 4 sont en mode **« Tout est donné »** : lancez les commandes, puis lisez ce qu'elles affichent.
* L'exercice 2 est en mode **« C'est vous qui écrivez »** : une liste vous dit ce qu'il faut obtenir, à vous de trouver comment. En dernier recours, le Dockerfile complet est en **Annexe**.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez. Les encadrés **« Résultat attendu »** s'ouvrent **après** avoir lancé les commandes.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer le dossier de travail

**À faire :** copiez l'application de démonstration dans `~/atelier04` et créez son fichier `.env` (factice) à partir du modèle.

**Terminal `lab`**

```bash
# Copie les fichiers de départ dans un dossier de travail (le dépôt de la formation n'est pas modifié)
cp -r ~/formation/ateliers/04-Durcir-Image-Execution-Docker/starter ~/atelier04
# Se place dans le dossier de travail
cd ~/atelier04
# Crée le fichier .env (valeurs factices) : il représente le .env qu'un développeur garde sur son poste
cp env.demo .env
# Liste le dossier, fichiers cachés compris
ls -a
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
.  ..  .env  Dockerfile  app.py  env.demo  jeton-prive.txt  requirements.txt
```

</details>

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** supprimez les conteneurs, les images et les dossiers de l'atelier, puis reprenez l'étape 0.

**Terminal `lab`**

```bash
# Supprime les conteneurs de l'atelier (s'ils existent)
docker rm -f app-avant app-durcie 2>/dev/null
# Supprime les images de l'atelier
docker rmi -f atelier04/app:avant atelier04/app:apres 2>/dev/null
# Supprime les dossiers de travail (le fichier de secret appartient à l'UID 10001 : sudo)
cd ~ && sudo rm -rf ~/atelier04 ~/fouille04
```

</details>

---

## Exercice 1 : Mesurer et attaquer l'image de départ

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une image complète embarque un système d'exploitation entier : chaque paquet est une CVE potentielle et un outil pour l'attaquant.
* `ENV` grave une valeur dans les **métadonnées** de l'image : `docker inspect` la lit en clair.
* Une image est une pile de **couches** en lecture seule : un fichier supprimé dans une couche reste lisible dans la couche précédente.
* Chaque outil ne voit qu'une partie des problèmes : `hadolint` lit le Dockerfile, `trivy` lit l'image construite.

</div>

### Étape 1 : Lire et construire l'image

**À faire :** affichez le Dockerfile, puis construisez l'image `atelier04/app:avant` (une à deux minutes : l'image `python:3` dépasse un gigaoctet sur le disque). Si BuildKit affiche l'avertissement `SecretsUsedInArgOrEnv`, il a vu la clé dans `ENV`… mais il construit quand même.

**Terminal `lab`**

```bash
# Affiche le Dockerfile non sécurisé
cat Dockerfile
# Construit l'image (le point final désigne le dossier courant : le contexte de construction)
docker build -t atelier04/app:avant .
# Affiche la taille de l'image
docker images atelier04/app
```

Pendant la construction, repérez les erreurs du Dockerfile :

| Ligne | Ce qu'elle fait | Risque |
| :--- | :--- | :--- |
| `FROM python:3` | part de l'image Python **complète** (Debian, compilateurs, outils) au tag mouvant `3` | surface d'attaque énorme ; la construction de demain ne donnera pas la même image |
| `ENV API_KEY=…` | écrit la clé dans les métadonnées de l'image | toute personne qui tire l'image lit la clé |
| `apt-get install -y gcc curl` | ajoute un compilateur et un client HTTP | l'attaquant qui entre dans le conteneur compile et télécharge ses outils |
| `COPY . .` sans `.dockerignore` | copie **tout** le dossier, `.env` et `jeton-prive.txt` compris | les secrets du poste du développeur partent dans l'image |
| `RUN rm /app/jeton-prive.txt` | supprime le jeton dans une **nouvelle** couche | le jeton reste dans la couche du `COPY` |
| aucune instruction `USER` | le processus tourne en `root` | une faille de l'application donne root dans le conteneur |
| `CMD python app.py` | serveur de développement Flask, forme « shell » | serveur non prévu pour la production ; les signaux d'arrêt arrivent mal |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
IMAGE                 ID             DISK USAGE   CONTENT SIZE
atelier04/app:avant   21e37389a535       1.72GB          449MB
```

(taille approximative : elle dépend de la version de `python:3` du jour. Docker 29 affiche deux tailles : `DISK USAGE`, sur le disque, et `CONTENT SIZE`, compressée, celle qui transite par le registre. Les versions plus anciennes n'ont qu'une colonne `SIZE`.)

</details>

### Étape 2 : Analyser le Dockerfile et l'image

**À faire :** passez le Dockerfile à `hadolint`, puis comptez les vulnérabilités HIGH et CRITICAL de l'image avec `trivy`.

**Terminal `lab`**

```bash
# Analyse statique du Dockerfile : règles DLxxxx (bonnes pratiques Docker) et SCxxxx (shell)
hadolint Dockerfile
# Compte les vulnérabilités HIGH et CRITICAL de l'image (le premier lancement télécharge la base de Trivy)
trivy image -q --scanners vuln --severity HIGH,CRITICAL --format json atelier04/app:avant \
  | jq '[.Results[].Vulnerabilities // [] | length] | add'
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `-q` | n'affiche pas les messages de progression |
| `--scanners vuln` | cherche seulement les vulnérabilités connues (CVE) |
| `--severity HIGH,CRITICAL` | ne garde que les deux niveaux les plus graves |
| `--format json … \| jq …` | additionne le nombre de vulnérabilités de chaque cible : un seul nombre, facile à comparer |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Dockerfile:11 DL3008 warning: Pin versions in apt get install. …
Dockerfile:11 DL3009 info: Delete the apt-get lists after installing something
Dockerfile:11 DL3015 info: Avoid additional packages by specifying `--no-install-recommends`
Dockerfile:17 DL3042 warning: Avoid use of cache directory with pip. Use `pip install --no-cache-dir <package>`
Dockerfile:22 DL3025 warning: Use arguments JSON notation for CMD and ENTRYPOINT arguments
```

Puis un nombre de vulnérabilités HIGH et CRITICAL de **plusieurs centaines** (492 lors de la préparation de l'atelier ; il change chaque jour), presque toutes dans les paquets Debian de l'image de base, pas dans votre code.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. `hadolint` signale-t-il l'absence d'instruction `USER` ? la clé d'API dans `ENV` ? Qu'en concluez-vous sur un contrôle qui ne repose que sur lui ?
2. D'où viennent la plupart des vulnérabilités trouvées par Trivy : de votre application de 30 lignes, ou de ce que l'image embarque autour ?

</div>

### Étape 3 : Lire les secrets comme un attaquant

**À faire :** jouez l'attaquant qui vient de tirer l'image depuis un registre : lisez les métadonnées, l'historique, puis le contenu du conteneur.

**Terminal `lab`**

```bash
# Les variables d'environnement gravées dans l'image : en clair
docker inspect --format '{{json .Config.Env}}' atelier04/app:avant | jq
# L'historique de construction : chaque instruction, avec ses arguments
docker history --no-trunc --format '{{.CreatedBy}}' atelier04/app:avant | head -8
# L'utilisateur du processus, et le .env embarqué par COPY . .
docker run --rm atelier04/app:avant sh -c 'whoami; cat /app/.env'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
[
  "PATH=/usr/local/bin:…",
  …
  "API_KEY=FAUX-cle-api-demo-0000"
]
CMD ["/bin/sh" "-c" "python app.py"]
EXPOSE map[8000/tcp:{}]
RUN /bin/sh -c rm /app/jeton-prive.txt # buildkit
RUN /bin/sh -c echo "Jeton lu : …" && pip install -r requirements.txt # buildkit
COPY . . # buildkit
RUN /bin/sh -c apt-get update && apt-get install -y gcc curl # buildkit
ENV API_KEY=FAUX-cle-api-demo-0000
WORKDIR /app
root
# Fichier d'environnement de DÉMONSTRATION (valeurs factices).
…
DB_PASSWORD=FAUX-mot-de-passe-demo-0000
API_KEY=FAUX-cle-api-demo-0000
```

</details>

### Étape 4 : Retrouver le jeton « supprimé »

Le jeton a été effacé par `RUN rm`, et `docker run … ls /app` ne le montre plus. Mais une image n'est qu'une **archive de couches** : il suffit de l'ouvrir.

**À faire :** exportez l'image, cherchez dans quelle couche apparaît le jeton, puis lisez-le.

**Terminal `lab`**

```bash
# Dossier de fouille, HORS du dossier de construction (il va peser plus d'un gigaoctet)
mkdir -p ~/fouille04 && cd ~/fouille04
# Exporte l'image et la décompresse : un fichier manifest.json et un fichier par couche
docker save atelier04/app:avant | tar -x
# Pour chaque couche listée dans manifest.json, cherche les fichiers dont le nom contient « jeton-prive »
for couche in $(jq -r '.[0].Layers[]' manifest.json); do
  tar -tf "$couche" | grep 'jeton-prive' | sed "s|^|$couche : |"
done
# Retient la couche qui contient le fichier lui-même…
COUCHE=$(for c in $(jq -r '.[0].Layers[]' manifest.json); do tar -tf "$c" | grep -qx 'app/jeton-prive.txt' && echo "$c"; done)
# … et affiche le jeton qu'elle contient
tar -xOf "$COUCHE" app/jeton-prive.txt
# Revient au dossier de travail
cd ~/atelier04
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
blobs/sha256/5b2f…e81a : app/jeton-prive.txt
blobs/sha256/9d07…4c3b : app/.wh.jeton-prive.txt
FAUX-JETON-DEPOT-PRIVE-demo-0000
```

La première couche (celle de `COPY . .`) contient le fichier ; la suivante contient seulement un fichier `.wh.` (*whiteout*) : un marqueur qui dit « ce fichier est masqué à partir d'ici ». Rien n'est effacé.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi le `rm` n'a-t-il rien protégé ? Qui, dans votre organisation, peut aujourd'hui tirer vos images et refaire cette manipulation ?
2. Un secret a fuité dans une image déjà poussée sur un registre. Suffit-il de reconstruire l'image sans lui ? Que faut-il faire du secret lui-même ?

</div>

---

## Exercice 2 : Réécrire le Dockerfile

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une image de production ne contient que ce qui sert à **exécuter** : base minimale, aucun outil de construction.
* Un secret **de build** se monte le temps d'un `RUN` (BuildKit) ; un secret **d'exécution** se donne au lancement du conteneur. Aucun des deux n'entre dans une couche.
* `USER` avec un **UID numérique** permet à Docker, puis à Kubernetes, de vérifier que le processus n'est pas root.

</div>

### Étape 1 : Écrire `.dockerignore`

**À faire :** créez `~/atelier04/.dockerignore` (`micro .dockerignore`). Il doit empêcher d'envoyer au moteur Docker :

* le fichier `.env` et son modèle `env.demo` ;
* le jeton `jeton-prive.txt` (il sera fourni autrement à l'étape 2) ;
* les Dockerfile et le `.dockerignore` lui-même ;
* les métadonnées Git (`.git`) et les caches Python (`__pycache__`, fichiers `*.pyc`).

<details class="tip" markdown>
<summary><strong>Indice : la syntaxe</strong></summary>

Un motif par ligne, comme dans un `.gitignore` : un nom exact (`.env`), un joker (`Dockerfile*`, `*.pyc`), un dossier (`__pycache__/`). Une ligne qui commence par `#` est un commentaire.

</details>

### Étape 2 : Écrire le Dockerfile durci

**À faire :** renommez le Dockerfile de départ en `Dockerfile.avant` (pour le comparer plus tard), puis créez le nouveau `Dockerfile` à partir du squelette ci-dessous. Remplacez chaque `???` et chaque ligne `# À ÉCRIRE` par **une instruction**.

**Terminal `lab`**

```bash
# Garde le Dockerfile non sécurisé sous un autre nom
mv Dockerfile Dockerfile.avant
# Crée le nouveau Dockerfile
micro Dockerfile
```

```dockerfile
# syntax=docker/dockerfile:1
# --- Étape 1 : construction (installe les dépendances dans un environnement virtuel) ---
FROM ??? AS build
WORKDIR /build
COPY requirements.txt .
# Le jeton n'existe que le temps de ce RUN, dans /run/secrets/jeton : il n'entre dans aucune couche
RUN --mount=type=secret,id=???,required=true \
    echo "Jeton lu : $(wc -c < /run/secrets/jeton) octets (simulation)" \
 && python -m venv /opt/venv \
 && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

# --- Étape 2 : exécution (Python, l'environnement virtuel et app.py, rien d'autre) ---
FROM ???
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PATH="/opt/venv/bin:$PATH"
# Applique les correctifs Alpine publiés depuis la fabrication de l'image de base, puis crée l'utilisateur
RUN apk upgrade --no-cache \
 && addgroup -S -g 10001 app && adduser -S -D -H -u 10001 -G app app
WORKDIR /app
# À ÉCRIRE : copier /opt/venv depuis l'étape « build » vers /opt/venv
# À ÉCRIRE : copier app.py (et seulement lui) dans /app
# À ÉCRIRE : faire tourner la suite sous l'UID et le GID 10001
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2)"]
ENTRYPOINT ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "app:app"]
```

| À compléter | Où trouver la réponse |
| :--- | :--- |
| Les deux `FROM ???` | la **même** image dans les deux étapes (l'environnement virtuel dépend de la version de Python) : `python:3.13-alpine3.22`, Python 3.13 sur Alpine Linux 3.22, une base d'environ 50 Mo, au tag précis |
| `id=???` | le nom sous lequel le secret sera passé à `docker build` ; le `RUN` le lit dans `/run/secrets/jeton` |
| Copier `/opt/venv` | `COPY` avec l'option qui désigne une autre étape (voir l'indice ci-dessous) |
| Changer d'utilisateur | l'UID et le GID sont sur la ligne `addgroup … adduser` ; écrivez des **nombres**, pas un nom |

<details class="tip" markdown>
<summary><strong>Indice : copier depuis une autre étape</strong></summary>

`COPY --from=<nom de l'étape> <chemin dans l'étape> <chemin dans l'image>`. Le nom de l'étape est celui écrit après `AS`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : à quoi servent les lignes déjà écrites ?</strong></summary>

* `# syntax=docker/dockerfile:1` : demande la syntaxe Dockerfile récente de BuildKit, qui connaît `RUN --mount`.
* `apk upgrade --no-cache` : une image de base épinglée **vieillit**. Les correctifs publiés depuis sa fabrication sont appliqués à la construction ; sans cette ligne, Trivy trouve encore une vingtaine de failles HIGH.
* `adduser -S -D -H` : utilisateur système, sans mot de passe, sans dossier personnel. Les fichiers copiés par `COPY` appartiennent à `root` : l'utilisateur `app` peut les **lire**, pas les **modifier**.
* `PYTHONDONTWRITEBYTECODE=1` : Python n'essaie pas d'écrire de fichiers `.pyc` (le système de fichiers sera en lecture seule à l'exercice 3).
* `HEALTHCHECK` en Python : pas besoin d'ajouter `curl` à l'image (Alpine garde un `wget` minimal, fourni par BusyBox : une image distroless n'a même plus cela).
* `gunicorn` : un vrai serveur d'applications, à la place du serveur de développement de Flask.

</details>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : distroless et épinglage par empreinte</strong></summary>

* **Distroless** (`gcr.io/distroless/python3-debian12:nonroot`) : ni shell, ni gestionnaire de paquets, ni `ls`. L'attaquant qui entre n'a **rien** sous la main ; vous non plus pour déboguer (`docker exec … sh` échoue). Le `HEALTHCHECK` doit alors être écrit dans le langage de l'application.
* **Épinglage par empreinte** : un tag peut être republié ; une empreinte (`@sha256:…`) jamais. `docker inspect --format '{{index .RepoDigests 0}}' python:3.13-alpine3.22` l'affiche ; écrivez ensuite `FROM python:3.13-alpine3.22@sha256:…`. Vous le ferez sur le Campus à l'atelier 05.

</details>

Toujours bloqué après les indices ? Le fichier complet est en fin d'atelier : « Annexe : Dockerfile durci complet, en cas de blocage ».

### Étape 3 : Construire avec le secret de build et comparer

**À faire :** analysez le nouveau Dockerfile, construisez l'image `atelier04/app:apres` en lui passant le jeton comme **secret de build**, puis vérifiez qu'aucun secret n'est entré dans l'image.

**Terminal `lab`**

```bash
# Analyse statique du nouveau Dockerfile : aucune ligne attendue
hadolint Dockerfile
# Construit l'image ; --secret lit le fichier sur lab et le monte pendant le seul RUN qui le demande
docker build --secret id=jeton,src=jeton-prive.txt -t atelier04/app:apres .
# Ce que contient /app, qui exécute, et si le jeton traîne quelque part dans l'image
docker run --rm --entrypoint sh atelier04/app:apres -c 'ls -A /app; id; find / -name "jeton*" 2>/dev/null; echo "fin de la recherche"'
# L'historique : ni ENV de clé, ni COPY . .
docker history --format '{{.CreatedBy}}' atelier04/app:apres | head -8
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `--secret id=jeton,src=jeton-prive.txt` | fournit le fichier `jeton-prive.txt` sous le nom `jeton` ; BuildKit le monte dans `/run/secrets/jeton` le temps du `RUN --mount=type=secret,id=jeton` |
| `--entrypoint sh … -c '…'` | remplace `gunicorn` par un shell pour inspecter l'image |
| `find / -name "jeton*"` | cherche le jeton dans tout le système de fichiers de l'image |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
#9 [build 3/3] RUN --mount=type=secret,id=jeton,required=true     echo "Jeton lu : $(wc -c < /run/secrets/jeton) octets (simulation)" …
#9 0.211 Jeton lu : 33 octets (simulation)
…
app.py
uid=10001(app) gid=10001(app) groups=10001(app)
fin de la recherche
```

`hadolint` n'affiche rien. L'historique montre `ENTRYPOINT`, `HEALTHCHECK`, `USER 10001:10001`, `COPY app.py …`, `COPY /opt/venv …` : aucune trace du jeton ni de la clé.

</details>

**À faire :** remplissez le tableau de comparaison avec vos propres mesures.

**Terminal `lab`**

```bash
# Taille des deux images
docker images atelier04/app
# Nombre de vulnérabilités HIGH et CRITICAL de l'image durcie (à comparer avec l'exercice 1)
trivy image -q --scanners vuln --severity HIGH,CRITICAL --format json atelier04/app:apres \
  | jq '[.Results[].Vulnerabilities // [] | length] | add'
# Utilisateur par défaut déclaré dans chaque image (vide = root)
docker inspect --format '{{.Config.User}}' atelier04/app:avant atelier04/app:apres
# Nombre de remarques hadolint pour chaque Dockerfile
hadolint --no-fail Dockerfile.avant | wc -l ; hadolint --no-fail Dockerfile | wc -l
```

| Critère | `avant` | `apres` |
| :--- | :---: | :---: |
| Taille | … | … |
| Vulnérabilités HIGH + CRITICAL | … | … |
| Utilisateur | … | … |
| Remarques `hadolint` | … | … |
| Secrets lisibles (`inspect`, couches, fichiers) | … | … |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

| Critère | `avant` | `apres` |
| :--- | :---: | :---: |
| Taille (sur le disque) | environ 1,7 Go | environ 100 Mo |
| Vulnérabilités HIGH + CRITICAL | plusieurs centaines | 0 ou presque |
| Utilisateur | vide (root) | `10001:10001` |
| Remarques `hadolint` | 5 | 0 |
| Secrets lisibles | 3 (clé, `.env`, jeton) | 0 |

Les nombres exacts changent avec la date : seul l'ordre de grandeur compte.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le `.dockerignore` est-il encore utile, alors que le nouveau Dockerfile ne copie que `requirements.txt` et `app.py` ?
2. La clé d'API n'est plus dans l'image. Par où l'application la recevra-t-elle ? (Réponse dans l'exercice 3.)
3. Pourquoi le `HEALTHCHECK` vérifie-t-il `/health` sur `127.0.0.1` depuis l'intérieur du conteneur, plutôt que depuis l'hôte ?

</div>

---

## Exercice 3 : Durcir l'exécution avec `docker run`

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une bonne image ne suffit pas : c'est `docker run` qui décide des **droits** du conteneur sur l'hôte (capabilities, écriture, ressources, réseau).
* `--privileged` et le montage de `/var/run/docker.sock` donnent **l'hôte entier** à qui contrôle le conteneur.
* Chaque option de durcissement retire une possibilité précise à l'attaquant ; on vérifie chacune par un test.

</div>

### Étape 1 : Observer un lancement « par défaut »

**À faire :** lancez l'image `avant` comme l'équipe le fait aujourd'hui, et mesurez ce qu'un attaquant y trouverait.

**Terminal `lab`**

```bash
# Lancement « par défaut » : port publié sur toutes les interfaces de lab
docker run -d --name app-avant -p 8081:8000 atelier04/app:avant
# Sur quelle adresse le port 8081 écoute-t-il ? (0.0.0.0 = toutes les interfaces)
ss -tln | grep 8081
# Dans le conteneur : utilisateur, capabilities effectives, possibilité de modifier le code
docker exec app-avant sh -c 'id; grep CapEff /proc/1/status; echo "# modifié" >> /app/app.py && echo "app.py modifiable"'
# Supprime ce conteneur
docker rm -f app-avant
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
LISTEN 0      4096         0.0.0.0:8081      0.0.0.0:*
LISTEN 0      4096            [::]:8081         [::]:*
uid=0(root) gid=0(root) groups=0(root)
CapEff:	00000000a80425fb
app.py modifiable
```

`00000000a80425fb` est le jeu de 14 capabilities que Docker donne par défaut (dont `CHOWN`, `DAC_OVERRIDE`, `NET_RAW`, `SETUID`…). Avec `capsh --decode=00000000a80425fb` (outil installé à l'atelier 00), vous obtenez leur liste.

</details>

### Étape 2 : Lancer le conteneur durci

**À faire :** préparez le **secret d'exécution** sous forme de fichier lisible par le seul UID 10001, puis lancez d'abord l'image durcie en lecture seule **sans** `/tmp` inscriptible, pour voir ce qui se passe.

**Terminal `lab`**

```bash
# Secret d'exécution : un fichier hors de l'image, propriété de l'UID 10001, lisible par lui seul (valeur factice)
mkdir -p ~/atelier04/secrets
echo "FAUX-cle-api-runtime-0000" > ~/atelier04/secrets/cle_api
sudo chown 10001:10001 ~/atelier04/secrets/cle_api && sudo chmod 400 ~/atelier04/secrets/cle_api
# Premier essai : système de fichiers racine en lecture seule, sans /tmp inscriptible
docker run -d --name app-durcie --read-only atelier04/app:apres
# Quelques secondes plus tard : l'état du conteneur et la fin de son journal
sleep 3; docker ps -a --filter name=app-durcie --format '{{.Names}} {{.Status}}'; docker logs app-durcie 2>&1 | tail -3
# Supprime ce premier essai
docker rm -f app-durcie
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
app-durcie Exited (255) 2 seconds ago
…
FileNotFoundError: [Errno 2] No usable temporary directory found in ['/tmp', '/var/tmp', '/usr/tmp', '/app']
```

`gunicorn` a besoin d'un dossier temporaire inscriptible. On ne rouvre pas tout le système de fichiers : on monte **seulement** `/tmp`, en mémoire (`tmpfs`).

</details>

**À faire :** lancez maintenant le conteneur avec toutes les options de durcissement.

**Terminal `lab`**

```bash
# Lancement durci (une option par ligne ; le tableau ci-dessous explique chacune)
docker run -d --name app-durcie \
  --read-only \
  --tmpfs /tmp:rw,noexec,nosuid,size=16m \
  --cap-drop ALL \
  --security-opt no-new-privileges \
  --user 10001:10001 \
  --memory 128m --cpus 0.5 --pids-limit 64 \
  -p 127.0.0.1:8081:8000 \
  -v ~/atelier04/secrets/cle_api:/run/secrets/cle_api:ro \
  -e API_KEY_FILE=/run/secrets/cle_api \
  atelier04/app:apres
```

| Option | Ce qu'elle fait | Risque évité |
| :--- | :--- | :--- |
| `--read-only` | système de fichiers racine en lecture seule | l'attaquant ne peut ni modifier le code, ni déposer un outil ou une porte dérobée |
| `--tmpfs /tmp:rw,noexec,nosuid,size=16m` | seul `/tmp` est inscriptible, en mémoire, limité à 16 Mo, sans droit d'exécution | un binaire téléchargé dans `/tmp` ne peut pas être lancé ; rien ne survit au redémarrage |
| `--cap-drop ALL` | retire toutes les capabilities Linux | plus de `mount`, de `chown`, de socket brute (`NET_RAW`, utile pour usurper du trafic)… L'application n'en a besoin d'aucune : elle écoute sur 8000, pas sur un port < 1024 (sinon : `--cap-add NET_BIND_SERVICE`, et rien d'autre) |
| `--security-opt no-new-privileges` | interdit de gagner des droits par un programme `setuid` (`sudo`, `su`…) | l'escalade de privilèges à l'intérieur du conteneur |
| `--user 10001:10001` | force l'UID et le GID, même si l'image ne le prévoit pas | root dans le conteneur ; utile sur une image tierce que vous ne maîtrisez pas |
| `--memory 128m --cpus 0.5` | plafonne la mémoire et le processeur | un conteneur compromis (minage de cryptomonnaie) ou défaillant n'affame pas l'hôte |
| `--pids-limit 64` | plafonne le nombre de processus | la *fork bomb* qui paralyse l'hôte |
| `-p 127.0.0.1:8081:8000` | publie le port sur la **boucle locale** de `lab` seulement | l'exposition directe sur Internet ; on y accède par tunnel SSH ou par un proxy |
| `-v …/cle_api:/run/secrets/cle_api:ro` + `API_KEY_FILE` | le secret est un **fichier** monté en lecture seule, hors de l'image | le secret dans l'image ; contrairement à `-e API_KEY=…`, il n'apparaît pas dans `docker inspect` du conteneur |

### Étape 3 : Vérifier chaque protection

**À faire :** vérifiez que l'application fonctionne, puis que chaque protection tient.

**Terminal `lab`**

```bash
# L'application répond sur la boucle locale ; elle tourne sous l'UID 10001 et a reçu sa clé
curl -s 127.0.0.1:8081/ ; echo
# Le port n'écoute plus que sur 127.0.0.1
ss -tln | grep 8081
# Capabilities effectives, no-new-privileges, écriture dans /app puis dans /tmp
docker exec app-durcie sh -c 'grep -E "CapEff|NoNewPrivs" /proc/1/status; echo x >> /app/app.py; echo ok > /tmp/essai && echo "/tmp inscriptible"'
# Le secret n'apparaît pas dans les variables du conteneur
docker inspect --format '{{json .Config.Env}}' app-durcie | jq
# État de santé (HEALTHCHECK, « healthy » après 30 s environ) et limite mémoire appliquée
docker ps --filter name=app-durcie --format '{{.Names}} {{.Status}}'; docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' app-durcie
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
{"cle_api_configuree":true,"service":"atelier04-api","uid":10001}
LISTEN 0      4096       127.0.0.1:8081      0.0.0.0:*
CapEff:	0000000000000000
NoNewPrivs:	1
sh: can't create /app/app.py: Permission denied
/tmp inscriptible
[
  "PATH=/opt/venv/bin:…",
  …
  "API_KEY_FILE=/run/secrets/cle_api"
]
app-durcie Up 50 seconds (healthy)
app-durcie 58.07MiB / 128MiB
```

Deux barrières protègent `/app/app.py` : le fichier appartient à `root` (`Permission denied`, vérifié en premier) et le système de fichiers est en lecture seule. Même un processus root y recevrait `Read-only file system` : vérifiez-le avec `docker exec -u 0 app-durcie touch /app/x`.

</details>

<details class="tip" markdown>
<summary><strong>Facultatif : éprouver <code>--pids-limit</code></strong></summary>

**Terminal `lab`**

```bash
# Tente de lancer 100 processus (sans danger : ils s'arrêtent seuls après 20 s) : la limite de 64 refuse les suivants
docker exec app-durcie sh -c 'for i in $(seq 1 100); do sleep 20 & done' 2>&1 | tail -1
```

Résultat attendu : `sh: can't fork: Resource temporarily unavailable`.

</details>

<details class="tip" markdown>
<summary><strong>Facultatif : voir l'API dans le navigateur de votre PC</strong></summary>

Le port n'écoute que sur `127.0.0.1` de `lab` : ouvrez un tunnel SSH depuis votre PC, puis ouvrez `http://localhost:8081` dans le navigateur.

**PC (PowerShell)**

```bash
# Relie le port 8081 du PC au port 8081 de la boucle locale de lab (laissez la fenêtre ouverte)
ssh -L 8081:127.0.0.1:8081 lab
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi `--tmpfs /tmp` est-il monté avec `noexec` ? Quel scénario d'attaque cela casse-t-il ?
2. Votre application doit écouter sur le port 443 dans le conteneur. Quelle capability rajoutez-vous, et pourquoi seulement celle-là ?
3. `-e API_KEY=…` ou fichier monté : lequel apparaît dans `docker inspect` ? Qui, sur `lab`, peut lancer `docker inspect` ?

</div>

### Étape 4 : Attaquer l'hôte depuis un conteneur, puis bloquer

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Démonstration d'attaque (sur votre machine de lab uniquement)</strong></p>

Ces commandes montrent comment un conteneur mal lancé donne l'hôte. Elles se contentent de **lire** le nom de la machine et de déposer un fichier témoin vide, que vous supprimez aussitôt.

</div>

**À faire :** attaque 1 (**facultative si le temps manque**), le conteneur `--privileged` monte le disque de l'hôte.

**Terminal `lab`**

```bash
# Le disque qui porte la racine / de lab (ex. /dev/nvme0n1p1)
DISQUE=$(lsblk -nro NAME,MOUNTPOINT | awk '$2=="/" {print "/dev/"$1}'); echo "$DISQUE"
# Conteneur privilégié : il voit les périphériques de l'hôte, monte son disque et lit ses fichiers
docker run --rm --privileged alpine:3.22 sh -c "mount $DISQUE /mnt && cat /mnt/etc/hostname && ls /mnt/home"
# Même tentative sans --privileged, avec les options de durcissement
docker run --rm --cap-drop ALL --security-opt no-new-privileges alpine:3.22 sh -c "mount $DISQUE /mnt && cat /mnt/etc/hostname"
```

**À faire :** attaque 2, le conteneur qui a reçu le socket Docker demande au daemon un conteneur qui monte `/` de l'hôte.

**Terminal `lab`**

```bash
# Le conteneur « outil de CI » reçoit le socket Docker, puis lance un conteneur qui monte / de l'hôte et écrit dans /root
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock docker:27.5.1-cli \
  docker run --rm -v /:/hote alpine:3.22 sh -c 'touch /hote/root/PREUVE-atelier04 && echo "écrit dans /root de l hôte"'
# Vérifie sur l'hôte, puis supprime le fichier témoin
sudo ls -l /root/PREUVE-atelier04 && sudo rm /root/PREUVE-atelier04
# Même tentative, le conteneur tournant sous un UID non root
docker run --rm --user 10001:10001 -v /var/run/docker.sock:/var/run/docker.sock docker:27.5.1-cli docker ps
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
/dev/nvme0n1p1
lab
ubuntu
mount: permission denied (are you root?)
écrit dans /root de l hôte
-rw-r--r-- 1 root root 0 … /root/PREUVE-atelier04
permission denied while trying to connect to the Docker daemon socket at unix:///var/run/docker.sock: …
```

</details>

| Attaque | Pourquoi elle réussit | Ce qui l'a bloquée ici | La vraie protection |
| :--- | :--- | :--- | :--- |
| `--privileged` | toutes les capabilities, tous les périphériques de l'hôte, ni seccomp ni AppArmor | sans `--privileged` et avec `--cap-drop ALL`, plus de `CAP_SYS_ADMIN` ni de périphérique | ne **jamais** lancer `--privileged` en production ; si un outil l'exige, l'isoler sur une machine dédiée |
| socket Docker monté | le daemon tourne en root : qui lui parle commande l'hôte | le socket appartient à `root:docker` en mode `660` : l'UID 10001 ne peut pas l'ouvrir | ne **jamais** monter le socket ; pour construire des images en CI, BuildKit *rootless*, Buildah ou un runner dédié |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans la deuxième attaque, le blocage par `--user` est fragile : quelle option de `docker run` suffirait à l'annuler ?
2. L'utilisateur `ubuntu` est dans le groupe `docker`. Que peut faire, sur `lab`, quelqu'un qui vole sa session SSH ?

</div>

---

## Exercice 4 : Durcir le daemon Docker

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Les options de `docker run` dépendent de la discipline de chacun ; le **daemon** peut imposer des valeurs par défaut à **tous** les conteneurs.
* Le **CIS Docker Benchmark** liste ces réglages ; vous en appliquez quatre.

</div>

**À faire :** sauvegardez la configuration existante éventuelle, fusionnez-y les réglages de sécurité, validez le fichier, puis redémarrez Docker.

**Terminal `lab`**

```bash
# Réglages de sécurité du daemon (fragment)
cat > ~/atelier04/daemon-securite.json <<'EOF'
{
  "no-new-privileges": true,
  "icc": false,
  "live-restore": true,
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
EOF
# Sauvegarde le daemon.json existant (s'il existe) et le fusionne avec le fragment ; sinon, pose le fragment tel quel
if sudo test -f /etc/docker/daemon.json; then
  sudo cp /etc/docker/daemon.json /etc/docker/daemon.json.avant-atelier04
  sudo jq -s '.[0] * .[1]' /etc/docker/daemon.json ~/atelier04/daemon-securite.json | sudo tee /etc/docker/daemon.json.new >/dev/null
  sudo mv /etc/docker/daemon.json.new /etc/docker/daemon.json
else
  sudo install -m 644 ~/atelier04/daemon-securite.json /etc/docker/daemon.json
fi
# Vérifie la syntaxe et les options AVANT de redémarrer (un daemon.json invalide empêche Docker de démarrer)
sudo dockerd --validate --config-file /etc/docker/daemon.json
# Recharge la configuration : live-restore est pris en compte sans redémarrage
sudo systemctl reload docker
# Redémarre Docker pour appliquer les autres réglages
sudo systemctl restart docker
```

| Réglage | Ce qu'il fait | Recommandation CIS Docker Benchmark |
| :--- | :--- | :--- |
| `"no-new-privileges": true` | applique `no-new-privileges` à **tout** conteneur, même lancé sans l'option | « Ensure containers are restricted from acquiring new privileges » |
| `"icc": false` | coupe le trafic entre conteneurs du réseau `bridge` par défaut : il faut un réseau dédié ou un lien explicite | « Ensure network traffic is restricted between containers on the default bridge » |
| `"live-restore": true` | les conteneurs continuent de tourner pendant un redémarrage ou une mise à jour du daemon | « Ensure live restore is enabled » |
| `"log-opts"` | journaux limités à 3 fichiers de 10 Mo par conteneur | évite qu'un conteneur bavard (ou un attaquant) remplisse le disque de l'hôte ; centraliser les journaux reste nécessaire (atelier 11) |

**À faire :** vérifiez que les réglages s'appliquent, et qu'un conteneur survit à un redémarrage du daemon.

**Terminal `lab`**

```bash
# Un conteneur lancé SANS --security-opt reçoit quand même no-new-privileges
docker run --rm alpine:3.22 grep NoNewPrivs /proc/self/status
# live-restore activé
docker info --format 'live-restore : {{.LiveRestoreEnabled}}'
# Relance app-durcie s'il a été arrêté par le premier redémarrage (changement de réglage réseau), puis redémarre le daemon
docker start app-durcie && sudo systemctl restart docker
# app-durcie tourne toujours : son âge n'est pas remis à zéro (live-restore)
docker ps --filter name=app-durcie --format '{{.Names}} {{.Status}}'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
configuration OK
NoNewPrivs:	1
live-restore : true
app-durcie
app-durcie Up 8 seconds
```

(`configuration OK` est affiché par `dockerd --validate`, dans le bloc précédent)

</details>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : userns-remap et Docker rootless</strong></summary>

* **`"userns-remap": "default"`** : root dans le conteneur devient un UID sans droits sur l'hôte (plage de `/etc/subuid`). Une évasion ne donne plus root sur l'hôte. Contreparties : les images et volumes existants deviennent invisibles (nouveau dossier de stockage), incompatible avec `--privileged` et certains montages.
* **Docker rootless** (`dockerd-rootless-setuptool.sh install`) : le **daemon lui-même** tourne sous un utilisateur ordinaire ; le socket n'est plus une porte vers root. Contreparties : réseau plus lent, ports < 1024 à autoriser, pas d'AppArmor.
* **Docker Bench for Security** automatise la vérification du CIS Docker Benchmark : vous le lancerez à l'atelier 13.
* Référentiel : [CIS Docker Benchmark](https://www.cisecurity.org/benchmark/docker).

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* **Vos Dockerfiles** : repassez-les à la grille de l'exercice 2 (base minimale épinglée, multi-stage, `USER` numérique, `.dockerignore`, aucun `ENV` de secret, `HEALTHCHECK`), puis cherchez dans vos registres les images déjà publiées avec un secret : `docker history --no-trunc` et `trivy image --scanners secret`. Un secret trouvé se **révoque** ; le supprimer de l'image ne suffit pas.
* **Vos serveurs Docker** (postes de build, runner Bitbucket, serveurs de recette) : posez le même `daemon.json`, vérifiez qui est dans le groupe `docker` (`getent group docker`) et qu'aucun `docker-compose.yml` ne monte `/var/run/docker.sock`. Dans Bitbucket Pipelines (service `docker`), `--privileged` est refusé et les secrets de build passent par `docker build --secret` avec BuildKit.
* **Votre cluster k3s** n'utilise pas Docker mais containerd : `daemon.json` n'y joue aucun rôle. Les options de `docker run` deviennent le `securityContext` du pod (atelier 07) :

| `docker run` | `securityContext` Kubernetes |
| :--- | :--- |
| `--user 10001:10001` | `runAsUser: 10001`, `runAsGroup: 10001`, `runAsNonRoot: true` |
| `--read-only` + `--tmpfs /tmp` | `readOnlyRootFilesystem: true` + volume `emptyDir` sur `/tmp` |
| `--cap-drop ALL` | `capabilities: { drop: ["ALL"] }` |
| `--security-opt no-new-privileges` | `allowPrivilegeEscalation: false` |
| `--memory`, `--cpus` | `resources.limits` |
| `--privileged` | `privileged: true` (à interdire par Pod Security Admission) |

</div>

---

## À retenir

* Tout ce qui est dans l'image est une arme potentielle : base **minimale** et **épinglée**, multi-stage, rien d'inutile.
* Un secret qui touche une couche est **compromis**, même supprimé ensuite : secret de build par `RUN --mount=type=secret`, secret d'exécution par fichier monté au lancement, `.dockerignore` en filet de sécurité.
* `USER` avec un UID numérique dans l'image ; `--user`, `--read-only`, `--cap-drop ALL`, `no-new-privileges` et les limites au lancement.
* `--privileged` et le socket Docker monté donnent l'hôte : à bannir.
* Le daemon impose des valeurs par défaut à tous (`no-new-privileges`, `icc: false`, `live-restore`, rotation des journaux) ; le CIS Docker Benchmark sert de liste de contrôle.

Votre image est durcie, mais elle n'existe que sur `lab`, et rien n'empêche d'en pousser une moins bonne demain. L'atelier 05 applique la même démarche au **Campus**, lui donne un **registre privé** protégé et pose une **politique d'analyse** qui décide quelles images ont le droit d'aller en production.

---

## Critères de Validation (Checklist)

- [ ] Vous avez retrouvé la clé d'API par `docker inspect` et le jeton « supprimé » dans une couche de l'image `avant`.
- [ ] `hadolint Dockerfile` n'affiche rien sur votre Dockerfile durci.
- [ ] `docker run --rm --entrypoint id atelier04/app:apres` affiche `uid=10001`.
- [ ] Le tableau avant / après est rempli (taille, CVE, utilisateur, hadolint, secrets).
- [ ] `curl 127.0.0.1:8081/` répond `"uid":10001` et `"cle_api_configuree":true` ; `ss -tln` montre `127.0.0.1:8081`.
- [ ] Dans `app-durcie` : `CapEff` à zéro, `NoNewPrivs: 1`, écriture refusée dans `/app`.
- [ ] L'attaque par le socket Docker (et `--privileged`, si vous l'avez faite) a réussi, puis a été refusée.
- [ ] `sudo dockerd --validate` répond `configuration OK` et un conteneur ordinaire affiche `NoNewPrivs: 1`.

---

## Nettoyage

**À faire :** supprimez les conteneurs, les images et les dossiers de l'atelier. Gardez le `daemon.json` durci : il ne gêne pas les ateliers suivants.

**Terminal `lab`**

```bash
# Supprime le conteneur durci
docker rm -f app-durcie
# Supprime les images de l'atelier et l'image de base complète (environ 1 Go)
docker rmi atelier04/app:avant atelier04/app:apres python:3
# Supprime les dossiers de travail (le fichier de secret appartient à l'UID 10001 : sudo)
cd ~ && sudo rm -rf ~/atelier04 ~/fouille04
```

Pour revenir à la configuration d'origine du daemon : `sudo mv /etc/docker/daemon.json.avant-atelier04 /etc/docker/daemon.json` (ou `sudo rm /etc/docker/daemon.json` s'il n'existait pas), puis `sudo systemctl restart docker`.

---

## Annexe : Dockerfile durci complet, en cas de blocage

À n'utiliser que si vous restez bloqué à l'exercice 2, étape 2, après les indices.

**À faire :** ouvrez `Dockerfile` avec `micro Dockerfile`, effacez son contenu (`Ctrl+A` puis `Suppr`), collez le fichier ci-dessous, enregistrez (`Ctrl+S`) et quittez (`Ctrl+Q`). Reprenez à l'étape 3.

```dockerfile
# syntax=docker/dockerfile:1
# --- Étape 1 : construction (installe les dépendances dans un environnement virtuel) ---
FROM python:3.13-alpine3.22 AS build
WORKDIR /build
COPY requirements.txt .
# Le jeton n'existe que le temps de ce RUN, dans /run/secrets/jeton : il n'entre dans aucune couche
RUN --mount=type=secret,id=jeton,required=true \
    echo "Jeton lu : $(wc -c < /run/secrets/jeton) octets (simulation)" \
 && python -m venv /opt/venv \
 && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

# --- Étape 2 : exécution (Python, l'environnement virtuel et app.py, rien d'autre) ---
FROM python:3.13-alpine3.22
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PATH="/opt/venv/bin:$PATH"
# Applique les correctifs Alpine publiés depuis la fabrication de l'image de base, puis crée l'utilisateur
RUN apk upgrade --no-cache \
 && addgroup -S -g 10001 app && adduser -S -D -H -u 10001 -G app app
WORKDIR /app
COPY --from=build /opt/venv /opt/venv
COPY app.py .
USER 10001:10001
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2)"]
ENTRYPOINT ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "app:app"]
```

Et un `.dockerignore` qui convient :

```text
.env
env.demo
jeton-prive.txt
Dockerfile*
.dockerignore
.git
__pycache__/
*.pyc
secrets/
```

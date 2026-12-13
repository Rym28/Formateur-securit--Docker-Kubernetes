# Énoncé corrigé — Atelier 04 : Durcir le Dockerfile et l'exécution d'un conteneur Docker

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Retrouver**, comme un attaquant, les secrets laissés dans une image : variable `ENV`, fichier copié, fichier « supprimé ».
* **Durcir un Dockerfile**, puis construire l'image : base minimale, build multi-étapes, utilisateur non-root, secret de build, `.dockerignore`.
* **Appliquer** la même démarche au Dockerfile du vrai backend du Campus, et **mesurer** le gain.
* **Lancer** le conteneur avec les bonnes options : lecture seule, sans capabilities, limites, port sur la boucle locale.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Les commandes sont données, **sauf quelques trous `___`** à compléter. Le commentaire `#` au-dessus de la commande dit ce qu'elle doit faire.
* Dans les fichiers YAML, remplacez chaque **`???`** : le tableau sous la consigne dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Le **Résultat attendu** vous dit si votre commande est juste. Bloqué ? Ouvrez l'indice, relisez le cours, puis demandez au formateur.
* Répondez enfin aux questions.
* Les secrets de cet atelier sont **factices** (`FAUX-…`).

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/04-Durcir-Image-Execution-Docker/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Une petite API de l'Université Horizon est livrée avec un Dockerfile écrit « pour que ça marche ». Un prestataire a reçu l'image pour un test. Que peut-il en tirer ?

| Le Dockerfile de départ | Le risque |
| :--- | :--- |
| `FROM python:3` | une image d'un gigaoctet : des centaines de paquets inutiles, autant de failles |
| `ENV API_KEY=…` | la clé est lisible par quiconque tire l'image |
| `COPY . .` | le `.env` du développeur part dans l'image |
| `RUN rm jeton-prive.txt` | le fichier reste dans la couche précédente |
| pas de `USER` | l'application tourne en root |

On suit l'ordre de fabrication d'une image : on **durcit le Dockerfile**, on **construit**, puis on **lance** le conteneur avec les bonnes options. La validation de l'image (analyse, registre, pipeline) vient à l'Atelier 05.

```text
 Dockerfile ──► Dockerfile durci ──► docker build ──► image ──► (Atelier 05 : image validée ──► déploiement)
   ex. 1           ex. 2 et 3            ex. 2 et 3                           ex. 4 : exécution durcie ici
```

---

## Étape 0 : Préparer le dossier

**Objectif :** préparer l'application de démonstration et le fichier `.env` du développeur (valeurs factices).

**Terminal `lab`**

```bash
# Copie les fichiers de l'atelier dans ~/atelier04
cp -r ~/formation/ateliers/04-Durcir-Image-Execution-Docker/starter ~/atelier04

# Se place dans ce dossier
cd ~/atelier04

# Crée le .env du développeur à partir du modèle
cp env.demo .env

# Liste tout le contenu, fichiers cachés compris (-a)
ls -a
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`.env`, `Dockerfile`, `Dockerfile.durci`, `app.py`, `jeton-prive.txt`…

</div>

---

## Exercice 1 : Attaquer l'image de départ

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Tout ce qui entre dans une couche **y reste**, même si une instruction suivante le supprime.
* Une image est un **fichier qu'on peut ouvrir** : qui la tire peut lire tout son contenu.

</div>

**a) Objectif :** construire l'image de départ et mesurer son état : taille, mauvaises pratiques, failles graves.

**Terminal `lab`**

```bash
# Affiche le Dockerfile de départ
cat Dockerfile

# Construit l'image « atelier04/app:avant »
docker build -t atelier04/app:avant .

# Affiche la taille de l'image
docker images atelier04/app

# Liste les mauvaises pratiques du Dockerfile (hadolint)
hadolint Dockerfile

# Compte les failles graves de l'image (Trivy) (`-q` : sans barre de progression ; `--scanners vuln` : ne cherche que les failles connues)
trivy image -q --scanners vuln --severity HIGH,CRITICAL atelier04/app:avant | grep -B2 "^Total"
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

![Terminal lab : l'image de départ pèse 1,72 Go ; hadolint donne cinq remarques (DL3008, DL3009, DL3015, DL3042, DL3025) ; Trivy trouve 487 failles graves dans le système Debian et 1 dans les paquets Python](images/atelier04-04-mesure-depart.png)

Comment lire ces trois sorties :

| Sortie | Ce qu'elle dit |
| :--- | :--- |
| `DISK USAGE 1.72GB` | la place que l'image occupe sur le disque de `lab` (`CONTENT SIZE` : son contenu compressé, celui qui voyage vers un registre) |
| `Dockerfile:11 DL3008 warning: Pin versions…` | une remarque hadolint : le **fichier et la ligne**, le **code de la règle** (`DL…`, à chercher dans sa documentation), le **niveau** (`error`, `warning`, `info`), puis le conseil |
| `atelier04/app:avant (debian 13.8)` puis `Total: 487 (HIGH: 482, CRITICAL: 5)` | la première partie du rapport : le **système** de l'image (Debian), et ses failles graves |
| `Python (python-pkg)` puis `Total: 1 (HIGH: 1, CRITICAL: 0)` | la seconde partie : les **bibliothèques Python** de l'application |

`grep -B2 "^Total"` garde chaque ligne qui commence par `Total`, avec les deux lignes au-dessus : le nom de sa partie. Presque toutes les failles viennent du système : une Debian complète, avec des centaines de paquets dont l'application ne se sert pas. Vos nombres peuvent différer : la base de Trivy change chaque jour.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Relisez le Dockerfile : relevez **trois** lignes qui posent un problème de sécurité, et dites pourquoi en une phrase pour chacune.
2. Sans lancer le conteneur : sous quel utilisateur tournera l'application ? Quelle ligne manque pour le savoir ?
3. L'image pèse environ 1,7 Go pour une petite application Python. D'où vient ce poids ?
4. Parmi les remarques de hadolint, laquelle vous semble la plus importante pour la sécurité ? Pourquoi ?

</div>

<details class="tip" markdown>
<summary><strong>Indice pour répondre</strong></summary>

* Question 1 : le tableau « Contexte Métier », en haut de l'énoncé, donne des pistes. Pour chaque ligne, demandez-vous : « qu'est-ce qu'un attaquant y gagne ? ».
* Question 2 : une seule instruction change l'utilisateur dans un Dockerfile (cours, « Pas 3 · Lire un Dockerfile »). Est-elle présente ?
* Question 3 : regardez la ligne `FROM`, puis la ligne `apt-get install` (cours, « Réduire la surface d'attaque : image minimale »).
* Question 4 : chaque remarque hadolint a un code (`DL…`) et une phrase (cours, « Construire sans fuite »). Choisissez celle qui laisse entrer le plus de failles, et dites pourquoi.

</details>

**b) Objectif :** retrouver les secrets de l'image comme le ferait le prestataire : dans les métadonnées, dans l'historique, puis dans les fichiers ; et voir sous quel utilisateur elle tourne.

L'image est lourde et pleine de failles. Mais le prestataire qui la reçoit cherche d'abord autre chose : **ce qu'elle contient de secret**. Une image se partage telle quelle : tout ce qui est dedans est lisible par qui l'a récupérée, sans rien lancer.

**Terminal `lab`**

```bash
# À compléter : cherche la clé d'API dans les métadonnées de l'image
docker inspect atelier04/app:avant | grep API_KEY

# À compléter : affiche les dernières instructions de construction, couche par couche (on y voit le « rm » du jeton)
docker history atelier04/app:avant | head -6

# Affiche l'utilisateur du conteneur (`--rm` : supprime le conteneur quand il s'arrête)
docker run --rm atelier04/app:avant whoami

# Affiche le .env embarqué par « COPY . . »
docker run --rm atelier04/app:avant cat /app/.env
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Une instruction `ENV` est gravée dans les **métadonnées** de l'image : la commande qui affiche tout le détail d'une image ou d'un conteneur les montre en clair.
* `docker history` liste les couches d'une image.

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
  "API_KEY=FAUX-cle-api-demo-0000"
…
root
DB_PASSWORD=FAUX-mot-de-passe-demo-0000
API_KEY=FAUX-cle-api-demo-0000
```

| Commande | Ce qu'elle montre | Pourquoi c'est une fuite |
| :--- | :--- | :--- |
| la première (métadonnées) | `"API_KEY=FAUX-cle-api-demo-0000"`, la variable écrite par `ENV` | les métadonnées voyagent avec l'image : qui a l'image a la clé |
| la deuxième (historique) | une ligne par instruction de construction (colonne `CREATED BY`) avec la taille ajoutée (`SIZE`) ; on y lit `RUN … rm /app/jeton-prive.txt` | l'historique dit à l'attaquant où chercher : un fichier ajouté, puis supprimé |
| `whoami` | `root` | l'application tournera avec tous les droits du conteneur |
| `cat /app/.env` | `DB_PASSWORD=…`, `API_KEY=…` | `COPY . .` a embarqué le fichier `.env` du développeur |

</details>

![Terminal lab : image de départ de 1,72 Go, 488 failles graves, clé d'API visible, root, fichier .env dans l'image](images/atelier04-01-image-depart.png)

**c) Objectif :** prouver qu'un fichier « supprimé » reste lisible dans une couche de l'image.

L'historique montre que le Dockerfile copie le jeton (`COPY . .`), s'en sert, puis l'efface (`RUN rm`). Mais une image est un **empilement de couches** : chaque instruction en ajoute une, et une couche ne se modifie plus. Le `rm` ajoute une couche qui **cache** le fichier, sans l'effacer de la couche du dessous. Vérifions-le.

**Terminal `lab`**

```bash
# Affiche le script (chaque étape est commentée)
cat chercher-jeton.sh

# Lance le script
bash chercher-jeton.sh
```

Ce que fait `chercher-jeton.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Dossier | crée `~/fouille04` et s'y place | ne rien mélanger avec l'atelier |
| 2. Export | `docker save … | tar -x` : l'image devient une archive, chaque couche un fichier | on lit l'image comme un attaquant qui l'a récupérée |
| 3. Fouille | pour chaque couche listée dans `manifest.json` (lu avec `jq`), extrait `app/jeton-prive.txt` s'il y est | un fichier « supprimé » plus haut reste dans la couche qui l'a ajouté |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`FAUX-JETON-DEPOT-PRIVE-demo-0000` : le `RUN rm` n'a rien effacé.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un secret est entré dans une image publiée. Suffit-il de reconstruire l'image sans lui ? Que faut-il faire d'abord ?
2. Combien de failles graves venaient de paquets dont l'application n'a pas besoin ?

</div>

---

## Exercice 2 : Construire l'image durcie

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le **build multi-étapes** sépare la construction (outils, jeton) de l'exécution (le strict nécessaire).
* Un **secret de build** (`--mount=type=secret`) n'existe que le temps d'une instruction : il n'entre dans aucune couche.

</div>

**a) Objectif :** compléter le Dockerfile durci (multi-étapes, utilisateur non root) et la liste des fichiers à ne jamais envoyer à Docker.

| Fichier, ligne | Remplacez `???` par |
| :--- | :--- |
| `Dockerfile.durci` : `FROM … AS ???` | le nom de l'étape de **construction** |
| `Dockerfile.durci` : `COPY --from=???` | la même étape : on n'en garde que l'environnement Python |
| `Dockerfile.durci` : `USER ???` | l'utilisateur et le groupe créés par `addgroup` et `adduser` deux lignes plus haut (numéros) |
| `dockerignore.durci` : `???` | le fichier du développeur qui contient ses secrets locaux (vous l'avez créé à l'étape 0) |

**À faire :** dans `micro` (commande ci-dessous), remplacez chaque `???` comme le dit le tableau, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

<details class="tip" markdown>
<summary><strong>Indice : les squelettes des fichiers</strong></summary>

`Dockerfile.durci`

```dockerfile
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

`dockerignore.durci`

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

</details>

**Terminal `lab`**

```bash
# Ouvre le Dockerfile durci : remplacez les trois ???, puis Ctrl+S et Ctrl+Q
micro Dockerfile.durci

# Ouvre la liste des fichiers à exclure : remplacez le ???, puis Ctrl+S et Ctrl+Q
micro dockerignore.durci

# Vérifie qu'il ne reste aucun ??? dans les deux fichiers (deux fois 0)
grep -c '???' Dockerfile.durci dockerignore.durci

# Installe cette liste sous le nom .dockerignore
cp dockerignore.durci .dockerignore
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un build multi-étapes donne un **nom** à sa première étape avec `AS` ; l'étape finale y reprend un résultat avec `COPY --from=` suivi de ce même nom.
* `USER` attend `UID:GID` : regardez les options `-u` et `-g` de la ligne `addgroup … adduser`.
* Le fichier oublié par `COPY . .` dans l'image de départ, vous l'avez lu à l'exercice 1 avec `cat /app/…`.

</details>

| Dans `Dockerfile.durci` | Ce que ça protège |
| :--- | :--- |
| `FROM python:3.13-alpine3.22`, deux fois | une base minimale et épinglée : moins de paquets, moins de failles |
| `AS build` puis `COPY --from=build` | seul l'environnement Python construit passe dans l'image finale |
| `RUN --mount=type=secret,id=jeton` | le jeton sert à l'installation sans être écrit dans une couche |
| `apk upgrade` | les correctifs publiés depuis la sortie de l'image de base |
| `COPY app.py .` | on copie un fichier précis, pas tout le dossier |
| `USER 10001:10001` | l'application ne tourne plus en root |
| `HEALTHCHECK`, `ENTRYPOINT` en JSON | santé surveillée, serveur de production (gunicorn) |

**b) Objectif :** construire l'image durcie en prêtant le jeton comme **secret de build**, sans qu'il entre dans une couche.

**Terminal `lab`**

```bash
# Construit l'image ; --secret prête le jeton au seul RUN qui le demande
docker build -f Dockerfile.durci --secret id=jeton,src=jeton-prive.txt -t atelier04/app:apres .

# Relance hadolint sur le Dockerfile durci
hadolint Dockerfile.durci
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

la construction se termine, puis hadolint n'affiche **rien** (aucune remarque).

</div>

**c) Objectif :** vérifier l'intérieur de l'image durcie : son contenu, son utilisateur, et l'absence du jeton.

**Terminal `lab`**

```bash
# Liste le contenu de /app dans l'image durcie (`--entrypoint` : remplace le programme que l'image lance par défaut ; `ls -A` : liste aussi les fichiers cachés)
docker run --rm --entrypoint ls atelier04/app:apres -A /app

# Affiche l'utilisateur du conteneur
docker run --rm --entrypoint id atelier04/app:apres

# Cherche un fichier « jeton… » partout dans l'image (les erreurs sont masquées) (`find / -name` : cherche un nom de fichier sur tout le disque)
docker run --rm --entrypoint find atelier04/app:apres / -name "jeton*" 2>/dev/null
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`app.py` seul, puis `uid=10001(app) gid=10001(app) groups=10001(app)`, puis **aucune ligne** pour la recherche : le jeton n'est nulle part.

</div>

**d) Objectif :** mesurer le gain : taille, utilisateur par défaut et failles graves des deux images.

**Terminal `lab`**

```bash
# Compare la taille des deux images
docker images atelier04/app

# Affiche l'utilisateur par défaut de l'image durcie
docker inspect atelier04/app:apres | grep '"User"'

# Compte les failles graves de l'image durcie
trivy image -q --scanners vuln --severity HIGH,CRITICAL atelier04/app:apres | grep "^Total"
```

<details class="success" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
atelier04/app:apres   …   111MB
atelier04/app:avant   …   1.72GB
            "User": "10001:10001",
Total: 1 (HIGH: 1, CRITICAL: 0)     ← ou aucune ligne « Total » s'il ne reste aucune faille
```

Le nombre exact varie avec la base de Trivy du jour : il passe de plusieurs centaines à presque rien.

</details>

![Terminal lab : image durcie de 111 Mo, utilisateur 10001, aucun jeton, aucune faille grave](images/atelier04-02-image-durcie.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Notez le tableau avant / après : taille, utilisateur, failles graves, secrets trouvés.
2. Dans vos propres Dockerfiles, quelle ligne de ce tableau manque le plus souvent ?

</div>

---

## Exercice 3 : Durcir le Dockerfile du backend du Campus

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le durcissement corrige les failles du **système** de l'image ; celles des **bibliothèques** demandent une mise à jour du code.

</div>

**a) Objectif :** préparer un dossier de travail pour le backend du Campus.

**Terminal `lab`**

```bash
# Crée le dossier du backend durci
mkdir -p ~/backend-durci

# Copie le code du backend du Campus
cp -r ~/formation/campus-app/backend ~/backend-durci/

# Copie le Dockerfile durci à compléter, son .dockerignore et le script de comptage des failles
cp ~/formation/ateliers/04-Durcir-Image-Execution-Docker/starter-backend/* ~/backend-durci/

# Se place dans le dossier
cd ~/backend-durci

# Affiche le Dockerfile actuel du backend
cat backend/Dockerfile
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

un Dockerfile court. Repérez ce qui manque : `USER`, image d'exécution minimale.

</div>

**b) Objectif :** compléter le Dockerfile durci du backend, l'installer à la place de l'ancien, puis lancer la construction (3 à 5 minutes).

Le Dockerfile durci est presque complet. Dans sa seconde étape, deux valeurs sont à écrire :

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro Dockerfile.durci
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `COPY --from=???` | le nom donné à l'étape de **construction** avec `AS`, en tête du fichier |
| `USER ???` | l'utilisateur et le groupe créés par `addgroup` et `adduser` juste au-dessus (numéros `UID:GID`) |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```dockerfile
# --- Étape 2 : exécution (un JRE minimal, le JAR, rien d'autre) ---
FROM eclipse-temurin:21-jre-alpine
# Correctifs publiés depuis la sortie de l'image de base, puis un utilisateur dédié
RUN apk upgrade --no-cache \
 && addgroup -S -g 10001 campus && adduser -S -D -H -u 10001 -G campus campus
WORKDIR /app
# Le JAR appartient à root : l'application peut le lire, pas le modifier
COPY --from=build /workspace/target/campus-backend-0.0.1-SNAPSHOT.jar /app/app.jar
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=60s --retries=3 \
  CMD wget -q -O- http://127.0.0.1:8080/actuator/health/liveness || exit 1
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/app.jar"]
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' Dockerfile.durci

# Renomme l'ancien Dockerfile, pour comparer
mv backend/Dockerfile backend/Dockerfile.avant

# Installe le Dockerfile durci
cp Dockerfile.durci backend/Dockerfile

# Installe le .dockerignore (ce qui n'entre pas dans l'image)
cp dockerignore.durci backend/.dockerignore

# Construit l'image durcie
docker build -t campus/backend:1.1.0 backend
```


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Multi-étapes : la première étape porte un nom (`FROM … AS nom`) ; la seconde y reprend le JAR avec `COPY --from=nom`.
* `USER` attend `UID:GID` : lisez les options `-u` et `-g` de `addgroup` et `adduser`. Vous avez fait la même chose à l'exercice 2.

</details>

**c) Objectif :** pendant la construction, dans un **second** terminal (ouvrez-le avec `ssh lab`), mesurer ce qui a changé entre les deux Dockerfiles, et ce qu'en pense `hadolint`.

**Terminal `lab`** (second terminal)

```bash
# Se place dans le dossier de l'atelier
cd ~/backend-durci

# Affiche les différences entre l'ancien et le nouveau Dockerfile
diff backend/Dockerfile.avant backend/Dockerfile

# Relit l'ancien Dockerfile (aucune sortie = aucune remarque)
hadolint backend/Dockerfile.avant

# Relit le nouveau
hadolint backend/Dockerfile
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

le `diff` montre l'image d'exécution alpine, `apk upgrade`, l'utilisateur `10001` et `HEALTHCHECK`. Pour le lire : `<` est une ligne de l'**ancien** fichier, `>` une ligne du **nouveau** ; `7,9c13,17` veut dire « les lignes 7 à 9 de l'ancien sont remplacées (`c`, *change*) par les lignes 13 à 17 du nouveau » ; `a` marque des lignes ajoutées, `d` des lignes supprimées. Puis hadolint n'affiche **rien**, ni pour l'ancien ni pour le nouveau : l'ancien Dockerfile est **bien écrit**, mais pas sûr. hadolint relit l'**écriture** (versions, cache, forme des commandes) ; il ne signale ni l'absence de `USER`, ni une image d'exécution trop complète. Pour la sécurité, il faut aussi lire le Dockerfile, et scanner l'image.

</div>

**d) Objectif :** connaître le point de départ : l'utilisateur et la taille de l'image publiée aujourd'hui.

Pour mesurer un gain, il faut un point de départ : l'image du backend que l'équipe publie aujourd'hui, `regaieg/campus:backend-1.0.0`. Le premier `docker run` la télécharge (quelques secondes).

**Terminal `lab`** (second terminal)

```bash
# Affiche l'utilisateur de l'image actuelle
docker run --rm --entrypoint id regaieg/campus:backend-1.0.0

# Affiche sa taille
docker images regaieg/campus:backend-1.0.0
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`uid=0(root) gid=0(root) groups=0(root)` : l'image publiée tourne en **root**. Puis une ligne `regaieg/campus:backend-1.0.0 … 560MB`.

</div>

Notez l'utilisateur et la taille : vous les comparerez à la nouvelle image.

**e) Objectif :** vérifier la nouvelle image : utilisateur non root, et JAR non modifiable.

**Terminal `lab`**

```bash
# Affiche l'utilisateur de la nouvelle image
docker run --rm --entrypoint id campus/backend:1.1.0

# Essaie de modifier le JAR de l'application
docker run --rm --entrypoint touch campus/backend:1.1.0 /app/app.jar
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`uid=10001(campus) gid=10001(campus) groups=10001(campus)`, puis `touch: /app/app.jar: Permission denied`.

</div>

**f) Objectif :** mesurer le gain en failles graves corrigeables, dans le **système** (`os`) puis dans les **bibliothèques** (`library`), avant puis après.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat compter-failles.sh

# Compte les failles de l'image actuelle
bash compter-failles.sh regaieg/campus:backend-1.0.0

# Compte les failles de la nouvelle image
bash compter-failles.sh campus/backend:1.1.0
```

Ce que fait `compter-failles.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| Deux passes | `--pkg-types os`, puis `--pkg-types library` | séparer le système (corrigé par le Dockerfile) des bibliothèques (corrigées par les développeurs) |
| Scan | `trivy image … --severity HIGH,CRITICAL --ignore-unfixed --format json` | graves et corrigeables seulement, en JSON lisible par une machine |
| Comptage | `jq` additionne les failles de chaque partie du rapport | un seul nombre par ligne : `os`, puis `library` |

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
regaieg/campus:backend-1.0.0 os : 9
regaieg/campus:backend-1.0.0 library : 49
campus/backend:1.1.0 os : 0
campus/backend:1.1.0 library : 45
```

Les nombres changent avec la base de Trivy. Le système est propre ; les bibliothèques ne bougent presque pas.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi le durcissement du Dockerfile ne change-t-il presque rien aux failles des bibliothèques ? Qui doit les corriger ?

</div>

---

## Exercice 4 : Durcir l'exécution

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une bonne image ne suffit pas : les **options de lancement** décident de ce que peut faire un conteneur compromis.
* Un secret d'exécution se passe par un **fichier monté**, pas par une variable d'environnement.

</div>

**a) Objectif :** lancer l'image de départ comme l'équipe le fait aujourd'hui, et voir sur quelles adresses elle écoute.

**Terminal `lab`**

```bash
# Lance l'image de départ « par défaut », port 8081 publié (`--name` : donne un nom au conteneur)
docker run -d --name app-avant -p 8081:8000 atelier04/app:avant

# Montre l'adresse d'écoute du port 8081 (`ss -tln` : les ports TCP en écoute, en chiffres)
ss -tln | grep 8081
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0.0.0.0:8081` : le port écoute sur toutes les adresses.

</div>

**b) Objectif :** mesurer ce qu'un attaquant aurait dans ce conteneur : son utilisateur, les pouvoirs de root (capabilities), le droit de modifier le code.

**Terminal `lab`**

```bash
# Affiche l'utilisateur du conteneur
docker exec app-avant id

# Affiche les capabilities du processus (0000000000000000 = aucune)
docker exec app-avant grep CapEff /proc/1/status

# Essaie de modifier le code de l'application (aucune erreur = modifiable)
docker exec app-avant sh -c 'echo "# modifié" >> /app/app.py'

# Supprime ce conteneur
docker rm -f app-avant
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`uid=0(root)`, puis `CapEff:	00000000a80425fb`, et aucune erreur : le code est modifiable.

`CapEff` est la liste des **pouvoirs de root** (*capabilities*) dont dispose le processus, écrite en hexadécimal : chaque bit est un pouvoir. `a80425fb` correspond aux 14 pouvoirs que Docker donne par défaut : changer le propriétaire d'un fichier, tuer un processus, ouvrir un port inférieur à 1024, fabriquer des paquets réseau bruts… `0000000000000000` voudrait dire : aucun.

</div>

**c) Objectif :** ranger le secret d'exécution (factice) dans un fichier hors de l'image, lisible par l'utilisateur 10001 seul.

À l'exercice 1, la clé d'API était **dans l'image** : tous ceux qui ont l'image l'ont. Passée en variable (`-e API_KEY=…`), elle serait visible avec `docker inspect`. On la range donc dans un **fichier hors de l'image**, que l'on montera en lecture seule au lancement (étape d), lisible par le seul utilisateur de l'application.

**Terminal `lab`**

```bash
# Crée le dossier des secrets
mkdir -p secrets

# Écrit la clé factice dans un fichier
echo "FAUX-cle-api-runtime-0000" > secrets/cle_api

# Donne le fichier à l'utilisateur 10001
sudo chown 10001:10001 secrets/cle_api

# Le rend lisible par son seul propriétaire
sudo chmod 400 secrets/cle_api

# Vérifie le propriétaire et les droits du fichier (`-l` : le détail de chaque fichier)
ls -l secrets/cle_api
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`-r-------- 1 10001 10001 26 … secrets/cle_api` : lecture seule (`r`), pour le seul propriétaire, l'utilisateur `10001` ; personne d'autre, pas même vous, ne peut le lire sans `sudo`.

</div>

**d) Objectif :** lancer l'image durcie avec toutes les protections. C'est **une seule** commande, écrite sur plusieurs lignes (une option par ligne, expliquée dans le tableau ci-dessous) : complétez-la, puis copiez-la en entier.

**Terminal `lab`**

```bash
# À compléter (trois trous) : lance l'image durcie avec toutes les protections (`--security-opt no-new-privileges` : le processus ne peut pas gagner de droits)
docker run -d --name app-durcie \
  --read-only \
  --tmpfs /tmp:rw,noexec,nosuid,size=16m \
  --cap-drop ALL \
  --security-opt no-new-privileges \
  --user 10001:10001 \
  --memory 128m \
  --cpus 0.5 \
  --pids-limit 64 \
  -p 127.0.0.1:8081:8000 \
  -v ~/atelier04/secrets/cle_api:/run/secrets/cle_api:ro \
  -e API_KEY_FILE=/run/secrets/cle_api \
  atelier04/app:apres
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* La racine du conteneur doit être **en lecture seule**, avec seulement `/tmp` inscriptible en mémoire : l'option est sur la slide « Verrouiller le système de fichiers ».
* `--user` reprend l'utilisateur et le groupe que vous avez écrits dans `USER` du Dockerfile durci.
* Le port ne doit être joignable que depuis la machine elle-même : quelle adresse écrire devant les deux ports ?

</details>

| Option | Ce qu'elle empêche |
| :--- | :--- |
| `___` + `--tmpfs /tmp` (racine en lecture seule) | modifier le code ou déposer un outil ; seul `/tmp` est inscriptible, sans exécution |
| `--cap-drop ALL`, `no-new-privileges` | utiliser les pouvoirs de root, ou en regagner par un programme `setuid` |
| `--user ___` | tourner en root, même si l'image l'oubliait |
| `--memory`, `--cpus`, `--pids-limit` | affamer la machine (minage, fork bomb) |
| `-p ___:…` | exposer l'API au réseau |
| `-v …:ro` + `API_KEY_FILE` | lire la clé avec `docker inspect` ou dans `env` |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

une longue suite de 64 chiffres et lettres : l'**identifiant** du conteneur, lancé en arrière-plan (`-d`). Un message `docker: …` à la place : une option est mal écrite, relisez les trois trous.

</div>

**e) Objectif :** vérifier que l'application fonctionne et qu'elle n'écoute que sur la machine elle-même.

**Terminal `lab`**

```bash
# Interroge l'application (rien ? attendez 3 secondes que gunicorn démarre, puis relancez)
curl -s 127.0.0.1:8081/

# Montre l'adresse d'écoute du port 8081
ss -tln | grep 8081
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`{"cle_api_configuree":true,"service":"atelier04-api","uid":10001}`, puis `127.0.0.1:8081`.

</div>

**f) Objectif :** prouver que chaque protection tient : aucune capability, aucun regain de privilèges, code non modifiable, clé absente des variables.

**Terminal `lab`**

```bash
# Affiche les capabilities du processus
docker exec app-durcie grep CapEff /proc/1/status

# Vérifie que le processus ne peut pas regagner de privilèges (1 = bloqué)
docker exec app-durcie grep NoNewPrivs /proc/1/status

# Essaie de modifier le code de l'application
docker exec app-durcie sh -c 'echo x >> /app/app.py'

# Cherche la clé dans les variables du conteneur
docker inspect app-durcie | grep API_KEY
```

<details class="success" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
CapEff:	0000000000000000
NoNewPrivs:	1
sh: can't create /app/app.py: Permission denied
                "API_KEY_FILE=/run/secrets/cle_api",
```

Les variables ne contiennent que le **chemin** du fichier, pas la clé.

</details>

![Terminal lab : port limité à 127.0.0.1, aucune capacité, NoNewPrivs, code en lecture seule, clé passée par fichier](images/atelier04-03-execution-durcie.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans Kubernetes, ces options deviennent le `securityContext` et les `resources` d'un pod. Lesquelles avez-vous déjà en production ?

</div>

---

## À retenir

* Un secret entré dans une couche **y reste** : on le **révoque**, puis on reconstruit.
* Image durcie : base minimale **épinglée**, multi-étapes, `COPY` précis, `.dockerignore`, **`USER` non-root**, secrets de build.
* Exécution durcie : lecture seule, `--cap-drop ALL`, `no-new-privileges`, limites, port sur `127.0.0.1`, secret par **fichier**.

L'Atelier 05 reprend ce Dockerfile durci et **valide** l'image : registre privé, barrière d'analyse, inventaire, pipeline, puis déploiement dans k3s.

---

## Critères de Validation (Checklist)

- [ ] Vous avez retrouvé la clé, le `.env` et le jeton « supprimé » dans l'image de départ.
- [ ] `atelier04/app:apres` tourne en `10001`, ne contient pas le jeton, et `hadolint` ne dit rien.
- [ ] `app-durcie` répond sur `127.0.0.1:8081` avec `CapEff: 0000000000000000`.
- [ ] `campus/backend:1.1.0` tourne en `uid=10001`, avec 0 faille système grave corrigeable.
- [ ] Le tableau avant / après est rempli.

---

## Nettoyage

**Objectif :** remettre la machine propre : conteneur, images et dossiers de l'atelier supprimés.

**Terminal `lab`**

```bash
# Supprime le conteneur durci
docker rm -f app-durcie

# Supprime les images de l'atelier
docker rmi atelier04/app:avant atelier04/app:apres campus/backend:1.1.0

# Revient au dossier personnel
cd ~

# Supprime les dossiers (sudo : le secret appartient à l'utilisateur 10001) (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
sudo rm -rf ~/atelier04 ~/fouille04 ~/backend-durci
```

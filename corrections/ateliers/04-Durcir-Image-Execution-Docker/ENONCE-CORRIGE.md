# Énoncé corrigé — Atelier 04 : Durcir l'image et l'exécution d'un conteneur Docker

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Retrouver**, comme un attaquant, les secrets laissés dans une image : variable `ENV`, fichier copié, fichier « supprimé ».
* **Construire** une image durcie : base minimale, build multi-étapes, utilisateur non-root, secret de build, `.dockerignore`.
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

# Compte les failles graves de l'image (Trivy)
trivy image -q --scanners vuln --severity HIGH,CRITICAL atelier04/app:avant | grep "^Total"
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`1.72GB`, plusieurs remarques hadolint, puis `Total: 4xx (HIGH: 48x, CRITICAL: …)` : plusieurs centaines de failles.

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

**b) Objectif :** retrouver les secrets de l'image comme le ferait le prestataire : dans les métadonnées, dans l'historique, puis dans les fichiers.

**Terminal `lab`**

```bash
# À compléter : cherche la clé d'API dans les métadonnées de l'image
docker inspect atelier04/app:avant | grep API_KEY

# À compléter : affiche les dernières instructions de construction, couche par couche (on y voit le « rm » du jeton)
docker history atelier04/app:avant | head -6

# Affiche l'utilisateur du conteneur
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

</details>

![Terminal lab : image de départ de 1,72 Go, 488 failles graves, clé d'API visible, root, fichier .env dans l'image](images/atelier04-01-image-depart.png)

**c) Objectif :** prouver qu'un fichier « supprimé » reste lisible dans une couche de l'image.

**Terminal `lab`**

```bash
# Affiche le script (chaque étape est commentée)
cat chercher-jeton.sh

# Lance le script
bash chercher-jeton.sh
```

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
# Liste le contenu de /app dans l'image durcie
docker run --rm --entrypoint ls atelier04/app:apres -A /app

# Affiche l'utilisateur du conteneur
docker run --rm --entrypoint id atelier04/app:apres

# Cherche un fichier « jeton… » partout dans l'image (les erreurs sont masquées)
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

## Exercice 3 : Durcir l'exécution

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une bonne image ne suffit pas : les **options de lancement** décident de ce que peut faire un conteneur compromis.
* Un secret d'exécution se passe par un **fichier monté**, pas par une variable d'environnement.

</div>

**a) Objectif :** lancer l'image de départ comme l'équipe le fait aujourd'hui, et voir sur quelles adresses elle écoute.

**Terminal `lab`**

```bash
# Lance l'image de départ « par défaut », port 8081 publié
docker run -d --name app-avant -p 8081:8000 atelier04/app:avant

# Montre l'adresse d'écoute du port 8081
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

`uid=0(root)`, une valeur `CapEff` **non nulle**, et aucune erreur : le code est modifiable.

</div>

**c) Objectif :** ranger le secret d'exécution (factice) dans un fichier hors de l'image, lisible par l'utilisateur 10001 seul.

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
```

**d) Objectif :** lancer l'image durcie avec toutes les protections. C'est **une seule** commande, écrite sur plusieurs lignes (une option par ligne, expliquée dans le tableau ci-dessous) : complétez-la, puis copiez-la en entier.

**Terminal `lab`**

```bash
# À compléter (trois trous) : lance l'image durcie avec toutes les protections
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

**f) Objectif :** prouver que chaque protection tient : aucune capability, code non modifiable, clé absente des variables.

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

L'Atelier 05 applique la même démarche au vrai backend du Campus, puis ajoute un registre privé et une politique d'analyse.

---

## Critères de Validation (Checklist)

- [ ] Vous avez retrouvé la clé, le `.env` et le jeton « supprimé » dans l'image de départ.
- [ ] `atelier04/app:apres` tourne en `10001`, ne contient pas le jeton, et `hadolint` ne dit rien.
- [ ] `app-durcie` répond sur `127.0.0.1:8081` avec `CapEff: 0000000000000000`.
- [ ] Le tableau avant / après est rempli.

---

## Nettoyage

**Objectif :** remettre la machine propre : conteneur, images et dossiers de l'atelier supprimés.

**Terminal `lab`**

```bash
# Supprime le conteneur durci
docker rm -f app-durcie

# Supprime les deux images
docker rmi atelier04/app:avant atelier04/app:apres

# Revient au dossier personnel
cd ~

# Supprime les dossiers (sudo : le secret appartient à l'utilisateur 10001)
sudo rm -rf ~/atelier04 ~/fouille04
```

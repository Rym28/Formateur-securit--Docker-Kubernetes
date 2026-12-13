# Atelier 04bis : Durcir l'image et l'exécution d'un conteneur Docker (version mission)

### Objectifs Pédagogiques :
* **Retrouver**, comme un attaquant, les secrets laissés dans une image : variable `ENV`, fichier copié, fichier « supprimé ».
* **Construire** une image durcie : base minimale, build multi-étapes, utilisateur non-root, secret de build, `.dockerignore`.
* **Lancer** le conteneur avec les bonnes options : lecture seule, sans capabilities, limites, port sur la boucle locale.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 04</strong></p>

Même application, mêmes objectifs que l'Atelier 04, mais **vous trouvez vous-même** les commandes clés : une enquête, une mission validée par des tests, des prédictions. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>


<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Cet atelier vous fait **travailler en sécurité**, pas seulement taper : une **enquête** (trouver les secrets), une **mission** (durcir l'image jusqu'à passer les tests), et des **prédictions** (dire avant de vérifier).
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** (`___` dans une commande, `???` dans un fichier).
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Le **Résultat attendu** vous dit si votre commande est juste. Bloqué ? Ouvrez l'indice, relisez le cours, puis demandez au formateur.
* Répondez enfin aux questions.
* Les secrets de cet atelier sont **factices** (`FAUX-…`).

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/04bis-Durcir-Image-Execution-Docker/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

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
cp -r ~/formation/ateliers/04bis-Durcir-Image-Execution-Docker/starter ~/atelier04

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

**b) Enquête :** vous êtes le prestataire qui a reçu l'image. Le Dockerfile cache **trois secrets**. Retrouvez-les tous, **dans l'image** (pas dans les fichiers du dossier).

**Avant de chercher**, relisez le Dockerfile et notez, pour chaque secret, **où** vous pensez le trouver.

| Secret à retrouver | Piste |
| :--- | :--- |
| 1. La clé d'API | une instruction `ENV` est gravée dans les **métadonnées** de l'image |
| 2. Le fichier `.env` du développeur | `COPY . .` a tout copié : un conteneur de cette image peut **afficher** ses fichiers |
| 3. Le jeton « supprimé » | `RUN rm` l'a retiré de la dernière couche, mais pas des couches **précédentes** |

**Terminal `lab`** : à vous de trouver les commandes. Notez chacune, avec ce qu'elle affiche : ce sont vos preuves.

<details class="tip" markdown>
<summary><strong>Indice 1 : quelles commandes ?</strong></summary>

* Secret 1 : la commande qui affiche **tout le détail** d'une image (cours, « Pas 6 · Entrer, comparer, inspecter »), filtrée avec `grep`.
* Secret 2 : `docker run --rm <image> <commande>` lance une commande dans un conteneur jetable. Quelle commande affiche un fichier ? Où est l'application dans l'image (`WORKDIR`) ?
* Secret 3 : la commande qui liste les **couches** montre l'instruction `rm`. Pour lire le fichier dans la couche d'avant, un script est fourni : `chercher-jeton.sh`. Lisez-le avant de le lancer.

</details>

<details class="tip" markdown>
<summary><strong>Indice 2 : les commandes, sans les options</strong></summary>

`docker inspect …` · `docker run --rm … cat …` · `docker history …` · `bash chercher-jeton.sh`

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu : les trois secrets</strong></summary>

```text
"API_KEY=FAUX-cle-api-demo-0000"                    ← secret 1, dans les métadonnées
DB_PASSWORD=FAUX-mot-de-passe-demo-0000             ← secret 2, le .env dans /app
API_KEY=FAUX-cle-api-demo-0000
FAUX-JETON-DEPOT-PRIVE-demo-0000                    ← secret 3, dans une couche précédente
```

Bonus : `docker run --rm atelier04/app:avant whoami` répond `root`.

</details>

![Terminal lab : image de départ de 1,72 Go, 488 failles graves, clé d'API visible, root, fichier .env dans l'image](images/atelier04-01-image-depart.png)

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

**Mission :** écrire l'image durcie `atelier04/app:apres`. Elle est **acceptée** quand elle passe les six tests de l'étape c).

**a) Compléter le Dockerfile durci et la liste des fichiers à exclure.**

Chaque `???` répond à une **exigence de sécurité**. À vous de trouver quoi écrire.

| Fichier, ligne avec `???` | Exigence de sécurité |
| :--- | :--- |
| `Dockerfile.durci` : `FROM ??? AS ???` (étape 1) | une base **minimale** et **épinglée** (version précise), et un **nom** pour cette étape de construction |
| `Dockerfile.durci` : `FROM ???` (étape 2) | la même base, pour l'exécution |
| `Dockerfile.durci` : `COPY --from=???` | ne reprendre de l'étape 1 que l'environnement Python construit |
| `Dockerfile.durci` : `COPY ??? .` | copier **un fichier précis**, pas tout le dossier |
| `Dockerfile.durci` : `USER ???` | ne **plus tourner en root** : l'utilisateur et le groupe créés deux lignes plus haut |
| `dockerignore.durci` : `???` | ne jamais envoyer à Docker le fichier des **secrets locaux** du développeur |

**Terminal `lab`**

```bash
# Ouvre le Dockerfile durci : remplacez les six ???, puis Ctrl+S et Ctrl+Q
micro Dockerfile.durci

# Ouvre la liste des fichiers à exclure : remplacez le ???, puis Ctrl+S et Ctrl+Q
micro dockerignore.durci

# Vérifie qu'il ne reste aucun ??? dans les deux fichiers (deux fois 0)
grep -c '???' Dockerfile.durci dockerignore.durci

# Installe cette liste sous le nom .dockerignore
cp dockerignore.durci .dockerignore
```

<details class="tip" markdown>
<summary><strong>Indice : le squelette du Dockerfile durci</strong></summary>

```dockerfile
# --- Étape 1 : construction (installe les dépendances dans un environnement virtuel) ---
FROM ??? AS ???
WORKDIR /build
COPY requirements.txt .
# Le jeton n'existe que le temps de ce RUN, dans /run/secrets/jeton : il n'entre dans aucune couche
RUN --mount=type=secret,id=jeton,required=true \
    echo "Jeton lu : $(wc -c < /run/secrets/jeton) octets (simulation)" \
 && python -m venv /opt/venv \
 && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

# --- Étape 2 : exécution (Python, l'environnement virtuel et app.py, rien d'autre) ---
FROM ???
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PATH="/opt/venv/bin:$PATH"
RUN apk upgrade --no-cache \
 && addgroup -S -g 10001 app && adduser -S -D -H -u 10001 -G app app
WORKDIR /app
COPY --from=??? /opt/venv /opt/venv
COPY ??? .
USER ???
EXPOSE 8000
HEALTHCHECK … (inchangé)
ENTRYPOINT ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "app:app"]
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : les valeurs</strong></summary>

* Base minimale et épinglée : l'image Python officielle en variante **alpine**, avec sa version : `python:3.13-alpine3.22` (`apk`, plus bas, est l'outil d'Alpine).
* Le nom de l'étape est libre, mais il doit être **le même** après `AS` et après `COPY --from=` (par exemple `build`).
* `USER` attend `UID:GID` : regardez les options `-u` et `-g` de la ligne `addgroup … adduser`.
* Le fichier de secrets locaux : celui que vous avez affiché à l'exercice 1 (secret 2).

</details>

**b) Construire l'image, en prêtant le jeton comme secret de build.**

**Terminal `lab`**

```bash
# À compléter : construit l'image ; --secret prête le fichier du jeton au seul RUN qui le demande
docker build -f Dockerfile.durci --secret id=jeton,src=___ -t atelier04/app:apres .
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `src=` attend le **fichier** qui contient le jeton, dans le dossier de l'atelier (`ls`).

</details>

**c) Passer les six tests d'acceptation.** Ces commandes sont données : ce sont les critères. Si un test échoue, revenez à votre Dockerfile, corrigez, reconstruisez (étape b), puis relancez les tests.

| N° | Exigence | Ce qui est attendu |
| :---: | :--- | :--- |
| 1 | Dockerfile sans mauvaise pratique | `hadolint` n'affiche **rien** |
| 2 | Pas de root | `uid=10001(app) gid=10001(app)` |
| 3 | Seulement l'application dans `/app` | `app.py`, et rien d'autre |
| 4 | Le jeton n'est nulle part | **aucune ligne** |
| 5 | Une image légère | moins de **200 Mo** (contre 1,72 Go) |
| 6 | Presque plus de failles graves | quelques-unes au plus, contre plusieurs centaines |

**Terminal `lab`**

```bash
# Test 1 : relit le Dockerfile durci
hadolint Dockerfile.durci

# Test 2 : l'utilisateur de l'image
docker run --rm --entrypoint id atelier04/app:apres

# Test 3 : le contenu de /app
docker run --rm --entrypoint ls atelier04/app:apres -A /app

# Test 4 : cherche un fichier « jeton… » partout dans l'image (erreurs masquées)
docker run --rm --entrypoint find atelier04/app:apres / -name "jeton*" 2>/dev/null

# Test 5 : la taille des deux images
docker images atelier04/app

# Test 6 : les failles graves de l'image durcie
trivy image -q --scanners vuln --severity HIGH,CRITICAL atelier04/app:apres | grep "^Total"
```

<details class="success" markdown>
<summary><strong>Résultat attendu : six tests réussis</strong></summary>

```text
                                                    ← test 1 : hadolint n'affiche rien
uid=10001(app) gid=10001(app) groups=10001(app)     ← test 2
app.py                                              ← test 3
                                                    ← test 4 : aucune ligne
atelier04/app:apres   …   111MB                     ← test 5
atelier04/app:avant   …   1.72GB
Total: 1 (HIGH: 1, CRITICAL: 0)                     ← test 6 (ou aucune ligne « Total »)
```

Le nombre exact de failles varie avec la base de Trivy du jour.

</details>

![Terminal lab : image durcie de 111 Mo, utilisateur 10001, aucun jeton, aucune faille grave](images/atelier04-02-image-durcie.png)

| Dans `Dockerfile.durci` | Ce que ça protège |
| :--- | :--- |
| `FROM python:3.13-alpine3.22`, deux fois | une base minimale et épinglée : moins de paquets, moins de failles |
| `AS build` puis `COPY --from=build` | seul l'environnement Python construit passe dans l'image finale |
| `RUN --mount=type=secret,id=jeton` | le jeton sert à l'installation sans être écrit dans une couche |
| `apk upgrade` | les correctifs publiés depuis la sortie de l'image de base |
| `COPY app.py .` | on copie un fichier précis, pas tout le dossier |
| `USER 10001:10001` | l'application ne tourne plus en root |
| `HEALTHCHECK`, `ENTRYPOINT` en JSON | santé surveillée, serveur de production (gunicorn) |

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

**b) Prédire, puis vérifier :** un attaquant a pris ce conteneur. **Avant de lancer les commandes**, écrivez votre prédiction pour chaque question. Puis vérifiez.

| Question | Votre prédiction |
| :--- | :--- |
| Sous quel utilisateur est-il ? | … |
| A-t-il des pouvoirs de root (des capabilities) ? | … |
| Peut-il modifier le code de l'application ? | … |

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

`uid=0(root)`, une valeur `CapEff` **non nulle**, et aucune erreur : le code est modifiable. Vos trois prédictions étaient-elles justes ? Laquelle vous a surpris ?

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

**d) Mission :** écrire la commande `docker run` qui lance l'image durcie avec **toutes** les protections ci-dessous. C'est **une seule** commande, sur plusieurs lignes : complétez les sept `___`, puis copiez-la en entier.

| Ligne | Protection exigée |
| :---: | :--- |
| 1 | la racine du conteneur en **lecture seule** (seul `/tmp` reste inscriptible, ligne suivante) |
| 2 | **aucune** capability (aucun pouvoir de root) |
| 3 | tourner sous l'utilisateur **10001**, groupe 10001, même si l'image l'oubliait |
| 4 | au plus **128 Mo** de mémoire |
| 5 | au plus **un demi** processeur |
| 6 | au plus **64** processus |
| 7 | le port joignable **depuis la machine seule** |

**Terminal `lab`**

```bash
# À compléter (sept trous, dans l'ordre du tableau) : lance l'image durcie avec toutes les protections
docker run -d --name app-durcie \
  ___ \
  --tmpfs /tmp:rw,noexec,nosuid,size=16m \
  --cap-drop ___ \
  --security-opt no-new-privileges \
  --user ___ \
  --memory ___ \
  --cpus ___ \
  --pids-limit ___ \
  -p ___:8081:8000 \
  -v ~/atelier04/secrets/cle_api:/run/secrets/cle_api:ro \
  -e API_KEY_FILE=/run/secrets/cle_api \
  atelier04/app:apres
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Ligne 1 : l'option est sur la slide « Verrouiller le système de fichiers ».
* Ligne 2 : la valeur qui retire toutes les capabilities est sur la slide « Isolation des Pods » (`capabilities.drop`).
* Ligne 3 : `UID:GID`, comme dans le `USER` de votre Dockerfile durci.
* Lignes 4 à 6 : cours, « Pas 8 · Limiter mémoire, CPU, processus » (`128m`, `0.5`…).
* Ligne 7 : l'adresse qui veut dire « la machine elle-même » (cours, « Pas 2 · Publier un port »).

</details>

| Option | Ce qu'elle empêche |
| :--- | :--- |
| racine en lecture seule + `--tmpfs /tmp` | modifier le code ou déposer un outil ; seul `/tmp` est inscriptible, sans exécution |
| `--cap-drop`, `no-new-privileges` | utiliser les pouvoirs de root, ou en regagner par un programme `setuid` |
| `--user` | tourner en root, même si l'image l'oubliait |
| `--memory`, `--cpus`, `--pids-limit` | affamer la machine (minage, fork bomb) |
| `-p 127.0.0.1:…` | exposer l'API au réseau |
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

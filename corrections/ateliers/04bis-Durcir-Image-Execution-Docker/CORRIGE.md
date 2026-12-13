# Corrigé — Atelier 04bis : Durcir le Dockerfile et l'exécution Docker

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (85 min)** : Étape 0 : 2 · Ex. 1 : 20 (dont 2 min de build) · Ex. 2 : 20 · Ex. 3 backend : 20 (build 3 à 5 min, en parallèle dans un second terminal) · Ex. 4 : 20.

---

## Exercice 1 : Attaquer l'image de départ

### Corrigé étape par étape

#### a) Construire l'image de départ et mesurer son état : taille, mauvaises pratiques, failles graves.

```bash
cat Dockerfile
docker build -t atelier04/app:avant .
docker images atelier04/app
hadolint Dockerfile
trivy image -q --scanners vuln --severity HIGH,CRITICAL atelier04/app:avant | grep -B2 "^Total"
```

#### b) Retrouver les secrets de l'image comme le ferait le prestataire : dans les métadonnées, dans l'historique, puis dans les fichiers.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

Résultat : `1.72GB`, plusieurs remarques hadolint, puis `Total: 4xx (HIGH: 48x, CRITICAL: …)` : plusieurs centaines de failles ; `FAUX-JETON-DEPOT-PRIVE-demo-0000` : le `RUN rm` n'a rien effacé.

Réponses (a, lire le Dockerfile et les mesures) :
1. Au choix, par exemple : `FROM python:3` (image complète, sans version précise) ; `ENV API_KEY=…` (la clé est gravée dans l'image, `docker inspect` l'affiche) ; `apt-get install gcc curl` (outils inutiles à l'exécution, utiles à un attaquant) ; `COPY . .` (tout le dossier part dans l'image, `.env` et jeton compris) ; `RUN rm` (ne supprime rien des couches précédentes) ; aucune ligne `USER`.
   > *À dire :* « Ce Dockerfile marche, et c'est le piège : chaque ligne a été écrite pour que ça marche, aucune pour que ce soit sûr. »
2. En **root** : il n'y a aucune ligne `USER`, donc l'utilisateur de l'image de base, root, est gardé.
   > *À dire :* « Pas de USER, c'est root. Une seule ligne aurait suffi à réduire les dégâts d'une intrusion. »
3. De l'image de base `python:3` (une Debian complète), plus `gcc` et `curl`, plus tout le dossier copié par `COPY . .`.
   > *À dire :* « On a emporté toute la maison pour une application de quelques lignes. Chaque kilo en trop, ce sont des failles en plus. »
4. Ouverte. hadolint affiche `DL3008` (paquets apt sans version), `DL3009` (listes apt gardées), `DL3015` (paquets superflus, sans `--no-install-recommends`), `DL3042` (cache pip gardé) et `DL3025` (`CMD` en forme texte). Bonnes réponses : `DL3015` (moins de paquets, moins de failles) ou `DL3008` (versions non maîtrisées). hadolint ne voit pas `FROM python:3` : `3` est bien un tag, mais très large.
   > *À dire :* « hadolint relit l'écriture : il ne trouve pas les failles, mais les mauvaises habitudes qui les font entrer. »

Enquête (b) : les trois commandes attendues sont `docker inspect atelier04/app:avant | grep API_KEY`, `docker run --rm atelier04/app:avant cat /app/.env`, puis `docker history atelier04/app:avant` (on y voit le `rm`) et `bash chercher-jeton.sh`. À la restitution, demandez qui avait **prédit** les trois emplacements.

Réponses (b) :
1. Non : on **révoque** d'abord le secret (il est compromis), puis on reconstruit et on supprime l'ancienne image du registre.
   > *À dire :* « Un secret publié est un secret perdu. Reconstruire l'image ne le fait pas oublier à ceux qui l'ont déjà téléchargée : on change la serrure, pas seulement la porte. »
2. La grande majorité : `python:3` (Debian complète, gcc, curl…) apporte des centaines de paquets inutiles.
   > *À dire :* « Chaque paquet embarqué est une faille possible. Une image complète, c'est emporter toute la boîte à outils alors qu'on a besoin d'un tournevis. »

---

## Exercice 2 : Construire l'image durcie

### Corrigé étape par étape

#### a) Compléter le Dockerfile durci et la liste des fichiers à exclure.

Fichier complet (`solutions/Dockerfile.durci`) :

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

Trous complétés : `FROM python:3.13-alpine3.22 AS build` ; `FROM python:3.13-alpine3.22` ; `COPY --from=build /opt/venv /opt/venv` ; `COPY app.py .` ; `USER 10001:10001`

Fichier complet (`solutions/dockerignore.durci`) :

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

Trous complétés : `.env`

```bash
micro Dockerfile.durci
micro dockerignore.durci
grep -c '???' Dockerfile.durci dockerignore.durci
cp dockerignore.durci .dockerignore
```

#### b) Construire l'image, en prêtant le jeton comme secret de build.

```bash
docker build -f Dockerfile.durci --secret id=jeton,src=jeton-prive.txt -t atelier04/app:apres .
```

Trous complétés : `docker build -f Dockerfile.durci --secret id=jeton,src=jeton-prive.txt -t atelier04/app:apres .`

#### c) Passer les six tests d'acceptation. Ces commandes sont données : ce sont les critères. Si un test échoue, revenez à votre Dockerfile, corrigez, reconstruisez (étape b), puis relancez les tests.

```bash
hadolint Dockerfile.durci
docker run --rm --entrypoint id atelier04/app:apres
docker run --rm --entrypoint ls atelier04/app:apres -A /app
docker run --rm --entrypoint find atelier04/app:apres / -name "jeton*" 2>/dev/null
docker images atelier04/app
trivy image -q --scanners vuln --severity HIGH,CRITICAL atelier04/app:apres | grep "^Total"
```

Résultat : la construction se termine, puis hadolint n'affiche **rien** (aucune remarque) ; `app.py` seul, puis `uid=10001(app) gid=10001(app) groups=10001(app)`, puis **aucune ligne** pour la recherche : le jeton n'est nulle part.

Réponses :
1. Repères : ~1,7 Go → ~110 Mo ; root → 10001 ; ~490 failles graves → 0 ou 1 ; 3 secrets → 0.
   > *À dire :* « Même application, même code : quinze fois plus petite, sans root, sans failles graves, sans secret. Le durcissement, ce n'est pas réécrire, c'est enlever. »
2. Ouverte : le plus souvent `USER`, puis le `COPY . .` sans `.dockerignore`.
   > *À dire :* « Deux lignes oubliées font la plupart des dégâts : pas d'utilisateur dédié, et tout le dossier copié, secrets compris. »

---

## Exercice 3 : Durcir le Dockerfile du backend du Campus

### Corrigé étape par étape

#### a) Préparer un dossier de travail pour le backend du Campus.

```bash
mkdir -p ~/backend-durci
cp -r ~/formation/campus-app/backend ~/backend-durci/
cp ~/formation/ateliers/04bis-Durcir-Image-Execution-Docker/starter-backend/* ~/backend-durci/
cd ~/backend-durci
cat backend/Dockerfile
```

#### b) Compléter le Dockerfile durci, l'installer, puis lancer la construction (3 à 5 minutes).

Fichier complet (`solutions/Dockerfile.durci`) :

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

Trous complétés : `FROM python:3.13-alpine3.22 AS build` ; `FROM python:3.13-alpine3.22` ; `COPY --from=build /opt/venv /opt/venv` ; `COPY app.py .` ; `USER 10001:10001`

```bash
micro Dockerfile.durci
grep -c '???' Dockerfile.durci
mv backend/Dockerfile backend/Dockerfile.avant
cp Dockerfile.durci backend/Dockerfile
cp dockerignore.durci backend/.dockerignore
docker build -t campus/backend:1.1.0 backend
```

Trous complétés : `docker build -t campus/backend:1.1.0 backend`

#### c) Mesurer ce qui a changé entre les deux Dockerfiles, et ce qu'en pense `hadolint`.

```bash
cd ~/backend-durci
diff backend/Dockerfile.avant backend/Dockerfile
hadolint backend/Dockerfile.avant
hadolint backend/Dockerfile
```

#### d) Connaître le point de départ : l'utilisateur et la taille de l'image publiée aujourd'hui.

```bash
docker run --rm --entrypoint id regaieg/campus:backend-1.0.0
docker images regaieg/campus:backend-1.0.0
```

#### e) Passer les tests d'acceptation. Ces commandes sont données : ce sont les critères. Un test échoue ? Corrigez le Dockerfile, reconstruisez, relancez.

```bash
hadolint backend/Dockerfile
docker run --rm --entrypoint id campus/backend:1.1.0
docker run --rm --entrypoint touch campus/backend:1.1.0 /app/app.jar
cat compter-failles.sh
bash compter-failles.sh regaieg/campus:backend-1.0.0
bash compter-failles.sh campus/backend:1.1.0
```

Résultat : `uid=10001(campus) gid=10001(campus) groups=10001(campus)`, puis `touch: /app/app.jar: Permission denied`.

Réponses :
1. Les bibliothèques viennent du `pom.xml` (Spring Boot 3.2.4) : seule une montée de version de l'application les corrige. C'est le travail des développeurs.
   > *À dire :* « Le Dockerfile, c'est l'emballage. Les failles des bibliothèques sont dans le produit lui-même : seule l'équipe de développement peut les changer. »

---

## Exercice 4 : Durcir l'exécution

### Corrigé étape par étape

#### a) Lancer l'image de départ comme l'équipe le fait aujourd'hui, et voir sur quelles adresses elle écoute.

```bash
docker run -d --name app-avant -p 8081:8000 atelier04/app:avant
ss -tln | grep 8081
```

#### b) Mesurer ce qu'un attaquant aurait dans ce conteneur : son utilisateur, les pouvoirs de root (capabilities), le droit de modifier le code.

```bash
docker exec app-avant id
docker exec app-avant grep CapEff /proc/1/status
docker exec app-avant sh -c 'echo "# modifié" >> /app/app.py'
docker rm -f app-avant
```

#### c) Ranger le secret d'exécution (factice) dans un fichier hors de l'image, lisible par l'utilisateur 10001 seul.

```bash
mkdir -p secrets
echo "FAUX-cle-api-runtime-0000" > secrets/cle_api
sudo chown 10001:10001 secrets/cle_api
sudo chmod 400 secrets/cle_api
ls -l secrets/cle_api
```

#### d) Lancer l'image durcie avec toutes les protections.

```bash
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

Trous complétés : `--read-only \` ; `--cap-drop ALL \` ; `--user 10001:10001 \` ; `--memory 128m \` ; `--cpus 0.5 \` ; `--pids-limit 64 \` ; `-p 127.0.0.1:8081:8000 \`

#### e) Vérifier que l'application fonctionne et qu'elle n'écoute que sur la machine elle-même.

```bash
curl -s 127.0.0.1:8081/
ss -tln | grep 8081
```

#### f) Prouver que chaque protection tient : aucune capability, aucun regain de privilèges, code non modifiable, clé absente des variables.

```bash
docker exec app-durcie grep CapEff /proc/1/status
docker exec app-durcie grep NoNewPrivs /proc/1/status
docker exec app-durcie sh -c 'echo x >> /app/app.py'
docker inspect app-durcie | grep API_KEY
```

Résultat : `0.0.0.0:8081` : le port écoute sur toutes les adresses ; `uid=0(root)`, une valeur `CapEff` **non nulle**, et aucune erreur : le code est modifiable ; `{"cle_api_configuree":true,"service":"atelier04-api","uid":10001}`, puis `127.0.0.1:8081`.

Prédictions (b) : attendues : root ; oui, des capabilities (`CapEff` non nul) ; oui, le code est modifiable. La plus surprenante pour la plupart : les capabilities, que personne n'a demandées.
> *À dire :* « Vous n'avez rien demandé, et vous avez déjà root, des pouvoirs du noyau et le droit de réécrire le code. Les réglages par défaut sont faits pour que ça marche, pas pour que ce soit sûr. »

Mission (d) : `--read-only`, `ALL`, `10001:10001`, `128m`, `0.5`, `64`, `127.0.0.1`.

Réponses :
1. `securityContext` (runAsNonRoot, readOnlyRootFilesystem, capabilities.drop, allowPrivilegeEscalation) et `resources.limits`. Ouverte sur l'existant.
   > *À dire :* « Ce qu'on vient de faire avec docker run, Kubernetes l'écrit dans le YAML du pod. Mêmes protections, autre syntaxe. »

---

## Pour le formateur

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| `chercher-jeton.sh` n'affiche rien | image `avant` absente ou `jq` manquant | vérifier `docker images atelier04/app` et `jq --version` |
| `apres` ne démarre pas en `--read-only` | `/tmp` absent | vérifier `--tmpfs /tmp` |
| `curl` ne renvoie rien | gunicorn pas encore démarré | attendre 3 s et relancer |
| `cle_api_configuree: false` | droits du fichier secret | `sudo chown 10001:10001`, `chmod 400` |
| build très long | image `python:3` à télécharger | lancer l'étape 0 pendant le cours |
| un test d'acceptation échoue | `???` mal rempli | relire le message du test : test 2 (USER), test 3 (`COPY app.py`), test 4 (`.dockerignore`), test 5 (base alpine) |

### Animer le format « mission »

* Enquête (ex. 1 b) : laisser chercher 5 minutes avant de signaler l'indice 1 ; l'indice 2 donne les commandes.
* Mission (ex. 2) : un binôme qui échoue à un test doit dire **quelle exigence** n'est pas remplie avant de corriger.
* Prédiction (ex. 3 b) : faire écrire les trois prédictions **avant** de lancer ; comparer à voix haute.

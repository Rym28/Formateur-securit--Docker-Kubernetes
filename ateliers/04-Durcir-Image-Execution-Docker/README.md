# Atelier 04 : Durcir l'image et l'exécution d'un conteneur Docker

### Objectifs Pédagogiques :
* **Retrouver**, comme un attaquant, les secrets laissés dans une image : variable `ENV`, fichier copié, fichier « supprimé ».
* **Construire** une image durcie : base minimale, build multi-étapes, utilisateur non-root, secret de build, `.dockerignore`.
* **Lancer** le conteneur avec les bonnes options : lecture seule, sans capabilities, limites, port sur la boucle locale.

> **Programme Dawan CYB102776-F, module 2** « Sécuriser les images, registres et exécutions Docker » · Durée : 65 min
>
> Points traités : construire des images durcies (surface d'attaque, dépendances, secrets, utilisateurs) · contrôler les options de runtime Docker (capabilities, root, volumes, réseau).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* Les secrets de cet atelier sont **factices** (`FAUX-…`).

</div>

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

## Étape 0 : Préparer le dossier (2 min)

**Résumé :** vous copiez l'application de démonstration, puis vous créez son fichier `.env` (valeurs factices).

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

Résultat attendu : `.env`, `Dockerfile`, `Dockerfile.durci`, `app.py`, `jeton-prive.txt`…

---

## Exercice 1 : Attaquer l'image de départ (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Tout ce qui entre dans une couche **y reste**, même si une instruction suivante le supprime.
* Une image est un **fichier qu'on peut ouvrir** : qui la tire peut lire tout son contenu.

</div>

**Résumé :** vous lisez le Dockerfile de départ, vous construisez l'image (une à deux minutes), puis vous la mesurez.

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

Résultat attendu : `1.72GB`, plusieurs remarques hadolint, puis `Total: 4xx (HIGH: 48x, CRITICAL: …)` : plusieurs centaines de failles.

**Résumé :** vous lisez les secrets comme le ferait le prestataire : dans les métadonnées, dans l'historique, puis dans les fichiers de l'image.

**Terminal `lab`**

```bash
# Cherche la clé d'API dans les métadonnées de l'image
docker inspect atelier04/app:avant | grep API_KEY

# Affiche les dernières instructions de construction (on y voit le « rm » du jeton)
docker history atelier04/app:avant | head -6

# Affiche l'utilisateur du conteneur
docker run --rm atelier04/app:avant whoami

# Affiche le .env embarqué par « COPY . . »
docker run --rm atelier04/app:avant cat /app/.env
```

<details class="example" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
  "API_KEY=FAUX-cle-api-demo-0000"
…
root
DB_PASSWORD=FAUX-mot-de-passe-demo-0000
API_KEY=FAUX-cle-api-demo-0000
```

</details>

**Résumé :** un petit script ouvre l'image couche par couche et y retrouve le jeton « supprimé ».

**Terminal `lab`**

```bash
# Affiche le script (chaque étape est commentée)
cat chercher-jeton.sh

# Lance le script
bash chercher-jeton.sh
```

Résultat attendu : `FAUX-JETON-DEPOT-PRIVE-demo-0000` : le `RUN rm` n'a rien effacé.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un secret est entré dans une image publiée. Suffit-il de reconstruire l'image sans lui ? Que faut-il faire d'abord ?
2. Combien de failles graves venaient de paquets dont l'application n'a pas besoin ?

</div>

---

## Exercice 2 : Construire l'image durcie (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le **build multi-étapes** sépare la construction (outils, jeton) de l'exécution (le strict nécessaire).
* Un **secret de build** (`--mount=type=secret`) n'existe que le temps d'une instruction : il n'entre dans aucune couche.

</div>

**Résumé :** vous lisez le Dockerfile durci et la liste des fichiers à exclure, puis vous installez cette liste en `.dockerignore`.

**Terminal `lab`**

```bash
# Affiche le Dockerfile durci (commenté)
cat Dockerfile.durci

# Affiche les fichiers qui ne doivent jamais partir vers Docker
cat dockerignore.durci

# Installe cette liste sous le nom .dockerignore
cp dockerignore.durci .dockerignore
```

| Dans `Dockerfile.durci` | Ce que ça protège |
| :--- | :--- |
| `FROM python:3.13-alpine3.22`, deux fois | une base minimale et épinglée : moins de paquets, moins de failles |
| `AS build` puis `COPY --from=build` | seul l'environnement Python construit passe dans l'image finale |
| `RUN --mount=type=secret,id=jeton` | le jeton sert à l'installation sans être écrit dans une couche |
| `apk upgrade` | les correctifs publiés depuis la sortie de l'image de base |
| `COPY app.py .` | on copie un fichier précis, pas tout le dossier |
| `USER 10001:10001` | l'application ne tourne plus en root |
| `HEALTHCHECK`, `ENTRYPOINT` en JSON | santé surveillée, serveur de production (gunicorn) |

**Résumé :** vous construisez l'image en donnant le jeton comme **secret de build**, puis vous relancez hadolint.

**Terminal `lab`**

```bash
# Construit l'image ; --secret prête le jeton au seul RUN qui le demande
docker build -f Dockerfile.durci --secret id=jeton,src=jeton-prive.txt -t atelier04/app:apres .

# Relance hadolint sur le Dockerfile durci
hadolint Dockerfile.durci
```

Résultat attendu : la construction se termine, puis hadolint n'affiche **rien** (aucune remarque).

**Résumé :** vous regardez l'intérieur de l'image durcie : son contenu, son utilisateur, et vous cherchez le jeton.

**Terminal `lab`**

```bash
# Liste le contenu de /app dans l'image durcie
docker run --rm --entrypoint ls atelier04/app:apres -A /app

# Affiche l'utilisateur du conteneur
docker run --rm --entrypoint id atelier04/app:apres

# Cherche un fichier « jeton… » partout dans l'image (les erreurs sont masquées)
docker run --rm --entrypoint find atelier04/app:apres / -name "jeton*" 2>/dev/null
```

Résultat attendu : `app.py` seul, puis `uid=10001(app) gid=10001(app) groups=10001(app)`, puis **aucune ligne** pour la recherche : le jeton n'est nulle part.

**Résumé :** vous comparez les deux images : taille, utilisateur par défaut, failles graves.

**Terminal `lab`**

```bash
# Compare la taille des deux images
docker images atelier04/app

# Affiche l'utilisateur par défaut de l'image durcie
docker inspect atelier04/app:apres | grep '"User"'

# Compte les failles graves de l'image durcie
trivy image -q --scanners vuln --severity HIGH,CRITICAL atelier04/app:apres | grep "^Total"
```

<details class="example" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
atelier04/app:apres   …   111MB
atelier04/app:avant   …   1.72GB
            "User": "10001:10001",
Total: 1 (HIGH: 1, CRITICAL: 0)     ← ou aucune ligne « Total » s'il ne reste aucune faille
```

Le nombre exact varie avec la base de Trivy du jour : il passe de plusieurs centaines à presque rien.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Notez le tableau avant / après : taille, utilisateur, failles graves, secrets trouvés.
2. Dans vos propres Dockerfiles, quelle ligne de ce tableau manque le plus souvent ?

</div>

---

## Exercice 3 : Durcir l'exécution (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une bonne image ne suffit pas : les **options de lancement** décident de ce que peut faire un conteneur compromis.
* Un secret d'exécution se passe par un **fichier monté**, pas par une variable d'environnement.

</div>

**Résumé :** vous lancez l'image de départ comme l'équipe le fait aujourd'hui, et vous regardez son adresse d'écoute.

**Terminal `lab`**

```bash
# Lance l'image de départ « par défaut », port 8081 publié
docker run -d --name app-avant -p 8081:8000 atelier04/app:avant

# Montre l'adresse d'écoute du port 8081
ss -tln | grep 8081
```

Résultat attendu : `0.0.0.0:8081` : le port écoute sur toutes les adresses.

**Résumé :** vous regardez ce qu'un attaquant aurait dans ce conteneur : l'utilisateur, les pouvoirs de root (capabilities), le droit de modifier le code.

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

Résultat attendu : `uid=0(root)`, une valeur `CapEff` **non nulle**, et aucune erreur : le code est modifiable.

**Résumé :** vous préparez le secret d'exécution (factice) dans un fichier hors de l'image, lisible par l'utilisateur 10001 seul.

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

**Résumé :** vous lancez l'image durcie avec toutes les protections. C'est **une seule** commande, écrite sur plusieurs lignes (une option par ligne, expliquée dans le tableau ci-dessous) : copiez-la en entier.

**Terminal `lab`**

```bash
# Lance l'image durcie avec toutes les protections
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

| Option | Ce qu'elle empêche |
| :--- | :--- |
| `--read-only` + `--tmpfs /tmp` | modifier le code ou déposer un outil ; seul `/tmp` est inscriptible, sans exécution |
| `--cap-drop ALL`, `no-new-privileges` | utiliser les pouvoirs de root, ou en regagner par un programme `setuid` |
| `--user 10001:10001` | tourner en root, même si l'image l'oubliait |
| `--memory`, `--cpus`, `--pids-limit` | affamer la machine (minage, fork bomb) |
| `-p 127.0.0.1:…` | exposer l'API au réseau |
| `-v …:ro` + `API_KEY_FILE` | lire la clé avec `docker inspect` ou dans `env` |

**Résumé :** vous vérifiez que l'application fonctionne et qu'elle n'écoute que sur la machine elle-même.

**Terminal `lab`**

```bash
# Interroge l'application (rien ? attendez 3 secondes que gunicorn démarre, puis relancez)
curl -s 127.0.0.1:8081/

# Montre l'adresse d'écoute du port 8081
ss -tln | grep 8081
```

Résultat attendu : `{"cle_api_configuree":true,"service":"atelier04-api","uid":10001}`, puis `127.0.0.1:8081`.

**Résumé :** vous vérifiez que chaque protection tient : aucune capability, code non modifiable, clé absente des variables.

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

<details class="example" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
CapEff:	0000000000000000
NoNewPrivs:	1
sh: can't create /app/app.py: Permission denied
                "API_KEY_FILE=/run/secrets/cle_api",
```

Les variables ne contiennent que le **chemin** du fichier, pas la clé.

</details>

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

**Résumé :** vous supprimez le conteneur, les deux images et les dossiers de l'atelier.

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

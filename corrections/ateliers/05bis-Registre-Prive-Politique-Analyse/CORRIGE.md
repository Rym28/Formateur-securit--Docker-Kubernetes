# Corrigé — Atelier 05bis : valider l'image et la déployer (registre privé, analyse, pipeline, politique) (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (70 min, version mission : environ 10 minutes de plus que l'atelier 05)** : Étape 0 : 3 · Ex. 1 registre : 20 · Ex. 2 barrière et SBOM : 10 · Ex. 3 premier pipeline : 20 (dont 2 × 4 min de build sur Bitbucket, à mettre à profit pour l'exercice 4) · Ex. 4 politique : 7.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 a) mission | `FROM ???`, `COPY --from=???`, `USER ???`, `docker build ___` | `eclipse-temurin:21-jre-alpine`, `build`, `10001:10001`, `-t` |
| 1 b) prédiction | trois différences entre les Dockerfiles | image d'exécution minimale (JRE alpine), `apk upgrade`, utilisateur dédié + `USER`, cache Maven monté, `HEALTHCHECK`, `ENTRYPOINT` en JSON |
| 1 d) tests | quatre tests | hadolint muet, `uid=10001`, `Permission denied`, `os : 0` |
| 2 b) attaque | les deux commandes de l'attaquant | `docker tag alpine:3.20 127.0.0.1:5000/campus/backend:1.1.0` puis `docker push -q 127.0.0.1:5000/campus/backend:1.1.0` |
| 2 b) prédiction | ce que l'équipe reçoit | l'image Alpine de l'attaquant, sans aucun avertissement |
| 2 e) | `docker ___` (deux fois) | `tag`, `push` |
| 2 g) mission | `kubectl set ___` | `image` |
| 3 a) prédiction | acceptée ou refusée ? | **refusée** : `os : 0`, mais `library : 45` failles graves corrigeables |
| 3 b) enquête | la ligne qui répond à la direction | `grep "postgresql@" ~/livrables/sbom-backend-1.1.0.cdx.json` → `pkg:maven/org.postgresql/postgresql@…` |
| 4 prédiction | où s'arrête le pipeline #1 ? | à la **barrière 1** (système) : le Dockerfile d'origine a 4 failles système graves ; la barrière 2 n'est pas lancée |

> *À dire (attaque du registre) :* « Vous venez de remplacer l'image de l'équipe en deux commandes, sans mot de passe. C'est exactement ce qu'un attaquant fait d'un registre ouvert. »

### Animer la version mission

* Exercice 1 : un binôme dont un test échoue dit **quelle exigence** n'est pas remplie avant de corriger.
* Exercice 1 : laisser chercher les commandes de l'attaque 3 minutes ; l'indice renvoie à l'étape a).
* Prédictions (1 b, 2 b, 3 a, 4) : les faire écrire **avant** de lancer, et comparer à voix haute.

---

## Exercice 1 : Un registre privé, avec mot de passe

### Corrigé étape par étape

#### a) Reproduire la proposition du collègue : un registre sans mot de passe, où l'équipe pousse son backend.

```bash
docker run -d --name registre-ouvert -p 127.0.0.1:5000:5000 registry:2.8.3
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

#### b) Remplacer le backend de l'équipe par une autre image, sans que le registre demande qui vous êtes.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### c) Vérifier l'attaque, du côté de l'équipe, puis arrêter la démonstration.

```bash
docker rmi 127.0.0.1:5000/campus/backend:1.1.0
docker pull -q 127.0.0.1:5000/campus/backend:1.1.0
docker run --rm 127.0.0.1:5000/campus/backend:1.1.0 head -1 /etc/os-release
docker rm -f -v registre-ouvert
docker rmi 127.0.0.1:5000/campus/backend:1.1.0
```

#### d) Lancer un registre privé, avec un compte `campus-ci` et un mot de passe aléatoire, et vérifier qu'il refuse les anonymes.

```bash
cat lancer-registre.sh
bash lancer-registre.sh
curl -s -i http://127.0.0.1:5000/v2/_catalog | head -1
```

#### e) Se connecter au registre sans exposer le mot de passe, puis y pousser le backend.

```bash
docker login 127.0.0.1:5000 -u campus-ci --password-stdin < ~/registre/mdp-campus-ci.txt
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

Trous complétés : `docker login 127.0.0.1:5000 -u campus-ci --password-stdin < ~/registre/mdp-campus-ci.txt` ; `docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0` ; `docker push -q 127.0.0.1:5000/campus/backend:1.1.0`

#### f) Apprendre à k3s où tirer les images du registre privé, et avec quel compte. Le script redémarre k3s ; les pods continuent de tourner.

Fichier complet (`solutions/registries.yaml`) :

```yaml
# Déclaration du registre privé à k3s (atelier 05)
# Installé dans /etc/rancher/k3s/registries.yaml ; MOT_DE_PASSE est remplacé au moment de l'installation.
mirrors:
  "127.0.0.1:5000":
    endpoint:
      - "http://127.0.0.1:5000"     # boucle locale seulement : pas de TLS dans ce lab
configs:
  "127.0.0.1:5000":
    auth:
      username: campus-ci
      password: MOT_DE_PASSE
```

Trous complétés : `- "http://127.0.0.1:5000"     # boucle locale seulement : pas de TLS dans ce lab` ; `username: campus-ci`

```bash
grep -c '???' registries.yaml
cat declarer-registre-k3s.sh
bash declarer-registre-k3s.sh
```

#### g) Faire tirer le backend du Campus depuis le registre privé, et vérifier qu'il tourne en non-root.

```bash
kubectl -n campus set image deployment/campus-backend backend=127.0.0.1:5000/campus/backend:1.1.0
kubectl -n campus rollout status deployment/campus-backend --timeout=240s
kubectl -n campus exec deploy/campus-backend -- id
```

Trous complétés : `kubectl -n campus set image deployment/campus-backend backend=127.0.0.1:5000/campus/backend:1.1.0`

Résultat : `NAME="Alpine Linux"`. Le registre n'a demandé l'identité de personne ; `HTTP/1.1 401 Unauthorized` : le registre refuse ; `Login Succeeded`, puis le nom de l'image poussée.

Réponses :
1. root sur `lab` (fichier en 600). Dans Bitbucket : une variable *Secured* du dépôt ou de l'environnement.
   > *À dire :* « Un mot de passe vit là où peu de gens peuvent lire : un fichier réservé à root, ou un coffre comme les variables sécurisées du pipeline. »
2. Non : un compte en lecture (`pull`) pour les nœuds, un compte `push` pour la CI, des mots de passe différents.
   > *À dire :* « Celui qui tire n'a pas besoin de pousser. Si le compte des nœuds fuit, il ne doit pas permettre de remplacer les images. »

---

## Exercice 2 : Une barrière d'analyse et un inventaire

### Corrigé étape par étape

#### a) Produire l'inventaire de l'image (SBOM), la liste de ses composants, et y retrouver une bibliothèque précise.

```bash
trivy image -q --format cyclonedx --output ~/livrables/sbom-backend-1.1.0.cdx.json campus/backend:1.1.0
jq '.components | length' ~/livrables/sbom-backend-1.1.0.cdx.json
jq -r '.components[] | "\(.name)  \(.version)"' ~/livrables/sbom-backend-1.1.0.cdx.json | head -10
```

#### b) Faire passer l'image par une barrière (toute faille grave corrigeable doit la refuser, par un code retour), lire le rapport, puis décider quoi faire de l'image refusée.

```bash
trivy image -q --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 campus/backend:1.1.0 > rapport-trivy.txt
echo $?
sed -n '/Report Summary/,/Legend/p' rapport-trivy.txt
grep -B2 "^Total" rapport-trivy.txt
```

```bash
grep -E "Library|\(app\.jar\)" rapport-trivy.txt | cut -c1-150 | head -5
grep -A1 "spring-boot-starter-parent" backend/pom.xml
```

```bash
    docker run --rm -v "$PWD/backend:/src:ro" maven:3.9.11-eclipse-temurin-21 sh -c "cp -r /src /b && cd /b && mvn -B -ntp dependency:tree -Dincludes=org.apache.tomcat.embed:tomcat-embed-core" | grep -E "spring-boot-starter|tomcat-embed-core"
```

```bash
jq -r '.components[] | select(.name == "jackson-core" or .name == "micrometer-core" or .name == "tomcat-embed-core") | "\(.name)  \(.version)"' ~/livrables/sbom-backend-1.1.0.cdx.json
trivy sbom -q --severity HIGH,CRITICAL --ignore-unfixed ~/livrables/sbom-backend-1.1.0.cdx.json | grep -B2 "^Total"
```

```bash
cat trivyignore.exemple
```

Résultat : `1`, puis des totaux non nuls. **L'image est refusée, et c'est voulu** : ses bibliothèques datent de Spring Boot 3.2.4. La correction (montée de version) se fait à l'Atelier 13 ; des lignes `pkg:maven/org.postgresql/postgresql@…` : la version du pilote est après le `@`.

Réponses :
1. On cherche `postgresql` et sa version dans chaque SBOM conservé (`grep "postgresql@"`, ou `trivy sbom`) : chaque fichier qui répond désigne une image touchée.
   > *À dire :* « Le SBOM, c'est la liste des ingrédients. Le jour d'un rappel produit, on cherche l'ingrédient dans les listes, au lieu de rouvrir chaque boîte. »

---

## Exercice 3 : Votre premier pipeline : le scan d'image devient automatique

### Corrigé étape par étape

#### a) Créer votre espace de travail et le dépôt Bitbucket, puis activer Pipelines (Bitbucket exige d'abord la validation en deux étapes).

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### b) Créer une clé SSH réservée à Bitbucket (elle resservira dans les ateliers suivants).

```bash
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket
cat ~/atelier05/ssh-config-bitbucket >> ~/.ssh/config
chmod 600 ~/.ssh/config
cat ~/.ssh/bitbucket.pub
```

#### c) Faire connaître cette clé à Bitbucket.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### d) Préparer le dépôt : le code du backend avec son Dockerfile d'origine, et le pipeline à compléter. Remplacez `<prenom>`.

Fichier complet (`solutions/bitbucket-pipelines.yml`) :

```yaml
# Atelier 05 : votre premier pipeline.
# Il tourne sur les machines de Bitbucket (runner « cloud ») : rien à installer,
# et aucun accès à votre cluster.
image: aquasec/trivy:0.76.2      # la même version que sur lab : mêmes règles, mêmes résultats

definitions:
  services:
    docker:
      memory: 2048               # la compilation Maven du backend a besoin de mémoire

pipelines:
  default:                       # à chaque push, sur toutes les branches
    - step:
        name: "Construire l'image, puis la barrière Trivy"
        services:
          - docker               # Bitbucket prête un moteur Docker pour construire l'image
        script:
          # Construit l'image du backend, comme vous l'avez fait sur lab
          - docker build -t campus/backend:ci backend/
          # Enregistre l'image dans un fichier, que Trivy va lire
          - docker save campus/backend:ci -o image.tar
          # Barrière 1 : le système de l'image (Ubuntu, Alpine…), que le Dockerfile corrige
          - trivy image -q --input image.tar --scanners vuln --pkg-types os --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1
          # Barrière 2 : les bibliothèques Java, que les développeurs corrigent
          - trivy image -q --input image.tar --scanners vuln --pkg-types library --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1
```

Trous complétés : `- trivy image -q --input image.tar --scanners vuln --pkg-types os --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1` ; `- trivy image -q --input image.tar --scanners vuln --pkg-types library --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1`

```bash
mkdir ~/campus-backend
cd ~/campus-backend
cp -r ~/formation/campus-app/backend .
cp ~/atelier05/bitbucket-pipelines.yml .
```

```bash
grep -n "trivy image" bitbucket-pipelines.yml
grep -c '???' bitbucket-pipelines.yml
git init -b main
git config user.name "<prenom>"
git config user.email "<prenom>@example.com"
git add .
git commit -m "Backend et pipeline : scan de l'image"
```

#### e) Pousser le dépôt : le pipeline démarre seul. Remplacez `<espace>` par l'identifiant de votre espace de travail, noté en a) (par exemple `formation-securite-rr`).

```bash
git remote add origin git@ssh.bitbucket.org:<espace>/campus-backend.git
git push -u origin main
```

#### f) Remplacer le Dockerfile par le Dockerfile durci (celui de l'étape 0), pousser, et voir jusqu'où va le pipeline #2.

```bash
cp ~/atelier05/Dockerfile.durci backend/Dockerfile
cp ~/atelier05/dockerignore.durci backend/.dockerignore
git status --short
git add backend/
git commit -m "fix: Dockerfile durci (non-root, JRE Alpine)"
git push
```

Résultat : pipeline **#1** rouge à la barrière 1 (système : `Total: 4 (HIGH: 4, CRITICAL: 0)`, mesuré le 12/12/2026) ; pipeline **#2** : barrière 1 passée (0 faille système), rouge à la barrière 2 (bibliothèques : `Total: 45 (HIGH: 35, CRITICAL: 10)`).

Réponses :
1. Le **code de retour** (`--exit-code 1`), pas le rapport.
   > *À dire :* « Le pipeline ne lit pas les rapports, il lit un seul chiffre : 0 ou pas 0. C'est ce chiffre qui fait la barrière. »
2. Baisser le seuil cache le problème au lieu de le régler : les failles HIGH restent en production. On corrige (montée de version des bibliothèques, par les développeurs) ou on écrit une exception **justifiée et datée** dans `.trivyignore`.
   > *À dire :* « Le seuil, c'est la règle de l'équipe. On ne baisse pas la barre pour passer : on corrige, ou on signe une exception avec une date de fin. »
3. Le journal dit **qui** doit agir : barrière 1 rouge, c'est le Dockerfile (l'équipe ops) ; barrière 2 rouge, ce sont les bibliothèques (les développeurs).
   > *À dire :* « Deux barrières, deux responsables. Celui qui lit le journal sait tout de suite à qui passer le ticket. »

---

## Exercice 4 : Rédiger la politique d'analyse d'images

### Corrigé étape par étape

#### Écrire la politique d'analyse d'images de votre équipe, à partir de ce que vous venez de faire dans les exercices 1 à 3.

#### Exemple de politique complétée

Chaque équipe écrit la sienne : les noms et les délais changent, mais **chaque règle doit pouvoir se vérifier** par une commande ou un fichier. Voici une version complète pour le Campus, construite uniquement avec ce que les exercices 1 à 3 ont montré. Elle est aussi dans `solutions/POLITIQUE-ANALYSE-IMAGES.md`.

```markdown
# Politique d'analyse des images de conteneurs

| | |
| :--- | :--- |
| **Périmètre** | Campus Summer Portal (backend, frontend, base) ; cluster k3s `lab` ; registre `127.0.0.1:5000` |
| **Responsable** | le responsable sécurité de l'équipe plateforme (une fonction, pas un outil) |
| **Date et prochaine révision** | 2026-12-14 ; révision tous les 6 mois, ou après un incident |

## 1. Images de base autorisées

| Usage | Image autorisée (tag précis) | Qui la met à jour, à quelle fréquence |
| :--- | :--- | :--- |
| Construction | `maven:3.9.11-eclipse-temurin-21` | l'équipe backend, chaque mois |
| Exécution | `eclipse-temurin:21-jre-alpine`, `nginxinc/nginx-unprivileged:1.27-alpine`, `postgres:16-alpine` | l'équipe plateforme, chaque mois et dès qu'un CRITICAL est corrigé |

Images interdites : tag `latest` ; image d'un compte inconnu du Docker Hub ; image complète (JDK, outils de build) en exécution.

## 2. Règles du Dockerfile (non négociables)

* Construction en deux étapes : Maven et le JDK ne vont pas dans l'image finale.
* Un utilisateur sans privilèges : `USER 10001:10001`.
* Aucun secret dans l'image : ni `ENV`, ni `COPY` d'un fichier `.env` ; un `.dockerignore` est obligatoire ; un secret de build passe par `--secret`.
* Un `HEALTHCHECK`.
* Contrôle automatique : `hadolint Dockerfile` ne doit afficher aucune remarque de niveau `error`.

## 3. Quand analyser

| Moment | Outil et commande | Bloquant ? |
| :--- | :--- | :---: |
| Avant la construction (Dockerfile) | `hadolint Dockerfile` | Oui (niveau `error`) |
| Après la construction, **avant** le push | `trivy image -q --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1`, dans le pipeline Bitbucket, à chaque push | Oui |
| Chaque nuit, images en production | `trivy sbom` sur les SBOM conservés (pipeline planifié) | Non : alerte au responsable |

## 4. Seuils et délais de correction

* Une image est **refusée** si : Trivy trouve au moins une faille HIGH ou CRITICAL **qui a un correctif** (code de sortie 1).
* Faille sans correctif disponible : non bloquante (`--ignore-unfixed`), mais suivie au scan de nuit ; corrigée dès que le correctif sort.
* Secret trouvé dans une image : image refusée, secret **changé** tout de suite (le retirer de l'image ne suffit pas : il a fuité).

| Sévérité | Délai, service exposé | Délai, service interne |
| :--- | :---: | :---: |
| CRITICAL | 7 jours | 30 jours |
| HIGH | 30 jours | 90 jours |

## 5. Exceptions

* Seul le responsable sécurité en accorde une, pour **90 jours au plus**, dans le fichier `.trivyignore` du dépôt : une ligne `CVE-… exp:AAAA-MM-JJ`, précédée d'un commentaire (date, nom, raison). Passé la date, la faille bloque de nouveau.

## 6. Registre

* Registre autorisé : le registre privé `127.0.0.1:5000`, avec mot de passe ; jamais un registre public pour la production.
* Qui (ou quoi) peut **pousser**, qui peut **tirer** : pousser, le compte `campus-ci` du pipeline seulement ; tirer, k3s (`registries.yaml`). Aucun accès anonyme (401).
* Rotation des mots de passe et jetons : tous les 90 jours, et tout de suite après le départ d'une personne ou une fuite.

## 7. Traçabilité

* SBOM : format CycloneDX (`trivy image --format cyclonedx`), produit à chaque image poussée, conservé avec l'image (artefact du pipeline) pendant toute sa vie en production.
* Répondre en 10 minutes à « sommes-nous touchés par la CVE X ? » : chercher le composant dans les SBOM (`jq … select(.name == "…")`), puis `trivy sbom` sur chaque SBOM.
```

Ce qu'on vérifie à la correction :

| Partie | Le point qui compte |
| :--- | :--- |
| 1 | des tags **précis**, et un responsable des mises à jour |
| 3 | la barrière est **avant** le push, et elle bloque (`--exit-code 1`) |
| 4 | des délais **chiffrés**, différents selon que le service est exposé ou non |
| 5 | une exception a un **responsable** et une **date de fin** |
| 6 | pousser et tirer sont des droits **différents** ; aucun anonyme |
| 7 | le SBOM est **gardé**, pour répondre sans rescanner |

---

## Pièges fréquents

* endpoint sans `http://` (k3s tente HTTPS : `http: server gave HTTP response to HTTPS client` dans les événements du pod) ; `--severity HIGH, CRITICAL` avec une espace (seul HIGH est pris).

---

## Pour le formateur

### Politique attendue (points clés)

Images de base nommées et épinglées ; `hadolint` avant build ; `trivy --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed` avant push ; scan nocturne ; délais CRITICAL 7 j exposé / 30 j interne, HIGH 30 / 90 j ; exceptions datées par un responsable sécurité ; registre authentifié, comptes séparés ; SBOM CycloneDX conservé.

### Exercice 3 : premier pipeline Bitbucket (20 min)

* Comptes **Bitbucket Cloud** créés **avant** le jour 1 (vérification en deux étapes obligatoire pour activer Pipelines) : le rappeler dans la convocation.
* Runner **cloud** de Bitbucket : 50 minutes de build gratuites par mois et par workspace. Chaque pipeline compile le backend : 1 min 19 s pour le #1, 1 min 58 s pour le #2 le jour du test (13/12/2026), soit environ 4 minutes pour l'atelier 05, 2 minutes pour l'atelier 09.
* Commandes testées sur `lab` le 12/12/2026 (même image `aquasec/trivy:0.76.2`, `docker save` puis `trivy image --input`) : origine `os` exit 1 (4 HIGH), durci `os` exit 0, durci `library` exit 1 (45). Le pipeline reste **rouge** à la fin de l'atelier : c'est voulu, la montée de version des bibliothèques est faite à l'atelier 13.
* Si `docker build` manque de mémoire sur Bitbucket : augmenter `memory` du service docker (3072) ou passer le step en `size: 2x` (double les minutes consommées).

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| port 5000 occupé | registre d'un autre atelier | `docker rm -f registre-ouvert registre campus-registry` |
| `ErrImagePull` … `401` dans k3s | mot de passe absent de `registries.yaml` | relancer `bash declarer-registre-k3s.sh` depuis `~/atelier05` |
| `lancer-registre.sh` : `Conflict… name "/registre"` | script déjà lancé | `docker rm -f registre`, puis relancer |
| `http: server gave HTTP response to HTTPS client` (Docker) | registre hors de 127.0.0.0/8 | garder `127.0.0.1:5000` |

# Corrigé — Atelier 05bis : Dockerfile durci, registre privé, politique d'analyse (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (90 min, version mission : environ 10 minutes de plus que l'atelier 05)** : Étape 0 : 3 · Ex. 1 : 20 (build 3 à 5 min, en parallèle dans le second terminal) · Ex. 2 : 20 · Ex. 3 : 10 · Ex. 4 premier pipeline : 20 (dont 2 × 4 min de build sur Bitbucket, à mettre à profit pour l'exercice 5) · Ex. 5 politique : 7.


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
* Exercice 2 : laisser chercher les commandes de l'attaque 3 minutes ; l'indice renvoie à l'étape a).
* Prédictions (1 b, 2 b, 3 a, 4) : les faire écrire **avant** de lancer, et comparer à voix haute.

---

## Exercice 1 : Durcir le Dockerfile du backend

Fichiers : `Dockerfile.durci` : `COPY --from=build …`, `USER 10001:10001`

```bash
mv backend/Dockerfile backend/Dockerfile.avant
cp Dockerfile.durci backend/Dockerfile
cp dockerignore.durci backend/.dockerignore
docker build -t campus/backend:1.1.0 backend
cd ~/atelier05
diff backend/Dockerfile.avant backend/Dockerfile
hadolint backend/Dockerfile.avant
hadolint backend/Dockerfile
docker run --rm --entrypoint id regaieg/campus:backend-1.0.0
docker images regaieg/campus:backend-1.0.0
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

## Exercice 2 : Un registre privé, avec mot de passe

Fichiers : `registries.yaml` : endpoint `"http://127.0.0.1:5000"`, `username: campus-ci`

```bash
docker run -d --name registre-ouvert -p 127.0.0.1:5000:5000 registry:2.8.3
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
docker tag alpine:3.20 127.0.0.1:5000/campus/backend:1.1.0
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
docker rmi 127.0.0.1:5000/campus/backend:1.1.0
docker pull -q 127.0.0.1:5000/campus/backend:1.1.0
docker run --rm 127.0.0.1:5000/campus/backend:1.1.0 head -1 /etc/os-release
docker rm -f -v registre-ouvert
docker rmi 127.0.0.1:5000/campus/backend:1.1.0
cat lancer-registre.sh
bash lancer-registre.sh
curl -s -i http://127.0.0.1:5000/v2/_catalog | head -1
docker login 127.0.0.1:5000 -u campus-ci --password-stdin < ~/registre/mdp-campus-ci.txt
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
cat declarer-registre-k3s.sh
bash declarer-registre-k3s.sh
kubectl -n campus set image deployment/campus-backend backend=127.0.0.1:5000/campus/backend:1.1.0
kubectl -n campus rollout status deployment/campus-backend --timeout=240s
kubectl -n campus exec deploy/campus-backend -- id
```

Résultat : `NAME="Alpine Linux"`. Le registre n'a demandé l'identité de personne ; `HTTP/1.1 401 Unauthorized` : le registre refuse ; `Login Succeeded`, puis le nom de l'image poussée.

Réponses :
1. root sur `lab` (fichier en 600). Dans Bitbucket : une variable *Secured* du dépôt ou de l'environnement.
   > *À dire :* « Un mot de passe vit là où peu de gens peuvent lire : un fichier réservé à root, ou un coffre comme les variables sécurisées du pipeline. »
2. Non : un compte en lecture (`pull`) pour les nœuds, un compte `push` pour la CI, des mots de passe différents.
   > *À dire :* « Celui qui tire n'a pas besoin de pousser. Si le compte des nœuds fuit, il ne doit pas permettre de remplacer les images. »

---

## Exercice 3 : Une barrière d'analyse et un inventaire

```bash
trivy image -q --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 campus/backend:1.1.0 > rapport-trivy.txt
echo $?
grep "^Total" rapport-trivy.txt
cat trivyignore.exemple
trivy image -q --format cyclonedx --output ~/livrables/sbom-backend-1.1.0.cdx.json campus/backend:1.1.0
grep "postgresql@" ~/livrables/sbom-backend-1.1.0.cdx.json
```

Résultat : `1`, puis des totaux non nuls. **L'image est refusée, et c'est voulu** : ses bibliothèques datent de Spring Boot 3.2.4. La correction (montée de version) se fait à l'Atelier 13 ; des lignes `pkg:maven/org.postgresql/postgresql@…` : la version du pilote est après le `@`.

Réponses :
1. On cherche `postgresql` et sa version dans chaque SBOM conservé (`grep "postgresql@"`, ou `trivy sbom`) : chaque fichier qui répond désigne une image touchée.
   > *À dire :* « Le SBOM, c'est la liste des ingrédients. Le jour d'un rappel produit, on cherche l'ingrédient dans les listes, au lieu de rouvrir chaque boîte. »

---

## Exercice 4 : Votre premier pipeline : le scan d'image devient automatique

Fichiers : `bitbucket-pipelines.yml` : `--severity HIGH,CRITICAL`, `--exit-code 1` (barrière 1), `--pkg-types library` (barrière 2)

```bash
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket
cat ~/atelier05/ssh-config-bitbucket >> ~/.ssh/config
chmod 600 ~/.ssh/config
cat ~/.ssh/bitbucket.pub
mkdir ~/campus-backend
cd ~/campus-backend
cp -r ~/formation/campus-app/backend .
cp ~/atelier05/bitbucket-pipelines.yml .
micro bitbucket-pipelines.yml
grep -c '???' bitbucket-pipelines.yml
git init -b main
git config user.name "<prenom>"
git config user.email "<prenom>@example.com"
git add .
git commit -m "Backend et pipeline : scan de l'image"
git remote add origin git@ssh.bitbucket.org:<espace>/campus-backend.git
git push -u origin main
cp ~/atelier05/backend/Dockerfile backend/Dockerfile
cp ~/atelier05/backend/.dockerignore backend/.dockerignore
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

## Exercice 5 : Rédiger la politique d'analyse d'images

---

## Pièges fréquents

* endpoint sans `http://` (k3s tente HTTPS : `http: server gave HTTP response to HTTPS client` dans les événements du pod) ; `--severity HIGH, CRITICAL` avec une espace (seul HIGH est pris).

---

## Pour le formateur

### Politique attendue (points clés)

Images de base nommées et épinglées ; `hadolint` avant build ; `trivy --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed` avant push ; scan nocturne ; délais CRITICAL 7 j exposé / 30 j interne, HIGH 30 / 90 j ; exceptions datées par un responsable sécurité ; registre authentifié, comptes séparés ; SBOM CycloneDX conservé.

### Exercice 4 : premier pipeline Bitbucket (20 min)

* Comptes **Bitbucket Cloud** créés **avant** le jour 1 (vérification en deux étapes obligatoire pour activer Pipelines) : le rappeler dans la convocation.
* Runner **cloud** de Bitbucket : 50 minutes de build gratuites par mois et par workspace. Chaque pipeline compile le backend (3 à 5 min) : environ 10 minutes pour l'atelier 05, 2 minutes pour l'atelier 09.
* Commandes testées sur `lab` le 12/12/2026 (même image `aquasec/trivy:0.76.2`, `docker save` puis `trivy image --input`) : origine `os` exit 1 (4 HIGH), durci `os` exit 0, durci `library` exit 1 (45). Le pipeline reste **rouge** à la fin de l'atelier : c'est voulu, la montée de version des bibliothèques est faite à l'atelier 13.
* Si `docker build` manque de mémoire sur Bitbucket : augmenter `memory` du service docker (3072) ou passer le step en `size: 2x` (double les minutes consommées).

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| port 5000 occupé | registre d'un autre atelier | `docker rm -f registre-ouvert registre campus-registry` |
| `ErrImagePull` … `401` dans k3s | mot de passe absent de `registries.yaml` | relancer `bash declarer-registre-k3s.sh` depuis `~/atelier05` |
| `lancer-registre.sh` : `Conflict… name "/registre"` | script déjà lancé | `docker rm -f registre`, puis relancer |
| `http: server gave HTTP response to HTTPS client` (Docker) | registre hors de 127.0.0.0/8 | garder `127.0.0.1:5000` |

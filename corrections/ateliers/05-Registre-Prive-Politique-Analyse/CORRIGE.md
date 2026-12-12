# Corrigé — Atelier 05 : Dockerfile durci, registre privé, politique d'analyse

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (65 min)** : Étape 0 : 3 · Ex. 1 : 20 (build 3 à 5 min, en parallèle dans le second terminal) · Ex. 2 : 20 · Ex. 3 : 10 · Ex. 4 politique : 12.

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

## Exercice 4 : Rédiger la politique d'analyse d'images

---

## Pièges fréquents

* endpoint sans `http://` (k3s tente HTTPS : `http: server gave HTTP response to HTTPS client` dans les événements du pod) ; `--severity HIGH, CRITICAL` avec une espace (seul HIGH est pris).

---

## Pour le formateur

### Politique attendue (points clés)

Images de base nommées et épinglées ; `hadolint` avant build ; `trivy --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed` avant push ; scan nocturne ; délais CRITICAL 7 j exposé / 30 j interne, HIGH 30 / 90 j ; exceptions datées par un responsable sécurité ; registre authentifié, comptes séparés ; SBOM CycloneDX conservé.

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| port 5000 occupé | registre d'un autre atelier | `docker rm -f registre-ouvert registre campus-registry` |
| `ErrImagePull` … `401` dans k3s | mot de passe absent de `registries.yaml` | relancer `bash declarer-registre-k3s.sh` depuis `~/atelier05` |
| `lancer-registre.sh` : `Conflict… name "/registre"` | script déjà lancé | `docker rm -f registre`, puis relancer |
| `http: server gave HTTP response to HTTPS client` (Docker) | registre hors de 127.0.0.0/8 | garder `127.0.0.1:5000` |

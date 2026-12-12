# Atelier 05 (fil rouge) : Durcir un Dockerfile existant et définir une politique d'analyse d'images

### Objectifs Pédagogiques :
* **Durcir** le Dockerfile réel du backend du Campus et l'**évaluer** avec une grille de 13 critères.
* **Démontrer** ce que permet un registre sans protection, puis **monter** un registre privé avec TLS et authentification.
* **Déclarer** ce registre à Docker et à **k3s** (`registries.yaml`), et **déployer** le Campus depuis celui-ci.
* **Construire** une barrière d'analyse avec Trivy : code retour, correction, exception datée, SBOM.
* **Rédiger** la politique d'analyse d'images de l'équipe.

> Programme Dawan CYB102776-F : Module 2 « Sécuriser les images, registres et exécutions Docker » · Objectifs 2 et 3 · Durée : 90 min · **Atelier fil rouge du module 2**

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 redéploie le Campus de départ et copie le code du backend dans `~/atelier05`. Les sources du dépôt ne sont pas modifiées.
* **Livrables :** `~/atelier05/backend/Dockerfile` (avec son `.dockerignore`) et `~/livrables/POLITIQUE-ANALYSE-IMAGES.md`.
* **Répartition conseillée :** étape 0 (5 min), exercice 1 (25 min), exercice 2 (30 min), exercice 3 (15 min), exercice 4 (15 min). Les encadrés « Pour aller plus loin » sont hors des 90 minutes.
* Le libellé en gras au-dessus de chaque bloc indique où taper. Gardez **deux terminaux** ouverts sur `lab` : le second sert pendant les constructions.

</div>

---

## Contexte Métier

Les images du Campus Summer Portal sont publiées par l'équipe de l'Université Horizon sur un compte Docker Hub **public**. Le backend tourne en root, sur une image de base que personne n'a choisie, et aucune analyse n'a jamais été faite. Pour « aller plus vite », un collègue propose d'installer un registre interne « tout simple, sans mot de passe ».

Or un registre ouvert est une porte d'entrée de choix : un robot qui le trouve n'a pas besoin de casser le cluster, il lui suffit de **remplacer une image** et d'attendre le prochain déploiement.

```text
  Dockerfile ──build──> image ──barrière Trivy──> registre privé ──pull──> k3s (namespace campus)
  hadolint              SBOM     exit 0 / exit 1   TLS + mot de passe       registries.yaml
  Exercice 1                     Exercice 3        Exercice 2               Exercice 2
  └──────────────── POLITIQUE-ANALYSE-IMAGES.md : qui décide, quand, à quel seuil (exercice 4) ───┘
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* **C'est vous qui écrivez** : le Dockerfile, la déclaration du registre à k3s, l'exception de scan et la politique. Une liste vous dit ce qu'il faut obtenir. Cet atelier est un **livrable** : il n'y a pas de solution en annexe ; le formateur relit votre travail avec vous.
* Le montage du registre est en mode **« Tout est donné »** : lisez les tableaux, c'est là que se trouve le « pourquoi ».
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez. Les **« Résultat attendu »** s'ouvrent après les commandes.
* Notez vos réponses aux encadrés **« À vous de répondre »** : elles nourrissent la politique de l'exercice 4.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` et `Ctrl+Q`.

</div>

---

## Étape 0 : Préparer le Campus et les images

**À faire :** déployez le Campus de départ, copiez le backend, et lancez le téléchargement des images **en arrière-plan** : il avance pendant que vous lisez.

**Terminal `lab`**

```bash
# Déploie le Campus de départ (non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Crée le dossier de travail et y copie le backend et le modèle de politique (sans écraser un travail déjà commencé)
mkdir -p ~/atelier05 ~/livrables
[ -d ~/atelier05/backend ] || cp -r ~/formation/campus-app/backend ~/atelier05/
[ -f ~/livrables/POLITIQUE-ANALYSE-IMAGES.md ] || cp ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/starter/POLITIQUE-ANALYSE-IMAGES.md ~/livrables/
# Télécharge en arrière-plan les images de l'atelier (journal : ~/atelier05/pull.log)
(for i in maven:3.9.11-eclipse-temurin-21 eclipse-temurin:21-jre-alpine regaieg/campus:backend-1.0.0 registry:2.8.3; do docker pull -q "$i"; done) > ~/atelier05/pull.log 2>&1 &
# Télécharge en arrière-plan la base Java de Trivy (volumineuse : sans elle, le premier scan d'un JAR peut expirer)
trivy image -q --download-java-db-only > ~/atelier05/trivy-java.log 2>&1 &
# Entre dans le dossier du backend et affiche le Dockerfile actuel
cd ~/atelier05/backend && cat Dockerfile
```

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** lancez le script de nettoyage, puis reprenez l'étape 0. Il supprime les registres, leur déclaration et le namespace `campus`. Il conserve `~/atelier05` : renommez ce dossier si vous voulez aussi repartir du Dockerfile d'origine.

**Terminal `lab`**

```bash
# Remet lab dans l'état d'avant l'atelier (redémarre k3s si nécessaire)
bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh
```

</details>

---

## Exercice 1 : Durcir le Dockerfile du backend

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un Dockerfile multi-stage n'est pas forcément un Dockerfile sûr : celui du Campus l'est déjà, et il tourne pourtant en root.
* Un **tag** désigne une image qui peut changer ; une **empreinte** (`@sha256:…`) désigne toujours la même.

</div>

### Étape 1 : Mesurer l'image actuelle

**À faire :** mesurez l'image publiée par l'équipe. Elle sort de ce même Dockerfile : inutile de la reconstruire.

**Terminal `lab`**

```bash
# Utilisateur de l'image actuelle
docker run --rm --entrypoint id regaieg/campus:backend-1.0.0
# Sa taille
docker images regaieg/campus:backend-1.0.0
# Vulnérabilités HIGH et CRITICAL corrigeables : d'abord le système, puis les bibliothèques Java
for type in os library; do
  echo -n "$type : "
  trivy image -q --scanners vuln --pkg-types $type --severity HIGH,CRITICAL --ignore-unfixed --format json \
    regaieg/campus:backend-1.0.0 | jq '[.Results[]?.Vulnerabilities // [] | length] | add // 0'
done
# Remarques sur le Dockerfile
hadolint Dockerfile
```

Si Trivy échoue avec `context deadline exceeded`, le téléchargement de sa base Java n'est pas terminé : attendez une minute et relancez.

Notez les quatre mesures. `hadolint` ne dit **rien** : le fichier est correct pour lui, et pourtant `id` répond `uid=0(root)`.

### Étape 2 : Écrire le Dockerfile durci

**À faire :** écrivez d'abord `~/atelier05/backend/.dockerignore`. Il exclut le dossier de sortie de Maven, les métadonnées Git, les dossiers d'éditeur, les fichiers d'environnement et les clés, les Dockerfile.

**À faire :** relevez ensuite l'empreinte de l'image d'exécution.

**Terminal `lab`**

```bash
# Affiche l'image avec son empreinte : eclipse-temurin@sha256:…
docker inspect --format '{{index .RepoDigests 0}}' eclipse-temurin:21-jre-alpine
```

**À faire :** remplacez le contenu de `Dockerfile` par ce squelette, puis complétez-le.

```dockerfile
# syntax=docker/dockerfile:1
# --- Étape 1 : construction ---
FROM maven:3.9.11-eclipse-temurin-21 AS build
WORKDIR /workspace
COPY pom.xml .
# --mount=type=cache : le dépôt Maven local est gardé entre deux constructions, jamais dans une couche
RUN --mount=type=cache,target=/root/.m2 mvn -B -ntp dependency:go-offline
COPY src src
RUN --mount=type=cache,target=/root/.m2 mvn -B -ntp -DskipTests package

# --- Étape 2 : exécution ---
FROM ???
# À ÉCRIRE : appliquer les correctifs Alpine, puis créer le groupe et l'utilisateur applicatifs
WORKDIR /app
# À ÉCRIRE : copier le JAR depuis l'étape de construction
# À ÉCRIRE : changer d'utilisateur
EXPOSE 8080
# À ÉCRIRE : vérifier la santé de l'application
ENTRYPOINT ???
```

Spécifications de l'étape d'exécution :

* image de base : `eclipse-temurin:21-jre-alpine`, épinglée par **tag et empreinte** ;
* correctifs de sécurité du système appliqués à la construction : l'image de base a été fabriquée avant les derniers correctifs d'Alpine ;
* utilisateur système `campus`, UID et GID `10001`, sans mot de passe ni dossier personnel ;
* le JAR s'appelle `/app/app.jar` et appartient à **root** : l'application doit pouvoir le lire, pas le remplacer ;
* l'utilisateur est déclaré par des **nombres** ;
* la santé se lit sur `/actuator/health/liveness` (port 8080) ; laissez 60 secondes à Spring Boot pour démarrer ;
* la commande est en forme JSON, et Java se limite à 75 % de la mémoire du conteneur.

<details class="tip" markdown>
<summary><strong>Indice : tag et empreinte ensemble</strong></summary>

La forme est `nom:tag@sha256:…`. Docker utilise l'empreinte ; le tag reste là pour les humains.

</details>

<details class="tip" markdown>
<summary><strong>Indice : utilisateur et propriétaire du JAR</strong></summary>

Sur Alpine, les correctifs s'appliquent avec `apk upgrade` (ajoutez `--no-cache`), et les commandes de création sont `addgroup` et `adduser` (voir l'atelier 04, ou `docker run --rm alpine:3.22 adduser --help`). Sans option `--chown`, à qui appartiennent les fichiers posés par `COPY` ?

</details>

<details class="tip" markdown>
<summary><strong>Indice : santé et mémoire</strong></summary>

`HEALTHCHECK` a les options `--interval`, `--timeout`, `--start-period` et `--retries`. Alpine fournit `wget` (`-q` silencieux, `-O-` vers la sortie). Préférez `127.0.0.1` à `localhost`. Pour la mémoire, cherchez l'option Java `MaxRAMPercentage`.

</details>

### Étape 3 : Construire, et s'auto-évaluer pendant ce temps

**À faire :** lancez la construction. La première dure **3 à 5 minutes** (Maven télécharge les bibliothèques) : passez aussitôt dans le second terminal.

**Terminal `lab` (n° 1)**

```bash
# Construit l'image durcie
cd ~/atelier05/backend && docker build -t campus/backend:1.1.0 .
```

**Terminal `lab` (n° 2)**

```bash
# Analyse le Dockerfile durci : rien ne doit s'afficher
cd ~/atelier05/backend && hadolint Dockerfile && echo "hadolint : OK"
```

Pendant la construction, remplissez la grille. Les critères marqués (C) se vérifient après la construction.

| N° | Critère | OK ? |
| :---: | :--- | :---: |
| 1 | Construction et exécution séparées : ni Maven, ni JDK, ni sources dans l'image finale | ☐ |
| 2 | Image d'exécution minimale (JRE seul, sur une base légère) | ☐ |
| 3 | Image de construction à un tag précis, image d'exécution épinglée par empreinte | ☐ |
| 4 | Dépendances téléchargées **avant** la copie du code (cache) | ☐ |
| 5 | `.dockerignore` présent : sorties de build, `.git`, `.env`, clés | ☐ |
| 6 | Utilisateur dédié, UID et GID fixes supérieurs à 10000 | ☐ |
| 7 | `USER` numérique, placé avant `ENTRYPOINT` | ☐ |
| 8 | JAR non modifiable par l'utilisateur d'exécution | ☐ |
| 9 | Aucun secret dans `ENV`, `ARG`, `COPY` ni dans `docker history` (C) | ☐ |
| 10 | `HEALTHCHECK` présent, avec un délai de démarrage | ☐ |
| 11 | `ENTRYPOINT` en forme JSON, mémoire Java bornée | ☐ |
| 12 | `hadolint` sans remarque | ☐ |
| 13 | Trivy : 0 vulnérabilité HIGH ou CRITICAL corrigeable dans les paquets **système** (C) | ☐ |

**À faire :** une fois l'image construite, vérifiez-la.

**Terminal `lab` (n° 1)**

```bash
# Utilisateur, propriétaire du JAR, et tentative d'écriture dans /app
docker run --rm --entrypoint sh campus/backend:1.1.0 -c 'id; ls -l /app; touch /app/pirate'
# Les instructions de construction, sans secret
docker history --format '{{.CreatedBy}}' campus/backend:1.1.0 | head -8
# Taille avant et après
docker images | grep -E 'campus'
# Les deux comptages de l'étape 1, sur la nouvelle image
for type in os library; do
  echo -n "$type : "
  trivy image -q --scanners vuln --pkg-types $type --severity HIGH,CRITICAL --ignore-unfixed --format json \
    campus/backend:1.1.0 | jq '[.Results[]?.Vulnerabilities // [] | length] | add // 0'
done
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
uid=10001(campus) gid=10001(campus) groups=10001(campus)
-rw-r--r-- 1 root root 49676111 … app.jar
touch: cannot touch '/app/pirate': Permission denied
…
os : 0
library : (le même nombre qu'à l'étape 1)
```

Si `os` n'est pas à 0, vérifiez d'abord que votre Dockerfile applique les correctifs d'Alpine. Si c'est le cas, la construction a pu reprendre cette couche du cache : relancez-la avec `--no-cache` (le dépôt Maven, monté en cache, est conservé).

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le nombre de vulnérabilités `library` n'a pas bougé. Pourquoi ? Où faut-il agir ?
2. L'épinglage par empreinte empêche les surprises… et les correctifs. Qui met l'empreinte à jour, et comment le sait-il ?
3. Kubernetes ignore `HEALTHCHECK`. Par quoi est-il remplacé dans `campus-depart.yaml` ?

</div>

---

## Exercice 2 : Monter un registre privé et y brancher k3s

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Sans authentification, qui atteint le registre peut lire **et remplacer** vos images.
* **TLS** protège le transport et prouve l'identité du registre ; le **mot de passe** prouve celle du client. Il faut les deux.
* Docker et k3s sont deux clients distincts : chacun a sa propre configuration.

</div>

### Étape 1 : Attaquer le registre « tout simple »

**À faire :** lancez le registre proposé par le collègue, poussez-y l'image actuelle, puis prenez la place d'une machine quelconque du réseau.

**Terminal `lab`**

```bash
# VOLONTAIREMENT NON SÉCURISÉ — démonstration : ni TLS, ni mot de passe, toutes les interfaces
docker run -d --name registre-ouvert -p 5000:5000 registry:2.8.3
# L'équipe pousse l'image actuelle : aucun identifiant demandé
docker tag regaieg/campus:backend-1.0.0 localhost:5000/campus/backend:1.0.0
docker push -q localhost:5000/campus/backend:1.0.0
# Depuis le réseau (adresse IP de lab, pas localhost) : qui êtes-vous ? personne ne le demande
IP=$(hostname -I | awk '{print $1}')
# Liste les images du registre, puis les tags du backend
curl -s http://$IP:5000/v2/_catalog
curl -s http://$IP:5000/v2/campus/backend/tags/list
```

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Démonstration d'attaque : remplacer une image (registre de lab uniquement)</strong></p>

L'« image piégée » est ici une simple image Alpine, inoffensive. Un vrai attaquant partirait de la vôtre et y ajouterait sa porte dérobée.

**Terminal `lab`**

```bash
# L'attaquant publie SON image sous le nom et le tag de la vôtre
docker pull -q alpine:3.22
docker tag alpine:3.22 localhost:5000/campus/backend:1.0.0
docker push -q localhost:5000/campus/backend:1.0.0
# L'équipe tire « son » backend (copie locale supprimée : l'image vient bien du registre)… et obtient Alpine
docker rmi localhost:5000/campus/backend:1.0.0
docker pull -q localhost:5000/campus/backend:1.0.0
docker run --rm localhost:5000/campus/backend:1.0.0 cat /etc/os-release | head -1
# Supprime le registre ouvert et son volume
docker rm -f -v registre-ouvert
```

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
{"repositories":["campus/backend"]}
{"name":"campus/backend","tags":["1.0.0"]}
…
NAME="Alpine Linux"
```

Aucune alerte, aucun mot de passe : au prochain redémarrage de pod, le cluster aurait exécuté l'image de l'attaquant.

</details>

### Étape 2 : Créer le certificat et le compte

**À faire :** générez le certificat du registre et un compte au mot de passe aléatoire.

**Terminal `lab`**

```bash
# Dossiers du registre, accessibles à vous seul
mkdir -p ~/registre/certs ~/registre/auth ~/registre/data && chmod 700 ~/registre && cd ~/registre
# « lab » doit désigner une adresse de la boucle locale : 127.0.1.1 attendu
getent hosts lab
# Certificat auto-signé valable un an, pour le nom « lab »
openssl req -x509 -newkey rsa:4096 -sha256 -days 365 -nodes \
  -keyout certs/registre.key -out certs/registre.crt \
  -subj "/CN=lab" -addext "subjectAltName=DNS:lab,IP:127.0.1.1"
# Mot de passe aléatoire, dans un fichier lisible par vous seul
(umask 077; openssl rand -hex 16 > mdp-campus-ci.txt)
# Compte campus-ci, mot de passe haché avec bcrypt (-B) ; lu sur l'entrée standard (-i), il reste hors de l'historique
htpasswd -n -i -B -C 12 campus-ci < mdp-campus-ci.txt > auth/htpasswd
# Le fichier ne contient que l'empreinte bcrypt ($2y$…)
cat auth/htpasswd
```

| Élément | Pourquoi |
| :--- | :--- |
| `subjectAltName` (SAN) | les clients actuels vérifient le nom dans le **SAN** et ignorent le `CN` : sans lui, le certificat est refusé |
| `-nodes` | clé privée sans phrase secrète, pour que le registre démarre seul : protégez le fichier |
| `htpasswd -B` (bcrypt) | seul format accepté par `registry:2` ; volontairement lent, il freine le cassage hors ligne |

### Étape 3 : Lancer le registre durci

**À faire :** lancez le registre avec TLS, authentification et les options d'exécution de l'atelier 04.

**Terminal `lab`**

```bash
# Registre privé : boucle locale, TLS, mot de passe, conteneur durci
docker run -d --name registre --restart unless-stopped \
  -p 127.0.1.1:5000:5000 \
  --user "$(id -u):$(id -g)" --read-only --tmpfs /tmp \
  --cap-drop ALL --security-opt no-new-privileges --memory 256m \
  -v ~/registre/data:/var/lib/registry \
  -v ~/registre/certs:/certs:ro \
  -v ~/registre/auth:/auth:ro \
  -e REGISTRY_HTTP_TLS_CERTIFICATE=/certs/registre.crt \
  -e REGISTRY_HTTP_TLS_KEY=/certs/registre.key \
  -e REGISTRY_AUTH=htpasswd \
  -e REGISTRY_AUTH_HTPASSWD_REALM="Registre Horizon" \
  -e REGISTRY_AUTH_HTPASSWD_PATH=/auth/htpasswd \
  registry:2.8.3
# Sans faire confiance au certificat : refus du client
curl -s https://lab:5000/v2/_catalog || echo "code curl : $?"
# Ajoute le certificat aux autorités reconnues par Ubuntu (curl, trivy…)
sudo cp ~/registre/certs/registre.crt /usr/local/share/ca-certificates/registre-lab.crt
sudo update-ca-certificates
# Le certificat est accepté, mais sans mot de passe : 401
curl -s -o /dev/null -w '%{http_code}\n' https://lab:5000/v2/_catalog
```

`-p 127.0.1.1:5000:5000` n'écoute que sur la boucle locale : avec un seul nœud, k3s et Docker sont sur la même machine. Sur un cluster à plusieurs nœuds, vous écouteriez sur l'adresse du réseau **privé**, filtrée par pare-feu.

**À faire :** déclarez le certificat à Docker, connectez-vous et poussez l'image durcie.

**Terminal `lab`**

```bash
# Docker cherche l'autorité de chaque registre dans /etc/docker/certs.d/<registre>:<port>/ca.crt (sans redémarrage)
sudo mkdir -p /etc/docker/certs.d/lab:5000
sudo cp ~/registre/certs/registre.crt /etc/docker/certs.d/lab:5000/ca.crt
# Sans connexion, la poussée est refusée
docker tag campus/backend:1.1.0 lab:5000/campus/backend:1.1.0
docker push -q lab:5000/campus/backend:1.1.0
# Connexion : le mot de passe passe par l'entrée standard, pas par la ligne de commande
docker login lab:5000 -u campus-ci --password-stdin < ~/registre/mdp-campus-ci.txt
# Cette fois, l'image est acceptée
docker push -q lab:5000/campus/backend:1.1.0
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
code curl : 60
401
… no basic auth credentials
Login Succeeded
lab:5000/campus/backend:1.1.0
```

Docker avertit que le mot de passe est enregistré **sans chiffrement** (simple base64) dans `~/.docker/config.json` : sur un poste réel, utilisez un *credential helper*.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le registre ne démarre pas, ou <code>connection refused</code></strong></summary>

`docker logs registre` donne la cause. Le plus souvent : un chemin de certificat faux, ou `getent hosts lab` qui ne répond pas `127.0.1.1` (adaptez alors l'option `-p` et le SAN à l'adresse affichée).

Docker considère les adresses `127.x.x.x` comme locales et y tolère un registre sans certificat reconnu. Le fichier `certs.d` est donc indispensable depuis **toute autre machine** ; on le pose ici pour prendre la bonne habitude.

</details>

### Étape 4 : Déclarer le registre à k3s

`docker login` ne concerne que Docker. k3s tire ses images avec **containerd**, qui ne connaît ni votre certificat ni votre mot de passe.

**À faire :** constatez le refus.

**Terminal `lab`**

```bash
# k3s tente de tirer l'image : refusé (certificat inconnu ou authentification absente)
sudo k3s crictl pull lab:5000/campus/backend:1.1.0
```

**À faire :** écrivez `~/atelier05/registries.yaml` à partir du squelette. Laissez `MOT_DE_PASSE` tel quel : la commande suivante le remplace, il ne transite donc pas par votre éditeur.

```yaml
configs:
  "???":                     # le registre, tel qu'il apparaît au début du nom de l'image
    auth:
      ???: campus-ci
      password: MOT_DE_PASSE
    tls:
      ???: /etc/rancher/k3s/registre-lab.crt   # l'autorité qui a signé le certificat du registre
```

<details class="tip" markdown>
<summary><strong>Indice : les noms des clés</strong></summary>

La documentation de k3s, page « Private Registry Configuration », décrit `configs`. Pour `auth`, cherchez les deux clés d'une authentification simple. Pour `tls`, trois clés désignent un fichier (`cert_file`, `key_file`, `ca_file`) : les deux premières servent à un certificat **client**. N'utilisez pas `insecure_skip_verify` : elle désactive la protection que vous venez de poser.

</details>

**À faire :** installez le fichier, redémarrez k3s, puis refaites le test.

**Terminal `lab`**

```bash
# Sauvegarde un éventuel fichier existant
sudo test -f /etc/rancher/k3s/registries.yaml && sudo cp /etc/rancher/k3s/registries.yaml /etc/rancher/k3s/registries.yaml.avant-atelier05
# Copie le certificat pour k3s
sudo install -m 644 ~/registre/certs/registre.crt /etc/rancher/k3s/registre-lab.crt
# Insère le mot de passe et installe le fichier, lisible par root seul
sed "s/MOT_DE_PASSE/$(cat ~/registre/mdp-campus-ci.txt)/" ~/atelier05/registries.yaml \
  | sudo install -m 600 /dev/stdin /etc/rancher/k3s/registries.yaml
# k3s ne lit ce fichier qu'au démarrage (les pods continuent de tourner pendant le redémarrage)
sudo systemctl restart k3s
# Attend que le nœud soit prêt, puis refait le test
kubectl wait --for=condition=Ready node/lab --timeout=120s
sudo k3s crictl pull lab:5000/campus/backend:1.1.0
```

Si `kubectl` répond `connection refused`, l'API redémarre : attendez 15 secondes et relancez. Si k3s ne démarre pas, `sudo journalctl -u k3s -n 30` montre l'erreur, presque toujours une indentation.

### Étape 5 : Déployer le Campus depuis le registre privé

**À faire :** remplacez l'image du backend et vérifiez.

**Terminal `lab`**

```bash
# Remplace l'image du conteneur « backend »
kubectl -n campus set image deployment/campus-backend backend=lab:5000/campus/backend:1.1.0
# Attend la fin du déploiement (Spring Boot met 20 à 60 secondes à démarrer)
kubectl -n campus rollout status deployment/campus-backend --timeout=240s
# L'utilisateur du conteneur, puis la santé de l'application
kubectl -n campus exec deploy/campus-backend -- id
kubectl -n campus exec deploy/campus-backend -- wget -qO- http://127.0.0.1:8080/actuator/health/readiness
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
deployment "campus-backend" successfully rolled out
uid=10001(campus) gid=10001(campus) groups=10001(campus)
{"status":"UP"}
```

</details>

| | `registries.yaml` | `imagePullSecrets` |
| :--- | :--- | :--- |
| Portée | **tout le nœud** : chaque pod, de tout namespace | un namespace (Secret référencé par le pod ou son ServiceAccount) |
| Où est le secret | fichier root sur chaque nœud | dans etcd ou SQLite, lisible par qui lit les Secrets du namespace |
| Certificat privé | oui (`ca_file`) | non : le certificat se règle toujours sur le nœud |
| Mise à jour | sur chaque nœud, puis redémarrage de k3s | `kubectl`, sans redémarrage |
| Convient si | petit cluster, une seule équipe | plusieurs équipes ou clients sur le même cluster |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Avec `registries.yaml`, un pod du namespace `test` peut-il tirer l'image du backend ? Est-ce un problème chez vous ?
2. Le compte `campus-ci` sert à pousser **et** à tirer : `htpasswd` authentifie, mais n'accorde pas de droits différents. Que peut faire un attaquant qui lit `registries.yaml` sur un nœud ? Quel type de registre permettrait de l'éviter ?

</div>

---

## Exercice 3 : Poser une barrière d'analyse

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un scan qui affiche un tableau informe ; un scan qui renvoie un **code d'erreur** protège.
* Face à une vulnérabilité, trois réponses : corriger, accorder une exception **datée et justifiée**, ou refuser l'image.

</div>

### Étape 1 : Bloquer, puis corriger

Vous venez de mettre en production une image sans passer la barrière. Qu'aurait-elle dit ?

**À faire :** lancez le scan bloquant sur l'image **telle qu'elle est dans le registre**.

**Terminal `lab`**

```bash
cd ~/atelier05
# Scan bloquant ; --image-src remote : lit le registre, et non la copie locale (Trivy réutilise votre docker login)
trivy image -q --scanners vuln --image-src remote \
  --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 lab:5000/campus/backend:1.1.0
# Le verdict : 0 = l'image passe, 1 = elle est refusée
echo "code retour : $?"
```

Le verdict est **1**. Repérez dans le tableau la ligne `org.postgresql:postgresql`, installée en `42.6.0`, avec `CVE-2024-1597` (CRITICAL, injection SQL).

**À faire :** corrigez-la : montez le pilote en `42.7.12`, reconstruisez (une à deux minutes grâce au cache) et refaites le scan sur cette bibliothèque.

**Terminal `lab`**

```bash
# Monte la version du pilote PostgreSQL et vérifie la modification
sed -i 's#<version>42.6.0</version>#<version>42.7.12</version>#' backend/pom.xml && grep -A1 '<artifactId>postgresql' backend/pom.xml
# Reconstruit sous un NOUVEAU tag : un tag publié ne se réécrit pas
docker build -q -t campus/backend:1.1.1 backend
# Cherche la CVE dans la nouvelle image : aucune ligne attendue
trivy image -q --scanners vuln --severity HIGH,CRITICAL campus/backend:1.1.1 | grep CVE-2024-1597 || echo "CVE-2024-1597 corrigée"
```

### Étape 2 : Accorder une exception, avec une date de fin

D'autres failles restent, plusieurs dizaines : elles viennent surtout de Spring Boot `3.2.4` et du Tomcat qu'il embarque. Les corriger demande une montée de version de Spring Boot, avec des tests : c'est un travail planifié, pas une commande.

**À faire :** choisissez **une** CVE restante, lisez sa fiche (lien `avd.aquasec.com` du tableau) et écrivez `~/atelier05/.trivyignore`. L'entrée contient :

* en commentaires (`#`) : la bibliothèque concernée, la raison pour laquelle la faille n'est pas exploitable **dans le Campus** (ou la mesure qui réduit le risque), le responsable et la correction prévue ;
* la ligne d'exception, avec une date d'expiration dans 30 jours au plus.

**À faire :** relancez le scan bloquant sur `campus/backend:1.1.1` depuis `~/atelier05`, sans `--image-src remote`.

<details class="tip" markdown>
<summary><strong>Indice : la date d'expiration</strong></summary>

La forme est `CVE-AAAA-NNNNN exp:AAAA-MM-JJ`. Passé cette date, Trivy signale de nouveau la faille. Le fichier `.trivyignore` est lu dans le dossier **courant**.

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

La CVE choisie a disparu du tableau, mais le code retour reste **1** tant que d'autres failles HIGH ou CRITICAL corrigeables sont présentes. C'est normal : **n'ajoutez pas toutes les CVE** pour obtenir un 0. Selon la barrière, cette image n'a pas le droit d'aller en production. C'est votre politique qui dira quoi faire.

</details>

### Étape 3 : Garder l'inventaire (SBOM)

**À faire :** produisez l'inventaire de l'image, puis interrogez-le.

**Terminal `lab`**

```bash
# Inventaire au format CycloneDX
trivy image -q --format cyclonedx --output sbom-backend-1.1.1.cdx.json campus/backend:1.1.1
# « Utilisons-nous jackson-databind ? En quelle version ? »
jq -r '.components[] | select(.name=="jackson-databind" or .name=="postgresql") | "\(.name) \(.version)"' sbom-backend-1.1.1.cdx.json
# Recherche les failles à partir de l'inventaire seul, sans l'image
trivy sbom -q --severity CRITICAL sbom-backend-1.1.1.cdx.json | head -20
```

Une image propre aujourd'hui sera vulnérable demain sans avoir changé d'un octet : il faut **rescanner** ce qui est déjà publié. La tâche planifiée ressemble à ceci (ne l'installez pas maintenant, l'audit récurrent est le sujet de l'atelier 13) :

```text
# crontab : chaque jour à 6 h, analyse l'image en production dans le registre
0 6 * * * trivy image -q --image-src remote --severity HIGH,CRITICAL --ignore-unfixed lab:5000/campus/backend:1.1.0 > /home/ubuntu/scan-backend.txt 2>&1
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. `--ignore-unfixed` masque les failles sans correctif. Pourquoi est-ce raisonnable pour une barrière, et dangereux si c'est votre seul contrôle ?
2. Demain matin, une faille critique est annoncée dans `jackson-databind`. Que lancez-vous, et sur quoi ?

</div>

---

## Exercice 4 : Rédiger la politique d'analyse d'images

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un outil ne décide pas : il applique un seuil que **quelqu'un** a choisi, avec des délais et des responsables.

</div>

**À faire :** complétez `~/livrables/POLITIQUE-ANALYSE-IMAGES.md` (`micro ~/livrables/POLITIQUE-ANALYSE-IMAGES.md`). Écrivez-la pour **votre** équipe, pas pour l'Université Horizon : vous la remporterez. En 15 minutes, visez dans l'ordre :

1. **Sections 3 et 4** : quand analyser, et à quel seuil une image est refusée. Reprenez les commandes de l'exercice 3.
2. **Section 5** : les délais par sévérité. Un délai qu'on ne tiendra pas est pire qu'un délai plus long.
3. **Section 6** : les exceptions. Recopiez la vôtre dans le tableau.
4. **Sections 1, 7 et 9** : images de base, registre, responsables.
5. Le reste, si le temps le permet.

Puis testez-la sur un cas réel : d'après votre texte, l'image `campus/backend:1.1.1` a-t-elle le droit d'aller en production ? Qui tranche, et sous quel délai est-elle corrigée ? Si la politique ne permet pas de répondre, complétez-la.

<details class="tip" markdown>
<summary><strong>Indice : fixer un délai</strong></summary>

Partez de deux questions. En combien de temps une faille publiée est-elle exploitée (de quelques heures à quelques jours pour les plus graves, avec des attaques automatisées) ? En combien de temps savez-vous livrer un correctif, de la modification à la production ? Si le second chiffre dépasse le premier, prévoyez une mesure d'attente : couper l'exposition, filtrer, désactiver la fonction.

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* **Dans Bitbucket Pipelines**, l'ordre des contrôles est toujours le même. Vous écrirez ce pipeline à l'atelier 12.

| Étape du pipeline | Contrôle | Bloquant |
| :--- | :--- | :---: |
| Avant la construction | `hadolint` | oui |
| Après la construction, **avant** le push | `trivy image --exit-code 1` et `.trivyignore` versionné | oui |
| Après la barrière | SBOM conservé en *artifact*, puis push | non |
| Pipeline planifié (*Schedules*), chaque jour | scan des images **en production**, alerte | alerte |

* **Votre registre** : Bitbucket n'en fournit pas. Lequel utilisez-vous (Docker Hub, ECR, Harbor, autre) ? Est-il privé ? Le compte du pipeline et celui des nœuds sont-ils différents ?
* **Vos nœuds k3s** : `sudo cat /etc/rancher/k3s/registries.yaml` et `sudo ls -l` sur ce fichier. Cherchez `insecure_skip_verify` et un mode trop ouvert.

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin</strong></summary>

* **Autorisation fine :** Harbor ajoute projets, rôles, comptes robots en lecture seule, tags immuables et scan intégré.
* **Signature :** Cosign signe l'empreinte d'une image ; un contrôleur d'admission refuse les images non signées. Le scan dit « pas de faille connue », la signature dit « vient bien de nous ».
* **Par namespace :** `kubectl -n campus create secret docker-registry …`, puis `imagePullSecrets` dans le pod, à la place de la section `auth` de `registries.yaml`.
* **Autorité interne :** une petite autorité de certification signe le certificat de chaque service ; les clients ne font confiance qu'à elle.

</details>

---

## À retenir

* Durcir le Dockerfile corrige le **système** de l'image ; les bibliothèques de l'application se corrigent dans le `pom.xml`.
* Un registre ouvert permet de **remplacer** une image. Il faut TLS, une authentification et une écoute limitée.
* Docker et k3s ont chacun leur configuration : `/etc/docker/certs.d/` pour l'un, `/etc/rancher/k3s/registries.yaml` (mode 600) pour l'autre.
* Une barrière, c'est un **code retour** placé **avant** le push ; une exception, c'est une justification, un responsable et une date de fin.
* Le SBOM répond en quelques secondes à « sommes-nous concernés ? ».

Vos images sont maîtrisées, de leur construction au registre. Mais quiconque détient un accès au cluster peut encore y déployer ce qu'il veut et y lire les Secrets : l'atelier 06 protège l'**accès au cluster**.

---

## Critères de Validation (Checklist)

- [ ] **Livrable 1 :** `~/atelier05/backend/Dockerfile` et `.dockerignore`, auto-évalués à 13/13 (ou chaque écart expliqué).
- [ ] `hadolint` ne signale rien et le conteneur tourne en `uid=10001`.
- [ ] `curl` sur `https://lab:5000/v2/_catalog` sans identifiant répond `401`.
- [ ] `sudo k3s crictl pull lab:5000/campus/backend:1.1.0` réussit, et `registries.yaml` est en mode `600`.
- [ ] Le pod `campus-backend` utilise l'image `lab:5000/campus/backend:1.1.0` et répond `UP`.
- [ ] `CVE-2024-1597` a disparu de l'image `1.1.1` et votre `.trivyignore` contient une exception justifiée et datée.
- [ ] **Livrable 2 :** `POLITIQUE-ANALYSE-IMAGES.md` dit qui décide, quand on analyse, à quel seuil on bloque et sous quel délai on corrige.

---

## Nettoyage

Gardez le registre jusqu'à l'atelier 12 : il ne gêne pas les ateliers suivants. L'atelier 12 utilise son propre registre sur le même port : lancez ce script avant de le commencer.

**Terminal `lab`**

```bash
# Supprime registre, certificats, déclaration k3s et namespace campus ; conserve ~/atelier05 et ~/livrables
bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh
```

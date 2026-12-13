# Énoncé corrigé — Atelier 05bis : Valider l'image et la déployer : registre privé, analyse, pipeline et politique (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Montrer** pourquoi un registre sans mot de passe est dangereux, puis **monter** un registre privé, déclaré à k3s.
* **Inventorier** une image (SBOM), puis **poser** une barrière d'analyse qui bloque une image vulnérable.
* **Intégrer** ce scan d'image dans un vrai pipeline Bitbucket : il tourne seul à chaque push, et refuse l'image.
* **Rédiger** la politique d'analyse d'images de votre équipe.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 05</strong></p>

Même application, mêmes objectifs que l'Atelier 05, mais **vous trouvez vous-même** les commandes clés : des missions validées par des tests, une attaque à mener, des prédictions. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez **deux terminaux** sur votre machine : `ssh lab` (Atelier 00). La construction du backend dure quelques minutes.
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : missions validées par des tests, attaque à mener, prédictions à écrire avant de vérifier.
* Dans le Dockerfile et le fichier YAML, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Le **Résultat attendu** vous dit si votre commande est juste. Bloqué ? Ouvrez l'indice, relisez le cours, puis demandez au formateur.
* Le livrable `~/livrables/POLITIQUE-ANALYSE-IMAGES.md` est rédigé par vous.
* Le registre écoute sur `127.0.0.1` seulement, sans TLS : acceptable pour un lab. **En production, TLS est obligatoire.**
* **À créer avant l'atelier, pour l'exercice 3 :** un compte **Bitbucket Cloud** gratuit, même vide : l'espace de travail et le dépôt se créent pendant l'exercice. Le même compte servira jusqu'à la fin de la formation.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/05bis-Registre-Prive-Politique-Analyse/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

À l'Atelier 04, vous avez durci le Dockerfile du backend Spring Boot du Campus. Ce Dockerfile durci vous est fourni : vous reconstruisez l'image `campus/backend:1.1.0` à l'étape 0, et l'atelier se suffit à lui-même. Reste à la **valider** avant de la **déployer**. Un collègue propose « un petit registre interne, sans mot de passe, c'est plus simple ». La direction demande une règle écrite : **quelle image a le droit d'aller en production ?**

```text
 Atelier 04 : Dockerfile durci ──► build ──► image campus/backend:1.1.0
 Atelier 05 :                                    │
                                                 ▼
            trivy (barrière) ──► registre privé ──► déploiement k3s
            │ refus si HIGH/CRITICAL   (mot de passe)
            └──► SBOM (inventaire)

 puis la même barrière, automatique :   git push ──► Bitbucket Pipelines ──► build ──► trivy
```

---

## Étape 0 : Préparer le dossier

**a) Objectif :** remettre le Campus dans son état de départ et créer vos dossiers de travail.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas ; `--wait=true` : attend la fin de la suppression)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Crée le dossier de l'atelier et le dossier des livrables
mkdir -p ~/atelier05 ~/livrables
```

**b) Objectif :** récupérer les fichiers de l'atelier et le modèle du livrable (sans écraser une version déjà commencée), puis construire l'image durcie du backend à partir du Dockerfile durci fourni (3 à 5 minutes).

**Terminal `lab`**

```bash
# Copie les fichiers de l'atelier (scripts, modèles)
cp ~/formation/ateliers/05bis-Registre-Prive-Politique-Analyse/starter/* ~/atelier05/

# Copie le modèle du livrable, sauf s'il existe déjà (`--update=none` : ne remplace pas un fichier déjà là)
cp --update=none ~/atelier05/POLITIQUE-ANALYSE-IMAGES.md ~/livrables/

# Se place dans le dossier de l'atelier
cd ~/atelier05

# Copie le code du backend du Campus
cp -r ~/formation/campus-app/backend ~/atelier05/backend

# Installe le Dockerfile durci fourni (celui de l'Atelier 04) et sa liste d'exclusions
cp ~/atelier05/Dockerfile.durci ~/atelier05/backend/Dockerfile
cp ~/atelier05/dockerignore.durci ~/atelier05/backend/.dockerignore

# Construit l'image durcie du backend (3 à 5 minutes ; quelques secondes si elle existe déjà)
docker build -t campus/backend:1.1.0 ~/atelier05/backend

# Vérifie que l'image est là
docker images campus/backend:1.1.0
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

la construction se termine par `naming to docker.io/campus/backend:1.1.0`, puis une ligne `campus/backend   1.1.0   …`.

</div>

---

## Exercice 1 : Un registre privé, avec mot de passe

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un registre sans mot de passe laisse **n'importe qui remplacer** vos images.
* k3s connaît le registre et son mot de passe par le fichier `registries.yaml`.

</div>

**a) Objectif :** reproduire la proposition du collègue : un registre **sans mot de passe**, où l'équipe pousse son backend.

**Terminal `lab`**

```bash
# Crée un registre d'images SANS mot de passe : n'importe qui peut y pousser une image
# (VOLONTAIREMENT NON SÉCURISÉ, pour la démonstration ; il écoute sur 127.0.0.1, port 5000) (`--name` : donne un nom au conteneur)
docker run -d --name registre-ouvert -p 127.0.0.1:5000:5000 registry:2.8.3

# Donne au backend son nom dans ce registre
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0

# Pousse le backend dans le registre
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

**b) Objectif :** remplacer le backend de l'équipe par une autre image, sans que le registre demande qui vous êtes.

**Attaque :** vous êtes un attaquant qui a accès au registre ouvert. **Remplacez le backend de l'équipe** par l'image `alpine:3.20`, sous **le même nom et le même tag**. Personne ne vous demandera qui vous êtes.

**Avant d'attaquer**, prédisez : quand l'équipe retéléchargera « son » backend, que recevra-t-elle ?

**Terminal `lab`** : à vous de trouver les deux commandes (vous venez de les utiliser pour le vrai backend, à l'étape a).

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Une première commande donne à `alpine:3.20` le **nom complet** du backend dans le registre (`127.0.0.1:5000/campus/backend:1.1.0`).
* Une seconde l'envoie dans le registre.
* Ce sont les deux dernières commandes de l'étape a), avec une autre image de départ.

</details>

**c) Objectif :** vérifier l'attaque, du côté de l'équipe, puis arrêter la démonstration.

**Terminal `lab`**

```bash
# Supprime la copie locale du backend
docker rmi 127.0.0.1:5000/campus/backend:1.1.0

# Retélécharge le backend depuis le registre
docker pull -q 127.0.0.1:5000/campus/backend:1.1.0

# Affiche le système de l'image obtenue (`--rm` : supprime le conteneur quand il s'arrête)
docker run --rm 127.0.0.1:5000/campus/backend:1.1.0 head -1 /etc/os-release

# Fin de la démonstration : supprime le registre ouvert
docker rm -f -v registre-ouvert

# Supprime l'image piégée
docker rmi 127.0.0.1:5000/campus/backend:1.1.0
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`NAME="Alpine Linux"` : l'équipe a reçu l'image de l'attaquant. Votre prédiction était-elle juste ? Le registre n'a demandé l'identité de personne.

</div>

**d) Objectif :** lancer un registre privé, avec un compte `campus-ci` et un mot de passe aléatoire, et vérifier qu'il refuse les anonymes.

**Terminal `lab`**

```bash
# Affiche le script (chaque option est expliquée)
cat lancer-registre.sh

# Lance le registre privé
bash lancer-registre.sh

# Interroge le registre SANS mot de passe
curl -s -i http://127.0.0.1:5000/v2/_catalog | head -1
```

Ce que fait `lancer-registre.sh`, en trois temps :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Mot de passe | `openssl rand -hex 16` tire un mot de passe au hasard, rangé dans `~/registre/mdp-campus-ci.txt` (`umask 077` : lisible par vous seul) | personne ne le choisit ni ne le tape |
| 2. Empreinte | `htpasswd -B` calcule l'empreinte **bcrypt** du mot de passe, dans `~/registre/auth/htpasswd` | le registre ne garde jamais le mot de passe en clair |
| 3. Registre | `docker run … registry:2.8.3` avec `REGISTRY_AUTH=htpasswd`, sur `127.0.0.1:5000`, durci comme à l'Atelier 04 (`--read-only`, `--cap-drop ALL`, `no-new-privileges`, `--memory`) | mot de passe obligatoire pour pousser et pour tirer |


<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`HTTP/1.1 401 Unauthorized` : le registre refuse.

</div>

**e) Objectif :** se connecter au registre sans exposer le mot de passe, puis y pousser le backend.

**Terminal `lab`**

```bash
# À compléter : se connecte ; le mot de passe est lu sur l'entrée standard (le fichier), jamais tapé en argument
docker login 127.0.0.1:5000 -u campus-ci --password-stdin < ~/registre/mdp-campus-ci.txt

# À compléter : donne au backend son nom dans le registre privé, puis le pousse
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un mot de passe passé en argument reste dans l'historique et dans la liste des processus. L'option qui le lit sur l'entrée standard est `--password-stdin` (cours, « Registre privé, barrière et exceptions datées »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`Login Succeeded`, puis le nom de l'image poussée.

</div>

**f) Objectif :** apprendre à k3s où tirer les images du registre privé, et avec quel compte. Le script redémarre k3s ; les pods continuent de tourner.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment k3s tire une image</strong></p>

* Les images des pods ne sont pas tirées par Docker, mais par **containerd**, le moteur de conteneurs de k3s. Il ne connaît pas votre `docker login` : pour lui, le registre privé est inconnu.
* k3s lit, **à son démarrage**, un fichier unique : `/etc/rancher/k3s/registries.yaml`. Il vaut pour tout le nœud, donc pour tous les namespaces.

| Partie du fichier | Question à laquelle elle répond | Ici |
| :--- | :--- | :--- |
| `mirrors` → `endpoint` | **où** tirer les images de ce registre ? | `http://127.0.0.1:5000` (http : le registre n'écoute que sur `lab` ; https en production) |
| `configs` → `auth` | **avec quel compte** ? (et, en production, quel certificat TLS) | le compte `campus-ci` et son mot de passe |

* Le fichier contient un mot de passe : il est réservé à root (droits `600`).
* Il n'est relu qu'au démarrage : après une modification, on **redémarre k3s**. Les pods déjà lancés continuent de tourner.
* Un Kubernetes « classique » fait autrement : un Secret `imagePullSecrets` dans chaque namespace (cours, « Déclarer un registre privé à k3s »).

</div>

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro registries.yaml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| sous `endpoint:` | l'adresse complète du registre, **en HTTP** (pas de TLS dans ce lab), entre guillemets |
| `username: ???` | le compte créé par `lancer-registre.sh`, celui de votre `docker login` |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Déclaration du registre privé à k3s (atelier 05)
# Installé dans /etc/rancher/k3s/registries.yaml ; MOT_DE_PASSE est remplacé au moment de l'installation.
mirrors:
  "127.0.0.1:5000":
    endpoint:
      - "http://127.0.0.1:5000"                       # boucle locale seulement : pas de TLS dans ce lab
configs:
  "127.0.0.1:5000":
    auth:
      username: campus-ci
      password: MOT_DE_PASSE
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' registries.yaml

# Affiche le script
cat declarer-registre-k3s.sh

# Installe la déclaration et redémarre k3s
bash declarer-registre-k3s.sh
```

Ce que fait `declarer-registre-k3s.sh`, en trois temps :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Sauvegarde | copie l'ancien `/etc/rancher/k3s/registries.yaml`, s'il existe | le nettoyage de l'atelier le remet en place |
| 2. Installation | remplace `MOT_DE_PASSE` par le contenu de `~/registre/mdp-campus-ci.txt`, puis installe le fichier avec `sudo install -m 600` | le mot de passe n'est jamais tapé ni affiché ; seul root peut lire le fichier |
| 3. Redémarrage | `sudo systemctl restart k3s`, puis `kubectl wait --for=condition=Ready node/lab` | k3s ne relit ce fichier qu'au démarrage ; on attend que le nœud soit de nouveau prêt |



<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `mirrors` dit à k3s **où** tirer les images de ce registre : une adresse de la forme `http://adresse:port`, celle que vous utilisez depuis le début de l'exercice.
* `configs` dit **avec quel compte** : le nom qui suit `-u` dans votre `docker login`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`node/lab condition met`.

</div>

**g) Objectif :** faire tirer le backend du Campus depuis le registre privé, et vérifier qu'il tourne en non-root.

**Mission :** faire tourner le backend du Campus avec **votre** image, tirée du registre privé. C'est réussi quand la mise à jour se termine et que le pod tourne en `uid=10001`.

**Terminal `lab`**

```bash
# À compléter : change l'image du conteneur « backend » du Deployment campus-backend
kubectl -n campus set image deployment/campus-backend backend=127.0.0.1:5000/campus/backend:1.1.0

# Attend la fin de la mise à jour (`--timeout` : abandonne après ce délai)
kubectl -n campus rollout status deployment/campus-backend --timeout=240s

# Test : l'utilisateur dans le pod
kubectl -n campus exec deploy/campus-backend -- id
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Vous avez changé l'image d'un Deployment à l'Atelier 02 (cours, « Pas 7 · Scaler, mettre à jour, revenir »).
* La mise à jour reste bloquée ? `kubectl -n campus get pods` : un `ImagePullBackOff` veut dire que k3s ne sait pas tirer l'image : relisez votre `registries.yaml`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`successfully rolled out`, puis `uid=10001(campus)`.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Authentification n'est pas autorisation</strong></p>

Votre registre **authentifie** (il demande qui vous êtes), mais n'**autorise** rien de plus fin : tout compte connu peut pousser et tirer **toutes** les images. Un registre d'entreprise (Harbor, GitLab Container Registry, Amazon ECR, Azure Container Registry) donne des **rôles par projet** :

| Compte | Droit utile | Droit à refuser |
| :--- | :--- | :--- |
| la CI (`campus-ci`) | **pousser** dans `campus/*` | pousser ailleurs, supprimer |
| les nœuds k3s | **tirer** `campus/*` | pousser |
| un développeur | tirer | pousser en production |

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le mot de passe de `campus-ci` est écrit dans `/etc/rancher/k3s/registries.yaml`. Qui peut le lire ? Dans un pipeline Bitbucket, où le rangeriez-vous ?
2. Faut-il le même compte pour les nœuds (qui tirent) et pour la CI (qui pousse) ?

</div>

---

## Exercice 2 : Un inventaire, puis une barrière d'analyse

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* L'inventaire (SBOM) dit **ce que contient** l'image ; le scan dit lesquels de ces composants ont une faille connue.
* Une barrière n'arrête rien si elle ne renvoie pas un **code d'erreur** (`--exit-code 1`).
* Une exception est **écrite, justifiée et datée** ; on ne baisse jamais le seuil.

</div>

**a) Objectif :** produire l'inventaire de l'image (SBOM), la liste de ses composants, et y retrouver une bibliothèque précise.

Avant de chercher des failles, il faut savoir **ce que contient** l'image. Son **inventaire** (SBOM) est la liste de tous ses composants, avec leur version exacte (cours, « On ne peut pas sécuriser ce que l'on ne voit pas »). C'est aussi lui qui répondra, le jour où une nouvelle faille sera publiée, à la question « sommes-nous touchés ? », sans rescanner chaque image.

**Enquête :** la direction demande : « **Utilisons-nous le pilote PostgreSQL, et en quelle version ?** ». Répondez avec l'inventaire de l'image (SBOM).

**Terminal `lab`**

```bash
# Produit l'inventaire de l'image (SBOM) dans un fichier ; rien ne s'affiche à l'écran (`--format cyclonedx` : le format standard d'inventaire ; `--output` : le fichier à écrire)
trivy image -q --format cyclonedx --output ~/livrables/sbom-backend-1.1.0.cdx.json campus/backend:1.1.0

# Compte les composants de l'inventaire
jq '.components | length' ~/livrables/sbom-backend-1.1.0.cdx.json

# Affiche les 10 premiers composants de l'inventaire : leur nom et leur version
jq -r '.components[] | "\(.name)  \(.version)"' ~/livrables/sbom-backend-1.1.0.cdx.json | head -10
```

`jq` lit le fichier JSON de l'inventaire : `.components[]` prend les composants un par un, et `"\(.name)  \(.version)"` écrit le nom et la version de chacun ; `-r` écrit le texte sans guillemets. `.components | length` compte les composants ; `head -10` garde le début de la liste.

Puis trouvez vous-même, dans le fichier `~/livrables/sbom-backend-1.1.0.cdx.json`, la ligne qui répond à la direction.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le format : `cyclonedx` (cours, « Registre privé, barrière et exceptions datées »).
* Dans la SBOM, chaque bibliothèque Java a un identifiant de la forme `pkg:maven/groupe/nom@version`. Cherchez-y `postgresql` avec `grep`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `pkg:maven/org.postgresql/postgresql@…` : la version du pilote est après le `@`.

Chaque composant de la SBOM a un identifiant standard, le `purl`, de la forme `pkg:type/groupe/nom@version` : ici `maven` (une bibliothèque Java), le groupe `org.postgresql`, le nom `postgresql`, puis sa version. Chercher `postgresql@` avec `grep` répond donc à la question « l'utilisons-nous, et en quelle version ? » en une commande.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Une CVE critique est publiée demain sur `postgresql`. Comment l'inventaire vous dit-il quelles images sont touchées ?

</div>

**b) Objectif :** faire passer l'image par une barrière (toute faille grave corrigeable doit la refuser, par un code retour), lire le rapport, puis décider quoi faire de l'image refusée.

L'inventaire dit **ce que contient** l'image. Trivy fait maintenant le pas suivant : il compare chacun de ces composants à la liste des failles connues (les CVE), et la barrière **refuse** l'image si l'une d'elles est grave et corrigeable.

**Prédire, puis vérifier :** votre image durcie va passer la barrière : toute faille grave corrigeable doit la refuser, par un code retour. **Avant** de lancer, prédisez : sera-t-elle **acceptée** ou **refusée** ? Pourquoi ? (Regardez les nombres du test 4 de l'Atelier 04, exercice 3.)

**Terminal `lab`**

```bash
# La barrière : seules les failles graves (HIGH et CRITICAL) et corrigeables bloquent ; un refus rend le code d'erreur 1
trivy image -q --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 campus/backend:1.1.0 > rapport-trivy.txt

# Affiche le code retour de la commande précédente (0 = accepté, 1 = refusé)
echo $?

# Affiche seulement le résumé du rapport, de la ligne « Report Summary » à la ligne « Legend » (`sed -n '/début/,/fin/p'` : n'affiche que les lignes entre ces deux mots)
sed -n '/Report Summary/,/Legend/p' rapport-trivy.txt

# Affiche chaque ligne qui commence par « Total », avec les 2 lignes au-dessus : le nom de sa partie (`-B2`)
grep -B2 "^Total" rapport-trivy.txt
```

La commande, morceau par morceau :

| Morceau | Ce qu'il fait |
| :--- | :--- |
| `trivy image … campus/backend:1.1.0` | scanne l'image du backend |
| `-q` | sans barre de progression |
| `--scanners vuln` | ne cherche que les failles connues |
| `--severity HIGH,CRITICAL` | ne garde que les failles graves |
| `--ignore-unfixed` | ignore les failles sans correctif |
| `--exit-code 1` | rend `1` s'il trouve une faille : c'est la barrière |
| `> rapport-trivy.txt` | écrit le rapport dans un fichier |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`echo $?` affiche `1` et le résumé du rapport s'affiche : **l'image est refusée, et c'est voulu**. Ses bibliothèques datent de Spring Boot 3.2.4. Attention : Trivy rend aussi `1` quand **la commande elle-même est fausse** ; c'est pourquoi on lit le rapport juste après.

![Terminal lab : echo $? affiche 1 ; sed affiche le résumé du rapport, 0 faille pour alpine et 45 pour app/app.jar ; grep -B2 affiche la partie Java (jar) et sa ligne Total: 45 (HIGH: 35, CRITICAL: 10)](images/atelier05-23-rapport-trivy.png)

Comment lire le rapport :

| Partie | Ce qu'elle dit |
| :--- | :--- |
| `Report Summary` | une ligne par cible : le système (`alpine`) et l'application (`app/app.jar`), avec leur nombre de failles |
| `Total: 45 (HIGH: 35, CRITICAL: 10)` | le nombre de failles d'une cible, par gravité |
| le tableau qui suit | une ligne par faille : bibliothèque, numéro, gravité, version présente, version qui corrige |

`grep -B2 "^Total"` n'affiche que les totaux, avec le nom de leur partie. Ici, un seul : `Java (jar)`, car le système Alpine n'a aucune faille. Vos nombres peuvent différer : la base de Trivy change chaque jour.

</div>

<details class="warning" markdown>
<summary><strong>Le résumé ne s'affiche pas (sed et grep ne montrent rien)</strong></summary>

Le rapport ne contient pas de résultat : la commande Trivy a échoué. Regardez l'écran juste sous la commande Trivy, puis le début du fichier :

```bash
# Affiche les 5 premières lignes du rapport
head -5 rapport-trivy.txt
```

* À l'écran, `FATAL … invalid argument "[high critical]" for "--severity"` : les niveaux sont mal écrits. Ils s'écrivent en **majuscules**, séparés par une virgule **sans espace** ; le fichier est vide.
* Dans le fichier, l'aide de Trivy (`Usage:`) : une option est mal recopiée ; recopiez la commande telle quelle.
* À l'écran, une erreur sur l'image : `campus/backend:1.1.0` n'existe pas ; refaites l'étape 0 b).

Corrigez la commande Trivy, relancez-la, puis relancez `sed` et `grep`.

</details>

**Que faire de l'image refusée ?**

Avant de choisir, regardez **ce que le rapport propose de corriger** : pour chaque faille, il donne la version installée et la version qui la corrige.

**Terminal `lab`**

```bash
# Affiche l'en-tête du tableau et les premières bibliothèques en faute (`-E "A|B"` : les lignes qui contiennent A ou B ; `cut -c1-150` : les 150 premiers caractères, car le tableau est très large)
grep -E "Library|\(app\.jar\)" rapport-trivy.txt | cut -c1-150 | head -5

# Affiche d'où viennent ces bibliothèques : la version de Spring Boot dans le fichier des dépendances du backend (`-A1` : et la ligne qui suit)
grep -A1 "spring-boot-starter-parent" backend/pom.xml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

![Terminal lab : le tableau du rapport montre jackson-core 2.15.4 corrigée en 2.18.8, micrometer-core 1.12.4 corrigée en 1.16.6, tomcat-embed-core 10.1.19 corrigée en 10.1.35 (CRITICAL) ; le pom.xml du backend indique Spring Boot 3.2.4](images/atelier05-24-que-corriger.png)

| Colonne | Ce qu'elle dit |
| :--- | :--- |
| `Library` | la bibliothèque en faute, trouvée dans `app.jar` |
| `Vulnerability` / `Severity` | le numéro de la faille et sa gravité |
| `Status` : `fixed` | un correctif existe (c'est ce que garde `--ignore-unfixed`) |
| `Installed Version` | la version présente dans l'image |
| `Fixed Version` | la ou les versions qui corrigent la faille |

Une case vide veut dire : « même valeur que la ligne du dessus » (la même bibliothèque, ou la même gravité). Vos lignes peuvent différer : la base de Trivy change chaque jour.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Remarque : que montre <code>pom.xml</code> ?</strong></p>

* `pom.xml` est le **fichier des dépendances** du backend Java : il liste les bibliothèques dont l'application a besoin. Maven le lit pour construire `app.jar` (dans le Dockerfile, `mvn package`).
* `spring-boot-starter-parent` est le « **parent** » du projet. Sa ligne `<version>3.2.4</version>` fixe d'un coup la version de **toutes** les bibliothèques fournies par Spring Boot : Tomcat, Jackson, Micrometer… C'est pourquoi l'image contient `tomcat-embed-core 10.1.19` ou `jackson-core 2.15.4` : ce sont les versions choisies par Spring Boot 3.2.4.
* Pour trouver **d'où vient** une bibliothèque précise, Maven affiche l'**arbre des dépendances** (`dependency:tree`). Maven n'est pas installé sur `lab` : on le lance dans un conteneur, comme pendant la construction de l'image (1 à 2 minutes la première fois) :

    ```bash
    # Qui apporte tomcat-embed-core ? (-Dincludes : seulement cette bibliothèque dans l'arbre)
    docker run --rm -v "$PWD/backend:/src:ro" maven:3.9.11-eclipse-temurin-21 sh -c "cp -r /src /b && cd /b && mvn -B -ntp dependency:tree -Dincludes=org.apache.tomcat.embed:tomcat-embed-core" | grep -E "spring-boot-starter|tomcat-embed-core"
    ```

    ```text
    [INFO] \- org.springframework.boot:spring-boot-starter-web:jar:3.2.4:compile
    [INFO]    \- org.springframework.boot:spring-boot-starter-tomcat:jar:3.2.4:compile
    [INFO]       \- org.apache.tomcat.embed:tomcat-embed-core:jar:10.1.19:compile
    ```

    Lisez de haut en bas : `spring-boot-starter-web 3.2.4` apporte `spring-boot-starter-tomcat`, qui apporte `tomcat-embed-core 10.1.19`. La bibliothèque vulnérable n'est pas déclarée directement : elle arrive **par Spring Boot**.
* Pour corriger, on ne change donc pas chaque bibliothèque une par une : on monte la version de Spring Boot, qui fait monter toutes les autres. C'est ce que fait la correction de l'Atelier 13 (Spring Boot 4.2).

</div>

La correction est donc **connue** : monter chaque bibliothèque à sa `Fixed Version`. Mais ces bibliothèques ne sont **pas** dans le Dockerfile : elles sont dans `app.jar`, apportées par Spring Boot `3.2.4`, déclaré dans `pom.xml`. Les monter, c'est changer ce fichier, recompiler et retester l'application : le travail des **développeurs**, pas de celui qui écrit le Dockerfile.

**Le lien avec l'inventaire** : les bibliothèques que Trivy signale sont dans l'inventaire de l'étape a), avec la **même version**.

**Terminal `lab`**

```bash
# Les trois bibliothèques signalées, retrouvées dans l'inventaire
jq -r '.components[] | select(.name == "jackson-core" or .name == "micrometer-core" or .name == "tomcat-embed-core") | "\(.name)  \(.version)"' ~/livrables/sbom-backend-1.1.0.cdx.json

# Le même scan, fait sur l'inventaire au lieu de l'image : plus besoin de l'image, le fichier SBOM suffit
trivy sbom -q --severity HIGH,CRITICAL --ignore-unfixed ~/livrables/sbom-backend-1.1.0.cdx.json | grep -B2 "^Total"
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

![Terminal lab : l'inventaire contient jackson-core 2.15.4, micrometer-core 1.12.4 et tomcat-embed-core 10.1.19 ; trivy sbom trouve le même total que le scan de l'image, 45 failles](images/atelier05-26-inventaire-failles.png)

| Bibliothèque | Dans l'inventaire | Trivy : faille → version qui corrige |
| :--- | :--- | :--- |
| `jackson-core` | `2.15.4` | `CVE-2026-68494` → `2.18.8` |
| `micrometer-core` | `1.12.4` | `CVE-2026-40984` → `1.16.6` |
| `tomcat-embed-core` | `10.1.19` | `CVE-2025-24813` → `10.1.35` |

Même total (45) sur l'image et sur l'inventaire : **Trivy compare chaque version de l'inventaire aux failles connues. Corriger, c'est changer ces versions.**

Conséquence pratique : une fois l'inventaire gardé, **plus besoin de rescanner l'image**. Le jour où de nouvelles failles sont publiées, il suffit de relancer `trivy sbom` sur le fichier : c'est rapide, et cela marche même si l'image n'est plus sur la machine.

</div>

L'image est refusée. Trois réactions sont possibles : **corriger** (monter les bibliothèques, en pratique en montant Spring Boot dans `pom.xml`), **baisser le seuil** (jamais : toutes les autres failles HIGH passeraient), ou **accepter une faille précise**, par écrit et pour un temps limité. C'est le rôle du fichier `.trivyignore`, dont `trivyignore.exemple` est le modèle :

| Ligne du modèle | Ce qu'elle dit |
| :--- | :--- |
| `# Exception accordée le … par …` | **qui** a accepté le risque, et **quand** |
| `# CVE-2024-38816 (spring-webmvc) : …` | **pourquoi** : la faille touche une fonction que le backend n'utilise pas, et sa correction est prévue |
| `CVE-2024-38816 exp:AAAA-MM-JJ` | la faille ignorée, et sa **date de fin** : à cette date, Trivy la signale de nouveau |

**Terminal `lab`**

```bash
# Affiche le modèle d'exception (justifiée et datée)
cat trivyignore.exemple
```

---

## Exercice 3 : Votre premier pipeline : le scan d'image devient automatique

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un pipeline lance **les mêmes commandes** que vous, mais **tout seul, à chaque push** : personne ne peut oublier le scan.
* Une commande qui rend un code d'erreur rend le pipeline **rouge** : l'image ne va pas plus loin.

</div>

```text
 vous ──git push──► Bitbucket ──► pipeline : docker build ──► trivy (système) ──► trivy (bibliothèques)
                                   (sur les machines de Bitbucket)   un échec = pipeline rouge
```

### Étape 1 : Créer le dépôt et relier `lab` à Bitbucket

**a) Objectif :** créer votre espace de travail et le dépôt Bitbucket, puis activer Pipelines (Bitbucket exige d'abord la validation en deux étapes).

**Créer l'espace de travail et le dépôt**

**Navigateur (Bitbucket)**

1. Un compte neuf n'a encore aucun espace de travail (*workspace*) : Bitbucket affiche **Rejoignez un espace de travail pour collaborer avec vos coéquipiers**. Cliquez sur **Créer un espace de travail**.

    ![Page Rejoignez un espace de travail, avec le lien Créer un espace de travail en bas](images/atelier05-04-espace-creer.png)

2. **Workspace ID** : saisissez un identifiant en minuscules, par exemple `formation-securite-<vos initiales>`. **Notez-le** : c'est lui qui remplacera `<espace>` à l'étape 2. Cliquez sur **Agree and create workspace**, puis patientez quelques secondes pendant la création.

    ![Formulaire Let's name your site : Workspace ID formation-securite-rr, bouton Agree and create workspace](images/atelier05-05-espace-identifiant.png)

3. Sur la page **Bienvenue sur Bitbucket !** de votre espace, cliquez sur **Créer un dépôt**.

    ![Accueil de l'espace formation-securite-rr : bouton Créer un dépôt](images/atelier05-06-espace-accueil.png)

4. Remplissez le formulaire, puis cliquez sur **Create repository** :
    * Project name : `campus` ;
    * Repository name : `campus-backend` ;
    * **Private repository** : laissez coché ;
    * Include a README? : **No** ; Default branch name : `main` ; Include .gitignore? : **No**. Le dépôt doit rester vide : vous y pousserez votre propre code à l'étape 2.

    ![Formulaire Create a new repository : projet campus, dépôt campus-backend privé, sans README ni .gitignore, branche main](images/atelier05-07-depot-formulaire.png)

**Activer Pipelines : d'abord protéger votre compte**

5. Dans le menu de gauche du dépôt, cliquez sur **Pipelines**. Bitbucket refuse : **La validation en deux étapes est requise pour activer les pipelines**.

    ![Page Pipelines du dépôt : bandeau jaune La validation en deux étapes est requise pour activer les pipelines](images/atelier05-08-pipelines-2fa-requise.png)

    Pourquoi ? Ce compte va déclencher des pipelines qui construisent et publient des images : celui qui vole votre mot de passe peut pousser du code qui part en production. Avec la vérification en deux étapes, le mot de passe ne suffit plus : il faut aussi un code de votre téléphone.

6. Avatar → **Personal Bitbucket settings** → **Two-step verification**. Choisissez **Authenticator app**, scannez le QR code avec Google Authenticator, Microsoft Authenticator ou Authy, et saisissez le code à 6 chiffres.

    ![Page Two-step verification methods : les choix Authenticator app et Security key](images/atelier05-01-2fa-choix-methode.png)

7. Bitbucket affiche **Check your email to finish enabling two-step verification**. Ouvrez le courriel reçu et cliquez sur son lien de confirmation : tant que ce lien n'est pas cliqué, la vérification n'est pas active et Pipelines reste bloqué.

    ![Two-step verification : You're almost ready to go! Check your email to finish enabling two-step verification](images/atelier05-09-2fa-confirmer-email.png)

8. Vérifiez que la page **Méthodes de validation en deux étapes** affiche **App d'authentification : Activé**. Conservez la **clé de récupération** donnée à l'activation, hors de la machine `lab` (ne versionnez jamais cette clé).

    ![Méthodes de validation en deux étapes : App d'authentification marquée Activé, clé de récupération disponible](images/atelier05-02-2fa-activee.png)

9. Revenez au dépôt `campus-backend` : **Repository settings** → **Pipelines** → **Settings**. Bitbucket vous demande maintenant le code de votre application : saisissez-le, puis cliquez sur **Verify**.

    ![Page Two-step verification : champ Enter code et bouton Verify](images/atelier05-10-2fa-code.png)

10. Activez **Enable Pipelines** : l'interrupteur passe au vert. Ne cliquez pas sur **Configure bitbucket-pipelines.yml** : vous écrirez ce fichier vous-même à l'étape 2.

    ![Réglages Pipelines du dépôt campus-backend : Enable Pipelines activé, en vert](images/atelier05-11-pipelines-active.png)

**b) Objectif :** créer une clé SSH réservée à Bitbucket (elle resservira dans les ateliers suivants).

**Terminal `lab`**

```bash
# Crée une paire de clés (sans phrase secrète : machine de lab, détruite après la formation) (`-t ed25519` : le type de clé, `-N ""` : sans phrase secrète, `-C` : une étiquette, `-f` : le fichier)
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket

# Indique à SSH d'utiliser cette clé pour ssh.bitbucket.org (l'adresse SSH de Bitbucket)
cat ~/atelier05/ssh-config-bitbucket >> ~/.ssh/config

# Protège le fichier de configuration SSH
chmod 600 ~/.ssh/config

# Affiche la clé publique, à copier
cat ~/.ssh/bitbucket.pub
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`ssh-keygen` crée `~/.ssh/bitbucket` (la clé **privée**, qui ne quitte jamais `lab`) et `~/.ssh/bitbucket.pub` (la clé **publique**, à donner à Bitbucket). Notez le début de l'empreinte (`SHA256:…`) : vous la retrouverez dans Bitbucket. La dernière commande affiche une seule ligne `ssh-ed25519 AAAA… lab-formation` : copiez-la en entier.

</div>

![Terminal lab : ssh-keygen crée la paire de clés, puis cat affiche la ligne ssh-ed25519 … lab-formation](images/atelier05-12-cle-ssh-lab.png)

**c) Objectif :** faire connaître cette clé à Bitbucket.

**Navigateur (Bitbucket)**

1. Roue dentée (en haut à droite) → **Paramètres personnels Bitbucket** (*Personal Bitbucket settings*).

    ![Menu Paramètres de la roue dentée : Paramètres personnels Bitbucket](images/atelier05-13-menu-parametres.png)

2. Menu de gauche : **Security** → **SSH keys**, puis cliquez sur **Ajouter une clé**.
3. Nom : `lab-formation`. Clé publique SSH : collez la ligne `ssh-ed25519 … lab-formation`. Laissez **Aucune expiration**, puis cliquez sur **Ajouter une clé**.

    ![Fenêtre Ajouter une clé SSH : nom lab-formation, clé publique collée, aucune expiration](images/atelier05-03-cle-ssh-ajout.png)

4. Vérifiez : le message **Clé correctement ajoutée** s'affiche, et la clé `lab-formation` apparaît avec la **même empreinte** que celle affichée par `ssh-keygen` en b).

    ![Page SSH keys : la clé lab-formation ajoutée, Expire Never, avec son empreinte](images/atelier05-14-cle-ssh-ajoutee.png)

### Étape 2 : Pousser le backend d'origine : le pipeline est rouge

**d) Objectif :** préparer le dépôt : le code du backend avec son Dockerfile **d'origine**, et le pipeline à compléter. Remplacez `<prenom>`.

Le pipeline reprend votre barrière de l'exercice 2, coupée en deux : d'abord le **système** de l'image, puis les **bibliothèques**. Trois valeurs sont à écrire :

**Terminal `lab`**

```bash
# Crée le dossier du dépôt et s'y place
mkdir ~/campus-backend
cd ~/campus-backend

# Copie le code du backend d'origine (avec son Dockerfile d'origine) et le pipeline
cp -r ~/formation/campus-app/backend .
cp ~/atelier05/bitbucket-pipelines.yml .
```

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro bitbucket-pipelines.yml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `--severity ???` (barrière 1) | les deux niveaux de gravité qui bloquent, comme à l'exercice 2 |
| `--exit-code ???` (barrière 1) | le code qui rend le pipeline **rouge** quand Trivy trouve une faille |
| `--pkg-types ???` (barrière 2) | le type de paquets des bibliothèques, vu à l'Atelier 04, exercice 3 e) |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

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

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Affiche les deux lignes trivy : relisez vos trois valeurs
grep -n "trivy image" bitbucket-pipelines.yml

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' bitbucket-pipelines.yml

# Crée le dépôt Git, avec main comme branche, et indique votre nom pour les commits
git init -b main
git config user.name "<prenom>"
git config user.email "<prenom>@example.com"

# Ajoute tous les fichiers, puis crée le premier commit
git add .
git commit -m "Backend et pipeline : scan de l'image"
```

![Terminal lab : les deux lignes trivy complétées (HIGH,CRITICAL, exit-code 1, library), grep -c '???' affiche 0, puis git init et le premier commit](images/atelier05-21-pipeline-complete.png)


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un pipeline exécute les mêmes commandes que vous à la main : relisez votre barrière de l'exercice 2.
* Le script `compter-failles.sh` de l'Atelier 04, exercice 3 e) compte les failles par type de paquets : relisez-le (`cat ~/formation/ateliers/04-Durcir-Image-Execution-Docker/starter-backend/compter-failles.sh`).
* Le YAML est sensible à l'indentation : ne déplacez pas les tirets `-` de `script:`.

</details>

**e) Objectif :** pousser le dépôt : le pipeline démarre seul. Remplacez `<espace>` par l'identifiant de votre espace de travail, noté en a) (par exemple `formation-securite-rr`).

**Terminal `lab`**

```bash
# Déclare le dépôt Bitbucket comme destination « origin »
git remote add origin git@ssh.bitbucket.org:<espace>/campus-backend.git

# Pousse la branche main (répondez yes à la première connexion)
git push -u origin main
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

À la première connexion, SSH demande s'il peut faire confiance à `ssh.bitbucket.org` : répondez `yes`. Puis `* [new branch]      main -> main` : le code est sur Bitbucket. Si vous lisez `Permission denied (publickey)`, la clé de c) n'est pas la bonne : vérifiez l'empreinte.

</div>

![Terminal lab : commit, git remote add, puis git push -u origin main : new branch main -> main](images/atelier05-15-premier-push.png)

**Avant de regarder**, prédisez : le pipeline **#1** (Dockerfile d'origine) s'arrêtera-t-il à la barrière 1 ou à la barrière 2 ? Pourquoi ?

**Navigateur (Bitbucket, dépôt `campus-backend`)**

1. Menu de gauche : **Pipelines**. Le pipeline **#1** apparaît seul, **In progress**, avec le message de votre commit. Personne ne l'a lancé : c'est le `git push` qui l'a déclenché.

    ![Liste Pipelines : le pipeline #1 Backend et pipeline : scan de l'image, In progress, branche main](images/atelier05-16-pipeline1-en-cours.png)

    Si la page affiche **Exécutez votre premier pipeline**, patientez quelques secondes et rechargez-la. Ne cliquez pas sur **Exécuter** : vous lanceriez un second pipeline.

2. Attendez 1 à 3 minutes : il compile le backend, puis se termine. Cliquez dessus : à droite, chaque commande du pipeline a sa ligne, avec une coche verte ou une croix rouge. Dépliez la ligne rouge et lisez le journal : votre prédiction était-elle juste ?

Le plan gratuit de Bitbucket offre **50 minutes** de pipeline par mois : ne relancez pas un pipeline sans raison (bouton **Réexécuter**).

<details class="success" markdown>
<summary><strong>Résultat attendu : le pipeline #1 est rouge, dès la barrière 1</strong></summary>

* `docker build` et `docker save` passent.
* La barrière 1 affiche des failles graves corrigeables du **système** (`Total: 4 (HIGH: 4, CRITICAL: 0)` le jour du test), puis `exit status 1`.
* La barrière 2 n'est même pas lancée : au premier échec, le pipeline s'arrête.

Les nombres changent avec la base de Trivy.

![Pipeline #1 en rouge : docker save en vert, trivy --pkg-types os en rouge, image.tar (ubuntu) 4 failles, Total: 4 (HIGH: 4, CRITICAL: 0)](images/atelier05-17-pipeline1-rouge-barriere1.png)

![Page d'un pipeline, sept repères numérotés : en-tête du pipeline, step, commandes réussies, commande en échec, rapport de Trivy, téléchargement du journal, bouton Réexécuter](images/atelier05-22-lire-un-pipeline.png)

Comment lire cette page, la première fois :

* **1** : le pipeline : son numéro, son état (rouge = *Failed*), le commit et la branche qui l'ont déclenché, sa durée.
* **2** : le step : un bloc de commandes qui tourne sur une même machine. Ici, il n'y en a qu'un.
* **3** : chaque commande du `script:` a sa ligne, dans l'ordre du fichier : une coche verte = code retour `0`.
* **4** : la première commande en échec (croix rouge) : son code retour n'est pas `0`, le pipeline s'arrête là. Cliquez sur la ligne pour la déplier.
* **5** : son journal : le même rapport que Trivy affiche sur `lab`.
* **6** : télécharge le journal complet, pour le lire à tête reposée ou le joindre à un ticket.
* **7** : relance le même pipeline, sans nouveau commit (il consomme des minutes).

</details>

### Étape 3 : Pousser le Dockerfile durci : la barrière 1 passe

**f) Objectif :** remplacer le Dockerfile par le Dockerfile durci (celui de l'étape 0), pousser, et voir jusqu'où va le pipeline **#2**.

**Terminal `lab`**

```bash
# Remplace le Dockerfile et le .dockerignore par les versions durcies
cp ~/atelier05/Dockerfile.durci backend/Dockerfile
cp ~/atelier05/dockerignore.durci backend/.dockerignore

# Affiche ce qui va être enregistré (`--short` : une ligne par fichier (`M` modifié, `??` nouveau))
git status --short

# Enregistre la correction et la pousse : le pipeline #2 démarre
git add backend/
git commit -m "fix: Dockerfile durci (non-root, JRE Alpine)"
git push
```

![Terminal lab : git status montre backend/Dockerfile modifié et backend/.dockerignore ajouté, puis git push](images/atelier05-18-push-durci.png)

**Navigateur (Bitbucket, Pipelines)** : le pipeline **#2** démarre seul. Attendez qu'il se termine, puis cliquez dessus.

<details class="success" markdown>
<summary><strong>Résultat attendu : le pipeline #2 passe la barrière 1, puis s'arrête à la barrière 2</strong></summary>

* La barrière 1 n'affiche aucune faille du système : le Dockerfile durci a fait son travail.
* La barrière 2 affiche les failles des **bibliothèques** Java (`Total: 45 (HIGH: 35, CRITICAL: 10)` le jour du test), puis `exit status 1`. Le pipeline reste **rouge**.

![Liste Pipelines : #2 fix: Dockerfile durci et #1, tous deux Failed](images/atelier05-19-pipelines-liste.png)

![Pipeline #2 : docker build, docker save et trivy --pkg-types os en vert ; trivy --pkg-types library en rouge, app/app.jar 45 failles](images/atelier05-20-pipeline2-rouge-barriere2.png)

C'est le même refus qu'à l'exercice 2, mais il est maintenant **automatique** : aucune image vulnérable ne peut passer sans que quelqu'un le voie.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qu'est-ce qui a rendu le pipeline rouge : le rapport de Trivy, ou son code de retour ?
2. Le pipeline #2 est encore rouge. Baisser le seuil à `CRITICAL` le rendrait vert : pourquoi est-ce une mauvaise idée ? Que faut-il faire à la place ?
3. Pourquoi deux barrières séparées plutôt qu'une seule : qu'est-ce que cela dit à l'équipe qui lit le journal ?

</div>

<details class="tip" markdown>
<summary><strong>Indice pour répondre</strong></summary>

* Question 1 : relisez l'exercice 2 b) : sans `--exit-code`, que renvoie Trivy, même avec des failles ? (cours, « Barrière de sécurité CI/CD »).
* Question 2 : relisez la partie « Exceptions » de votre politique (`trivyignore.exemple`) : comment accepte-t-on une faille sans baisser le seuil ? Et qui corrige les bibliothèques (question de l'Atelier 04, exercice 3 e) ?
* Question 3 : regardez le journal du pipeline #1, puis du #2 : la barrière qui échoue n'est pas la même. Qui doit agir dans chaque cas ?

</details>

---

## Exercice 4 : Rédiger la politique d'analyse d'images

**Objectif :** écrire la politique d'analyse d'images de votre équipe, à partir de ce que vous venez de faire dans les exercices 1 à 3.

**À faire :** complétez le livrable pour **votre** équipe. Ouvrez-le avec la commande ci-dessous. Appuyez-vous sur ce que vous venez de faire.

**Terminal `lab`**

```bash
# Ouvre le livrable dans l'éditeur micro (Ctrl+S enregistre, Ctrl+Q quitte)
micro ~/livrables/POLITIQUE-ANALYSE-IMAGES.md
```

| Partie | Ce que vous avez sous les yeux |
| :--- | :--- |
| 1. Images de base | `eclipse-temurin:21-jre-alpine`, `nginx-unprivileged`, `postgres:16-alpine` |
| 2. Dockerfile | les règles de l'Atelier 04, `hadolint` |
| 3. Quand analyser | `hadolint` avant, `trivy image --exit-code 1` dans le pipeline à chaque push (exercice 3), un scan chaque nuit |
| 4. Seuils | `--severity HIGH,CRITICAL --ignore-unfixed` |
| 5. Exceptions | le modèle `trivyignore.exemple` |
| 6. Registre | compte `campus-ci`, port sur la boucle locale |
| 7. Traçabilité | le SBOM CycloneDX |

---

## À retenir

* L'ordre : Dockerfile durci (Atelier 04) ──► build ──► image **validée** (barrière, inventaire) ──► registre ──► déploiement.
* Un registre doit **demander un mot de passe** à qui pousse et à qui tire ; k3s le connaît par `registries.yaml`.
* Une barrière renvoie un **code d'erreur** ; une exception a une **date de fin** ; un SBOM répond à « sommes-nous touchés ? ».
* Dans un **pipeline**, la barrière tourne seule à chaque push : rouge, l'image ne va pas plus loin.

---

## Critères de Validation (Checklist)

- [ ] `campus/backend:1.1.0` tourne en `uid=10001`, avec 0 faille système grave corrigeable.
- [ ] Le registre répond `401` sans mot de passe, et le backend du Campus vient de `127.0.0.1:5000`.
- [ ] La barrière Trivy renvoie `1` sur l'image, et vous savez expliquer pourquoi.
- [ ] `~/livrables/sbom-backend-1.1.0.cdx.json` existe.
- [ ] Dans Bitbucket, le pipeline **#1** de `campus-backend` s'arrête à la barrière 1, le **#2** à la barrière 2.
- [ ] **Livrable :** `~/livrables/POLITIQUE-ANALYSE-IMAGES.md` n'a plus de `???`.

---

## Nettoyage

**Objectif :** remettre la machine propre (registre, déclaration à k3s, images, Campus, dossiers), en gardant `~/livrables` et la clé SSH `~/.ssh/bitbucket` (elle resservira).

**Terminal `lab`**

```bash
# Remet la machine dans l'état d'avant l'atelier
bash ~/formation/ateliers/05bis-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh

# Supprime le volume du registre
docker volume rm registre-data

# Supprime la copie locale du dépôt (il reste dans Bitbucket) (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
rm -rf ~/campus-backend
```

# Énoncé corrigé — Atelier 05bis : Durcir le Dockerfile du backend et définir une politique d'analyse d'images (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Durcir** le Dockerfile du vrai backend du Campus et **mesurer** le gain.
* **Montrer** pourquoi un registre sans mot de passe est dangereux, puis **monter** un registre privé, déclaré à k3s.
* **Poser** une barrière d'analyse qui bloque une image vulnérable, et **produire** son inventaire (SBOM).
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
* **À créer avant l'atelier, pour l'exercice 4 :** un compte **Bitbucket Cloud** gratuit, avec un espace de travail (*workspace*) personnel. Le même compte servira jusqu'à la fin de la formation.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/05bis-Registre-Prive-Politique-Analyse/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Le backend Spring Boot du Campus est construit par un Dockerfile minimal : JRE complet, root, aucun contrôle. Un collègue propose « un petit registre interne, sans mot de passe, c'est plus simple ». La direction demande une règle écrite : **quelle image a le droit d'aller en production ?**

```text
 Dockerfile ──► hadolint ──► build ──► trivy (barrière) ──► registre privé ──► k3s
                                         │ refus si HIGH/CRITICAL            (mot de passe)
                                         └──► SBOM (inventaire)

 puis la même barrière, automatique :   git push ──► Bitbucket Pipelines ──► build ──► trivy
```

---

## Étape 0 : Préparer le dossier

**a) Objectif :** remettre le Campus dans son état de départ et créer vos dossiers de travail.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Crée le dossier de l'atelier et le dossier des livrables
mkdir -p ~/atelier05 ~/livrables
```

**b) Objectif :** récupérer le code du backend, les fichiers de l'atelier et le modèle du livrable (sans écraser une version déjà commencée).

**Terminal `lab`**

```bash
# Copie le code du backend
cp -r ~/formation/campus-app/backend ~/atelier05/

# Copie les fichiers de l'atelier (Dockerfile durci, scripts, modèles)
cp ~/formation/ateliers/05bis-Registre-Prive-Politique-Analyse/starter/* ~/atelier05/

# Copie le modèle du livrable, sauf s'il existe déjà
cp --update=none ~/atelier05/POLITIQUE-ANALYSE-IMAGES.md ~/livrables/

# Se place dans le dossier de l'atelier
cd ~/atelier05

# Affiche le Dockerfile actuel du backend
cat backend/Dockerfile
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

un Dockerfile court. Repérez ce qui manque : `USER`, image d'exécution minimale.

</div>

---

## Exercice 1 : Durcir le Dockerfile du backend

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le durcissement corrige les failles du **système** de l'image ; celles des **bibliothèques** demandent une mise à jour du code.

</div>

**Mission :** durcir le Dockerfile du vrai backend. La nouvelle image `campus/backend:1.1.0` est **acceptée** quand elle passe les tests de l'étape d).

**a) Compléter le Dockerfile durci, l'installer, puis lancer la construction (3 à 5 minutes).**

Dans la seconde étape du Dockerfile durci, trois `???` répondent chacun à une **exigence de sécurité** :

| Ligne avec `???` | Exigence de sécurité |
| :--- | :--- |
| `FROM ???` (étape 2) | une image d'**exécution** Java **minimale** : un JRE, pas un JDK, en variante alpine |
| `COPY --from=???` | ne reprendre de l'étape de construction **que le JAR** |
| `USER ???` | ne **plus tourner en root** : l'utilisateur et le groupe créés juste au-dessus |

**Terminal `lab`**

```bash
# Ouvre le Dockerfile durci : remplacez les trois ???, puis Ctrl+S et Ctrl+Q
micro Dockerfile.durci

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' Dockerfile.durci

# Renomme l'ancien Dockerfile, pour comparer
mv backend/Dockerfile backend/Dockerfile.avant

# Installe le Dockerfile durci et le .dockerignore
cp Dockerfile.durci backend/Dockerfile
cp dockerignore.durci backend/.dockerignore

# À compléter : construit l'image durcie, sous le nom campus/backend:1.1.0, à partir du dossier backend
docker build -t campus/backend:1.1.0 backend
```

<details class="tip" markdown>
<summary><strong>Indice : le squelette de la seconde étape</strong></summary>

```dockerfile
# --- Étape 2 : exécution (un JRE minimal, le JAR, rien d'autre) ---
FROM eclipse-temurin:21-jre-alpine
RUN apk upgrade --no-cache \
 && addgroup -S -g 10001 campus && adduser -S -D -H -u 10001 -G campus campus
WORKDIR /app
COPY --from=build /workspace/target/campus-backend-0.0.1-SNAPSHOT.jar /app/app.jar
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/app.jar"]
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : les valeurs</strong></summary>

* L'image d'exécution : celle de la première étape s'appelle `maven:3.9.11-eclipse-temurin-21` ; son équivalent minimal pour exécuter est `eclipse-temurin:21-jre-alpine` (`apk`, plus bas, est l'outil d'Alpine).
* Le nom de l'étape de construction est écrit après `AS`, en tête du fichier.
* `USER` attend `UID:GID` : lisez les options `-u` et `-g` de `addgroup` et `adduser`.
* `docker build` : l'option qui donne un nom à l'image (cours, « Pas 4 · Construire : build, cache, history »).

</details>

**b) Prédire, puis vérifier :** pendant la construction, dans le **second** terminal. **Avant** de comparer les deux Dockerfiles, notez trois différences que vous vous attendez à voir. Puis vérifiez.

**Terminal `lab`** (second terminal)

```bash
# Se place dans le dossier de l'atelier
cd ~/atelier05

# Affiche les différences entre l'ancien et le nouveau Dockerfile
diff backend/Dockerfile.avant backend/Dockerfile

# Relit l'ancien Dockerfile (aucune sortie = aucune remarque)
hadolint backend/Dockerfile.avant

# Relit le nouveau
hadolint backend/Dockerfile
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

le `diff` montre l'image d'exécution alpine, `apk upgrade`, l'utilisateur `10001` et `HEALTHCHECK`. Puis hadolint n'affiche **rien**, ni pour l'ancien ni pour le nouveau : l'ancien Dockerfile est **bien écrit**, mais pas sûr. hadolint relit l'**écriture** (versions, cache, forme des commandes) ; il ne signale ni l'absence de `USER`, ni une image d'exécution trop complète. Pour la sécurité, il faut aussi lire le Dockerfile, et scanner l'image.

</div>

**c) Objectif :** connaître le point de départ : l'utilisateur et la taille de l'image publiée aujourd'hui.

**Terminal `lab`** (second terminal)

```bash
# Affiche l'utilisateur de l'image actuelle
docker run --rm --entrypoint id regaieg/campus:backend-1.0.0

# Affiche sa taille
docker images regaieg/campus:backend-1.0.0
```

Notez l'utilisateur et la taille : vous les comparerez à la nouvelle image.

**d) Passer les tests d'acceptation.** Ces commandes sont données : ce sont les critères. Un test échoue ? Corrigez le Dockerfile, reconstruisez, relancez.

| N° | Exigence | Ce qui est attendu |
| :---: | :--- | :--- |
| 1 | Dockerfile sans mauvaise pratique | `hadolint` n'affiche **rien** |
| 2 | Pas de root | `uid=10001(campus)` |
| 3 | Le JAR ne peut pas être modifié | `Permission denied` |
| 4 | Plus de faille grave dans le **système** de l'image | `os : 0` pour la nouvelle image |

**Terminal `lab`**

```bash
# Test 1 : relit le Dockerfile durci
hadolint backend/Dockerfile

# Test 2 : l'utilisateur de la nouvelle image
docker run --rm --entrypoint id campus/backend:1.1.0

# Test 3 : essaie de modifier le JAR
docker run --rm --entrypoint touch campus/backend:1.1.0 /app/app.jar

# Test 4 : compte les failles graves, système (os) et bibliothèques (library), avant puis après
cat compter-failles.sh
bash compter-failles.sh regaieg/campus:backend-1.0.0
bash compter-failles.sh campus/backend:1.1.0
```

<details class="success" markdown>
<summary><strong>Résultat attendu : quatre tests réussis</strong></summary>

```text
                                                       ← test 1 : hadolint n'affiche rien
uid=10001(campus) gid=10001(campus) groups=10001(campus)    ← test 2
touch: /app/app.jar: Permission denied                 ← test 3
regaieg/campus:backend-1.0.0 os : 9
regaieg/campus:backend-1.0.0 library : 49
campus/backend:1.1.0 os : 0                            ← test 4
campus/backend:1.1.0 library : 45
```

Les nombres changent avec la base de Trivy. Le système est propre ; les bibliothèques ne bougent presque pas.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi le durcissement du Dockerfile ne change-t-il presque rien aux failles des bibliothèques ? Qui doit les corriger ?

</div>

---

## Exercice 2 : Un registre privé, avec mot de passe

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un registre sans mot de passe laisse **n'importe qui remplacer** vos images.
* k3s connaît le registre et son mot de passe par le fichier `registries.yaml`.

</div>

**a) Objectif :** reproduire la proposition du collègue : un registre **sans mot de passe**, où l'équipe pousse son backend.

**Terminal `lab`**

```bash
# VOLONTAIREMENT NON SÉCURISÉ — démonstration : un registre sans mot de passe
docker run -d --name registre-ouvert -p 127.0.0.1:5000:5000 registry:2.8.3

# Donne au backend son nom dans ce registre
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0

# Pousse le backend dans le registre
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

**b) Attaque :** vous êtes un attaquant qui a accès au registre ouvert. **Remplacez le backend de l'équipe** par l'image `alpine:3.20`, sous **le même nom et le même tag**. Personne ne vous demandera qui vous êtes.

**Avant d'attaquer**, prédisez : quand l'équipe retéléchargera « son » backend, que recevra-t-elle ?

**Terminal `lab`** : à vous de trouver les deux commandes (vous venez de les utiliser pour le vrai backend, à l'étape a).

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Une première commande donne à `alpine:3.20` le **nom complet** du backend dans le registre (`127.0.0.1:5000/campus/backend:1.1.0`).
* Une seconde l'envoie dans le registre.
* Ce sont les deux dernières commandes de l'étape a), avec une autre image de départ.

</details>

**c) Vérifier l'attaque, du côté de l'équipe**, puis arrêter la démonstration.

**Terminal `lab`**

```bash
# Supprime la copie locale du backend
docker rmi 127.0.0.1:5000/campus/backend:1.1.0

# Retélécharge le backend depuis le registre
docker pull -q 127.0.0.1:5000/campus/backend:1.1.0

# Affiche le système de l'image obtenue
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


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `mirrors` dit à k3s **où** tirer les images de ce registre : une adresse de la forme `http://adresse:port`, celle que vous utilisez depuis le début de l'exercice.
* `configs` dit **avec quel compte** : le nom qui suit `-u` dans votre `docker login`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`node/lab condition met`.

</div>

**g) Mission :** faire tourner le backend du Campus avec **votre** image, tirée du registre privé. C'est réussi quand la mise à jour se termine et que le pod tourne en `uid=10001`.

**Terminal `lab`**

```bash
# À compléter : change l'image du conteneur « backend » du Deployment campus-backend
kubectl -n campus set image deployment/campus-backend backend=127.0.0.1:5000/campus/backend:1.1.0

# Attend la fin de la mise à jour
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

## Exercice 3 : Une barrière d'analyse et un inventaire

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une barrière n'arrête rien si elle ne renvoie pas un **code d'erreur** (`--exit-code 1`).
* Une exception est **écrite, justifiée et datée** ; on ne baisse jamais le seuil.

</div>

**a) Prédire, puis vérifier :** votre image durcie va passer la barrière : toute faille grave corrigeable doit la refuser, par un code retour. **Avant** de lancer, prédisez : sera-t-elle **acceptée** ou **refusée** ? Pourquoi ? (Regardez les nombres du test 4 de l'exercice 1.)

**Terminal `lab`**

```bash
# À compléter : la barrière ; seules les failles graves (deux niveaux) bloquent, et un refus doit rendre un code d'erreur
trivy image -q --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 campus/backend:1.1.0 > rapport-trivy.txt

# Affiche le code retour de la commande précédente (0 = accepté, 1 = refusé)
echo $?

# Affiche les totaux du rapport
grep "^Total" rapport-trivy.txt
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les niveaux CVSS qui **bloquent**, d'après le cours : les deux plus graves, en majuscules, séparés par une virgule sans espace.
* Sans `--exit-code`, Trivy rend toujours 0 : ce n'est qu'un rapport. Quel code doit-il rendre pour arrêter un pipeline ?

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`1`, puis des totaux non nuls. **L'image est refusée, et c'est voulu** : ses bibliothèques datent de Spring Boot 3.2.4. La correction (montée de version) se fait à l'Atelier 13.

</div>

**b) Enquête :** la direction demande : « **Utilisons-nous le pilote PostgreSQL, et en quelle version ?** ». Répondez avec l'inventaire de l'image (SBOM).

**Terminal `lab`**

```bash
# Affiche le modèle d'exception (justifiée et datée)
cat trivyignore.exemple

# À compléter : produit l'inventaire de l'image (SBOM), au format CycloneDX
trivy image -q --format cyclonedx --output ~/livrables/sbom-backend-1.1.0.cdx.json campus/backend:1.1.0
```

Puis trouvez vous-même, dans le fichier `~/livrables/sbom-backend-1.1.0.cdx.json`, la ligne qui répond à la direction.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le format : `cyclonedx` (cours, « Registre privé, barrière et exceptions datées »).
* Dans la SBOM, chaque bibliothèque Java a un identifiant de la forme `pkg:maven/groupe/nom@version`. Cherchez-y `postgresql` avec `grep`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `pkg:maven/org.postgresql/postgresql@…` : la version du pilote est après le `@`.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Une CVE critique est publiée demain sur `postgresql`. Comment l'inventaire vous dit-il quelles images sont touchées ?

</div>

---

## Exercice 4 : Votre premier pipeline : le scan d'image devient automatique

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

**Avant le dépôt : protéger votre compte Bitbucket.** Ce compte va bientôt déclencher des pipelines qui construisent et publient des images : celui qui vole son mot de passe peut pousser du code qui part en production. Bitbucket l'exige d'ailleurs : sans **vérification en deux étapes**, il refuse d'activer Pipelines.

**Navigateur (Bitbucket)**

1. Avatar → **Personal Bitbucket settings** → **Two-step verification**. Choisissez **Authenticator app**, scannez le QR code avec Google Authenticator, Microsoft Authenticator ou Authy, et saisissez le code à 6 chiffres.

    ![Page Two-step verification methods : les choix Authenticator app et Security key](images/atelier05-01-2fa-choix-methode.png)

2. Vérifiez que la page **Méthodes de validation en deux étapes** affiche **App d'authentification : Activé**. Conservez la **clé de récupération** donnée à l'activation, hors de la machine `lab` (ne versionnez jamais cette clé).

    ![Méthodes de validation en deux étapes : App d'authentification marquée Activé, clé de récupération disponible](images/atelier05-02-2fa-activee.png)

**a) Objectif :** préparer un dépôt Bitbucket avec Pipelines activé.

**Navigateur (Bitbucket)**

1. **Create** → **Repository**. Project : créez `campus` si on vous en demande un.
2. Repository name : `campus-backend`. Laissez **Private repository** coché.
3. Include a README : **No** ; Include .gitignore : **No** ; Default branch name : `main`. Validez.
4. **Repository settings** → **Pipelines** → **Settings** : activez **Enable Pipelines**.

**b) Objectif :** créer une clé SSH réservée à Bitbucket (elle resservira dans les ateliers suivants).

**Terminal `lab`**

```bash
# Crée une paire de clés (sans phrase secrète : machine de lab, détruite après la formation)
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket

# Indique à SSH d'utiliser cette clé pour ssh.bitbucket.org (l'adresse SSH de Bitbucket)
cat ~/atelier05/ssh-config-bitbucket >> ~/.ssh/config

# Protège le fichier de configuration SSH
chmod 600 ~/.ssh/config

# Affiche la clé publique, à copier
cat ~/.ssh/bitbucket.pub
```

**c) Objectif :** faire connaître cette clé à Bitbucket.

**Navigateur (Bitbucket)**

1. Roue dentée → **Personal Bitbucket settings** → **SSH keys** → **Add key** (*Ajouter une clé*).
2. Name : `lab-formation`. Collez la clé (la ligne `ssh-ed25519 …`), laissez **Aucune expiration**, puis validez.

    ![Fenêtre Ajouter une clé SSH : nom lab-formation, clé publique collée, aucune expiration](images/atelier05-03-cle-ssh-ajout.png)

### Étape 2 : Pousser le backend d'origine : le pipeline est rouge

**d) Objectif :** préparer le dépôt : le code du backend avec son Dockerfile **d'origine**, et le pipeline à compléter. Remplacez `<prenom>`.

Le pipeline reprend votre barrière de l'exercice 3, coupée en deux : d'abord le **système** de l'image, puis les **bibliothèques**. Trois valeurs sont à écrire :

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
| `--severity ???` (barrière 1) | les deux niveaux de gravité qui bloquent, comme à l'exercice 3 |
| `--exit-code ???` (barrière 1) | le code qui rend le pipeline **rouge** quand Trivy trouve une faille |
| `--pkg-types ???` (barrière 2) | le type de paquets des bibliothèques, vu à l'exercice 1 e) |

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


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un pipeline exécute les mêmes commandes que vous à la main : relisez votre barrière de l'exercice 3.
* Le script `compter-failles.sh` de l'exercice 1 e) compte les failles par type de paquets : relisez-le.
* Le YAML est sensible à l'indentation : ne déplacez pas les tirets `-` de `script:`.

</details>

**e) Objectif :** pousser le dépôt : le pipeline démarre seul. Remplacez `<espace>` par le nom de votre workspace.

**Terminal `lab`**

```bash
# Déclare le dépôt Bitbucket comme destination « origin »
git remote add origin git@ssh.bitbucket.org:<espace>/campus-backend.git

# Pousse la branche main (répondez yes à la première connexion)
git push -u origin main
```

**Avant de regarder**, prédisez : le pipeline **#1** (Dockerfile d'origine) s'arrêtera-t-il à la barrière 1 ou à la barrière 2 ? Pourquoi ?

**Navigateur (Bitbucket, dépôt `campus-backend`)** : ouvrez **Pipelines**. Le pipeline **#1** démarre seul (3 à 5 minutes : il compile le backend). Cliquez dessus et lisez le journal : votre prédiction était-elle juste ?

<details class="success" markdown>
<summary><strong>Résultat attendu : le pipeline #1 est rouge, dès la barrière 1</strong></summary>

* `docker build` et `docker save` passent.
* La barrière 1 affiche des failles graves corrigeables du **système** (`Total: 4 (HIGH: 4, CRITICAL: 0)` le jour du test), puis `exit status 1`.
* La barrière 2 n'est même pas lancée : au premier échec, le pipeline s'arrête.

Les nombres changent avec la base de Trivy.

</details>

### Étape 3 : Pousser le Dockerfile durci : la barrière 1 passe

**f) Objectif :** remplacer le Dockerfile par votre version durcie de l'exercice 1, pousser, et voir jusqu'où va le pipeline **#2**.

**Terminal `lab`**

```bash
# Remplace le Dockerfile et le .dockerignore par vos versions durcies
cp ~/atelier05/backend/Dockerfile backend/Dockerfile
cp ~/atelier05/backend/.dockerignore backend/.dockerignore

# Affiche ce qui va être enregistré
git status --short

# Enregistre la correction et la pousse : le pipeline #2 démarre
git add backend/
git commit -m "fix: Dockerfile durci (non-root, JRE Alpine)"
git push
```

<details class="success" markdown>
<summary><strong>Résultat attendu : le pipeline #2 passe la barrière 1, puis s'arrête à la barrière 2</strong></summary>

* La barrière 1 n'affiche aucune faille du système : le Dockerfile durci a fait son travail.
* La barrière 2 affiche les failles des **bibliothèques** Java (`Total: 45 (HIGH: 35, CRITICAL: 10)` le jour du test), puis `exit status 1`. Le pipeline reste **rouge**.

C'est le même refus qu'à l'exercice 3, mais il est maintenant **automatique** : aucune image vulnérable ne peut passer sans que quelqu'un le voie.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qu'est-ce qui a rendu le pipeline rouge : le rapport de Trivy, ou son code de retour ?
2. Le pipeline #2 est encore rouge. Baisser le seuil à `CRITICAL` le rendrait vert : pourquoi est-ce une mauvaise idée ? Que faut-il faire à la place ?
3. Pourquoi deux barrières séparées plutôt qu'une seule : qu'est-ce que cela dit à l'équipe qui lit le journal ?

</div>

<details class="tip" markdown>
<summary><strong>Indice pour répondre</strong></summary>

* Question 1 : relisez l'exercice 3 a) : sans `--exit-code`, que renvoie Trivy, même avec des failles ? (cours, « Barrière de sécurité CI/CD »).
* Question 2 : relisez la partie « Exceptions » de votre politique (`trivyignore.exemple`) : comment accepte-t-on une faille sans baisser le seuil ? Et qui corrige les bibliothèques (question de l'exercice 1 e) ?
* Question 3 : regardez le journal du pipeline #1, puis du #2 : la barrière qui échoue n'est pas la même. Qui doit agir dans chaque cas ?

</details>

---

## Exercice 5 : Rédiger la politique d'analyse d'images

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
| 3. Quand analyser | `hadolint` avant, `trivy image --exit-code 1` dans le pipeline à chaque push (exercice 4), un scan chaque nuit |
| 4. Seuils | `--severity HIGH,CRITICAL --ignore-unfixed` |
| 5. Exceptions | le modèle `trivyignore.exemple` |
| 6. Registre | compte `campus-ci`, port sur la boucle locale |
| 7. Traçabilité | le SBOM CycloneDX |

---

## À retenir

* Un Dockerfile durci règle les failles du **système** ; les **bibliothèques** se corrigent en montant les versions de l'application.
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

# Supprime la copie locale du dépôt (il reste dans Bitbucket)
rm -rf ~/campus-backend
```

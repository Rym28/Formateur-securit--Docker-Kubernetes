# Énoncé corrigé — Atelier 05 : Durcir le Dockerfile du backend et définir une politique d'analyse d'images

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Durcir** le Dockerfile du vrai backend du Campus et **mesurer** le gain.
* **Montrer** pourquoi un registre sans mot de passe est dangereux, puis **monter** un registre privé, déclaré à k3s.
* **Poser** une barrière d'analyse qui bloque une image vulnérable, et **produire** son inventaire (SBOM).
* **Rédiger** la politique d'analyse d'images de votre équipe.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez **deux terminaux** sur votre machine : `ssh lab` (Atelier 00). La construction du backend dure quelques minutes.
* Les commandes sont données, **sauf quelques trous `___`** à compléter. Le commentaire `#` au-dessus de la commande dit ce qu'elle doit faire.
* Dans le Dockerfile et le fichier YAML, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Le **Résultat attendu** vous dit si votre commande est juste. Bloqué ? Ouvrez l'indice, relisez le cours, puis demandez au formateur.
* Le livrable `~/livrables/POLITIQUE-ANALYSE-IMAGES.md` est rédigé par vous.
* Le registre écoute sur `127.0.0.1` seulement, sans TLS : acceptable pour un lab. **En production, TLS est obligatoire.**

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/05-Registre-Prive-Politique-Analyse/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Le backend Spring Boot du Campus est construit par un Dockerfile minimal : JRE complet, root, aucun contrôle. Un collègue propose « un petit registre interne, sans mot de passe, c'est plus simple ». La direction demande une règle écrite : **quelle image a le droit d'aller en production ?**

```text
 Dockerfile ──► hadolint ──► build ──► trivy (barrière) ──► registre privé ──► k3s
                                         │ refus si HIGH/CRITICAL            (mot de passe)
                                         └──► SBOM (inventaire)
```

---

## Étape 0 : Préparer le dossier

**a) Objectif :** remettre le Campus dans son état de départ et créer vos dossiers de travail.

**Terminal `lab`**

```bash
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
cp ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/starter/* ~/atelier05/

# Copie le modèle du livrable, sauf s'il existe déjà
cp --update=none ~/atelier05/POLITIQUE-ANALYSE-IMAGES.md ~/livrables/

# Se place dans le dossier de l'atelier
cd ~/atelier05

# Affiche le Dockerfile actuel du backend
cat backend/Dockerfile
```

Résultat attendu : un Dockerfile court. Repérez ce qui manque : `USER`, image d'exécution minimale.

---

## Exercice 1 : Durcir le Dockerfile du backend

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le durcissement corrige les failles du **système** de l'image ; celles des **bibliothèques** demandent une mise à jour du code.

</div>

**a) Objectif :** compléter le Dockerfile durci du backend, l'installer à la place de l'ancien, puis lancer la construction (3 à 5 minutes).

Le Dockerfile durci est presque complet. Dans sa seconde étape, deux valeurs sont à écrire :

| Ligne avec `???` | Ce qu'il faut écrire |
| :--- | :--- |
| `COPY --from=???` | le nom donné à l'étape de **construction** avec `AS`, en tête du fichier |
| `USER ???` | l'utilisateur et le groupe créés par `addgroup` et `adduser` juste au-dessus (numéros `UID:GID`) |

**À faire :** ouvrez `Dockerfile.durci` dans `micro`. Sa seconde étape ressemble à ce squelette : remplacez chaque `???`.

```dockerfile
# --- Étape 2 : exécution (un JRE minimal, le JAR, rien d'autre) ---
FROM eclipse-temurin:21-jre-alpine
# Correctifs publiés depuis la sortie de l'image de base, puis un utilisateur dédié
RUN apk upgrade --no-cache \
 && addgroup -S -g 10001 campus && adduser -S -D -H -u 10001 -G campus campus
WORKDIR /app
# Le JAR appartient à root : l'application peut le lire, pas le modifier
COPY --from=build /workspace/target/campus-backend-0.0.1-SNAPSHOT.jar /app/app.jar
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=60s --retries=3 \
  CMD wget -q -O- http://127.0.0.1:8080/actuator/health/liveness || exit 1
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/app.jar"]
```

**Terminal `lab`**

```bash
# Ouvre le Dockerfile durci : remplacez les deux ???, puis Ctrl+S et Ctrl+Q
micro Dockerfile.durci

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' Dockerfile.durci

# Renomme l'ancien Dockerfile, pour comparer
mv backend/Dockerfile backend/Dockerfile.avant

# Installe le Dockerfile durci
cp Dockerfile.durci backend/Dockerfile

# Installe le .dockerignore (ce qui n'entre pas dans l'image)
cp dockerignore.durci backend/.dockerignore

# Construit l'image durcie
docker build -t campus/backend:1.1.0 backend
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Multi-étapes : la première étape porte un nom (`FROM … AS nom`) ; la seconde y reprend le JAR avec `COPY --from=nom`.
* `USER` attend `UID:GID` : lisez les options `-u` et `-g` de `addgroup` et `adduser`. Vous avez fait la même chose à l'Atelier 04.

</details>

**b) Objectif :** pendant la construction, dans le **second** terminal, mesurer ce qui a changé entre les deux Dockerfiles, et ce qu'en pense `hadolint`.

**Terminal `lab`** (second terminal)

```bash
# Se place dans le dossier de l'atelier
cd ~/atelier05

# Affiche les différences entre l'ancien et le nouveau Dockerfile
diff backend/Dockerfile.avant backend/Dockerfile

# Relit l'ancien Dockerfile : des remarques
hadolint backend/Dockerfile.avant

# Relit le nouveau : aucune sortie = aucune remarque
hadolint backend/Dockerfile
```

**c) Objectif :** connaître le point de départ : l'utilisateur et la taille de l'image publiée aujourd'hui.

**Terminal `lab`** (second terminal)

```bash
# Affiche l'utilisateur de l'image actuelle
docker run --rm --entrypoint id regaieg/campus:backend-1.0.0

# Affiche sa taille
docker images regaieg/campus:backend-1.0.0
```

Notez l'utilisateur et la taille : vous les comparerez à la nouvelle image.

**d) Objectif :** vérifier la nouvelle image : utilisateur non root, et JAR non modifiable.

**Terminal `lab`**

```bash
# Affiche l'utilisateur de la nouvelle image
docker run --rm --entrypoint id campus/backend:1.1.0

# Essaie de modifier le JAR de l'application
docker run --rm --entrypoint touch campus/backend:1.1.0 /app/app.jar
```

Résultat attendu : `uid=10001(campus) gid=10001(campus) groups=10001(campus)`, puis `touch: /app/app.jar: Permission denied`.

**e) Objectif :** mesurer le gain en failles graves corrigeables, dans le **système** (`os`) puis dans les **bibliothèques** (`library`), avant puis après.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat compter-failles.sh

# Compte les failles de l'image actuelle
bash compter-failles.sh regaieg/campus:backend-1.0.0

# Compte les failles de la nouvelle image
bash compter-failles.sh campus/backend:1.1.0
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
regaieg/campus:backend-1.0.0 os : 9
regaieg/campus:backend-1.0.0 library : 49
campus/backend:1.1.0 os : 0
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

**b) Objectif :** jouer l'attaquant : pousser **sa** propre image sous le même nom et le même tag, sans que personne ne lui demande qui il est.

**Terminal `lab`**

```bash
# L'attaquant donne à Alpine le nom du backend
docker tag alpine:3.20 127.0.0.1:5000/campus/backend:1.1.0

# Il la pousse : elle remplace le backend
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

**c) Objectif :** constater ce que l'équipe obtient en retéléchargeant « son » backend, puis arrêter la démonstration.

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

Résultat attendu : `NAME="Alpine Linux"`. Le registre n'a demandé l'identité de personne.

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

Résultat attendu : `HTTP/1.1 401 Unauthorized` : le registre refuse.

**e) Objectif :** se connecter au registre sans exposer le mot de passe, puis y pousser le backend.

**Terminal `lab`**

```bash
# À compléter : se connecte ; le mot de passe est lu sur l'entrée standard (le fichier), jamais tapé en argument
docker login 127.0.0.1:5000 -u campus-ci --password-stdin < ~/registre/mdp-campus-ci.txt

# Donne au backend son nom dans le registre privé
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0

# Pousse le backend
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un mot de passe passé en argument reste dans l'historique et dans la liste des processus. L'option de `docker login` qui le lit sur l'**entrée standard** se termine par l'abréviation anglaise de *standard input*.

</details>

Résultat attendu : `Login Succeeded`, puis le nom de l'image poussée.

**f) Objectif :** apprendre à k3s où tirer les images du registre privé, et avec quel compte. Le script redémarre k3s ; les pods continuent de tourner.

| Ligne avec `???` | Ce qu'il faut écrire |
| :--- | :--- |
| sous `endpoint:` | l'adresse complète du registre, **en HTTP** (pas de TLS dans ce lab), entre guillemets |
| `username: ???` | le compte créé par `lancer-registre.sh`, celui de votre `docker login` |

**À faire :** ouvrez `registries.yaml` dans `micro`. Il ressemble à ce squelette : remplacez chaque `???`. Laissez `MOT_DE_PASSE` : le script le remplacera par le vrai mot de passe.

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

**Terminal `lab`**

```bash
# Ouvre le modèle de déclaration : remplacez les deux ??? (pas MOT_DE_PASSE), puis Ctrl+S et Ctrl+Q
micro registries.yaml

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

Résultat attendu : `node/lab condition met`.

**g) Objectif :** faire tirer le backend du Campus depuis le registre privé, et vérifier qu'il tourne en non-root.

**Terminal `lab`**

```bash
# Change l'image du backend
kubectl -n campus set image deployment/campus-backend backend=127.0.0.1:5000/campus/backend:1.1.0

# Attend la fin de la mise à jour
kubectl -n campus rollout status deployment/campus-backend --timeout=240s

# Affiche l'utilisateur dans le pod
kubectl -n campus exec deploy/campus-backend -- id
```

Résultat attendu : `successfully rolled out`, puis `uid=10001(campus)`.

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

**a) Objectif :** faire passer l'image par une barrière : toute faille grave corrigeable doit la refuser, par un code retour.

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

Résultat attendu : `1`, puis des totaux non nuls. **L'image est refusée, et c'est voulu** : ses bibliothèques datent de Spring Boot 3.2.4. La correction (montée de version) se fait à l'Atelier 13.

**b) Objectif :** lire une exception datée, puis produire l'inventaire de l'image (SBOM) et y retrouver une bibliothèque précise.

**Terminal `lab`**

```bash
# Affiche le modèle d'exception (justifiée et datée)
cat trivyignore.exemple

# À compléter : produit l'inventaire de l'image (SBOM), au format CycloneDX
trivy image -q --format cyclonedx --output ~/livrables/sbom-backend-1.1.0.cdx.json campus/backend:1.1.0

# « Utilisons-nous le pilote PostgreSQL, en quelle version ? »
grep "postgresql@" ~/livrables/sbom-backend-1.1.0.cdx.json
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le format s'écrit en minuscules, en un seul mot : c'est le nom du standard d'inventaire cité dans le commentaire.

</details>

Résultat attendu : des lignes `pkg:maven/org.postgresql/postgresql@…` : la version du pilote est après le `@`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Une CVE critique est publiée demain sur `postgresql`. Comment l'inventaire vous dit-il quelles images sont touchées ?

</div>

---

## Exercice 4 : Rédiger la politique d'analyse d'images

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
| 3. Quand analyser | `hadolint` avant, `trivy image --exit-code 1` avant le push, un scan chaque nuit |
| 4. Seuils | `--severity HIGH,CRITICAL --ignore-unfixed` |
| 5. Exceptions | le modèle `trivyignore.exemple` |
| 6. Registre | compte `campus-ci`, port sur la boucle locale |
| 7. Traçabilité | le SBOM CycloneDX |

---

## À retenir

* Un Dockerfile durci règle les failles du **système** ; les **bibliothèques** se corrigent en montant les versions de l'application.
* Un registre doit **demander un mot de passe** à qui pousse et à qui tire ; k3s le connaît par `registries.yaml`.
* Une barrière renvoie un **code d'erreur** ; une exception a une **date de fin** ; un SBOM répond à « sommes-nous touchés ? ».

---

## Critères de Validation (Checklist)

- [ ] `campus/backend:1.1.0` tourne en `uid=10001`, avec 0 faille système grave corrigeable.
- [ ] Le registre répond `401` sans mot de passe, et le backend du Campus vient de `127.0.0.1:5000`.
- [ ] La barrière Trivy renvoie `1` sur l'image, et vous savez expliquer pourquoi.
- [ ] `~/livrables/sbom-backend-1.1.0.cdx.json` existe.
- [ ] **Livrable :** `~/livrables/POLITIQUE-ANALYSE-IMAGES.md` n'a plus de `???`.

---

## Nettoyage

**Objectif :** remettre la machine propre (registre, déclaration à k3s, images, Campus, dossiers), en gardant `~/livrables`.

**Terminal `lab`**

```bash
# Remet la machine dans l'état d'avant l'atelier
bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh

# Supprime le volume du registre
docker volume rm registre-data
```

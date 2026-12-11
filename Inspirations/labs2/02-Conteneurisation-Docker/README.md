# Atelier 02 : Conteneuriser Padel365 avec Docker

### Objectifs Pédagogiques :
* **Lire un Dockerfile** et relier chaque instruction à la fiche de l'application (ce qu'il faut pour construire, pour exécuter, le port, la commande).
* **Écrire** le Dockerfile **multi-stage** de l'API à partir d'un squelette, et comparer les deux images en taille, en contenu et en utilisateur d'exécution.
* **Exploiter le cache** de construction.
* **Décrire** l'application complète (base, API, frontend) dans un fichier `compose.yaml` et la **lancer** en une commande.
* **Distinguer** la couche d'écriture d'un conteneur, perdue à sa suppression, d'un **volume**, qui conserve les données.

> Programme MG7080 : chapitre 3 « Conteneurisation d'une application avec Docker » · Objectif 3

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md). AWS CloudShell est ouvert en région `us-east-1` et `ssh bootstrap` fonctionne. Docker est déjà installé sur `bootstrap`.
* **Fournis par le formateur :** votre identifiant GitLab.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `pratique-3.1-depart`.
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**.

</div>

---

## Contexte Métier

À l'Atelier 01, l'équipe Padel365 a adopté les branches, les Merge Requests et la revue, et l'API dit enfin quelle version elle exécute (`GET /api/version`). Mais chaque nouveau développeur perd une demi-journée à installer Java 21, Maven, Node 22 et PostgreSQL 17 dans les bonnes versions, et la recette tourne avec un JDK différent de la production. Phrase la plus entendue : « ça marche sur mon poste ».

L'équipe décide d'**emballer** chaque composant dans une image Docker, construite toujours de la même façon, et de décrire l'application complète dans un fichier `compose.yaml`.

```text
compose.yaml ── web  (React + Nginx, port 8080) ──/api──> api (Spring Boot, Java 21) ──> db (PostgreSQL 17)
                                                                                         └─ volume pgdata
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **C'est vous qui écrivez.** Une liste vous dit ce qu'il faut obtenir ; à vous de trouver comment. Une commande n'est donnée qu'**à sa première apparition**, expliquée : ensuite, retrouvez-la (dans cet énoncé, le cours, ou avec `--help`).
* Les encadrés **« Indice »** donnent une **piste** (une option, une page d'aide, une question à se poser), jamais la réponse. Cherchez d'abord.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez.
* Les encadrés **« Résultat attendu »** montrent ce que votre terminal doit afficher : ouvrez-les **après** avoir lancé les commandes.
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter (`Ctrl+C` / `Ctrl+V` pour copier-coller, la souris pour sélectionner). Dans CloudShell, collez avec `Ctrl+Maj+V`.

</div>

---

## Étape 0 : Préparer le terminal `bootstrap`

### 0.1 Ouvrir le terminal

**À faire :** connectez-vous à `bootstrap` ; le prompt devient `ubuntu@bootstrap`.

**AWS CloudShell**

```bash
# Ouvre un terminal sur la machine bootstrap
ssh bootstrap
```

### 0.2 Récupérer Padel365

**À faire :** clonez Padel365, placez-vous sur la branche de départ et constatez que l'API n'a pas encore de Dockerfile.

**Terminal `bootstrap`**

```bash
# Clone Padel365 (si Git répond « already exists », il est déjà cloné : passez à la ligne suivante)
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365
# Se place dans le dépôt
cd ~/padel365
# Récupère les branches à jour
git fetch origin
# Bascule sur la branche de départ de l'atelier
git switch pratique-3.1-depart
# Liste le dossier de l'API (fichiers cachés compris)
ls -a api
```

Git ne demande plus rien si vous avez enregistré vos identifiants (Atelier 01, étape 1) ; sinon, saisissez votre identifiant GitLab, puis votre **jeton d'accès** comme mot de passe. Le dossier `api` contient `Dockerfile.simple`, `.dockerignore`, `pom.xml` et `src` : le Dockerfile multi-stage reste à écrire.

Si `git switch` refuse de changer de branche à cause de fichiers modifiés, suivez « Repartez de zéro » ci-dessous.

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** supprimez les conteneurs, le volume et la copie du dépôt, puis reprenez l'étape 0.2.

**Terminal `bootstrap`**

```bash
# Se place dans le dépôt
cd ~/padel365
# Arrête l'application et supprime ses conteneurs et son volume
docker compose down -v
# Revient dans le dossier personnel
cd ~
# Supprime la copie du dépôt
rm -rf ~/padel365
```

</details>

---

## Exercice 1 : Lire et construire une première image

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un Dockerfile ne s'invente pas : il **traduit** en instructions ce que l'équipe de développement fait pour construire, puis lancer l'application.
* `docker build` transforme un Dockerfile en **image**.

</div>

### Étape 1 : Comprendre l'application

Pas besoin de savoir programmer en Java : voici ce qu'il faut savoir de l'API pour la mettre en conteneur.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre l'application</strong></p>

```text
 CE QUE L'ÉQUIPE ÉCRIT          CE QUI LE FABRIQUE         CE QUI EST LIVRÉ          CE QUI LE FAIT TOURNER
 code source (.java)  ───────►  Maven + JDK      ───────►  padel365-api.jar  ──────► JRE  (java -jar …)
 + pom.xml                      télécharge les             un seul fichier           l'API écoute
   (liste des bibliothèques)    bibliothèques, compile     qui contient tout         sur le port 8080
```

| Mot | Ce que c'est | Un équivalent que vous connaissez peut-être |
| :--- | :--- | :--- |
| **Code source** | Le programme tel que l'écrit le développeur : du texte, que la machine ne sait pas exécuter tel quel | Un programme C avant compilation |
| **Maven** | L'outil qui **fabrique** le programme : il télécharge les bibliothèques listées dans `pom.xml`, puis compile | `make` et `apt` réunis ; `pom.xml` joue le rôle d'un `requirements.txt` ou d'un `package.json` |
| **JDK** | Le kit de fabrication Java (compilateur compris) : sert **seulement à construire** | Le paquet `build-essential` |
| **JAR** | Le programme fabriqué, en **un seul fichier** qui contient tout, bibliothèques comprises | Un binaire Go, ou une archive `.zip` exécutable |
| **JRE** | Le moteur qui **exécute** un JAR, sans de quoi le fabriquer : plus léger que le JDK | `python3` pour un script Python |
| **Spring Boot** | Le serveur web est **à l'intérieur** du JAR : rien d'autre à installer | Un service qui écoute tout seul sur son port |

En une image : **Maven et le JDK sont la cuisine, le JAR est le plat, le JRE est le micro-ondes.** On cuisine dans la cuisine ; on ne livre au client que le plat et le micro-ondes.

</div>

L'équipe de développement vous transmet la fiche de son API.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Fiche de l'application : API Padel365</strong></p>

| Question | Réponse de l'équipe de développement |
| :--- | :--- |
| Pour **construire** | Java 21 (JDK) et Maven 3.9 |
| Commande de construction, dans le dossier `api` | `mvn -B -q package -DskipTests` (`-DskipTests` : sans lancer les tests) |
| Fichier produit | `target/padel365-api.jar` |
| Pour **exécuter** | Java 21 seulement : un JRE suffit |
| Commande de lancement | `java -jar padel365-api.jar` |
| Port d'écoute | `8080` |

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans la fiche, qu'est-ce qui sert **seulement à construire** ? Qu'est-ce qui sert **à exécuter** ?
2. Un serveur de production a-t-il besoin de Maven ? Du JDK ?

</div>

### Étape 2 : Construire l'image simple

L'équipe a déjà écrit un premier Dockerfile, `api/Dockerfile.simple`, en **une seule étape** : il construit l'application et la lance dans la même image.

**À faire :** affichez-le, puis construisez l'image. La construction prend plusieurs minutes : Maven télécharge les bibliothèques.

**Terminal `bootstrap`**

```bash
# Affiche le Dockerfile en une seule étape
cat api/Dockerfile.simple
# Construit l'image padel365/api:simple
#   -f : le Dockerfile à utiliser ; -t : le nom de l'image ; api : le dossier envoyé à Docker
docker build -f api/Dockerfile.simple -t padel365/api:simple api
# Liste les images du dépôt padel365/api, avec leur taille
docker images padel365/api
```

Pendant la construction, lisez comment chaque ligne du Dockerfile traduit une ligne de la fiche :

| Ligne du Dockerfile | Ce qu'elle fait | Ligne de la fiche |
| :--- | :--- | :--- |
| `FROM maven:3.9-eclipse-temurin-21` | part d'une image officielle qui contient Maven 3.9 et le JDK 21 | « Pour construire » |
| `WORKDIR /src` | travaille dans le dossier `/src` de l'image (créé s'il n'existe pas) | |
| `COPY . .` | copie tout le dossier `api` dans `/src` | |
| `RUN mvn -B -q package -DskipTests` | exécute la construction **une fois, pendant `docker build`** : le JAR est enregistré dans l'image | « Commande de construction » |
| `EXPOSE 8080` | documente le port d'écoute | « Port d'écoute » |
| `CMD ["java", "-jar", "target/padel365-api.jar"]` | la commande que lancera **chaque conteneur** au démarrage | « Commande de lancement » |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
REPOSITORY     TAG      SIZE
padel365/api   simple   1.13GB
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelle différence entre `RUN` et `CMD` : quand chacune s'exécute-t-elle ?
2. D'après la fiche, quelles lignes de ce Dockerfile ne servent qu'à **construire** ? Seront-elles utiles quand l'application tournera en production ?

</div>

---

## Exercice 2 : Écrire le Dockerfile multi-stage

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* **Construire** une application et l'**exécuter** demandent des outils différents : une image de production n'embarque que ce qui sert à l'exécution.
* Le **multi-stage** fait les deux dans un seul Dockerfile : une étape construit, l'étape finale ne garde que le résultat.
* Docker réutilise une couche (`CACHED`) tant que ce qui la précède n'a pas changé : l'**ordre** des instructions décide de la vitesse des constructions suivantes.

</div>

### Étape 1 : Écrire le Dockerfile

Le multi-stage met **deux** étapes dans un seul Dockerfile : la première construit le JAR (la cuisine), la seconde part d'une image légère et n'y copie que le JAR (le plat).

Avant de construire, `docker build` envoie tout le dossier `api` au moteur Docker : c'est le **contexte de construction**. Le fichier `api/.dockerignore`, déjà présent dans la branche, dit ce qu'il ne faut pas envoyer, à raison d'un motif par ligne.

**À faire :** affichez-le.

**Terminal `bootstrap`**

```bash
# Affiche la liste de ce que Docker ne doit pas recevoir
cat api/.dockerignore
```

Ligne par ligne, il exclut :

* `target/` : le dossier de sortie de Maven ;
* `.git` : les métadonnées Git ;
* `.idea`, `*.iml` et `.vscode` : les fichiers des éditeurs IntelliJ IDEA et VS Code ;
* `.env` : le fichier de secrets ;
* `Dockerfile*` : tous les Dockerfile du dossier.

Un motif s'écrit comme dans un `.gitignore` : un nom (`.idea`), un dossier suivi de `/`, ou un joker `*` qui remplace n'importe quelle suite de caractères.

**À faire :** créez `api/Dockerfile` (`micro api/Dockerfile`) : collez-y le squelette ci-dessous. Remplacez chaque `???`, puis remplacez chaque ligne `# À ÉCRIRE` par **une instruction** Docker. Tout ce qui concerne Java est déjà écrit.

```dockerfile
# --- Étape 1 : construction (la cuisine : Maven + JDK) ---
FROM ??? AS build
WORKDIR /src
COPY pom.xml .
RUN mvn -B -q dependency:go-offline
COPY src ./src
RUN mvn -B -q package -DskipTests

# --- Étape 2 : exécution (le plat : JRE + JAR, utilisateur non root) ---
FROM ???
WORKDIR /app
RUN addgroup -S -g 10001 app && adduser -S -u 10001 -G app app
# À ÉCRIRE : copier le JAR fabriqué par l'étape « build » dans l'image, sous le nom app.jar
# À ÉCRIRE : faire tourner la suite sous l'utilisateur d'UID 10001
# À ÉCRIRE : documenter le port d'écoute de l'application
HEALTHCHECK --interval=30s --timeout=3s   CMD wget -qO- http://127.0.0.1:8080/actuator/health || exit 1
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "app.jar"]
```

| À compléter | Où trouver la réponse |
| :--- | :--- |
| `FROM ???` de la construction | la même image que `Dockerfile.simple` |
| `FROM ???` de l'exécution | la fiche dit « un JRE suffit » : `eclipse-temurin:21-jre-alpine` (JRE Java 21 seul, sur Alpine Linux, une base légère) |
| Copier le JAR | la fiche donne le fichier produit ; l'étape `build` travaille dans `/src` : le JAR y est donc à `/src/target/padel365-api.jar` |
| Changer d'utilisateur | l'UID est sur la ligne `addgroup … adduser` |
| Documenter le port | la fiche, ligne « Port d'écoute » ; `Dockerfile.simple` le fait déjà |

<details class="tip" markdown>
<summary><strong>Indice : copier depuis une autre étape</strong></summary>

`COPY` connaît l'option `--from=<nom de l'étape>` : la source est alors cherchée dans cette étape, et non dans votre dossier. Forme : `COPY --from=<nom> <chemin dans l'étape> <nom dans l'image>`. Le nom de l'étape est celui écrit après `AS`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : changer d'utilisateur</strong></summary>

L'instruction s'appelle comme l'utilisateur en anglais : `USER`, suivie de l'UID. Écrivez l'UID (un nombre) plutôt que le nom : Kubernetes pourra ainsi vérifier que le conteneur ne tourne pas en root (Atelier 03).

</details>

<details class="tip" markdown>
<summary><strong>Indice : à quoi servent les lignes déjà écrites ?</strong></summary>

* `COPY pom.xml .` puis `dependency:go-offline`, **avant** `COPY src` : les bibliothèques sont téléchargées dans une couche à part, gardée en cache tant que `pom.xml` ne change pas. Vous le vérifierez à l'étape 3.
* `addgroup … adduser …` crée l'utilisateur `app`, d'UID `10001`.
* `HEALTHCHECK` demande toutes les 30 secondes à l'API si elle va bien : Docker, puis Compose, affichent alors `healthy`. L'adresse est `127.0.0.1` et non `localhost` : dans une image Alpine, `localhost` peut désigner l'adresse IPv6 `::1`, sur laquelle le serveur n'écoute pas.
* `-XX:MaxRAMPercentage=75` limite Java à 75 % de la mémoire donnée au conteneur.

</details>

### Étape 2 : Construire et comparer

**À faire :** construisez votre Dockerfile sous le nom `padel365/api:dev`. La commande est celle de l'exercice 1, sans `-f` (le fichier s'appelle `Dockerfile`, le nom par défaut). Puis comparez la taille des deux images et listez les **couches** de l'image `dev`.

Si la construction échoue, le message indique la ligne du Dockerfile en cause : corrigez, puis relancez.

<details class="tip" markdown>
<summary><strong>Indice : lister les couches</strong></summary>

`docker image --help` : une sous-commande retrace l'historique de construction d'une image.

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
REPOSITORY     TAG      SIZE
padel365/api   dev      417MB
padel365/api   simple   1.13GB
```

`docker history` liste les couches de l'image `dev` : ni Maven ni les sources, seulement le JRE, l'utilisateur `app` et `app.jar` (environ 63 Mo).

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quel rapport de taille entre les deux images ? Qu'est-ce que le multi-stage a laissé dans la « cuisine » ?
2. Une image plus petite, qu'est-ce que cela change pour le registre, pour le temps de déploiement sur dix serveurs, et pour la facture ?

</div>

### Étape 3 : Observer le cache

**À faire :** modifiez une ligne de code Java, sans toucher au `pom.xml`, puis reconstruisez et repérez les étapes reprises du cache.

**Terminal `bootstrap`**

```bash
# Ajoute une ligne de commentaire à la fin d'un fichier Java (le pom.xml ne change pas)
echo "// essai du cache" >> api/src/main/java/fr/padel365/version/VersionController.java
```

**À faire :** reconstruisez `padel365/api:dev` (même commande qu'à l'étape 2), puis repérez dans l'affichage les étapes reprises du cache : elles sont marquées `CACHED`.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Les étapes `WORKDIR /src`, `COPY pom.xml .` et `RUN mvn -B -q dependency:go-offline` sont suivies de `CACHED` ; `COPY src ./src` et `RUN mvn -B -q package -DskipTests` sont rejouées.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelles étapes sont `CACHED` ? Pourquoi `COPY src ./src` est-elle rejouée ?
2. Si l'étape `build` copiait tout le dossier d'un coup (`COPY . .`) avant de télécharger les bibliothèques, que se passerait-il au moindre changement de code ?
3. Qu'est-ce qui forcerait Docker à retélécharger toutes les dépendances Maven ?

</div>

---

## Exercice 3 : Lancer un conteneur

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* `docker run` tire un **conteneur** d'une image ; `docker ps` et `docker logs` permettent de l'observer.
* Un conteneur s'arrête quand son programme principal se termine : l'API seule s'arrête, faute de base de données.

</div>

**À faire :** lancez un conteneur de l'image `padel365/api:dev`, observez-le, puis lisez son journal. L'API met une vingtaine de secondes à s'arrêter : si `docker ps -a` la montre encore `Up`, attendez un peu et relancez la commande.

**Terminal `bootstrap`**

```bash
# Lance un conteneur nommé api-seule, en arrière-plan (-d), port 8081 de bootstrap relié au port 8080 du conteneur
docker run -d --name api-seule -p 8081:8080 padel365/api:dev
# Liste tous les conteneurs, même arrêtés (-a)
docker ps -a
# Affiche le journal du conteneur
docker logs api-seule
# Supprime le conteneur arrêté
docker rm api-seule
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAMES       STATUS
api-seule   Exited (1) 5 seconds ago
```

(colonnes abrégées)

Le journal est long. Vers la fin, repérez deux lignes :

```text
… ERROR … o.s.boot.SpringApplication : Application run failed
Caused by: java.net.ConnectException: Connection refused (connect failed)
```

</details>

L'API démarre, cherche sa base PostgreSQL, ne la trouve pas et s'arrête. Il faudrait lancer la base, créer un réseau commun, passer l'adresse et le mot de passe à l'API, puis lancer le frontend… Docker Compose décrit tout cela dans un fichier.

---

## Exercice 4 : Lancer l'application avec Docker Compose

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* `compose.yaml` décrit les services, leurs images, leurs dépendances et leurs volumes : `docker compose up` crée le réseau commun, où chaque service est joignable **par son nom**.
* Ce qu'un conteneur écrit dans sa propre couche disparaît avec lui ; ce qu'il écrit dans un **volume** survit.

</div>

### Étape 1 : Compléter `compose.yaml`

**À faire :** lisez le `compose.yaml` de départ et créez le fichier `.env` qui porte le mot de passe de la base.

**Terminal `bootstrap`**

```bash
# Affiche le compose.yaml de départ : seul le service db est décrit
cat compose.yaml
# Affiche le modèle de fichier d'environnement
cat .env.example
# Crée le fichier .env (jamais versionné) à partir du modèle
cp .env.example .env
```

**À faire :** ouvrez `compose.yaml` (`micro compose.yaml`) et collez le squelette ci-dessous **entre** le service `db` et la clé `volumes:`, en gardant son indentation (deux espaces avant `api:` et `web:`). Remplacez ensuite chaque `???` en suivant les spécifications.

```yaml
  api:
    build: ???
    image: ???
    depends_on:
      ???: { condition: ??? }
    environment:          # réglages fournis par l'équipe de développement
      SPRING_DATASOURCE_URL: jdbc:postgresql://db:5432/padel365
      SPRING_DATASOURCE_USERNAME: postgres
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD}
    ports:
      - "???:???"

  web:
    build: ???
    image: ???
    depends_on: [???]
    environment:
      API_URL: ???
    ports:
      - "???:???"
```

* **`api`**
    * se construit depuis le dossier `./api` et produit l'image `padel365/api:dev` ;
    * démarre seulement quand `db` est **en bonne santé** (`condition: service_healthy`) ;
    * reçoit ses variables d'environnement (déjà écrites : l'adresse de la base, son utilisateur et son mot de passe lu dans `.env`) ;
    * publie son port 8080 sur le port **8081** de `bootstrap`.
* **`web`**
    * se construit depuis le dossier `./web` et produit l'image `padel365/web:dev` ;
    * dépend de `api` ;
    * reçoit la variable `API_URL` : l'adresse de l'API **vue depuis le conteneur `web`**, de la forme `http://<nom du service>:<port dans le conteneur>` ;
    * publie son port 8080 sur le port **8080** de `bootstrap`.

<details class="tip" markdown>
<summary><strong>Indice : <code>ports</code> et le nom <code>db</code></strong></summary>

`ports` s'écrit `"port_sur_bootstrap:port_dans_le_conteneur"`. Dans l'URL de la base, l'API désigne PostgreSQL par le **nom du service** (`db`) : Compose crée un réseau où chaque service est joignable par son nom.

</details>

<details class="tip" markdown>
<summary><strong>Indice : vérifier sans lancer</strong></summary>

`docker compose config` affiche le fichier tel que Compose le comprend, ou l'erreur et sa ligne.

</details>

Toujours bloqué après les indices ? Le fichier complet est donné en fin d'atelier : « Annexe : `compose.yaml` complet, en cas de blocage ».

### Étape 2 : Lancer l'application

**À faire :** lancez l'application complète, vérifiez que les trois services sont en bonne santé, puis interrogez l'API à travers le frontend.

**Terminal `bootstrap`**

```bash
# Reconstruit les images api et web (le cache Docker rend la reconstruction rapide), puis lance db, api et web en arrière-plan (-d)
docker compose up -d --build
# Affiche l'état des services (relancez-la tant que l'API est en « health: starting »)
docker compose ps
# Interroge l'API à travers le frontend (port 8080) : nom et version de l'application
curl localhost:8080/api/version
# Exécute la commande id DANS le conteneur api qui tourne : affiche l'utilisateur de l'application
docker compose exec api id
```

La première construction du frontend prend une à deux minutes.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME             IMAGE                SERVICE   STATUS
padel365-api-1   padel365/api:dev     api       Up (healthy)
padel365-db-1    postgres:17-alpine   db        Up (healthy)
padel365-web-1   padel365/web:dev     web       Up (healthy)

{"application":"padel365-api","version":"1.4.0",…}
uid=10001(app) gid=10001(app) groups=10001(app)
```

(colonnes et réponse abrégées : seuls le nom et la version comptent ici ; la réponse de `curl` s'affiche sans retour à la ligne, juste avant l'invite)

</details>

<details class="tip" markdown>
<summary><strong>Indice : <code>curl localhost:8081/api/version</code> répond, mais pas <code>localhost:8080</code></strong></summary>

L'API fonctionne (8081 est son port direct) : c'est le relais du frontend qui échoue. Sur le port 8080, Nginx (conteneur `web`) transmet `/api/` à l'adresse `API_URL`.

* `502 Bad Gateway` : `API_URL` est faux. Il désigne l'API **vue depuis le conteneur `web`** : le nom du service et le port **dans le conteneur** (`8080`), pas le port publié sur `bootstrap` (`8081`), et jamais `localhost` (dans le conteneur `web`, `localhost` est le conteneur `web` lui-même). `docker compose logs web` montre l'adresse essayée (`upstream: "http://…"`). Corrigez `compose.yaml`, puis relancez `docker compose up -d`.
* `502` alors que `API_URL` vaut bien `http://api:8080` : l'API a été recréée (nouvelle adresse) après le démarrage de `web`, et Nginx garde l'ancienne. Relancez le frontend : `docker compose restart web`.
* `502` juste après le lancement, puis plus rien : l'API démarrait encore. Attendez qu'elle soit `healthy` dans `docker compose ps`.
* `Connection refused` : le service `web` ne tourne pas ou n'est pas publié sur 8080 (`docker compose ps`, colonne `PORTS`).

</details>

<details class="tip" markdown>
<summary><strong>Voir Padel365 dans le navigateur de votre PC</strong></summary>

Si vous êtes connecté à `bootstrap` depuis votre PC ([Atelier 00, étape 5](../00-Installation-Cluster-CloudShell/README.md#etape-5-facultative-ouvrir-bootstrap-depuis-votre-pc)), ouvrez `http://localhost:8080` dans votre navigateur : c'est le frontend, et `http://localhost:8080/api/version` la réponse de l'API à travers lui. Depuis CloudShell seul, restez sur `curl`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans `compose.yaml`, l'API se connecte à `db:5432`. Que désigne `db` ?
2. Vous avez interrogé le port 8080, celui du frontend. Quel service a fourni la réponse ?
3. Sous quel utilisateur tourne l'API : root ou non ?

</div>

### Étape 3 : Vérifier la persistance des données

**À faire :** enregistrez un match et notez son numéro (`"id"` au début de la réponse, `13` en principe).

**Terminal `bootstrap`**

```bash
# Enregistre un match (commande fournie prête) : la réponse commence par son numéro, "id"
curl -X POST localhost:8080/api/matchs -H 'Content-Type: application/json' -d '{"joueLe":"2026-12-02","lieu":"Atelier 02","joueurA1":1,"joueurA2":2,"joueurB1":3,"joueurB2":4,"score":"6-4 6-3"}'
# Relit ce match (remplacez 13 par votre numéro s'il est différent)
curl localhost:8080/api/matchs/13
```

**À faire :** supprimez les conteneurs, recréez-les, puis relisez le match.

**Terminal `bootstrap`**

```bash
# Supprime les conteneurs (le volume est conservé)
docker compose down
# Recrée les conteneurs
docker compose up -d
```

Attendez que `docker compose ps` montre l'API `healthy`, puis relisez le match avec la même commande `curl` qu'au-dessus.

**À faire :** recommencez, mais en supprimant cette fois **aussi le volume** de la base, puis relisez le match. Comparez.

<details class="tip" markdown>
<summary><strong>Indice : supprimer le volume</strong></summary>

`docker compose down --help` : une option courte retire aussi les volumes déclarés dans `compose.yaml`.

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Après `down` puis `up`, le match `13` est toujours là. Après `down -v` puis `up`, la relecture répond `"detail":"Match 13 introuvable"` : la base est revenue aux 12 matchs de démonstration.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi le match enregistré survit-il à `docker compose down` ? Où PostgreSQL l'a-t-il écrit ?
2. Que supprime l'option `-v` ? Dans quel cas l'utiliser, et dans quel cas surtout pas ?
3. Si la base écrivait ses fichiers dans la couche d'écriture du conteneur, sans volume, que deviendraient les données à chaque mise à jour de l'image PostgreSQL ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : publier l'image dans le registre de l'usine</strong></summary>

Une image ne sert à d'autres machines que si elle est publiée dans un **registre**. Il vous faut l'adresse du registre GitLab, donnée par le formateur, et un jeton d'accès GitLab portant les portées `read_registry` et `write_registry`.

**À faire :** connectez-vous au registre, nommez l'image selon son chemin dans le registre, puis publiez-la.

**Terminal `bootstrap`**

```bash
# Se connecte au registre (identifiant GitLab, puis le jeton comme mot de passe)
docker login $REGISTRE
# Donne à l'image son nom dans le registre : <registre>/<groupe>/<projet>/<image>:<tag>
docker tag padel365/api:dev $REGISTRE/padel365/padel365/api:<prenom>
# Envoie l'image dans le registre
docker push $REGISTRE/padel365/padel365/api:<prenom>
```

L'image `web` se publie de la même façon, sous `$REGISTRE/padel365/padel365/web`. À l'Atelier 04, c'est Jenkins qui construira et publiera les images à chaque commit.

</details>

### Étape 4 : Nettoyer

**À faire :** arrêtez l'application et supprimez son volume (commande de l'étape 3).

---

## À retenir

* Un Dockerfile **traduit** la fiche de l'application : de quoi la construire, de quoi l'exécuter, son fichier, son port, sa commande.
* Une image **multi-stage** construit dans une étape (Maven + JDK) et ne livre que le résultat (JRE + JAR) : 417 Mo au lieu de 1,13 Go, sous un utilisateur non root.
* L'**ordre** du Dockerfile fait le cache : ce qui change rarement (`pom.xml`, dépendances) d'abord, le code ensuite.
* `.dockerignore` limite le contexte de construction et évite d'envoyer `target/` ou des secrets (`.env`).
* `compose.yaml` décrit toute l'application ; les services se joignent par leur **nom** sur le réseau que Compose crée.
* La couche d'écriture d'un conteneur disparaît avec lui ; les données durables vont dans un **volume**.

Padel365 s'installe maintenant partout de la même façon, en une commande. Mais tout tourne sur **un seul hôte** : si `bootstrap` tombe, l'application tombe, et rien ne redémarre ni ne monte en charge tout seul. L'Atelier 03 la déploie sur le **cluster Kubernetes**.

---

## Critères de Validation (Checklist)

- [ ] `docker images padel365/api` montre l'image `dev` nettement plus petite que l'image `simple`.
- [ ] Une reconstruction après modification du seul code Java montre `dependency:go-offline` en `CACHED`.
- [ ] `docker ps -a` montre `api-seule` arrêté, et `docker logs` en donne la cause : la base est introuvable.
- [ ] `docker compose ps` montre `db`, `api` et `web` à l'état `healthy`.
- [ ] `curl localhost:8080/api/version` répond, à travers le frontend, avec la version de l'API.
- [ ] `docker compose exec api id` affiche `uid=10001(app)`.
- [ ] Un match enregistré survit à `docker compose down` puis `up`, et disparaît après `down -v`.

---

## Annexe : `compose.yaml` complet, en cas de blocage

À n'utiliser que si vous restez bloqué à l'exercice 4, étape 1, après les indices : l'important est de lancer l'application et de voir ses trois services fonctionner ensemble.

**À faire :** ouvrez `compose.yaml` avec `micro compose.yaml`, effacez tout son contenu (`Ctrl+A` puis `Suppr`), collez le fichier ci-dessous, enregistrez (`Ctrl+S`) et quittez (`Ctrl+Q`). Vérifiez-le avec `docker compose config`, puis reprenez à l'exercice 4, étape 2.

```yaml
# Padel365 en local : docker compose up -d --build   →   http://localhost:8080
# Prérequis : un fichier .env (non versionné) contenant DB_PASSWORD=…  (cp .env.example .env)
services:
  db:
    image: postgres:17-alpine
    environment:
      POSTGRES_DB: padel365
      POSTGRES_PASSWORD: ${DB_PASSWORD:?définir DB_PASSWORD dans .env}
    volumes:
      - pgdata:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres -d padel365"]
      interval: 5s
      retries: 10

  api:
    build: ./api
    image: padel365/api:dev
    depends_on:
      db: { condition: service_healthy }
    environment:
      SPRING_DATASOURCE_URL: jdbc:postgresql://db:5432/padel365
      SPRING_DATASOURCE_USERNAME: postgres
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD}
    ports:
      - "8081:8080"

  web:
    build: ./web
    image: padel365/web:dev
    depends_on: [api]
    environment:
      API_URL: http://api:8080
    ports:
      - "8080:8080"

volumes:
  pgdata:
```

Comparez-le avec ce que vous aviez écrit : la ligne qui différait est souvent une indentation (deux espaces par niveau) ou la condition de `depends_on`.

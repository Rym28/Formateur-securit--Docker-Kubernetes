# Atelier 07 bis : DevSecOps, qualité et sécurité dans le pipeline, version complète

### Objectifs Pédagogiques :
* **Analyser** la qualité du code de l'API avec SonarQube et **interpréter** le Quality Gate.
* **Détecter** une vulnérabilité critique dans une image avec Trivy, puis la **corriger**.
* **Générer** l'inventaire logiciel (SBOM) d'une image et l'**interroger**.
* **Signer** une image avec Cosign, **vérifier** sa signature et **constater** qu'une image remplacée est refusée.
* **Ajouter** l'analyse SonarQube et le scan Trivy au pipeline Jenkins.

> Programme MG7080 : chapitre 8 « DevSecOps » · Objectif 7

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md). Trivy, Cosign et Docker sont prêts sur `bootstrap`.
* **Fournis par le formateur :** votre identifiant GitLab ; votre compte SonarQube (vous y créerez votre jeton à l'exercice 1).
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `pratique-8.1-depart`. Elle contient une dépendance **volontairement vulnérable**.

</div>

---

## Contexte Métier

Depuis l'Atelier 06, un commit suffit pour déployer. La semaine dernière, une bibliothèque contenant une faille connue est partie en production en quatre minutes : personne ne l'avait vue passer. Et quand le client a demandé « êtes-vous concernés par cette faille ? », il a fallu deux jours pour répondre.

L'équipe applique le **shift-left** : chercher les problèmes le plus tôt possible, là où ils coûtent le moins.

```text
Code --SonarQube--> Image --Trivy--> Registre --SBOM + signature--> Déploiement (image vérifiée)
```

| Outil | Question à laquelle il répond |
| :--- | :--- |
| **SonarQube** | Notre code est-il propre, testé, sans défaut évident ? |
| **Trivy** | Nos dépendances et notre image contiennent-elles des failles connues ? |
| **SBOM** | De quoi l'image est-elle faite ? |
| **Cosign** | Cette image est-elle bien la nôtre, sans modification ? |

**En résumé :** SonarQube juge **notre code**, Trivy **nos bibliothèques**, le SBOM dit **ce que contient** l'image, Cosign prouve qu'elle **vient de nous**.

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* **C'est vous qui écrivez.** Un tableau vous dit ce qu'il faut obtenir ; les encadrés **« Indice »** vous aident par paliers. Cherchez d'abord. Une commande déjà vue n'est plus donnée : retrouvez-la dans le cours ou avec `--help`.

Remplacez `<prenom>` par votre prénom (minuscules, sans accent). Répondez aux encadrés rouges avant d'ouvrir les « Résultat attendu ».

</div>

---

## Étape 0 : Préparer l'environnement

**À faire :** ouvrez un terminal sur `bootstrap`.

**AWS CloudShell**

```bash
# Ouvre une session SSH sur bootstrap
ssh bootstrap
```

**À faire :** récupérez Padel365 et placez-vous sur la branche de départ.

**Terminal `bootstrap`**

```bash
# Clone Padel365 (si Git répond « already exists », il est déjà cloné : passez à la ligne suivante)
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365
# Entre dans le dépôt
cd ~/padel365
# Récupère les branches à jour
git fetch origin
# Se place sur la branche de départ
git switch pratique-8.1-depart
# Vérifie la branche : doit afficher pratique-8.1-depart
git branch --show-current
# Vérifie la bibliothèque piégée de l'atelier : doit afficher commons-text, puis la version 1.9
grep -n -A1 "commons-text" api/pom.xml
```

Résultat attendu : `pratique-8.1-depart`, puis `68:      <artifactId>commons-text</artifactId>` et `69-      <version>1.9</version>`. Rien ne s'affiche pour `commons-text` ? Vous êtes encore sur `main` : le `git switch` n'a pas fonctionné, relancez-le et lisez son message.

Si `git switch` refuse de changer de branche à cause de fichiers modifiés, supprimez votre copie (`sudo rm -rf ~/padel365`), revenez dans votre dossier personnel (`cd ~`) et recommencez ce bloc. `sudo` est nécessaire si vous avez déjà lancé l'analyse SonarQube de l'exercice 1 : le conteneur Maven a créé `api/target/` au nom de `root`.

**À faire :** préparez le nom de votre image et connectez Docker au registre de l'usine.

**Terminal `bootstrap`**

```bash
# Nom complet de votre image
export IMAGE=$REGISTRE/padel365/padel365/api:secu-<prenom>
# Connexion au registre (jeton GitLab comme mot de passe)
docker login $REGISTRE -u <votre identifiant GitLab>
```

**À faire :** construisez l'image de départ ; elle servira à l'exercice 2.

**Terminal `bootstrap`**

```bash
# Construit l'image de l'API
docker build -t $IMAGE api/
```

<details class="warning" markdown>
<summary><strong>Nouveau terminal ?</strong></summary>

Refaites `cd ~/padel365` et l'`export IMAGE=…`.

</details>

---

## Exercice 1 : Analyser le code avec SonarQube

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* SonarQube lit le **code source** et le rapport de tests ; il juge l'ensemble par un **Quality Gate** : passé ou refusé.

</div>

### Étape 1 : Lancer l'analyse

#### 1.1 Obtenir votre jeton SonarQube

SonarQube refuse une analyse anonyme : il faut un **jeton** (*token*), une sorte de mot de passe réservé aux outils. Vous allez créer le vôtre, en une minute :

1. Ouvrez SonarQube dans votre navigateur (l'adresse s'affiche avec `echo $SONAR_URL` sur `bootstrap`) et connectez-vous avec **votre** compte SonarQube (identifiant et mot de passe fournis par le formateur).
2. Cliquez sur votre **avatar** (la lettre en haut à droite), puis sur **My account**.

    ![SonarQube, menu du compte ouvert en haut à droite : My account encadré en rouge](img/atelier07-sonar-jeton-1-menu.png)

3. Dans le menu de gauche, cliquez sur **Security**.

    ![SonarQube, page My account : l'entrée Security du menu de gauche encadrée en rouge](img/atelier07-sonar-jeton-2-security.png)

4. Dans **Generate Tokens** : **Name** `atelier07`, **Type** `Global Analysis Token`, **Expires in** `30 days`, puis cliquez sur **Generate**.

    ![SonarQube, page Security, bloc Generate Tokens rempli : nom atelier07, type Global Analysis Token, expiration 30 days, bouton Generate, encadrés en rouge](img/atelier07-sonar-jeton-3-formulaire.png)

5. **Copiez le jeton tout de suite**, avec le bouton à sa droite : il commence par `sqa_`, et SonarQube ne l'affiche **qu'une seule fois**. Perdu ? Cliquez sur **Revoke** dans la liste, puis recommencez.

    ![SonarQube : message New token atelier07 has been created, le jeton sqa_ (masqué sur la capture) et son bouton de copie encadrés en rouge ; le jeton apparaît dans la liste, type Global, expiration dans 30 jours](img/atelier07-sonar-jeton-4-jeton.png)

Le jeton ne s'écrit jamais dans un fichier ni dans Git : vous allez le ranger dans une variable du terminal.

#### 1.2 Préparer le terminal

**Terminal `bootstrap`**

```bash
# Adresse de SonarQube, enregistrée à l'Atelier 00
export SONAR_HOST_URL=$SONAR_URL
# Range le jeton dans SONAR_TOKEN : collez-le, puis Entrée (rien ne s'affiche, c'est voulu)
read -s SONAR_TOKEN
# Rend le jeton visible pour le conteneur d'analyse
export SONAR_TOKEN
```

#### 1.3 Lancer l'analyse

**À faire :** copiez la commande ci-dessous dans le terminal, après avoir remplacé `<prenom>` par votre prénom (**2 fois**, sur la dernière ligne). Rien d'autre à modifier.

**Terminal `bootstrap`**

```bash
# Une seule commande, écrite sur 4 lignes : copiez les 4 lignes d'un coup
docker run --rm -e SONAR_HOST_URL -e SONAR_TOKEN -v "$PWD/api:/src" -v maven-cache:/root/.m2 -w /src \
  maven:3.9-eclipse-temurin-21 \
  mvn -B -q verify org.sonarsource.scanner.maven:sonar-maven-plugin:sonar \
  -Dsonar.projectKey=padel365-<prenom> -Dsonar.projectName=padel365-<prenom> -Dsonar.qualitygate.wait=true
```

Les 4 lignes, en clair :

| Ligne | En clair |
| :--- | :--- |
| 1. `docker run … -w /src` | **démarre la boîte** (`--rm` : elle sera supprimée à la fin), lui **donne** l'adresse de SonarQube et votre jeton (`-e`), et lui **prête votre dossier `api/`** (`-v "$PWD/api:/src"`). `maven-cache` garde ce que Maven télécharge : la 2ᵉ fois, c'est plus rapide |
| 2. `maven:3.9-eclipse-temurin-21` | **le nom de la boîte** : Maven 3.9 avec Java 21, l'image officielle |
| 3. `mvn … verify …:sonar` | **le travail** : `verify` compile et lance les tests ; `…:sonar` envoie le résultat à SonarQube |
| 4. `-Dsonar.…` | **les réglages** : le nom de **votre** projet dans SonarQube (`padel365-<prenom>`, pour ne pas mélanger avec vos collègues), et `qualitygate.wait=true` : attendre le verdict |

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>En résumé</strong></p>

* Cette commande **emprunte une boîte** (un conteneur) qui contient Java et Maven, pour ne rien installer sur `bootstrap`.
* Dans la boîte, quatre temps : **compiler** l'API, lancer ses **tests**, **envoyer** le résultat à SonarQube, **attendre le verdict** (le Quality Gate).
* Vous ne modifiez que `<prenom>` : c'est le nom de **votre** projet dans SonarQube.
* Vous n'avez pas à retenir la commande : dans l'usine, c'est **Jenkins** qui la lance à chaque push (étape 3).

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>« Attendre le verdict » : qu'est-ce que cela veut dire ?</strong></p>

* SonarQube analyse le code, puis le **juge** avec son **Quality Gate** : une liste de conditions (aucun nouveau bug, aucune faille, code nouveau assez testé…), choisies par l'équipe.
* Le **verdict** : **Passed** (le code peut continuer) ou **Failed** (le code est refusé).
* `-Dsonar.qualitygate.wait=true` : la commande **attend** ce verdict, et **échoue** s'il est Failed. Dans le pipeline, cet échec arrête tout : un code refusé n'est jamais publié.
* SonarQube **n'exécute pas** les tests : ce sont les développeurs qui les écrivent, et Maven qui les lance. SonarQube lit le code, reprend la couverture mesurée par Maven, et juge.

Vous verrez le verdict de votre projet à l'étape 2.

</div>

**Résultat attendu :** la commande travaille une à deux minutes (Maven télécharge ce qu'il lui faut la première fois). Elle affiche quelques lignes `WARNING`, sans importance, puis vous rend la main **sans ligne `ERROR`** : c'est réussi. Le verdict se lit dans SonarQube, à l'étape 2.

<details class="tip" markdown>
<summary><strong>Indice : la commande échoue</strong></summary>

* `401` ou `Not authorized` : le jeton est faux ou absent. Refaites `read -s SONAR_TOKEN` puis `export SONAR_TOKEN` (étape 1.2), avec le jeton copié.
* `429 Too Many Requests` : trop de téléchargements en même temps dans la salle ; attendez quelques minutes et relancez. Passez à l'exercice 2 en attendant.
* `no such file or directory` ou rien n'est analysé : vous n'êtes pas dans le dossier du dépôt ; faites `cd ~/padel365`, puis relancez.
* `permission denied … docker.sock` : fermez le terminal et rouvrez `ssh bootstrap`.

</details>

### Étape 2 : Lire le rapport

**À faire :** ouvrez SonarQube dans votre navigateur, puis le projet `padel365-<prenom>`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le Quality Gate est-il passé ? Quelle est la couverture de tests ?
2. Combien de problèmes l'onglet **Issues** affiche-t-il ? S'il y en a, choisissez-en un : dans quel fichier, à quelle ligne, et pourquoi est-ce un problème ? S'il n'y en a aucun, le Quality Gate garantit-il pour autant que l'application est sûre ?
3. La branche de départ contient une bibliothèque **volontairement vulnérable**, `commons-text` en version `1.9`. SonarQube l'a-t-il signalée ? Pourquoi ?

</div>

<details class="tip" markdown>
<summary><strong>Indice : où est déclarée cette bibliothèque ?</strong></summary>

Les bibliothèques de l'API sont listées dans `api/pom.xml`. Pour voir celle-ci et sa version :

**Terminal `bootstrap`**

```bash
# Affiche la ligne commons-text et la ligne suivante (sa version)
grep -n -A1 "commons-text" api/pom.xml
```

Résultat attendu : `68:      <artifactId>commons-text</artifactId>` puis `69-      <version>1.9</version>`. Cherchez ensuite `commons-text` dans SonarQube : le trouvez-vous parmi les problèmes signalés ?

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Projet padel365-adam dans SonarQube, onglet Overall Code : Quality Gate Passed, aucun problème ouvert, couverture 54,1 %](img/atelier07-sonarqube-projet.png)

Les chiffres varient selon la version du code et des règles : seul compte le verdict du Quality Gate.

</details>

### Étape 3 : Ajouter l'analyse au pipeline

Jusqu'ici, vous avez lancé l'analyse à la main. Dans l'usine, c'est **Jenkins** qui la lance à chaque push. Sur la branche de départ, les étapes de sécurité ont été retirées du `Jenkinsfile` : vous les remettez, et vous en ajoutez une troisième, qui **garde le rapport de SonarQube** avec chaque build.

**À faire :** ouvrez le `Jenkinsfile` (`micro Jenkinsfile`). Repérez l'étape `stage('Tests')`, puis collez ces trois étapes **juste après elle**, avant `stage('Images')`.

```groovy
    stage('Qualité') {
      steps {
        dir('api') {                     // dans le dossier de l'API
          withSonarQubeEnv('sonar') {    // adresse et jeton de SonarQube, configurés dans Jenkins
            sh 'mvn -B org.sonarsource.scanner.maven:sonar-maven-plugin:sonar'   // envoie l'analyse
          }
        }
      }
    }

    stage('Quality Gate') {
      steps {
        timeout(time: 5, unit: 'MINUTES') {          // n'attend pas plus de 5 minutes
          waitForQualityGate abortPipeline: true     // verdict refusé : le pipeline s'arrête
        }
      }
    }

    stage('Rapport qualité') {
      steps {
        withSonarQubeEnv('sonar') {      // mêmes adresse et jeton que l'étape Qualité
          sh '''
            mkdir -p rapports
            curl -sf -u "$SONAR_AUTH_TOKEN:" "$SONAR_HOST_URL/api/qualitygates/project_status?projectKey=padel365-api" -o rapports/sonar-verdict.json
            curl -sf -u "$SONAR_AUTH_TOKEN:" "$SONAR_HOST_URL/api/measures/component?component=padel365-api&metricKeys=coverage,bugs,vulnerabilities,code_smells,security_hotspots,ncloc" -o rapports/sonar-mesures.json
            curl -sf -u "$SONAR_AUTH_TOKEN:" "$SONAR_HOST_URL/api/issues/search?componentKeys=padel365-api&resolved=false&ps=500" -o rapports/sonar-problemes.json
            cp api/target/sonar/report-task.txt rapports/sonar-analyse.txt
          '''
        }
        archiveArtifacts artifacts: 'rapports/*', fingerprint: true   // range les fichiers avec le build
      }
    }
```

| Ligne | Ce qu'elle fait |
| :--- | :--- |
| `withSonarQubeEnv('sonar')` | fournit l'adresse et le jeton de SonarQube, rangés dans Jenkins : aucun secret dans le `Jenkinsfile` |
| `mvn -B org.sonarsource…:sonar` | la même analyse que votre `docker run` de l'étape 1 ; la clé du projet est dans `pom.xml` |
| `waitForQualityGate abortPipeline: true` | attend le verdict de SonarQube ; s'il est refusé, **le pipeline s'arrête** : l'image n'est ni construite ni publiée |
| `stage('Rapport qualité')` | **garde une trace** de l'analyse avec le build : sans elle, le résultat n'existe que dans SonarQube, et il est remplacé à chaque nouvelle analyse |
| `curl … api/qualitygates/project_status` | demande à SonarQube son **verdict** (Passed ou Failed, condition par condition) et l'écrit dans `sonar-verdict.json` |
| `curl … api/measures/component` | les **chiffres** : couverture, bugs, vulnérabilités, mauvaises pratiques, points sensibles, lignes de code → `sonar-mesures.json` |
| `curl … api/issues/search` | la **liste des problèmes** encore ouverts, fichier par fichier → `sonar-problemes.json` |
| `report-task.txt` | la fiche de l'analyse, écrite par Maven : son numéro et le lien direct vers le tableau de bord SonarQube |
| `archiveArtifacts` | range ces fichiers **avec le build**, dans Jenkins : on les retrouve dans un an, même si SonarQube a été réinstallé |

**En résumé :** `Qualité` envoie le code à SonarQube, `Quality Gate` attend son verdict et arrête tout s'il est refusé, `Rapport qualité` garde le rapport avec le build.

Enregistrez (`Ctrl+S`), quittez (`Ctrl+Q`), puis vérifiez l'ordre des étapes.

**Terminal `bootstrap`**

```bash
# Liste les étapes du Jenkinsfile, dans l'ordre
grep -n "stage(" Jenkinsfile
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

4. Pourquoi placer l'analyse **avant** la construction des images ?

</div>

---

## Exercice 2 : Trouver et corriger une vulnérabilité

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Votre code peut être parfait et votre image dangereuse : elle contient aussi des bibliothèques et un système.
* Un contrôle n'est utile que s'il **bloque** : c'est le code retour de la commande qui arrête le pipeline.

</div>

### Étape 1 : Scanner l'image

Trivy compare tout ce que contient votre image (le système, et les bibliothèques Java comme `commons-text`) à des listes publiques de failles connues.

**À faire :** scannez votre image, puis affichez le **code retour** de la commande.

**Terminal `bootstrap`**

```bash
# Scanne l'image : failles graves, avec correctif ; échoue (code 1) s'il en reste
trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 $IMAGE
# Affiche le code retour de la commande précédente : 0 = rien trouvé, 1 = faille trouvée
echo $?
```

| Option | Ce qu'elle demande à Trivy |
| :--- | :--- |
| `--scanners vuln` | chercher seulement les **vulnérabilités** (pas les secrets ni les mauvaises configurations) |
| `--severity HIGH,CRITICAL` | ne garder que les failles **graves** : élevées et critiques |
| `--ignore-unfixed` | ignorer les failles **sans correctif** : on ne peut rien y faire pour l'instant |
| `--exit-code 1` | **échouer** (code retour 1) s'il reste une faille : c'est ce qui arrêtera le pipeline |
| `$IMAGE` | l'image construite à l'étape 0 |

**En résumé :** on ne garde que les failles **graves** et **corrigeables**, et la commande **échoue** s'il en reste une.

**Le code retour**, c'est la réponse « oui / non » d'une commande, invisible à l'écran : `0` veut dire « tout va bien », un autre nombre veut dire « problème ». `echo $?` l'affiche ; tapez-le **juste après** la commande. Jenkins, lui, le lit tout seul : `1` = étape en échec, le pipeline s'arrête. Sans `--exit-code 1`, Trivy afficherait les failles… et renverrait `0` : le pipeline continuerait comme si de rien n'était.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelle bibliothèque est en cause ? Quel est l'identifiant de la faille (CVE) et sa gravité ?
2. Quelle version est installée ? Laquelle corrige ?
3. Que ferait Jenkins à ce moment-là ?

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
org.apache.commons:commons-text (app.jar)   CVE-2022-42889   CRITICAL   fixed   1.9   1.10.0
```

La liste peut contenir d'autres failles : la base de Trivy s'enrichit chaque jour.

Dans le terminal, le rapport complet et le code retour :

![Terminal bootstrap : trivy image trouve CVE-2022-42889, CRITICAL, commons-text 1.9 corrigée en 1.10.0 ; echo $? affiche 1](img/atelier07-scan-avant.png)

**Lire ce résultat, de haut en bas.** Les lignes `...` remplacent des messages techniques de Trivy, sans importance (téléchargement de sa base de failles, détection du système).

**1. Le résumé (`Report Summary`) : qu'est-ce qui a été scanné ?** Trivy a regardé deux choses dans l'image :

| Target (cible) | Type | Ce que c'est | Failles |
| :--- | :--- | :--- | :--- |
| `…/api:secu-<prenom> (alpine 3.24.4)` | `alpine` | le **système** de l'image : une petite distribution Linux, Alpine, et ses paquets | `0` |
| `app/app.jar` | `jar` | le **programme de l'API**, avec toutes les bibliothèques Java qu'il embarque | `1` |

Le problème n'est donc pas dans le système, mais dans une **bibliothèque Java** de l'API.

**2. Le compteur : `Total: 1 (HIGH: 0, CRITICAL: 1)`.** Une seule faille, de niveau **critique**, aucune de niveau élevé. Seuls ces deux niveaux sont comptés : c'est ce que demandait `--severity HIGH,CRITICAL`.

**3. Le détail : une ligne par faille.**

| Colonne | Valeur | Ce qu'elle veut dire |
| :--- | :--- | :--- |
| `Library` | `org.apache.commons:commons-text (app.jar)` | la bibliothèque en cause, `commons-text`, et l'endroit où elle a été trouvée : dans `app.jar` |
| `Vulnerability` | `CVE-2022-42889` | le **numéro mondial** de la faille : on peut le chercher sur Internet pour tout savoir d'elle |
| `Severity` | `CRITICAL` | la **gravité** : critique, le niveau le plus haut (note 9,8 sur 10) |
| `Status` | `fixed` | un **correctif existe** : on peut corriger (c'est pour cela que `--ignore-unfixed` l'a gardée) |
| `Installed Version` | `1.9` | la version **présente** dans l'image : la mauvaise |
| `Fixed Version` | `1.10.0` | la **première version corrigée** : celle à installer à l'étape 2 |
| `Title` | `variable interpolation RCE` | le résumé de la faille. *RCE* (*Remote Code Execution*) : un attaquant pourrait faire **exécuter ses propres commandes** au serveur, à distance. C'est le pire cas |

**4. Le code retour : `echo $?` affiche `1`.** Trivy a trouvé une faille, et `--exit-code 1` lui fait répondre « échec ». Dans un pipeline, l'étape serait rouge : l'image ne serait **jamais publiée**.

**En une phrase :** l'image contient une bibliothèque Java, `commons-text` en version 1.9, touchée par une faille critique ; il faut passer en 1.10.0, et tant que ce n'est pas fait, le pipeline refuse d'aller plus loin.

</details>

### Étape 2 : Ajouter le scan au pipeline

**À faire :** dans le `Jenkinsfile` (`micro Jenkinsfile`), collez cette étape **entre** `stage('Images')` et `stage('Publier')`.

```groovy
    stage('Scan') {
      steps {
        sh '''
          for img in $IMAGE_API $IMAGE_WEB; do
            trivy image --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 "$img"
          done
        '''
      }
    }
```

| Ligne | Ce qu'elle fait |
| :--- | :--- |
| `for img in $IMAGE_API $IMAGE_WEB` | la même commande, pour les deux images construites par l'étape `Images` : l'API, puis le site |
| `trivy image … --exit-code 1` | votre commande de l'étape 1 : une faille élevée ou critique, avec correctif, fait **échouer** la commande |
| `sh ''' … '''` | une commande en échec arrête l'étape, donc le pipeline : `Publier` n'est jamais atteinte |

**En résumé :** la même commande Trivy, pour les deux images ; une faille trouvée arrête le pipeline **avant** la publication.

**À faire :** vérifiez l'ordre des étapes (`grep -n "stage(" Jenkinsfile`), puis comparez votre `Jenkinsfile` à celui de l'équipe.

**Terminal `bootstrap`**

```bash
# Le Jenkinsfile de référence de l'équipe : repérez ses étapes Qualité, Quality Gate et Scan
git show origin/main:Jenkinsfile
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

4. Pourquoi le scan doit-il précéder la publication ?
5. Dans l'étape `Scan` de l'équipe, que fait en plus la ligne `trivy fs --scanners secret …` ?

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
30:    stage('Build') {
36:    stage('Tests') {
45:    stage('Qualité') {
55:    stage('Quality Gate') {
63:    stage('Rapport qualité') {
78:    stage('Images') {
85:    stage('Scan') {
95:    stage('Publier') {
107:    stage('Déployer (GitOps)') {
```

Vos numéros de ligne peuvent différer ; seul compte l'ordre : `Tests`, `Qualité`, `Quality Gate`, `Rapport qualité`, `Images`, `Scan`, `Publier`.

</details>

### Étape 3 : Pousser : le pipeline doit échouer

Vos étapes `Qualité`, `Quality Gate` et `Scan` sont écrites, mais elles n'ont encore jamais tourné : un `Jenkinsfile` ne s'exécute que lorsqu'il est **poussé**. Comme à l'Atelier 04, le job Jenkins `padel365` construit automatiquement toute branche dont le nom commence par `feature/ci-`.

Vous n'avez **pas encore corrigé** `commons-text` : il est toujours en version `1.9`. C'est voulu : vous allez voir le pipeline **refuser** votre code.

**À faire :** créez votre branche, enregistrez le `Jenkinsfile`, puis poussez.

**Terminal `bootstrap`**

```bash
# Crée votre branche ; son nom commence par feature/ci- : Jenkins la construira
git switch -c feature/ci-secu-<prenom>
# Prépare le Jenkinsfile modifié
git add Jenkinsfile
# Crée le commit
git commit -m "ci(<prenom>): étapes Qualité, Quality Gate et Scan"
# Publie la branche sur GitLab : le webhook prévient Jenkins
git push -u origin feature/ci-secu-<prenom>
```

**À faire :** ouvrez Jenkins (adresse : `echo $JENKINS_URL`), connectez-vous avec votre identifiant Jenkins, cliquez sur le job **`padel365`**, puis sur votre branche **`feature/ci-secu-<prenom>`**. Attendez la fin du build **#1** (2 à 4 minutes), puis ouvrez-le et cliquez sur **Console Output**.

<details class="example" markdown>
<summary><strong>Résultat attendu : le build #1 échoue</strong></summary>

Une **croix rouge** à côté de **#1**. Dans le journal :

![Console Output du build #1 : Quality gate is OK, puis l'étape Scan trouve CVE-2022-42889 (CRITICAL, commons-text 1.9, corrigée en 1.10.0), Publier sautée à cause de l'échec, ERROR: script returned exit code 1, Finished: FAILURE](img/atelier07-jenkins-console-echec.png)

| Ce que vous lisez | Ce que cela veut dire |
| :--- | :--- |
| `(Qualité)`, puis `Quality gate is 'OK'` | le code lui-même est jugé correct par SonarQube : le pipeline continue |
| `(Scan)`, puis `CVE-2022-42889 │ CRITICAL │ … │ 1.9 │ 1.10.0` | **votre** étape de scan a trouvé la faille, la même qu'à l'étape 1 |
| `ERROR: script returned exit code 1` | Trivy a répondu « échec » (`--exit-code 1`) : l'étape `Scan` est **rouge** |
| `Stage "Publier" skipped due to earlier failure(s)` | l'image vulnérable n'est **pas publiée** : c'est exactement le but |
| `Finished: FAILURE` | le build est refusé |

**En résumé :** le code est bon, mais une bibliothèque est vulnérable : le pipeline s'arrête au scan, et l'image n'est **pas publiée**.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

6. À quelle étape le pipeline s'est-il arrêté ? Pourquoi celle-là, et pas `Quality Gate` ?
7. L'image vulnérable a-t-elle été publiée dans le registre ? Quelle ligne du journal le prouve ?

</div>

### Étape 4 : Corriger, puis voir le pipeline réussir

La correction revient à l'équipe de développement : passer `commons-text` de la version `1.9` à la version `1.10.0`, celle que donne la colonne *Fixed Version* du rapport. Elle est fournie, en une commande.

**Terminal `bootstrap`**

```bash
# Monte commons-text en 1.10.0 dans le fichier des dépendances de l'API
sed -i 's#<version>1.9</version>#<version>1.10.0</version>#' api/pom.xml
# Vérifie : la ligne sous commons-text doit indiquer 1.10.0
grep -n -A1 "commons-text" api/pom.xml
```

**À faire :** reconstruisez l'image avec la bibliothèque corrigée, puis relancez le même scan : il doit maintenant renvoyer `0`.

**Terminal `bootstrap`**

```bash
# Reconstruit l'image sous le même nom : Docker remplace l'ancienne
docker build -t $IMAGE api/
# Le même scan qu'à l'étape 1
trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 $IMAGE
# Le code retour : il doit valoir 0
echo $?
```

<details class="tip" markdown>
<summary><strong>Indice : d'autres vulnérabilités restent</strong></summary>

Si elles ne concernent pas `commons-text`, elles ont été publiées depuis la préparation de l'atelier : demandez au formateur. Une exception assumée se consigne dans `.trivyignore`, avec une justification, un responsable et une date de revue.

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

La même commande renvoie maintenant `0` : vous allez le vérifier dans le pipeline.

![Terminal bootstrap : pom.xml passé en 1.10.0, image reconstruite, trivy ne trouve plus rien dans app.jar ; echo $? affiche 0](img/atelier07-scan-apres.png)

</details>

**À faire :** enregistrez la correction et poussez-la sur **la même branche** : Jenkins relance le pipeline tout seul.

**Terminal `bootstrap`**

```bash
# Prépare le pom.xml corrigé
git add api/pom.xml
# Crée le commit
git commit -m "fix(<prenom>): commons-text 1.10.0 (CVE-2022-42889)"
# Publie : Jenkins lance le build #2
git push
```

**À faire :** dans Jenkins, sur votre branche, attendez la fin du build **#2** : un **rond vert**. La page de la branche affiche aussi le verdict de SonarQube : **Quality Gate Passed**.

![Jenkins, page de la branche feature/ci-secu-demo : le bloc SonarQube Quality Gate (Padel365 API, Passed) et la liste des builds, #2 réussi (rond vert) au-dessus de #1 en échec (croix rouge), encadrés en rouge](img/atelier07-jenkins-branche.png)

<details class="example" markdown>
<summary><strong>Résultat attendu : le journal du build #2</strong></summary>

![Console Output du build #2 : Quality gate is OK, étape Scan sans faille (0) pour les images api et web, Publier sautée (branche feature), Finished: SUCCESS](img/atelier07-jenkins-console.png)

| Ce que vous lisez | Ce que cela veut dire |
| :--- | :--- |
| `(Scan)`, puis des `0` pour les images `api` et `web` | plus aucune faille grave : votre correction est bien dans l'image |
| `Stage "Publier" skipped due to when conditional` | normal : sur une branche `feature/…`, l'équipe ne publie pas ; seule `main` publie |
| `Finished: SUCCESS` | toutes vos étapes sont passées |

**En résumé :** plus aucune faille : toutes les étapes passent. `Publier` est sautée par règle : seule la branche `main` publie.

</details>

**À faire :** retrouvez le **rapport SonarQube** que votre étape `Rapport qualité` a rangé avec le build.

1. Sur la page de votre branche, cliquez sur le build **#2**.
2. Dans le cadre **Artefacts du build**, vous trouvez les quatre fichiers du rapport.

    ![Jenkins, page du build #1 de feature/ci-secu-rapport : le cadre Artefacts du build, avec sonar-analyse.txt, sonar-mesures.json, sonar-problemes.json et sonar-verdict.json, encadré en rouge](img/atelier07-jenkins-artefacts.png)

3. Cliquez sur **`sonar-mesures.json`**, puis cochez **Pretty-print** (en haut à gauche) pour le lire plus facilement.

    ![Contenu de sonar-mesures.json, mis en forme : coverage 54.1, bugs 0, vulnerabilities 0 encadrés en rouge, ainsi que code_smells, ncloc 644 et security_hotspots](img/atelier07-jenkins-rapport-mesures.png)

| Fichier | Ce qu'il contient |
| :--- | :--- |
| `sonar-verdict.json` | le verdict du Quality Gate : `"status": "OK"` (passé) ou `"ERROR"` (refusé), puis chaque condition avec sa valeur |
| `sonar-mesures.json` | les chiffres : `coverage` (couverture, en %), `bugs`, `vulnerabilities`, `code_smells` (mauvaises pratiques), `security_hotspots` (points sensibles), `ncloc` (lignes de code) |
| `sonar-problemes.json` | la liste des problèmes ouverts : `"total": 0` s'il n'y en a aucun |
| `sonar-analyse.txt` | la fiche de l'analyse : son numéro et l'adresse de son tableau de bord. Cette adresse (`http://sonarqube:9000/…`) est celle que Jenkins utilise en interne : dans votre navigateur, ouvrez plutôt `echo $SONAR_URL` |

**En résumé :** le verdict, les chiffres et la liste des problèmes de SonarQube sont **gardés avec le build**, dans Jenkins.

Le build de la capture est un build d'essai ; sur votre branche, ces fichiers sont dans le build **#2**, et aussi dans le **#1** : le rapport est rangé avant l'étape `Scan`, donc même quand le build échoue ensuite.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

8. Vous n'avez lancé ni SonarQube ni Trivy à la main pour ces deux builds. Qui l'a fait, et qu'est-ce qui l'a déclenché ?
9. Comparez les lignes `Publier` des builds #1 et #2 : pourquoi l'étape est-elle sautée dans les deux cas, mais pas pour la même raison ?

</div>

---

## Exercice 3 : Inventorier et signer l'image

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le **SBOM** répond en une seconde à « sommes-nous concernés par cette faille ? ».
* On signe une **empreinte** (`sha256:…`), jamais un tag : un tag peut être déplacé vers une autre image.

</div>

### Étape 1 : Générer le SBOM

**Le SBOM, c'est quoi ?** *Software Bill of Materials* : la **liste des ingrédients** de votre image. Chaque bibliothèque et chaque paquet qu'elle contient, avec sa version exacte. Comme l'étiquette d'un produit alimentaire.

**À faire :** générez le SBOM de votre image, puis interrogez-le.

**Terminal `bootstrap`**

```bash
# Génère l'inventaire de l'image au format CycloneDX, dans le fichier sbom.cdx.json
trivy image --format cyclonedx -o sbom.cdx.json $IMAGE
# Vérifie que le fichier existe, et sa taille
ls -lh sbom.cdx.json
# Compte les bibliothèques et paquets inventoriés
grep -c '"type": "library"' sbom.cdx.json
# Cherche commons-text : la ligne suivante donne sa version
grep -A1 '"name": "commons-text"' sbom.cdx.json
```

| Commande | Ce qu'elle fait |
| :--- | :--- |
| `trivy image --format cyclonedx` | le **même outil** que pour le scan, mais au lieu de chercher des failles, il fait la **liste** de tout ce que contient l'image |
| `-o sbom.cdx.json` | écrit cette liste dans un fichier (`-o` : *output*, sortie). **CycloneDX** est un format standard : n'importe quel autre outil sait le lire |
| `ls -lh` | affiche le fichier et sa taille (`-h` : en Ko, Mo, lisible par un humain) |
| `grep -c '"type": "library"'` | **compte** (`-c`) les lignes qui décrivent un composant : c'est le nombre d'ingrédients |
| `grep -A1 '"name": "commons-text"'` | trouve la ligne du composant `commons-text` et affiche aussi **la ligne d'après** (`-A1`), celle de sa version |

**En résumé :** on fabrique la **liste des ingrédients** de l'image, puis on y cherche une bibliothèque et sa version.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Un fichier d'environ 240 Ko, environ 170 composants (le nombre exact dépend de l'image), et `commons-text` en version **`1.10.0`** : la version corrigée à l'exercice 2.

![Terminal bootstrap : SBOM CycloneDX généré dans sbom.cdx.json (236 Ko), 168 composants, commons-text en version 1.10.0](img/atelier07-sbom.png)

</details>

**Envie de voir à quoi il ressemble ?** Ouvrez-le avec `micro sbom.cdx.json`, puis `Ctrl+F` et `commons-text` : vous verrez le bloc complet du composant (`group`, `name`, `version`, licence…). `Ctrl+Q` pour quitter, sans rien modifier.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelle version de `commons-text` le SBOM indique-t-il ? Est-ce la bonne ?
2. Demain, une faille est annoncée dans une bibliothèque appelée `jackson-databind`. Quelle commande lanceriez-vous pour savoir si votre image l'utilise, et en quelle version ?

</div>

### Étape 2 : Publier et signer

**À faire :** publiez l'image et relevez son empreinte.

**Terminal `bootstrap`**

```bash
# Publie l'image ; la dernière ligne donne son empreinte : digest: sha256:…
docker push $IMAGE
```

**À faire :** rangez la référence **par empreinte** de l'image dans la variable `REF` : l'adresse de l'image, `@`, puis l'empreinte copiée (sans le tag).

**Terminal `bootstrap`**

```bash
# Remplacez sha256:… par l'empreinte affichée par docker push
export REF=$REGISTRE/padel365/padel365/api@sha256:…
# Affiche la référence
echo $REF
```

**À faire :** créez votre paire de clés, puis signez l'image et attachez-lui son SBOM.

**Terminal `bootstrap`**

```bash
# Choisissez VOUS-MÊME un mot de passe pour votre clé (ex. Padel365-<prenom>!), écrivez-le, puis Entrée (rien ne s'affiche) ; retenez-le
read -s COSIGN_PASSWORD
# Le rend visible pour cosign, qui ne le redemandera pas
export COSIGN_PASSWORD
# Crée cosign.key (privée, à garder) et cosign.pub (publique, à diffuser)
cosign generate-key-pair
# Configuration sans journal public : rien n'est publié hors de l'usine
cosign signing-config create > sans-journal.json
# Signe l'empreinte de l'image
cosign sign --yes --key cosign.key --signing-config sans-journal.json $REF
# Attache le SBOM, lui aussi signé
cosign attest --yes --key cosign.key --signing-config sans-journal.json --type cyclonedx --predicate sbom.cdx.json $REF
```

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Pourquoi <code>sans-journal.json</code> ?</strong></p>

Par défaut, Cosign inscrit chaque signature dans un journal **public et définitif** (Sigstore). C'est une force pour un logiciel open source, mais une fuite d'information pour un projet interne. Ne versionnez jamais `cosign.key`.

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Votre empreinte `sha256:…` est différente. Gardez `$REF` : c'est elle que vous vérifierez.

![Terminal bootstrap : image publiée, référence par empreinte sha256, clés Cosign créées, image signée et SBOM attaché](img/atelier07-signer.png)

</details>

### Étape 3 : Vérifier

**À faire :** vérifiez la signature de votre image, avec la clé **publique**.

**Terminal `bootstrap`**

```bash
# Vérifie la signature de l'image désignée par son empreinte ($REF), avec la clé publique
cosign verify --key cosign.pub --insecure-ignore-tlog=true $REF
# Code retour : 0 = signature valide
echo $?
```

| Morceau | Ce qu'il fait |
| :--- | :--- |
| `cosign verify` | vérifie qu'une image porte une signature valide |
| `--key cosign.pub` | avec la clé **publique** : elle ne sait que vérifier, tout le monde peut l'avoir |
| `--insecure-ignore-tlog=true` | ne pas chercher la signature dans le journal public de Sigstore : nous ne l'y avons pas mise (`sans-journal.json`). Le mot *insecure* fait peur, mais c'est normal ici |
| `$REF` | l'image désignée par son **empreinte** (`…@sha256:…`), celle que vous avez signée |

**En résumé :** avec la clé **publique**, on vérifie que l'image, désignée par son **empreinte**, porte bien notre signature.

Résultat attendu : `The following checks were performed on each of these signatures`, suivi des détails de la signature, puis `0`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La signature garantit-elle que l'image est sans faille ?
2. Une nouvelle faille touche une bibliothèque. Comment savoir en une minute quelles images de l'entreprise sont concernées ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : jouez l'attaquant</strong></summary>

Que se passe-t-il si quelqu'un remplace votre image ? Fabriquez une **autre** image, publiez-la **sous le même tag** que la vôtre, puis vérifiez à nouveau : une fois par le **tag**, une fois par l'**empreinte d'origine**.

**Terminal `bootstrap`**

```bash
# L'attaquant fabrique une image différente : une simple étiquette suffit à changer l'empreinte
docker build --label attaque=oui -t $IMAGE api/
# … et la publie sous le MÊME tag, à la place de la vôtre
docker push $IMAGE
# Vérification par le TAG ($IMAGE se termine par :secu-<prenom>)
cosign verify --key cosign.pub --insecure-ignore-tlog=true $IMAGE
# Code retour : 10 = pas de signature valide
echo $?
# Vérification par l'EMPREINTE d'origine ($REF)
cosign verify --key cosign.pub --insecure-ignore-tlog=true $REF
# Code retour : 0 = l'image d'origine est toujours signée et intacte
echo $?
```

**Ce qui se passe :** un **tag** (`secu-<prenom>`) n'est qu'une étiquette : l'attaquant l'a décollée de votre image pour la recoller sur la sienne. L'**empreinte** (`sha256:…`), elle, est calculée sur le contenu : elle désigne toujours votre image, et rien d'autre.

**À vous de répondre :** que répond Cosign pour le tag ? Pour l'empreinte d'origine ? Pourquoi ?

**Résultat attendu :** le tag `secu-<prenom>` désigne maintenant l'image de l'attaquant (nouvelle empreinte, non signée) : Cosign la refuse. L'empreinte d'origine reste signée et vérifiable.

![Terminal bootstrap : signature vérifiée par l'empreinte ; après remplacement de l'image derrière le même tag, la vérification par le tag échoue (no signatures found, code 10) et celle par l'empreinte d'origine réussit (code 0)](img/atelier07-verifier-attaque.png)

</details>

### Étape 4 : Nettoyer

**À faire :** la clé privée ne doit pas rester sur `bootstrap`.

**Terminal `bootstrap`**

```bash
# Supprime les clés, le SBOM et la configuration de signature
rm -f cosign.key cosign.pub sbom.cdx.json sans-journal.json
# Oublie les mots de passe du terminal
unset SONAR_TOKEN COSIGN_PASSWORD
```

---

## À retenir

* **Shift-left** : plus un défaut est trouvé tôt, moins il coûte.
* SonarQube juge **votre code** ; Trivy juge **ce que vous embarquez** (bibliothèques, système).
* Un contrôle qui ne renvoie pas d'erreur ne protège pas : `--exit-code 1`, Quality Gate bloquant.
* Le **SBOM** dit de quoi l'image est faite ; la **signature** dit d'où elle vient. Aucun des deux ne remplace l'autre.
* On signe et on déploie une **empreinte**, pas un tag.

Le pipeline ne laisse plus passer une faille connue. Mais une fois l'application en production, personne ne voit si elle répond lentement ou renvoie des erreurs. L'Atelier 08 lui donne des yeux : l'**observabilité**.

---

## Critères de Validation (Checklist)

- [ ] Le projet `padel365-<prenom>` existe dans SonarQube, avec un verdict de Quality Gate.
- [ ] Le premier scan Trivy renvoie `1` et cite `CVE-2022-42889` ; après correction, elle a disparu.
- [ ] Le SBOM contient `commons-text` en version corrigée `1.10.0`.
- [ ] `cosign verify` réussit sur l'empreinte signée (et, si vous avez joué l'attaquant, échoue sur le tag remplacé : `no signatures found`).
- [ ] Votre `Jenkinsfile` contient les étapes `Qualité`, `Quality Gate`, `Rapport qualité` (après `Tests`) et `Scan` (entre `Images` et `Publier`).
- [ ] Les quatre fichiers `sonar-…` du rapport sont dans les **artefacts** de votre build Jenkins.
- [ ] Dans Jenkins, votre branche `feature/ci-secu-<prenom>` montre un build **#1 rouge** (arrêté à `Scan`, faille `commons-text` 1.9), puis un build **#2 vert** après la correction.

---

## Annexe : le `Jenkinsfile` complet, en fin d'atelier

C'est le `Jenkinsfile` de la branche de départ, avec les **quatre étapes que vous avez ajoutées** : `Qualité`, `Quality Gate` et `Rapport qualité` (exercice 1, étape 3), puis `Scan` (exercice 2, étape 2). À utiliser seulement si vous êtes bloqué, ou pour vérifier le vôtre.

| Étape | Ce qu'elle fait | Qui l'a écrite |
| :--- | :--- | :--- |
| `Build` | compile l'API | fournie |
| `Tests` | lance les tests, publie leurs résultats dans Jenkins | fournie |
| `Qualité` | envoie le code à SonarQube | **vous** |
| `Quality Gate` | attend le verdict ; refusé = arrêt | **vous** |
| `Rapport qualité` | range le rapport SonarQube dans les artefacts du build | **vous** |
| `Images` | construit les images `api` et `web` | fournie |
| `Scan` | Trivy sur les deux images ; faille grave = arrêt | **vous** |
| `Publier` | pousse les images dans le registre (branche `main` seulement) | fournie |
| `Déployer (GitOps)` | écrit le nouveau tag dans le dépôt GitOps, Argo CD déploie (branche `main` seulement) | fournie |

**En résumé :** vous avez ajouté les **quatre contrôles** (`Qualité`, `Quality Gate`, `Rapport qualité`, `Scan`) ; le reste du pipeline était fourni.

```groovy
// Pipeline complet de Padel365 (chapitres 5, 7 et 8)
// Credentials Jenkins attendus :
//   registry     (utilisateur + mot de passe)  registre GitLab
//   gitops       (utilisateur + jeton)         écriture sur le dépôt padel365-gitops
//   cosign-key   (fichier secret)              clé privée Cosign
//   cosign-pass  (texte secret)                mot de passe de la clé Cosign
// Serveur SonarQube déclaré dans Jenkins sous le nom « sonar ».
// Adresses de l'usine : variables globales Jenkins PADEL365_REGISTRY_HOST et PADEL365_GITLAB_HOST
// (Administrer Jenkins → System → Propriétés globales) ; à défaut, registry.local et gitlab.local.
pipeline {
  agent { label 'docker' }

  options {
    timeout(time: 30, unit: 'MINUTES')
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }

  environment {
    REGISTRY_HOST = "${env.PADEL365_REGISTRY_HOST ?: 'registry.local'}"
    GITLAB_HOST   = "${env.PADEL365_GITLAB_HOST ?: 'gitlab.local'}"
    // registre GitLab : les images se rangent sous le projet (groupe/projet/image)
    REGISTRY  = "${REGISTRY_HOST}/padel365/padel365"
    TAG       = "${env.GIT_COMMIT.take(8)}"
    IMAGE_API = "${REGISTRY}/api:${TAG}"
    IMAGE_WEB = "${REGISTRY}/web:${TAG}"
  }

  stages {
    stage('Build') {
      steps {
        dir('api') { sh 'mvn -B -DskipTests package' }
      }
    }

    stage('Tests') {
      steps {
        dir('api') { sh 'mvn -B verify' }
      }
      post {
        always { junit 'api/target/surefire-reports/*.xml' }
      }
    }

    stage('Qualité') {
      steps {
        dir('api') {                     // dans le dossier de l'API
          withSonarQubeEnv('sonar') {    // adresse et jeton de SonarQube, configurés dans Jenkins
            sh 'mvn -B org.sonarsource.scanner.maven:sonar-maven-plugin:sonar'   // envoie l'analyse
          }
        }
      }
    }

    stage('Quality Gate') {
      steps {
        timeout(time: 5, unit: 'MINUTES') {          // n'attend pas plus de 5 minutes
          waitForQualityGate abortPipeline: true     // verdict refusé : le pipeline s'arrête
        }
      }
    }

    stage('Rapport qualité') {
      steps {
        withSonarQubeEnv('sonar') {      // mêmes adresse et jeton que l'étape Qualité
          sh '''
            mkdir -p rapports
            curl -sf -u "$SONAR_AUTH_TOKEN:" "$SONAR_HOST_URL/api/qualitygates/project_status?projectKey=padel365-api" -o rapports/sonar-verdict.json
            curl -sf -u "$SONAR_AUTH_TOKEN:" "$SONAR_HOST_URL/api/measures/component?component=padel365-api&metricKeys=coverage,bugs,vulnerabilities,code_smells,security_hotspots,ncloc" -o rapports/sonar-mesures.json
            curl -sf -u "$SONAR_AUTH_TOKEN:" "$SONAR_HOST_URL/api/issues/search?componentKeys=padel365-api&resolved=false&ps=500" -o rapports/sonar-problemes.json
            cp api/target/sonar/report-task.txt rapports/sonar-analyse.txt
          '''
        }
        archiveArtifacts artifacts: 'rapports/*', fingerprint: true   // range les fichiers avec le build
      }
    }

    stage('Images') {
      steps {
        sh 'docker build -t $IMAGE_API api/'
        sh 'docker build -t $IMAGE_WEB web/'
      }
    }

    stage('Scan') {
      steps {
        sh '''
          for img in $IMAGE_API $IMAGE_WEB; do
            trivy image --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 "$img"
          done
        '''
      }
    }

    stage('Publier') {
      when { branch 'main' }
      steps {
        withCredentials([usernamePassword(credentialsId: 'registry',
            usernameVariable: 'U', passwordVariable: 'P')]) {
          // guillemets simples : le secret n'est jamais interpolé par Groovy
          sh 'echo $P | docker login $REGISTRY_HOST -u $U --password-stdin'
          sh 'docker push $IMAGE_API && docker push $IMAGE_WEB'
        }
      }
    }

    stage('Déployer (GitOps)') {
      when { branch 'main' }
      steps {
        withCredentials([usernamePassword(credentialsId: 'gitops',
            usernameVariable: 'U', passwordVariable: 'T')]) {
          sh '''
            rm -rf gitops
            git clone https://$U:$T@$GITLAB_HOST/padel365/gitops.git
            cd gitops
            git config user.name jenkins
            git config user.email ci@padel365.local
            yq -i '.api.image.tag = strenv(TAG) | .web.image.tag = strenv(TAG)' \
              charts/padel365/values-dev.yaml
            git commit -am "deploy: padel365 $TAG"
            git push
          '''
        }
      }
    }
  }

  post {
    always  { sh 'docker logout $REGISTRY_HOST || true' }
    failure { echo "Échec du build ${env.BUILD_NUMBER} : voir les étapes en rouge" }
  }
}
```

Ce fichier a tourné tel quel dans le Jenkins de l'usine le 8 décembre 2026 : build réussi, rapport SonarQube dans les artefacts.


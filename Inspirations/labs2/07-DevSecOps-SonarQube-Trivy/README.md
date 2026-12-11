# Atelier 07 : DevSecOps, qualité et sécurité dans le pipeline

### Objectifs Pédagogiques :
* **Ajouter** l'analyse SonarQube (Quality Gate) et le scan Trivy au pipeline Jenkins, et les voir **bloquer** une image vulnérable.
* **Détecter** une vulnérabilité critique avec Trivy, puis la **corriger**.
* **Inventorier** une image (SBOM) et la **signer** avec Cosign.

> Programme MG7080 : chapitre 8 « DevSecOps » · Objectif 7

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md). Trivy, Cosign et Docker sont prêts sur `bootstrap`.
* **Fournis par le formateur :** votre identifiant GitLab ; votre identifiant et votre mot de passe Jenkins (adresse : `echo $JENKINS_URL`).
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`, `$JENKINS_URL`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `pratique-8.1-depart`. Elle contient une dépendance **volontairement vulnérable**.
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**.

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

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **Tout est donné.** Recopiez chaque bloc à l'endroit indiqué, lancez les commandes, puis lisez ce qu'elles affichent.
* Remplacez partout `<prenom>` par votre prénom en minuscules, sans accent (exemple : `lea`).
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter. Dans CloudShell, collez avec `Ctrl+Maj+V`.

</div>

---

## Étape 0 : Préparer l'environnement

**À faire :** ouvrez un terminal sur `bootstrap`.

**AWS CloudShell**

```bash
# Ouvre une session SSH sur bootstrap
ssh bootstrap
```

**À faire :** récupérez Padel365 dans un dossier dédié à cet atelier, et placez-vous sur la branche de départ.

**Terminal `bootstrap`**

```bash
# Clone Padel365 dans ~/padel365-secu (un dossier à part : vos ateliers précédents ne sont pas touchés)
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365-secu
# Entre dans le dépôt
cd ~/padel365-secu
# Se place sur la branche de départ
git switch pratique-8.1-depart
# Vérifie la bibliothèque piégée de l'atelier : commons-text, puis la version 1.9
grep -n -A1 "commons-text" api/pom.xml
```

Résultat attendu : `68:      <artifactId>commons-text</artifactId>` et `69-      <version>1.9</version>`. Si `git clone` répond « already exists », vous avez déjà commencé : supprimez ce dossier (`rm -rf ~/padel365-secu`) et relancez le bloc.

**À faire :** préparez le nom de votre image et connectez Docker au registre de l'usine.

**Terminal `bootstrap`**

```bash
# Nom complet de votre image
export IMAGE=$REGISTRE/padel365/padel365/api:secu-<prenom>
# Connexion au registre de l'usine
docker login $REGISTRE
```

Si vous vous êtes déjà connecté au registre dans un atelier précédent, Docker répond `Authenticating with existing credentials... Login Succeeded` sans rien demander. Sinon, saisissez votre identifiant GitLab, puis votre **jeton d'accès** comme mot de passe.

<details class="warning" markdown>
<summary><strong>Nouveau terminal ?</strong></summary>

Refaites `cd ~/padel365-secu` et l'`export IMAGE=…`.

</details>

---

## Exercice 1 : Ajouter la qualité et la sécurité au pipeline

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* SonarQube lit le **code source** et le juge par un **Quality Gate** : passé ou refusé.
* Trivy cherche les failles connues dans **tout** ce que contient l'image, bibliothèques comprises.
* Un contrôle n'est utile que s'il **bloque** : une étape en échec arrête le pipeline, et l'image n'est pas publiée.

</div>

### Étape 1 : Ajouter les étapes de contrôle

Sur la branche de départ, les étapes de sécurité ont été retirées du `Jenkinsfile` : vous les remettez, à deux endroits.

**À faire :** ouvrez le `Jenkinsfile` (`micro Jenkinsfile`). Repérez l'étape `stage('Tests')`, puis collez ces deux étapes **juste après elle**, avant `stage('Images')`.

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
```

**À faire :** toujours dans le `Jenkinsfile`, collez cette étape **entre** `stage('Images')` et `stage('Publier')`.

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

| Élément | Ce qu'il fait |
| :--- | :--- |
| `withSonarQubeEnv('sonar')` | fournit l'adresse et le jeton de SonarQube, rangés dans Jenkins : aucun secret dans le `Jenkinsfile` |
| `mvn … sonar-maven-plugin:sonar` | envoie le code et la couverture des tests à SonarQube, qui les analyse |
| `waitForQualityGate abortPipeline: true` | attend le **verdict** de SonarQube (son **Quality Gate** : aucun nouveau bug, aucune faille, code nouveau assez testé…) ; refusé = **le pipeline s'arrête** |
| `trivy image … "$img"` | scanne les deux images construites par l'étape `Images` (l'API, puis le site) |
| `--severity HIGH,CRITICAL --ignore-unfixed` | ne garde que les failles **graves** et **corrigeables** |
| `--exit-code 1` | fait **échouer** la commande s'il reste une faille : l'étape devient rouge, `Publier` n'est jamais atteinte |

**En résumé :** `Qualité` et `Quality Gate` jugent **le code** avant de construire les images ; `Scan` juge **les images** avant de les publier. Chaque contrôle peut arrêter le pipeline.

Enregistrez (`Ctrl+S`), quittez (`Ctrl+Q`), puis vérifiez l'ordre des étapes.

**Terminal `bootstrap`**

```bash
# Liste les étapes du Jenkinsfile, dans l'ordre
grep -n "stage(" Jenkinsfile
```

Résultat attendu, dans cet ordre (vos numéros de ligne peuvent différer) : `Build`, `Tests`, `Qualité`, `Quality Gate`, `Images`, `Scan`, `Publier`, `Déployer (GitOps)`.

### Étape 2 : Pousser : le pipeline doit échouer

Vous n'avez **pas corrigé** `commons-text` : il est toujours en version `1.9`. C'est voulu : vous allez voir le pipeline **refuser** votre code. Comme à l'Atelier 04, le job Jenkins `padel365` construit toute branche dont le nom commence par `feature/ci-`.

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

**À faire :** ouvrez Jenkins (adresse : `echo $JENKINS_URL`), connectez-vous, cliquez sur le job **`padel365`**, puis sur votre branche **`feature/ci-secu-<prenom>`**. Attendez la fin du build **#1** (2 à 4 minutes), ouvrez-le, puis cliquez sur **Console Output**.

<details class="example" markdown>
<summary><strong>Résultat attendu : le build #1 échoue</strong></summary>

Une **croix rouge** à côté de **#1**. Dans le journal :

![Console Output du build #1 : Quality gate is OK, puis l'étape Scan trouve CVE-2022-42889 (CRITICAL, commons-text 1.9, corrigée en 1.10.0), Publier sautée à cause de l'échec, ERROR: script returned exit code 1, Finished: FAILURE](img/atelier07-jenkins-console-echec.png)

| Ce que vous lisez | Ce que cela veut dire |
| :--- | :--- |
| `Quality gate is 'OK'` | SonarQube juge le code correct : le pipeline continue |
| `(Scan)`, puis `CVE-2022-42889 │ CRITICAL │ … │ 1.9 │ 1.10.0` | Trivy a trouvé une faille critique dans une bibliothèque |
| `ERROR: script returned exit code 1` | `--exit-code 1` : l'étape `Scan` est **rouge** |
| `Stage "Publier" skipped due to earlier failure(s)` | l'image vulnérable n'est **pas publiée** : c'est le but |

**En résumé :** le code est bon, mais une bibliothèque est vulnérable : le pipeline s'arrête au scan.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. À quelle étape le pipeline s'est-il arrêté ? Pourquoi pas à `Quality Gate` ?
2. SonarQube a-t-il signalé `commons-text` ? Pourquoi ?
3. L'image vulnérable a-t-elle été publiée ? Quelle ligne du journal le prouve ?

</div>

---

## Exercice 2 : Trouver et corriger la vulnérabilité

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le même scan se lance aussi sur un poste, avant même de pousser.
* Corriger, c'est monter la bibliothèque à la version qui contient le correctif, puis vérifier.

</div>

### Étape 1 : Scanner l'image

**À faire :** construisez l'image de l'API, scannez-la, puis affichez le **code retour** de la commande.

**Terminal `bootstrap`**

```bash
# Construit l'image de l'API
docker build -t $IMAGE api/
# Le même scan que l'étape Scan du pipeline (--scanners vuln : seulement les vulnérabilités)
trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 $IMAGE
# Le code retour de la commande précédente : 0 = rien trouvé, 1 = faille trouvée
echo $?
```

Le premier scan télécharge la base de failles de Trivy (une longue barre de progression) : c'est normal. Le **code retour**, c'est la réponse « oui / non » d'une commande, invisible à l'écran : `echo $?` l'affiche, Jenkins le lit tout seul.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Terminal bootstrap : trivy image trouve CVE-2022-42889, CRITICAL, commons-text 1.9 corrigée en 1.10.0 ; echo $? affiche 1](img/atelier07-scan-avant.png)

| Colonne | Valeur | Ce qu'elle veut dire |
| :--- | :--- | :--- |
| `Library` | `commons-text (app.jar)` | la bibliothèque en cause, trouvée dans le programme de l'API |
| `Vulnerability` | `CVE-2022-42889` | le **numéro mondial** de la faille |
| `Severity` | `CRITICAL` | le niveau le plus haut : un attaquant pourrait faire exécuter ses commandes au serveur |
| `Installed Version` / `Fixed Version` | `1.9` / `1.10.0` | la version présente, et la première version corrigée |

**En résumé :** une seule faille, critique, dans `commons-text` 1.9 ; le système de l'image (Alpine) n'en a aucune. `echo $?` affiche `1`.

</details>

### Étape 2 : Corriger, puis voir le pipeline réussir

**À faire :** montez `commons-text` en `1.10.0`, reconstruisez l'image, puis relancez le même scan : il doit renvoyer `0`.

**Terminal `bootstrap`**

```bash
# Monte commons-text en 1.10.0 dans le fichier des dépendances de l'API
sed -i 's#<version>1.9</version>#<version>1.10.0</version>#' api/pom.xml
# Vérifie : la ligne sous commons-text doit indiquer 1.10.0
grep -n -A1 "commons-text" api/pom.xml
# Reconstruit l'image sous le même nom
docker build -t $IMAGE api/
# Le même scan : plus de faille
trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 $IMAGE
# Le code retour : il doit valoir 0
echo $?
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Terminal bootstrap : pom.xml passé en 1.10.0, image reconstruite, trivy ne trouve plus rien dans app.jar ; echo $? affiche 0](img/atelier07-scan-apres.png)

D'autres failles apparaissent, sans rapport avec `commons-text` ? Elles ont été publiées depuis la préparation de l'atelier : demandez au formateur.

</details>

**À faire :** poussez la correction sur **la même branche** : Jenkins relance le pipeline tout seul.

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

`Stage "Publier" skipped due to when conditional` est normal : sur une branche `feature/…`, l'équipe ne publie pas ; seule `main` publie.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vous n'avez lancé ni SonarQube ni Trivy à la main pour ces deux builds. Qui l'a fait, et qu'est-ce qui l'a déclenché ?
2. Comparez les lignes `Publier` des builds #1 et #2 : pourquoi l'étape est-elle sautée dans les deux cas, mais pas pour la même raison ?

</div>

---

## Exercice 3 : Inventorier et signer l'image

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le **SBOM** répond en une seconde à « sommes-nous concernés par cette faille ? ».
* On signe une **empreinte** (`sha256:…`), jamais un tag : un tag peut être déplacé vers une autre image.

</div>

Les fichiers de cet exercice (SBOM, clés) se rangent dans un dossier à part, hors du dépôt Git : ils ne risquent pas d'être commités.

**Terminal `bootstrap`**

```bash
# Dossier de travail de l'exercice, hors du dépôt
mkdir -p ~/signature && cd ~/signature
```

### Étape 1 : Générer le SBOM

Le **SBOM** (*Software Bill of Materials*) est la **liste des ingrédients** de l'image : chaque bibliothèque et chaque paquet, avec sa version exacte.

**À faire :** générez le SBOM de votre image corrigée, puis interrogez-le.

**Terminal `bootstrap`**

```bash
# Génère l'inventaire de l'image au format standard CycloneDX
trivy image --format cyclonedx -o sbom.cdx.json $IMAGE
# Compte les composants inventoriés
grep -c '"type": "library"' sbom.cdx.json
# Cherche commons-text : la ligne suivante donne sa version
grep -A1 '"name": "commons-text"' sbom.cdx.json
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Environ 170 composants (le nombre exact dépend de l'image), et `commons-text` en version **`1.10.0`** : la version corrigée.

![Terminal bootstrap : SBOM CycloneDX généré dans sbom.cdx.json (236 Ko), 168 composants, commons-text en version 1.10.0](img/atelier07-sbom.png)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Demain, une faille est annoncée dans une bibliothèque appelée `jackson-databind`. Quelle commande lanceriez-vous pour savoir si votre image l'utilise, et en quelle version ?

</div>

### Étape 2 : Publier et signer

**À faire :** publiez l'image, puis rangez sa référence **par empreinte** dans la variable `REF`.

**Terminal `bootstrap`**

```bash
# Publie l'image ; la dernière ligne donne son empreinte : digest: sha256:…
docker push $IMAGE
# Remplacez sha256:… par l'empreinte affichée par docker push
export REF=$REGISTRE/padel365/padel365/api@sha256:…
# Affiche la référence
echo $REF
```

**À faire :** créez votre paire de clés, puis signez l'image et attachez-lui son SBOM.

**Terminal `bootstrap`**

```bash
# Choisissez un mot de passe pour votre clé (ex. Padel365-<prenom>!), tapez-le puis Entrée (rien ne s'affiche)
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

Par défaut, Cosign inscrit chaque signature dans un journal **public et définitif** (Sigstore) : utile pour un logiciel open source, mais une fuite d'information pour un projet interne. D'où `sans-journal.json`.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Votre empreinte `sha256:…` est différente.

![Terminal bootstrap : image publiée, référence par empreinte sha256, clés Cosign créées, image signée et SBOM attaché](img/atelier07-signer.png)

</details>

### Étape 3 : Vérifier

**À faire :** vérifiez la signature de votre image, avec la clé **publique**.

**Terminal `bootstrap`**

```bash
# Vérifie la signature de l'image désignée par son empreinte, avec la clé publique
cosign verify --key cosign.pub --insecure-ignore-tlog=true $REF
# Code retour : 0 = signature valide
echo $?
```

Résultat attendu : `The following checks were performed on each of these signatures`, les détails de la signature, puis `0`. La première ligne, `WARNING: Skipping tlog verification…`, est normale : c'est l'effet de `--insecure-ignore-tlog=true`, puisque la signature n'a pas été inscrite dans le journal public.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La signature garantit-elle que l'image est sans faille ?
2. Pourquoi vérifier l'**empreinte** (`$REF`) plutôt que le tag (`$IMAGE`) ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : jouez l'attaquant</strong></summary>

Fabriquez une **autre** image, publiez-la **sous le même tag** que la vôtre, puis vérifiez à nouveau : une fois par le **tag**, une fois par l'**empreinte d'origine**.

**Terminal `bootstrap`**

```bash
# L'attaquant fabrique une image différente : une simple étiquette suffit à changer l'empreinte
docker build --label attaque=oui -t $IMAGE ~/padel365-secu/api/
# … et la publie sous le MÊME tag, à la place de la vôtre
docker push $IMAGE
# Vérification par le TAG : 10 = pas de signature valide
cosign verify --key cosign.pub --insecure-ignore-tlog=true $IMAGE; echo $?
# Vérification par l'EMPREINTE d'origine : 0 = l'image d'origine est toujours signée et intacte
cosign verify --key cosign.pub --insecure-ignore-tlog=true $REF; echo $?
```

**Ce qui se passe :** un **tag** n'est qu'une étiquette : l'attaquant l'a recollée sur son image. L'**empreinte**, calculée sur le contenu, désigne toujours votre image.

![Terminal bootstrap : signature vérifiée par l'empreinte ; après remplacement de l'image derrière le même tag, la vérification par le tag échoue (no signatures found, code 10) et celle par l'empreinte d'origine réussit (code 0)](img/atelier07-verifier-attaque.png)

</details>

### Étape 4 : Nettoyer

**À faire :** la clé privée ne doit pas rester sur `bootstrap`.

**Terminal `bootstrap`**

```bash
# Supprime le dossier de l'exercice : clés, SBOM, configuration de signature
cd ~ && rm -rf ~/signature
# Oublie le mot de passe de la clé
unset COSIGN_PASSWORD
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

- [ ] Votre `Jenkinsfile` contient `Qualité` et `Quality Gate` (après `Tests`), et `Scan` (entre `Images` et `Publier`).
- [ ] Dans Jenkins, votre branche `feature/ci-secu-<prenom>` montre un build **#1 rouge** (arrêté à `Scan`), puis un build **#2 vert** avec **Quality Gate Passed**.
- [ ] Le scan Trivy renvoie `1` et cite `CVE-2022-42889` avant la correction, `0` après.
- [ ] Le SBOM contient `commons-text` en version `1.10.0`.
- [ ] `cosign verify` réussit sur l'empreinte signée.

---

## Annexe : le `Jenkinsfile` complet, en fin d'atelier

Le `Jenkinsfile` de la branche de départ, avec les trois étapes ajoutées (`Qualité`, `Quality Gate`, `Scan`). Pour comparer avec le vôtre si un build échoue dès le début.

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

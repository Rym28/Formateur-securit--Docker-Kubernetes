# Atelier 04 bis : Intégration continue avec Jenkins, version complète

### Objectifs Pédagogiques :
* **Écrire** un pipeline Jenkins déclaratif (`Jenkinsfile`) versionné avec le code, et **le faire évoluer** étape par étape.
* **Déclencher** automatiquement le pipeline à chaque `git push`, et **lire** son journal, ses étapes et ses résultats de tests.
* **Constater** qu'un test cassé bloque la chaîne, puis la réparer.
* **Construire** l'image Docker de l'API et la **publier** dans le registre de l'usine, avec un tag unique.
* **Comparer** un pipeline Jenkins avec ses équivalents GitHub Actions et GitLab CI.

> Programme MG7080 : chapitre 5 « Intégration continue avec Jenkins et Pipeline as Code » · Objectif 4

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) : AWS CloudShell, puis `ssh bootstrap`. Vous modifiez le code dans le **Terminal `bootstrap`** et suivez le pipeline dans votre **navigateur**.
* **Fournis par le formateur :** votre identifiant et votre mot de passe Jenkins (adresse : `echo $JENKINS_URL`), votre identifiant GitLab.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* **GitLab de l'usine :** l'adresse affichée par `echo $GITLAB_URL` (projet `padel365/padel365`).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `pratique-5.1-depart` (pas de `Jenkinsfile`).
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**.

</div>

---

## Contexte Métier

À l'Atelier 03, l'équipe a déployé Padel365 sur Kubernetes avec Helm. Mais les images déployées sont construites **à la main** sur un poste : la semaine dernière, une image a été poussée sans que les tests aient tourné, et une autre a écrasé le tag d'un collègue. Personne ne sait plus quelle image vient de quel commit.

L'équipe décide que **chaque `git push` déclenche un pipeline Jenkins** qui compile, teste, construit l'image et la publie dans le registre, avec un tag qui désigne le commit. Le pipeline est décrit dans un fichier `Jenkinsfile`, versionné avec le code : c'est le **Pipeline as Code**.

Votre mission : écrire ce pipeline sur votre branche, en partant d'un pipeline minimal, et l'enrichir jusqu'à publier l'image de l'API.

```text
git push ─► GitLab ─(webhook)─► Jenkins ─► Build ─► Tests ─► Image ─► Publier ─► registre de l'usine
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez.
* **C'est vous qui écrivez.** Un tableau vous dit ce qu'il faut obtenir ; les encadrés **« Indice »** vous aident par paliers. Cherchez d'abord. Une commande déjà vue n'est plus donnée : retrouvez-la dans le cours ou avec `--help`.
* Remplacez partout `<prenom>` par votre prénom en minuscules, sans accent (exemple : `lea`).
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter (`Ctrl+C` / `Ctrl+V` pour copier-coller, la souris pour sélectionner). Dans CloudShell, collez avec `Ctrl+Maj+V`.

</div>

---

## Avant de commencer : ce que le formateur a préparé

Dans cet atelier, vous écrivez le **pipeline** (le `Jenkinsfile`) ; vous ne créez pas le **job** Jenkins qui l'exécute. Le formateur l'a préparé avant la session, avec tout ce qu'il faut autour. Vous n'avez rien à refaire : lisez ces écrans pour comprendre ce qui se passe quand vous poussez. Vous pouvez les ouvrir dans Jenkins, mais **ne modifiez rien** : ils servent à tout le groupe.

### 1. Un compte GitLab pour Jenkins, et son jeton

Jenkins doit lire le dépôt `padel365/padel365` et publier des images dans le registre. Le formateur a créé dans GitLab un compte technique, `jenkins-registre`, et lui a donné un **jeton d'accès** avec trois portées : `read_repository` (lire le dépôt), `read_registry` et `write_registry` (lire et publier des images). C'est le même type de jeton que le vôtre (Atelier 00).

### 2. Ce jeton rangé dans Jenkins : le credential `registry`

Dans Jenkins (*Administrer Jenkins* → *Credentials*), le formateur a créé un **credential** nommé `registry`, de type « identifiant + mot de passe » : l'identifiant `jenkins-registre` et son jeton. Jenkins le garde chiffré et ne l'affiche jamais (`******`). Les pipelines ne le citent que par son nom, `registry`.

![Écran du formateur, Jenkins, Administrer Jenkins > Credentials : la ligne du credential registry, encadrée en rouge, avec son mot de passe masqué par des astérisques](img/atelier04-jenkins-credential.png)

### 3. Le job : un nom et un type

*Nouveau Item* (en haut à gauche du tableau de bord) : le formateur a saisi le nom **`padel365`** et choisi le type **Pipeline Multibranches**. Ce type de job crée automatiquement **un sous-job par branche** du dépôt qui contient un `Jenkinsfile` : votre branche `feature/ci-<prenom>` aura donc son propre pipeline, sans que personne n'ait à la déclarer.

![Écran du formateur, Jenkins, Nouveau Item : le nom padel365 et le type Pipeline Multibranches, encadrés en rouge (le message rouge apparaît parce que le job existe déjà ; à sa création, il n'y était pas)](img/atelier04-prep-nouveau-job.png)

### 4. La source : le dépôt GitLab, le credential, et quelles branches construire

Dans la configuration du job (*Configure*), section **Branch Sources** : source **Git**, l'adresse du dépôt `padel365/padel365`, et le credential `registry` pour le lire. Deux comportements : **Discover branches** (trouver les branches) et **Filter by name** avec `feature/ci-*` : seules les branches des stagiaires sont construites, pas `main` ni les branches de départ des ateliers.

![Écran du formateur, configuration du job padel365, Branch Sources : l'adresse du dépôt GitLab, le credential jenkins-registre et le filtre feature/ci-*, encadrés en rouge](img/atelier04-prep-source.png)

### 5. Le pipeline à exécuter : le `Jenkinsfile` de la branche

Section **Build Configuration** : mode **by Jenkinsfile**, chemin `Jenkinsfile`. Jenkins ne contient pas le pipeline : il va le lire **dans chaque branche**, à la racine du dépôt. C'est pour cela que vous allez écrire ce fichier et le pousser.

![Écran du formateur, configuration du job padel365, Build Configuration : Mode by Jenkinsfile et Script Path Jenkinsfile, encadré en rouge](img/atelier04-prep-jenkinsfile.png)

### 6. Le déclencheur, côté Jenkins : un webhook avec un jeton

Section **Scan Pipeline Multibranches Triggers** : **Scan by webhook** est coché, avec le jeton `padel365`. Jenkins accepte qu'on le « réveille » par un appel web, à condition de présenter ce jeton.

![Écran du formateur, configuration du job Jenkins padel365 : section Scan Pipeline Multibranches Triggers, Scan by webhook coché, Trigger token padel365, encadrée en rouge](img/atelier04-webhook-jenkins.png)

### 7. Le déclencheur, côté GitLab : le webhook

Dans GitLab, projet `padel365/padel365` → *Settings* → *Webhooks* : un webhook appelle l'adresse de Jenkins, suivie de `multibranch-webhook-trigger/invoke?token=padel365` (le même jeton), à chaque **push**.

![Écran du formateur, GitLab, Settings > Webhooks du projet padel365 : l'URL du webhook vers Jenkins, encadrée en rouge, avec l'événement Push events](img/atelier04-webhook-gitlab.png)

![Écran du formateur, GitLab, détail du webhook : la case Push events (« A commit or branch is pushed »), encadrée en rouge](img/atelier04-webhook-gitlab-push.png)

### 8. L'adresse du registre, et la machine qui exécute

* Une **variable globale** `PADEL365_REGISTRY_HOST` (*Administrer Jenkins* → *System* → *Variables d'environnement*) donne l'adresse du registre à tous les pipelines : si elle change, on la modifie à un seul endroit.

    ![Écran du formateur, Jenkins, Administrer Jenkins > System, section Variables d'environnement : la variable PADEL365_REGISTRY_HOST et sa valeur, l'adresse du registre de l'usine, encadrées en rouge](img/atelier04-jenkins-variables.png)

* La machine qui exécute les pipelines porte l'**étiquette** `docker` (*Administrer Jenkins* → *Nœuds*) : Java 21, Maven et Docker y sont installés. Votre pipeline la demandera par `agent { label 'docker' }`.

    ![Écran du formateur, Jenkins, configuration du nœud contrôleur : le champ Étiquettes, valeur docker, encadré en rouge](img/atelier04-prep-agents.png)

### En résumé

`git push` → GitLab enregistre le commit → le **webhook** appelle Jenkins avec le jeton → le job **padel365** scanne les branches `feature/ci-*` → il lit le **`Jenkinsfile`** de votre branche → il l'exécute sur l'agent **`docker`**, avec le credential **`registry`** et la variable du registre.

## Étape 0 : Préparer votre branche

**À faire :** ouvrez le terminal `bootstrap`.

**AWS CloudShell**

```bash
# Ouvre un terminal sur bootstrap
ssh bootstrap
```

**À faire :** clonez Padel365, placez-vous sur la branche de départ, puis créez votre branche personnelle.

**Terminal `bootstrap`**

```bash
# Clone le dépôt de l'usine dans ~/padel365-ci
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365-ci
# Se place dans le dépôt
cd ~/padel365-ci
# Bascule sur la branche de départ de l'atelier
git switch pratique-5.1-depart
# Crée votre branche personnelle et s'y place
git switch -c feature/ci-<prenom>
# Liste les fichiers : aucun Jenkinsfile
ls
```

Git ne demande plus rien si vous avez enregistré vos identifiants (Atelier 01, étape 1) ; sinon, saisissez votre identifiant GitLab, puis votre **jeton d'accès** comme mot de passe. Le dépôt n'a pas de `Jenkinsfile` : c'est vous qui allez l'écrire.

---

## Exercice 1 : Un premier pipeline

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un pipeline déclaratif est un fichier texte, à la racine du dépôt, que Jenkins lit à chaque exécution.
* Un **push** sur votre branche suffit à déclencher le pipeline : le formateur a relié GitLab à Jenkins par un **webhook**.

</div>

### Étape 1 : Écrire le pipeline minimal

**À faire :** créez le fichier `Jenkinsfile` à la racine du dépôt et recopiez-y le pipeline ci-dessous.

**Terminal `bootstrap`**

```bash
# Crée et ouvre le fichier Jenkinsfile
micro Jenkinsfile
```

```groovy
pipeline {
  agent { label 'docker' }

  stages {
    stage('Outils') {
      steps {
        echo "Pipeline de <prenom>, branche ${env.BRANCH_NAME}"
        sh 'java -version && mvn -v && docker --version'
      }
    }
  }
}
```

| Mot-clé | Rôle |
| :--- | :--- |
| `pipeline` | Bloc racine d'un pipeline **déclaratif** |
| `agent { label 'docker' }` | La machine qui exécute le pipeline : un **agent** Jenkins portant l'étiquette `docker` (Maven, Java 21 et Docker y sont installés) |
| `stages` / `stage('…')` | Les étapes du pipeline, exécutées **dans l'ordre**, chacune affichée séparément dans Jenkins |
| `steps` | Les commandes d'une étape : `echo` (message), `sh` (commande shell) |

### Étape 2 : Pousser et observer

**À faire :** commitez le `Jenkinsfile` et poussez votre branche sur GitLab.

**Terminal `bootstrap`**

```bash
# Ajoute le Jenkinsfile à la zone de préparation
git add Jenkinsfile
# Crée le commit
git commit -m "ci: pipeline minimal"
# Pousse la branche et la relie à origin
git push -u origin feature/ci-<prenom>
```

**À faire :** ouvrez Jenkins dans votre navigateur (adresse : `echo $JENKINS_URL`) et connectez-vous avec votre identifiant Jenkins. Puis suivez votre build, en quatre clics.

1. Sur le tableau de bord, cliquez sur le job **`padel365`**.

    ![Écran du stagiaire, tableau de bord Jenkins : le job padel365, encadré en rouge](img/atelier04-jenkins-tableau.png)

2. En quelques secondes, votre branche `feature/ci-<prenom>` apparaît dans la liste (les branches barrées sont d'anciennes branches supprimées). Cliquez sur votre branche.

    ![Écran du stagiaire, job padel365 : la liste des branches, feature/ci-testeur encadrée en rouge, avec son build #1 réussi](img/atelier04-jenkins-branches.png)

3. Dans le cadre **Builds**, à gauche, cliquez sur le build **#1** (un rond vert : réussi ; une croix rouge : en échec).

    ![Écran du stagiaire, page de la branche feature/ci-testeur : le build #1, encadré en rouge, dans le cadre Builds](img/atelier04-jenkins-build.png)

4. Cliquez sur **Console Output** : c'est le journal complet du build.

    ![Écran du stagiaire, page du build #1 : le lien Console Output, encadré en rouge, dans le menu de gauche](img/atelier04-jenkins-build-console.png)

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Console Output du build #1 de feature/ci-adam : le message de l'étape Outils, puis les versions de Java, Maven et Docker, et Finished: SUCCESS](img/atelier04-jenkins-console.png)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vous n'avez cliqué sur aucun bouton de lancement. Qu'est-ce qui a déclenché le build ?
2. Quelle valeur a pris `${env.BRANCH_NAME}` dans le journal ? Qui l'a fournie ?
3. Où se trouve le `Jenkinsfile` que Jenkins exécute : sur Jenkins, ou dans votre dépôt ? Quel avantage ?

</div>

---

## Exercice 2 : Compiler et tester à chaque push

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le pipeline rejoue **les mêmes commandes** que sur un poste, mais sur une machine propre et à chaque push : c'est l'**intégration continue**.
* Un test qui échoue **arrête** le pipeline : rien de cassé ne va plus loin.

</div>

### Étape 1 : Ajouter les étapes Build et Tests

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Maven en deux minutes</strong></p>

**Maven** est l'outil qui construit l'API Java : il lit le fichier `api/pom.xml` (la liste des bibliothèques et des réglages), télécharge les bibliothèques, compile, lance les tests et fabrique le fichier livrable, le **JAR** (`api/target/padel365-api.jar`). Tout ce qu'il produit va dans le dossier `api/target/`.

Maven enchaîne toujours les mêmes **phases**, dans le même ordre. Quand on demande une phase, Maven exécute **toutes celles qui la précèdent**, puis elle :

```text
compile  ──►  test  ──►  package  ──►  verify
compiler      lancer      fabriquer     vérifier : tests
le code       les tests   le JAR        et contrôles finaux
```

| Commande | Ce que Maven fait | Où on l'utilise |
| :--- | :--- | :--- |
| `mvn package -DskipTests` | compile, **saute les tests**, fabrique le JAR | étape `Build` : on sait vite si le code compile |
| `mvn verify` | compile, **lance les tests**, fabrique le JAR, vérifie | étape `Tests` : les rapports vont dans `api/target/surefire-reports/` |

L'option `-B` (*batch*) rend le journal lisible dans Jenkins : pas de barre de progression ni de couleurs. C'est le même cycle qu'à l'Atelier 02, où le Dockerfile lançait `mvn package` pendant la construction de l'image.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Les tests : qui les écrit, à quoi servent-ils ?</strong></p>

Les **tests automatiques** sont de petits programmes écrits par les **développeurs**, en même temps que le code de l'application. Ils sont rangés dans le dépôt, dans `api/src/test/`. Chacun vérifie une règle du métier, par exemple : « avec le score 6-4 6-3, c'est l'équipe A qui gagne le match ». Padel365 en compte 13. Un test **réussit** si l'application respecte la règle, il **échoue** sinon.

Votre rôle de DevOps n'est pas d'écrire ces tests : c'est de les **faire tourner automatiquement à chaque push** et de rendre leur résultat visible à toute l'équipe. Si un test échoue, le pipeline s'arrête : aucune image n'est construite avec un code qui ne respecte plus les règles.

</div>

**À faire :** ajoutez ces deux étapes après `Outils`, dans le bloc `stages`.

```groovy
    // Compile et empaquette l'API, sans lancer les tests
    stage('Build') {
      steps {
        dir('api') { sh 'mvn -B package -DskipTests' }
      }
    }
    // Lance les tests, puis publie leurs rapports, même en cas d'échec
    stage('Tests') {
      steps {
        dir('api') { sh 'mvn -B verify' }
      }
      post {
        always { junit 'api/target/surefire-reports/*.xml' }
      }
    }
```

| Élément | Rôle |
| :--- | :--- |
| `dir('api') { … }` | exécute la commande dans le dossier `api` du dépôt |
| `mvn -B package -DskipTests` | compile et empaquette l'API en JAR, **sans** lancer les tests |
| `mvn -B verify` | relance la construction, **avec** les tests |
| `post { always { … } }` | s'exécute à la fin de l'étape, **même si les tests échouent** |
| `junit 'api/target/surefire-reports/*.xml'` | publie les rapports de tests dans Jenkins (page **Tests**) ; le chemin part de la racine du dépôt, car `junit` est hors du bloc `dir('api')` |

**En résumé :** `Build` vérifie que l'API compile, `Tests` vérifie qu'elle fonctionne, et Jenkins garde le résultat des tests, qu'ils passent ou non.

**À faire :** commitez et poussez le `Jenkinsfile` enrichi.

**Terminal `bootstrap`**

```bash
# Commite le fichier modifié
git commit -am "ci: build et tests"
# Pousse : le webhook relance le pipeline
git push
```

Dans Jenkins, suivez le nouveau build : les étapes `Outils`, `Build` et `Tests` s'enchaînent. À la fin, la page du build affiche un lien **Tests** (« Tests (no failures) ») : ouvrez-le.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Page Tests d'un build vert : 13 tests passés, répartis en trois paquets](img/atelier04-jenkins-tests.png)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Combien de tests ont été exécutés ? Dans quelles classes ?
2. Pourquoi `mvn package` est-il lancé avec `-DskipTests` dans l'étape `Build` ?

</div>

### Étape 2 : Casser un test, puis le réparer

Vous allez jouer le **développeur qui se trompe**, pour voir ce que fait le pipeline.

* **Le test visé** s'appelle `victoire_en_deux_sets`. Il vérifie une règle simple : avec le score `6-4 6-3`, l'équipe A a gagné les deux sets, donc **c'est l'équipe A qui gagne le match**.
* **La modification** : vous changez une seule lettre pour que le test attende la victoire de l'équipe **B**. Le test devient faux, comme après une erreur d'inattention. Vous ne touchez pas à l'application, seulement à ce que le test attend.
* **L'objectif** : constater que l'erreur est détectée **toute seule, en quelques minutes**, par le pipeline, sans que personne n'ait relancé les tests à la main ; puis réparer proprement.

<details class="info" markdown>
<summary><strong>Comment ce test fonctionne (à lire avant de modifier)</strong></summary>

Deux fichiers du dépôt sont en jeu :

* **le code de l'application**, `api/src/main/java/fr/padel365/match/Score.java`, qui calcule le vainqueur : il lit le score set par set, compte les sets gagnés par chaque équipe, et la première à 2 sets gagne. Pour `6-4 6-3`, A gagne le premier set (6 > 4), puis le deuxième (6 > 3) : **A gagne** ;
* **le test**, `api/src/test/java/fr/padel365/match/ScoreTest.java`, qui appelle ce calcul et compare sa réponse à ce qu'il attend :

```java
assertThat(Score.lire("6-4 6-3").gagnant()).isEqualTo(Equipe.A);
//          ─── lire le score ───  ─ qui a gagné ? ─  ─ j'attends A ─
```

Pendant l'étape `Tests` du pipeline, `mvn verify` compile les deux fichiers puis lance **JUnit**, l'outil de tests de Java : il exécute chaque test, qui appelle réellement le calcul de `Score.java`, et range les résultats dans `api/target/surefire-reports/` ; Jenkins les affiche dans **Tests**. L'application n'est **pas démarrée** : ni serveur, ni base de données, seul ce petit calcul est appelé. C'est un **test unitaire**, qui dure quelques millisecondes.

Votre modification change seulement **ce que le test attend** (`Equipe.B`). Le calcul, lui, répond toujours A : « attendu B, obtenu A », le test échoue et le build passe au rouge. Dans la réalité, c'est souvent l'inverse (le code est modifié et le calcul devient faux) ; pour le pipeline, l'effet est le même.

</details>

**À faire :** introduisez la régression, vérifiez-la avec `git diff`, puis committez, poussez et observez le pipeline.

**Terminal `bootstrap`**

```bash
# Ouvre le fichier de tests du score dans micro
micro api/src/test/java/fr/padel365/match/ScoreTest.java
```

Dans `micro` : `Ctrl+F`, tapez `6-4 6-3`, puis Entrée. Sur la ligne trouvée, remplacez `Equipe.A` par `Equipe.B` (une seule lettre change). Enregistrez (`Ctrl+S`) et quittez (`Ctrl+Q`).

```bash
# Affiche la modification : une seule ligne, une seule lettre
git diff
```

<details class="example" markdown>
<summary><strong>Résultat attendu de <code>git diff</code></strong></summary>

Une seule ligne change, une seule lettre aussi :

```diff
-        assertThat(Score.lire("6-4 6-3").gagnant()).isEqualTo(Equipe.A);
+        assertThat(Score.lire("6-4 6-3").gagnant()).isEqualTo(Equipe.B);
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : committer et pousser</strong></summary>

Mêmes commandes qu'à l'Atelier 01 ; un message de type `test:` convient.

</details>

Le build passe au **rouge** : l'étape `Tests` échoue et la suite du pipeline n'est pas exécutée. Lisez la cause dans **Tests**.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Page Tests du build rouge : 1 test en échec, victoire_en_deux_sets de fr.padel365.match.ScoreTest, marqué Regression](img/atelier04-jenkins-test-echoue.png)

</details>

**À faire :** annulez le commit fautif **sans le supprimer de l'historique**, puis poussez.

**Terminal `bootstrap`**

```bash
# Crée un nouveau commit qui annule le dernier commit (HEAD), sans ouvrir d'éditeur
git revert --no-edit HEAD
# Affiche les 3 derniers commits : le commit fautif, puis son annulation
git log --oneline -3
# Pousse l'annulation : le webhook relance le pipeline
git push
```

`git revert` n'efface rien : il **ajoute** un commit qui fait l'inverse du commit fautif (ici, `Equipe.B` redevient `Equipe.A`). L'historique garde la trace de l'erreur et de sa correction.

Le build suivant repasse au vert.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Page de la branche feature/ci-adam dans Jenkins : le build rouge #3, puis le build #4 de nouveau vert ; la courbe Test Result Trend montre la régression](img/atelier04-jenkins-branche.png)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qui a prévenu l'équipe de la régression, et combien de temps après le push ?
2. Dans `git log --oneline -3`, le commit fautif a-t-il disparu ? Pourquoi est-ce préférable sur une branche que d'autres ont déjà récupérée ?

</div>

---

## Exercice 3 : Construire et publier l'image

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* L'image publiée est l'**artefact** du pipeline : elle porte un tag unique, qui relie l'image au commit.
* Les secrets (identifiants du registre) restent dans Jenkins : le `Jenkinsfile` ne contient que leur **identifiant**.

</div>

### Étape 1 : Nommer l'image

**À faire :** ajoutez, juste après la ligne `agent`, le bloc `environment` ci-dessous, en remplaçant `<prenom>` par votre prénom. Il est fourni : il donne à l'image un nom unique.

```groovy
  environment {
    REGISTRY_HOST = "${env.PADEL365_REGISTRY_HOST}"
    TAG           = "ci-<prenom>-${env.GIT_COMMIT.take(8)}"
    IMAGE_API     = "${REGISTRY_HOST}/padel365/padel365/api:${TAG}"
  }
```

| Variable | Ce qu'elle contient |
| :--- | :--- |
| `REGISTRY_HOST` | l'adresse du registre de l'usine, réglée dans Jenkins par le formateur |
| `TAG` | `ci-`, votre prénom, puis les 8 premiers caractères du commit, par exemple `ci-lea-3f9c2a1b` |
| `IMAGE_API` | le nom complet de l'image : registre, `padel365/padel365/api`, puis le tag |

Ces trois variables sont utilisables dans toutes les étapes, sous la forme `$IMAGE_API`.

**D'où vient `PADEL365_REGISTRY_HOST` ?** D'une variable globale réglée dans Jenkins par le formateur : voir « Avant de commencer », point 8.

### Étape 2 : Construire l'image

Ajoutez une étape `Image` après `Tests`. Écrivez vous-même la commande : c'est celle de l'[Atelier 02](../02-Conteneurisation-Docker/README.md), avec le nom `$IMAGE_API` et le dossier `api/`.

```groovy
    stage('Image') {
      steps {
        sh '???'
      }
    }
```

<details class="tip" markdown>
<summary><strong>Indice : la commande de construction</strong></summary>

`docker build -t <nom de l'image> <dossier contenant le Dockerfile>`. Avec des guillemets simples, `$IMAGE_API` est remplacée par le shell de l'agent, pas par Jenkins.

</details>

### Étape 3 : Publier l'image

**À faire :** ajoutez l'étape `Publier` après `Image`. Le bloc qui donne accès au registre est fourni : écrivez seulement la commande qui publie l'image.

```groovy
    stage('Publier') {
      steps {
        // Récupère dans Jenkins le credential « registry » : identifiant dans U, mot de passe dans P
        withCredentials([usernamePassword(credentialsId: 'registry',
            usernameVariable: 'U', passwordVariable: 'P')]) {
          // Se connecte au registre ; Jenkins masque le mot de passe dans le journal
          sh 'echo $P | docker login $REGISTRY_HOST -u $U --password-stdin'
          // À ÉCRIRE : publier l'image $IMAGE_API
          sh '???'
        }
      }
    }
```

<details class="tip" markdown>
<summary><strong>Indice : publier une image</strong></summary>

`docker push <nom de l'image>`, comme à l'Atelier 02 (« Pour aller plus loin »).

</details>

**À faire :** ajoutez enfin, après l'accolade qui ferme `stages`, ce bloc final, fourni.

```groovy
  post {
    // En cas de succès : garde le JAR avec le build
    success { archiveArtifacts 'api/target/padel365-api.jar' }
    // Dans tous les cas : se déconnecte du registre
    always  { sh 'docker logout $REGISTRY_HOST' }
  }
```

Le mot de passe du registre n'est jamais écrit dans le `Jenkinsfile` : il reste dans Jenkins, qui le remplace par `****` dans le journal.

**Où est rangé le credential `registry` ?** Dans Jenkins, créé par le formateur : voir « Avant de commencer », points 1 et 2.

**À faire :** commitez et poussez le pipeline complet.

**Terminal `bootstrap`**

```bash
# Commite le Jenkinsfile complet
git commit -am "ci: image et publication"
# Pousse : le pipeline construit et publie l'image
git push
```

### Étape 4 : Vérifier l'image publiée

Dans le journal du build, relevez la ligne `docker push` et le tag publié. **À faire :** récupérez l'image publiée depuis `bootstrap`, comme le fera Kubernetes, et comparez son tag à votre dernier commit.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>D'où vient <code>$REGISTRE</code> ?</strong></p>

Vous changez de machine : jusqu'ici, c'est **Jenkins** qui travaillait ; maintenant, c'est **vous**, dans votre terminal `bootstrap`.

* Dans votre terminal, `$REGISTRE` contient l'adresse du registre de l'usine. Elle est chargée **automatiquement à chaque ouverture du terminal**, depuis le fichier `usine.env` de l'Atelier 00. Vérifiez : `echo $REGISTRE` affiche `registry.…sslip.io`. S'il n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* Dans le `Jenkinsfile`, la même adresse s'appelle `$REGISTRY_HOST` : c'est Jenkins qui la fournit (« Avant de commencer », point 8). Votre terminal ne connaît pas les variables de Jenkins, et Jenkins ne connaît pas celles de votre terminal : chacun a la sienne, avec la même valeur.

</div>

**Terminal `bootstrap`**

```bash
# Se connecte au registre de l'usine (identifiant GitLab + jeton)
docker login $REGISTRE
# Télécharge votre image depuis le registre
docker pull $REGISTRE/padel365/padel365/api:ci-<prenom>-<8 premiers caractères du commit>
# Affiche votre dernier commit : son identifiant complet est sur la ligne « commit »
git log -1
```

`docker login` demande votre identifiant GitLab et votre jeton (portées `read_registry` et `write_registry`) **une seule fois** : Docker les enregistre dans `~/.docker/config.json`. Les fois suivantes, il affiche `Authenticating with existing credentials... Login Succeeded` sans rien demander. Si vous vous êtes déjà connecté au registre dans un atelier précédent, c'est ce que vous verrez dès maintenant.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Comparez la fin du tag de votre image (dans le journal du build, la ligne `ci-<prenom>-…: digest: sha256:…`) avec le début de l'identifiant affiché par `git log -1` (ligne `commit`). Que constatez-vous ? Si une image pose problème en production, comment retrouver le code exact qui l'a produite ?
2. Affichez votre pipeline (`cat Jenkinsfile`) : le mot de passe du registre y apparaît-il ? Quel nom le remplace, et où Jenkins garde-t-il le vrai mot de passe (« Avant de commencer », point 2) ?
3. Sur la page du build, rubrique **Artefacts du build** : quel fichier Jenkins a-t-il conservé ? À quoi peut-il servir ?

</div>

---

## Exercice 4 : Jenkins, GitHub Actions, GitLab CI

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Jenkins n'est pas le seul outil d'intégration continue : GitHub Actions et GitLab CI font la même chose, avec un vocabulaire différent.
* Les notions restent les mêmes : un **fichier** dans le dépôt, un **déclencheur**, une **machine** qui exécute, des **étapes**, des **secrets**.

</div>

Cet exercice se fait **en lisant** : aucune commande à taper. Le même pipeline, réduit à « compiler et tester à chaque push », s'écrit ainsi dans les trois outils.

**À faire :** pour chacun des trois fichiers ci-dessous, repérez trois choses : **quand** il se déclenche, **sur quelle machine** il s'exécute, et **quelle commande** il lance. Le tableau qui suit les fichiers vous aide.

**Jenkins (`Jenkinsfile`)**

```groovy
pipeline {
  agent { label 'docker' }
  stages {
    stage('Tests') {
      steps {
        dir('api') { sh 'mvn -B verify' }
      }
    }
  }
}
```

**GitHub Actions (`.github/workflows/ci.yml`)**

```yaml
on: push
jobs:
  tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 21 }
      - run: mvn -B verify
        working-directory: api
```

**GitLab CI (`.gitlab-ci.yml`)**

```yaml
tests:
  stage: test
  image: maven:3.9-eclipse-temurin-21
  script:
    - cd api && mvn -B verify
```

Lecture des deux nouveaux fichiers, ligne par ligne :

| Ligne | GitHub Actions | GitLab CI |
| :--- | :--- | :--- |
| Quand ? | `on: push` : à chaque push | rien d'écrit : par défaut, à chaque push |
| Sur quelle machine ? | `runs-on: ubuntu-latest` : une machine Linux fournie par GitHub, où `setup-java` installe Java 21 | `image: maven:3.9-eclipse-temurin-21` : un conteneur Docker qui a déjà Maven et Java 21 |
| Quelle commande ? | `run: mvn -B verify`, dans le dossier `api` | `script: cd api && mvn -B verify` |
| Récupérer le code | `uses: actions/checkout@v4` (à écrire) | automatique |

| Notion | Jenkins | GitHub Actions | GitLab CI |
| :--- | :--- | :--- | :--- |
| Fichier du pipeline | `Jenkinsfile` (racine) | `.github/workflows/*.yml` | `.gitlab-ci.yml` (racine) |
| Déclencheur | webhook du dépôt, scan de branches | `on: push`, `on: pull_request`… | push, Merge Request, planification |
| Machine d'exécution | **agent** (`agent { label … }`) | **runner** (`runs-on`) | **runner** (`image:` Docker) |
| Unité de travail | `stage`, exécutées dans l'ordre | `job`, **en parallèle** sauf `needs:` | `job` regroupés par `stage` |
| Condition | `when { branch 'main' }` | `if:` / filtres `branches:` | `rules:` |
| Secrets | Credentials Jenkins (`withCredentials`) | `secrets.NOM` | variables CI/CD masquées |
| Artefact | `archiveArtifacts`, `junit` | `actions/upload-artifact` | `artifacts:` |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans chacun des trois outils, comment s'appelle la **machine** qui exécute le pipeline ?
2. Quel **nom de fichier** porte le pipeline dans GitHub Actions ? Et dans GitLab CI ?
3. Où range-t-on un **secret** (par exemple le mot de passe du registre) dans chacun des trois outils ?

</div>

---

## À retenir

* Le pipeline est du **code** : le `Jenkinsfile` vit dans le dépôt, évolue sur une branche et se relit en Merge Request comme le reste.
* Un **webhook** GitLab déclenche le pipeline à chaque push : compiler et tester ne dépend plus de la mémoire de chacun.
* Les étapes (`stage`) s'enchaînent dans l'ordre ; une étape qui échoue **arrête** la chaîne : un test cassé ne produit pas d'image.
* L'**artefact** publié (image, jar) porte un tag unique qui le relie à son commit.
* Les secrets restent dans Jenkins (`withCredentials`), jamais dans le `Jenkinsfile`.

Chaque push produit désormais une image testée et tracée. Reste un geste manuel en amont : les environnements de recette qui accueillent ces images sont encore montés à la main dans la console AWS, et divergent d'une fois sur l'autre. L'Atelier 05 les décrit en **code** avec OpenTofu et Ansible.

---

## Critères de Validation (Checklist)

- [ ] `Jenkinsfile` est à la racine de votre branche `feature/ci-<prenom>`, avec les étapes `Outils`, `Build`, `Tests`, `Image` et `Publier`.
- [ ] Un `git push` déclenche un build de `feature/ci-<prenom>` dans le job `padel365`, sans clic.
- [ ] Le build avec un test cassé est rouge et s'arrête à l'étape `Tests` ; le build suivant (`git revert`) est vert.
- [ ] La page du dernier build affiche les résultats de tests et le jar archivé.
- [ ] `docker pull $REGISTRE/padel365/padel365/api:ci-<prenom>-<commit>` récupère votre image depuis `bootstrap`.
- [ ] Vous savez situer `agent`, `stage`, `when` et `withCredentials` par rapport à leurs équivalents GitHub Actions et GitLab CI.

---

## Annexe : `Jenkinsfile` complet, en cas de blocage

À n'utiliser que si vous restez bloqué après les indices. Remplacez `<prenom>` par votre prénom (deux endroits).

```groovy
pipeline {
  agent { label 'docker' }

  environment {
    REGISTRY_HOST = "${env.PADEL365_REGISTRY_HOST}"
    TAG           = "ci-<prenom>-${env.GIT_COMMIT.take(8)}"
    IMAGE_API     = "${REGISTRY_HOST}/padel365/padel365/api:${TAG}"
  }

  stages {
    stage('Outils') {
      steps {
        echo "Pipeline de <prenom>, branche ${env.BRANCH_NAME}"
        sh 'java -version && mvn -v && docker --version'
      }
    }
    stage('Build') {
      steps {
        dir('api') { sh 'mvn -B package -DskipTests' }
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
    stage('Image') {
      steps {
        sh 'docker build -t $IMAGE_API api/'
      }
    }
    stage('Publier') {
      steps {
        withCredentials([usernamePassword(credentialsId: 'registry',
            usernameVariable: 'U', passwordVariable: 'P')]) {
          sh 'echo $P | docker login $REGISTRY_HOST -u $U --password-stdin'
          sh 'docker push $IMAGE_API'
        }
      }
    }
  }

  post {
    success { archiveArtifacts 'api/target/padel365-api.jar' }
    always  { sh 'docker logout $REGISTRY_HOST' }
  }
}
```

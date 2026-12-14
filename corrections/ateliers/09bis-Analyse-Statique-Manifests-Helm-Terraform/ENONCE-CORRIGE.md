# Énoncé corrigé — Atelier 09bis : Analyse statique des manifests, du chart Helm et du Terraform (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Scanner** des manifests Kubernetes avec kubesec, Checkov et Trivy, et **comparer** leurs réponses.
* **Analyser** un chart Helm à partir de son rendu, et **repérer** ce que les scanners ne voient pas.
* **Lire** un fichier Terraform, **comparer** avec sa version corrigée et **justifier** une exception.
* **Transformer** un scan en barrière : un code de retour qui arrête le pipeline.
* **Ajouter** l'analyse statique à un pipeline Bitbucket : rouge sur le Terraform d'origine, vert sur la version corrigée.
* **Comparer** avec SonarQube, le serveur d'analyse partagé de la session.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 09</strong></p>

Mêmes objectifs que l'Atelier 09, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00). kubesec, Checkov, Trivy et Helm y sont installés.
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier.
* Dans le pipeline (YAML), remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* **Terraform n'est pas installé, et c'est voulu :** rien n'est créé sur AWS. Les scanners **lisent** les fichiers.
* **Pour l'exercice 4 :** votre identifiant et votre mot de passe SonarQube, remis par le formateur en message privé.
* **Pour l'exercice 5 :** un compte **Bitbucket Cloud** avec un espace de travail et la vérification en deux étapes. Vous partez d'un compte vide ? Suivez d'abord l'Atelier 05, exercice 3 a) (environ 10 minutes). La clé SSH `~/.ssh/bitbucket` de `lab` est recréée ici si elle manque (étape 1 b).

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/09bis-Analyse-Statique-Manifests-Helm-Terraform/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Un collègue de l'Université Horizon a copié un manifest trouvé dans un tutoriel : tout le durcissement était à refaire. Au même moment, un robot a trouvé le port 6443 du serveur quelques minutes après sa création : le pare-feu venait, lui aussi, d'un tutoriel. Ces erreurs étaient **lisibles dans des fichiers**, avant tout déploiement.

| Outil | Ce qu'il lit | Ce qu'il répond |
| :--- | :--- | :--- |
| **kubesec** | les objets qui lancent des pods | une **note** (négative = dangereux) |
| **Checkov** | Kubernetes, Helm, Terraform, Dockerfile… | une liste de règles **PASSED / FAILED** |
| **Trivy** (`trivy config`) | les mêmes formats | des problèmes classés par **gravité** (il a repris les règles de **tfsec**) |
| **SonarQube** (serveur partagé) | le code **et** l'IaC (Kubernetes, Terraform, Dockerfile) | des problèmes suivis dans le temps, sur un tableau de bord |

---

## Étape 0 : Préparer le dossier

**Objectif :** rassembler ce qu'on va scanner : les fichiers de l'atelier, le chart Helm du Campus et le Campus de départ.

**Terminal `lab`**

```bash
# Copie les fichiers de l'atelier dans ~/atelier09
cp -r ~/formation/ateliers/09bis-Analyse-Statique-Manifests-Helm-Terraform/starter ~/atelier09

# Se place dans ce dossier
cd ~/atelier09

# Copie le chart Helm du Campus
cp -r ~/formation/campus-app/campus-chart .

# Copie le Campus de départ (non durci)
cp ~/formation/ateliers/commun/campus-depart.yaml .

# Liste le contenu du dossier
ls
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`analyse-sonar.sh  bitbucket-pipelines.yml  campus-chart  campus-depart.yaml  manifests  ssh-config-bitbucket  terraform  terraform-corrige`.

</div>

---

## Exercice 1 : Scanner les manifests

**a) Objectif :** comparer trois scanners sur le Campus de départ : une note, des règles, des gravités.

**Prédire, puis vérifier :** vous allez comparer trois scanners sur le Campus de départ : une note (kubesec), des règles (Checkov), des gravités (Trivy). **Avant** de lancer, prédisez : quelle note sur 10 kubesec donnera-t-il au backend de départ ? Et quel réglage Checkov signalera-t-il à coup sûr ?

**Terminal `lab`**

```bash
# kubesec : la note de chaque Deployment
kubesec scan campus-depart.yaml | jq -c '.[] | {object, score}' | grep Deployment

# Checkov : scanne le fichier et range le rapport dans checkov.txt (`--framework kubernetes` : les règles de ce format ; `--compact` : sans le code source ; `--quiet` : seulement les échecs)
checkov -f campus-depart.yaml --framework kubernetes --compact --quiet > checkov.txt

# Checkov : le bilan (règles réussies, règles échouées)
grep "Passed checks" checkov.txt

# Checkov : une règle échouée, « conteneurs root » (une ligne par Deployment fautif)
grep "CKV_K8S_23" checkov.txt

# Trivy : le nombre de problèmes graves (HIGH et CRITICAL) (`-q` : sans barre de progression)
trivy config -q --severity HIGH,CRITICAL campus-depart.yaml | grep "^Failures"
```

<details class="success" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
{"object":"Deployment/campus-backend.campus","score":0}
…   (une ligne par Deployment)
Passed checks: 219, Failed checks: 57, Skipped checks: 0
Check: CKV_K8S_23: "Minimize the admission of root containers"
Check: CKV_K8S_23: "Minimize the admission of root containers"
Check: CKV_K8S_23: "Minimize the admission of root containers"
Failures: 9 (HIGH: 9, CRITICAL: 0)
```

Comment lire ces trois scanners :

| Sortie | Outil | Ce qu'elle dit |
| :--- | :--- | :--- |
| `{"object":"Deployment/campus-backend.campus","score":0}` | kubesec | une **note** par objet : des points pour chaque bonne pratique (`runAsNonRoot`, `readOnlyRootFilesystem`…), des points retirés pour chaque risque. `0` = aucune protection |
| `Passed checks: 219, Failed checks: 57` | Checkov | le **bilan** de toutes ses règles : 219 respectées, 57 en échec, sur l'ensemble du fichier |
| `Check: CKV_K8S_23: "Minimize the admission of root containers"` | Checkov | une **règle** en échec, avec son code (`CKV_K8S_23`) et son intitulé : ici, « conteneurs root ». Une ligne par Deployment fautif ; dans `checkov.txt`, chaque ligne est suivie de l'objet et des lignes du fichier en cause |
| `Failures: 9 (HIGH: 9, CRITICAL: 0)` | Trivy | les **mauvais réglages** graves. Pour des fichiers de configuration, Trivy compte des `Failures` (des règles non respectées), là où il comptait des `Total` (des failles) pour une image |

Trois façons de dire la même chose : une note, des règles réussies ou échouées, des gravités.

</details>

**b) Objectif :** vérifier qu'un manifest durci obtient une meilleure note.

Le Campus de départ obtient la note `0`. Comparons avec la version durcie du backend.

**Mission :** prouvez que le manifest durci `manifests/campus-backend-durci.yaml` obtient une **meilleure note** que le départ. Il vous faut deux preuves : le **bloc de sécurité** de son conteneur, et sa **note kubesec**.

**Terminal `lab`** : à vous d'écrire les deux commandes.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le bloc de sécurité contient `allowPrivilegeEscalation` : `grep` avec `-B 4 -A 3` affiche quelques lignes avant et après.
* La note : la même commande `kubesec scan … | jq … | grep Deployment` qu'à l'étape a), sur le fichier durci.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `drop: ["ALL"]`…, puis `"score":14` (le départ avait `0`).

</div>

**c) Objectif :** transformer un scan en **barrière** : seul son code de retour compte (`0` = le pipeline passe, autre chose = il s'arrête). Le rapport est jeté (`> /dev/null`).

kubesec donne une note, Checkov une liste. Mais un pipeline ne lit ni l'une ni l'autre : il lui faut un oui ou un non.

**Terminal `lab`**

```bash
# À compléter : barrière Trivy sur le Campus de départ ; un problème grave doit rendre un code d'erreur
trivy config -q --severity HIGH,CRITICAL --exit-code 1 campus-depart.yaml > /dev/null

# Affiche le code de retour de la commande précédente
echo $?

# Barrière Trivy sur le backend durci
trivy config -q --severity HIGH,CRITICAL --exit-code 1 manifests/campus-backend-durci.yaml > /dev/null

# Affiche le code de retour de la commande précédente
echo $?
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Par convention, `0` veut dire « tout va bien ». Quel code un outil doit-il rendre pour arrêter un pipeline ? La slide « Barrière de sécurité CI/CD » le montre.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`1` pour le départ (refusé), puis `0` pour le backend durci (accepté).

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Checkov signale encore « Image should use digest » sur le fichier durci. Est-ce grave ? Que feriez-vous ?
2. Lequel des trois outils mettriez-vous en barrière dans votre pipeline, et pourquoi ?

</div>

---

## Exercice 2 : Analyser le chart Helm

**a) Objectif :** scanner le **rendu** du chart, c'est-à-dire ce qui sera vraiment déployé.

**Terminal `lab`**

```bash
# À compléter : produit le rendu du chart (les manifests réels) dans rendu.yaml, sans rien installer
helm template campus ./campus-chart -n campus > rendu.yaml

# Compte les objets Kubernetes du rendu
grep -c "^kind:" rendu.yaml

# Trivy : le nombre de problèmes graves du rendu
trivy config -q --severity HIGH,CRITICAL rendu.yaml | grep "^Failures"
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Templates + values = les manifests réellement envoyés au cluster. `helm template` les affiche sans rien installer (cours, « Helm : commandes et cycle de vie d’une release »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`9` objets, puis `Failures: 9 (HIGH: 9, CRITICAL: 0)`.

`grep -c "^kind:"` compte les lignes qui commencent par `kind:` : chaque objet Kubernetes en a une (`kind: Deployment`, `kind: Service`…). Le chart produit donc 9 objets, et ce sont ces 9 objets réels que Trivy a analysés : le chart reprend les mêmes mauvais réglages que le Campus de départ.

</div>

**b) Objectif :** prouver que « aucune alerte » ne veut pas dire « aucun problème » : chercher un secret dans le chart.

Trivy ne cherche ici que des erreurs de configuration. Mais un chart contient aussi des valeurs : un mot de passe a-t-il pu s'y glisser ?

**Enquête :** le chart Helm du Campus cache un **mot de passe en clair**. Trivy sait chercher des secrets : le trouvera-t-il ? **Prédisez**, puis lancez Trivy. Ensuite, trouvez le mot de passe **vous-même**.

**Terminal `lab`**

```bash
# Trivy cherche des secrets dans le chart (`--scanners secret` : ne cherche que les secrets oubliés)
trivy fs -q --scanners secret ./campus-chart
```

Puis votre recherche à vous, dans le fichier des valeurs du chart : à vous d'écrire la commande.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les valeurs d'un chart sont dans `./campus-chart/values.yaml` (cours, « Structure d'un chart Helm »).
* Cherchez le mot `password`, sans tenir compte des majuscules (`grep -n -i`).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

Trivy n'affiche **rien**, mais `grep` trouve `password: campus_secure_password`. Les scanners repèrent les clés au format connu (AWS, GitHub…), pas un mot de passe ordinaire.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Ce mot de passe est dans Git depuis la création du chart. Que faut-il faire, dans l'ordre ?
2. Comment passer le mot de passe au déploiement sans l'écrire dans `values.yaml` ? (indice : `--set`, variable Bitbucket sécurisée)

</div>

---

## Exercice 3 : Lire et corriger le Terraform de l'hébergement

**a) Objectif :** repérer à la lecture, **avant** tout scan, ce qui choque dans le Terraform : **ports ouverts**, **disques non chiffrés**, **accès publics**. Quatre blocs : le pare-feu, le rôle IAM, la machine, le bucket des sauvegardes.

**Terminal `lab`**

```bash
# Affiche le fichier avec les numéros de ligne (Espace pour avancer, q pour quitter) (`-N` : numéros de ligne)
less -N terraform/main.tf

# Trivy : le nombre de problèmes graves
trivy config -q --severity HIGH,CRITICAL terraform/ | grep "^Failures"

# Trivy : la liste des règles AWS en échec
trivy config -q --severity HIGH,CRITICAL terraform/ | grep "^AWS"
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`Failures: 10 (HIGH: 9, CRITICAL: 1)`, puis la liste des règles, dont `AWS-0104` (sortie vers Internet).

Chaque ligne de la liste se lit ainsi : `AWS-0086 (HIGH): Public access block does not block public ACLs` = le **code** de la règle (à chercher dans la documentation de Trivy, avec sa correction), sa **gravité**, puis ce qui ne va pas. Rapprochez chaque règle du bloc Terraform que vous avez repéré à la lecture : pare-feu, disque, stockage, accès.

</div>

**b) Objectif :** comparer le Terraform corrigé avec l'original, puis le faire passer par la barrière.

Trivy confirme ce que la lecture avait repéré. Une version corrigée vous attend : voyons ce qui change, puis si elle passe la barrière.

**Prédire, puis vérifier :** **avant** de faire passer la version corrigée par la barrière, prédisez : rendra-t-elle `0` ou `1` ? Une règle reste-t-elle en faute ? Puis comparez-la avec la version d'origine et faites-la passer par la barrière.

**Terminal `lab`**

```bash
# Ce qui a changé, ligne à ligne
diff terraform/main.tf terraform-corrige/main.tf

# Le fichier ajouté : adresse de l'équipe, clé de chiffrement, historique des sauvegardes
cat terraform-corrige/complements.tf

# Barrière Trivy sur la version corrigée
trivy config -q --severity HIGH,CRITICAL --exit-code 1 terraform-corrige/ > /dev/null

# Affiche le code de retour de la commande précédente
echo $?
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0` : la version corrigée passe la barrière.

</div>

| Correction | Le risque évité |
| :--- | :--- |
| SSH ouvert à `var.ip_admin` seulement ; 6443 et 10250 fermés | un robot trouve l'API ou le kubelet en quelques minutes |
| `encrypted = true` | un snapshot du disque partagé par erreur se lit tel quel |
| `http_tokens = "required"`, `hop_limit = 1` (IMDSv2) | une faille SSRF ou un pod volent les identifiants AWS de la machine |
| accès public bloqué, ACL `public-read` supprimée | les sauvegardes de la base sont publiques |
| `#trivy:ignore:AWS-0104` + raison + date | la sortie vers Internet est **acceptée par écrit**, pour cette règle et à cet endroit seulement |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sur vos serveurs k3s, même sans Terraform : quels ports répondent depuis Internet ? Les disques sont-ils chiffrés ? Qui lit les sauvegardes ?
2. Pourquoi un `.trivyignore` global ou `--exit-code 0` sont-ils de mauvaises façons d'ignorer une règle ?

</div>

---

## Exercice 4 : Comparer avec SonarQube

SonarQube tourne sur l'**usine partagée** de la session, comme un serveur d'entreprise : chacun y envoie son analyse et retrouve son projet sur un tableau de bord.

**a) Objectif :** obtenir votre **jeton** SonarQube personnel, dans le navigateur de votre PC.

**Navigateur (PC)**

1. Ouvrez <https://sonar.3-228-71-236.sslip.io> et connectez-vous avec votre identifiant (votre prénom) et le mot de passe reçu.
2. En haut à droite : votre avatar → **My Account** → onglet **Security**.
3. **Generate Tokens** : nom `atelier09`, type **Global Analysis Token**, expiration **30 days** → **Generate**.
4. Copiez le jeton (`sqa_…`). Il ne s'affichera plus : ne le collez nulle part ailleurs que dans la commande suivante.

**b) Objectif :** envoyer le dossier (manifests, chart, Terraform) à SonarQube, sans jamais afficher le jeton.

Vous avez votre jeton. Il ouvre votre compte SonarQube : il ne doit apparaître ni à l'écran, ni dans l'historique du terminal.

**Terminal `lab`**

```bash
# Saisit le jeton sans l'afficher : collez-le, puis Entrée
read -rs SONAR_TOKEN

# Le rend lisible par le script
export SONAR_TOKEN

# Affiche le script d'analyse (il lance sonar-scanner dans un conteneur)
cat analyse-sonar.sh

# Lance l'analyse (remplacez <prenom> par votre identifiant SonarQube)
bash analyse-sonar.sh <prenom>
```

Ce que fait `analyse-sonar.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| Vérifications | votre prénom (nom du projet) et le jeton `SONAR_TOKEN`, saisi avec `read -rs` | le jeton n'est ni affiché, ni dans l'historique, ni dans un fichier |
| Analyse | `docker run sonarsource/sonar-scanner-cli` sur le dossier courant | rien à installer sur `lab` |
| Projet | `campus-iac-<prenom>`, scripts `.sh` exclus | un projet par stagiaire |
| Résultat | n'affiche que `ANALYSIS SUCCESSFUL` ou les erreurs, puis l'adresse du tableau de bord | le détail se lit dans SonarQube |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`ANALYSIS SUCCESSFUL`, puis `EXECUTION SUCCESS` et l'adresse de votre tableau de bord.

</div>

**c) Objectif :** comparer, dans le navigateur, ce que SonarQube a trouvé avec Checkov et Trivy.

L'analyse est terminée. Ouvrez l'adresse affichée : on compare ce que SonarQube a vu avec ce que Checkov et Trivy avaient trouvé.

**Navigateur (PC)**

1. Ouvrez l'adresse affichée, puis l'onglet **Issues** : environ **33 problèmes**.
2. À gauche, filtrez **Software Quality → Security** (environ 20 problèmes).
3. Toujours à gauche, ouvrez **Directory** et comparez `campus-depart.yaml`, `terraform` et `terraform-corrige`.

<details class="success" markdown>
<summary><strong>Résultat attendu (mesuré)</strong></summary>

| Fichier | Ce que SonarQube signale |
| :--- | :--- |
| `campus-depart.yaml` | jeton de compte de service monté sans RBAC (×3), limites et réservations de mémoire, de CPU et de stockage absentes |
| `terraform/` | SSH ouvert à tout Internet (S6321), accès public au bucket non bloqué (S6281), bucket sans HTTPS obligatoire, journalisation désactivée, accès réseau public |
| `terraform-corrige/` | **encore 3 problèmes**, alors que la barrière Trivy y renvoyait `0` |

SonarQube **ne signale pas** le conteneur en root ni `allowPrivilegeEscalation` : Trivy et Checkov, si.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Citez un problème trouvé par SonarQube **et** par Trivy, puis un problème trouvé par un seul des deux. Que concluez-vous sur le choix d'un seul outil ?
2. Qu'apporte un serveur partagé (historique, tableau de bord, *Quality Gate*) par rapport à un scan lancé à la main ?

</div>

---

## Exercice 5 : Un pipeline pour l'infrastructure : les scans deviennent une barrière

Jusqu'ici, vous avez lancé ces scans **à la main**. À l'Atelier 05, votre pipeline scannait l'**image** à chaque push. Celui-ci scanne ce qui décrit l'**infrastructure** : manifests et Terraform. D'abord rouge, puis vert.

```text
 vous ──git push──► Bitbucket ──► pipeline : trivy config manifests/ ──► trivy config terraform/
                                   (sur les machines de Bitbucket)        un échec = pipeline rouge
```

### Étape 1 : Créer le dépôt

**a) Objectif :** préparer un dépôt Bitbucket avec Pipelines activé.

**Navigateur (Bitbucket)**

1. **+ Create** (en haut) → **Repository**. Project : choisissez `campus` dans la liste ; s'il n'existe pas, tapez `campus` pour le créer.
2. Repository name : `campus-iac`. Laissez **Private repository** coché.
3. Include a README : **No** ; Include .gitignore : **No** ; Default branch name : `main`. Attention : Bitbucket propose **Yes** par défaut pour les deux. Cliquez sur **Create repository**.

    ![Formulaire Create a new repository : projet campus, dépôt campus-iac privé, sans README ni .gitignore, branche main](images/atelier09-01-depot-formulaire.png)

4. **Repository settings** → **Pipelines** → **Settings** : activez **Enable Pipelines** (si Bitbucket demande le code de votre application de vérification en deux étapes, saisissez-le). L'interrupteur passe au vert.

    ![Réglages Pipelines du dépôt campus-iac : Enable Pipelines activé](images/atelier09-02-pipelines-active.png)

**b) Objectif :** vérifier que la clé SSH de l'Atelier 05 ouvre bien Bitbucket.

Le dépôt Bitbucket est prêt. Pour y pousser depuis `lab`, Bitbucket doit reconnaître votre clé SSH.

**Terminal `lab`**

```bash
# Teste la connexion SSH à Bitbucket (répondez yes si on vous le demande)
ssh -T git@ssh.bitbucket.org
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`authenticated via ssh key.` et `You can use git to connect to Bitbucket.`

</div>

![Terminal lab : ssh -T git@ssh.bitbucket.org répond authenticated via ssh key](images/atelier09-03-ssh-test.png)

<details class="tip" markdown>
<summary><strong>La connexion est refusée : recréer la clé</strong></summary>

**Terminal `lab`**

```bash
# Crée une paire de clés réservée à Bitbucket (`-t ed25519` : le type de clé, `-N ""` : sans phrase secrète, `-C` : une étiquette, `-f` : le fichier)
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket

# Indique à SSH d'utiliser cette clé pour ssh.bitbucket.org
cat ~/atelier09/ssh-config-bitbucket >> ~/.ssh/config
chmod 600 ~/.ssh/config

# Affiche la clé publique, à copier
cat ~/.ssh/bitbucket.pub
```

Dans Bitbucket : roue dentée → **Personal Bitbucket settings** → **SSH keys** → **Add key**, nom `lab-formation`, collez la clé, validez.

</details>

### Étape 2 : Pousser : le pipeline est rouge

**c) Objectif :** préparer le dépôt : le manifest durci, le Terraform **d'origine**, et le pipeline à compléter. Remplacez `<prenom>`.

Le pipeline reprend la barrière de l'exercice 1. Quatre valeurs sont à écrire :

**Terminal `lab`**

```bash
# Crée le dossier du dépôt et s'y place
mkdir ~/campus-iac
cd ~/campus-iac

# Copie le manifest durci, le Terraform d'origine et le pipeline
cp -r ~/atelier09/manifests ~/atelier09/terraform .
cp ~/atelier09/bitbucket-pipelines.yml .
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
| `--exit-code ???` (deux fois) | le code qui rend le step **rouge** quand Trivy trouve un problème |
| `--severity ???` (seconde commande) | les mêmes niveaux de gravité que la première commande |
| le dernier `???` | le dossier du Terraform de l'hébergement, avec sa barre finale |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 09 : le pipeline de l'infrastructure.
# Il tourne sur les machines de Bitbucket (runner « cloud »), dans un conteneur Trivy :
# rien à installer, et aucun accès à votre cluster.
image: aquasec/trivy:0.76.2      # la même version que sur lab : mêmes règles, mêmes résultats

pipelines:
  default:                       # à chaque push, sur toutes les branches
    - step:
        name: "Analyse statique (trivy config)"
        script:
          # Manifests Kubernetes : un problème HIGH ou CRITICAL = code de retour 1 = step rouge
          - trivy config --severity HIGH,CRITICAL --exit-code 1 manifests/
          # Terraform de l'hébergement : même seuil
          - trivy config --severity HIGH,CRITICAL --exit-code 1 terraform/
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Affiche les deux lignes trivy : relisez vos quatre valeurs
grep -n "trivy config --" bitbucket-pipelines.yml

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' bitbucket-pipelines.yml

# Crée le dépôt Git, avec main comme branche, et indique votre nom pour les commits
git init -b main
git config user.name "<prenom>"
git config user.email "<prenom>@example.com"

# Ajoute tous les fichiers, puis crée le premier commit
git add .
git commit -m "Analyse statique : manifests et Terraform"
```

![Terminal lab : les deux lignes trivy config complétées (HIGH,CRITICAL, exit-code 1, manifests/ et terraform/), grep -c '???' affiche 0, puis git init et le premier commit](images/atelier09-08-pipeline-complete.png)


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un pipeline exécute les mêmes commandes que vous à la main : relisez votre barrière de l'exercice 1.
* Le YAML est sensible à l'indentation : ne déplacez pas les tirets `-` de `script:`.
* Bitbucket refuse un fichier mal formé dès le push : la page **Pipelines** affiche alors l'erreur et sa ligne.

</details>

**d) Objectif :** pousser le dépôt : le pipeline démarre seul. Remplacez `<espace>` par le nom de votre workspace.

Le dossier est prêt et le pipeline complété. Bitbucket lance le pipeline à chaque push : il suffit de pousser.

**Terminal `lab`**

```bash
# Déclare le dépôt Bitbucket comme destination « origin »
git remote add origin git@ssh.bitbucket.org:<espace>/campus-iac.git

# Pousse la branche main
git push -u origin main
```

![Terminal lab : commit, git remote add, puis git push -u origin main : new branch main -> main](images/atelier09-04-premier-push.png)

**Navigateur (Bitbucket, dépôt `campus-iac`)** : ouvrez **Pipelines**. Le pipeline **#1** démarre seul, puis devient **rouge** (moins d'une minute : Trivy n'a rien à compiler). Cliquez dessus et lisez le journal.

<details class="success" markdown>
<summary><strong>Résultat attendu : le pipeline #1 est rouge</strong></summary>

* La première commande (`manifests/`) passe : le backend durci n'a aucun problème grave.
* La seconde (`terraform/`) affiche `Failures: 10 (HIGH: 9, CRITICAL: 1)`, les mêmes règles qu'à l'exercice 3 (dont `AWS-0104`), puis `exit status 1`.
* Le step est rouge : rien de ce qui suivrait (déploiement, publication) ne serait lancé.

![Pipeline #1 en rouge : trivy config manifests/ en vert, trivy config terraform/ en rouge, main.tf 10 problèmes, Failures: 10 (HIGH: 9, CRITICAL: 1)](images/atelier09-05-pipeline1-rouge.png)

![Page du pipeline #1, cinq repères : en-tête, commande manifests/ réussie, commande terraform/ en échec, tableau Report Summary, téléchargement du journal](images/atelier09-09-lire-le-pipeline.png)

Comme à l'Atelier 05, on lit la page de haut en bas :

* **1** : le pipeline : rouge, déclenché par votre commit sur `main`, en quelques secondes.
* **2** : `manifests/` a une coche verte : code retour `0`, aucun problème grave dans le manifest durci.
* **3** : `terraform/` a une croix rouge : code retour `1`, c'est ici que le pipeline s'arrête. La ligne est dépliée.
* **4** : le tableau `Report Summary` : `main.tf`, 10 problèmes. Faites défiler le journal pour lire chaque règle (`AWS-0104`…).
* **5** : téléchargez le journal complet, par exemple pour le joindre au ticket de l'équipe infrastructure.

</details>

### Étape 3 : Corriger : le pipeline est vert

**e) Objectif :** corriger le Terraform (version de l'exercice 3), pousser, et voir le pipeline passer au vert.

Le pipeline #1 est rouge : la barrière a arrêté le Terraform d'origine, c'est voulu. Comme pour un vrai correctif, on corrige, puis on repousse.

**Terminal `lab`**

```bash
# Remplace le Terraform par la version corrigée (main.tf et complements.tf)
cp ~/atelier09/terraform-corrige/*.tf terraform/

# Affiche ce qui va être enregistré (`--short` : une ligne par fichier (`M` modifié, `??` nouveau))
git status --short

# Enregistre la correction et la pousse : le pipeline #2 démarre
git add terraform/
git commit -m "fix: Terraform corrige, une exception justifiee et datee"
git push
```

![Terminal lab : git status montre main.tf modifié et complements.tf ajouté, puis git push](images/atelier09-06-push-corrige.png)

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

dans **Pipelines**, le **#2** est **vert**. Son journal montre les deux commandes terminées sans échec.

![Pipeline #2 en vert : les deux commandes trivy config terminées avec une coche verte](images/atelier09-07-pipeline2-vert.png)

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qu'est-ce qui a rendu le pipeline rouge : le rapport de Trivy, ou son code de retour ?
2. Ajoutez par la pensée `trivy config --exit-code 1 campus-chart/` au pipeline : il redevient rouge (exercice 2). Corriger le chart, ou écrire une exception datée ?
3. Un manifest appliqué à la main avec `kubectl` passe-t-il par cette barrière ? Quel contrôle, vu à l'Atelier 08, l'arrêterait ?

</div>

À l'Atelier 13, le même principe devient une **chaîne DevSecOps complète** : secrets, Dockerfiles, configurations, image, code (SonarQube), signature (Cosign), jusqu'au déploiement en production.

---

## À retenir

* Manifests, charts et Terraform se **scannent comme du code**, avant le déploiement.
* On scanne le **rendu** d'un chart. Les scanners ne trouvent pas tout (mot de passe banal, ports ouverts « voulus »).
* Une barrière ne vaut que par son **code de retour**. Une exception vise **une règle, à un endroit**, avec une raison et une date.
* Un pipeline lance ces mêmes scans **automatiquement à chaque push**, pour l'image (Atelier 05) comme pour l'infrastructure : rouge, rien ne passe.

---

## Critères de Validation (Checklist)

- [ ] Vous avez comparé les réponses des trois outils sur le Campus de départ.
- [ ] La barrière Trivy renvoie `1` sur le départ et `0` sur le backend durci.
- [ ] Vous avez trouvé le mot de passe du chart, que les scanners n'ont pas vu.
- [ ] La barrière renvoie `0` sur le Terraform corrigé, avec **une** exception justifiée.
- [ ] Votre projet `campus-iac-<prenom>` apparaît dans SonarQube, avec des problèmes IaC.
- [ ] Dans Bitbucket, le pipeline **#1** de `campus-iac` est rouge et le **#2** est vert.

---

## Nettoyage

**Objectif :** remettre la machine propre, en gardant la clé SSH `~/.ssh/bitbucket` (elle peut resservir ; l'Atelier 13 la recrée si elle manque).

**Terminal `lab`**

```bash
# Revient au dossier personnel
cd ~

# Supprime le dossier de l'atelier et la copie locale du dépôt (il reste dans Bitbucket) (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
rm -rf ~/atelier09 ~/campus-iac

# Oublie le jeton SonarQube
unset SONAR_TOKEN
```

Le jeton expire seul après 30 jours ; vous pouvez aussi le révoquer dans **My Account → Security**.

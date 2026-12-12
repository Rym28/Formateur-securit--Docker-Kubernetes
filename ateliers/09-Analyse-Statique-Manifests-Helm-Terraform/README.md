# Atelier 09 : Analyse statique des manifests, du chart Helm et du Terraform

### Objectifs Pédagogiques :
* **Scanner** des manifests Kubernetes avec kubesec, Checkov et Trivy, et **comparer** leurs réponses.
* **Analyser** un chart Helm à partir de son rendu, et **repérer** ce que les scanners ne voient pas.
* **Lire** un fichier Terraform, **comparer** avec sa version corrigée et **justifier** une exception.
* **Transformer** un scan en barrière : un code de retour qui arrête le pipeline.
* **Comparer** avec SonarQube, le serveur d'analyse partagé de la session.

> **Programme Dawan CYB102776-F, module 4** « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · Durée : 70 min
>
> Points traités : scans de configuration (manifests, charts Helm, YAML) · outils d'analyse statique Kubernetes / IaC (Kubernetes, Terraform), dont SonarQube.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00). kubesec, Checkov, Trivy et Helm y sont installés.
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* **Terraform n'est pas installé, et c'est voulu :** rien n'est créé sur AWS. Les scanners **lisent** les fichiers.
* **Pour l'exercice 4 :** votre identifiant et votre mot de passe SonarQube, remis par le formateur en message privé.

</div>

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

## Étape 0 : Préparer le dossier (2 min)

**Résumé :** vous copiez les fichiers de l'atelier, le chart Helm du Campus et le Campus de départ.

**Terminal `lab`**

```bash
# Copie les fichiers de l'atelier dans ~/atelier09
cp -r ~/formation/ateliers/09-Analyse-Statique-Manifests-Helm-Terraform/starter ~/atelier09

# Se place dans ce dossier
cd ~/atelier09

# Copie le chart Helm du Campus
cp -r ~/formation/campus-app/campus-chart .

# Copie le Campus de départ (non durci)
cp ~/formation/ateliers/commun/campus-depart.yaml .

# Liste le contenu du dossier
ls
```

Résultat attendu : `analyse-sonar.sh  campus-chart  campus-depart.yaml  manifests  terraform  terraform-corrige`.

---

## Exercice 1 : Scanner les manifests (20 min)

**Résumé :** vous scannez le Campus de départ avec les trois outils : une note (kubesec), des règles (Checkov), des gravités (Trivy).

**Terminal `lab`**

```bash
# kubesec : la note de chaque Deployment
kubesec scan campus-depart.yaml | jq -c '.[] | {object, score}' | grep Deployment

# Checkov : scanne le fichier et range le rapport dans checkov.txt
checkov -f campus-depart.yaml --framework kubernetes --compact --quiet > checkov.txt

# Checkov : le bilan (règles réussies, règles échouées)
grep "Passed checks" checkov.txt

# Checkov : une règle échouée, « conteneurs root » (une ligne par Deployment fautif)
grep "CKV_K8S_23" checkov.txt

# Trivy : le nombre de problèmes graves (HIGH et CRITICAL)
trivy config -q --severity HIGH,CRITICAL campus-depart.yaml | grep "^Failures"
```

<details class="example" markdown>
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

</details>

**Résumé :** vous regardez le réglage de sécurité du backend durci, puis sa note kubesec.

**Terminal `lab`**

```bash
# Le bloc de sécurité du conteneur backend durci
grep -B 4 -A 3 "allowPrivilegeEscalation" manifests/campus-backend-durci.yaml

# Sa note kubesec
kubesec scan manifests/campus-backend-durci.yaml | jq -c '.[] | {object, score}' | grep Deployment
```

Résultat attendu : `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `drop: ["ALL"]`…, puis `"score":14` (le départ avait `0`).

**Résumé :** un scan devient une **barrière** grâce à son code de retour : `0` = le pipeline passe, `1` = il s'arrête. Le rapport est jeté (`> /dev/null`) : seul le code compte.

**Terminal `lab`**

```bash
# Barrière Trivy sur le Campus de départ
trivy config -q --severity HIGH,CRITICAL --exit-code 1 campus-depart.yaml > /dev/null

# Affiche le code de retour de la commande précédente
echo $?

# Barrière Trivy sur le backend durci
trivy config -q --severity HIGH,CRITICAL --exit-code 1 manifests/campus-backend-durci.yaml > /dev/null

# Affiche le code de retour de la commande précédente
echo $?
```

Résultat attendu : `1` pour le départ (refusé), puis `0` pour le backend durci (accepté).

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Checkov signale encore « Image should use digest » sur le fichier durci. Est-ce grave ? Que feriez-vous ?
2. Lequel des trois outils mettriez-vous en barrière dans votre pipeline, et pourquoi ?

</div>

---

## Exercice 2 : Analyser le chart Helm (15 min)

**Résumé :** on scanne le **rendu** du chart (`helm template`) : c'est ce qui sera vraiment déployé.

**Terminal `lab`**

```bash
# Produit le rendu du chart dans rendu.yaml
helm template campus ./campus-chart -n campus > rendu.yaml

# Compte les objets Kubernetes du rendu
grep -c "^kind:" rendu.yaml

# Trivy : le nombre de problèmes graves du rendu
trivy config -q --severity HIGH,CRITICAL rendu.yaml | grep "^Failures"
```

Résultat attendu : `9` objets, puis `Failures: 9 (HIGH: 9, CRITICAL: 0)`.

**Résumé :** « aucune alerte » ne veut pas dire « aucun problème ». Vous cherchez un secret avec Trivy, puis à la main.

**Terminal `lab`**

```bash
# Trivy cherche des secrets dans le chart
trivy fs -q --scanners secret ./campus-chart

# Votre recherche à vous : le mot « password » dans les valeurs du chart
grep -n -i "password" ./campus-chart/values.yaml
```

Résultat attendu : Trivy n'affiche **rien**, mais `grep` trouve `password: campus_secure_password`. Les scanners repèrent les clés au format connu (AWS, GitHub…), pas un mot de passe ordinaire.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Ce mot de passe est dans Git depuis la création du chart. Que faut-il faire, dans l'ordre ?
2. Comment passer le mot de passe au déploiement sans l'écrire dans `values.yaml` ? (indice : `--set`, variable Bitbucket sécurisée)

</div>

---

## Exercice 3 : Lire et corriger le Terraform de l'hébergement (18 min)

**Résumé :** vous lisez le fichier **avant** de le scanner, et vous notez ce qui vous choque. Cherchez des **ports ouverts**, des **disques non chiffrés**, des **accès publics**. Quatre blocs : le pare-feu, le rôle IAM, la machine, le bucket des sauvegardes.

**Terminal `lab`**

```bash
# Affiche le fichier avec les numéros de ligne (Espace pour avancer, q pour quitter)
less -N terraform/main.tf

# Trivy : le nombre de problèmes graves
trivy config -q --severity HIGH,CRITICAL terraform/ | grep "^Failures"

# Trivy : la liste des règles AWS en échec
trivy config -q --severity HIGH,CRITICAL terraform/ | grep "^AWS"
```

Résultat attendu : `Failures: 10 (HIGH: 9, CRITICAL: 1)`, puis la liste des règles, dont `AWS-0104` (sortie vers Internet).

**Résumé :** vous comparez avec la version corrigée, puis vous la passez à la barrière.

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

Résultat attendu : `0` : la version corrigée passe la barrière.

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

## Exercice 4 : Comparer avec SonarQube (10 min)

SonarQube tourne sur l'**usine partagée** de la session, comme un serveur d'entreprise : chacun y envoie son analyse et retrouve son projet sur un tableau de bord.

**Résumé :** dans le navigateur de votre PC, vous vous connectez à SonarQube et créez votre **jeton** personnel.

**Navigateur (PC)**

1. Ouvrez <https://sonar.3-228-71-236.sslip.io> et connectez-vous avec votre identifiant (votre prénom) et le mot de passe reçu.
2. En haut à droite : votre avatar → **My Account** → onglet **Security**.
3. **Generate Tokens** : nom `atelier09`, type **Global Analysis Token**, expiration **30 days** → **Generate**.
4. Copiez le jeton (`sqa_…`). Il ne s'affichera plus : ne le collez nulle part ailleurs que dans la commande suivante.

**Résumé :** sur `lab`, vous saisissez le jeton sans l'afficher, puis vous lancez l'analyse du dossier (manifests, chart, Terraform).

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

Résultat attendu : `ANALYSIS SUCCESSFUL`, puis `EXECUTION SUCCESS` et l'adresse de votre tableau de bord.

**Résumé :** dans le navigateur, vous ouvrez votre projet `campus-iac-<prenom>` et comparez avec Checkov et Trivy.

**Navigateur (PC)**

1. Ouvrez l'adresse affichée, puis l'onglet **Issues** : environ **33 problèmes**.
2. À gauche, filtrez **Software Quality → Security** (environ 20 problèmes).
3. Toujours à gauche, ouvrez **Directory** et comparez `campus-depart.yaml`, `terraform` et `terraform-corrige`.

<details class="example" markdown>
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

## Exercice 5 : Où placer la barrière (5 min)

**Résumé :** dans Bitbucket Pipelines, ces scans deviennent une étape qui échoue au premier problème grave. Lisez-la : vous l'écrirez à l'Atelier 13.

```yaml
- step:
    name: Analyse statique des configurations
    script:
      - helm template campus ./campus-chart --set database.credentials.password=factice > rendu.yaml
      - trivy config --severity HIGH,CRITICAL --exit-code 1 rendu.yaml
      - trivy config --severity HIGH,CRITICAL --exit-code 1 terraform/
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un manifest appliqué à la main avec `kubectl` passe-t-il par cette barrière ? Quel contrôle, vu à l'Atelier 08, l'arrêterait ?

</div>

---

## À retenir

* Manifests, charts et Terraform se **scannent comme du code**, avant le déploiement.
* On scanne le **rendu** d'un chart. Les scanners ne trouvent pas tout (mot de passe banal, ports ouverts « voulus »).
* Une barrière ne vaut que par son **code de retour**. Une exception vise **une règle, à un endroit**, avec une raison et une date.

---

## Critères de Validation (Checklist)

- [ ] Vous avez comparé les réponses des trois outils sur le Campus de départ.
- [ ] La barrière Trivy renvoie `1` sur le départ et `0` sur le backend durci.
- [ ] Vous avez trouvé le mot de passe du chart, que les scanners n'ont pas vu.
- [ ] La barrière renvoie `0` sur le Terraform corrigé, avec **une** exception justifiée.
- [ ] Votre projet `campus-iac-<prenom>` apparaît dans SonarQube, avec des problèmes IaC.

---

## Nettoyage

**Résumé :** vous supprimez le dossier de l'atelier.

**Terminal `lab`**

```bash
# Revient au dossier personnel
cd ~

# Supprime le dossier de l'atelier
rm -rf ~/atelier09

# Oublie le jeton SonarQube
unset SONAR_TOKEN
```

Le jeton expire seul après 30 jours ; vous pouvez aussi le révoquer dans **My Account → Security**.

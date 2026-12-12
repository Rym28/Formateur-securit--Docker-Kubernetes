# Atelier 10 : Analyse statique des manifests, du chart Helm et du Terraform

### Objectifs Pédagogiques :
* **Scanner** des manifests Kubernetes avec kubesec, Checkov et Trivy, et **relier** chaque règle au risque qu'elle évite.
* **Analyser** un chart Helm à partir de son rendu, **retirer** un mot de passe versionné et **écrire** le `securityContext` manquant.
* **Lire** un fichier Terraform sans connaître l'outil, **repérer** ce qui expose votre serveur k3s, puis **corriger** et **rescanner**.
* **Justifier** une exception au lieu de désactiver un contrôle, et **placer** une barrière bloquante dans un pipeline.

> Programme Dawan CYB102776-F : Module 4 « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · Objectifs 2 et 3 · Durée : 60 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`. Trivy, Checkov, kubesec et Helm y sont déjà installés.
* **Atelier autonome :** l'étape 0 redéploie le Campus dans son état de départ et prépare un dossier de travail, `~/atelier10`.
* **Terraform n'est pas installé, et c'est voulu :** vous ne créez aucune ressource AWS. Les scanners lisent le fichier, ils ne l'exécutent pas.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **PC (PowerShell)** ou **Terminal `lab`**.

</div>

---

## Contexte Métier

L'équipe de l'Université Horizon a durci ses images et ses pods à la main. Puis un collègue a copié un manifest trouvé dans un tutoriel, et tout était à refaire. Au même moment, un robot d'attaque a trouvé le port 6443 du serveur quelques minutes après sa création : le pare-feu avait été écrit, lui aussi, à partir d'un tutoriel.

Le point commun : ces erreurs étaient **lisibles dans des fichiers**, avant tout déploiement. L'équipe décide de faire relire ces fichiers par des outils, à chaque modification.

```text
   FICHIER                        CE QU'IL DÉCRIT                     OUTILS QUI LE LISENT
   campus-depart.yaml      ──►    les pods, les services       ──►    kubesec, Checkov, Trivy      (exercice 1)
   campus-chart/           ──►    les mêmes, sous forme de     ──►    helm template, puis          (exercice 2)
                                  modèles à remplir                   Trivy et Checkov
   terraform/main.tf       ──►    la machine, le pare-feu,     ──►    Trivy, Checkov               (exercice 3)
                                  le stockage AWS
                                         │
                                         ▼
                     bitbucket-pipelines.yml : un problème grave arrête la livraison   (exercice 4)
```

| Outil | Ce qu'il lit | Ce qu'il répond |
| :--- | :--- | :--- |
| **kubesec** | les manifests qui lancent des pods (Deployment, Pod…) | une **note** par objet, et des conseils chiffrés |
| **Checkov** | Kubernetes, Helm, Terraform, Dockerfile… | une liste de règles **PASSED** ou **FAILED** |
| **Trivy** (`trivy config`) | les mêmes formats | des problèmes classés par **gravité** (LOW à CRITICAL) |

Vous croiserez souvent **tfsec** dans les tutoriels Terraform : ses règles ont été intégrées à Trivy. `trivy config` le remplace.

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **Tout est donné** dans les exercices 1, 3 et 4. **C'est vous qui écrivez** dans l'exercice 2, à partir d'un squelette à trous (`???`).
* Les encadrés **« Indice »** sont repliés et donnent une piste, jamais la réponse. Les encadrés **« Résultat attendu »** s'ouvrent **après** avoir lancé les commandes.
* Ce qui est marqué **facultatif** ou « Pour aller plus loin » est hors du temps prévu.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer le dossier de travail (3 min)

**À faire :** connectez-vous à `lab`.

**PC (PowerShell)**

```powershell
# Ouvre un terminal sur la machine de lab
ssh lab
```

**À faire :** remettez le Campus dans son état de départ et copiez les fichiers de l'atelier. Vous travaillez sur des **copies** : les originaux ne bougent pas.

**Terminal `lab`**

```bash
# Supprime un éventuel Campus déjà durci par un autre atelier
kubectl delete namespace campus --ignore-not-found
# Redéploie le Campus dans son état de départ (non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Crée le dossier de travail
mkdir -p ~/atelier10
# Copie les fichiers de départ : terraform/, correctifs/ et manifests/
cp -r ~/formation/ateliers/10-Analyse-Statique-Manifests-Helm-Terraform/starter/. ~/atelier10/
# Copie le chart Helm et les manifests de départ du Campus
cp -r ~/formation/campus-app/campus-chart ~/formation/ateliers/commun/campus-depart.yaml ~/atelier10/
# Se place dans le dossier de travail : toutes les commandes de l'atelier partent d'ici
cd ~/atelier10 && ls
```

Résultat attendu : `campus-chart  campus-depart.yaml  correctifs  manifests  terraform`.

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**Terminal `lab`**

```bash
# Supprime le dossier de travail
cd ~ && rm -rf ~/atelier10
```

Puis reprenez l'étape 0.

</details>

---

## Exercice 1 : Scanner les manifests (14 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Trois outils lisent le même fichier et ne disent pas la même chose : une note, une liste de règles, des gravités.
* Chaque règle correspond à un risque que vous avez déjà rencontré.
* Corriger ne suffit pas : on **rescanne**, et on vérifie que l'application démarre encore.

</div>

### Étape 1 : Obtenir une note avec kubesec

**À faire :** notez les objets de `campus-depart.yaml`, puis affichez les conseils donnés pour le backend.

**Terminal `lab`**

```bash
# Analyse le fichier (résultat en JSON), puis garde les Deployments : nom, note, message
kubesec scan campus-depart.yaml | jq -r '.[] | select(.object | startswith("Deployment")) | "\(.object)\t\(.score)\t\(.message)"'
# Pour le backend seulement : les conseils, avec les points que chacun rapporterait
kubesec scan campus-depart.yaml | jq -r '.[] | select(.object | startswith("Deployment/campus-backend")) | .scoring.advise[] | "+\(.points)\t\(.selector)"'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Deployment/campus-postgres.campus	0	Passed with a score of 0 points
Deployment/campus-backend.campus	0	Passed with a score of 0 points
Deployment/campus-frontend.campus	0	Passed with a score of 0 points
```

La seconde commande liste les réglages absents : utilisateur non root, lecture seule, limites de ressources…

kubesec ne sait noter que les objets qui lancent des pods. Pour un Secret ou un Service, il répond `could not find schema` : ce n'est pas une erreur de votre fichier.

</details>

Lisez bien le message : `Passed with a score of 0 points`. Zéro point, et pourtant `Passed`. Pour kubesec, seul un réglage **activement dangereux** (`privileged: true`, `hostPID`…) fait échouer. N'avoir rien réglé n'est pas une faute à ses yeux.

### Étape 2 : Lister les règles violées avec Checkov

**À faire :** scannez le même fichier, puis comptez combien d'objets violent chaque règle.

**Terminal `lab`**

```bash
# -f : le fichier ; --compact : sans recopier le YAML ; --quiet : seulement les échecs
checkov -f campus-depart.yaml --framework kubernetes --compact --quiet > checkov-depart.txt
# Affiche le bilan
grep "Passed checks" checkov-depart.txt
# Regroupe les échecs par règle, du plus fréquent au plus rare
grep "^Check:" checkov-depart.txt | sort | uniq -c | sort -rn
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Passed checks: 219, Failed checks: 57, Skipped checks: 0
      3 Check: CKV_K8S_43: "Image should use digest"
      3 Check: CKV_K8S_38: "Ensure that Service Account Tokens are only mounted where necessary"
      3 Check: CKV_K8S_23: "Minimize the admission of root containers"
      3 Check: CKV_K8S_22: "Use read-only filesystem for containers where possible"
      3 Check: CKV_K8S_20: "Containers should not run with allowPrivilegeEscalation"
      …
```

(extrait ; l'ordre et les totaux changent un peu d'une version de Checkov à l'autre)

</details>

Voici comment relier les règles les plus utiles à ce que vous savez déjà :

| Règle Checkov | Ce qu'elle réclame | Le risque évité |
| :--- | :--- | :--- |
| `CKV_K8S_23`, `CKV_K8S_40` | ne pas tourner en root, UID élevé | un attaquant qui prend le conteneur y est root, et root sur le nœud s'il en sort |
| `CKV_K8S_20` | `allowPrivilegeEscalation: false` | un binaire `setuid` lui rend les droits root |
| `CKV_K8S_22` | système de fichiers en lecture seule | il dépose ses outils ou modifie l'application |
| `CKV_K8S_28`, `CKV_K8S_37` | retirer les capabilities | il forge des paquets réseau (`NET_RAW`) |
| `CKV_K8S_38` | ne pas monter le jeton du ServiceAccount | il interroge l'API Kubernetes avec ce jeton |
| `CKV_K8S_11`, `CKV_K8S_13` | limites CPU et mémoire | un conteneur compromis mine de la cryptomonnaie et étouffe les autres |
| `CKV2_K8S_6` | une NetworkPolicy couvre le pod | il balaie tout le réseau du cluster |

### Étape 3 : Trier par gravité avec Trivy

**À faire :** ne gardez que les problèmes graves.

**Terminal `lab`**

```bash
# trivy config : cherche les erreurs de configuration ; --severity : filtre les gravités affichées
trivy config --severity HIGH,CRITICAL campus-depart.yaml 2>/dev/null | grep -E "^(Tests|Failures|AVD)"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Tests: 33 (SUCCESSES: 24, FAILURES: 9)
Failures: 9 (HIGH: 9, CRITICAL: 0)
AVD-KSV-0014 (HIGH): Container 'backend' of Deployment 'campus-backend' should set 'securityContext.readOnlyRootFilesystem' to true
…
AVD-KSV-0118 (HIGH): deployment campus-backend in campus namespace is using the default security context, which allows root privileges
…
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : des lignes <code>ERROR [rego]</code> apparaissent si je retire <code>2>/dev/null</code></strong></summary>

Trivy télécharge la dernière version de ses règles au premier lancement. Quelques-unes sont écrites pour un Trivy plus récent que celui de `lab` : il les ignore et applique toutes les autres. Aucune conséquence ici.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. kubesec dit `Passed`, Checkov trouve plus de 50 échecs, Trivy en garde 9. Lequel choisiriez-vous pour **bloquer** un pipeline ? Lequel pour **former** un collègue ?
2. `campus-depart.yaml` contient un mot de passe en clair et expose PostgreSQL sur le port 30432 du nœud. Cherchez dans les sorties ci-dessus : ces deux problèmes y figurent-ils ?

</div>

### Étape 4 : Corriger, rescanner, vérifier

Le fichier `manifests/campus-backend-durci.yaml` contient le Deployment du backend corrigé, et un ServiceAccount dédié.

**À faire :** lisez la partie corrigée, puis relancez les trois outils.

**Terminal `lab`**

```bash
# Affiche la description du pod corrigé
yq 'select(.kind == "Deployment") | .spec.template.spec' manifests/campus-backend-durci.yaml
# La note de kubesec
kubesec scan manifests/campus-backend-durci.yaml | jq -r '.[] | select(.object | startswith("Deployment")) | .message'
# Trivy en mode barrière : --exit-code 1 fait échouer la commande s'il reste un problème grave
trivy config --severity HIGH,CRITICAL --exit-code 1 manifests/campus-backend-durci.yaml >/dev/null 2>&1; echo "code retour : $?"
# Les règles encore en échec selon Checkov
checkov -f manifests/campus-backend-durci.yaml --framework kubernetes --compact --quiet | grep -E "^(Passed|Check)"
```

| Réglage ajouté | Pourquoi |
| :--- | :--- |
| `runAsNonRoot`, `runAsUser: 10001` | l'image tourne en root par défaut : on impose un utilisateur ordinaire |
| `readOnlyRootFilesystem: true` et un volume `emptyDir` sur `/tmp` | tout est en lecture seule, sauf `/tmp` dont Java a besoin |
| `serviceAccountName`, `automountServiceAccountToken: false` | une identité propre au backend, et aucun jeton dans le pod |
| `requests` et `limits` | une part de CPU et de mémoire garantie, et un plafond |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Passed with a score of 14 points
code retour : 0
Passed checks: 88, Failed checks: 3, Skipped checks: 0
Check: CKV_K8S_43: "Image should use digest"
Check: CKV_K8S_35: "Prefer using secrets as files over secrets as environment variables"
Check: CKV2_K8S_6: "Minimize the admission of pods which lack an associated NetworkPolicy"
```

Les trois échecs restants sont de vraies pistes : image désignée par son empreinte, Secret monté en fichier, NetworkPolicy (elle vit dans un autre fichier).

</details>

**À faire :** un scan propre ne dit pas que l'application fonctionne. Appliquez le fichier et vérifiez l'utilisateur du processus.

**Terminal `lab`**

```bash
# Applique le backend corrigé
kubectl apply -f manifests/campus-backend-durci.yaml
# Attend la fin du remplacement du pod (une à deux minutes)
kubectl -n campus rollout status deployment/campus-backend --timeout=240s
# Affiche l'utilisateur sous lequel tourne le backend
kubectl -n campus exec deploy/campus-backend -- id
```

Résultat attendu : `successfully rolled out`, puis une ligne qui commence par `uid=10001 gid=10001`. Pendant l'attente, commencez à lire l'exercice 2.

---

## Exercice 2 : Analyser le chart Helm (19 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un chart n'est pas du YAML, c'est un **modèle**. Ce qui part au cluster est son **rendu** (`helm template`) : c'est lui qu'on scanne.
* Aucun scanner ne remplace la lecture : le secret de ce chart passe sous tous les radars.
* Un scanner qui n'a rien pu lire répond « aucun problème ».

</div>

### Étape 1 : Rendre le chart, puis le scanner

**À faire :** produisez le rendu du chart et scannez-le.

**Terminal `lab`**

```bash
# Remplit les modèles avec values.yaml et écrit le résultat dans rendu.yaml, sans rien envoyer au cluster
helm template campus ./campus-chart -n campus > rendu.yaml
# Compte les objets produits
grep -c "^kind:" rendu.yaml
# Les problèmes graves du rendu
trivy config --severity HIGH,CRITICAL rendu.yaml 2>/dev/null | grep -E "^(Failures|AVD)"
# Checkov sait aussi rendre un chart lui-même, puis l'analyser
checkov -d ./campus-chart --framework helm --compact --quiet | grep "Passed checks"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
9
Failures: 9 (HIGH: 9, CRITICAL: 0)
AVD-KSV-0014 (HIGH): Container 'backend' of Deployment 'campus-backend' should set 'securityContext.readOnlyRootFilesystem' to true
…
Passed checks: 223, Failed checks: 53, Skipped checks: 0
```

Les mêmes problèmes graves qu'à l'exercice 1 : aucun modèle ne pose de `securityContext`.

</details>

### Étape 2 : Trouver ce que les scanners ne voient pas

**À faire :** demandez aux deux outils de chercher des **secrets** dans le chart, puis cherchez vous-même.

**Terminal `lab`**

```bash
# Recherche de secrets par Trivy
trivy fs --scanners secret ./campus-chart 2>/dev/null; echo "Trivy : code retour $?"
# Recherche de secrets par Checkov
checkov -d ./campus-chart --framework secrets --compact --quiet | grep -E "^(Passed|Check)" || echo "Checkov : rien trouvé"
# Votre recherche à vous, dans les valeurs du chart
grep -n -i "password" ./campus-chart/values.yaml
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Trivy et Checkov ne trouvent rien. `grep`, lui, affiche une ligne :

```text
    password: campus_secure_password
```

Les détecteurs de secrets reconnaissent surtout des **formats** (clé AWS, jeton GitHub, clé privée) ou des suites de caractères très aléatoires. Un mot de passe choisi par un humain n'a ni l'un ni l'autre.

</details>

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Effacer la ligne ne suffit pas</strong></p>

Ce fichier est dans Git : le mot de passe reste dans **l'historique**, chez toute personne qui a cloné le dépôt. Un secret versionné est un secret **perdu**. L'ordre des opérations : **changer** le mot de passe de la base, **puis** nettoyer le fichier.

</div>

### Étape 3 : Retirer le mot de passe du chart

**À faire :** videz la valeur, puis rendez-la **obligatoire** : un déploiement sans mot de passe doit échouer avec un message clair.

**Terminal `lab`**

```bash
# Vide le mot de passe dans values.yaml
yq -i '.database.credentials.password = ""' campus-chart/values.yaml
# Dans le modèle du Secret, rend la valeur obligatoire (fonction « required » de Helm)
sed -i 's#{{ .Values.database.credentials.password | quote }}#{{ required "database.credentials.password est vide : passez-le au deploiement" .Values.database.credentials.password | quote }}#' campus-chart/templates/postgres.yaml
# Vérifie la ligne modifiée
grep -n "required" campus-chart/templates/postgres.yaml
# Sans mot de passe : Helm doit refuser
helm template campus ./campus-chart -n campus > /dev/null
# Avec un mot de passe fourni au déploiement : le rendu fonctionne
helm template campus ./campus-chart -n campus --set database.credentials.password=factice > rendu.yaml && echo "rendu : OK"
```

Résultat attendu : `Error: execution error at (campus-chart/templates/postgres.yaml…): database.credentials.password est vide…`, puis `rendu : OK`.

**À faire :** rescannez maintenant le **dossier du chart**, sans fournir le mot de passe, comme le ferait un pipeline écrit trop vite.

**Terminal `lab`**

```bash
# Scanne le chart directement : regardez bien le code retour
trivy config --severity HIGH,CRITICAL --exit-code 1 ./campus-chart 2>erreurs.txt; echo "code retour : $?"
# Ce que Trivy avait écrit dans ses messages
grep -E "Failed to render|num=" erreurs.txt
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
code retour : 0
… ERROR [helm scanner] Failed to render Chart files … database.credentials.password est vide …
… INFO  Detected config files	num=0
```

Le pipeline serait **vert**, alors que les problèmes graves sont toujours là. Trivy n'a pas pu remplir le modèle : il a scanné **zéro** fichier. Checkov se comporte de la même façon.

</details>

Retenez la parade : `helm template … > rendu.yaml` **d'abord** (la commande échoue si le chart ne se rend pas), puis le scan de `rendu.yaml`.

### Étape 4 : Écrire le `securityContext` dans le chart

**C'est vous qui écrivez.** Vous durcissez le backend dans le chart : les valeurs vont dans `values.yaml`, le modèle les insère.

**À faire :** ouvrez `micro campus-chart/values.yaml`. Dans la section `backend:`, juste sous `replicaCount: 2`, collez ce bloc avec son indentation (deux espaces), puis remplacez chaque `???`.

```yaml
  podSecurityContext:
    runAsNonRoot: ???
    runAsUser: ???
    runAsGroup: ???
    seccompProfile:
      type: ???
  securityContext:
    allowPrivilegeEscalation: ???
    readOnlyRootFilesystem: ???
    capabilities:
      drop: [???]
```

* le backend tourne sous l'utilisateur et le groupe **10001** ;
* il garde le filtre d'appels système **par défaut** du moteur de conteneurs ;
* il ne peut **ni** élever ses privilèges, **ni** écrire sur son système de fichiers ;
* il ne garde **aucune** capability.

**À faire :** ouvrez `micro campus-chart/templates/backend.yaml` et insérez deux blocs.

Le premier va dans le **Deployment**, entre la ligne `spec:` du pod (4 espaces) et la ligne `containers:` (6 espaces) :

```yaml
      automountServiceAccountToken: ???
      securityContext:
        {{- toYaml .Values.backend.??? | nindent 8 }}
      volumes:
        - name: tmp
          emptyDir: {}
```

Le second va dans le **conteneur**, juste sous la ligne `imagePullPolicy:` :

```yaml
          securityContext:
            {{- toYaml .Values.backend.??? | nindent ??? }}
          volumeMounts:
            - name: tmp
              mountPath: ???
```

<details class="tip" markdown>
<summary><strong>Indice : <code>toYaml</code> et <code>nindent</code></strong></summary>

`toYaml` recopie un bloc de `values.yaml`. `nindent N` va à la ligne, puis décale ce bloc de N espaces. Comptez les espaces devant `securityContext:`, ajoutez deux. Un exemple existe déjà dans ce fichier, sous la ligne `resources:`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : deux <code>securityContext</code> ?</strong></summary>

Celui du **pod** porte l'identité (utilisateur, groupe) et le profil seccomp. Celui du **conteneur** porte ce qui n'existe qu'à son niveau : élévation de privilèges, lecture seule, capabilities. Le fichier `manifests/campus-backend-durci.yaml` de l'exercice 1 vous aidera.

</details>

Toujours bloqué ? Le résultat est donné dans [ANNEXE-chart-corrige.md](./ANNEXE-chart-corrige.md), à n'ouvrir qu'après les indices.

### Étape 5 : Rescanner et faire valider par l'API server

**À faire :** refaites le rendu, scannez-le, puis soumettez-le au cluster **sans rien créer**.

**Terminal `lab`**

```bash
# Refait le rendu (échoue si un modèle est mal écrit)
helm template campus ./campus-chart -n campus --set database.credentials.password=factice > rendu.yaml && echo "rendu : OK"
# Les problèmes graves restants : campus-backend ne doit plus y figurer
trivy config --severity HIGH,CRITICAL rendu.yaml 2>/dev/null | grep -E "^(Failures|AVD)"
# Demande à l'API server de valider chaque objet, sans l'enregistrer
kubectl apply --dry-run=server -n campus -f rendu.yaml
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
rendu : OK
Failures: 6 (HIGH: 6, CRITICAL: 0)
AVD-KSV-0014 (HIGH): Container 'frontend' of Deployment 'campus-frontend' should set …
AVD-KSV-0014 (HIGH): Container 'postgres' of Deployment 'campus-postgres' should set …
…
deployment.apps/campus-backend configured (server dry run)
…
```

Trois problèmes de moins : ceux du backend. Le frontend et PostgreSQL restent à durcir de la même façon.

</details>

<details class="tip" markdown>
<summary><strong>Indice : <code>unknown field "spec.template.spec.…"</code> ou erreur de rendu</strong></summary>

Un bloc est mal indenté : il se retrouve au mauvais niveau. Affichez ce que Helm a produit avec `yq 'select(.kind == "Deployment" and .metadata.name == "campus-backend") | .spec.template.spec' rendu.yaml`, et comparez avec le manifest corrigé de l'exercice 1.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi scanner `rendu.yaml` plutôt que les fichiers de `templates/` ?
2. Dans Bitbucket Pipelines, où ranger le mot de passe, et comment le transmettre à `helm upgrade` ?
3. Un pipeline passe au vert juste après l'ajout de `required`. Que vérifiez-vous avant de vous réjouir ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : durcir aussi le frontend et PostgreSQL (facultatif)</strong></summary>

Même méthode, avec deux différences : le frontend tourne sous l'UID **101** et écrit dans `/tmp` ; PostgreSQL tourne sous l'UID et le GID **70** (ajoutez `fsGroup: 70`) et doit pouvoir écrire dans `/var/run/postgresql`, `/tmp` et son dossier de données.

</details>

---

## Exercice 3 : Lire et corriger le Terraform de l'hébergement (18 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un fichier Terraform se lit comme une fiche d'inventaire : inutile de connaître l'outil pour repérer un port ouvert au monde entier.
* Un cluster durci sur une machine exposée reste vulnérable : le pare-feu et le disque comptent autant que les pods.
* Une règle non violée n'est pas une preuve de sécurité, et une exception doit être **écrite et justifiée**.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre Terraform en 5 minutes</strong></p>

Vous connaissez déjà l'idée : un manifest Kubernetes décrit les pods **voulus**, et le cluster s'y conforme. Terraform fait la même chose pour **l'infrastructure** : machines, pare-feu, disques, stockage.

```text
   main.tf  ──terraform plan──►  « 1 à créer, 2 à modifier »  ──terraform apply──►  AWS
 (état voulu)                      (rien n'est encore fait)                          │
      ▲                                                                              ▼
      └──────────── comparaison ◄──────────────────────  terraform.tfstate (état connu)
```

| Mot | Ce que c'est | Un équivalent Kubernetes |
| :--- | :--- | :--- |
| **provider** | le module qui parle à un fournisseur (AWS, OVH, Cloudflare…) | l'API server |
| **resource** `"type" "nom"` | un objet à créer : `aws_instance` est une machine, `aws_s3_bucket` un espace de stockage | `kind` et `metadata.name` |
| **variable** | une valeur à fournir | `values.yaml` |
| `type.nom.attribut` | une référence à un autre objet du fichier | un `secretKeyRef` |
| **plan** / **apply** | montrer les changements / les réaliser | `kubectl diff` / `kubectl apply` |
| **state** (`terraform.tfstate`) | ce que Terraform croit avoir créé | le datastore du cluster |

**Pour la sécurité :** le fichier `terraform.tfstate` contient les valeurs **en clair**, mots de passe compris. Il ne va **jamais** dans Git : on le range dans un stockage distant, chiffré et à accès restreint.

</div>

### Étape 1 : Lire avant de scanner

**À faire :** ouvrez le fichier et cherchez vous-même ce qui vous choque. Quatre blocs numérotés : le pare-feu, le rôle IAM, la machine, le bucket des sauvegardes.

**Terminal `lab`**

```bash
# Affiche le fichier avec les numéros de ligne (Espace pour avancer, q pour quitter)
less -N terraform/main.tf
```

| Ligne du fichier | Ce qu'elle veut dire | Ce qu'un attaquant en fait |
| :--- | :--- | :--- |
| `cidr_blocks = ["0.0.0.0/0"]` sur 22, 6443 et 10250 | ces ports acceptent **tout Internet** | il essaie des mots de passe, exploite une faille de l'API server, interroge le kubelet |
| `encrypted = false` | le disque n'est pas chiffré | une copie du disque (snapshot) livre le datastore de k3s et ses Secrets |
| `http_tokens = "optional"` | l'ancien service de métadonnées (IMDSv1) répond sans jeton | depuis un pod, il vole les droits AWS de la machine (encadré ci-dessous) |
| `acl = "public-read"` et les quatre `= false` du bucket | le bucket est lisible par tous | il télécharge les sauvegardes de la base |

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Comprendre le vol d'identité par les métadonnées</strong></p>

Toute machine EC2 peut interroger l'adresse `169.254.169.254` pour obtenir ses propres informations, **y compris des identifiants AWS temporaires** si elle porte un rôle IAM. Les pods peuvent souvent joindre cette adresse eux aussi.

```text
  Internet ──► application avec une faille SSRF ──► http://169.254.169.254/… ──► identifiants AWS du serveur
               (« affichez l'image à cette URL »)     IMDSv1 : un simple GET        ──► bucket des sauvegardes
```

* **IMDSv2** (`http_tokens = "required"`) exige d'abord un jeton, obtenu par une requête `PUT` avec un en-tête : une SSRF ordinaire ne sait pas le faire.
* **`http_put_response_hop_limit = 1`** : la réponse ne franchit pas un saut réseau de plus, elle n'atteint donc pas les pods ordinaires. Un pod en `hostNetwork` y échappe.

</div>

### Étape 2 : Scanner

**À faire :** lancez Trivy, puis Checkov.

**Terminal `lab`**

```bash
# Les problèmes graves, avec la ligne du fichier
trivy config --severity HIGH,CRITICAL terraform/ 2>/dev/null | grep -E "^(Failures|AVD| main)"
# Les règles en échec selon Checkov
checkov -d terraform/ --framework terraform --compact --quiet | grep -E "^(Passed|Check)"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Failures: 11 (HIGH: 10, CRITICAL: 1)
AVD-AWS-0028 (HIGH): Instance does not require IMDS access to require a token.
 main.tf:121
AVD-AWS-0092 (HIGH): Bucket has a public ACL: "public-read"
 main.tf:144
AVD-AWS-0104 (CRITICAL): Security group rule allows unrestricted egress to any IP address.
 main.tf:65
AVD-AWS-0107 (HIGH): Security group rule allows unrestricted ingress from any IP address.
 main.tf:41
AVD-AWS-0131 (HIGH): Root block device is not encrypted.
 main.tf:116
…
Passed checks: 27, Failed checks: 19, Skipped checks: 0
Check: CKV_AWS_24: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 22"
Check: CKV_AWS_79: "Ensure Instance Metadata Service Version 1 is not enabled"
…
```

(extrait)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Trois ports sont ouverts à Internet. Combien Trivy en signale-t-il avec `AVD-AWS-0107`, et à quelle ligne ? Et Checkov ?
2. Lesquels manquent ? Pour un cluster k3s, sont-ils moins graves que SSH ?
3. La seule alerte `CRITICAL` concerne la **sortie** vers Internet. Est-ce le problème le plus urgent de ce fichier ?

</div>

### Étape 3 : Corriger

**À faire :** ouvrez `micro terraform/main.tf` et faites ces six modifications. `Ctrl+F` cherche un texte.

| # | Cherchez | Remplacez par | Effet |
| :---: | :--- | :--- | :--- |
| 1 | bloc `ingress` « SSH » : `["0.0.0.0/0"]` et son commentaire | `[var.ip_admin]` | SSH n'est ouvert qu'à votre adresse |
| 2 | les deux blocs `ingress` « API Kubernetes » et « Kubelet » | supprimez-les en entier, accolades comprises | `kubectl` passe par un tunnel SSH ; le kubelet n'a rien à faire sur Internet |
| 3 | `encrypted   = false` | `encrypted   = true` | le disque et ses copies sont chiffrés |
| 4 | `http_tokens   = "optional"` et son commentaire | `http_tokens   = "required"`, puis une nouvelle ligne `http_put_response_hop_limit = 1` | IMDSv2 obligatoire, hors de portée des pods |
| 5 | les quatre `= false` de `aws_s3_bucket_public_access_block` | `= true` | aucun accès public possible, même par erreur |
| 6 | tout le bloc `resource "aws_s3_bucket_acl"`, en fin de fichier | supprimez-le | plus d'accès public |

**À faire :** ajoutez le fichier fourni `correctifs/complements.tf` (la variable `ip_admin`, une clé de chiffrement et l'historique des versions pour le bucket), puis rescannez.

**Terminal `lab`**

```bash
# Terraform lit ensemble tous les .tf d'un dossier : la copie suffit
cp correctifs/complements.tf terraform/ && cat terraform/complements.tf
# Les problèmes graves restants, avec leur ligne
trivy config --severity HIGH,CRITICAL terraform/ 2>/dev/null | grep -E "^(Failures|AVD| main)"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Failures: 1 (HIGH: 0, CRITICAL: 1)
AVD-AWS-0104 (CRITICAL): Security group rule allows unrestricted egress to any IP address.
 main.tf:49
```

Il reste la sortie vers Internet (votre numéro de ligne peut différer).

</details>

### Étape 4 : Justifier une exception

Votre k3s **doit** sortir sur Internet : il y tire ses images et ses correctifs. Vous acceptez donc ce risque, mais par écrit, à l'endroit exact, et pour cette règle seulement.

**À faire :** dans le bloc `egress` de `terraform/main.tf`, ajoutez ces deux lignes juste **au-dessus** de `cidr_blocks`.

```hcl
    # Exception : k3s tire ses images et ses correctifs depuis Internet. Revue le 30/06/2027.
    #trivy:ignore:AVD-AWS-0104
```

**Terminal `lab`**

```bash
# La barrière : --exit-code 1 fait échouer la commande s'il reste un problème grave
trivy config --severity HIGH,CRITICAL --exit-code 1 terraform/ >/dev/null 2>&1; echo "code retour : $?"
```

Résultat attendu : `code retour : 0`.

| Façon d'ignorer | Portée | À utiliser |
| :--- | :--- | :--- |
| `#trivy:ignore:<ID>` au-dessus de la ligne | cette ligne | le cas normal : la raison est relue avec le code |
| `#checkov:skip=<ID>:<raison>` dans le bloc `resource` | cette ressource | l'équivalent Checkov ; la raison apparaît dans le rapport |
| un fichier `.trivyignore`, un ID par ligne | **tout** le dépôt | rarement : il masque aussi les prochains cas |
| `--soft-fail`, `--exit-code 0` | **tous** les contrôles | jamais dans une barrière |

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

Même sans Terraform, les quatre questions de cet exercice se posent à vos serveurs :

* Depuis l'extérieur, quels ports répondent ? `22`, `6443` et `10250` ne doivent être ouverts qu'à vos adresses, ou au VPN.
* Les disques et leurs snapshots sont-ils chiffrés ?
* Vos pods joignent-ils `169.254.169.254` ? De nombreux hébergeurs cloud utilisent cette adresse.
* Qui peut lire vos sauvegardes de base et de datastore ?

</div>

---

## Exercice 4 : Poser la barrière dans le pipeline (6 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un scan lancé à la main est un conseil ; un scan qui **fait échouer** le pipeline est un contrôle.
* Une seule option peut transformer la barrière en décoration.

</div>

**À faire :** lisez cet extrait de `bitbucket-pipelines.yml`. Vous construirez la chaîne complète à l'atelier 12 ; ici, il n'y a rien à lancer.

```yaml
pipelines:
  pull-requests:
    '**':                                  # toute branche qui ouvre une pull request
      - step:
          name: Analyse statique des configurations
          runs-on: ['self.hosted', 'linux.shell']   # le runner installé sur votre machine
          script:
            # 1. Rend le chart : l'étape échoue si un modèle est cassé
            - helm template campus ./campus-chart --set database.credentials.password=factice > rendu.yaml
            # 2. Barrière Kubernetes : arrêt si un problème HIGH ou CRITICAL subsiste
            - trivy config --severity HIGH,CRITICAL --exit-code 1 rendu.yaml
            # 3. Barrière infrastructure
            - trivy config --severity HIGH,CRITICAL --exit-code 1 terraform/
            # 4. Règles Checkov choisies et bloquantes : privileged, élévation de privilèges, root
            - checkov -f rendu.yaml --framework kubernetes --compact --quiet --check CKV_K8S_16,CKV_K8S_20,CKV_K8S_23
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `pull-requests` | contrôle **avant** la fusion, quand corriger coûte le moins cher |
| `password=factice` | le rendu a besoin d'une valeur, pas de la vraie : aucun secret dans l'étape de scan |
| `--exit-code 1` | sans cette option, Trivy affiche les problèmes et répond quand même `0` |
| `--check CKV_K8S_…` | Checkov échoue dès qu'une règle échoue, quelle que soit son importance ; on choisit donc les règles qui bloquent |

Pourquoi ne pas filtrer Checkov par gravité ? Sa version libre n'affiche pas la gravité des règles : il faut un compte chez l'éditeur. Trivy, lui, la donne.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Votre chart échouerait-il aujourd'hui à l'étape 2 de ce pipeline ? À cause de quels Deployments ?
2. Un collègue pressé ajoute `--soft-fail` à Checkov et `|| true` derrière Trivy. Que montre le pipeline ? Que protège-t-il encore ?
3. Un manifest appliqué à la main avec `kubectl` passe-t-il par cette barrière ? Quel contrôle l'arrêterait ?

</div>

---

## À retenir

* Les erreurs de configuration se **lisent avant** le déploiement : manifests, charts et Terraform se scannent comme du code.
* On scanne le **rendu** du chart. Un modèle qui ne se rend pas donne un scan vide, donc un feu vert trompeur.
* « Aucune alerte » ne veut pas dire « aucun problème » : le mot de passe en clair du chart et l'ouverture des ports 6443 et 10250 ont échappé aux scanners.
* Un secret passé dans Git est perdu : on le **change**, puis on l'enlève.
* Après correction, on **rescanne** et on vérifie que l'application démarre encore.
* Une exception vise une règle, à un endroit, avec une raison et une date. Une barrière ne vaut que par son **code retour**.

Vos fichiers sont maintenant contrôlés avant d'atteindre le cluster. Mais un attaquant n'écrit pas de manifest : il vole un jeton, ouvre un shell dans un pod, scanne le réseau interne. Aucune analyse statique ne le verra. L'atelier 11 surveille ce qui se passe **pendant** que l'application tourne.

---

## Critères de Validation (Checklist)

- [ ] kubesec note `campus-backend` à 0 avant correction, et `manifests/campus-backend-durci.yaml` à 14.
- [ ] `kubectl -n campus exec deploy/campus-backend -- id` affiche `uid=10001`.
- [ ] `grep -rn campus_secure_password ~/atelier10/campus-chart` ne renvoie plus rien.
- [ ] `helm template` échoue sans mot de passe, et réussit avec `--set database.credentials.password=…`.
- [ ] Le scan Trivy de `rendu.yaml` ne cite plus `campus-backend` parmi les problèmes `HIGH`.
- [ ] `trivy config --severity HIGH,CRITICAL --exit-code 1 terraform/` renvoie `0`, avec **une** exception justifiée.
- [ ] Vous savez citer deux problèmes réels qu'aucun scanner n'a signalés.

---

## Nettoyage

**Terminal `lab`**

```bash
# Supprime le Campus
kubectl delete namespace campus
# Supprime le dossier de travail
cd ~ && rm -rf ~/atelier10
```

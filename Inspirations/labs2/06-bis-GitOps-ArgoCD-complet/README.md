# Atelier 06 bis : GitOps avec Argo CD, version complète

### Objectifs Pédagogiques :
* **Comprendre** comment Argo CD a été installé, s'y **connecter**, puis **relier** le dépôt GitOps de Padel365.
* **Déclencher** une synchronisation et **lire** l'état d'une application (`Synced`, `OutOfSync`, `Healthy`).
* **Observer** la réconciliation automatique après une modification manuelle du cluster.
* *(Pour aller plus loin, facultatif)* **Déployer** une version, puis **revenir en arrière**, uniquement par des commits Git.

> Programme MG7080 : chapitre 7 « Déploiement continu GitOps avec Argo CD » · Objectif 6

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) : `ssh bootstrap` fonctionne, le cluster répond, le CLI `argocd` est installé. **Argo CD est déjà installé dans votre cluster** (voir « Avant de commencer »).
* **Fournis par le formateur :** votre identifiant GitLab.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `main`, dans le dépôt **`padel365/gitops`** (et non `padel365/padel365` comme dans les autres ateliers). Il n'y a pas de branche `pratique-…` : c'est la branche `main` elle-même qu'Argo CD lit, et sur laquelle vous poussez. Le dépôt contient le chart (`charts/padel365`) et **un dossier par stagiaire** (`envs/<prenom>`) : vous ne modifiez que le vôtre.

</div>

---

## Contexte Métier

À l'Atelier 05, l'infrastructure est devenue du code. Mais le déploiement de l'application reste une commande tapée à la main (`helm upgrade`) : personne ne sait dire qui a déployé quoi, et un correctif appliqué en urgence avec `kubectl` la nuit dernière a disparu au déploiement suivant.

L'équipe adopte **GitOps** : Git décrit l'état voulu, et un agent **dans le cluster**, Argo CD, y ramène la réalité en permanence.

```text
Vous -> git push -> dépôt gitops  <- Argo CD (dans le cluster) compare et applique -> padel365-dev
```

| Terme | Signification |
| :--- | :--- |
| **Application** | L'objet Argo CD qui relie un dossier Git à un namespace |
| **Synced / OutOfSync** | Le cluster est conforme, ou non, à Git |
| **Healthy** | Les objets déployés fonctionnent |
| **Self-heal** | Argo CD annule seul une modification manuelle |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Remplacez `<prenom>` par votre prénom en minuscules, sans accent.
* **Dans les fichiers YAML**, remplacez `<registre>` par la valeur de `echo $REGISTRE`, et `<GITLAB_URL>` par la valeur de `echo $GITLAB_URL` : un fichier YAML ne comprend pas `$REGISTRE` ni `$GITLAB_URL`, il faut y écrire l'adresse elle-même.
* **Vous complétez deux fichiers** (`values.yaml` et `application.yaml`) à partir d'un tableau ; les encadrés **« Indice »** vous aident. **Les commandes, elles, sont données** et commentées.
* Répondez aux encadrés rouges avant d'ouvrir les encadrés « Résultat attendu ».
* Dans `micro` : `Ctrl+S` pour enregistrer, `Ctrl+Q` pour quitter.

</div>

---

## Avant de commencer : ce qui est déjà installé

Argo CD est une application Kubernetes comme une autre : des pods, des Services, rangés dans leur propre namespace, `argocd`. Pour gagner du temps, **il a été installé dans votre cluster en même temps que le cluster lui-même**, par le script de l'Atelier 00 (`create-cluster.sh`, étape « Argo CD »). Vous n'avez rien à installer.

Voici les quatre commandes que ce script a lancées pour vous. **Ne les tapez pas** : lisez-les, elles sont reprises en cours.

```bash
# 1. Un namespace dédié à Argo CD
kubectl create namespace argocd
# 2. Argo CD 3.6.1, depuis le fichier d'installation officiel (une version fixée, jamais « latest »)
#    --server-side : certaines définitions sont trop grosses pour un apply classique
kubectl apply -n argocd --server-side -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.1/manifests/install.yaml
# 3. Le Service argocd-server rendu joignable sur le port 30443 de chaque nœud (NodePort)
kubectl patch svc argocd-server -n argocd -p '{"spec":{"type":"NodePort","ports":[{"name":"https","port":443,"nodePort":30443}]}}'
# 4. Attendre que tous ses composants soient prêts
kubectl wait deployment --all -n argocd --for=condition=Available --timeout=600s
```

#### La commande 2, expliquée

**Un fichier YAML… qui est sur Internet.** Vous connaissez `kubectl apply -f deployment.yaml` : `-f` veut dire « lis ce fichier », et le fichier est sur votre disque. Ici, après `-f`, on donne une **adresse web** au lieu d'un nom de fichier : `kubectl` télécharge le fichier, le lit, puis crée tout ce qu'il décrit. C'est exactement comme si vous l'aviez d'abord enregistré sur votre disque.

**Que dit cette adresse ?** C'est l'emplacement du fichier d'installation sur GitHub, publié par les auteurs d'Argo CD :

```text
https://raw.githubusercontent.com / argoproj / argo-cd / v3.6.1 / manifests/install.yaml
        └─ GitHub, fichier brut    └ l'équipe └ le projet └ la version └ le fichier d'installation
```

* `argoproj` est l'équipe qui développe Argo CD, `argo-cd` le projet.
* `v3.6.1` est la **version** : on la fixe toujours, pour que tout le monde installe exactement la même chose.
* `raw` (« brut ») : on récupère **le fichier lui-même**, pas la page GitHub qui l'affiche avec des menus. `kubectl` a besoin du texte seul.
* Curieux ? Collez cette adresse dans votre navigateur : vous verrez un très long fichier YAML (plusieurs milliers de lignes), avec des `kind: Deployment`, `kind: Service`… comme ceux de l'Atelier 03.

Les autres morceaux de la commande :

| Morceau | Ce qu'il veut dire |
| :--- | :--- |
| `kubectl apply` | « crée ces objets dans le cluster, ou mets-les à jour s'ils existent déjà » |
| `-n argocd` | dans le namespace `argocd`, créé par la commande 1 |
| `--server-side` | c'est le cluster qui fait le travail, pas `kubectl`. Sans cette option, la commande échoue : certains objets du fichier (les CRD, ci-dessous) sont trop gros pour la méthode classique |
| `\` en fin de ligne | la commande continue à la ligne suivante : c'est une seule commande, et l'adresse s'écrit d'un seul tenant |

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Un nouveau type d'objet : la CRD</strong></p>

Vous connaissez les objets **de base** de Kubernetes : `Pod`, `Deployment`, `Service`, `Secret`… Cette liste est fixe : Kubernetes ne connaît **pas** d'objet « Application ».

Le fichier d'installation contient donc aussi des **CRD** (*Custom Resource Definition*, « définition de ressource personnalisée »). Une CRD **apprend un nouveau type d'objet à Kubernetes**. Celle d'Argo CD lui dit : « il existe maintenant un objet `Application`, avec tels champs : une source, une destination… ».

| Avant l'installation | Après l'installation |
| :--- | :--- |
| `kind: Application` → refusé : Kubernetes ne connaît pas ce type | `kind: Application` → accepté, comme un `Deployment` |

C'est grâce à cette CRD qu'à l'exercice 2 vous écrirez un fichier `kind: Application` et que `kubectl apply` l'acceptera. Pour voir les types ajoutés par Argo CD :

**Terminal `bootstrap`**

```bash
# Liste les types d'objets ajoutés au cluster : ceux d'Argo CD finissent par argoproj.io
kubectl get crd
```

Résultat attendu, parmi d'autres lignes : `applications.argoproj.io`, `applicationsets.argoproj.io` et `appprojects.argoproj.io`.

Vous en recroiserez une à l'Atelier 08 : `ServiceMonitor`, ajouté par Prometheus.

</div>

Une fois tout créé, Argo CD tourne sous forme de pods, comme une application ordinaire :

| Composant (pod) | Son rôle |
| :--- | :--- |
| `argocd-server` | l'interface web et l'API, utilisées par le CLI `argocd` |
| `argocd-repo-server` | lit les dépôts Git et fabrique les manifestes (Helm) |
| `argocd-application-controller` | compare Git et le cluster, puis applique l'écart |
| `argocd-redis`, `argocd-dex-server`, `…-applicationset-…`, `…-notifications-…` | cache, connexion, génération d'applications, notifications |

À l'installation, Argo CD crée aussi un compte `admin`, avec un mot de passe **généré au hasard** et rangé dans le cluster : vous le lirez à l'exercice 1.

---

## Étape 0 : Préparer l'environnement

**À faire :** ouvrez un terminal sur `bootstrap` depuis CloudShell.

**AWS CloudShell**

```bash
# Ouvre une session SSH sur bootstrap
ssh bootstrap
```

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

À faire **seulement** si vous recommencez l'atelier : il retire tout ce que vous aviez créé, dans le cluster, dans Argo CD et dans le dépôt GitOps. Ensuite, reprenez l'étape 0 normalement.

**Terminal `bootstrap`**

```bash
# 1. Supprime votre application dans Argo CD (sans effet si elle n'existe pas)
kubectl -n argocd delete application padel365-<prenom> --ignore-not-found
# 2. Supprime le namespace avec tout ce qu'il contient : pods, base de données, volume, secret
kubectl delete namespace padel365-dev --ignore-not-found
# 3. Retire le dépôt GitOps déclaré dans Argo CD (« No resources found » : il n'y en avait pas, c'est normal)
kubectl -n argocd delete secret -l argocd.argoproj.io/secret-type=repository
```

**À faire :** retirez votre dossier du dépôt GitOps. On part d'une **copie neuve** du dépôt : l'ancienne peut contenir des modifications non enregistrées qui bloqueraient Git.

**Terminal `bootstrap`**

```bash
# Revient dans le dossier personnel
cd ~
# Supprime l'ancienne copie du dépôt et votre fichier d'application
rm -rf ~/gitops ~/application.yaml
# Récupère une copie neuve du dépôt GitOps
git clone "$GITLAB_URL/padel365/gitops.git"
# Entre dans le dépôt
cd gitops
# Retire votre dossier (si Git répond « did not match any files », il n'existe pas : c'est fini, passez à la dernière commande)
git rm -r envs/<prenom>
# Enregistre la suppression
git commit -m "env(<prenom>): remise à zéro"
# Publie
git push
# Revient dans le dossier personnel et supprime cette copie : vous la recréerez à l'exercice 2
cd ~
rm -rf ~/gitops
```

| Ce qui est retiré | Où | Pourquoi |
| :--- | :--- | :--- |
| l'objet `Application` | Argo CD (namespace `argocd`) | sinon Argo CD continuerait de redéployer l'ancienne version |
| le namespace `padel365-dev` | cluster | les pods, la base et son volume repartent de zéro (un volume de base n'est jamais supprimé tout seul) |
| la connexion au dépôt | Argo CD (un Secret du namespace `argocd`) | vous la refaites à l'exercice 2 ; passer par `kubectl` évite d'avoir à se reconnecter à Argo CD |
| `envs/<prenom>` | dépôt GitOps, sur GitLab | votre environnement sera réécrit à l'exercice 2 |
| `~/gitops`, `~/application.yaml` | `bootstrap` | vous les recréez pendant l'atelier ; repartir d'une copie neuve évite les blocages de Git |

**En résumé :** on efface l'application, ses données et son dossier Git, pour retrouver la situation du tout premier passage. Argo CD lui-même n'est pas touché : il reste installé.

</details>

**À faire :** repartez d'un namespace vide, pour qu'Argo CD soit seul à gérer l'application.

**Terminal `bootstrap`**

```bash
# Supprime Padel365 s'il a été installé à la main (Atelier 03) ; sans effet sinon
kubectl delete namespace padel365-dev --ignore-not-found
# Recrée le namespace de l'application
kubectl create namespace padel365-dev
```

**À faire :** donnez au cluster le droit de tirer les images du registre de l'usine.

**Terminal `bootstrap`**

```bash
# Range votre jeton GitLab dans la variable JETON : collez-le, puis Entrée (rien ne s'affiche, c'est voulu)
read -s JETON
# Crée le secret d'accès au registre, utilisé par le chart (imagePullSecrets)
kubectl create secret docker-registry gitlab-registry -n padel365-dev \
  --docker-server=$REGISTRE --docker-username=<votre identifiant GitLab> --docker-password="$JETON"
```

**À faire :** récupérez le dépôt GitOps et placez-vous sur sa branche de départ, `main`.

**Terminal `bootstrap`**

```bash
# Revient dans le dossier personnel
cd ~
# Clone le dépôt GitOps (si Git répond « already exists », il est déjà cloné : passez à la ligne suivante)
git clone "$GITLAB_URL/padel365/gitops.git"
# Entre dans le dépôt
cd ~/gitops
# Récupère les branches à jour depuis GitLab
git fetch origin
# Se place sur la branche de départ, main (Git peut répondre « Already on 'main' » : c'est bon)
git switch main
# Met votre copie à jour avec la branche main de GitLab
git pull origin main
# Vérifie la branche : doit afficher main
git branch --show-current
# Liste le contenu du dépôt : charts (le chart) et envs (les dossiers des stagiaires)
ls
```

Git ne demande plus rien si vous avez enregistré vos identifiants (Atelier 01, étape 1) ; sinon, saisissez votre identifiant GitLab, puis votre **jeton** comme mot de passe.

---

## Exercice 1 : Se connecter à Argo CD

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Argo CD tourne **dans le cluster**, comme n'importe quelle application.
* C'est lui qui **tire** les changements depuis Git : aucun outil extérieur n'a besoin d'un accès au cluster.

</div>

### Étape 1 : Vérifier qu'Argo CD tourne

**À faire :** listez les pods d'Argo CD, puis son Service.

**Terminal `bootstrap`**

```bash
# Les composants d'Argo CD : tous doivent être Running, 1/1
kubectl get pods -n argocd
# Le Service de l'interface : la colonne PORT(S) contient 443:30443
kubectl get svc argocd-server -n argocd
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Sept pods `Running`, et un Service de type `NodePort` sur `443:30443`. Vos noms de pods, vos âges et vos adresses sont différents.

![Terminal bootstrap : les sept pods d'Argo CD Running, puis le Service argocd-server de type NodePort avec 443:30443](img/atelier06-argocd-pods.png)

</details>

<details class="warning" markdown>
<summary><strong>Pas de namespace <code>argocd</code>, ou des pods qui ne sont pas Running ?</strong></summary>

Le matin, le cluster vient de redémarrer : attendez une minute et relancez. Si `kubectl get pods -n argocd` répond `No resources found`, votre cluster a été créé avant l'ajout d'Argo CD au script : tapez `cluster-create` dans le terminal `bootstrap` (2 à 3 minutes). Il installe Argo CD sans toucher au reste du cluster. Sinon, appelez le formateur.

</details>

### Étape 2 : Se connecter

**À faire :** connectez le CLI `argocd` avec le compte `admin`.

**Terminal `bootstrap`**

```bash
# Affiche les nœuds avec leur adresse interne (colonne INTERNAL-IP)
kubectl get nodes -o wide
# Affiche le mot de passe initial d'admin, généré par Argo CD : copiez-le
argocd admin initial-password -n argocd
```

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Le mot de passe d'Argo CD : d'où vient-il ?</strong></p>

* **Identifiant :** toujours `admin`.
* **Mot de passe :** Argo CD l'a **tiré au hasard** à son installation, puis l'a rangé dans le cluster, dans un Secret nommé `argocd-initial-admin-secret`. Personne ne l'a choisi : ni vous, ni le formateur.
* **Le lire :** la commande ci-dessus. La **première ligne** affichée est le mot de passe ; la phrase en anglais qui suit conseille seulement de le changer.
* **Chacun le sien :** Argo CD est installé dans **votre** cluster : votre mot de passe est différent de celui de vos collègues.
* **Oublié ?** Relancez simplement `argocd admin initial-password -n argocd` : il s'affiche à nouveau, autant de fois que nécessaire.
* Il sert deux fois : pour `argocd login` ci-dessous, et pour l'interface web.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Quel nœud choisir pour <code>NOEUD</code> ?</strong></p>

`NOEUD` est l'adresse d'un des **trois nœuds de votre cluster** (`k8s-control`, `k8s-worker-1`, `k8s-worker-2`), où Argo CD a été installé. Prenez **n'importe lequel** : le Service `argocd-server` est de type `NodePort`, donc Argo CD répond sur le port `30443` de **chaque** nœud, même si ses pods tournent sur un autre. Kubernetes fait suivre la demande au bon pod.

Prenez bien l'adresse de la colonne **INTERNAL-IP** (elle commence par `172.31.` ou `10.`) : `bootstrap` est dans le même réseau AWS que le cluster et la joint directement. L'IP publique (colonne absente ici, visible dans la console AWS) ne sert qu'au navigateur.

</div>

**Terminal `bootstrap`**

```bash
# Range l'adresse d'un nœud du cluster dans NOEUD : remplacez 10.0.1.23 par une INTERNAL-IP affichée (n'importe lequel des 3)
NOEUD=10.0.1.23
# Connexion (--insecure : le certificat d'Argo CD est auto-signé) ; au mot de passe, collez celui copié
argocd login $NOEUD:30443 --username admin --insecure
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

`'admin:login' logged in successfully`. Le mot de passe est masqué sur la capture ; le vôtre s'affiche en clair.

![Terminal bootstrap : adresses internes des nœuds, mot de passe initial (masqué), puis connexion du CLI argocd réussie](img/atelier06-argocd-acces.png)

</details>

Ouvrez aussi l'interface dans votre navigateur : `https://<IP publique d'un nœud>:30443`, identifiant `admin`, même mot de passe, celui affiché par `argocd admin initial-password -n argocd` (acceptez l'avertissement de certificat). Les IP publiques se lisent dans la console AWS (**EC2** → **Instances**), comme dans l'annexe « Ouvrir une application du cluster dans votre navigateur » de l'Atelier 00. Gardez la page ouverte.

<details class="warning" markdown>
<summary><strong>Nouveau terminal ?</strong></summary>

La variable `NOEUD` disparaît avec le terminal : refaites `NOEUD=…` avec la même adresse.

</details>

---

## Exercice 2 : Connecter le dépôt et synchroniser

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une `Application` relie **une source** (dépôt, branche, dossier) à **une destination** (cluster, namespace).
* Sans automatisation, Argo CD **constate** l'écart mais attend votre ordre pour le combler.

</div>

### Étape 1 : Décrire votre environnement

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Pourquoi un dossier <code>envs/</code> et un fichier <code>values.yaml</code> ?</strong></p>

Le dépôt GitOps contient deux choses bien séparées :

```text
gitops/
├── charts/padel365/          LE CHART : comment déployer Padel365 (templates des Deployments, Services…)
│                             le même pour tout le monde ; on ne le modifie pas
└── envs/                     LES ENVIRONNEMENTS : ce qui change d'un déploiement à l'autre
    ├── lea/values.yaml       l'environnement de Léa
    ├── hugo/values.yaml      celui de Hugo
    └── <prenom>/values.yaml  le vôtre, que vous allez créer
```

* **Le chart** est le *modèle* (vu à l'Atelier 03) : il décrit **comment** déployer Padel365. Il est écrit une fois.
* **Le `values.yaml` d'un environnement** donne **les réglages propres à ce déploiement** : quelle version d'image (le *tag*), combien de répliques, quel port… Il est court : on n'y écrit que ce qui change.
* Argo CD **assemble les deux** : le chart, plus votre `values.yaml`, donnent les objets Kubernetes de **votre** Padel365. C'est l'équivalent de `helm install … -f values.yaml` de l'Atelier 03, mais fait par Argo CD à partir de Git.

**Pourquoi un dossier par stagiaire ?** Dans une entreprise, on aurait `envs/dev`, `envs/recette`, `envs/prod` : un dossier par environnement. Ici, chacun a le sien (`envs/<prenom>`) : tout le monde travaille dans le même dépôt sans toucher aux réglages des autres.

**Pourquoi c'est important pour la suite ?** Ce fichier devient **la commande de déploiement** : dans la partie « Pour aller plus loin », pour déployer la version 1.4.1, vous changerez simplement le tag dans `envs/<prenom>/values.yaml` et vous pousserez. Argo CD fera le reste.

`mkdir -p envs/<prenom>` crée votre dossier ; `micro envs/<prenom>/values.yaml` crée le fichier (vide) et l'ouvre pour que vous y écriviez vos réglages.

</div>

**À faire :** placez-vous dans le dépôt GitOps récupéré à l'étape 0, sur la branche `main`, puis créez votre dossier.

**Terminal `bootstrap`**

```bash
# Entre dans le dépôt GitOps (récupéré à l'étape 0)
cd ~/gitops
# Se place sur la branche main
git switch main
# Vérifie la branche : doit afficher main
git branch --show-current
# Vérifie votre identité Git ; si rien ne s'affiche, reprenez l'étape 1 de l'Atelier 01
git config user.name
# Crée votre dossier
mkdir -p envs/<prenom>
# Ouvre votre fichier de valeurs
micro envs/<prenom>/values.yaml
```

**À faire :** affichez l'adresse du registre de l'usine : vous allez la recopier dans le fichier.

**Terminal `bootstrap`**

```bash
# L'adresse du registre de l'usine, enregistrée à l'Atelier 00
echo $REGISTRE
```

Résultat attendu : une adresse comme `registry.44-217-239-104.sslip.io`. **C'est la valeur de `<registre>`** : copiez-la.

**À faire :** écrivez les valeurs de votre environnement. **Remplacez `<registre>` par sa valeur**, celle affichée par `echo $REGISTRE` : par exemple, `<registre>/padel365/padel365/api` devient `registry.44-217-239-104.sslip.io/padel365/padel365/api`.

| Réglage | Valeur |
| :--- | :--- |
| Secret d'accès au registre | `gitlab-registry` |
| API | 2 répliques, image `<registre>/padel365/padel365/api`, tag `1.4.0` |
| Frontend | image `<registre>/padel365/padel365/web`, tag `1.4.0`, Service `NodePort` sur `30365` |

<div class="admonition info" markdown>
<p class="admonition-title"><strong>« Secret d'accès au registre » : de quoi s'agit-il ?</strong></p>

Les images de Padel365 sont dans le **registre de l'usine**, qui est **privé** : pour télécharger une image, il faut un identifiant et un mot de passe, comme vous avec `docker login`.

Mais ici, ce n'est pas vous qui téléchargez l'image : ce sont les **nœuds du cluster**, au moment de démarrer les pods. Il faut donc leur donner ces identifiants. On les range dans un **Secret** Kubernetes, et on indique dans le chart le nom de ce Secret.

1. **Le Secret existe déjà** : vous l'avez créé à l'étape 0, avec votre identifiant GitLab et votre jeton. Son nom est `gitlab-registry` (`kubectl create secret docker-registry gitlab-registry …`).
2. **Dans votre `values.yaml`**, la clé `imagePullSecrets` (en anglais : « secrets pour tirer les images ») donne simplement **le nom** de ce Secret. Le chart le recopie dans chaque pod.

```yaml
imagePullSecrets:          # les Secrets à utiliser pour télécharger les images
  - name: gitlab-registry  # le nom du Secret créé à l'étape 0 (une liste : d'où le tiret)
```

Le mot de passe n'apparaît donc **jamais** dans Git : seul le **nom** du Secret y est écrit. Sans cette ligne, les pods restent en `ImagePullBackOff` : le registre refuse de donner l'image.

</div>

<details class="tip" markdown>
<summary><strong>Indice : où trouver le nom des clés ?</strong></summary>

`cat charts/padel365/values.yaml` : reprenez la même hiérarchie, et n'écrivez que ce qui change.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le squelette</strong></summary>

```yaml
imagePullSecrets:
  - name: ???            # le nom du Secret créé à l'étape 0
api:
  replicas: ???
  image:
    repo: ???
    tag: "???"
web:
  image:
    ???
  service:
    type: ???
    nodePort: ???
```

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Sur quelle branche travaillez-vous ?</strong></p>

| | Branche | Pourquoi |
| :--- | :--- | :--- |
| **sur `bootstrap`** (votre copie) | `main` : `git switch main` vous y place, `git branch --show-current` le vérifie | pas besoin d'en créer une autre |
| **sur GitLab** (où vous poussez) | `main` du dépôt `padel365/gitops` : `git push origin main` l'écrit en toutes lettres (`origin` = le dépôt sur GitLab) | c'est la branche qu'Argo CD lit (`targetRevision: main`, exercice 2, étape 3) |

Contrairement aux Ateliers 01 et 04, on ne crée **pas** de branche `feature/…` ni de Merge Request : chacun n'écrit que dans **son** dossier `envs/<prenom>`, donc personne ne touche aux fichiers des autres. Le formateur a autorisé les stagiaires à pousser directement sur `main` de **ce** dépôt uniquement. Comme tout le monde pousse sur la même branche, on récupère d'abord les commits des collègues (`git pull --rebase`) avant de publier.

**En résumé :** vous travaillez sur `main`, et vous poussez sur `main` du dépôt `gitops` ; votre dossier `envs/<prenom>` vous évite les conflits.

</div>

**À faire :** avant de publier, vérifiez que vous avez bien remplacé `<registre>` par la vraie adresse : c'est l'erreur la plus fréquente.

**Terminal `bootstrap`**

```bash
# Affiche les lignes des images : elles doivent commencer par l'adresse du registre (comme echo $REGISTRE), jamais par <registre>
grep -n "repo:" envs/<prenom>/values.yaml
```

Résultat attendu : deux lignes, `repo: registry.…/padel365/padel365/api` et `repo: registry.…/padel365/padel365/web`. Si vous lisez encore `<registre>`, rouvrez le fichier (`micro envs/<prenom>/values.yaml`) et corrigez : sinon, les pods ne pourront pas télécharger leurs images (`ImagePullBackOff`).

**À faire :** publiez votre environnement dans Git, sur la branche `main`.

**Terminal `bootstrap`**

```bash
# Prépare uniquement votre dossier
git add envs/<prenom>
# Crée le commit, sur votre branche locale main
git commit -m "env(<prenom>): padel365 1.4.0"
# Vérifie que vous êtes bien sur main avant de publier
git branch --show-current
# Intègre les commits de vos collègues, depuis la branche main de GitLab (origin)
git pull --rebase origin main
# Publie votre branche main vers la branche main du dépôt gitops, sur GitLab
git push origin main
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Seul votre dossier `envs/<prenom>` est dans le commit (`1 file changed`).

![Terminal bootstrap : commit env(lea), git pull --rebase à jour, puis push sur main du dépôt gitops](img/atelier06-gitops-push.png)

</details>

### Étape 2 : Connecter le dépôt à Argo CD

Le dépôt est privé : Argo CD a besoin de vos accès en lecture.

**À faire :** déclarez le dépôt dans Argo CD.

**Terminal `bootstrap`**

```bash
# Range le jeton dans JETON, comme à l'étape 0 (inutile si JETON est encore défini)
read -s JETON
# Enregistre le dépôt et ses identifiants dans Argo CD
argocd repo add "$GITLAB_URL/padel365/gitops.git" --username <votre identifiant GitLab> --password "$JETON"
# La colonne STATUS doit afficher Successful
argocd repo list
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Terminal bootstrap : dépôt gitops ajouté à Argo CD, statut Successful](img/atelier06-repo-list.png)

</details>

### Étape 3 : Créer l'application

**À faire :** écrivez la définition de l'application.

`Application` n'est pas un objet de base de Kubernetes : c'est le type ajouté par la **CRD** d'Argo CD (« Avant de commencer »). Il s'écrit et s'applique pourtant comme un `Deployment` : `apiVersion`, `kind`, `metadata`, `spec`.

**Terminal `bootstrap`**

```bash
# Ouvre un nouveau fichier, hors du dépôt
micro ~/application.yaml
```

| Champ | Ce qu'il faut obtenir |
| :--- | :--- |
| Type d'objet | `Application`, API `argoproj.io/v1alpha1` |
| Nom et namespace | `padel365-<prenom>`, dans `argocd` |
| Projet | `default` |
| Source | le dépôt GitOps `<GITLAB_URL>/padel365/gitops.git`, branche `main`, dossier du chart |
| Valeurs | votre fichier, par un chemin **relatif au chart** |
| Destination | le cluster où tourne Argo CD, namespace `padel365-dev` |

**Remplacez `<GITLAB_URL>` par sa valeur**, celle affichée par `echo $GITLAB_URL` : par exemple, `<GITLAB_URL>/padel365/gitops.git` devient `https://gitlab.44-217-239-104.sslip.io/padel365/gitops.git`.

<details class="tip" markdown>
<summary><strong>Indice : découvrir les champs</strong></summary>

`kubectl explain application.spec` puis `application.spec.source` et `application.spec.destination`. Un exemple proche est dans le cours.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le chemin relatif</strong></summary>

Depuis `charts/padel365`, remontez de deux niveaux (`../../`) pour atteindre `envs/`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : l'adresse du cluster local</strong></summary>

`https://kubernetes.default.svc`, dans `destination.server`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le squelette</strong></summary>

```yaml
apiVersion: ???
kind: ???
metadata:
  name: ???
  namespace: ???
spec:
  project: ???
  source:
    repoURL: ???
    targetRevision: ???
    path: ???
    helm:
      valueFiles:
        - ???
  destination:
    server: ???
    namespace: ???
```

</details>

**À faire :** créez l'application et regardez son état, sans rien synchroniser.

**Terminal `bootstrap`**

```bash
# Crée l'objet Application
kubectl apply -f ~/application.yaml
# Affiche (si l'état est encore vide, attendez dix secondes et relancez) l'état de l'application et de chaque objet
argocd app get padel365-<prenom>
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quels sont `Sync Status` et `Health Status` ? Pourquoi ?
2. Combien d'objets Kubernetes l'application contient-elle ?
3. Des pods tournent-ils déjà dans `padel365-dev` ?

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Sync Policy:        Manual
Sync Status:        OutOfSync from main (9e7b1ec)
Health Status:      Missing

GROUP  KIND         NAMESPACE     NAME          STATUS     HEALTH   HOOK  MESSAGE
       Secret       padel365-dev  padel365-db   OutOfSync  Missing
       Service      padel365-dev  padel365-api  OutOfSync  Missing
       Service      padel365-dev  padel365-db   OutOfSync  Missing
       Service      padel365-dev  padel365-web  OutOfSync  Missing
apps   Deployment   padel365-dev  padel365-api  OutOfSync  Missing
apps   Deployment   padel365-dev  padel365-web  OutOfSync  Missing
apps   StatefulSet  padel365-dev  padel365-db   OutOfSync  Missing
```

Dans l'interface web, la tuile `padel365-<prenom>` montre le même état :

![Application padel365-adam dans Argo CD avant synchronisation : APP HEALTH Missing, SYNC STATUS OutOfSync, 7 objets OutOfSync](img/atelier06-argocd-outofsync.png)

</details>

### Étape 4 : Synchroniser

**À faire :** donnez l'ordre de synchroniser, attendez que l'application soit saine, puis vérifiez.

**Terminal `bootstrap`**

```bash
# Ordre de synchronisation : Argo CD crée dans le cluster ce que Git décrit
argocd app sync padel365-<prenom>
# Attend que l'application soit saine (240 secondes au plus)
argocd app wait padel365-<prenom> --health --timeout 240
# Les pods : 2 API, 1 site, 1 base, tous Running
kubectl get pods -n padel365-dev
# La version déployée, à travers le site (port 30365)
curl http://$NOEUD:30365/api/version
```

| Commande | Ce qu'elle fait |
| :--- | :--- |
| `argocd app sync` | applique Git au cluster, **une fois**, maintenant |
| `argocd app wait --health --timeout 240` | rend la main quand les pods sont prêts (`Healthy`), ou échoue au bout de 4 minutes |
| `kubectl get pods` | vérifie que les 4 pods tournent |
| `curl …/api/version` | interroge l'API à travers le site : la version déployée |

**En résumé :** on ordonne la synchronisation, on attend qu'elle aboutisse, puis on vérifie que l'application répond.

Résultat attendu : `Synced` et `Healthy`, 4 pods `Running`, et `"commit":"1.4.0"`. Un pod de l'API peut afficher `RESTARTS 1` : il a démarré avant la base de données ; c'est normal.

Dans l'interface web, ouvrez la tuile `padel365-<prenom>` : l'arbre relie chaque Deployment à ses pods.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Application padel365-adam dans Argo CD après synchronisation : Healthy, Synced, Sync OK ; chaque Deployment est relié à son ReplicaSet puis à ses pods](img/atelier06-argocd-synced-healthy.png)

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Le même résultat dans le terminal :

![Terminal bootstrap : synchronisation réussie, application Synced et Healthy, quatre pods Running, puis /api/version](img/atelier06-sync-sain.png)

</details>

<details class="tip" markdown>
<summary><strong>Indice : l'application reste <code>Progressing</code> ou <code>Degraded</code></strong></summary>

* `ImagePullBackOff` dans `kubectl get pods` : adresse du registre, tag ou secret `gitlab-registry` erronés (`kubectl describe pod -n padel365-dev <pod>`).
* `ComparisonError` dans `argocd app get` : chemin `valueFiles` faux, ou dossier `envs/<prenom>` non poussé.

</details>

---

## Exercice 3 : Observer la réconciliation

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une modification faite hors de Git s'appelle une **dérive** : Argo CD la voit immédiatement.
* Avec **self-heal**, il l'annule : Git est la seule façon de changer le cluster.

</div>

### Étape 1 : Provoquer une dérive

**À faire :** passez l'API à 5 répliques **sans passer par Git**, puis demandez à Argo CD ce qu'il en pense.

**Terminal `bootstrap`**

```bash
# Modification à la main : 5 exemplaires de l'API au lieu de 2
kubectl scale deploy/padel365-api -n padel365-dev --replicas=5
# L'état de l'application : elle n'est plus conforme
argocd app get padel365-<prenom>
# L'écart, ligne par ligne, entre le cluster et Git
argocd app diff padel365-<prenom>
```

| Commande | Ce qu'elle fait |
| :--- | :--- |
| `kubectl scale … --replicas=5` | change le nombre d'exemplaires **directement dans le cluster**, sans toucher à Git : c'est une **dérive** |
| `argocd app get` | l'état de l'application : elle passe à `OutOfSync` |
| `argocd app diff` | les lignes qui diffèrent : `<` ce qu'il y a dans le **cluster**, `>` ce que dit **Git** |

**En résumé :** Argo CD **voit** l'écart, mais ne le corrige pas encore : la synchronisation est manuelle.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quel est le statut de l'application ? Argo CD a-t-il corrigé l'écart ?
2. Dans le `diff`, quelle valeur est dans Git ? Dans le cluster ?

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Dans le `diff`, la ligne `<` est le cluster, la ligne `>` est Git.

![Terminal bootstrap : API passée à 5 répliques, application OutOfSync, le diff montre replicas 5 dans le cluster et 2 dans Git](img/atelier06-derive.png)

</details>

### Étape 2 : Activer l'automatisation

**À faire :** activez la synchronisation automatique, **avec** réparation des dérives et suppression de ce qui disparaît de Git.

**Terminal `bootstrap`**

```bash
# Synchronisation automatique + réparation des dérives + suppression de ce qui disparaît de Git
argocd app set padel365-<prenom> --sync-policy automated --self-heal --auto-prune
```

| Option | Ce qu'elle fait |
| :--- | :--- |
| `--sync-policy automated` | Argo CD applique Git **tout seul**, sans attendre votre ordre |
| `--self-heal` | il **annule** les modifications faites à la main (les dérives) |
| `--auto-prune` | il **supprime** du cluster ce qui a disparu de Git |

**En résumé :** désormais, le cluster suit Git automatiquement, et toute modification à la main est défaite.

**À faire :** observez l'API revenir à 2 exemplaires, puis supprimez le site à la main et regardez-le revenir.

**Terminal `bootstrap`**

```bash
# L'API : revient à 2/2 (si vous lisez encore 3/5 ou 5/5, attendez une minute et relancez)
kubectl get deploy padel365-api -n padel365-dev
# Supprime le site à la main
kubectl delete deploy padel365-web -n padel365-dev
# Le site : il est déjà revenu (colonne AGE : quelques secondes)
kubectl get deploy -n padel365-dev
```

<details class="tip" markdown>
<summary><strong>Indice : le déclarer dans le YAML</strong></summary>

La même chose s'écrit dans `application.yaml`, sous `spec.syncPolicy.automated` : `kubectl explain application.spec.syncPolicy.automated`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : l'API est encore à 5 répliques</strong></summary>

La réparation n'est pas instantanée : Argo CD vérifie le cluster à intervalles réguliers. Attendez une minute, puis relancez `kubectl get deploy padel365-api -n padel365-dev` : la colonne `READY` revient à `2/2`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Combien de répliques a l'API ? Qui a fait ce changement ?
2. Un collègue veut corriger la production en urgence avec `kubectl edit`. Que va-t-il se passer ? Que doit-il faire à la place ?

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

L'âge du Deployment `padel365-web` (15 s) montre qu'il vient d'être recréé par Argo CD.

![Terminal bootstrap : automatisation activée, l'API revient à 2 répliques, le frontend supprimé est recréé en quelques secondes](img/atelier06-self-heal.png)

</details>

Pour recommencer l'atelier depuis le début, suivez l'encadré « 🔄 Repartez de zéro » de l'étape 0.

---

## Pour aller plus loin (facultatif) : déployer et revenir en arrière par Git

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Facultatif</strong></p>

Cette partie n'est pas obligatoire : faites-la si vous avez terminé les exercices 1 à 3 en avance. Elle montre la suite logique du GitOps : **déployer une nouvelle version**, puis **revenir en arrière**, uniquement par des commits Git.

</div>

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Déployer = **committer**. Revenir en arrière = **`git revert`**. L'historique Git est le journal des déploiements.

</div>

### Étape 1 : Déployer la version 1.4.1

**À faire :** déployez la version `1.4.1` de l'API et du frontend **uniquement avec Git** (message `deploy(<prenom>): padel365 1.4.1`), en intégrant d'abord les commits de vos collègues. Faites relire Git à Argo CD sans attendre, puis prouvez que la nouvelle version tourne et affichez l'historique des déploiements.

<details class="tip" markdown>
<summary><strong>Indice : pousser sans écraser les autres</strong></summary>

`git pull --rebase origin main` avant `git push origin main` : vous intégrez d'abord les commits de vos collègues.

</details>

<details class="tip" markdown>
<summary><strong>Indice : relire Git tout de suite</strong></summary>

`argocd app get` accepte une option de rafraîchissement ; attendez 20 s, puis `argocd app wait` avec `--sync` et `--health`.

</details>

Le champ `commit` de `/api/version` doit avoir changé (`1.4.1`) ; le champ `version` vient du code de l'API et reste `1.4.0`.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Terminal bootstrap : commit deploy(lea) 1.4.1 poussé, application Synced et Healthy, /api/version indique le commit 1.4.1, historique à deux déploiements](img/atelier06-deploy-141.png)

</details>

### Étape 2 : Revenir en arrière

La version 1.4.1 pose problème : revenez à la précédente.

**À faire :** revenez à la version précédente **sans supprimer de commit**, publiez, puis vérifiez `/api/version`.

<details class="tip" markdown>
<summary><strong>Indice : annuler un commit partagé</strong></summary>

Vu à l'Atelier 01 et dans le cours : une commande crée le commit inverse. `git log --oneline` donne son identifiant ; `--no-edit` évite l'éditeur.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Essayez `argocd app rollback padel365-<prenom> 1`. Que répond Argo CD ? Pourquoi est-ce logique en GitOps ?
2. Comment sauriez-vous, dans un an, qui a déployé la 1.4.1 et quand elle a été retirée ?
3. Dans le `Jenkinsfile` de Padel365, l'étape « Déployer (GitOps) » n'utilise ni `kubectl` ni `helm`. Que fait-elle, et quel avantage de sécurité en tirez-vous ?

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Le retour arrière est un **nouveau** déploiement (ID 2) : l'historique garde la trace du 1.4.1.

![Terminal bootstrap : git revert du commit 1.4.1, push, /api/version revenu à 1.4.0, troisième entrée dans l'historique, rollback refusé car l'automatisation est active](img/atelier06-revert.png)

</details>


---

## À retenir

* En GitOps, **Git décrit l'état voulu** ; un agent dans le cluster y ramène la réalité en continu.
* `OutOfSync` signale un écart ; **self-heal** l'annule ; **prune** supprime ce qui a disparu de Git.
* Déployer = committer, revenir en arrière = `git revert` : tout est tracé, relu et rejouable.
* La CI (Jenkins) n'a **aucun accès au cluster** : elle écrit un tag dans Git, Argo CD fait le reste.

Déployer ne prend plus qu'un commit. Mais on livre désormais aussi vite… les failles. L'Atelier 07 ajoute des **garde-fous de qualité et de sécurité** dans le pipeline.

---

## Critères de Validation (Checklist)

- [ ] `argocd repo list` affiche `Successful` pour le dépôt `gitops`.
- [ ] `argocd app get padel365-<prenom>` affiche `Synced` et `Healthy`.
- [ ] Un Deployment supprimé à la main réapparaît seul.
- [ ] *(Facultatif, « Pour aller plus loin »)* `/api/version` a changé après votre commit, puis est revenu à sa valeur après `git revert`.
- [ ] *(Facultatif)* `argocd app history padel365-<prenom>` montre au moins 3 déploiements.

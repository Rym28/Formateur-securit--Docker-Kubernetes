# Atelier 03 : Orchestration de conteneurs avec Kubernetes et Helm

### Objectifs Pédagogiques :
* **Identifier** dans des manifestes Kubernetes le rôle d'un Deployment, d'un Service et d'un StatefulSet.
* **Compléter** un template Helm à partir des valeurs du chart (`.Values`).
* **Paramétrer** un déploiement par un fichier de valeurs personnel superposé aux valeurs d'environnement.
* **Déployer** Padel365 sur le cluster en une **release** Helm, **vérifier** la version servie et **constater** que Kubernetes remplace un pod supprimé.
* **Réagir** à une livraison défectueuse : vérifier que le service continue, puis revenir à la révision saine (`helm rollback`).
* **Calculer** les ressources réservées par le déploiement et **expliquer** leur effet sur le coût du cluster.

> Programme MG7080 : chapitre 4 « Orchestration de conteneurs avec Kubernetes et Helm » · Objectif 3

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) : AWS CloudShell, `ssh bootstrap`, cluster `k8s-control`, `k8s-worker-1`, `k8s-worker-2` à l'état `Ready`. `kubectl` et `helm` sont prêts sur `bootstrap`.
* **Fournis par le formateur :** votre identifiant GitLab. Dans un fichier YAML, `$REGISTRE` n'est pas remplacé : écrivez à la place de `<REGISTRE>` l'adresse affichée par `echo $REGISTRE`.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `pratique-4.2-depart`.
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**.

</div>

---

## Contexte Métier

À l'Atelier 02, Padel365 est devenu un ensemble d'images Docker (API, frontend) lancées par Docker Compose : plus de « ça marche sur mon poste ». Mais Compose tourne sur **un seul hôte**. Si la machine tombe, Padel365 tombe ; si un conteneur plante, personne ne le relance ; et le samedi soir, quand tous les joueurs saisissent leurs matchs en même temps, impossible d'ajouter une copie de l'API.

L'équipe passe sur le cluster Kubernetes :

1. **Kubernetes** maintient l'état demandé : nombre de répliques, redémarrage automatique, répartition sur les nœuds.
2. **Helm** emballe tous les manifestes de Padel365 dans un **chart** paramétrable : le même chart sert pour `dev` et pour la production, seules les **valeurs** changent.

| Terme Helm | Ce que c'est pour Padel365 |
| :--- | :--- |
| **Chart** | Le dossier `charts/padel365` : les manifestes de Padel365 transformés en **templates** |
| **Values** | Les réglages injectés dans les templates : répliques, images, ressources, type de Service |
| **Release** | Une installation du chart dans le cluster, ici `padel365` dans `padel365-dev` |
| **Révision** | Chaque installation, mise à jour ou retour arrière d'une release, numérotée |

Votre mission : compléter le chart, le paramétrer pour votre cluster, déployer Padel365 dans le namespace `padel365-dev`, puis survivre à une mauvaise livraison.

```text
helm upgrade --install  ->  Deployment padel365-api (2 répliques) + Service
                            Deployment padel365-web (1 réplique)  + Service NodePort 30365
                            StatefulSet padel365-db (PostgreSQL)  + Service + volume
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **C'est vous qui écrivez.** Un tableau vous dit ce qu'il faut obtenir ; les encadrés **« Indice »** vous aident par paliers. Cherchez d'abord. Une commande déjà vue n'est plus donnée : retrouvez-la dans le cours ou avec `--help`.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez.
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter (`Ctrl+C` / `Ctrl+V` pour copier-coller, la souris pour sélectionner). Dans CloudShell, collez avec `Ctrl+Maj+V`.

</div>

---

## Étape 0 : Préparer le terminal `bootstrap`

**À faire :** ouvrez le terminal `bootstrap` depuis CloudShell.

**AWS CloudShell**

```bash
# Ouvre un terminal sur la machine bootstrap (sortie : exit)
ssh bootstrap
```

**À faire :** vérifiez que le cluster est prêt, puis récupérez Padel365 sur la branche de départ.

**Terminal `bootstrap`**

```bash
# Vérifie que les 3 nœuds du cluster sont Ready
kubectl get nodes
# Clone le dépôt Padel365 (identifiants enregistrés à l'Atelier 01 ; sinon : identifiant GitLab, puis jeton)
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365-k8s
# Se place dans le dépôt
cd ~/padel365-k8s
# Bascule sur la branche de départ de l'atelier
git switch pratique-4.2-depart
# Liste les manifestes bruts, le chart et ses templates
ls k8s charts/padel365 charts/padel365/templates
```

Git ne demande plus rien si vous avez enregistré vos identifiants (Atelier 01, étape 1) ; sinon, saisissez votre identifiant GitLab, puis votre **jeton d'accès** comme mot de passe. Les 3 nœuds doivent être `Ready`.

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** supprimez la release, le namespace et le clone de l'atelier précédent.

**Terminal `bootstrap`**

```bash
# Désinstalle la release Helm
helm uninstall padel365 -n padel365-dev
# Supprime le namespace et ce qui reste dedans (volume de la base)
kubectl delete namespace padel365-dev
# Supprime le clone local
rm -rf ~/padel365-k8s
```

Puis reprenez l'étape 0.

</details>

---

## Exercice 1 : Lire les objets Kubernetes de Padel365

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un **Deployment** maintient N copies identiques d'un pod ; un **Service** leur donne une adresse stable ; un **StatefulSet** garde à la base de données son identité et son disque.
* Les **requests** réservent des ressources sur un nœud : ce sont elles qui remplissent le cluster, donc la facture.

</div>

### Étape 1 : Les manifestes « à la main »

Le dossier `k8s/` contient Padel365 écrit en manifestes Kubernetes bruts :

**À faire :** lisez le manifeste de l'API, puis listez les types d'objets de Padel365.

**Terminal `bootstrap`**

```bash
# Affiche le Deployment et le Service de l'API
cat k8s/api.yaml
# Liste les types d'objets (kind) de tous les manifestes
grep -n "kind:" k8s/*.yaml
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quels types d'objets (`kind`) Padel365 utilise-t-il ? Lequel garde les données de la base ?
2. Dans `k8s/api.yaml`, comment le Service `padel365-api` trouve-t-il les pods de l'API ?
3. Pour déployer ces manifestes en production avec 3 répliques et un autre mot de passe, que faudrait-il faire ?

</div>

### Étape 2 : Le chart Helm

Le chart `charts/padel365/` produit les mêmes objets, mais ses templates lisent leurs réglages dans des fichiers de **valeurs** :

**À faire :** placez-vous dans le chart, puis lisez sa carte d'identité et ses valeurs.

**Terminal `bootstrap`**

```bash
# Se place dans le chart (toutes les commandes suivantes partent d'ici)
cd ~/padel365-k8s/charts/padel365
# Affiche l'identité du chart : nom, version, appVersion
cat Chart.yaml
# Affiche les valeurs par défaut
cat values.yaml
# Affiche les valeurs propres à l'environnement dev
cat values-dev.yaml
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Combien de répliques de l'API `values.yaml` prévoit-il ? Et `values-prod.yaml` (`grep -A2 "^api:" values-prod.yaml`) ?
2. Quelle est la différence entre `version` et `appVersion` dans `Chart.yaml` ?
3. Quelle quantité de mémoire une réplique de l'API **réserve**-t-elle (`requests`) ? Jusqu'où peut-elle **monter** (`limits`) ?

</div>

---

## Exercice 2 : Compléter le template de l'API

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un template Helm est un manifeste Kubernetes où certaines valeurs sont remplacées par des expressions `{{ … }}`, calculées au déploiement.
* `.Values.api.replicas` lit une valeur ; deux lectures peuvent se coller (`repo:tag`) ; `toYaml` recopie tout un bloc.

</div>

### Étape 1 : Repérer les trous

Le template `templates/web-deployment.yaml` est complet : il vous sert de modèle. Dans `templates/api-deployment.yaml`, plusieurs parties ont été remplacées par `???` :

**À faire :** repérez les trous du template de l'API et les expressions du modèle `web`.

**Terminal `bootstrap`**

```bash
# Affiche les lignes à compléter, avec leur numéro
grep -n "???" templates/api-deployment.yaml
# Affiche les expressions Helm du template web, qui sert de modèle
grep -n "{{" templates/web-deployment.yaml
```

### Étape 2 : Les compléter

**À faire :** ouvrez le template de l'API et remplacez chaque `???` comme indiqué dans le tableau ci-dessous.

**Terminal `bootstrap`**

```bash
# Ouvre le template de l'API dans l'éditeur
micro templates/api-deployment.yaml
```

Remplacez chaque `???` :

| Emplacement | Ce qu'il faut obtenir |
| :--- | :--- |
| `replicas` | le nombre de répliques de l'API, lu dans les valeurs |
| `image` | l'image complète de l'API : `repo`, deux-points, `tag`, lus dans les valeurs, entre guillemets |
| port du conteneur | nommé `http`, 8080 |
| `SPRING_DATASOURCE_USERNAME` | l'utilisateur de la base, lu dans les valeurs, entre guillemets |
| `resources` | tout le bloc de l'API, recopié depuis les valeurs |

<details class="tip" markdown>
<summary><strong>Indice : trois expressions ont un modèle</strong></summary>

Cherchez dans `templates/web-deployment.yaml` celles de `replicas`, `image` et `resources`, et visez `api`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : mettre une valeur entre guillemets</strong></summary>

`{{ .Values.… | quote }}`. Le nom de la clé est dans `values.yaml`, sous `db`.

</details>

### Étape 3 : Vérifier le rendu sans rien déployer

**À faire :** vérifiez qu'il ne reste aucun `???`, que le chart est valide, et que le Deployment de l'API est bien rendu.

**Terminal `bootstrap`**

```bash
# Compte les ??? restants : doit afficher 0 (helm lint ne les détecte pas)
grep -c "???" templates/api-deployment.yaml
# Vérifie la structure et la syntaxe du chart
helm lint .
# Génère le seul Deployment de l'API, sans rien installer
helm template padel365 . --show-only templates/api-deployment.yaml
```

Résultat attendu : `1 chart(s) linted, 0 chart(s) failed`, puis, dans le manifeste affiché, `replicas: 1`, l'image `registry.usine.local/padel365/padel365/api:1.4.0` (adresse d'exemple du chart) et les mémoires `256Mi` / `512Mi`.

`helm template` remplit les templates et affiche les manifestes obtenus, **sans** contacter le cluster. Changez une valeur à la volée :

**À faire :** générez le même manifeste avec 4 répliques, sans rien installer.

**Terminal `bootstrap`**

```bash
# Remplace une valeur à la volée avec --set : repérez la ligne replicas
helm template padel365 . --show-only templates/api-deployment.yaml --set api.replicas=4
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelles expressions Helm avez-vous écrites ? À quoi sert `quote` ?
2. Qu'est devenue l'expression `{{- include "padel365.labels" . | nindent 4 }}` dans le manifeste généré ? Quel intérêt présente ce bloc commun ?
3. Quelle ligne a changé avec `--set api.replicas=4` ?

</div>

<details class="tip" markdown>
<summary><strong>Indice : <code>helm lint</code> échoue, ou le rendu est faux</strong></summary>

* `helm lint` **ne détecte pas** un `???` oublié : `replicas: ???` reste du YAML valide. Vérifiez avec `grep -c "???" templates/api-deployment.yaml`, qui doit afficher `0`.
* `error converting YAML to JSON` : une ligne remplacée n'a plus la bonne indentation. Comparez avec `web-deployment.yaml`.
* `nil pointer evaluating … .Values.api.resource` : faute de frappe dans le chemin de la valeur (`resources` avec un `s`).

</details>

---

## Exercice 3 : Paramétrer les valeurs pour votre cluster

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Plusieurs fichiers `-f` se superposent : le **dernier** l'emporte, clé par clé. On ne modifie jamais le chart pour un cas particulier, on ajoute un fichier de valeurs.

</div>

### Étape 1 : Écrire vos valeurs

`values-dev.yaml` donne les réglages communs à tous les environnements de développement. Vos valeurs y ajoutent ce qui est propre à votre cluster :

**À faire :** créez `~/mes-valeurs.yaml`, hors du chart, qui obtient ceci et **rien de plus** :

| Besoin | Valeur |
| :--- | :--- |
| Accès au registre privé | le secret `gitlab-registry`, que vous créez à l'étape 2 (clé `imagePullSecrets`, en tête du fichier) |
| API | 2 répliques ; image `<REGISTRE>/padel365/padel365/api` (le tag vient d'ailleurs) |
| Frontend | image `<REGISTRE>/padel365/padel365/web` ; Service `NodePort` sur `30365` |

**Terminal `bootstrap`**

```bash
# Affiche l'adresse du registre de l'usine : c'est elle qui remplace <REGISTRE>
echo $REGISTRE
# Crée et ouvre votre fichier de valeurs, dans votre dossier personnel (hors du chart)
micro ~/mes-valeurs.yaml
```

Dans un fichier YAML, `$REGISTRE` n'est pas remplacé : recopiez l'adresse affichée. Avec le registre `registry.44-217-239-104.sslip.io`, la ligne de l'image de l'API s'écrit :

```yaml
    repo: registry.44-217-239-104.sslip.io/padel365/padel365/api
```

Pas de `:1.4.0` à la fin : le tag est une autre clé, déjà donnée par `values-dev.yaml`.

<details class="tip" markdown>
<summary><strong>Indice : où sont les clés ?</strong></summary>

Dans `values.yaml` : recopiez la **hiérarchie**, pas les valeurs qui ne changent pas.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le squelette</strong></summary>

```yaml
imagePullSecrets:
  - name: ???
api:
  replicas: ???
  image:
    repo: ???
web:
  image:
    repo: ???
  service:
    type: ???
    nodePort: ???
```

</details>

### Étape 2 : Donner au cluster l'accès au registre

Le registre de l'usine est **privé** : sans identifiants, chaque nœud se voit refuser le téléchargement des images (`ErrImagePull`, puis `ImagePullBackOff`). Kubernetes lit ces identifiants dans un **Secret** de type `docker-registry`, que le chart cite par `imagePullSecrets`. Le jeton est celui de l'Atelier 00 (portée `read_registry`).

**À faire :** créez le namespace, puis le secret d'accès au registre, sans écrire votre jeton en clair dans l'historique du terminal.

**Terminal `bootstrap`**

```bash
# Crée le namespace de l'application (Helm le réutilisera)
kubectl create namespace padel365-dev
# Range votre jeton GitLab dans la variable JETON : collez-le, puis Entrée (rien ne s'affiche, c'est voulu)
read -s JETON
# Enregistre vos identifiants du registre dans un Secret du namespace
kubectl create secret docker-registry gitlab-registry -n padel365-dev   --docker-server=$REGISTRE --docker-username=<identifiant GitLab> --docker-password="$JETON"
# Vérifie que le Secret existe et qu'il est du bon type
kubectl get secret gitlab-registry -n padel365-dev
```

Résultat attendu : `secret/gitlab-registry created`, puis une ligne `gitlab-registry   kubernetes.io/dockerconfigjson   1`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi le secret doit-il être dans le namespace `padel365-dev`, et pas dans `default` ?
2. Sur `bootstrap`, une simple connexion (`docker login`) suffit pour télécharger une image du registre. Pourquoi ne suffit-elle pas pour les nœuds du cluster ?

</div>

### Étape 3 : Vérifier la fusion des valeurs

**À faire :** **sans rien installer**, générez le chart avec `values-dev.yaml` puis vos valeurs, et contrôlez les répliques, les images et le NodePort.

**Terminal `bootstrap`**

```bash
# Se place dans le chart (si ce n'est pas déjà le cas)
cd ~/padel365-k8s/charts/padel365
# Génère le Deployment de l'API avec les deux fichiers de valeurs : le dernier -f l'emporte
helm template padel365 . -f values-dev.yaml -f ~/mes-valeurs.yaml --show-only templates/api-deployment.yaml
# Génère le Deployment du frontend
helm template padel365 . -f values-dev.yaml -f ~/mes-valeurs.yaml --show-only templates/web-deployment.yaml
# Génère les Services : repérez le type et le nodePort de padel365-web
helm template padel365 . -f values-dev.yaml -f ~/mes-valeurs.yaml --show-only templates/services.yaml
```

Rien n'est envoyé au cluster : `helm template` affiche seulement les manifestes calculés. `--show-only` limite la sortie à un seul template.

Résultat attendu : `replicas: 2` pour l'API, vos deux images avec le tag `1.4.0`, et le Service en `NodePort` sur `30365`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vous n'avez pas écrit de `tag` dans `mes-valeurs.yaml`. D'où vient le `1.4.0` des images ?
2. Que se passerait-il si vous inversiez l'ordre : `-f ~/mes-valeurs.yaml -f values-dev.yaml` ?
3. Pourquoi ne pas modifier directement `values.yaml` pour votre cluster ?

</div>

---

## Exercice 4 : Déployer et vérifier

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Helm installe tous les objets en une **release**, versionnée : chaque `upgrade` crée une révision, et `rollback` rejoue une révision précédente de **toute** l'application.
* Kubernetes compare en permanence l'état réel à l'état demandé et **corrige** l'écart.

</div>

### Étape 1 : Installer la release

**À faire :** installez la release `padel365` dans le namespace `padel365-dev` (créé à l'exercice 3), avec vos deux fichiers de valeurs, par une commande **relançable**. Suivez le démarrage des pods en continu.

<details class="tip" markdown>
<summary><strong>Indice : la commande relançable</strong></summary>

`helm upgrade` avec l'option qui installe la release si elle n'existe pas encore : `helm upgrade --help`. Le namespace existe déjà (exercice 3).

</details>

<details class="tip" markdown>
<summary><strong>Indice : suivre en continu</strong></summary>

`kubectl get pods` avec `--watch`, sans oublier le namespace.

</details>

Attendez que les 4 pods soient `Running` et `READY 1/1` (moins d'une minute en général), puis `Ctrl+C`.

<details class="tip" markdown>
<summary><strong>Indice : un pod ne démarre pas</strong></summary>

* `ErrImagePull` / `ImagePullBackOff` : `kubectl describe pod -n padel365-dev <pod>` affiche la raison. `not found` : adresse du registre ou tag erronés dans `~/mes-valeurs.yaml`. `unauthorized` ou `access forbidden` : le secret `gitlab-registry` manque, est dans un autre namespace, ou porte un jeton erroné (exercice 3, étape 2) ; corrigez-le, puis supprimez les pods en erreur pour qu'ils retentent.
* `padel365-db-0` reste `Pending` : `kubectl get pvc -n padel365-dev` ; le volume attend la StorageClass `local-path` de l'Atelier 00 (`kubectl get storageclass`).
* `padel365-api` reste en `0/1` au début : c'est la **sonde readiness** du chart. Toutes les 5 secondes, Kubernetes demande à l'API si elle est prête (`/actuator/health/readiness`) ; tant que Spring Boot démarre (jusqu'à une minute), la réponse est non, le pod reste en `0/1` et ne reçoit aucun trafic. `kubectl describe pod -n padel365-dev <pod>` le montre dans les `Events` (`Readiness probe failed`). Un ou deux redémarrages (`RESTARTS` à 1 ou 2) dans la première minute sont normaux : l'API démarre avant que PostgreSQL accepte les connexions, s'arrête, et Kubernetes la relance jusqu'à ce que la base soit prête. Si les redémarrages continuent ou si le pod reste en `0/1` au-delà de deux minutes, `kubectl logs -n padel365-dev deploy/padel365-api` en donne la raison.

</details>

### Étape 2 : Vérifier la version servie

**À faire :** vérifiez la release, puis interrogez l'API à travers le frontend.

**Terminal `bootstrap`**

```bash
# Affiche la release, sa révision et son statut
helm list -n padel365-dev
# Affiche les Services : le frontend est en NodePort 30365
kubectl get svc -n padel365-dev
# Affiche les nœuds avec leur adresse interne (colonne INTERNAL-IP)
kubectl get nodes -o wide
```

**À faire :** rangez l'adresse interne d'un nœud dans la variable `NOEUD`, puis interrogez l'API à travers le NodePort du frontend.

**Terminal `bootstrap`**

```bash
# Remplacez 10.0.1.23 par une INTERNAL-IP affichée ci-dessus
NOEUD=10.0.1.23
# Demande la version déployée au frontend (NodePort 30365), qui relaie /api vers l'API
curl $NOEUD:30365/api/version
```

Résultat attendu : `{"application":"padel365-api","version":"1.4.0","commit":"1.4.0"}`. La variable `NOEUD` resservira à l'étape 4 ; elle disparaît si vous fermez le terminal (refaites alors `NOEUD=…`).

Pour l'ouvrir dans votre navigateur : `http://<IP publique d'un nœud>:30365`. Les IP publiques des nœuds se lisent dans la console AWS (**EC2** → **Instances**), comme dans l'annexe « Ouvrir une application du cluster dans votre navigateur » de l'Atelier 00. Si le réseau de votre entreprise bloque les NodePorts, utilisez le secours par le port 80 de la même annexe (encadré « Secours ») avec la fin de commande `-n padel365-dev svc/padel365-web 80:80`.

### Étape 3 : Supprimer un pod de l'API

Ouvrez un **deuxième** terminal `bootstrap` (nouvel onglet CloudShell, puis `ssh bootstrap`).

**À faire :** dans le deuxième terminal, surveillez les pods de l'API.

**Terminal `bootstrap`** (deuxième terminal)

```bash
# Suit en continu les pods de l'API et leur nœud (Ctrl+C pour arrêter)
kubectl get pods -n padel365-dev -l app=padel365-api -o wide --watch
```

**À faire :** dans le premier terminal, supprimez **un** des deux pods de l'API (copiez son nom dans la colonne `NAME`), puis regardez le Deployment et son ReplicaSet.

**Terminal `bootstrap`**

```bash
# Liste les pods de l'API
kubectl get pods -n padel365-dev -l app=padel365-api
# Supprime un pod : remplacez <nom-du-pod> par un nom affiché (la commande rend la main quand il est arrêté)
kubectl delete pod -n padel365-dev <nom-du-pod>
# Affiche le Deployment et le ReplicaSet qu'il pilote
kubectl get deploy,rs -n padel365-dev -l app=padel365-api
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Que montre le deuxième terminal juste après la suppression ? Qui a recréé le pod manquant : le Deployment ou le ReplicaSet ?
2. Sur quels nœuds tournent les deux répliques ? Kubernetes garantit-il qu'elles soient sur deux nœuds différents ?
3. Avec Docker Compose sur un seul hôte (Atelier 02), que se serait-il passé si ce conteneur s'était arrêté ? Et si l'hôte s'était arrêté ?

</div>

### Étape 4 : Subir une livraison défectueuse

Une nouvelle version de l'API est livrée avec une étiquette d'image erronée. `--reuse-values` garde toutes les valeurs de la révision en cours et n'en change qu'une :

**À faire :** livrez une image qui n'existe pas, puis regardez l'historique de la release, les pods et le service.

**Terminal `bootstrap`**

```bash
# Met à jour la release en ne changeant que le tag de l'image de l'API
helm upgrade padel365 . -n padel365-dev --reuse-values --set api.image.tag=1.4.1-introuvable
# Affiche les révisions de la release
helm history padel365 -n padel365-dev
# Affiche les pods de l'API : anciens et nouveau
kubectl get pods -n padel365-dev -l app=padel365-api
# Vérifie que Padel365 répond toujours
curl $NOEUD:30365/api/version
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quel statut prend le nouveau pod de l'API ? Les deux anciens pods tournent-ils toujours ? Padel365 répond-il encore ?
2. Avec 2 répliques, la stratégie de mise à jour par défaut d'un Deployment (`maxUnavailable: 25%`, arrondi à l'entier inférieur) autorise combien de pods indisponibles ? Qu'en concluez-vous ?
3. `helm history` marque la révision 2 `deployed`, alors qu'un pod est en erreur. Que vérifie Helm, et que ne vérifie-t-il pas, sans option supplémentaire ?

</div>

<details class="tip" markdown>
<summary><strong>Indice : faire attendre Helm</strong></summary>

Par défaut, `helm upgrade` rend la main dès que les objets sont acceptés par l'API Server. Avec `--wait --timeout 3m`, il attend que les pods soient prêts et marque la révision `failed` en cas d'échec ; avec `--atomic`, il revient même automatiquement à la révision précédente. C'est ce qu'on utilisera dans un pipeline.

</details>

### Étape 5 : Revenir à la version saine

**À faire :** affichez l'historique de la release, revenez à la révision saine, puis prouvez que les pods de l'API utilisent de nouveau `1.4.0`.

<details class="tip" markdown>
<summary><strong>Indice : les commandes</strong></summary>

`helm --help` : cherchez ce qui parle d'historique et de retour arrière.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quel numéro porte la révision créée par le retour arrière ? Quelle révision reproduit-elle ?
2. Quelle commande `kubectl` confirme que les pods de l'API utilisent de nouveau l'image en `1.4.0` ?

</div>

### Étape 6 : Ce que coûte le déploiement

**À faire :** affichez les ressources réservées par chaque pod.

**Terminal `bootstrap`**

```bash
# Affiche, pour chaque pod, le CPU et la mémoire réservés (requests)
kubectl get pods -n padel365-dev -o custom-columns='POD:.metadata.name,CPU:.spec.containers[0].resources.requests.cpu,MEMOIRE:.spec.containers[0].resources.requests.memory'
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Combien de mémoire Padel365 **réserve**-t-il au total sur le cluster ?
2. Avec `values-prod.yaml` (API : 3 répliques à `384Mi`, frontend : 2 répliques), combien réserverait-il ? (La base reste à `256Mi`.)
3. Un nœud `t3.large` a 8 Gio de mémoire. Pourquoi des `requests` trop généreuses augmentent-elles la facture, même si l'application consomme peu ?

</div>

### Étape 7 : Désinstaller la release

À l'Atelier 06, c'est **Argo CD** qui déploiera Padel365 dans `padel365-dev`. Libérez le namespace :

**À faire :** désinstallez la release, regardez ce qui reste, puis supprimez le namespace.

**Terminal `bootstrap`**

```bash
# Désinstalle la release et tous ses objets
helm uninstall padel365 -n padel365-dev
# Liste ce qui reste dans le namespace
kubectl get all,pvc -n padel365-dev
# Supprime le namespace et son contenu
kubectl delete namespace padel365-dev
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quels objets `helm uninstall` a-t-il supprimés ? Comment Helm savait-il lesquels supprimer ?
2. Quel objet reste après `helm uninstall` (`kubectl get all,pvc`) ? Pourquoi Helm ne l'a-t-il pas supprimé ?

</div>

---

## À retenir

* Un **Deployment** maintient N répliques identiques via un ReplicaSet qui recrée tout pod disparu ; un **Service** leur donne une adresse stable ; un **StatefulSet** garde à la base son identité et son volume.
* Un **chart** Helm = des templates + des **values** : le même chart sert pour `dev` et la production, seules les valeurs changent ; plusieurs `-f` se superposent, le dernier l'emporte.
* `helm template` et `helm lint` vérifient le rendu **sans** toucher au cluster ; `helm upgrade --install` crée ou met à jour une **release** versionnée.
* Une livraison défectueuse ne coupe pas le service grâce au **rolling update** ; `helm rollback` rejoue une révision saine de **toute** l'application. `--wait` / `--atomic` font vérifier la santé par Helm.
* Les **requests** réservent de la place sur les nœuds : ce sont elles qui remplissent le cluster, donc la facture.

Padel365 tourne désormais sur un cluster qui se répare tout seul. Reste un geste manuel à chaque version : construire les images, lancer les tests et pousser dans le registre à la main. L'Atelier 04 le confie à un **pipeline Jenkins**.

---

## Critères de Validation (Checklist)

- [ ] `grep -c "???" templates/api-deployment.yaml` affiche `0`, et `helm lint .` affiche `0 chart(s) failed`.
- [ ] `helm template padel365 . -f values-dev.yaml -f ~/mes-valeurs.yaml` montre 2 répliques de l'API et le Service web en `NodePort` sur `30365`.
- [ ] Avant la désinstallation, `helm list -n padel365-dev` affichait la release `padel365` à l'état `deployed`.
- [ ] Avant la désinstallation, `kubectl get pods -n padel365-dev` montrait 2 pods `padel365-api`, 1 `padel365-web`, 1 `padel365-db-0`, tous `Running` et `1/1`.
- [ ] `curl $NOEUD:30365/api/version` renvoie la version `1.4.0`.
- [ ] Après la livraison défectueuse, `helm rollback` a rétabli l'image `1.4.0` ; `helm history` affichait 3 révisions.
- [ ] La release est désinstallée et le namespace `padel365-dev` supprimé.
- [ ] Vous savez expliquer qui recrée un pod supprimé, et pourquoi les `requests` pèsent sur le coût du cluster.

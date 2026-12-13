# Énoncé corrigé — Atelier 02 : Rappels Kubernetes par la pratique sur k3s

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Créer** un Pod à partir d'un fichier YAML, l'inspecter, et diagnostiquer une erreur d'image.
* **Déployer** la base et l'API du Campus avec des Deployments ; **mettre à l'échelle** et **revenir en arrière** après une mauvaise image.
* **Relier** les Pods par un Service et par son nom DNS.
* **Ouvrir** le frontend hors du cluster avec un Service NodePort.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Les commandes sont données, **sauf quelques trous `___`** à compléter. Le commentaire `#` au-dessus de la commande dit ce qu'elle doit faire.
* Dans les fichiers YAML, remplacez chaque **`???`** : le tableau dit ce qu'il faut écrire, et l'**Indice** replié montre le squelette du fichier.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Le **Résultat attendu** vous dit si votre commande est juste. Bloqué ? Ouvrez l'indice, relisez le cours, puis demandez au formateur.
* Répondez enfin aux questions.
* Tout se passe dans le namespace `campus-dev` : chaque commande `kubectl` porte `-n campus-dev`.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/02-Rappels-Kubernetes-k3s/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

L'équipe de l'Université Horizon monte le **Campus Summer Portal** sur Kubernetes, brique par brique : le frontend (Nginx), l'API (Spring Boot) et la base (PostgreSQL). Elle refait ainsi le tour des objets de base, avec un regard sécurité.

```text
 navigateur ──► Service NodePort :30088 ──► Pods frontend ──► Service campus-backend ──► Pods API ──► Service postgres ──► Pod base
```

| Objet | En une phrase | Le réflexe sécurité |
| :--- | :--- | :--- |
| **Pod** | un ou plusieurs conteneurs lancés ensemble | seul, personne ne le relance |
| **Deployment** | garde N copies d'un Pod et gère les mises à jour | une mauvaise image se retire par un retour arrière |
| **Service** | un nom stable devant des Pods choisis par étiquette | **tout pod** du cluster peut le joindre |
| **NodePort** | ouvre un port sur le nœud | le port s'ouvre sur **toutes** les adresses de la machine |

---

## Étape 0 : Préparer le dossier

**Objectif :** vérifier que le cluster répond et préparer un espace de travail rien qu'à vous, le namespace `campus-dev`.

**Terminal `lab`**

```bash
# Affiche le nœud du cluster : il doit être « Ready »
kubectl get nodes

# Copie les fichiers de l'atelier dans ~/atelier02 (`-r` : copie le dossier et tout son contenu)
cp -r ~/formation/ateliers/02-Rappels-Kubernetes-k3s/starter ~/atelier02

# Se place dans ce dossier
cd ~/atelier02

# Liste les 5 fichiers, numérotés dans l'ordre des exercices
ls

# Crée le namespace de l'atelier
kubectl create namespace campus-dev
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`lab   Ready`, les 5 fichiers `1-…` à `5-…`, puis `namespace/campus-dev created`.

</div>

---

## Exercice 1 : Un premier Pod, et une erreur d'image

**a) Objectif :** créer un premier Pod à partir d'un fichier, puis vérifier qu'il tourne et lire son journal.

**Terminal `lab`**

```bash
# Affiche le fichier du Pod (chaque ligne est commentée)
cat 1-pod-frontend-test.yaml

# À compléter : crée (ou met à jour) le Pod décrit dans le fichier
kubectl apply -n campus-dev -f 1-pod-frontend-test.yaml

# Liste les Pods (relancez jusqu'à voir « Running »)
kubectl get pods -n campus-dev

# Affiche le détail du Pod et garde la ligne de l'image
kubectl describe pod frontend-test -n campus-dev | grep Image:

# Affiche les 5 dernières lignes du journal du Pod (`--tail` : seulement les dernières lignes)
kubectl logs frontend-test -n campus-dev --tail 5
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Façon **déclarative** : `kubectl apply -f <fichier>`. Kubernetes calcule ce qu'il faut créer ou changer (cours, « Pas 5 · Impératif ou déclaratif »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`frontend-test   1/1   Running`, puis `Image: regaieg/campus:frontend-1.0.0`, puis les lignes de démarrage de Nginx.

</div>

**b) Objectif :** diagnostiquer un Pod qui ne démarre pas, en trouvant la cause exacte de l'erreur.

**Terminal `lab`**

```bash
# Lance un Pod sans fichier, avec une image qui n'existe pas (`--image` : l'image du pod)
kubectl run frontend-typo -n campus-dev --image=regaieg/campus:frontend-9.9.9

# Liste les Pods (relancez après 10 secondes)
kubectl get pods -n campus-dev

# À compléter : décrit le Pod en détail ; lisez la section Events, tout en bas
kubectl describe pod frontend-typo -n campus-dev
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* La méthode de diagnostic tient en trois verbes : `get` (quoi ?), puis un verbe qui **décrit** l'objet en détail (pourquoi ?), puis `logs`.
* Ici le conteneur n'a jamais démarré : `logs` n'aurait rien à dire.

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME            READY   STATUS             RESTARTS   AGE
frontend-test   1/1     Running            0          2m
frontend-typo   0/1     ImagePullBackOff   0          15s
```

Puis, tout en bas de `describe` :

```text
Events:
  Type     Reason     Age                From               Message
  ----     ------     ----               ----               -------
  Normal   Scheduled  25s                default-scheduler  Successfully assigned campus-dev/frontend-typo to lab
  Normal   Pulling    11s (x2 over 25s)  kubelet            Pulling image "regaieg/campus:frontend-9.9.9"
  Warning  Failed     11s (x2 over 25s)  kubelet            Failed to pull image "regaieg/campus:frontend-9.9.9": … not found
  Warning  Failed     11s (x2 over 25s)  kubelet            Error: ErrImagePull
  Normal   BackOff    24s                kubelet            Back-off pulling image "regaieg/campus:frontend-9.9.9"
  Warning  Failed     24s                kubelet            Error: ImagePullBackOff
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans **Events**, quelle ligne dit que le Pod a bien été placé sur une machine ? Laquelle ?
2. Quelle ligne donne la **cause exacte** de l'erreur ? Quel mot, à la fin, le dit ?
3. Que veut dire `(x2 over 25s)` ? Que fait Kubernetes en attendant ?
4. Que faudrait-il changer pour que ce Pod démarre ?

</div>

<details class="tip" markdown>
<summary><strong>Indice pour répondre</strong></summary>

* Question 1 : cherchez la ligne dont la colonne **Reason** vaut `Scheduled` ; la fin de la ligne nomme la machine.
* Question 2 : cherchez une ligne **Warning** `Failed`, dont le message parle de l'image ; lisez les derniers mots.
* Question 3 : `x2` compte les essais ; `BackOff` veut dire « recule un peu avant de réessayer » (cours, « Pas 3 · Lire la colonne STATUS »).
* Question 4 : comparez le nom de l'image avec celle du premier Pod, qui marchait (`frontend-1.0.0`).

</details>

**c) Objectif :** constater qu'un Pod seul, une fois supprimé, n'est recréé par personne.

**Terminal `lab`**

```bash
# Supprime le Pod de test à l'aide de son fichier
kubectl delete -n campus-dev -f 1-pod-frontend-test.yaml

# Supprime le Pod en erreur à l'aide de son nom
kubectl delete pod frontend-typo -n campus-dev

# Liste les Pods : il n'y en a plus
kubectl get pods -n campus-dev
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`No resources found in campus-dev namespace.`

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Face à un Pod en `ImagePullBackOff`, pourquoi `kubectl logs` n'aide-t-il pas ? Quelle commande utilisez-vous ?
2. Le fichier ne dit rien de l'utilisateur du conteneur. Sous quel utilisateur tourne-t-il alors ?

</div>

---

## Exercice 2 : Deployments, mise à l'échelle et retour arrière

**a) Objectif :** faire tourner la base, puis l'API en deux copies surveillées par un Deployment. L'API met environ une minute à démarrer.

**1. Créer la base de données**

**Terminal `lab`**

```bash
# Affiche le fichier de la base (un Deployment et un Service « postgres »)
cat 2-postgres-dev.yaml

# Crée la base et son Service
kubectl apply -n campus-dev -f 2-postgres-dev.yaml
```

**2. Compléter le fichier de l'API**

**Terminal `lab`**

```bash
# Ouvre le fichier de l'API dans l'éditeur micro
micro 3-backend.yaml
```

**À faire :** dans `micro`, remplacez les trois `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `replicas: ???` | le nombre de copies voulu : l'API doit tourner en **deux** copies |
| `maxUnavailable: ???` | le nombre de copies prêtes qui peuvent manquer pendant une mise à jour : **aucune** |
| `app: ???` (sous `matchLabels`) | l'étiquette des Pods de l'API, écrite plus bas dans le fichier, sous `template` |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

Le début de `3-backend.yaml` ressemble à ceci. Les trois lignes à compléter sont marquées `???`.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: campus-backend
  labels:
    app: campus-backend
spec:
  replicas: 2                 # nombre de copies du Pod
  strategy:
    type: RollingUpdate         # mise à jour progressive
    rollingUpdate:
      maxSurge: 1               # au plus 1 Pod en plus pendant la mise à jour
      maxUnavailable: 0       # jamais moins de 2 Pods prêts
  selector:
    matchLabels:
      app: campus-backend                  # le Deployment gère les Pods qui portent cette étiquette
  template:                     # modèle des Pods
    metadata:
      labels:
        app: campus-backend     # ← l'étiquette des Pods
    spec:
      containers:
      - name: campus-backend
        image: regaieg/campus:backend-1.0.0
        …
```

* `replicas` et `maxUnavailable` attendent des **nombres**.
* Le `selector` doit reprendre **exactement** l'étiquette du `template` : sinon, `kubectl apply` refuse le fichier.

</details>

**3. Créer l'API et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' 3-backend.yaml

# Crée l'API du Campus
kubectl apply -n campus-dev -f 3-backend.yaml

# Attend que les 2 copies de l'API soient prêtes (3 min au plus) (`--timeout` : abandonne après ce délai)
kubectl rollout status deployment/campus-backend -n campus-dev --timeout=180s

# Liste les Deployments, leurs ReplicaSets et leurs Pods
kubectl get deployment,replicaset,pods -n campus-dev

# Note la raison de cette version : une annotation que l'historique affichera
kubectl annotate deployment/campus-backend -n campus-dev kubernetes.io/change-cause="version 1.0.0 : premier déploiement"

# Affiche l'historique des versions du Deployment
kubectl rollout history deployment/campus-backend -n campus-dev
```

Si `rollout status` ne se termine pas, relisez votre fichier : `kubectl apply` affiche l'erreur.

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`successfully rolled out`, puis `campus-backend 2/2`, `campus-postgres 1/1`, un ReplicaSet par Deployment et 3 Pods `Running`. Enfin, l'historique :

</div>

```text
deployment.apps/campus-backend
REVISION  CHANGE-CAUSE
1         version 1.0.0 : premier déploiement
```

Sans l'annotation, la colonne `CHANGE-CAUSE` affiche `<none>` : on ne sait plus pourquoi chaque version existe.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Un redémarrage au premier lancement est normal</strong></p>

Les deux copies de l'API créent en même temps les tables de la base neuve : l'une peut échouer une fois (`RESTARTS 1`) avant de repartir.

</div>

**b) Objectif :** passer l'API à trois copies, et voir le Deployment créer la copie manquante.

**Terminal `lab`**

```bash
# À compléter : passe l'API à 3 copies (`--replicas` : le nombre de copies voulu)
kubectl scale deployment campus-backend -n campus-dev --replicas=3

# Liste les Pods de l'API (étiquette app=campus-backend)
kubectl get pods -n campus-dev -l app=campus-backend
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Changer le nombre de copies : `kubectl scale` (cours, « Pas 7 · Scaler, mettre à jour, revenir »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

3 Pods `campus-backend-…`, dont un tout neuf (colonne `AGE`).

</div>

**c) Objectif :** survivre à une mauvaise image : les anciens Pods continuent de servir, puis vous revenez à la version précédente.

**Terminal `lab`**

```bash
# Change l'image de l'API pour une version qui n'existe pas
kubectl set image deployment/campus-backend campus-backend=regaieg/campus:backend-9.9.9 -n campus-dev

# Note la raison de cette nouvelle version (--overwrite remplace l'ancienne raison)
kubectl annotate deployment/campus-backend -n campus-dev kubernetes.io/change-cause="version 9.9.9 : nouvelle image" --overwrite

# Liste les Pods : le nouveau Pod échoue, les 3 anciens tournent toujours
kubectl get pods -n campus-dev -l app=campus-backend

# Affiche l'historique des versions du Deployment
kubectl rollout history deployment/campus-backend -n campus-dev

# À compléter : revient à la version précédente
kubectl rollout undo deployment/campus-backend -n campus-dev

# Affiche l'image utilisée maintenant (colonne IMAGES)
kubectl get deployment campus-backend -n campus-dev -o wide
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `rollout status` suit un déploiement, `rollout history` liste les versions, `rollout undo` revient à la version précédente (cours, « Pas 7 »).

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
campus-backend-6d9c…-abcde   1/1   Running            0   3m
campus-backend-6d9c…-fghij   1/1   Running            0   3m
campus-backend-6d9c…-klmno   1/1   Running            0   1m
campus-backend-7f4b…-pqrst   0/1   ImagePullBackOff   0   10s
REVISION  CHANGE-CAUSE
1         version 1.0.0 : premier déploiement
2         version 9.9.9 : nouvelle image
deployment.apps/campus-backend rolled back
NAME             READY   …   IMAGES
campus-backend   3/3     …   regaieg/campus:backend-1.0.0
```

`maxUnavailable: 0` (dans `3-backend.yaml`) garde les anciens Pods tant que le nouveau n'est pas prêt : la mauvaise image n'a rien cassé.

Avant `rolled back`, kubectl peut afficher `Warning: resource deployments/campus-backend was previously managed with 'kubectl apply'` : sans gravité, le retour arrière a bien eu lieu.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Une image vulnérable est déployée en production. Quelle commande la retire en quelques secondes ?
2. Relancez `kubectl rollout history` après le retour arrière : quels numéros de version voyez-vous ? Pourquoi la version 1 a-t-elle disparu ?
3. Pourquoi un Pod seul (exercice 1) n'est-il pas recréé, alors qu'un Pod de Deployment l'est ?

</div>

<details class="tip" markdown>
<summary><strong>Indice pour répondre</strong></summary>

* Question 1 : c'est la commande à compléter juste au-dessus (cours, « Pas 7 · Scaler, mettre à jour, revenir »).
* Question 2 : relancez vraiment `kubectl rollout history`. Le retour arrière efface-t-il une ligne, ou en ajoute-t-il une ? Regardez la raison (`CHANGE-CAUSE`) de la dernière ligne.
* Question 3 : qui surveille un Pod de Deployment ? Rappelez-vous la chaîne Deployment → ReplicaSet → Pods (cours, « Pas 6 · Lire un Deployment »).

</details>

---

## Exercice 3 : Un Service et son nom DNS

**a) Objectif :** donner à l'API un nom et une adresse stables, le Service `campus-backend`, et voir quels Pods il a trouvés.

**1. Compléter le fichier du Service**

**Terminal `lab`**

```bash
# Ouvre le fichier du Service dans l'éditeur micro
micro 4-service-backend.yaml
```

**À faire :** dans `micro`, remplacez les deux `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `app: ???` (sous `selector`) | l'étiquette des Pods de l'API, la même qu'à l'exercice 2 |
| `targetPort: ???` | le port où le conteneur de l'API écoute (`containerPort` dans `3-backend.yaml`) |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

`4-service-backend.yaml` ressemble à ceci. Les deux lignes à compléter sont marquées `???`.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: campus-backend          # nom DNS dans le cluster : campus-backend
spec:
  type: ClusterIP               # joignable seulement depuis le cluster
  selector:
    app: campus-backend                    # choisit les Pods qui portent cette étiquette
  ports:
  - port: 8080                  # port du Service
    targetPort: 8080             # port du conteneur
```

* Pour retrouver le port du conteneur : `grep containerPort 3-backend.yaml`.
* Un Service sans Pod derrière ne répond pas : c'est presque toujours un `selector` qui ne correspond à aucune étiquette.

</details>

**2. Créer le Service et voir les Pods qu'il a trouvés**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' 4-service-backend.yaml

# Crée le Service
kubectl apply -n campus-dev -f 4-service-backend.yaml

# Affiche le Service et son adresse interne (CLUSTER-IP)
kubectl get service campus-backend -n campus-dev

# À compléter : affiche les adresses des Pods que le Service a trouvés derrière lui
kubectl get endpoints campus-backend -n campus-dev
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les adresses des Pods derrière un Service : `kubectl get endpoints` (cours, « Pas 9 · Lire un Service »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

un Service `ClusterIP` en `10.43.x.x`, et 3 adresses `10.42.0.x:8080` derrière. La ligne `Warning: v1 Endpoints is deprecated` est sans gravité : la commande fonctionne toujours.

</div>

**b) Objectif :** appeler l'API **par son nom** depuis un autre Pod, et mesurer que n'importe quel Pod du cluster peut le faire.

**Terminal `lab`**

```bash
# Lance un Pod outil qui contient curl et attend une heure (`--command --` : la commande lancée dans le pod)
kubectl run outil -n campus-dev --image=curlimages/curl:8.11.1 --command -- sleep 3600

# Attend que le Pod outil soit prêt (`--for=condition=Ready` : attend que la condition soit vraie)
kubectl wait --for=condition=Ready pod/outil -n campus-dev

# À compléter : depuis le Pod outil, appelle l'API par le NOM du Service (pas par une adresse IP)
kubectl exec outil -n campus-dev -- curl -s campus-backend:8080/api/dashboard
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Dans le cluster, le **nom** d'un Service devient un nom DNS : un Pod du même namespace l'appelle simplement par ce nom.
* Ce nom est écrit dans `metadata.name` du fichier du Service.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`{"departments":3,"publishedOffers":3,…}` : les données du Campus, lues sans aucune autorisation.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le Pod `outil` n'a aucune raison d'appeler l'API. Pourquoi y arrive-t-il ? Quel objet l'en empêcherait ? (indice : une politique réseau)

</div>

---

## Exercice 4 : Ouvrir le frontend hors du cluster

**a) Objectif :** ouvrir le site du Campus hors du cluster, sur le port 30088 de la machine.

**1. Compléter le fichier du frontend**

**Terminal `lab`**

```bash
# Ouvre le fichier du frontend dans l'éditeur micro
micro 5-frontend.yaml
```

**À faire :** le Deployment du frontend est complet. Descendez jusqu'au **Service**, à la fin du fichier : remplacez ses deux `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `type: ???` | le type de Service qui ouvre un port **sur la machine** |
| `nodePort: ???` | le port à ouvrir sur la machine : **30088** |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du Service</strong></summary>

La fin de `5-frontend.yaml` ressemble à ceci. Les deux lignes à compléter sont marquées `???`.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: campus-frontend
spec:
  type: NodePort                     # ouvre un port sur le nœud
  selector:
    app: campus-frontend
  ports:
  - targetPort: 8080            # 1. port du conteneur
    port: 80                    # 2. port du Service, pour les autres Pods
    nodePort: 30088               # 3. port ouvert sur le nœud (plage 30000-32767)
```

* Quatre types d'ouverture, du plus fermé au plus ouvert : ClusterIP, celui qui ouvre un port sur le nœud, LoadBalancer, puis l'Ingress.

</details>

**2. Créer le frontend et l'appeler**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' 5-frontend.yaml

# Crée le frontend et son Service
kubectl apply -n campus-dev -f 5-frontend.yaml

# Attend que les 2 copies soient prêtes
kubectl rollout status deployment/campus-frontend -n campus-dev

# Affiche les Services : le frontend affiche 80:30088/TCP
kubectl get services -n campus-dev

# Appelle le site par le port du nœud
curl -s localhost:30088 | grep title

# Appelle l'API à travers le frontend
curl -s localhost:30088/api/dashboard
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

le titre de la page du Campus, puis le même JSON qu'à l'exercice 3. Le frontend trouve maintenant l'API par le Service `campus-backend` : plus besoin du `hostAliases` de l'exercice 1.

</div>

**b) Objectif :** découvrir que ce port est ouvert sur **toutes** les adresses de la machine, pas seulement sur `localhost`.

**Terminal `lab`**

```bash
# Affiche toutes les adresses IP de la machine, une par carte réseau (-I : i majuscule, pour IP)
hostname -I

# Appelle le site par cette adresse au lieu de localhost (remplacez <ADRESSE> par la première adresse affichée)
curl -s <ADRESSE>:30088 | grep title
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`hostname -I` affiche une adresse par carte réseau de la machine, par exemple :

```text
172.31.43.154 172.17.0.1 10.42.0.0 10.42.0.1
```

Chaque adresse appartient à une carte réseau. Seule la première est une vraie carte ; les autres sont des cartes **virtuelles**, des « commutateurs » internes créés par Docker et Kubernetes pour relier conteneurs et Pods.

| Adresse | Carte | Ce qu'elle fait |
| :--- | :--- | :--- |
| `172.31.x.x` (la **première**) | `ens5` (ou `eth0`) | la **vraie** carte de la machine, branchée au réseau AWS |
| `172.17.0.1` | `docker0` | le commutateur de Docker : chaque conteneur `docker run` (Atelier 01) reçoit une adresse `172.17.0.x` derrière, et celle-ci est sa porte de sortie |
| `10.42.0.1` | `cni0` | la même chose pour Kubernetes : chaque Pod de la machine reçoit une adresse `10.42.0.x` (celles de `kubectl get pods -o wide`), et celle-ci est sa porte de sortie |
| `10.42.0.0` | `flannel.1` | le tunnel de Flannel, le réseau de k3s : il relie les Pods de machines **différentes** du cluster ; avec une seule machine, il est là mais sert peu |

Pour voir le nom de chaque carte à côté de son adresse : `ip -br -4 addr` (`-br` : une ligne par carte ; `-4` : adresses IPv4 seulement). Mesuré sur la machine de lab :

```text
lo               UNKNOWN        127.0.0.1/8
ens5             UP             172.31.43.154/20 metric 100
docker0          UP             172.17.0.1/16
flannel.1        UNKNOWN        10.42.0.0/32
cni0             UP             10.42.0.1/24
```

Puis `curl` sur la première adresse affiche le titre `Campus Summer Portal`. Jusqu'ici, vous appeliez `localhost` (« moi-même ») ; le site répond aussi sur l'adresse tournée vers le réseau. Le NodePort est donc ouvert sur **toutes** les adresses de la machine, à l'inverse du `127.0.0.1:8080` de l'Atelier 01. Seul le pare-feu AWS (port 22 seulement) empêche Internet de l'atteindre.

</div>

Kubernetes n'ouvre pas ce port avec un programme qui écoute, mais avec des règles du noyau (iptables, posées par kube-proxy) : `ss` ne le montre pas, contrairement au `-p` de Docker à l'Atelier 01.

**c) Objectif :** voir le Campus dans le navigateur de votre PC, par un accès **temporaire** : `kubectl port-forward` relaie un port de la machine vers le Service du frontend, tant que la commande tourne. `Ctrl+C`, et l'accès disparaît.

```text
 PC : navigateur ── http://<IP publique>:8080 ──► lab : port 8080 (kubectl port-forward) ──► Service campus-frontend ──► Campus
```

**1. Ouvrir le port 8080 au pare-feu AWS, le temps de l'exercice**

**AWS CloudShell**

```bash
# Ouvre le port 8080 de votre machine, et affiche l'adresse à ouvrir dans le navigateur
bash ~/lancer-lab.sh --ouvrir-campus
```

Notez l'adresse affichée : `Campus (pendant que kubectl port-forward tourne) : http://<IP publique>:8080`.

**2. Lancer le relais**

**Terminal `lab`**

```bash
# À compléter : relaie le port 8080 de la machine (toutes ses adresses) vers le port 80 du Service du frontend.
# La commande reste au premier plan : laissez ce terminal ouvert.
kubectl port-forward --address 0.0.0.0 svc/campus-frontend 8080:80 -n campus-dev
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* La commande est `kubectl port-forward` (cours, « Pas 10 · Ouvrir vers l’extérieur »).
* `8080:80` se lit comme le `-p` de Docker : à gauche le port de la machine, à droite le port du Service.
* Sans `--address 0.0.0.0`, le relais n'écoute que sur `localhost` de `lab` : votre PC ne le verrait pas.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

```text
Forwarding from 0.0.0.0:8080 -> 8080
```

La commande ne rend pas la main : le relais vit tant qu'elle tourne.

</div>

**3. Ouvrir le Campus dans le navigateur**

**Navigateur (PC)**

1. Ouvrez l'adresse notée à l'étape 1, `http://<IP publique>:8080` : la page **Campus Summer Portal** s'affiche, avec les chiffres lus dans l'API.

    ![Le Campus Summer Portal dans le navigateur du PC : départements, offres publiées, candidatures](images/atelier02-01-campus-navigateur.png)

2. Revenez dans le terminal `lab` et arrêtez le relais avec `Ctrl+C`. Rechargez la page : elle ne répond plus.

Si la page s'affiche sans chiffres, l'API démarre encore : rechargez dans 30 secondes.

**4. Refermer le port**

**AWS CloudShell**

```bash
# Referme le port 8080 au pare-feu AWS (`--fermer-campus` : retire la règle du pare-feu ouverte pour le site)
bash ~/lancer-lab.sh --fermer-campus
```

<details class="tip" markdown>
<summary><strong>Autre façon, sans ouvrir de port : le tunnel SSH</strong></summary>

Le tunnel réutilise la seule porte déjà ouverte, le port 22. Pas besoin des étapes 1 et 4.

**Terminal `lab`** : lancez le relais **sans** `--address` (il écoute alors sur `localhost` seulement) :

```bash
kubectl port-forward svc/campus-frontend 8080:80 -n campus-dev
```

**PC (PowerShell)**, dans une nouvelle fenêtre, laissée ouverte :

```powershell
# Relie le port 8080 du PC au port 8080 de lab, à travers SSH
ssh -N -L 8080:localhost:8080 lab
```

Puis ouvrez <http://localhost:8080>. `Address already in use` : le port 8080 du PC est pris ; utilisez `-L 18080:localhost:8080`, puis <http://localhost:18080>.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le NodePort 30088 et le `port-forward` montrent tous deux le site. Lequel reste ouvert quand personne ne s'en sert ? Lequel préférez-vous pour un accès d'administration ponctuel ?
2. Pendant l'étape 3, qui pouvait voir le Campus sur Internet ? Pourquoi refermer le port 8080 tout de suite ?
3. Le Service `postgres` est en `ClusterIP`. Pourquoi ne faut-il jamais le passer en NodePort ? Comment un administrateur y accéderait-il ponctuellement ?

</div>

<details class="tip" markdown>
<summary><strong>Indice pour répondre</strong></summary>

* Question 1 : que se passe-t-il pour chacun quand vous fermez votre terminal ? Le NodePort est écrit dans un objet du cluster ; le `port-forward` est une commande.
* Question 2 : relisez la règle ouverte par `--ouvrir-campus` : à quelles adresses est-elle ouverte ?
* Question 3 : un mot de passe faible sur un port ouvert, c'est quoi pour un robot ? Pour l'accès ponctuel, pensez à la commande de l'étape 2, sans `--address`.

</details>

---

## À retenir

* Un **Pod** se décrit en YAML ; seul, il n'est surveillé par personne. `describe` donne les erreurs de Kubernetes, `logs` celles de l'application.
* Un **Deployment** garde N copies, met à jour progressivement et sait **revenir en arrière** (`rollout undo`).
* Un **Service** trouve ses Pods par **étiquette** et leur donne un nom DNS ; par défaut, **tout pod parle à tout pod**.
* Un **NodePort** ouvre un port sur toutes les adresses du nœud, en permanence : le pare-feu reste indispensable.
* `kubectl port-forward` donne un accès **temporaire** à un Service : il vit tant que la commande tourne, `Ctrl+C` le coupe.

L'Atelier 03 déploie le Campus « tel qu'en production » et liste les risques de son architecture.

---

## Critères de Validation (Checklist)

- [ ] Le Pod `frontend-test` est passé en `Running` ; `frontend-typo` est resté en `ImagePullBackOff`.
- [ ] L'API a eu 3 copies, une mauvaise image, puis un retour à `backend-1.0.0`.
- [ ] Le Pod `outil` a lu `/api/dashboard` par le nom `campus-backend`.
- [ ] `curl localhost:30088` affiche la page du Campus.
- [ ] Le Campus s'est affiché dans le navigateur de votre PC par `kubectl port-forward`, puis le port 8080 a été refermé.

---

## Nettoyage

**Objectif :** remettre la machine propre : le namespace, tout ce qu'il contient, et le dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime le namespace campus-dev et tous ses objets (jusqu'à une minute)
kubectl delete namespace campus-dev

# Revient au dossier personnel et supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
cd ~
rm -rf ~/atelier02
```

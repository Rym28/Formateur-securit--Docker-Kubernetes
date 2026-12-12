# Atelier 02 : Rappels Kubernetes par la pratique sur k3s

### Objectifs Pédagogiques :
* **Créer** un Pod à partir d'un fichier YAML, l'inspecter, et diagnostiquer une erreur d'image.
* **Déployer** la base et l'API du Campus avec des Deployments ; **mettre à l'échelle** et **revenir en arrière** après une mauvaise image.
* **Relier** les Pods par un Service et par son nom DNS.
* **Ouvrir** le frontend hors du cluster avec un Service NodePort.

> Programme Dawan CYB102776-F : rappels demandés par les stagiaires, prérequis du module 3 · Durée : 50 min, en alternance avec le cours (slides « Pas 1 » à « Pas 11 »)

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* Tout se passe dans le namespace `campus-dev` : chaque commande `kubectl` porte `-n campus-dev`.

</div>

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

## Étape 0 : Préparer le dossier (3 min)

**Résumé :** vous vérifiez le cluster, vous copiez les fichiers de l'atelier, puis vous créez le namespace `campus-dev`.

**Terminal `lab`**

```bash
# Affiche le nœud du cluster : il doit être « Ready »
kubectl get nodes

# Copie les fichiers de l'atelier dans ~/atelier02
cp -r ~/formation/ateliers/02-Rappels-Kubernetes-k3s/starter ~/atelier02

# Se place dans ce dossier
cd ~/atelier02

# Liste les 5 fichiers, numérotés dans l'ordre des exercices
ls

# Crée le namespace de l'atelier
kubectl create namespace campus-dev
```

Résultat attendu : `lab   Ready`, les 5 fichiers `1-…` à `5-…`, puis `namespace/campus-dev created`.

---

## Exercice 1 : Un premier Pod, et une erreur d'image (10 min)

**Résumé :** vous lisez le fichier d'un Pod de test du frontend, vous le créez, puis vous l'inspectez.

**Terminal `lab`**

```bash
# Affiche le fichier du Pod (chaque ligne est commentée)
cat 1-pod-frontend-test.yaml

# Crée le Pod décrit dans le fichier
kubectl apply -n campus-dev -f 1-pod-frontend-test.yaml

# Liste les Pods (relancez jusqu'à voir « Running »)
kubectl get pods -n campus-dev

# Affiche le détail du Pod et garde la ligne de l'image
kubectl describe pod frontend-test -n campus-dev | grep Image:

# Affiche les 5 dernières lignes du journal du Pod
kubectl logs frontend-test -n campus-dev --tail 5
```

Résultat attendu : `frontend-test   1/1   Running`, puis `Image: regaieg/campus:frontend-1.0.0`, puis les lignes de démarrage de Nginx.

**Résumé :** vous lancez un Pod avec une version d'image qui n'existe pas, puis vous trouvez la cause de l'erreur.

**Terminal `lab`**

```bash
# Lance un Pod sans fichier, avec une image qui n'existe pas
kubectl run frontend-typo -n campus-dev --image=regaieg/campus:frontend-9.9.9

# Liste les Pods (relancez après 10 secondes)
kubectl get pods -n campus-dev

# Cherche la cause dans les événements du Pod
kubectl describe pod frontend-typo -n campus-dev | grep Failed
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME            READY   STATUS             RESTARTS   AGE
frontend-test   1/1     Running            0          2m
frontend-typo   0/1     ImagePullBackOff   0          15s
  Warning  Failed  …  Failed to pull image "regaieg/campus:frontend-9.9.9": … not found
```

</details>

**Résumé :** vous supprimez les deux Pods. Rien ne les recrée : un Pod seul n'est surveillé par personne.

**Terminal `lab`**

```bash
# Supprime le Pod de test à l'aide de son fichier
kubectl delete -n campus-dev -f 1-pod-frontend-test.yaml

# Supprime le Pod en erreur à l'aide de son nom
kubectl delete pod frontend-typo -n campus-dev

# Liste les Pods : il n'y en a plus
kubectl get pods -n campus-dev
```

Résultat attendu : `No resources found in campus-dev namespace.`

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Face à un Pod en `ImagePullBackOff`, pourquoi `kubectl logs` n'aide-t-il pas ? Quelle commande utilisez-vous ?
2. Le fichier ne dit rien de l'utilisateur du conteneur. Sous quel utilisateur tourne-t-il alors ? (réponse à l'Atelier 07)

</div>

---

## Exercice 2 : Deployments, mise à l'échelle et retour arrière (17 min)

**Résumé :** vous déployez la base de développement, puis l'API en 2 copies. L'API met environ une minute à démarrer.

**Terminal `lab`**

```bash
# Affiche le fichier de la base (un Deployment et un Service « postgres »)
cat 2-postgres-dev.yaml

# Crée la base et son Service
kubectl apply -n campus-dev -f 2-postgres-dev.yaml

# Crée l'API du Campus (2 copies)
kubectl apply -n campus-dev -f 3-backend.yaml

# Attend que les 2 copies de l'API soient prêtes (3 min au plus)
kubectl rollout status deployment/campus-backend -n campus-dev --timeout=180s

# Liste les Deployments, leurs ReplicaSets et leurs Pods
kubectl get deployment,replicaset,pods -n campus-dev
```

Résultat attendu : `successfully rolled out`, puis `campus-backend 2/2`, `campus-postgres 1/1`, un ReplicaSet par Deployment et 3 Pods `Running`.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Un redémarrage au premier lancement est normal</strong></p>

Les deux copies de l'API créent en même temps les tables de la base neuve : l'une peut échouer une fois (`RESTARTS 1`) avant de repartir.

</div>

**Résumé :** vous passez l'API à 3 copies. Le Deployment crée la copie manquante.

**Terminal `lab`**

```bash
# Passe l'API à 3 copies
kubectl scale deployment campus-backend -n campus-dev --replicas=3

# Liste les Pods de l'API (étiquette app=campus-backend)
kubectl get pods -n campus-dev -l app=campus-backend
```

Résultat attendu : 3 Pods `campus-backend-…`, dont un tout neuf (colonne `AGE`).

**Résumé :** vous déployez par erreur une image qui n'existe pas. Les anciens Pods continuent de servir ; vous revenez en arrière.

**Terminal `lab`**

```bash
# Change l'image de l'API pour une version qui n'existe pas
kubectl set image deployment/campus-backend campus-backend=regaieg/campus:backend-9.9.9 -n campus-dev

# Liste les Pods : le nouveau Pod échoue, les 3 anciens tournent toujours
kubectl get pods -n campus-dev -l app=campus-backend

# Affiche l'historique des versions du Deployment
kubectl rollout history deployment/campus-backend -n campus-dev

# Revient à la version précédente
kubectl rollout undo deployment/campus-backend -n campus-dev

# Affiche l'image utilisée maintenant (colonne IMAGES)
kubectl get deployment campus-backend -n campus-dev -o wide
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
campus-backend-6d9c…-abcde   1/1   Running            0   3m
campus-backend-6d9c…-fghij   1/1   Running            0   3m
campus-backend-6d9c…-klmno   1/1   Running            0   1m
campus-backend-7f4b…-pqrst   0/1   ImagePullBackOff   0   10s
REVISION  CHANGE-CAUSE
1         <none>
2         <none>
deployment.apps/campus-backend rolled back
NAME             READY   …   IMAGES
campus-backend   3/3     …   regaieg/campus:backend-1.0.0
```

`maxUnavailable: 0` (dans `3-backend.yaml`) garde les anciens Pods tant que le nouveau n'est pas prêt : la mauvaise image n'a rien cassé.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Une image vulnérable est déployée en production. Quelle commande la retire en quelques secondes ?
2. Pourquoi un Pod seul (exercice 1) n'est-il pas recréé, alors qu'un Pod de Deployment l'est ?

</div>

---

## Exercice 3 : Un Service et son nom DNS (10 min)

**Résumé :** vous créez le Service `campus-backend` devant les Pods de l'API, puis vous regardez les adresses qu'il a choisies.

**Terminal `lab`**

```bash
# Affiche le fichier du Service
cat 4-service-backend.yaml

# Crée le Service
kubectl apply -n campus-dev -f 4-service-backend.yaml

# Affiche le Service et son adresse interne (CLUSTER-IP)
kubectl get service campus-backend -n campus-dev

# Affiche les adresses des Pods derrière le Service
kubectl get endpoints campus-backend -n campus-dev
```

Résultat attendu : un Service `ClusterIP` en `10.43.x.x`, et 3 adresses `10.42.0.x:8080` derrière.

**Résumé :** depuis un Pod « outil », vous appelez l'API **par son nom**. N'importe quel Pod du cluster peut le faire.

**Terminal `lab`**

```bash
# Lance un Pod outil qui contient curl et attend une heure
kubectl run outil -n campus-dev --image=curlimages/curl:8.11.1 --command -- sleep 3600

# Attend que le Pod outil soit prêt
kubectl wait --for=condition=Ready pod/outil -n campus-dev

# Depuis le Pod outil, appelle l'API par le nom du Service
kubectl exec outil -n campus-dev -- curl -s campus-backend:8080/api/dashboard
```

Résultat attendu : `{"departments":3,"publishedOffers":3,…}` : les données du Campus, lues sans aucune autorisation.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le Pod `outil` n'a aucune raison d'appeler l'API. Pourquoi y arrive-t-il ? Quel objet l'en empêcherait ? (Atelier 07 : NetworkPolicy)

</div>

---

## Exercice 4 : Ouvrir le frontend hors du cluster (10 min)

**Résumé :** vous déployez le frontend (2 copies) avec un Service NodePort sur le port 30088, puis vous l'appelez depuis la machine.

**Terminal `lab`**

```bash
# Affiche le fichier du frontend (Deployment et Service NodePort)
cat 5-frontend.yaml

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

Résultat attendu : le titre de la page du Campus, puis le même JSON qu'à l'exercice 3. Le frontend trouve maintenant l'API par le Service `campus-backend` : plus besoin du `hostAliases` de l'exercice 1.

**Résumé :** vous regardez sur quelles adresses le port 30088 est ouvert.

**Terminal `lab`**

```bash
# Montre les adresses d'écoute du port 30088
sudo ss -tlnp | grep 30088
```

Résultat attendu : `*:30088` (ou `0.0.0.0:30088`) : **toutes** les adresses de la machine. Seul le pare-feu AWS (port 22 seulement) empêche Internet de l'atteindre.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pour un service de production exposé sur Internet, que préférez-vous au NodePort ? (indice : Ingress, Atelier 07)
2. Le Service `postgres` est en `ClusterIP`. Pourquoi ne faut-il jamais le passer en NodePort ?

</div>

---

## À retenir

* Un **Pod** se décrit en YAML ; seul, il n'est surveillé par personne. `describe` donne les erreurs de Kubernetes, `logs` celles de l'application.
* Un **Deployment** garde N copies, met à jour progressivement et sait **revenir en arrière** (`rollout undo`).
* Un **Service** trouve ses Pods par **étiquette** et leur donne un nom DNS ; par défaut, **tout pod parle à tout pod**.
* Un **NodePort** ouvre un port sur toutes les adresses du nœud : le pare-feu reste indispensable.

L'Atelier 03 déploie le Campus « tel qu'en production » et liste les risques de son architecture.

---

## Critères de Validation (Checklist)

- [ ] Le Pod `frontend-test` est passé en `Running` ; `frontend-typo` est resté en `ImagePullBackOff`.
- [ ] L'API a eu 3 copies, une mauvaise image, puis un retour à `backend-1.0.0`.
- [ ] Le Pod `outil` a lu `/api/dashboard` par le nom `campus-backend`.
- [ ] `curl localhost:30088` affiche la page du Campus.

---

## Nettoyage

**Résumé :** vous supprimez le namespace (et tout ce qu'il contient), puis le dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime le namespace campus-dev et tous ses objets (jusqu'à une minute)
kubectl delete namespace campus-dev

# Revient au dossier personnel et supprime le dossier de l'atelier
cd ~
rm -rf ~/atelier02
```

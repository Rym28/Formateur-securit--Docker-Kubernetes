# Corrigé — Atelier 07 : Ressources & Accès — Quotas, LimitRange et RBAC

> 🔒 **Confidentiel formateur.** À diffuser en fin d'atelier uniquement. Énoncé : `labs/07-Sécurité Cluster/README.md` (version optimisée, testée sur AWS le 23/11/2026). Manifests fournis : `labs/07-Sécurité Cluster/manifests/`. L'ancienne version longue (commandes à retrouver, chemins complets) est archivée dans `corrections/07-securite-longue/`.

> ⏱️ **Durée indicative :** 30 min (étape 0 : 5 min ; Ex. 1 : 10 min ; Ex. 2 (RBAC) : 10 min ; débrief : 5 min). Le 28/11/2026, les exercices NetworkPolicy et exposition API Server / etcd ont été retirés : hors du programme Doussou Formation. Simplifié le 24/11/2026 (SecurityContext et démonstration formateur retirés) ; auparavant 1 h 15.
>
> 📅 **Ordre de passage : 05 → 07 → 06.** L'Atelier 07 se fait avant l'Atelier 06 : son starter part de l'état de fin de l'Atelier 05 (plus les sondes), et le starter 06 apporte son propre backend avec `securityContext` (un *rolling update* du backend a donc lieu à l'étape 0 de l'Atelier 06). L'étape 0 de l'Atelier 06 supprime ResourceQuota et LimitRange.
>
> ✂️ **Ce qui a été raccourci, sans toucher aux objectifs :** chemins courts après `cd "labs/07-Sécurité Cluster"` (le chemin accentué était la première source d'erreurs de frappe) ; commandes `apply` / `describe` / `rollout status` données au lieu d'être demandées ; questions redondantes fusionnées (34 questions au lieu de 40, essentiellement les « Quelle commande… ? » sur des commandes déjà vues) ; lecture des manifests de l'exercice 1 pendant l'attente de l'étape 0.
>
> ⏱️ **Temps mesurés sur le cluster AWS le 23/11/2026** (enchaînement 05 → 07) : étape 0 en 45 s ; toutes les autres commandes répondent en quelques secondes.

> ✅ **Sorties vérifiées sur le cluster de formation** (kubeadm v1.30, Calico). Les compteurs `Used` du ResourceQuota (étape 2 de l'exercice 1) dépendent des pods présents au moment de la commande.

---

## Étape 0 — Préparer l'environnement

Commandes données dans l'énoncé. Attendu : `deployment "campus-postgres" successfully rolled out`, puis `deployment "campus-backend" successfully rolled out` (le backend a des sondes : `rollout status` attend la fin du démarrage de Spring Boot). 5 pods : 2 backend, 2 frontend, 1 base. Un ancien pod backend peut rester quelques secondes `Terminating` : le compteur `pods` du quota (exercice 1) peut alors afficher 6.

Erreur fréquente : oublier les guillemets autour de `"labs/07-Sécurité Cluster"` (espace et accent dans le chemin), dans l'`apply` du starter comme dans le `cd`. Toutes les commandes suivantes s'exécutent depuis le dossier du lab.

---

## Exercice 1 — Limiter les ressources avec LimitRange & ResourceQuota

### Étape 1 — Installer un LimitRange

```bash
kubectl apply -f manifests/01-limitrange.yaml
kubectl describe limitrange campus-default-limits
kubectl get pods -l app=campus-backend -o custom-columns=POD:.metadata.name,RESSOURCES:.spec.containers[0].resources
```

Sortie attendue (extrait) :
```
Type        Resource  Min  Max  Default Request  Default Limit  Max Limit/Request Ratio
----        --------  ---  ---  ---------------  -------------  -----------------------
Container   cpu       -    -    100m             500m           -
Container   memory    -    -    128Mi            512Mi          -
```

* Un conteneur sans `resources` reçoit `requests: cpu 100m, memory 128Mi` (`defaultRequest`) et `limits: cpu 500m, memory 512Mi` (`default`).
* Les pods déjà en cours d'exécution **n'ont pas** ces valeurs : la colonne `RESSOURCES` affiche `map[]` (aucune ressource). Le LimitRange agit à l'**admission** (création d'un pod par l'API Server) ; il ne modifie jamais un pod existant. Les valeurs s'appliqueront aux prochains pods recréés.

### Étape 2 — Plafonner le namespace avec un ResourceQuota

```bash
kubectl apply -f manifests/02-resourcequota.yaml
kubectl describe resourcequota campus-compute-quota
```

Sortie attendue (vérifiée sur le cluster) :
```
Resource         Used  Hard
--------         ----  ----
limits.cpu       0     4
limits.memory    0     4Gi
pods             5     10
requests.cpu     0     2
requests.memory  0     2Gi
```

* `pods` : **5** déjà comptés (2 backend, 2 frontend, 1 base).
* `requests.cpu` à **0** : les pods existants ont été créés avant le LimitRange et ne déclarent aucune ressource ; ils comptent pour 0 dans le quota.
* Sans LimitRange, un nouveau pod sans `resources` serait **refusé** : `failed quota: campus-compute-quota: must specify limits.cpu for: …; limits.memory …; requests.cpu …; requests.memory …`. Dès qu'un quota porte sur le CPU ou la mémoire, chaque nouveau pod doit déclarer ces valeurs. Conséquence piège : même un `kubectl run` de test ou un redémarrage de pod échouerait.

### Étape 3 — Tester le rejet

```bash
kubectl apply -f manifests/03-pod-trop-gros.yaml
kubectl get pod pod-trop-gros
```

Sortie attendue :
```
Error from server (Forbidden): error when creating "manifests/03-pod-trop-gros.yaml": pods "pod-trop-gros" is forbidden: exceeded quota: campus-compute-quota, requested: limits.cpu=5,requests.cpu=5, used: limits.cpu=0,requests.cpu=0, limited: limits.cpu=4,requests.cpu=2
Error from server (NotFound): pods "pod-trop-gros" not found
```

* Les deux plafonds CPU sont dépassés : `requests.cpu` (5 > 2) et `limits.cpu` (5 > 4).
* Le pod **n'existe pas** : il n'a jamais été enregistré.
* Le refus a lieu **avant** tout placement : c'est le contrôleur d'admission `ResourceQuota` de l'API Server qui rejette la requête. Le Scheduler n'est jamais sollicité.

---

## Exercice 2 — Contrôler l'accès à l'API avec RBAC

### Étape 1 — Auditer les droits

Commandes données. Sortie (vérifiée sur le cluster) :
```
ATTRIBUTE   VALUE
Username    kubernetes-admin
Groups      [kubeadm:cluster-admins system:authenticated]
yes
yes
no
```

* Vous êtes `kubernetes-admin`, membre du groupe `kubeadm:cluster-admins`, lié par kubeadm au ClusterRole `cluster-admin` : tous les droits sur tout le cluster, d'où les `yes`. Le kubeconfig récupéré à l'Atelier 01 est donc un **secret critique**.
* `kubectl auth can-i delete namespaces` affiche aussi `Warning: resource 'namespaces' is not namespace scoped` : le namespace courant `campus-dev` est ignoré pour une ressource de niveau cluster. Sans conséquence.
* `system:serviceaccount:campus-dev:default` : le compte de service créé automatiquement dans chaque namespace. Tous les pods qui ne précisent pas `serviceAccountName` l'utilisent (ici : tous les pods de l'application). Réponse `no` : il n'a aucun droit RBAC, donc un pod compromis ne peut pas lire les Secrets via l'API.

### Étape 2 — Déléguer un accès en lecture seule

Commandes données. Réponses : `yes`, `no`, `no`.

* `list pods` → `yes` : accordé par le Role `pod-reader` (verbes `get`, `list`, `watch` sur `pods`) via le RoleBinding `read-pods`.
* `delete pods` → `no` : le verbe `delete` n'est pas dans le Role. Le RBAC est **additif** : tout ce qui n'est pas explicitement accordé est refusé.
* `list pods -n kube-system` → `no` : un Role et un RoleBinding n'agissent que dans **leur** namespace (`campus-dev`).
* Rôles des objets : le **ServiceAccount** est l'identité (pour un programme) ; le **Role** est la liste des droits (verbes × ressources) dans un namespace ; le **RoleBinding** attribue ce Role à une identité.
* Pour un droit sur tout le cluster : un **ClusterRole** et un **ClusterRoleBinding**.

---

## Nettoyage

Rien à faire avant l'Atelier 06 : son étape 0 supprime ResourceQuota et LimitRange (sinon le quota compterait les pods des incidents). Pour tout retirer à la main :
```bash
kubectl delete resourcequota campus-compute-quota
kubectl delete limitrange campus-default-limits
kubectl delete rolebinding read-pods ; kubectl delete role pod-reader ; kubectl delete serviceaccount campus-ci-runner
```

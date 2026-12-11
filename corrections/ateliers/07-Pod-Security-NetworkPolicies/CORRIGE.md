# Corrigé — Atelier 07 : PSA et NetworkPolicies (confidentiel formateur)

> Durée cible : 75 min. Repères : étape 0 (3), exercice 1 (8), exercice 2 (27), exercice 3 (27), apport ET / OU et questions (10).

## Exercice 1

1. `create` sur `pods` (ou sur Deployments, Jobs, CronJobs…) dans **un** namespace sans profil PSA. En pratique : chaque développeur doté d'un accès en écriture et le compte de déploiement de la CI. Donner le droit de créer des pods sans PSA, c'est donner root sur les nœuds.
2. Les permissions `600` ne protègent que contre les utilisateurs **non root**. Le conteneur tourne en UID 0, le même UID que le root du nœud (pas de user namespace par défaut), et le disque est monté.

## Exercice 2

**Étape 1**

1. L'admission n'a lieu qu'à la **création** (ou mise à jour) du pod. En production, étiqueter ne nettoie rien : il faut recenser les pods en infraction (la simulation les liste) et les redéployer ou les supprimer. Corollaire : un pod non conforme peut tourner des mois, puis ne plus redémarrer après une éviction.
2. `baseline` bloque tout de suite les évasions, sans casser le Campus, qui y est conforme. `warn=restricted` montre ce qu'il reste à corriger. Passer directement en `restricted` aurait empêché tout redémarrage des pods existants.

**Étape 3 — solution du squelette**

| Champ | Valeur |
| :--- | :--- |
| `serviceAccountName` / `automountServiceAccountToken` | `campus-backend` / `false` |
| `runAsNonRoot`, `runAsUser`, `runAsGroup` | `true`, `10001`, `10001` |
| `seccompProfile.type` | `RuntimeDefault` |
| `allowPrivilegeEscalation`, `readOnlyRootFilesystem` | `false`, `true` |
| `capabilities.drop` | `["ALL"]` |
| `mountPath` / type du volume | `/tmp` / `emptyDir` |

**Étape 4**

1. `enforce` ne contrôle que les **pods**. Le Deployment est un objet valide ; c'est son ReplicaSet qui échoue à créer les pods. `kubectl apply` rend `0` : le pipeline est **vert** alors que rien ne tourne (ou que l'ancienne version reste en place).
2. `kubectl rollout status deployment/… --timeout=120s` : code retour différent de 0 si le déploiement n'aboutit pas. En amont, l'analyse statique (atelier 10) détecte le défaut avant la livraison.

## Exercice 3

Solution du squelette `netpol-03-base.yaml` : annexe B de l'énoncé. Erreur la plus fréquente : inverser `podSelector` et `to`/`from`.

**Étape 6 — ET / OU**

| Source | Version A (ET) | Version B (OU) |
| :--- | :---: | :---: |
| (a) Traefik dans `kube-system` | oui | oui |
| (b) `metrics-server` dans `kube-system` | non | **oui** |
| (c) pod de `campus` avec le label `traefik` | non | **oui** |
| (d) pod de `pirate` avec le label `traefik` | non | non : un `podSelector` seul cherche dans le namespace de la politique |

2. La version A. La version B autorise bien Traefik : l'application fonctionne, aucune erreur n'apparaît. Seul un test **négatif** (un intrus dans `kube-system`, ou portant le label) révèle l'ouverture.
3. `app.kubernetes.io/name: campus-backend`. Les labels ne sont pas une identité prouvée : RBAC doit limiter qui peut créer ou modifier des pods dans `campus`. Gatekeeper (atelier 08) peut compléter. Pour une identité cryptographique, il faudrait un service mesh (hors programme).

## Pièges fréquents

| Symptôme | Cause et remède |
| :--- | :--- |
| `could not change permissions of directory` (PostgreSQL) | `PGDATA` est la racine du volume : utiliser le sous-dossier `pgdata` |
| `/api/departments` en erreur 500 après le durcissement de la base | la base est neuve (`emptyDir`) et le backend n'a pas été redéployé : `kubectl rollout restart deployment/campus-backend -n campus` |
| Le backend ne démarre plus après `default-deny` | DNS non ouvert, ou `netpol-03` incomplète |
| La page d'accueil répond encore `200` après `default-deny` | connexion maintenue ouverte par Traefik : attendre une à deux minutes |
| L'intrus passe encore | règles en cours d'écriture : attendre quelques secondes ; sinon vérifier que k3s n'a pas `--disable-network-policy` |
| `localhost:30080` ne répond plus en fin d'atelier | normal : le Service est en `ClusterIP`. Les ateliers suivants redéploient l'état de départ |
| Le YAML du squelette est refusé | un `???` est resté en place |

**NodePort et NetworkPolicy.** Comportement constaté sur k3s v1.32.3 à un nœud, politique `postgres` active : un client **externe** sur `IP_du_noeud:30432` est **bloqué** ; depuis le **nœud** (`localhost:30432`, donc aussi par un tunnel SSH), la connexion **passe**. kube-router ajoute une règle « accepter si la source est locale » devant chaque pod (`sudo iptables -S | grep 'src-type LOCAL'`). À plusieurs nœuds ou avec un autre CNI, le SNAT change la donne : tester, et surtout ne pas publier.

## Animation

* Exercice 1 : le faire en démonstration commune si le groupe est lent ; garder la surprise de `hostname` qui répond `lab`.
* Apport ET / OU (10 min) juste avant l'étape 6 : dessiner les deux versions au tableau, faire voter sur (a) à (d) avant de donner la réponse.
* Si le temps manque : donner `netpol-03-base.yaml` (annexe B) et sauter l'étape 5, mais garder l'étape 6, réutilisée à l'atelier 09.
* Lien avec le fil rouge : l'atelier 09 réutilise ces briques sur plusieurs équipes et environnements.

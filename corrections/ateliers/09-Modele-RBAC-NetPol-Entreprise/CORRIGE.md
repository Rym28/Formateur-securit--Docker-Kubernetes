# Corrigé — Atelier 09 : Modèle RBAC et réseau (fil rouge du module 3)

> **CONFIDENTIEL FORMATEUR.** Ne jamais y renvoyer depuis un énoncé. Durée : 60 min, restitution comprise.
> Solution complète : [`solution/`](./solution/) (`namespaces.yaml`, `rbac.yaml`, `netpol-campus.yaml`, `netpol-monitoring.yaml`).

## Appliquer la solution (démonstration ou secours)

```bash
# À lancer sur lab, depuis une copie du dossier solution/ (jamais clonée chez les stagiaires)
kubectl apply -f namespaces.yaml -f rbac.yaml
kubectl -n campus-recette apply -f netpol-campus.yaml
kubectl -n campus-prod apply -f netpol-campus.yaml
kubectl apply -f netpol-monitoring.yaml
bash ~/formation/ateliers/09-Modele-RBAC-NetPol-Entreprise/scripts/verifier-modele.sh
```

## Animation

* L'attente de l'étape 0 sert à commencer les matrices. À la 15e minute, faire passer à RBAC même si une case reste vide.
* Stagiaire en retard à la 32e minute : donner le bloc 4 (runners), garder pour lui les NetworkPolicies.
* Stagiaire en avance : `monitoring` (facultatif), puis `resourceNames` sur l'astreinte.
* Ne pas donner `solution/` avant la fin de la restitution.

## Livrable attendu

| Persona | recette | prod | monitoring | Cluster | Secrets | `exec` | Rôle et liaison |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| Développeur | T | L | — | — | recette seulement | recette seulement | `edit` et `view`, RoleBinding |
| Astreinte | — | L + `patch` Deployments | — | — | non | non | `view` et Role `redemarrage`, RoleBinding |
| Runner recette | L, M (Deployments) | — | — | — | non | non | Role `deploiement`, RoleBinding |
| Runner production | — | L, M (Deployments) | — | — | non | non | Role `deploiement`, RoleBinding |
| Auditeur | L | L | L | L | non | non | `view` et `audit-cluster`, **ClusterRoleBinding** |
| Prometheus | L (3 types) | L (3 types) | — | — | non | non | ClusterRole `decouverte-prometheus`, **2 RoleBindings** |

| Flux | Port | Autorisé |
| :--- | :---: | :---: |
| Traefik → frontend | 8080 | oui |
| frontend → backend | 8080 | oui |
| backend → postgres | 5432 | oui |
| prometheus → backend | 8080 | oui |
| frontend → postgres | 5432 | non |
| recette ↔ production | tous | non |

**PSA :** `baseline` pour les deux Campus (le backend tourne en root : `restricted` empêcherait son prochain redémarrage), avec `warn` et `audit` en `restricted` ; `restricted` pour `monitoring`. Avec la vraie pile de supervision, `node-exporter` demande `hostNetwork` et `hostPID` : il lui faut un namespace à part ou un profil `privileged` assumé.

## Les 14 contrôles et ce qui les satisfait

| N° | Satisfait par |
| :---: | :--- |
| 1 | RoleBinding `developpeur-edition` → `edit` en recette (Secrets compris) |
| 2 | RoleBinding `lecture` → `view` en production (`pods/log` inclus, ni Secrets, ni `exec`, ni écriture) |
| 3 | `lecture` + Role `redemarrage` (`patch`) |
| 4 | Role `deploiement` dans chaque namespace, sujet = le runner du même namespace |
| 5 | Les runners n'ont que des règles sur `deployments` |
| 6 | ClusterRoleBindings vers `view` (namespaces) et `audit-cluster` (objets de cluster, RBAC) |
| 7 | `decouverte-prometheus`, accordé dans les deux namespaces |
| 8 | `namespaces.yaml` |
| 9 | politique `frontend`, entrée |
| 10 | `sortie-dns`, `frontend` (sortie), `backend` (entrée) |
| 11 | `sortie-dns`, `backend` (sortie), `postgres` (entrée) |
| 12 | `default-deny`, et `postgres` qui ne nomme que le backend |
| 13 | `podSelector` seuls, limités à leur namespace |
| 14 | `backend`, second tiret ; `prometheus-sortie` si `monitoring` est fermé |

Le script accepte les variantes : `resourceNames` sur les Deployments du Campus, ClusterRoleBinding pour Prometheus (moins étroit, à discuter), politiques séparées ou regroupées. Il refuse `admin` ou `edit` en production et `cluster-admin`, sauf pour le développeur **en recette** : `admin` y passe le contrôle 1, à relever à l'oral.

## Réponses aux questions

**Exercice 1**

1. Le pipeline de recette exécute du code non relu : s'il est compromis, il ne doit rien ouvrir en production. Deux jetons se révoquent aussi séparément.
2. `exec` donne un shell : `env` affiche le mot de passe de la base (variable issue du Secret), le pod joint la base, et le jeton éventuel du pod est lisible. `exec` équivaut à lire les Secrets utilisés par le pod.

**Exercice 2**

1. Il modifie le Deployment : nouvelle image ou nouvelle commande, Secret monté en variable, puis lecture dans les logs ou envoi vers l'extérieur. Qui peut **modifier un pod** peut lire les Secrets de son namespace. Compensations : revue obligatoire, admission (registres autorisés, atelier 08), sortie réseau fermée, déploiement GitOps. Même remarque pour l'astreinte : RBAC ne sait pas limiter `patch` à une annotation.
2. `admin` peut créer des RoleBindings dans le namespace, donc distribuer des droits à des tiers. Nuance : `edit` permet déjà d'utiliser les ServiceAccounts du namespace.

**Exercice 3**

1. Une NetworkPolicy filtre adresses et ports (couches 3 et 4), pas les chemins HTTP. Propositions : port d'administration séparé (`management.server.port`), moins d'endpoints exposés (le Campus expose `*`), authentification, proxy applicatif.
2. Oui : `edit` inclut les NetworkPolicies. La production reste protégée par **ses** politiques d'entrée. Pour l'empêcher : rôle écrit sans `networking.k8s.io`, ou politiques gérées en GitOps.

**Restitution**

1. Le backend de recette ne sort que vers la base de recette et le DNS. Restent le DNS comme canal d'exfiltration, le noyau partagé et les ressources du nœud.
2. Changer l'image de production et lire les Secrets du namespace par ce biais. Limité à `campus-prod`, sans droits de cluster.
3. Une identité sans droit, son flux (qui l'appelle, sortie SMTP), ses lignes de matrice, aucun changement ailleurs.

## Pièges fréquents

| Symptôme | Cause |
| :--- | :--- |
| `did not find expected node content` | un `???` reste entre crochets |
| Contrôle 3 en échec, liaison correcte | `apiGroups: [""]` au lieu de `["apps"]` |
| Contrôle 6 en échec sur `nodes` | RoleBinding au lieu de ClusterRoleBinding |
| Contrôle 4 en échec, un seul namespace | sujet du runner dans le mauvais namespace |
| Contrôle 14 vert, mais tout pod de `kube-system` ou d'ailleurs entre | un tiret de trop : lire `describe netpol backend` |
| 10 et 11 en échec ensemble | DNS |
| Fichier appliqué sans `-n` | politiques créées dans `default` : les supprimer |

## Grille d'auto-évaluation du livrable (20 points)

| Critère | Points |
| :--- | :---: |
| Matrice RBAC complète et cohérente avec les manifests | 4 |
| Matrice des flux complète, refus compris | 3 |
| Moindre privilège : ni `*`, ni `cluster-admin`, ClusterRoleBinding réservé à l'auditeur | 4 |
| Score de `verifier-modele.sh` (14/14 = 4 ; 11 à 13 = 3 ; 8 à 10 = 2 ; 6 ou 7 = 1) | 4 |
| PSA justifié par l'état réel des images | 2 |
| Risque restant et compensation identifiés | 2 |
| Restitution : deux réponses argumentées | 1 |

Acquis si au moins 12/20.

## Vérifié et non testé

* **Vérifié hors cluster :** syntaxe des scripts (`bash -n`) et des YAML de la solution ; transformation `sed` du Campus ; logique de `verifier-modele.sh` avec un `kubectl` simulé qui évalue les manifests de la solution : **14/14** avec la solution, **5/14** au départ.
* **Non testé sur un vrai k3s :** durée du démarrage des deux Campus, kube-router, curl par Traefik sur l'adresse du nœud, présence de `bash` et `timeout` dans l'image backend, sorties exactes. Jouer l'atelier une fois avant la session.

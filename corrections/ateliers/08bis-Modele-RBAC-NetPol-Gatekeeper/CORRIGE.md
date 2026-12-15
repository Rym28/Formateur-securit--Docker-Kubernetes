# Corrigé — Atelier 08bis : Modèle RBAC et NetworkPolicies, Gatekeeper (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (55 min, version mission : environ 5 minutes de plus que l'atelier 08)** : Étape 0 : 4 · Ex. 1 conception : 12 · Ex. 2 application et preuve : 11 · Ex. 3 Gatekeeper, règle `latest` : 13 · Ex. 4 règle 2 `dryrun` → `warn` et désinstallation : 11 · livrable : 4. Parcours complet testé sur lab le 2026-12-14 (14/14, 2 Services en faute en `dryrun`).


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 2 b) mission | les trois commandes | `kubectl auth can-i get secrets -n campus-prod --as=system:serviceaccount:personas:developpeur` ; `… create pods/exec … :personas:astreinte` ; `… patch deployments … :campus-recette:runner-bitbucket` → `no` trois fois |
| 2 b) prédiction | le score | `14/14` si le modèle est appliqué ; le plus souvent raté : le flux de la supervision (deux tirets au lieu d'un, ou règle appliquée dans un seul namespace) |
| 3 c) prédiction | acceptée ou refusée ? | `latest` refusée, sans tag refusée (Docker comprend `latest`), `1.27-alpine` acceptée |
| 4 b) prédiction | combien de Services en faute ? | **2** : `campus-frontend` et `campus-postgres` sont en `NodePort` (colonne `TYPE`) |
| 4 c) prédiction | le Service est-il créé ? | **oui**, avec un avertissement `Warning: [nodeport-interdit]` |

> *À dire (prédiction 3 c) :* « Une image sans tag, c'est latest en cachette : la règle doit refuser les deux. »

### Animer la version mission

* Mission 2 b) : faire lire les réponses `no` à voix haute ; un `yes` est une faille du modèle à corriger tout de suite.
* Prédictions : les faire écrire avant chaque commande ; la 3 c) (image sans tag) surprend souvent.

---

## Exercice 1 : Concevoir avant d'appliquer

### Corrigé étape par étape

#### Traduire la conception en fichiers : compléter les droits, les profils PSA et le seul flux entre namespaces.

Fichier complet (`solutions/rbac.yaml`) :

```yaml
# Atelier 08 : modèle RBAC
# 1. Développeur : tout en recette (edit), lecture sans Secrets en production (view)
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: developpeur-edition
  namespace: campus-recette
subjects:
  - { kind: ServiceAccount, name: developpeur, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: edit }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: lecture
  namespace: campus-prod
subjects:
  - { kind: ServiceAccount, name: developpeur, namespace: personas }
  - { kind: ServiceAccount, name: astreinte, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: view }
---
# 2. Astreinte : la lecture ci-dessus, plus « patch » pour kubectl rollout restart
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: redemarrage
  namespace: campus-prod
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    resourceNames: ["campus-frontend", "campus-backend", "campus-postgres"]
    verbs: ["patch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: astreinte-redemarrage
  namespace: campus-prod
subjects:
  - { kind: ServiceAccount, name: astreinte, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: Role, name: redemarrage }
---
# 3. Runner Bitbucket : un Role identique, mais un par namespace
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: deploiement
  namespace: campus-recette
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "patch", "update"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: runner-deploiement
  namespace: campus-recette
subjects:
  - { kind: ServiceAccount, name: runner-bitbucket, namespace: campus-recette }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: Role, name: deploiement }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: deploiement
  namespace: campus-prod
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "patch", "update"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: runner-deploiement
  namespace: campus-prod
subjects:
  - { kind: ServiceAccount, name: runner-bitbucket, namespace: campus-prod }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: Role, name: deploiement }
---
# 4. Auditeur : view partout, plus les objets de cluster et le RBAC que view ignore
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: audit-cluster
rules:
  - apiGroups: [""]
    resources: ["namespaces", "nodes", "persistentvolumes"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["rbac.authorization.k8s.io"]
    resources: ["roles", "rolebindings", "clusterroles", "clusterrolebindings"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: auditeur-view
subjects:
  - { kind: ServiceAccount, name: auditeur, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: view }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: auditeur-cluster
subjects:
  - { kind: ServiceAccount, name: auditeur, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: audit-cluster }
---
# 5. Prometheus : un ClusterRole, accordé seulement dans les deux namespaces surveillés
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: decouverte-prometheus
rules:
  - apiGroups: [""]
    resources: ["pods", "services", "endpoints"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: prometheus-decouverte
  namespace: campus-recette
subjects:
  - { kind: ServiceAccount, name: prometheus, namespace: monitoring }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: decouverte-prometheus }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: prometheus-decouverte
  namespace: campus-prod
subjects:
  - { kind: ServiceAccount, name: prometheus, namespace: monitoring }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: decouverte-prometheus }
```

Fichier complet (`solutions/namespaces.yaml`) :

```yaml
# Atelier 08 : profils PSA par namespace
# Le Campus de départ tourne en root (backend) : « restricted » bloquerait ses pods
# au prochain redémarrage. On impose baseline, on prépare restricted avec warn et audit.
apiVersion: v1
kind: Namespace
metadata:
  name: campus-prod
  labels:
    pod-security.kubernetes.io/enforce: baseline
    pod-security.kubernetes.io/warn: restricted
    pod-security.kubernetes.io/audit: restricted
---
apiVersion: v1
kind: Namespace
metadata:
  name: campus-recette
  labels:
    pod-security.kubernetes.io/enforce: baseline
    pod-security.kubernetes.io/warn: restricted
    pod-security.kubernetes.io/audit: restricted
---
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
  labels:
    pod-security.kubernetes.io/enforce: restricted
```

Fichier complet (`solutions/netpol-supervision.yaml`) :

```yaml
# Atelier 08 : le SEUL flux entre namespaces. La supervision (Prometheus, dans monitoring)
# lit les métriques du backend. Aucun namespace dans le fichier : il s'applique deux fois.
#   kubectl -n campus-recette apply -f netpol-supervision.yaml
#   kubectl -n campus-prod    apply -f netpol-supervision.yaml
# Les deux sélecteurs sous le MÊME tiret = les deux conditions à la fois (ET).
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-depuis-supervision
spec:
  podSelector:
    matchLabels: { app.kubernetes.io/name: campus-backend }
  policyTypes: ["Ingress"]
  ingress:
    - from:
        - namespaceSelector:
            matchLabels: { kubernetes.io/metadata.name: monitoring }
          podSelector:
            matchLabels: { app.kubernetes.io/name: prometheus }
      ports:
        - { protocol: TCP, port: 8080 }
```

Piège testé sur lab : `podSelector` sur une **ligne à part** (avec son propre tiret) = OU. Prometheus passe, mais **tout** pod de `monitoring` aussi (Loki, un pod compromis…). Les deux sélecteurs sous le même tiret = ET.

```bash
micro manifests/rbac.yaml
micro manifests/namespaces.yaml
micro manifests/netpol-supervision.yaml
grep -c '???' manifests/rbac.yaml manifests/namespaces.yaml manifests/netpol-supervision.yaml
```

Réponses :
1. `edit` donnerait aussi Secrets, `exec` et suppression : le besoin est seulement « redémarrer », d'où un rôle limité à `patch deployments`.
   > *À dire :* « On donne la clé de la pièce dont on a besoin, pas le trousseau entier. »
2. Avec deux tirets (OU), **n'importe quel pod** du namespace `monitoring` joindrait le backend de production, Loki compris, ou un pod compromis.
   > *À dire :* « Un tiret de trop, et la porte s'ouvre à tout l'étage. »

---

## Exercice 2 : Appliquer le modèle et le prouver

### Corrigé étape par étape

#### a) Appliquer tout le modèle : droits, profils PSA et flux réseau.

```bash
kubectl apply -f manifests/rbac.yaml -f manifests/namespaces.yaml
kubectl apply -n campus-recette -f manifests/netpol-campus.yaml -f manifests/netpol-supervision.yaml
kubectl apply -n campus-prod -f manifests/netpol-campus.yaml -f manifests/netpol-supervision.yaml
kubectl apply -f manifests/netpol-monitoring.yaml
```

> *À dire :* « `kubectl apply` accepte plusieurs `-f` : un seul appel par namespace. `netpol-campus.yaml` et `netpol-supervision.yaml` n'ont pas de namespace écrit dedans : c'est le `-n` qui les place, d'où le même fichier en recette et en production. `netpol-monitoring.yaml`, lui, nomme son namespace. »

#### b) Prouver trois interdictions du modèle, en se faisant passer pour chaque compte, puis lancer les 14 contrôles.

```bash
kubectl auth can-i get secrets -n campus-prod --as=system:serviceaccount:personas:developpeur
kubectl auth can-i create pods/exec -n campus-prod --as=system:serviceaccount:personas:astreinte
kubectl auth can-i patch deployments -n campus-prod --as=system:serviceaccount:campus-recette:runner-bitbucket
bash scripts/verifier-modele.sh
```

Résultat : `no` trois fois ; `Score : 14/14`.

Réponses :
1. Exemple : « le runner de recette ne peut pas patcher la production » couvre la compromission d'un pipeline de branche.
   > *À dire :* « Chaque contrôle répond à un risque de l'atelier 03 : c'est la preuve que le modèle protège quelque chose. »

---

## Exercice 3 : Interdire l'image `latest` avec Gatekeeper

### Corrigé étape par étape

#### a) Installer Gatekeeper (une seule copie, nœud unique) et exempter les namespaces système.

```bash
helm repo add gatekeeper https://open-policy-agent.github.io/gatekeeper/charts
helm repo update gatekeeper
helm install gatekeeper gatekeeper/gatekeeper -n gatekeeper-system --create-namespace --version 3.20.1 --set replicas=1 --set auditInterval=30
kubectl rollout status deploy/gatekeeper-controller-manager -n gatekeeper-system --timeout=180s
kubectl apply -f manifests/gatekeeper/config-exemptions.yaml
```

#### b) Installer la règle « tag obligatoire », puis l'activer en mode bloquant.

Fichier complet (`solutions/contrainte-tag-obligatoire.yaml`) :

```yaml
# Atelier 08 — Politique 1 : activation (Constraint)
# Constraint = OÙ et COMMENT appliquer la logique du template.
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: CampusTagObligatoire
metadata:
  name: tag-obligatoire
spec:
  enforcementAction: deny             # dryrun | warn | deny
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Pod"]
      - apiGroups: ["apps"]
        kinds: ["Deployment", "StatefulSet", "DaemonSet"]
    # Pas de « namespaces: » : la règle vaut pour tout le cluster,
    # sauf les namespaces exclus par la Config (kube-system, gatekeeper-system).
```

```bash
kubectl apply -f manifests/gatekeeper/template-tag-obligatoire.yaml
kubectl wait --for=create crd/campustagobligatoire.constraints.gatekeeper.sh --timeout=60s
micro manifests/gatekeeper/contrainte-tag-obligatoire.yaml
grep -c '???' manifests/gatekeeper/contrainte-tag-obligatoire.yaml
kubectl apply -f manifests/gatekeeper/contrainte-tag-obligatoire.yaml
```

#### c) Tester la règle « tag obligatoire » sur trois images, en simulation.

```bash
kubectl run t1 -n campus-prod --image=nginx:latest --dry-run=server
kubectl run t2 -n campus-prod --image=nginx --dry-run=server
kubectl run t3 -n campus-prod --image=nginx:1.27-alpine --dry-run=server
```

Résultat : `denied the request: [tag-obligatoire] … le tag 'latest' est interdit`, puis `… n'a pas de tag`, puis `pod/t3 created (server dry run)`.

Réponses :
1. Ouverte : « registres autorisés » est souvent le meilleur premier choix.
   > *À dire :* « Contrôler d'où viennent les images, c'est fermer la porte à tout ce qui n'est pas passé par votre chaîne. »

---

## Exercice 4 : Déployer une règle sans casser la production

### Corrigé étape par étape

#### a) Déployer une règle nouvelle sans risque : rien n'est bloqué, l'audit compte les objets qui la violent.

Fichier complet (`solutions/contrainte-nodeport-interdit.yaml`) :

```yaml
# Atelier 08 — Politique 2 : activation, d'abord en mode « dryrun »
# dryrun : rien n'est bloqué, rien n'est affiché ; l'AUDIT liste les violations
#          des objets DÉJÀ présents dans le cluster (status.violations).
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: CampusNodePortInterdit
metadata:
  name: nodeport-interdit
spec:
  enforcementAction: dryrun
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Service"]
    namespaces: ["campus-prod"]
```

```bash
kubectl apply -f manifests/gatekeeper/template-nodeport-interdit.yaml
kubectl wait --for=create crd/campusnodeportinterdit.constraints.gatekeeper.sh --timeout=60s
micro manifests/gatekeeper/contrainte-nodeport-interdit.yaml
grep -c '???' manifests/gatekeeper/contrainte-nodeport-interdit.yaml
kubectl apply -f manifests/gatekeeper/contrainte-nodeport-interdit.yaml
```

#### b) Lire, après un passage de l'audit, le nombre d'objets en faute.

```bash
sleep 60
kubectl get campusnodeportinterdit
```

#### c) Passer la règle en avertissement, et voir un Service `NodePort` passer, avec un message.

```bash
kubectl apply -f manifests/gatekeeper/contrainte-nodeport-interdit-warn.yaml
sleep 10
kubectl create service nodeport t4 -n campus-prod --tcp=80 --dry-run=server
```

#### d) Désinstaller Gatekeeper, qui gênerait les ateliers suivants.

```bash
kubectl delete constrainttemplates --all
helm uninstall gatekeeper -n gatekeeper-system
kubectl delete crd -l gatekeeper.sh/system=yes
kubectl delete namespace gatekeeper-system
```

Résultat : `nodeport-interdit   dryrun   2` (`campus-frontend` et `campus-postgres` en `NodePort`) ; `Warning: [nodeport-interdit] Service 't4' : le type NodePort l'expose hors du cluster…`, puis `service/t4 created (server dry run)`.

> *À dire :* « Pod Security n'aurait rien vu : un Service n'est pas un pod. C'est la différence avec Gatekeeper : une règle sur n'importe quel objet. Et la base exposée « pour pgAdmin », c'est le risque relevé à l'Atelier 03. »

Réponses :
1. Le redéploiement du Campus de production aurait été refusé (ses deux Services en `NodePort`) : la mise en production bloquée, en pleine intervention. D'où `dryrun`, puis `warn`, et d'abord passer ces Services en `ClusterIP`.
   > *À dire :* « Une règle neuve en blocage immédiat, c'est un piège pour soi-même : on mesure d'abord, on prévient ensuite, on bloque enfin. »

---

## Livrable : écrire le modèle

Parties 2 à 4 : voir les matrices attendues (section « Pour le formateur »). Partie 5 :

* Choix le plus discutable : `edit` pour le développeur en **recette** (il y lit les Secrets) : acceptable car données de test, à refuser en production. Risque restant : labels usurpables (compensé par RBAC et l'admission).
  > *À dire :* « Aucun modèle n'est parfait : on écrit ce qui reste ouvert, pour le surveiller. »
* Règle 1 (`latest`) : déjà en `deny`, sans risque. Règle 2 (`NodePort`) : en `deny` quand l'audit affiche **0** violation, après passage des deux Services en `ClusterIP` (la base n'a pas à sortir du cluster).
  > *À dire :* « On ne bloque que ce qu'on a déjà corrigé partout : sinon, c'est la production qu'on bloque. »

---

## Pièges fréquents

* `enforce: restricted` sur `campus-prod` (les pods du backend, en root, ne redémarrent plus : le script de vérification le signale) ; `name: edit` pour la lecture (le développeur lit alors les Secrets de production : contrôle en échec).

---

## Pour le formateur

### Matrice RBAC attendue

| Persona | recette | production | monitoring | cluster | Secrets | exec |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| Développeur | edit (T) | view (L) | — | — | recette seulement | recette seulement |
| Astreinte | — | view + `redemarrage` (patch deployments) | — | — | non | non |
| Runner recette / prod | `deploiement` dans son namespace | idem | — | — | non | non |
| Auditeur | view | view | view | `audit-cluster` (nœuds, RBAC, namespaces) | non | non |
| Prometheus | découverte (pods, services, endpoints) | idem | — | — | non | non |

### Matrice des flux attendue

DNS pour tous ; Traefik → frontend 8080 ; frontend → backend 8080 ; backend → postgres 5432 ; prometheus → backend 8080 ; frontend → postgres **refusé** ; recette ↔ production **refusé**.

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| verifier < 14/14 | fichiers appliqués partiellement | réappliquer les 4 fichiers |
| `no matches for kind CampusTagObligatoire` | CRD créée mais pas encore prête | attendre 5 s et relancer le `kubectl apply` de la contrainte |
| `kubectl wait --for=create` : `timed out` | Gatekeeper pas prêt ou template en erreur | `kubectl get constrainttemplate -o yaml \| grep -A3 status` |
| ateliers suivants refusés | Gatekeeper encore installé | désinstallation de fin d'exercice 4 |

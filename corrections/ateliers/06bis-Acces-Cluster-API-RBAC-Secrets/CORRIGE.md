# Corrigé — Atelier 06bis : Accès au cluster, RBAC, Secrets (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (80 min, version mission : environ 10 minutes de plus que l'atelier 06)** : Étape 0 : 2 · Ex. 1 : 10 · Ex. 2 : 23 · Ex. 3 : 15 · Ex. 4 : 20.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 a) enquête | les trois commandes | `ss -tln \| grep 6443`, `ss -tln \| grep 10250`, `curl -sk https://127.0.0.1:6443/api` |
| 1 a) prédiction | la réponse anonyme | `401 Unauthorized` : k3s refuse l'anonyme |
| 2 b) prédiction | ce que l'attaquant obtient | la liste des Secrets du système, dont `k3s-serving` |
| 2 c) enquête | les deux commandes | `kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default` puis `kubectl get clusterrolebindings -o wide \| grep -w cluster-admin` |
| 2 d) | `kubectl set ___` | `serviceaccount` |
| 2 e) | `kubectl ___ serviceaccount` | `patch` |
| 3 b) mission | les quatre vérifications | `kubectl auth can-i list pods -n campus --as=…dev-lecteur` (yes), `get secrets` (no), `delete pods` (no), `list pods -n kube-system` (no) |
| 4 c) prédiction | le mot de passe est-il lisible avant réécriture ? | **oui** : seuls les Secrets **écrits après** l'activation sont chiffrés |

> *À dire (prédiction 4 c) :* « Activer le chiffrement ne touche pas le passé : tant qu'on ne réécrit pas les Secrets, ils restent lisibles dans la base. »

### Animer la version mission

* Enquêtes (1 a, 2 c) : laisser chercher 3 minutes avant de signaler l'indice.
* Mission (2 d-f) : un test qui échoue doit être relié à son exigence avant de corriger.
* Prédictions (1 a, 2 b, 4 c) : les faire écrire **avant** de lancer, puis comparer à voix haute.

---

## Exercice 1 : L'API server vue par un attaquant

### Corrigé étape par étape

#### a) Voir l'API server comme un robot : où écoutent l'API et le kubelet, et que répond l'API à une requête anonyme ?

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### b) Savoir qui vous êtes pour le cluster : l'identité de votre kubeconfig d'administration, et jusqu'à quand elle vaut.

```bash
kubectl config view
kubectl auth whoami
cat scripts/voir-identite-admin.sh
bash scripts/voir-identite-admin.sh
```

Résultat : `*:6443` et `*:10250` (toutes les adresses), puis une réponse qui contient `"code": 401` ; le kubeconfig (`server: https://127.0.0.1:6443`, `client-certificate-data: DATA+OMITTED`) ; `Username system:admin`, `Groups [system:masters system:authenticated]` ; `subject=O = system:masters, CN = system:admin`, puis `notAfter=…` (un an après l'installation).

Réponses :
1. `client-certificate-data` et `client-key-data` : le certificat et sa clé privée. Avec eux, il est `system:admin`, du groupe `system:masters` (tous les droits), jusqu'à la date `notAfter` du certificat, environ un an. Ni mot de passe ni second facteur ne l'arrêtent.
   > *À dire :* « L'API Kubernetes ne doit jamais être visible depuis Internet. Ici c'est le pare-feu AWS qui la cache ; chez vous, qui la cache ? »
2. On ne peut pas révoquer ce certificat : il faut faire tourner l'autorité (`k3s certificate rotate-ca`) ou attendre l'expiration. D'où : une identité par personne, jamais le kubeconfig admin dans la CI.
   > *À dire :* « Ce fichier, c'est un passe-partout valable un an, impossible à annuler. Le jour où quelqu'un part avec, il faut changer toutes les serrures. »

---

## Exercice 2 : Le jeton du pod et le binding oublié

### Corrigé étape par étape

#### a) Mesurer ce que vaut le jeton monté dans le backend, quand un attaquant l'utilise pour demander les Secrets du système.

```bash
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
cat scripts/voler-jeton.sh
bash scripts/voler-jeton.sh
```

**Résumé**

| Morceau de `voler-jeton.sh` | Ce qu'il fait |
| :--- | :--- |
| `kubectl exec -n campus deploy/campus-backend -- sh -c '…'` | lance les commandes **dans** le pod backend : on joue l'attaquant qui y est entré |
| `SA=/var/run/secrets/kubernetes.io/serviceaccount` | le dossier monté d'office par Kubernetes : `token` (le jeton du pod), `ca.crt` (le certificat du cluster), `namespace` |
| `curl --cacert $SA/ca.crt -H "Authorization: Bearer $(cat $SA/token)" https://kubernetes.default.svc/api/v1/namespaces/kube-system/secrets` | appelle l'API comme le ferait le pod : `--cacert` vérifie que c'est bien le cluster, le jeton dit **qui** appelle, l'URL demande la liste des Secrets de `kube-system` |
| `jq -r '.message // .items[].metadata.name'` (exécuté sur `lab`) | affiche le message de refus s'il y en a un, sinon le nom de chaque Secret obtenu |

| Réponse | Ce qu'elle veut dire |
| :--- | :--- |
| `secrets is forbidden: User "system:serviceaccount:campus:default" cannot list…` | **résultat attendu ici** : le jeton est valide (l'API sait que c'est le compte `default` de `campus`), mais le RBAC ne lui donne pas ce droit |
| une liste de noms (`k3s-serving`, `…-node-password`…) | le compte a le droit de lire les Secrets du système : c'est ce que montre l'étape b), après le binding `cluster-admin` |
| `Unauthorized` | le jeton est absent ou invalide |

À retenir : le jeton monté n'est pas une faille **à lui seul**. Le risque vient des **droits** du compte, et du fait que tout attaquant entré dans le pod lit ce jeton. D'où les deux corrections de l'étape d) : aucun droit inutile (moindre privilège RBAC), et `automountServiceAccountToken: false` pour un pod qui n'appelle pas l'API. On vérifie ensuite avec `kubectl auth can-i … --as=system:serviceaccount:campus:…`.

#### b) Comprendre l'effet d'un seul binding trop large, en rejouant l'attaque.

```bash
kubectl create clusterrolebinding debug-campus --clusterrole=cluster-admin --serviceaccount=campus:default
bash scripts/voler-jeton.sh
```

#### c) Détecter le problème comme un auditeur, sans passer par le pod.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### d) Supprimer le binding, et donner au backend un compte dédié, sans droit et sans jeton monté.

Fichier complet (`solutions/sa-campus-backend.yaml`) :

```yaml
# Atelier 06 — Identité dédiée du backend du Campus
# Le backend n'appelle jamais l'API Kubernetes : son compte de service
# n'a aucun droit (aucun RoleBinding) et aucun jeton n'est monté dans ses pods.
apiVersion: v1
kind: ServiceAccount
metadata:
  name: campus-backend
  namespace: campus
  labels:
    app.kubernetes.io/name: campus-backend
automountServiceAccountToken: false
```

```bash
kubectl delete clusterrolebinding debug-campus
```

Trous complétés : `kubectl delete clusterrolebinding debug-campus`

```bash
grep -c '???' manifests/sa-campus-backend.yaml
kubectl apply -f manifests/sa-campus-backend.yaml
kubectl set serviceaccount deployment campus-backend campus-backend -n campus
```

Trous complétés : `kubectl set serviceaccount deployment campus-backend campus-backend -n campus`

#### e) Retirer aussi le jeton du compte `default`, puis attendre la fin de la mise à jour du backend.

```bash
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken":false}'
kubectl rollout status deployment/campus-backend -n campus --timeout=180s
```

Trous complétés : `kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken":false}'`

#### f) Passer les quatre tests d'acceptation. Ces commandes sont données : ce sont les critères.

```bash
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default
kubectl get clusterrolebindings | grep debug-campus
curl -s -i localhost:30080/api/dashboard | head -1
```

Résultat : `ca.crt namespace token`, puis `secrets is forbidden: User "system:serviceaccount:campus:default" cannot list…`. Le compte `default` n'a pas de droits ; la liste des Secrets du système, dont `k3s-serving` (le certificat et la clé du serveur) ; `yes`, puis une ligne `debug-campus … campus/default`.

Réponses :
1. Ouverte : chaque ligne doit avoir un propriétaire et une raison ; les bindings de k3s (traefik, helm) sont normaux.
   > *À dire :* « Chaque accès cluster-admin doit avoir un nom et une raison. Un binding « pour dépanner », c'est une porte dérobée qu'on a oubliée. »
2. Ouverte : la plupart des applications n'en ont aucun besoin (opérateurs et outils de supervision exceptés).
   > *À dire :* « Une application web n'a pas à parler à Kubernetes. Si elle n'en a pas besoin, on lui retire son badge. »

---

## Exercice 3 : Un accès en lecture seule pour un développeur

### Corrigé étape par étape

#### a) Donner à un développeur un accès en lecture seule : le compte `dev-lecteur`, son Role et la liaison.

Fichier complet (`solutions/rbac-dev-lecteur.yaml`) :

```yaml
# Atelier 06 : accès en lecture seule au namespace campus, pour un développeur
---
# 1. L'identité
apiVersion: v1
kind: ServiceAccount
metadata:
  name: dev-lecteur
  namespace: campus
automountServiceAccountToken: false
---
# 2. Les droits : lire, et seulement dans campus (Role, pas ClusterRole). Pas de Secrets.
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-seule
  namespace: campus
rules:
  - apiGroups: [""]                     # groupe « core »
    resources: ["pods", "pods/log", "services", "configmaps", "events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]                 # Deployments et ReplicaSets
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]
---
# 3. La liaison : qui reçoit ces droits
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: dev-lecteur-lecture-seule
  namespace: campus
subjects:
  - kind: ServiceAccount
    name: dev-lecteur
    namespace: campus
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: lecture-seule
```

Trous complétés : `kind: Role` ; `verbs: ["get", "list", "watch"]` ; `name: dev-lecteur` ; `name: lecture-seule`

```bash
grep -c '???' starter/rbac-dev-lecteur.yaml
kubectl apply -f starter/rbac-dev-lecteur.yaml
```

#### b) Vérifier les droits du développeur sans se connecter avec son compte.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### c) Jouer le développeur, avec un jeton de deux heures de `dev-lecteur` (le script `kubectl-dev.sh` n'utilise pas votre kubeconfig d'administrateur).

```bash
cat scripts/kubectl-dev.sh
bash scripts/kubectl-dev.sh get pods -n campus
bash scripts/kubectl-dev.sh get secrets -n campus
bash scripts/kubectl-dev.sh exec -n campus deploy/campus-backend -- id
```

---
# 1. L'identité
apiVersion: v1
kind: ServiceAccount
metadata:
  name: dev-lecteur
  namespace: campus
automountServiceAccountToken: false
---
# 2. Les droits : lire, et seulement dans campus (Role, pas ClusterRole). Pas de Secrets.
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-seule
  namespace: campus
rules:
  - apiGroups: [""]                     # groupe « core »
    resources: ["pods", "pods/log", "services", "configmaps", "events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]                 # Deployments et ReplicaSets
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]
---
# 3. La liaison : qui reçoit ces droits
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: dev-lecteur-lecture-seule
  namespace: campus
subjects:
  - kind: ServiceAccount
    name: dev-lecteur
    namespace: campus
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: lecture-seule
```

Trous complétés : `kind: Role` ; `verbs: ["get", "list", "watch"]` ; `name: dev-lecteur` ; `name: lecture-seule`

```bash
grep -c '???' starter/rbac-dev-lecteur.yaml
kubectl apply -f starter/rbac-dev-lecteur.yaml
```

#### b) Vérifier les droits du développeur sans se connecter avec son compte.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### c) Jouer le développeur, avec un jeton de deux heures de `dev-lecteur` (le script `kubectl-dev.sh` n'utilise pas votre kubeconfig d'administrateur).

```bash
cat scripts/kubectl-dev.sh
bash scripts/kubectl-dev.sh get pods -n campus
bash scripts/kubectl-dev.sh get secrets -n campus
bash scripts/kubectl-dev.sh exec -n campus deploy/campus-backend -- id
```

---
# 1. L'identité
apiVersion: v1
kind: ServiceAccount
metadata:
  name: dev-lecteur
  namespace: campus
automountServiceAccountToken: false
---
# 2. Les droits : lire, et seulement dans campus (Role, pas ClusterRole). Pas de Secrets.
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-seule
  namespace: campus
rules:
  - apiGroups: [""]                     # groupe « core »
    resources: ["pods", "pods/log", "services", "configmaps", "events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]                 # Deployments et ReplicaSets
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]
---
# 3. La liaison : qui reçoit ces droits
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: dev-lecteur-lecture-seule
  namespace: campus
subjects:
  - kind: ServiceAccount
    name: dev-lecteur
    namespace: campus
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: lecture-seule
```

Trous complétés : `kind: Role` ; `verbs: ["get", "list", "watch"]` ; `name: dev-lecteur` ; `name: lecture-seule`

```bash
grep -c '???' starter/rbac-dev-lecteur.yaml
kubectl apply -f starter/rbac-dev-lecteur.yaml
```

#### b) Vérifier les droits du développeur sans se connecter avec son compte.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### c) Jouer le développeur, avec un jeton de deux heures de `dev-lecteur` (le script `kubectl-dev.sh` n'utilise pas votre kubeconfig d'administrateur).

```bash
cat scripts/kubectl-dev.sh
bash scripts/kubectl-dev.sh get pods -n campus
bash scripts/kubectl-dev.sh get secrets -n campus
bash scripts/kubectl-dev.sh exec -n campus deploy/campus-backend -- id
```

---
# 1. L'identité
apiVersion: v1
kind: ServiceAccount
metadata:
  name: dev-lecteur
  namespace: campus
automountServiceAccountToken: false
---
# 2. Les droits : lire, et seulement dans campus (Role, pas ClusterRole). Pas de Secrets.
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-seule
  namespace: campus
rules:
  - apiGroups: [""]                     # groupe « core »
    resources: ["pods", "pods/log", "services", "configmaps", "events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]                 # Deployments et ReplicaSets
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]
---
# 3. La liaison : qui reçoit ces droits
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: dev-lecteur-lecture-seule
  namespace: campus
subjects:
  - kind: ServiceAccount
    name: dev-lecteur
    namespace: campus
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: lecture-seule
```

Trous complétés : `kind: Role` ; `verbs: ["get", "list", "watch"]` ; `name: dev-lecteur` ; `name: lecture-seule`

```bash
grep -c '???' starter/rbac-dev-lecteur.yaml
kubectl apply -f starter/rbac-dev-lecteur.yaml
```

#### b) Vérifier les droits du développeur sans se connecter avec son compte.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### c) Jouer le développeur, avec un jeton de deux heures de `dev-lecteur` (le script `kubectl-dev.sh` n'utilise pas votre kubeconfig d'administrateur).

```bash
cat scripts/kubectl-dev.sh
bash scripts/kubectl-dev.sh get pods -n campus
bash scripts/kubectl-dev.sh get secrets -n campus
bash scripts/kubectl-dev.sh exec -n campus deploy/campus-backend -- id
```

---
# 1. L'identité
apiVersion: v1
kind: ServiceAccount
metadata:
  name: dev-lecteur
  namespace: campus
automountServiceAccountToken: false
---
# 2. Les droits : lire, et seulement dans campus (Role, pas ClusterRole). Pas de Secrets.
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-seule
  namespace: campus
rules:
  - apiGroups: [""]                     # groupe « core »
    resources: ["pods", "pods/log", "services", "configmaps", "events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]                 # Deployments et ReplicaSets
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]
---
# 3. La liaison : qui reçoit ces droits
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: dev-lecteur-lecture-seule
  namespace: campus
subjects:
  - kind: ServiceAccount
    name: dev-lecteur
    namespace: campus
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: lecture-seule
```

Trous complétés : `kind: Role` ; `verbs: ["get", "list", "watch"]` ; `name: dev-lecteur` ; `name: lecture-seule`

```bash
grep -c '???' starter/rbac-dev-lecteur.yaml
kubectl apply -f starter/rbac-dev-lecteur.yaml
```

#### b) Vérifier les droits du développeur sans se connecter avec son compte.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### c) Jouer le développeur, avec un jeton de deux heures de `dev-lecteur` (le script `kubectl-dev.sh` n'utilise pas votre kubeconfig d'administrateur).

```bash
cat scripts/kubectl-dev.sh
bash scripts/kubectl-dev.sh get pods -n campus
bash scripts/kubectl-dev.sh get secrets -n campus
bash scripts/kubectl-dev.sh exec -n campus deploy/campus-backend -- id
```


Résultat : `yes`, `no`, `no`, `no`.

Réponses :
1. Un jeton court limite la fenêtre d'usage s'il fuit ; le certificat admin vit un an sans révocation.
   > *À dire :* « Un badge visiteur qui expire le soir : s'il est perdu, il ne sert plus le lendemain. »

---

## Exercice 4 : Chiffrer les Secrets dans la base de k3s

### Corrigé étape par étape

#### a) Prouver qu'un Secret est lisible directement dans le fichier de la base de k3s, sans passer par l'API.

```bash
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
```

#### b) Activer le chiffrement des Secrets (k3s redémarre, environ 30 secondes).

```bash
cat scripts/activer-chiffrement.sh
bash scripts/activer-chiffrement.sh
```

#### c) Chiffrer aussi les Secrets déjà créés, et le prouver en relisant la base.

```bash
kubectl get secrets -A -o json | kubectl replace -f - > /dev/null
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
```

Trous complétés : `kubectl get secrets -A -o json | kubectl replace -f - > /dev/null`

#### d) Constater que, par l'API, rien ne change pour qui a le droit de lire le Secret.

```bash
kubectl get secret campus-postgres-secret -n campus -o yaml | grep POSTGRES_PASSWORD
echo Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA== | base64 -d
```

Résultat : `campus_secure_password` apparaît dans les « Textes lisibles » ; `secrets-encryption: true`, `L'API répond.`, puis `Encryption Status: Enabled` ; `POSTGRES_PASSWORD: Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA==`, puis `campus_secure_password`.

Réponses :
1. Il protège contre la lecture de la base ou d'une **sauvegarde** sans la clé ; pas contre root sur le serveur (la clé est à côté) ni contre un compte qui a `get secrets`.
   > *À dire :* « Le chiffrement protège la sauvegarde volée, pas la maison ouverte. Celui qui est root sur le serveur a la clé ; celui qui a le droit de lire le Secret le lit en clair. »
2. Sur **chaque** serveur du plan de contrôle.
   > *À dire :* « Tous les serveurs qui écrivent dans la base doivent chiffrer, sinon un seul suffit à tout écrire en clair. »

---

## Pièges fréquents

* `kind: ClusterRole` (le RoleBinding le refuse avec `kind: Role` dans `roleRef`) ; `verbs: get, list, watch` sans crochets (YAML le lit comme un texte : `cannot unmarshal string`).

---

## Pour le formateur

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| `curl: not found` dans le backend | image différente | utiliser `wget` ou un pod outil |
| `kubectl-dev.sh get secrets` réussit | kubeconfig admin chargé | vérifier `--kubeconfig=/dev/null` dans le script |
| `kubectl replace` affiche `Conflict` sur `k3s-serving` | k3s a réécrit ce Secret entre-temps | sans gravité : il est déjà chiffré |
| `activer-chiffrement.sh` ne rend pas la main | k3s ne redémarre pas | Ctrl+C, puis `sudo journalctl -u k3s -n 50` |
| k3s ne redémarre pas | `config.yaml` mal écrit | `sudo journalctl -u k3s -n 50` |

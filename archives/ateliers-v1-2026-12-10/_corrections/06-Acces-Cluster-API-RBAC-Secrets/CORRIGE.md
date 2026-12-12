# Corrigé — Atelier 06 : Protéger l'accès au cluster (confidentiel formateur)

> Durée cible : 70 min. Repères : étape 0 (4), exercice 1 (12), exercice 2 (18), exercice 3 (20), exercice 4 (16).

## Exercice 1

1. **Kubeconfig envoyé par messagerie.** Il a partagé un certificat client **et sa clé privée** avec `O=system:masters` : contrôle total du cluster, hors RBAC. Valable jusqu'à `notAfter` (un an), car Kubernetes ne révoque pas les certificats clients. Seul remède : changer l'autorité de certification cliente de k3s (`k3s certificate rotate-ca`, opération lourde). Supprimer le message ne suffit pas.
2. **`write-kubeconfig-mode: "644"`.** Tout compte local qui a un shell lit le kubeconfig et devient administrateur du cluster, puis root sur le nœud (pod privilégié, atelier 07). Bonne pratique : copier le fichier en `600` pour le seul administrateur, comme le fait l'atelier 00.
3. **Port 6443.** Seul le security group AWS, qui n'ouvre que le port 22 à l'IP du stagiaire. C'est une protection unique : une règle ouverte « temporairement » suffit à exposer l'API.

## Exercice 2

**Étape 2**

1. Le jeton n'a pas changé : même identité (`system:serviceaccount:campus:default`). Ce sont les **droits** de cette identité qui ont changé. RBAC est évalué à chaque requête : l'effet est immédiat, y compris pour les jetons déjà volés.
2. Avec `tls.key`, il peut se faire passer pour l'API server (interception entre un client et l'API) et récupérer les jetons que les clients lui présentent. Il faut en plus être placé sur le réseau entre les deux.
3. Créer un pod `privileged` avec `hostPID` ou `hostPath: /` : root sur le nœud.

**Étape 5**

1. Défense en profondeur. Binding supprimé mais jeton monté : le jeton est inoffensif aujourd'hui, jusqu'au prochain binding ajouté par erreur (et `default` est partagé par tout le namespace). Jeton retiré mais binding conservé : tout autre pod utilisant ce compte, ou quiconque peut créer un pod dans `campus`, retrouve `cluster-admin`.
2. `kubectl get pods -A -o custom-columns=NS:.metadata.namespace,POD:.metadata.name,SA:.spec.serviceAccountName | grep -w default`. Attention : `default` peut aussi être le nom du namespace.

## Exercice 3

**Solution du squelette** : `Role` ; `["pods", "pods/log", "services", "configmaps", "events"]` ; `["get", "list", "watch"]` ; `["apps"]` ; `["get", "list", "watch"]` ; `RoleBinding` ; `dev-lecteur` ; `roleRef` : `Role` / `lecture-seule`. Le fichier complet est en annexe de l'énoncé.

1. `exec` est une sous-ressource distincte : selon le protocole du client, l'API contrôle `create` (ou `get`) sur **`pods/exec`**. Le droit `get` sur `pods` ne l'inclut pas. Exécuter une commande dans un pod, c'est obtenir ses variables d'environnement, donc ses Secrets.
2. Lecture des pods, journaux et ConfigMaps de `campus` pendant 2 heures au plus, et seulement depuis un réseau qui atteint l'API. Coupure immédiate : supprimer le `RoleBinding` (plus de droits), ou le ServiceAccount (le jeton devient invalide).
3. Il lirait les pods, journaux et ConfigMaps de **tout** le cluster, `kube-system` compris. La bonne combinaison : un `ClusterRole` (défini une fois) référencé par un **`RoleBinding`** dans chaque namespace voulu.

## Exercice 4

1. Il protège contre la fuite de la **base seule** : copie de `state.db`, export, snapshot etcd envoyé sur un stockage objet. Il ne protège pas contre root sur le nœud, ni contre la copie du disque entier ou du dossier `server/` complet, qui contiennent aussi la clé.
2. Le **changer**. Tout mot de passe qui a été stocké en clair est à considérer comme exposé : anciennes révisions, pages libres de SQLite, sauvegardes.
3. Non, dans les deux cas : l'API server déchiffre pour tout client autorisé. Protègent alors RBAC (pas de `get`/`list` sur les Secrets, pas de `pods/exec`, création de pods limitée) et l'isolation du pod. Monter le Secret en fichier plutôt qu'en variable réduit aussi les fuites (page `/actuator/env`, journaux).

## Pièges fréquents

| Symptôme | Cause et remède |
| :--- | :--- |
| `curl` introuvable dans le backend | l'image ne l'embarque plus : rejouer la démonstration avec `kubectl run` et l'image `curlimages/curl` |
| `could not find the requested resource` ou `pods.apps` | `apiGroups: ["apps/v1"]` au lieu de `["apps"]`. Le YAML est accepté, mais le droit ne s'applique pas |
| `cannot change roleRef` | une liaison existante a été modifiée : la supprimer, puis la recréer |
| k3s ne redémarre pas | indentation ou doublon dans `config.yaml` : `sudo journalctl -u k3s -n 30`, corriger, relancer |
| Le Secret est encore en clair après l'activation | il n'a pas été réécrit (`kubectl replace`), ou l'on regarde une ancienne révision |
| `$KCFG` vide | nouveau terminal : refaire l'`export` |

## Animation

* Faire lire à voix haute la réponse `403` de l'exercice 2 : elle donne l'identité, la ressource et le verbe. C'est l'outil de diagnostic RBAC numéro un.
* Si le temps manque : montrer la création du kubeconfig au vidéoprojecteur et s'en tenir aux tests `--as` ; sauter le contrôle des anciennes révisions.
* Insister sur `debug-campus` : proposer aux stagiaires de lancer la commande de détection sur leur production, en lecture seule, pendant la pause.
* Le chiffrement reste actif après l'atelier ; l'atelier 11 ajoute ses réglages au **même** `config.yaml`.

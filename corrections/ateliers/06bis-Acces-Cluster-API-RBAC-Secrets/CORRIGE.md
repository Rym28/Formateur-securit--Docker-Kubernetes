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

```bash
ss -tln | grep 6443
ss -tln | grep 10250
curl -sk https://127.0.0.1:6443/api
cat scripts/voir-identite-admin.sh
bash scripts/voir-identite-admin.sh
```

Résultat : `*:6443` et `*:10250` (toutes les adresses), puis une réponse qui contient `"code": 401` ; `subject=O = system:masters, CN = system:admin`, puis `notAfter=…` (un an après l'installation).

Réponses :
1. Le groupe de sécurité AWS (port 22 seul). En production : pare-feu, API sur réseau privé ou VPN, liste d'adresses.
   > *À dire :* « L'API Kubernetes ne doit jamais être visible depuis Internet. Ici c'est le pare-feu AWS qui la cache ; chez vous, qui la cache ? »
2. On ne peut pas révoquer ce certificat : il faut faire tourner l'autorité (`k3s certificate rotate-ca`) ou attendre l'expiration. D'où : une identité par personne, jamais le kubeconfig admin dans la CI.
   > *À dire :* « Ce fichier, c'est un passe-partout valable un an, impossible à annuler. Le jour où quelqu'un part avec, il faut changer toutes les serrures. »

---

## Exercice 2 : Le jeton du pod et le binding oublié

Fichiers : `sa-campus-backend.yaml` : `automountServiceAccountToken: false`

```bash
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
cat scripts/voler-jeton.sh
bash scripts/voler-jeton.sh
kubectl create clusterrolebinding debug-campus --clusterrole=cluster-admin --serviceaccount=campus:default
bash scripts/voler-jeton.sh
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default
kubectl get clusterrolebindings -o wide | grep -w cluster-admin
kubectl delete clusterrolebinding debug-campus
kubectl apply -f manifests/sa-campus-backend.yaml
kubectl set serviceaccount deployment campus-backend campus-backend -n campus
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken":false}'
kubectl rollout status deployment/campus-backend -n campus --timeout=180s
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default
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

Fichiers : `rbac-dev-lecteur.yaml` : `kind: Role`, `verbs: ["get", "list", "watch"]`, `name: dev-lecteur`, `name: lecture-seule`

```bash
kubectl apply -f starter/rbac-dev-lecteur.yaml
kubectl auth can-i list pods -n campus --as=system:serviceaccount:campus:dev-lecteur
kubectl auth can-i get secrets -n campus --as=system:serviceaccount:campus:dev-lecteur
kubectl auth can-i delete pods -n campus --as=system:serviceaccount:campus:dev-lecteur
kubectl auth can-i list pods -n kube-system --as=system:serviceaccount:campus:dev-lecteur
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

```bash
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
cat scripts/activer-chiffrement.sh
bash scripts/activer-chiffrement.sh
kubectl get secrets -A -o json | kubectl replace -f - > /dev/null
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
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

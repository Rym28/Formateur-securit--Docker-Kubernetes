# Corrigé — Atelier 06 : Accès au cluster, RBAC, Secrets

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (70 min)

Étape 0 : 2 · Ex. 1 : 10 · Ex. 2 : 23 · Ex. 3 : 15 · Ex. 4 : 20.

Scripts fournis dans `scripts/` : `voir-identite-admin.sh` (Ex. 1), `voler-jeton.sh` (Ex. 2), `kubectl-dev.sh` (Ex. 3, kubectl avec `--kubeconfig=/dev/null` et un jeton de 2 h de `dev-lecteur`), `activer-chiffrement.sh` (Ex. 4 : réglage, redémarrage, attente de l'API puis de `k3s secrets-encrypt status`), `lire-secret-brut.sh`. Faites-les lire (`cat`) avant de les lancer.

Ex. 2 : `kubectl set serviceaccount` suffit à retirer le jeton, car le compte `campus-backend` porte `automountServiceAccountToken: false`.

## Trous à compléter

Fichiers complets dans `solutions/`. Le stagiaire travaille maintenant dans `~/atelier06` (copie du dossier de l'atelier).

| Exercice | Attendu |
| :--- | :--- |
| 2 | `kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default` |
| 2 | `kubectl delete clusterrolebinding debug-campus` |
| 2 | `sa-campus-backend.yaml` : `automountServiceAccountToken: false` |
| 3 | `rbac-dev-lecteur.yaml` : `kind: Role`, `verbs: ["get", "list", "watch"]`, `name: dev-lecteur`, `name: lecture-seule` |
| 4 | `kubectl get secrets -A -o json \| kubectl replace -f - > /dev/null` |

Erreurs fréquentes : `kind: ClusterRole` (le RoleBinding le refuse avec `kind: Role` dans `roleRef`) ; `verbs: get, list, watch` sans crochets (YAML le lit comme un texte : `cannot unmarshal string`).

## Réponses

**Exercice 1**
1. Le groupe de sécurité AWS (port 22 seul). En production : pare-feu, API sur réseau privé ou VPN, liste d'adresses.
2. On ne peut pas révoquer le certificat : il faut faire tourner l'autorité (`k3s certificate rotate-ca`) ou attendre l'expiration. D'où : une identité par personne, jamais le kubeconfig admin dans la CI.

**Exercice 2**
1. Ouverte : chaque ligne doit avoir un propriétaire et une raison ; les bindings Helm de k3s (traefik) sont normaux.
2. Ouverte : la plupart des applications n'en ont aucun besoin (opérateurs, outils de supervision exceptés).

**Exercice 3**
1. Un jeton court limite la fenêtre d'usage s'il fuit ; le certificat admin vit un an sans révocation.

**Exercice 4**
1. Il protège contre la lecture de la base ou d'une **sauvegarde** sans la clé ; pas contre root sur le serveur (la clé est à côté) ni contre un compte qui a `get secrets`.
2. Sur **chaque** serveur (plan de contrôle) ; avec etcd, rechiffrer une fois les Secrets.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| `curl: not found` dans le backend | image différente | utiliser `wget` ou un pod outil |
| `kubectl-dev.sh get secrets` réussit | kubeconfig admin chargé | vérifier `--kubeconfig=/dev/null` dans le script |
| `kubectl replace` affiche `Conflict` sur `k3s-serving` | k3s a réécrit ce Secret entre-temps | sans gravité : il est déjà chiffré |
| `activer-chiffrement.sh` ne rend pas la main | k3s ne redémarre pas | Ctrl+C, puis `sudo journalctl -u k3s -n 50` |
| k3s ne redémarre pas | `config.yaml` mal écrit | `sudo journalctl -u k3s -n 50` |

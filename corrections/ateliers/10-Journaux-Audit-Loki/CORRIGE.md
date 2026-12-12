# Corrigé — Atelier 10 : Journaux de sécurité : audit et Loki

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (45 min)

Étape 0 : 3 · Ex. 1 : 12 · Ex. 2 : 15 · Ex. 3 : 15.

## Trous à compléter

Politique complète dans `solutions/`.

| Exercice | Attendu |
| :--- | :--- |
| 1 | `audit-policy.yaml` : règle 1 `level: Metadata`, règle 2 `level: RequestResponse`, règle 4 `level: None` |
| 2 | `kubectl get events -A --field-selector type=Warning` |
| 3 | `bash scripts/requete-loki.sh '{job="k3s-audit"} \|= "porte-derobee"'` |

Erreurs fréquentes : `metadata` en minuscules (k3s ne redémarre pas : `journalctl -u k3s` cite la politique) ; `RequestResponse` sur les Secrets (le mot de passe est recopié en clair dans `audit.log`).

## Scripts fournis (dossier `starter/`)

| Fichier | Rôle |
| :--- | :--- |
| `scripts/lire-secrets-depuis-pod.sh` | la commande de l'attaquant : `wget` vers l'API server depuis `campus-postgres`, avec le jeton du pod |
| `scripts/enquete-audit.sh secrets\|porte-derobee` | les deux filtres `jq` de l'enquête sur `audit.log` (à lancer avec `sudo`) |
| `scripts/attendre-loki.sh` | boucle sur `localhost:3100/ready` |
| `scripts/requete-loki.sh '<LogQL>' [limite]` | `curl` vers `query_range` (dernière heure, 5 lignes, ordre chronologique), lignes coupées à 160 caractères |
| `manifests/generateur.yaml` | pod qui écrit 10 lignes « EVENEMENT i : tentative d acces suspecte… » puis s'arrête |

## Réponses

**Exercice 2**
1. Le compte `campus:default` tente de lister les Secrets (403), `system:admin` crée un binding `cluster-admin` pour ce compte, le compte relit les Secrets (200), le binding est supprimé. L'alerte aurait dû porter sur le **403** depuis un pod, puis sur la création d'un binding `cluster-admin`.
2. Rien : `system:admin` est partagé. Il faut une identité par personne (certificat ou OIDC) et un compte dédié pour la CI.

**Exercice 3**
1. Non : root sur le nœud peut aussi atteindre Loki. En production, Loki (ou un SIEM) sur une autre machine, avec rétention et accès séparés.
2. Ajouter Loki comme source de données dans Grafana : les requêtes LogQL deviennent des panneaux, puis des règles d'alerte (ex. un `403` sur les Secrets, une création de binding `cluster-admin`). À montrer en démonstration si un Grafana est disponible.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| k3s ne redémarre pas | politique d'audit invalide | supprimer `20-audit.yaml`, relire le journal |
| `kubectl get nodes` en erreur juste après le redémarrage | API server pas encore prête | attendre 10 s, relancer |
| `requete-loki.sh` n'affiche rien | Promtail pas encore prêt, ou port-forward arrêté | relancer le port-forward, attendre 1 min, relancer |
| `enquete-audit.sh` sans ligne `porte-derobee` | actions faites avant l'activation | rejouer l'exercice 2 |

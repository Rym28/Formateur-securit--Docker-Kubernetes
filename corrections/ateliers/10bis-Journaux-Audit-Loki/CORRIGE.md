# Corrigé — Atelier 10bis : Journaux de sécurité : audit et Loki (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (50 min, version mission : environ 5 minutes de plus que l'atelier 10)** : Étape 0 : 3 · Ex. 1 : 12 · Ex. 2 : 15 · Ex. 3 : 15.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 2 b) prédiction | une trace reste-t-elle ? | **oui**, dans le journal d'audit : le binding disparaît du cluster, pas du journal |
| 2 c) enquête | les deux recherches | `sudo bash scripts/enquete-audit.sh secrets` puis `sudo bash scripts/enquete-audit.sh porte-derobee` |
| 2 c) réponses | qui, depuis où, au profit de qui, quand | `system:serviceaccount:campus:default`, d'abord `403` puis `200`, depuis l'adresse du pod (`10.42.0.x`) ; créée par `system:admin` au profit de `campus/default` ; supprimée quelques secondes après (heure UTC) |
| 3 a) prédiction | `kubectl logs` après suppression ? | **non** : les journaux partent avec le pod ; **Loki** les a gardés |
| 3 d) prédiction | que reste-t-il ? | `0` ligne dans le fichier ; **Loki** a toujours les lignes |

> *À dire (enquête 2 c) :* « L'attaquant a refermé la porte, mais le journal a tout noté : qui, quoi, quand, depuis où. Sans journal d'audit, cette attaque serait invisible. »

---

## Exercice 1 : Activer l'audit de l'API server

Fichiers : `audit-policy.yaml` : règle 1 `level: Metadata`, règle 2 `level: RequestResponse`, règle 4 `level: None`

```bash
cat audit/20-audit.yaml
sudo mkdir -p /var/lib/rancher/k3s/server/logs /etc/rancher/k3s/config.yaml.d
sudo install -m 600 audit/audit-policy.yaml /var/lib/rancher/k3s/server/audit-policy.yaml
sudo install -m 644 audit/20-audit.yaml /etc/rancher/k3s/config.yaml.d/20-audit.yaml
sudo systemctl restart k3s
kubectl get nodes
sudo ls -lh /var/lib/rancher/k3s/server/logs/
```

Résultat : le nœud `Ready`, puis un fichier `audit.log`.

---

## Exercice 2 : Jouer l'attaque, puis enquêter

```bash
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s
bash scripts/lire-secrets-depuis-pod.sh
kubectl create clusterrolebinding porte-derobee --clusterrole=cluster-admin --serviceaccount=campus:default
bash scripts/lire-secrets-depuis-pod.sh
kubectl delete clusterrolebinding porte-derobee
sudo bash scripts/enquete-audit.sh secrets
sudo bash scripts/enquete-audit.sh porte-derobee
kubectl get events -n campus
kubectl get events -A --field-selector type=Warning
```

Résultat : `403 Forbidden` : le compte du pod n'a pas le droit ; le second essai affiche le début de la liste des Secrets (`SecretList`) ; des lignes `Normal` (`Scheduled`, `Pulled`, `Started`…), puis quelques `Warning` (ou `No resources found`). Kubernetes **efface les événements après une heure** : pour les garder, on les exporte vers Loki (par exemple avec *kubernetes-event-exporter*).

Réponses :
1. Le compte `campus:default` tente de lister les Secrets (403), `system:admin` crée un binding `cluster-admin`, le compte relit les Secrets (200), le binding est supprimé. L'alerte aurait dû porter sur le **403** puis sur la création du binding.
   > *À dire :* « Le binding a disparu du cluster, pas du journal. L'audit, c'est la caméra de surveillance : on ne peut pas effacer ce qu'elle a déjà filmé. »
2. Rien : `system:admin` est partagé. Il faut une identité par personne (certificat ou OIDC) et un compte dédié pour la CI.
   > *À dire :* « Si tout le monde utilise le même badge, la caméra montre le badge, pas la personne. »

---

## Exercice 3 : Mettre les traces hors de portée avec Loki

```bash
kubectl apply -f manifests/generateur.yaml
kubectl -n campus get pod generateur
kubectl -n campus delete pod generateur
kubectl -n monitoring rollout status statefulset/loki --timeout=180s
kubectl -n monitoring port-forward svc/loki 3100:3100 > /dev/null 2>&1 &
bash scripts/attendre-loki.sh
bash scripts/requete-loki.sh '{namespace="campus", pod="generateur"} |= "suspecte"'
bash scripts/requete-loki.sh '{job="k3s-audit"} |= "porte-derobee"'
sudo truncate -s 0 /var/lib/rancher/k3s/server/logs/audit.log
sudo grep -c porte-derobee /var/lib/rancher/k3s/server/logs/audit.log
bash scripts/requete-loki.sh '{job="k3s-audit"} |= "porte-derobee"'
```

Résultat : `Loki est prêt.` ; `EVENEMENT 1 : tentative d acces suspecte…` à `EVENEMENT 5`, puis des lignes d'audit qui contiennent `porte-derobee` ; `0` dans le fichier, mais Loki affiche toujours les lignes.

Réponses :
1. Non : root sur le nœud peut aussi atteindre Loki. En production : Loki (ou un SIEM) sur une autre machine, avec accès séparés.
   > *À dire :* « Garder les preuves dans la maison du cambrioleur, ce n'est pas les mettre à l'abri. On les envoie ailleurs. »
2. Ajouter Loki comme source dans Grafana : les requêtes LogQL deviennent des panneaux, puis des alertes.
   > *À dire :* « La requête qu'on vient de taper peut tourner toute seule, toutes les minutes, et prévenir quelqu'un. »

---

## Pièges fréquents

* `metadata` en minuscules (k3s ne redémarre pas : `journalctl -u k3s` cite la politique) ; `RequestResponse` sur les Secrets (le mot de passe est recopié en clair dans `audit.log`).

---

## Pour le formateur

### Scripts fournis (dossier `starter/`)

| Fichier | Rôle |
| :--- | :--- |
| `scripts/lire-secrets-depuis-pod.sh` | la commande de l'attaquant : `wget` vers l'API server depuis `campus-postgres`, avec le jeton du pod |
| `scripts/enquete-audit.sh secrets\|porte-derobee` | les deux filtres `jq` de l'enquête sur `audit.log` (à lancer avec `sudo`) |
| `scripts/attendre-loki.sh` | boucle sur `localhost:3100/ready` |
| `scripts/requete-loki.sh '<LogQL>' [limite]` | `curl` vers `query_range` (dernière heure, 5 lignes, ordre chronologique), lignes coupées à 160 caractères |
| `manifests/generateur.yaml` | pod qui écrit 10 lignes « EVENEMENT i : tentative d acces suspecte… » puis s'arrête |

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| k3s ne redémarre pas | politique d'audit invalide | supprimer `20-audit.yaml`, relire le journal |
| `kubectl get nodes` en erreur juste après le redémarrage | API server pas encore prête | attendre 10 s, relancer |
| `requete-loki.sh` n'affiche rien | Promtail pas encore prêt, ou port-forward arrêté | relancer le port-forward, attendre 1 min, relancer |
| `enquete-audit.sh` sans ligne `porte-derobee` | actions faites avant l'activation | rejouer l'exercice 2 |

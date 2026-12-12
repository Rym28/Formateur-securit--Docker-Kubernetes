# Corrigé — Atelier 14 : Audits et plan de durcissement

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (90 min + 35 min de restitution)

Étape 0 : 5 · Ex. 1 mesure : 20 · Ex. 2 sauvegarde et écart CIS : 15 · Ex. 3 quick wins et remesure : 20 · Ex. 4 plan : 30 · restitution : 3 min par stagiaire, puis échanges.

Scripts de l'atelier : `etat-securite.sh` (indicateurs), `lancer-kube-bench.sh <sortie>` (télécharge kube-bench v0.17.0 la première fois, profil `k3s-cis-1.11`, affiche le bilan), `scanner-images.sh` (`trivy k8s` en arrière-plan vers `trivy-campus.txt`). Fichiers : `30-cis.yaml` (copié dans `/etc/rancher/k3s/config.yaml.d/`), `patch-clusterip.json` (quick win A).

## Trous à compléter

Fichiers complets dans `solutions/`.

| Exercice | Attendu |
| :--- | :--- |
| 2 | `30-cis.yaml` : `kube-apiserver-arg+:` et `service-account-extend-token-expiration=false` |
| 3 A | `patch-clusterip.json` : `"value": "ClusterIP"` |
| 3 B | `kubectl label namespace campus pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted --overwrite` |
| 3 C | `kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken": false}'` |

Erreurs fréquentes : `kube-apiserver-arg:` sans `+` (k3s redémarre, mais les arguments de l'audit de l'atelier 10 sont remplacés : plus de journal d'audit) ; `"false"` entre guillemets dans le patch (`cannot unmarshal string into … bool`).

## Valeurs mesurées (lab du 11/12/2026)

* `etat-securite.sh` : 4/11 au départ, 7/11 après les quick wins.
* kube-bench `k3s-cis-1.11` : 2 FAIL (1.2.26 sans objet en SQLite, 1.2.30 corrigé), 33 WARN.
* `trivy k8s` : backend 10 C / 48 H, frontend 3 C / 75 H, postgres 1 C / 25 H.
* k3s v1.37.3 installé, à jour le 12/12/2026 (branche 1.37 et `stable` : v1.37.3). Discussion : une branche est maintenue environ un an ; la version vieillit dès la fin de la formation (veille, montée planifiée).

## Réponses

**Exercice 1**
1. Comparer `kubectl get nodes` au canal de la branche : une branche mineure est maintenue environ un an ; viser au plus une mineure de retard et les correctifs du mois. Dans six mois : surveiller la fin de maintenance de la branche 1.37 et les CVE de l'API server.
2. Les failles sont publiées **après** la construction : une image se rescanne et se reconstruit régulièrement.

**Exercice 4**
1. Ouverte : souvent la fermeture d'une exposition (API, NodePort de base) ou la sauvegarde testée.
2. Ouverte : objectif de 7 jours pour une CRITICAL exposée.

## Grille du plan

| Critère | Acquis si |
| :--- | :--- |
| Mesures | départ et arrivée renseignés, commandes rejouables |
| Vague 1 | 3 à 5 actions, chacune avec une personne et une preuve |
| Ordre | exposition avant durcissement interne ; observer avant bloquer ; sauvegarde avant changement |
| Suivi | indicateurs chiffrés, date du premier audit mensuel |

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| `lancer-kube-bench.sh` : téléchargement refusé | GitHub filtré | fournir l'archive sur une clé ou le dépôt, la décompresser dans `~/atelier14/kube-bench` |
| `trivy-campus.txt` reste vide | scan long (première base Java) ou erreur | lire `trivy.log` ; lancer l'étape 0 pendant le cours |
| `kubectl get nodes` refuse la connexion après le redémarrage | k3s redémarre | attendre 10 à 20 s, relancer |
| l'audit de l'atelier 10 disparaît | `kube-apiserver-arg:` sans `+` | remettre le `+` dans chaque fichier |

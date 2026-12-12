# Corrigé — Atelier 07 : Pods durcis et NetworkPolicies

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (80 min)

Étape 0 : 3 · Ex. 1 évasion : 10 · Ex. 2 PSA baseline : 12 · Ex. 3 Campus restricted : 20 · Ex. 4 NetworkPolicies : 30 · marge : 5.

## Trous à compléter

Fichiers complets dans `solutions/`. Le stagiaire travaille dans `~/atelier07` (copie du dossier de l'atelier).

| Exercice | Attendu |
| :--- | :--- |
| 2 | `kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=baseline` |
| 3 | `backend-durci.yaml` : `runAsNonRoot: true`, `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `drop: ["ALL"]` |
| 4 | `netpol-03-base.yaml` : `policyTypes: ["Egress"]` (backend-sortie), `["Ingress"]` (postgres), `app.kubernetes.io/name: campus-backend` |

Erreurs fréquentes : `drop: ALL` sans crochets (`cannot unmarshal string into … []Capability`) ; `Egress` et `Ingress` inversés (le Campus renvoie 500 : la base reste injoignable).

## Réponses

**Exercice 1**
1. Tout titulaire de `create pods` (ou de Deployments) dans un namespace sans PSA : oui, il pourrait créer ce pod.

**Exercice 2** : pas de question.

**Exercice 3**
1. Dans les événements (`FailedCreate`) et le statut du ReplicaSet, pas dans `kubectl apply`. Dans le pipeline : `kubectl rollout status --timeout` échoue, ou l'analyse statique (atelier 09) l'aurait détecté avant.
2. Ouverte.

**Exercice 4**
1. Une NetworkPolicy ne s'applique qu'aux pods qu'elle **sélectionne** : la sortie du backend et l'entrée de la base sont deux décisions sur deux pods différents ; en default-deny, il faut ouvrir les deux.
2. Ouverte.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| backend `CrashLoopBackOff` en restricted | `/tmp` non monté | vérifier le volume `emptyDir` |
| la simulation `restricted` avertit encore | un ancien pod non durci s'arrête encore | attendre quelques secondes et relancer |
| Campus 504 après netpol 02 et 03 | anciennes connexions à la base | `rollout restart` du backend |
| intrus encore `OUVERT` | contrôleur réseau lent | attendre 5 s et relancer `bash scripts/tester.sh …` |
| `tester.sh` affiche `fermé` dès le début | pod `intrus` pas prêt | relancer les `kubectl wait` |

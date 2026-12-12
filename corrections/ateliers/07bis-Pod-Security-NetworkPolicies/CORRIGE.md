# Corrigé — Atelier 07bis : Pods durcis et NetworkPolicies (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (85 min, version mission : environ 5 minutes de plus que l'atelier 07)** : Étape 0 : 3 · Ex. 1 évasion : 10 · Ex. 2 PSA baseline : 12 · Ex. 3 Campus restricted : 20 · Ex. 4 NetworkPolicies : 30 · marge : 5.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 a) enquête | les trois réglages dangereux | `privileged: true` (tous les pouvoirs du noyau), `hostPID: true` (voit et entre dans les processus du nœud), `hostPath: /` monté sur `/noeud` (tout le disque du nœud) |
| 1 b) mission | preuves 2 et 3 | `id -un` (ou `whoami`) → `root` ; `grep -c …` → `1` |
| 2 a) prédiction | pods refusés par `restricted` | les pods du Campus de départ : root, pas de `securityContext`, capabilities non retirées, pas de seccomp ; et `evasion` |
| 2 b) prédiction | le pod d'évasion est-il accepté ? | **non** : `hostPID`, `hostPath`, `privileged` |
| 3 c) prédiction | `test-nu` est-il accepté ? | **non** : même un pod banal doit déclarer `runAsNonRoot`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `seccompProfile` |
| 4 b) prédiction | les intrus joignent-ils la base ? | **oui, les deux** : un namespace ne sépare pas le réseau |
| 4 c) prédiction | le Campus répond-il après le socle ? | **non** : tout est fermé, y compris les flux du Campus |

> *À dire (prédiction 4 b) :* « Le namespace pirate ne change rien : sans règle réseau, un namespace range, il ne protège pas. »

### Animer la version mission

* Enquête 1 a) : faire lire le manifest **avant** de le créer, et lister les trois réglages au tableau.
* Prédictions : les faire écrire avant chaque commande, puis comparer à voix haute ; la plus souvent fausse est la 4 b).

---

## Exercice 1 : S'évader d'un pod

```bash
cat manifests/pod-evasion.yaml
kubectl apply -f manifests/pod-evasion.yaml
kubectl wait --for=condition=Ready pod/evasion -n campus --timeout=90s
kubectl exec -n campus evasion -- nsenter -t 1 -m -u -i -n -p -- hostname
kubectl exec -n campus evasion -- nsenter -t 1 -m -u -i -n -p -- id -un
kubectl exec -n campus evasion -- grep -c client-key-data /noeud/etc/rancher/k3s/k3s.yaml
```

Résultat : `lab`, `root`, `1`. Depuis un pod, vous êtes root sur le nœud.

Réponses :
1. Tout titulaire de `create pods` (ou de Deployments) dans un namespace sans Pod Security : oui, il pourrait créer ce pod.
   > *À dire :* « Pouvoir créer un pod privilégié, c'est pouvoir devenir root sur le nœud. Le droit « créer un pod » est donc un droit d'administrateur, s'il n'y a pas de garde-fou. »

---

## Exercice 2 : Interdire les pods dangereux

```bash
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=baseline
kubectl label --overwrite ns campus pod-security.kubernetes.io/warn=restricted
kubectl delete pod evasion -n campus --grace-period=1
kubectl apply -f manifests/pod-evasion.yaml
```

Résultat : la simulation affiche `Warning: existing pods in namespace "campus" violate…` avec la liste des pods non conformes ; le passage en `baseline` signale le pod `evasion` ; `pods "evasion" is forbidden: violates PodSecurity "baseline:latest": host namespaces (hostPID=true), hostPath volumes…`.

---

## Exercice 3 : Passer le Campus en `restricted`

Fichiers : `backend-durci.yaml` : `runAsNonRoot: true`, `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `drop: ["ALL"]`

```bash
kubectl apply -f manifests/postgres-durci.yaml -f manifests/frontend-durci.yaml
kubectl rollout status deployment/campus-postgres -n campus --timeout=120s
kubectl apply -f manifests/backend-durci.yaml
kubectl rollout status deployment/campus-backend -n campus --timeout=240s
kubectl exec -n campus deploy/campus-backend -- id -u
kubectl exec -n campus deploy/campus-backend -- touch /app/pirate
curl -s -o /dev/null -w '%{http_code}\n' localhost:30080/api/dashboard
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
kubectl run test-nu -n campus --image=busybox:1.37 -- sleep 60
kubectl create deployment test-deploy -n campus --image=busybox:1.37 -- sleep 60
kubectl get deployment test-deploy -n campus
kubectl get events -n campus | grep FailedCreate
kubectl delete deployment test-deploy -n campus
```

Résultat : `10001`, puis `touch: /app/pirate: Read-only file system`, puis `200` ; `namespace/campus labeled`, puis `pods "test-nu" is forbidden: violates PodSecurity "restricted:latest"…` ; `test-deploy 0/1`, puis `FailedCreate … forbidden: violates PodSecurity "restricted:latest"…`.

Réponses :
1. Dans les événements (`FailedCreate`) et le statut du ReplicaSet, pas dans `kubectl apply`. Dans le pipeline : `kubectl rollout status --timeout` échoue, ou l'analyse statique (atelier 09) l'aurait vu avant.
   > *À dire :* « Le Deployment est accepté, mais ses pods sont refusés en silence. Il faut regarder le résultat, pas seulement la commande. »
2. Ouverte.
   > *À dire :* « Chaque namespace sans profil, c'est un endroit où un pod dangereux passe sans contrôle. »

---

## Exercice 4 : Cloisonner le réseau

Fichiers : `netpol-03-base.yaml` : `policyTypes: ["Egress"]` (backend-sortie), `["Ingress"]` (postgres), `app.kubernetes.io/name: campus-backend`

```bash
kubectl apply -f manifests/intrus.yaml
kubectl wait --for=condition=Ready pod/intrus -n campus --timeout=60s
kubectl wait --for=condition=Ready pod/intrus -n pirate --timeout=60s
cat scripts/tester.sh
bash scripts/tester.sh campus campus-postgres 5432
bash scripts/tester.sh pirate campus-postgres 5432
cat manifests/netpol-01-socle.yaml
kubectl apply -f manifests/netpol-01-socle.yaml
sleep 5
bash scripts/tester.sh pirate campus-postgres 5432
curl -s -m 10 -o /dev/null -w '%{http_code}\n' http://localhost/api/dashboard
kubectl apply -f manifests/netpol-02-web.yaml
kubectl apply -f manifests/netpol-03-base.yaml
kubectl rollout restart deployment/campus-backend -n campus
kubectl rollout status deployment/campus-backend -n campus --timeout=240s
curl -s -o /dev/null -w '%{http_code}\n' http://localhost/api/dashboard
bash scripts/tester.sh campus campus-postgres 5432
bash scripts/tester.sh pirate campus-postgres 5432
```

Résultat : `OUVERT` deux fois ; `fermé`, puis `000` ou `50x` : tout est coupé, Campus compris ; `200`, puis `fermé` deux fois.

Réponses :
1. Une NetworkPolicy ne s'applique qu'aux pods qu'elle **sélectionne** : la sortie du backend et l'entrée de la base sont deux décisions sur deux pods ; en default-deny, il faut ouvrir les deux.
   > *À dire :* « Il faut une porte de sortie chez l'un, et une porte d'entrée chez l'autre. Une seule ne suffit pas, comme pour un appel : il faut appeler et décrocher. »
2. Ouverte.
   > *À dire :* « Un namespace sans NetworkPolicy, c'est un étage sans portes intérieures. »

---

## Pièges fréquents

* `drop: ALL` sans crochets (`cannot unmarshal string into … []Capability`) ; `Egress` et `Ingress` inversés (le Campus renvoie 500 : la base reste injoignable).

---

## Pour le formateur

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| backend `CrashLoopBackOff` en restricted | `/tmp` non monté | vérifier le volume `emptyDir` |
| la simulation `restricted` avertit encore | un ancien pod non durci s'arrête encore | attendre quelques secondes et relancer |
| Campus 504 après netpol 02 et 03 | anciennes connexions à la base | `rollout restart` du backend |
| intrus encore `OUVERT` | contrôleur réseau lent | attendre 5 s et relancer `bash scripts/tester.sh …` |
| `tester.sh` affiche `fermé` dès le début | pod `intrus` pas prêt | relancer les `kubectl wait` |

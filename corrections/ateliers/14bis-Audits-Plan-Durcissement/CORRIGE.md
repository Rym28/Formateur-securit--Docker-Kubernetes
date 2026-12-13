# Corrigé — Atelier 14bis : Audits et plan de durcissement (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (95 min, version mission : environ 5 minutes de plus que l'atelier 14)** : Étape 0 : 5 · Ex. 1 mesure : 20 · Ex. 2 sauvegarde et écart CIS : 15 · Ex. 3 quick wins et remesure : 20 · Ex. 4 plan : 30 · restitution : 3 min par stagiaire, puis échanges.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 a) enquête | le script ne fait-il que lire ? | **oui** : uniquement des `kubectl get` |
| 3 e) mission | les trois preuves | `curl --max-time 3 http://localhost:30432` ; `kubectl run essai -n campus --image=busybox:1.36 --privileged --dry-run=server` ; `kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount` |
| 3 f) prédiction | `FAIL` restants | deux : `1.2.26` (sans objet avec SQLite) et `4.2.4` (read-only-port, pour le plan) ; `1.2.30` passe en `PASS` ; le `SCORE` monte |

> *À dire (1 a) :* « Avant de lancer un script d'audit, on vérifie ce qu'il fait. Un auditeur qui casse le cluster qu'il mesure, ça arrive. »

---

## Exercice 1 : Mesurer l'état de départ

### Corrigé étape par étape

#### a) Mesurer l'état de sécurité du cluster avec un script dont vous vérifiez d'abord qu'il ne fait que lire.

```bash
grep -n kubectl etat-securite.sh
bash etat-securite.sh | tee etat-avant.txt
```

#### b) Mesurer l'écart au benchmark CIS de k3s (le script télécharge kube-bench la première fois, puis lance toujours la même commande).

```bash
bash lancer-kube-bench.sh cis-avant.txt
grep "^\[FAIL\]" cis-avant.txt
grep -A6 "^1.2.30" cis-avant.txt
```

#### c) Mesurer le retard de version de k3s, lire le scan des images, puis noter ces mesures dans le plan.

```bash
kubectl get nodes
curl -s -o /dev/null -w '%{redirect_url}\n' https://update.k3s.io/v1-release/channels/v1.37
curl -s -o /dev/null -w '%{redirect_url}\n' https://update.k3s.io/v1-release/channels/stable
cat trivy-campus.txt
```

Résultat : une liste de contrôles `✔` ou `✘`, des indicateurs, puis une ligne `SCORE : …` ; trois `FAIL` (`1.2.26`, `1.2.30`, `4.2.4`). `1.2.30`, que vous corrigerez. `1.2.26` (`--etcd-cafile`), sans objet ici : la base de ce k3s est SQLite, pas etcd. Sur un k3s à plusieurs serveurs avec etcd embarqué, il faut le vérifier ; `v1.37.3+k3s…` dans la colonne `VERSION` ; deux liens qui se terminent par la dernière version publiée (le 12/12/2026 : `v1.37.3` pour les deux) ; enfin un tableau des failles `HIGH` et `CRITICAL` par image.

Réponses :
1. Comparer `kubectl get nodes` au canal `stable` : viser au plus une version mineure de retard et les correctifs du mois.
   > *À dire :* « Un cluster qui n'est pas mis à jour accumule les failles connues : celles que les robots cherchent en premier. »
2. Les failles sont publiées **après** la construction : une image se rescanne et se reconstruit régulièrement.
   > *À dire :* « Une image ne s'abîme pas, mais nos connaissances changent : ce qui était sain hier a une faille connue aujourd'hui. »

---

## Exercice 2 : Sauvegarder, puis corriger l'écart CIS

### Corrigé étape par étape

#### a) Sauvegarder la base de k3s et ses clés avant toute correction, dans un dossier lisible par root seul, et vérifier la copie.

```bash
sudo install -d -m 700 /root/sauvegarde-k3s
sudo sqlite3 /var/lib/rancher/k3s/server/db/state.db ".backup '/root/sauvegarde-k3s/state.db'"
sudo cp -a /var/lib/rancher/k3s/server/token /var/lib/rancher/k3s/server/cred /var/lib/rancher/k3s/server/tls /etc/rancher/k3s /root/sauvegarde-k3s/
sudo sqlite3 /root/sauvegarde-k3s/state.db 'PRAGMA integrity_check;'
```

#### b) Corriger un écart CIS par un fichier de configuration de k3s, sans perdre les réglages des ateliers précédents.

Fichier complet (`solutions/30-cis.yaml`) :

```yaml
# Écarts CIS corrigés (kube-bench, profil k3s-cis-1.11)
# À copier dans /etc/rancher/k3s/config.yaml.d/, puis redémarrer k3s.
# Le « + » AJOUTE ces arguments à ceux des autres fichiers (audit, chiffrement).
kube-apiserver-arg+:
  - "service-account-extend-token-expiration=false"    # CIS 1.2.30
kube-controller-manager-arg+:
  - "terminated-pod-gc-threshold=10"                   # CIS 1.3.1
```

```bash
grep -c '???' 30-cis.yaml
sudo mkdir -p /etc/rancher/k3s/config.yaml.d
sudo cp 30-cis.yaml /etc/rancher/k3s/config.yaml.d/
sudo systemctl restart k3s
kubectl get nodes
```

Résultat : `ok` ; `lab Ready control-plane …`. Le `+` de `kube-apiserver-arg+` **ajoute** ces arguments à ceux des autres fichiers : l'audit de l'Atelier 10 et le chiffrement de l'Atelier 06 sont conservés.

---

## Exercice 3 : Trois quick wins, puis remesurer

### Corrigé étape par étape

#### a) A. fermer les deux NodePorts, et vérifier que le site répond toujours.

Fichier complet (`solutions/patch-clusterip.json`) :

```text
[
  {"op": "replace", "path": "/spec/type", "value": "ClusterIP"},
  {"op": "remove", "path": "/spec/ports/0/nodePort"}
]
```

```bash
micro patch-clusterip.json
grep -c '???' patch-clusterip.json
kubectl patch service campus-postgres -n campus --type=json --patch-file=patch-clusterip.json
kubectl patch service campus-frontend -n campus --type=json --patch-file=patch-clusterip.json
curl -sI http://localhost/ | head -n 1
```

#### b) B. protéger le namespace `campus` par Pod Security Admission.

```bash
kubectl label namespace campus pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted --overwrite
```

Trous complétés : `kubectl label namespace campus pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted --overwrite`

#### c) C. retirer le jeton automatique des pods, puis les recréer (la base d'abord : le backend y recrée ses tables).

```bash
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken": false}'
kubectl rollout restart deployment/campus-postgres -n campus
kubectl rollout status deployment/campus-postgres -n campus
```

Trous complétés : `kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken": false}'`

#### d) Recréer le backend et le site, et vérifier que le Campus fonctionne.

```bash
kubectl rollout restart deployment/campus-backend deployment/campus-frontend -n campus
kubectl rollout status deployment/campus-backend -n campus --timeout=180s
kubectl rollout status deployment/campus-frontend -n campus --timeout=120s
curl -sI http://localhost/ | head -n 1
```

#### e) Prouver les trois quick wins : trois refus attendus.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### f) Remesurer avec exactement les mêmes commandes qu'à l'exercice 1.

```bash
bash lancer-kube-bench.sh cis-apres.txt
grep "^\[FAIL\]" cis-apres.txt
bash etat-securite.sh | tee etat-apres.txt
```

Résultat : `HTTP/1.1 200 OK` ; `HTTP/1.1 200 OK` ; deux `FAIL` restent, `1.2.26` (sans objet avec SQLite) et `4.2.4` (read-only-port, à mettre dans le plan) ; `1.2.30` est passé en `PASS`. Le `SCORE` de `etat-securite.sh` monte.

---

## Exercice 4 : Écrire votre plan

### Corrigé étape par étape

#### Écrire votre plan de durcissement : des risques vérifiés, des actions en trois vagues, chacune avec un responsable et une preuve.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

Réponses :
1. Ouverte : souvent la fermeture d'une exposition (API, NodePort de la base) ou la sauvegarde testée.
   > *À dire :* « Si on ne fait qu'une chose, on ferme ce qui est ouvert sur Internet. »
2. Ouverte : viser **7 jours** pour une CRITICAL exposée.
   > *À dire :* « Le délai de correction, c'est la durée pendant laquelle la porte reste ouverte. »

---

## Pièges fréquents

* `kube-apiserver-arg:` sans `+` (k3s redémarre, mais les arguments de l'audit de l'atelier 10 sont remplacés : plus de journal d'audit) ; `"false"` entre guillemets dans le patch (`cannot unmarshal string into … bool`).

---

## Pour le formateur

### Valeurs mesurées (lab du 11/12/2026)

* `etat-securite.sh` : 4/11 au départ, 7/11 après les quick wins.
* kube-bench : 3 FAIL au départ (1.2.26 sans objet en SQLite, 1.2.30 corrigé dans l'atelier, 4.2.4 read-only-port du kubelet, à proposer dans le plan avec `kubelet-arg: read-only-port=0`), mesuré sur k3s v1.37.3 le 13/12/2026.
* `trivy k8s` : backend 10 C / 48 H, frontend 3 C / 75 H, postgres 1 C / 25 H.
* k3s v1.37.3 installé, à jour le 12/12/2026 (branche 1.37 et `stable` : v1.37.3). Discussion : une branche est maintenue environ un an ; la version vieillit dès la fin de la formation (veille, montée planifiée).

### Grille du plan

| Critère | Acquis si |
| :--- | :--- |
| Mesures | départ et arrivée renseignés, commandes rejouables |
| Vague 1 | 3 à 5 actions, chacune avec une personne et une preuve |
| Ordre | exposition avant durcissement interne ; observer avant bloquer ; sauvegarde avant changement |
| Suivi | indicateurs chiffrés, date du premier audit mensuel |

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| `lancer-kube-bench.sh` : téléchargement refusé | GitHub filtré | fournir l'archive sur une clé ou le dépôt, la décompresser dans `~/atelier14/kube-bench` |
| `trivy-campus.txt` reste vide | scan long (première base Java) ou erreur | lire `trivy.log` ; lancer l'étape 0 pendant le cours |
| `kubectl get nodes` refuse la connexion après le redémarrage | k3s redémarre | attendre 10 à 20 s, relancer |
| l'audit de l'atelier 10 disparaît | `kube-apiserver-arg:` sans `+` | remettre le `+` dans chaque fichier |

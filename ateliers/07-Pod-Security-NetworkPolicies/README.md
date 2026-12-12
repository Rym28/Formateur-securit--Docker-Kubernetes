# Atelier 07 : Durcir les pods et cloisonner le réseau

### Objectifs Pédagogiques :
* **Constater** qu'un pod privilégié prend le contrôle du nœud, puis l'**interdire** avec Pod Security Admission.
* **Déployer** le Campus en profil `restricted` : non-root, sans capabilities, système de fichiers en lecture seule.
* **Prouver** que tout pod joint la base, puis **cloisonner** le réseau avec des NetworkPolicies : tout fermer, puis ouvrir flux par flux.

> **Programme Dawan CYB102776-F, module 3** « Renforcer la sécurité d'un cluster Kubernetes » · Durée : 80 min
>
> Points traités : contrôles d'admission (Pod Security Admission) · Network Policies pour limiter les communications entre pods.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* L'exercice 1 sort d'un conteneur vers le nœud : sur **votre** machine de lab seulement.

</div>

---

## Contexte Métier

Le Campus tourne, mais rien n'empêche un développeur pressé, ou un attaquant qui a volé ses accès, de lancer un pod `privileged` qui monte le disque du nœud. Et depuis n'importe quel pod, tout le cluster est joignable, la base PostgreSQL comprise.

| Outil | La question | Comment |
| :--- | :--- | :--- |
| **Pod Security Admission (PSA)** | **quel** pod a le droit d'exister ? | un label sur le namespace : `baseline` ou `restricted` |
| **NetworkPolicy** | **qui** peut parler à **qui** ? | tout fermer, puis ouvrir : Traefik → frontend → backend → postgres (et le DNS) |

---

## Étape 0 : Repartir d'un Campus non durci (3 min)

**Résumé :** vous vous placez dans le dossier de l'atelier, vous supprimez un essai précédent, puis vous redéployez le Campus de départ.

**Terminal `lab`**

```bash
# Se place dans le dossier de l'atelier
cd ~/formation/ateliers/07-Pod-Security-NetworkPolicies

# Supprime un essai précédent (s'il existe)
kubectl delete namespace campus pirate --ignore-not-found

# Déploie le Campus de départ, non durci
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Attend que tout le Campus soit prêt (jusqu'à 4 minutes)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=240s
```

Résultat attendu : `deployment.apps/… condition met` pour chaque composant.

---

## Exercice 1 : S'évader d'un pod (10 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Trois réglages suffisent pour sortir d'un conteneur : `privileged: true`, `hostPID: true`, un volume `hostPath: /`.
* Par défaut, **rien** dans Kubernetes ne les refuse.

</div>

**Résumé :** vous lisez le pod dangereux, puis vous le créez.

**Terminal `lab`**

```bash
# Affiche le pod : repérez les trois réglages dangereux
cat manifests/pod-evasion.yaml

# Crée le pod
kubectl apply -f manifests/pod-evasion.yaml

# Attend qu'il soit prêt
kubectl wait --for=condition=Ready pod/evasion -n campus --timeout=90s
```

**Résumé :** depuis le pod, vous entrez dans le nœud et vous regardez qui vous êtes.

**Terminal `lab`**

```bash
# Entre dans le processus 1 du NŒUD et affiche le nom de la machine
kubectl exec -n campus evasion -- nsenter -t 1 -m -u -i -n -p -- hostname

# Même chose, mais affiche l'utilisateur
kubectl exec -n campus evasion -- nsenter -t 1 -m -u -i -n -p -- id -un

# Compte la clé d'administration du cluster sur le disque du nœud (sans l'afficher)
kubectl exec -n campus evasion -- grep -c client-key-data /noeud/etc/rancher/k3s/k3s.yaml
```

Résultat attendu : `lab`, `root`, `1`. Depuis un pod, vous êtes root sur le nœud.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qui, dans votre cluster, peut créer un pod ? Pourrait-il créer celui-ci ?

</div>

---

## Exercice 2 : Interdire les pods dangereux (12 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un **label** sur le namespace suffit : l'API server refuse alors les pods non conformes.
* On **simule** d'abord (`--dry-run=server`), on avertit, puis on bloque.

</div>

| Profil | Ce qu'il interdit |
| :--- | :--- |
| `baseline` | `privileged`, `hostPID` / `hostNetwork`, `hostPath`, capabilities dangereuses |
| `restricted` | en plus : root, élévation de privilèges, capabilities non retirées, pas de profil seccomp |

**Résumé :** vous simulez le profil `restricted`, puis vous bloquez au niveau `baseline` et vous avertissez au niveau `restricted`.

**Terminal `lab`**

```bash
# Simulation : affiche les pods actuels que « restricted » refuserait (rien n'est modifié)
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted

# Bloque les pods qui ne respectent pas « baseline »
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=baseline

# Avertit pour les pods qui ne respectent pas « restricted » (sans bloquer)
kubectl label --overwrite ns campus pod-security.kubernetes.io/warn=restricted
```

Résultat attendu : la simulation affiche `Warning: existing pods in namespace "campus" violate…` avec la liste des pods non conformes ; le passage en `baseline` signale le pod `evasion`.

**Résumé :** vous supprimez le pod d'évasion, puis vous essayez de le recréer.

**Terminal `lab`**

```bash
# Supprime le pod d'évasion
kubectl delete pod evasion -n campus --grace-period=1

# Essaie de le recréer : il est refusé
kubectl apply -f manifests/pod-evasion.yaml
```

Résultat attendu : `pods "evasion" is forbidden: violates PodSecurity "baseline:latest": host namespaces (hostPID=true), hostPath volumes…`

---

## Exercice 3 : Passer le Campus en `restricted` (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un pod `restricted` porte un bloc `securityContext` complet : non-root, `drop ALL`, lecture seule, seccomp.
* Un Deployment non conforme est **accepté**, mais ses pods sont refusés : l'erreur est cachée.

</div>

**Résumé :** vous lisez le bloc de sécurité du backend, puis vous déployez la base et le frontend durcis.

**Terminal `lab`**

```bash
# Affiche le bloc de sécurité du backend (et les 8 lignes qui suivent)
grep -A8 securityContext manifests/backend-durci.yaml

# Déploie la base et le frontend durcis
kubectl apply -f manifests/postgres-durci.yaml -f manifests/frontend-durci.yaml

# Attend que la base soit prête (le backend y recrée ses tables)
kubectl rollout status deployment/campus-postgres -n campus --timeout=120s
```

| Réglage du `securityContext` | Ce qu'il empêche |
| :--- | :--- |
| `runAsNonRoot: true`, `runAsUser: 10001` | tourner en root |
| `allowPrivilegeEscalation: false` | regagner des droits par un programme `setuid` |
| `capabilities.drop: ["ALL"]` | utiliser les pouvoirs de root |
| `readOnlyRootFilesystem: true` + `emptyDir` sur `/tmp` | modifier le code, déposer un outil |
| `seccompProfile: RuntimeDefault` | utiliser les appels système rares et dangereux |
| `automountServiceAccountToken: false` | voler un jeton d'accès à l'API |

**Résumé :** vous déployez le backend durci, puis vous vérifiez qu'il ne tourne pas en root, qu'il ne peut pas écrire, et que le Campus répond.

**Terminal `lab`**

```bash
# Déploie le backend durci
kubectl apply -f manifests/backend-durci.yaml

# Attend qu'il soit prêt (jusqu'à 4 minutes)
kubectl rollout status deployment/campus-backend -n campus --timeout=240s

# Affiche l'utilisateur du backend : pas root
kubectl exec -n campus deploy/campus-backend -- id -u

# Essaie d'écrire un fichier dans le code : refusé
kubectl exec -n campus deploy/campus-backend -- touch /app/pirate

# Affiche le code HTTP du Campus
curl -s -o /dev/null -w '%{http_code}\n' localhost:30080/api/dashboard
```

Résultat attendu : `10001`, puis `touch: /app/pirate: Read-only file system`, puis `200`.

**Résumé :** vous verrouillez le namespace en `restricted`, puis vous essayez un pod ordinaire.

**Terminal `lab`**

```bash
# Simulation : plus aucun avertissement (relancez si un ancien pod s'arrête encore)
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted

# Passe réellement en « restricted »
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=restricted

# Essaie un pod sans securityContext : refusé
kubectl run test-nu -n campus --image=busybox:1.37 -- sleep 60
```

Résultat attendu : `namespace/campus labeled`, puis `pods "test-nu" is forbidden: violates PodSecurity "restricted:latest"…`

**Résumé :** vous essayez le même pod dans un Deployment. Le Deployment est créé, mais aucun pod ne démarre.

**Terminal `lab`**

```bash
# Crée un Deployment sans securityContext : il est accepté
kubectl create deployment test-deploy -n campus --image=busybox:1.37 -- sleep 60

# Affiche le Deployment : 0 pod sur 1
kubectl get deployment test-deploy -n campus

# Cherche l'erreur dans les événements du namespace
kubectl get events -n campus | grep FailedCreate

# Supprime le Deployment de test
kubectl delete deployment test-deploy -n campus
```

Résultat attendu : `test-deploy   0/1`, puis `FailedCreate … forbidden: violates PodSecurity "restricted:latest"…`

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. `test-deploy` a été accepté, mais il a `0/1` pod. Où un développeur verrait-il l'erreur ? Comment la détecter dans votre pipeline ?
2. Sur votre production, `kubectl get ns -L pod-security.kubernetes.io/enforce` : combien de namespaces sans profil ?

</div>

---

## Exercice 4 : Cloisonner le réseau (30 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Sans NetworkPolicy, **tout pod de tout namespace** joint la base. k3s applique les NetworkPolicies sans rien installer de plus.
* La méthode : **tout fermer** (`default-deny`), rouvrir le **DNS**, puis chaque flux voulu, dans les deux sens.

</div>

**Résumé :** vous créez deux pods « intrus » : un dans `campus`, un dans le namespace `pirate`.

**Terminal `lab`**

```bash
# Crée le namespace pirate et les deux pods intrus
kubectl apply -f manifests/intrus.yaml

# Attend l'intrus de campus
kubectl wait --for=condition=Ready pod/intrus -n campus --timeout=60s

# Attend l'intrus de pirate
kubectl wait --for=condition=Ready pod/intrus -n pirate --timeout=60s
```

**Résumé :** vous testez si chaque intrus joint la base. Le script `tester.sh` affiche `OUVERT` ou `fermé` ; vous le relancerez à chaque étape.

**Terminal `lab`**

```bash
# Affiche le script de test (il est commenté)
cat scripts/tester.sh

# L'intrus de campus joint-il la base ?
bash scripts/tester.sh campus campus-postgres 5432

# L'intrus de pirate joint-il la base ?
bash scripts/tester.sh pirate campus-postgres 5432
```

Résultat attendu : `OUVERT` deux fois.

**Résumé :** vous fermez tout (sauf le DNS), puis vous constatez que les intrus ET le Campus sont coupés.

**Terminal `lab`**

```bash
# Affiche le socle : tout est interdit, sauf les requêtes DNS
cat manifests/netpol-01-socle.yaml

# Applique le socle
kubectl apply -f manifests/netpol-01-socle.yaml

# Attend 5 secondes que la règle s'applique
sleep 5

# Teste l'intrus de pirate
bash scripts/tester.sh pirate campus-postgres 5432

# Affiche le code HTTP du Campus par l'Ingress (abandon après 10 secondes)
curl -s -m 10 -o /dev/null -w '%{http_code}\n' http://localhost/api/dashboard
```

Résultat attendu : `fermé`, puis `000` ou `50x` : tout est coupé, Campus compris.

**Résumé :** vous rouvrez les flux du Campus, un fichier à la fois.

**Terminal `lab`**

```bash
# Ouvre Traefik → frontend → backend
kubectl apply -f manifests/netpol-02-web.yaml

# Affiche le flux backend → base : une SORTIE pour le backend ET une ENTRÉE pour la base
cat manifests/netpol-03-base.yaml

# Ouvre backend → base
kubectl apply -f manifests/netpol-03-base.yaml
```

**Résumé :** vous redémarrez le backend (connexions neuves vers la base), puis vous vérifiez : le Campus répond, les intrus restent bloqués.

**Terminal `lab`**

```bash
# Redémarre le backend
kubectl rollout restart deployment/campus-backend -n campus

# Attend la fin du redémarrage
kubectl rollout status deployment/campus-backend -n campus --timeout=240s

# Affiche le code HTTP du Campus par l'Ingress
curl -s -o /dev/null -w '%{http_code}\n' http://localhost/api/dashboard

# L'intrus de campus est bloqué
bash scripts/tester.sh campus campus-postgres 5432

# L'intrus de pirate est bloqué
bash scripts/tester.sh pirate campus-postgres 5432
```

Résultat attendu : `200`, puis `fermé` deux fois.

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Le piège des labels</strong></p>

Les NetworkPolicies choisissent les pods **par leurs labels**. Qui peut créer un pod avec le label `app.kubernetes.io/name: campus-backend` obtient l'accès à la base. RBAC (Atelier 06) et l'admission (Atelier 08) doivent donc limiter qui crée des pods dans `campus`.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi faut-il **deux** politiques (sortie du backend et entrée de la base) pour un seul flux ?
2. Sur votre production, `kubectl get networkpolicy -A` : quels namespaces n'en ont aucune ?

</div>

---

## À retenir

* Un pod `privileged` avec `hostPath: /` donne **root sur le nœud**. Pod Security Admission l'interdit par un simple **label** de namespace : simuler, avertir, puis `restricted`.
* Un pod `restricted` : non-root, `drop ALL`, pas d'élévation, lecture seule, seccomp, pas de jeton.
* Réseau : **default-deny**, DNS, puis chaque flux voulu, dans les deux sens.

L'Atelier 08 assemble RBAC et NetworkPolicies en un modèle d'entreprise, et ajoute vos propres règles d'admission avec Gatekeeper.

---

## Critères de Validation (Checklist)

- [ ] Le pod `evasion` est refusé par PSA.
- [ ] Le namespace `campus` est en `enforce=restricted` et le Campus répond.
- [ ] Les deux intrus ne joignent plus la base.
- [ ] Le Campus répond `200` par l'Ingress.

---

## Nettoyage

**Résumé :** vous supprimez le Campus (labels et NetworkPolicies compris) et le namespace `pirate`.

**Terminal `lab`**

```bash
# Supprime les namespaces campus et pirate, et tout ce qu'ils contiennent
kubectl delete namespace campus pirate
```

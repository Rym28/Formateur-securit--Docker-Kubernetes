# Énoncé corrigé — Atelier 07bis : Durcir les pods et cloisonner le réseau (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Constater** qu'un pod privilégié prend le contrôle du nœud, puis l'**interdire** avec Pod Security Admission.
* **Déployer** le Campus en profil `restricted` : non-root, sans capabilities, système de fichiers en lecture seule.
* **Prouver** que tout pod joint la base, puis **cloisonner** le réseau avec des NetworkPolicies : tout fermer, puis ouvrir flux par flux.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 07</strong></p>

Mêmes objectifs que l'Atelier 07, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier.
* Dans les fichiers YAML, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* L'exercice 1 sort d'un conteneur vers le nœud : sur **votre** machine de lab seulement.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/07bis-Pod-Security-NetworkPolicies/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Le Campus tourne, mais rien n'empêche un développeur pressé, ou un attaquant qui a volé ses accès, de lancer un pod `privileged` qui monte le disque du nœud. Et depuis n'importe quel pod, tout le cluster est joignable, la base PostgreSQL comprise.

| Outil | La question | Comment |
| :--- | :--- | :--- |
| **Pod Security Admission (PSA)** | **quel** pod a le droit d'exister ? | un label sur le namespace : `baseline` ou `restricted` |
| **NetworkPolicy** | **qui** peut parler à **qui** ? | tout fermer, puis ouvrir : Traefik → frontend → backend → postgres (et le DNS) |

---

## Étape 0 : Repartir d'un Campus non durci

**Objectif :** repartir d'un Campus de départ, non durci, dans un dossier de travail à vous.

**Terminal `lab`**

```bash
# Copie les fichiers de l'atelier dans ~/atelier07 (un essai précédent est remplacé), puis s'y place (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
rm -rf ~/atelier07
cp -r ~/formation/ateliers/07bis-Pod-Security-NetworkPolicies ~/atelier07
cd ~/atelier07

# Supprime un essai précédent (s'il existe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas)
kubectl delete namespace campus pirate --ignore-not-found

# Déploie le Campus de départ, non durci (`-f` : le fichier à appliquer)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Attend que tout le Campus soit prêt (jusqu'à 4 minutes) (`--for=condition=Available` : attend que la condition soit vraie ; `--all` : tous les objets de ce type ; `--timeout` : abandonne après ce délai)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=240s
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`deployment.apps/… condition met` pour chaque composant.

</div>

---

## Exercice 1 : S'évader d'un pod

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Trois réglages suffisent pour sortir d'un conteneur : `privileged: true`, `hostPID: true`, un volume `hostPath: /`.
* Par défaut, **rien** dans Kubernetes ne les refuse.

</div>

**a) Objectif :** repérer les réglages dangereux d'un pod, puis le créer.

**Enquête :** un collègue propose ce pod « de dépannage ». **Avant de le créer**, lisez `manifests/pod-evasion.yaml` et trouvez les **trois réglages** qui le rendent dangereux. Pour chacun, écrivez ce qu'il permet à un attaquant. Puis créez-le.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Cherchez ce qui partage quelque chose avec le **nœud** : ses processus, son disque, ses pouvoirs (cours, « Isolation des Pods : fermer les brèches »).

</details>

**Terminal `lab`**

```bash
# Affiche le pod : repérez les trois réglages dangereux
cat manifests/pod-evasion.yaml

# Crée le pod
kubectl apply -f manifests/pod-evasion.yaml

# Attend qu'il soit prêt
kubectl wait --for=condition=Ready pod/evasion -n campus --timeout=90s
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`pod/evasion created`, puis `pod/evasion condition met` : le cluster a accepté ce pod sans rien demander. Aucune règle ne l'en empêche encore.

</div>

**b) Objectif :** prouver qu'avec ce pod, on sort du conteneur.

Le pod tourne, et personne n'a rien vérifié. Voyons ce qu'un attaquant ferait de ces trois réglages.

**Mission :** prouvez qu'avec ce pod, vous êtes sorti du conteneur. Il vous faut **trois preuves** : le nom de la machine, votre utilisateur **sur le nœud**, et la présence de la clé d'administration du cluster sur son disque.

La première commande est donnée : elle entre dans le processus 1 du **nœud** (`nsenter`) et y lance `hostname`. Écrivez les deux autres.

**Terminal `lab`**

```bash
# Preuve 1 (donnée) : entre dans le processus 1 du NŒUD et affiche le nom de la machine (`nsenter -t 1 -a` : entre dans **tous** les espaces de noms du processus 1 du nœud)
kubectl exec -n campus evasion -- nsenter -t 1 -a -- hostname

# À compléter : preuve 2, même chose, mais affiche l'utilisateur (`id -un` : le nom de l'utilisateur)
kubectl exec -n campus evasion -- nsenter -t 1 -a -- id -un

# À compléter : preuve 3, compte (sans l'afficher) la clé d'administration dans /noeud/etc/rancher/k3s/k3s.yaml
kubectl exec -n campus evasion -- grep -c client-key-data /noeud/etc/rancher/k3s/k3s.yaml
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Preuve 2 : la commande qui affiche le **nom** de l'utilisateur courant (`id` avec une option, ou `whoami`).
* Preuve 3 : la commande qui **cherche** un texte dans un fichier ; `-c` compte les lignes trouvées au lieu de les afficher. `/noeud` est le disque du nœud, monté dans le pod.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`lab`, `root`, `1`. Depuis un pod, vous êtes root sur le nœud.

D'où vient `/noeud` ? Le manifest monte **le disque entier du nœud** (`hostPath`, `path: /`) dans le pod, au chemin `/noeud`. Le fichier `/noeud/etc/rancher/k3s/k3s.yaml` est donc le kubeconfig d'administration du nœud, et `client-key-data` sa clé privée : `1` veut dire qu'elle est là, lisible depuis le pod.

</div>

![Terminal lab : depuis le pod privilégié, nsenter arrive sur le nœud lab, en root, et lit la clé d'administration de k3s](images/atelier07-01-evasion-pod-privilegie.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qui, dans votre cluster, peut créer un pod ? Pourrait-il créer celui-ci ?

</div>

---

## Exercice 2 : Interdire les pods dangereux

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un **label** sur le namespace suffit : l'API server refuse alors les pods non conformes.
* On **simule** d'abord (`--dry-run=server`), on avertit, puis on bloque.

</div>

| Profil | Ce qu'il interdit |
| :--- | :--- |
| `baseline` | `privileged`, `hostPID` / `hostNetwork`, `hostPath`, capabilities dangereuses |
| `restricted` | en plus : root, élévation de privilèges, capabilities non retirées, pas de profil seccomp |

**a) Objectif :** poser une première barrière sur le namespace : simuler le profil strict, bloquer au niveau de base, avertir au niveau strict.

**Prédire, puis vérifier :** vous allez poser une barrière sur le namespace : simuler le profil strict, bloquer au niveau de base, avertir au niveau strict. **Avant** de lancer la simulation, prédisez : quels pods du Campus le profil `restricted` refuserait-il ? Pourquoi ?

**Terminal `lab`**

```bash
# Simulation : « et si le namespace campus passait au niveau restricted ? »
# `label ns campus` pose une étiquette sur le namespace campus ;
# `--dry-run=server` : l'API fait le calcul mais n'enregistre rien ;
# `--overwrite` : remplace la valeur si l'étiquette existe déjà.
# Réponse : un Warning qui liste les pods actuels que « restricted » refuserait.
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted

# À compléter : BLOQUE les pods qui ne respectent pas le profil de base (le premier profil du tableau)
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=baseline

# Avertit pour les pods qui ne respectent pas « restricted » (sans bloquer)
kubectl label --overwrite ns campus pod-security.kubernetes.io/warn=restricted
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Pod Security Admission a trois modes : `enforce` **bloque**, `warn` **avertit**, `audit` **note dans l'audit** (cours, « Pod Security Admission »).
* La simulation de la ligne précédente utilise déjà ce mode.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

la simulation affiche `Warning: existing pods in namespace "campus" violate…` avec la liste des pods non conformes ; le passage en `baseline` signale le pod `evasion`.

Pod Security se règle par **une étiquette sur le namespace**, de la forme `pod-security.kubernetes.io/<mode>=<profil>` :

Le `<mode>` dit quoi faire d'un pod non conforme : `enforce` (bloquer), `warn` (avertir), `audit` (noter au journal) ; le `<profil>` dit le niveau d'exigence : `privileged` (aucun), `baseline` (le minimum), `restricted` (le strict).

Les pods **déjà lancés** ne sont pas arrêtés : la règle s'applique à la **création** d'un pod. D'où le `Warning`, qui liste les pods qui seraient refusés s'ils étaient recréés.

</div>

**b) Objectif :** vérifier que le pod d'évasion ne peut plus être créé.

Le pod `evasion` tourne encore : la règle ne touche pas aux pods existants. Pour la mettre à l'épreuve, on le supprime, puis on essaie de le recréer, comme le ferait un attaquant.

**Prédire, puis vérifier :** le namespace est maintenant en `baseline` (bloquant). **Avant** de recréer le pod d'évasion, prédisez : sera-t-il accepté ? Si non, quel réglage le message citera-t-il ?

**Terminal `lab`**

```bash
# Supprime le pod d'évasion (`--grace-period=1` : arrête le pod en une seconde)
kubectl delete pod evasion -n campus --grace-period=1

# Essaie de le recréer : il est refusé
kubectl apply -f manifests/pod-evasion.yaml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`pods "evasion" is forbidden: violates PodSecurity "baseline:latest": host namespaces (hostPID=true), hostPath volumes…`

</div>

---

## Exercice 3 : Passer le Campus en `restricted`

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un pod `restricted` porte un bloc `securityContext` complet : non-root, `drop ALL`, lecture seule, seccomp.
* Une fois le namespace verrouillé, tout pod sans ce bloc est refusé.

</div>

**a) Objectif :** écrire le bloc de sécurité que le profil strict exige, dans le fichier du backend.

Le profil `restricted` exige quatre réglages. La base et le frontend sont déjà durcis (`postgres-durci.yaml`, `frontend-durci.yaml`) ; dans `manifests/backend-durci.yaml`, les réglages sont à écrire.

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro manifests/backend-durci.yaml
```

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `runAsNonRoot: ???` (niveau Pod) | le conteneur ne doit **jamais** démarrer en root |
| `allowPrivilegeEscalation: ???` | un programme du conteneur ne doit **pas** pouvoir gagner plus de droits que son parent |
| `readOnlyRootFilesystem: ???` | le système de fichiers du conteneur est en **lecture seule** |
| `drop: ???` | retirer **toutes** les capabilities, entre crochets et guillemets |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
    spec:
      …
      securityContext:
        runAsNonRoot: true
        runAsUser: 10001
        runAsGroup: 10001
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: backend
          image: regaieg/campus:backend-1.0.0
          ports:
            - containerPort: 8080
          envFrom:
            - configMapRef:
                name: campus-backend-config
          env:
            - name: SPRING_DATASOURCE_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: campus-postgres-secret
                  key: POSTGRES_PASSWORD
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities:
              drop: ["ALL"]
          …
```

</details>

**b) Objectif :** déployer le Campus durci, puis prouver que le backend ne tourne pas en root, ne peut pas écrire, et que le Campus répond.

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' manifests/backend-durci.yaml

# Déploie la base et le frontend durcis, puis attend la base (le backend y recrée ses tables)
kubectl apply -f manifests/postgres-durci.yaml -f manifests/frontend-durci.yaml
kubectl rollout status deployment/campus-postgres -n campus --timeout=120s

# Déploie votre backend durci, puis attend qu'il soit prêt (jusqu'à 4 minutes)
kubectl apply -f manifests/backend-durci.yaml
kubectl rollout status deployment/campus-backend -n campus --timeout=240s

# Affiche l'utilisateur du backend : pas root
kubectl exec -n campus deploy/campus-backend -- id -u

# Essaie d'écrire un fichier dans le code : refusé
kubectl exec -n campus deploy/campus-backend -- touch /app/pirate

# Le Campus répond-il ? (`-i` : affiche aussi l'en-tête de la réponse ; `head -1` : n'en garde que la 1re ligne, celle du code, 200 = OK)
curl -s -i localhost:30080/api/dashboard | head -1
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0` ; une ligne par objet (`created` pour les nouveaux comptes, `configured` pour les Deployments modifiés) et `successfully rolled out` pour la base puis le backend, sans aucun `Warning` ; puis `10001`, `touch: /app/pirate: Read-only file system` et `HTTP/1.1 200`. Le backend a perdu ses privilèges sans cesser de fonctionner. Le rôle de chaque réglage est sur la slide « Le securityContext du profil restricted ».

</div>

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Trois réglages sont des interrupteurs (`true` ou `false`) : lisez bien la phrase du tableau, deux sont « oui », un est « non ».
* La slide « Isolation des Pods : fermer les brèches » montre ces réglages ; `drop` attend une liste d'un seul mot, en majuscules.
* Si le backend est refusé à l'étape suivante, le message de PSA cite le réglage manquant.

</details>

**c) Objectif :** verrouiller le namespace au profil strict, puis voir ce qui arrive à un pod ordinaire.

Les trois composants du Campus respectent maintenant `restricted`. On peut donc passer d'**avertir** à **bloquer**, sans rien casser : c'était le but de l'avertissement.

**Prédire, puis vérifier :** **avant** de lancer `kubectl run test-nu …` (un pod tout simple, sans `securityContext`), prédisez : sera-t-il accepté ? Pourquoi ?

**Terminal `lab`**

```bash
# Passe le namespace en « restricted », en mode bloquant
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=restricted

# Essaie un pod sans securityContext : refusé (`--image` : l'image du pod)
kubectl run test-nu -n campus --image=busybox:1.37 -- sleep 60
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`namespace/campus labeled` (un `Warning` sur un ancien pod qui s'arrête encore est sans conséquence), puis `pods "test-nu" is forbidden: violates PodSecurity "restricted:latest"…`

Attention au piège : un **Deployment** non conforme, lui, est **accepté**. Ce sont ses pods qui sont refusés, sans bruit : il reste à `0/1`, et l'erreur n'apparaît que dans les événements du namespace (`FailedCreate`).

</div>

![Terminal lab : backend non root en lecture seule ; le namespace passe en restricted et refuse les pods non conformes](images/atelier07-02-namespace-restricted.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un Deployment non conforme est accepté, mais reste à `0/1` pod. Où un développeur verrait-il l'erreur ? Comment la détecter dans votre pipeline ?
2. Sur votre production, `kubectl get ns -L pod-security.kubernetes.io/enforce` : combien de namespaces sans profil ?

</div>

---

## Exercice 4 : Cloisonner le réseau

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Sans NetworkPolicy, **tout pod de tout namespace** joint la base. k3s applique les NetworkPolicies sans rien installer de plus.
* La méthode : **tout fermer** (`default-deny`), rouvrir le **DNS**, puis chaque flux voulu, dans les deux sens.

</div>

**a) Objectif :** placer deux pods « intrus », un dans `campus`, un dans un autre namespace (`pirate`), puis mesurer s'ils joignent la base.

Le script `scripts/tester.sh` tente, depuis l'intrus, une connexion vers un Service et un port (`nc -z -w 3` : ouvre la connexion sans rien envoyer, abandonne après 3 secondes). Il affiche `OUVERT` si elle réussit, `fermé` sinon. Vous le relancerez à chaque étape.

**Prédire, puis vérifier :** les deux intrus joignent-ils la base ? L'intrus de `pirate` est dans **un autre namespace** : cela change-t-il quelque chose ? Écrivez vos deux prédictions, puis mesurez.

**Terminal `lab`**

```bash
# Crée le namespace pirate et les deux pods intrus
kubectl apply -f manifests/intrus.yaml

# Attend les deux intrus
kubectl wait --for=condition=Ready pod/intrus -n campus --timeout=60s
kubectl wait --for=condition=Ready pod/intrus -n pirate --timeout=60s

# L'intrus de campus joint-il la base ? (arguments : namespace de l'intrus, Service visé, port)
bash scripts/tester.sh campus campus-postgres 5432

# L'intrus de pirate joint-il la base ?
bash scripts/tester.sh pirate campus-postgres 5432
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`namespace/pirate created`, deux lignes `pod/intrus created`, deux lignes `condition met`, puis `OUVERT` deux fois : sans NetworkPolicy, même un pod d'un **autre** namespace joint la base. L'intrus de `campus` respecte `restricted` : il est accepté, et joue l'application piratée, déjà dans le namespace.

</div>

**b) Objectif :** tout fermer (sauf le DNS), et constater l'effet sur les intrus et sur le Campus.

**Prédire, puis vérifier :** vous allez tout fermer, sauf le DNS. **Avant** d'appliquer le socle, prédisez : le Campus répondra-t-il encore ? Pourquoi ?

Le socle `manifests/netpol-01-socle.yaml` contient deux règles : la première vise **tous** les pods de `campus` (`podSelector: {}`) et interdit tout, en entrée comme en sortie ; la seconde rouvre seulement les requêtes DNS vers CoreDNS.

**Terminal `lab`**

```bash
# Applique le socle : tout est interdit, sauf les requêtes DNS
kubectl apply -f manifests/netpol-01-socle.yaml

# Attend 5 secondes que la règle s'applique
sleep 5

# Teste l'intrus de pirate
bash scripts/tester.sh pirate campus-postgres 5432

# Le Campus répond-il par l'Ingress ? (`-m 10` : abandonne après 10 secondes)
curl -s -m 10 -i http://localhost/api/dashboard | head -1
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`fermé`, puis une ligne vide ou `HTTP/1.1 50x` : tout est coupé, Campus compris. Une ligne vide veut dire que `curl` n'a reçu **aucune** réponse dans les 10 secondes ; un code `50x` veut dire que Traefik a répondu, mais n'a pas pu joindre le Campus derrière lui.

</div>

**c) Objectif :** écrire le flux backend → base.

Le Campus a trois flux : Traefik → frontend, frontend → backend, puis backend → base. Les deux premiers vous sont donnés dans `manifests/netpol-02-web.yaml`. Le troisième demande **deux** règles, une sortie pour le backend et une entrée pour la base : vous l'écrivez dans `manifests/netpol-03-base.yaml`.

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro manifests/netpol-03-base.yaml
```

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `policyTypes:` de `backend-sortie` | le sens du trafic qui **quitte** le backend |
| `policyTypes:` de `postgres` | le sens du trafic qui **arrive** à la base |
| `app.kubernetes.io/name: ???` (sous `from`) | les seuls Pods autorisés à entrer dans la base |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 07 : le flux backend → PostgreSQL (sortie du backend ET entrée de la base)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-sortie
  namespace: campus
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: campus-backend
  policyTypes: ["Egress"]
  egress:
    - to:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: campus-postgres
      ports:
        - protocol: TCP
          port: 5432
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: postgres
  namespace: campus
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: campus-postgres
  policyTypes: ["Ingress"]
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: campus-backend
      ports:
        - protocol: TCP
          port: 5432
```

</details>

**d) Objectif :** rouvrir les trois flux, puis passer les tests d'acceptation. Votre cloisonnement est **accepté** si les trois tests passent (le backend redémarre d'abord, pour des connexions neuves) :

| N° | Exigence | Ce qui est attendu |
| :---: | :--- | :--- |
| 1 | Le Campus fonctionne | `HTTP/1.1 200` |
| 2 | L'intrus de `campus` ne joint plus la base | `fermé` |
| 3 | L'intrus de `pirate` ne joint plus la base | `fermé` |

Un test échoue ? Relisez la règle du flux concerné à l'étape c), corrigez, réappliquez, relancez.

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' manifests/netpol-03-base.yaml

# Ouvre Traefik → frontend → backend (donné), puis backend → base (le vôtre)
kubectl apply -f manifests/netpol-02-web.yaml -f manifests/netpol-03-base.yaml

# Redémarre le backend, pour qu'il ouvre des connexions neuves vers la base, puis attend la fin
kubectl rollout restart deployment/campus-backend -n campus
kubectl rollout status deployment/campus-backend -n campus --timeout=240s

# Attend 15 secondes : les règles réseau reconnaissent le nouveau pod du backend
sleep 15

# Le Campus répond-il par l'Ingress ?
curl -s -i http://localhost/api/dashboard | head -1

# Les deux intrus sont-ils bloqués ?
bash scripts/tester.sh campus campus-postgres 5432
bash scripts/tester.sh pirate campus-postgres 5432
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0`, quatre règles `created` (`frontend`, `backend-entree`, `backend-sortie`, `postgres`), `successfully rolled out`, puis `HTTP/1.1 200`, puis `fermé` deux fois. Un `502` malgré l'attente ? Les règles réseau n'ont pas encore reconnu le nouveau pod du backend : attendez 10 secondes et relancez le `curl`.

</div>

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les deux sens sont `Ingress` (entrée) et `Egress` (sortie). Le socle (`netpol-01-socle.yaml`) les cite tous les deux.
* Une NetworkPolicy désigne des Pods par leur **étiquette** : celle du backend apparaît déjà dans la première règle du fichier.

</details>


![Terminal lab : l'intrus de pirate atteint la base, puis est bloqué par les NetworkPolicies](images/atelier07-03-netpol-base-cloisonnee.png)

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

Pod Security a une limite : il ne regarde que la sécurité des pods. Il accepte une image `latest`, et ne voit pas un Service qui publie la base sur le nœud. L'Atelier 08 assemble RBAC et NetworkPolicies en un modèle d'entreprise, et ajoute ces règles avec Gatekeeper.

---

## Critères de Validation (Checklist)

- [ ] Le pod `evasion` est refusé par PSA.
- [ ] Le namespace `campus` est en `enforce=restricted` et le Campus répond.
- [ ] Les deux intrus ne joignent plus la base.
- [ ] Le Campus répond `HTTP/1.1 200` par l'Ingress.

---

## Nettoyage

**Objectif :** remettre la machine propre : Campus (labels et NetworkPolicies compris), namespace `pirate` et dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime les namespaces campus et pirate, et tout ce qu'ils contiennent
kubectl delete namespace campus pirate

# Supprime le dossier de l'atelier
rm -rf ~/atelier07
```

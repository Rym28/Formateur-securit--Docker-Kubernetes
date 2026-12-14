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
# Preuve 1 (donnée) : entre dans le processus 1 du NŒUD et affiche le nom de la machine (`nsenter -t 1 -m -u -i -n -p` : entre dans les espaces de noms du processus 1 du nœud (fichiers, nom, mémoire partagée, réseau, processus))
kubectl exec -n campus evasion -- nsenter -t 1 -m -u -i -n -p -- hostname

# À compléter : preuve 2, même chose, mais affiche l'utilisateur (`id -un` : le nom de l'utilisateur)
kubectl exec -n campus evasion -- nsenter -t 1 -m -u -i -n -p -- id -un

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
# Simulation : affiche les pods actuels que « restricted » refuserait (rien n'est modifié) (`--overwrite` : remplace la valeur si l'étiquette existe déjà)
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

| Morceau | Valeurs | Ce qu'il dit |
| :--- | :--- | :--- |
| `<mode>` | `enforce`, `warn`, `audit` | **bloquer** les pods non conformes, **avertir** celui qui les crée, ou seulement les **noter** dans le journal d'audit |
| `<profil>` | `privileged`, `baseline`, `restricted` | le niveau d'exigence : aucun, le minimum (pas de pod privilégié ni d'accès au nœud), le strict |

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
* Un Deployment non conforme est **accepté**, mais ses pods sont refusés : l'erreur est cachée.

</div>

**a) Objectif :** écrire le bloc de sécurité que le profil strict exige, puis déployer la base et le frontend durcis.

Le profil `restricted` exige quatre réglages. Dans `manifests/backend-durci.yaml`, ils sont à écrire :

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro manifests/backend-durci.yaml
```

**2. Compléter le fichier**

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

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' manifests/backend-durci.yaml

# Déploie la base et le frontend durcis
kubectl apply -f manifests/postgres-durci.yaml -f manifests/frontend-durci.yaml

# Attend que la base soit prête (le backend y recrée ses tables)
kubectl rollout status deployment/campus-postgres -n campus --timeout=120s
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0`, puis une ligne par objet (`created` pour les nouveaux comptes, `configured` pour les Deployments modifiés), puis `deployment "campus-postgres" successfully rolled out`. Aucun `Warning` : la base et le frontend respectent maintenant `restricted`.

</div>


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Trois réglages sont des interrupteurs (`true` ou `false`) : lisez bien la phrase du tableau, deux sont « oui », un est « non ».
* La slide « Isolation des Pods : fermer les brèches » montre ces réglages ; `drop` attend une liste d'un seul mot, en majuscules.
* Si le backend est refusé à l'étape suivante, le message de PSA cite le réglage manquant.

</details>

| Réglage du `securityContext` | Ce qu'il empêche |
| :--- | :--- |
| `runAsNonRoot: true`, `runAsUser: 10001` | tourner en root |
| `allowPrivilegeEscalation: false` | regagner des droits par un programme `setuid` |
| `capabilities.drop: ["ALL"]` | utiliser les pouvoirs de root |
| `readOnlyRootFilesystem: true` + `emptyDir` sur `/tmp` | modifier le code, déposer un outil |
| `seccompProfile: RuntimeDefault` | utiliser les appels système rares et dangereux |
| `automountServiceAccountToken: false` | voler un jeton d'accès à l'API |

**b) Objectif :** déployer le backend durci, et prouver qu'il ne tourne pas en root, qu'il ne peut pas écrire, et que le Campus répond.

La base et le frontend sont passés sans `Warning`. Reste le backend : on le déploie, puis on vérifie qu'il a bien perdu ses privilèges sans cesser de fonctionner.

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

# Affiche le code HTTP du Campus (`-o /dev/null` : jette la page ; `-w '%{http_code}\n'` : n'affiche que le code de la réponse, 200 = OK)
curl -s -o /dev/null -w '%{http_code}\n' localhost:30080/api/dashboard
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`10001`, puis `touch: /app/pirate: Read-only file system`, puis `200`.

</div>

**c) Objectif :** verrouiller le namespace au profil strict, puis voir ce qui arrive à un pod ordinaire.

Les trois composants du Campus respectent maintenant `restricted`. On peut donc passer d'**avertir** à **bloquer**, sans rien casser : c'était le but de l'avertissement.

**Prédire, puis vérifier :** vous allez verrouiller le namespace au profil strict. **Avant** de lancer `kubectl run test-nu …` (un pod tout simple, sans `securityContext`), prédisez : sera-t-il accepté ? Pourquoi ?

**Terminal `lab`**

```bash
# Simulation : plus aucun avertissement (relancez si un ancien pod s'arrête encore)
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted

# Passe réellement en « restricted »
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=restricted

# Essaie un pod sans securityContext : refusé (`--image` : l'image du pod)
kubectl run test-nu -n campus --image=busybox:1.37 -- sleep 60
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`namespace/campus labeled`, puis `pods "test-nu" is forbidden: violates PodSecurity "restricted:latest"…`

</div>

**d) Objectif :** comprendre un piège : un Deployment non conforme est accepté, mais aucun de ses pods ne démarre.

Le namespace refuse maintenant un pod nu. Mais en production, on crée rarement un pod : on crée un Deployment. Que se passe-t-il alors ?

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

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`test-deploy   0/1`, puis `FailedCreate … forbidden: violates PodSecurity "restricted:latest"…`

</div>

![Terminal lab : backend non root en lecture seule ; le namespace passe en restricted et refuse les pods non conformes](images/atelier07-02-namespace-restricted.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. `test-deploy` a été accepté, mais il a `0/1` pod. Où un développeur verrait-il l'erreur ? Comment la détecter dans votre pipeline ?
2. Sur votre production, `kubectl get ns -L pod-security.kubernetes.io/enforce` : combien de namespaces sans profil ?

</div>

---

## Exercice 4 : Cloisonner le réseau

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Sans NetworkPolicy, **tout pod de tout namespace** joint la base. k3s applique les NetworkPolicies sans rien installer de plus.
* La méthode : **tout fermer** (`default-deny`), rouvrir le **DNS**, puis chaque flux voulu, dans les deux sens.

</div>

**a) Objectif :** placer deux pods « intrus », un dans `campus`, un dans un autre namespace (`pirate`).

**Terminal `lab`**

```bash
# Crée le namespace pirate et les deux pods intrus
kubectl apply -f manifests/intrus.yaml

# Attend l'intrus de campus
kubectl wait --for=condition=Ready pod/intrus -n campus --timeout=60s

# Attend l'intrus de pirate
kubectl wait --for=condition=Ready pod/intrus -n pirate --timeout=60s
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`namespace/pirate created`, deux lignes `pod/intrus created`, puis deux lignes `condition met`. Le pod intrus de `campus` respecte `restricted` : il est accepté. Il joue l'application piratée, déjà dans le namespace.

</div>

**b) Objectif :** mesurer si chaque intrus joint la base.

Les deux intrus sont en place. Avant de poser la moindre règle réseau, mesurons ce qu'ils peuvent atteindre.

**Prédire, puis vérifier :** les deux intrus joignent-ils la base ? L'intrus de `pirate` est dans **un autre namespace** : cela change-t-il quelque chose ? Écrivez vos deux prédictions, puis mesurez. Le script `tester.sh` affiche `OUVERT` ou `fermé` ; vous le relancerez à chaque étape.

**Terminal `lab`**

```bash
# Affiche le script de test (il est commenté)
cat scripts/tester.sh

# L'intrus de campus joint-il la base ?
bash scripts/tester.sh campus campus-postgres 5432

# L'intrus de pirate joint-il la base ?
bash scripts/tester.sh pirate campus-postgres 5432
```

Ce que fait `tester.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| Arguments | le namespace de l'intrus, le Service visé, le port | exemple : `pirate campus-postgres 5432` |
| Test | `kubectl exec … intrus -- nc -z -w 3 <service>.campus.svc.cluster.local <port>` | `nc -z` ouvre la connexion sans rien envoyer, et abandonne après 3 secondes |
| Verdict | `OUVERT` si la connexion réussit, `fermé` sinon | le même test, avant et après chaque NetworkPolicy |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`OUVERT` deux fois.

</div>

**c) Objectif :** tout fermer (sauf le DNS), et constater l'effet sur les intrus et sur le Campus.

**Prédire, puis vérifier :** vous allez tout fermer, sauf le DNS. **Avant** d'appliquer le socle, prédisez : le Campus répondra-t-il encore ? Pourquoi ?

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

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`fermé`, puis `000` ou `50x` : tout est coupé, Campus compris. `000` veut dire que `curl` n'a reçu **aucune** réponse dans les 10 secondes (`-m 10`) ; un code `50x` veut dire que Traefik a répondu, mais n'a pas pu joindre le Campus derrière lui.

</div>

**d) Objectif :** rouvrir seulement les flux dont le Campus a besoin, un fichier à la fois.

Le flux backend → base demande **deux** règles : une sortie pour le backend, une entrée pour la base.

**Terminal `lab`**

```bash
# Ouvre Traefik → frontend → backend
kubectl apply -f manifests/netpol-02-web.yaml
```

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro manifests/netpol-03-base.yaml
```

**2. Compléter le fichier**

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
  policyTypes: ["Ingress"]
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

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' manifests/netpol-03-base.yaml

# Ouvre backend → base
kubectl apply -f manifests/netpol-03-base.yaml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

pour le premier fichier, deux règles `created` : `frontend` et `backend-entree` ; puis `0`, et deux autres règles : `backend-sortie` et `postgres`. Chaque ligne `networkpolicy.networking.k8s.io/… created` ouvre un flux.

</div>


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les deux sens sont `Ingress` (entrée) et `Egress` (sortie). Le socle (`netpol-01-socle.yaml`) les cite tous les deux.
* Une NetworkPolicy désigne des Pods par leur **étiquette** : celle du backend apparaît déjà dans la première règle du fichier.

</details>

**e) Objectif :** passer les tests d'acceptation. Votre cloisonnement est **accepté** si les trois tests passent (le backend redémarre d'abord, pour des connexions neuves) :

Les trois flux du Campus sont rouverts. Reste à prouver que le Campus fonctionne, et que les intrus, eux, restent dehors.

| N° | Exigence | Ce qui est attendu |
| :---: | :--- | :--- |
| 1 | Le Campus fonctionne | `200` |
| 2 | L'intrus de `campus` ne joint plus la base | `fermé` |
| 3 | L'intrus de `pirate` ne joint plus la base | `fermé` |

Un test échoue ? Relisez la règle du flux concerné à l'étape d), corrigez, réappliquez, relancez.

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

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`200`, puis `fermé` deux fois. Un `502` juste après le redémarrage ? Les règles réseau mettent quelques secondes à reconnaître le nouveau Pod du backend : attendez 20 secondes et relancez le `curl`.

</div>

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

L'Atelier 08 assemble RBAC et NetworkPolicies en un modèle d'entreprise, et ajoute vos propres règles d'admission avec Gatekeeper.

---

## Critères de Validation (Checklist)

- [ ] Le pod `evasion` est refusé par PSA.
- [ ] Le namespace `campus` est en `enforce=restricted` et le Campus répond.
- [ ] Les deux intrus ne joignent plus la base.
- [ ] Le Campus répond `200` par l'Ingress.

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

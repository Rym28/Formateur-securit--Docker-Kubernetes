# Énoncé corrigé — Atelier 03 : Analyser une architecture conteneurisée et lister ses risques

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Observer** le Campus comme un attaquant : depuis l'extérieur, puis depuis un pod compromis.
* **Prouver** chaque risque par une commande et son résultat.
* **Classer** les risques (probabilité × impact) et **choisir** les trois à traiter en premier.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Les commandes sont données, **sauf quelques trous `___`** à compléter. Le commentaire `#` au-dessus de la commande dit ce qu'elle doit faire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* **C'est vous qui écrivez** le livrable `~/livrables/RISQUES.md` : au moins **8 risques**, chacun avec sa preuve. Il resservira à l'Atelier 14.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/03-Analyser-Risques-Architecture/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Votre machine de lab, et rien d'autre</strong></p>

Sonder des ports, lire des secrets ou abuser de Docker sur un système sans autorisation écrite est un délit (articles 323-1 et suivants du Code pénal). Ici, vous auditez **votre** machine.

</div>

---

## Contexte Métier

Un établissement voisin a été piraté cette semaine : une base de données ouverte sur Internet et un mot de passe faible, trouvés par un robot en pleine nuit. La direction de l'Université Horizon demande : « **Et nous ?** » Vous êtes l'auditeur. Votre règle : **un risque sans preuve n'est qu'une opinion**.

```text
        Robot d'attaque (Internet)              Pod compromis (déjà dedans)
                 │ que voit-il ?                        │ que peut-il atteindre ?
                 ▼                                      ▼
 ┌────────────────────────── machine lab ─────────────────────────────────┐
 │  hôte : SSH, Docker, k3s (API server, kubelet)                         │
 │  namespace campus :  frontend ──► backend ──► postgres                 │
 └────────────────────────────────────────────────────────────────────────┘
```

---

## Étape 0 : Préparer l'audit

**a) Objectif :** remettre le Campus dans son état de départ et préparer votre livrable `RISQUES.md`.

**Terminal `lab`**

```bash
# Déploie le Campus dans son état de départ (non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de l'atelier dans ~/atelier03
cp -r ~/formation/ateliers/03-Analyser-Risques-Architecture/starter ~/atelier03

# Se place dans ce dossier
cd ~/atelier03

# Crée le dossier des livrables
mkdir -p ~/livrables

# Copie le modèle du livrable (--update=none : n'écrase pas une version déjà commencée)
cp --update=none RISQUES.md ~/livrables/
```

**b) Objectif :** lancer dès maintenant le scan de l'image du backend (quelques minutes ; vous lirez son résultat à l'exercice 3), puis attendre que le Campus soit prêt.

**Terminal `lab`**

```bash
# Affiche le petit script qui lance le scan
cat scan-backend.sh

# Lance le scan en arrière-plan
bash scan-backend.sh

# Attend que les 3 Deployments du Campus soient prêts (jusqu'à 3 minutes)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`Scan lancé en arrière-plan…`, puis trois lignes `deployment.apps/… condition met`.

</div>

Ouvrez le livrable dans un **second** terminal (`ssh lab`, puis `micro ~/livrables/RISQUES.md`) et lisez la ligne d'exemple n° 0. Remplissez le registre **au fil des exercices**.

---

## Exercice 1 : Ce que voit un robot depuis l'extérieur

**Objectif :** voir la machine comme un robot qui balaie Internet : quels ports sont ouverts, quels Services sont publiés, et que répond l'API Kubernetes ?

**Terminal `lab`**

```bash
# Liste les ports en écoute ; colonne « Local Address » : 0.0.0.0 ou * = toutes les adresses
ss -tln

# À compléter : liste les Services de tous les namespaces ; colonne TYPE : NodePort et LoadBalancer sont publiés sur la machine
kubectl get svc -A

# À compléter : demande sa version à l'API Kubernetes, sans aucun identifiant (sur le port de l'API server)
curl -sk https://localhost:6443/version
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les Services : `kubectl get services`, ou en abrégé `kubectl get svc` (Atelier 02, exercice 3).
* Le port de l'API Kubernetes est `6443` (cours, « Linux et réseau : l’essentiel »).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`ss -tln` : l'API (`6443`) et le kubelet (`10250`) écoutent sur toutes les adresses (`*` ou `0.0.0.0`).

`kubectl get svc -A` (mesuré sur une machine de lab ; les adresses `10.43.x.x` changent) :

```text
NAMESPACE     NAME              TYPE           CLUSTER-IP      EXTERNAL-IP     PORT(S)                      AGE
campus        campus-backend    ClusterIP      10.43.77.244    <none>          8080/TCP                     8m10s
campus        campus-frontend   NodePort       10.43.5.233     <none>          8080:30080/TCP               8m10s
campus        campus-postgres   NodePort       10.43.214.143   <none>          5432:30432/TCP               8m10s
default       kubernetes        ClusterIP      10.43.0.1       <none>          443/TCP                      3h21m
kube-system   kube-dns          ClusterIP      10.43.0.10      <none>          53/UDP,53/TCP,9153/TCP       3h21m
kube-system   metrics-server    ClusterIP      10.43.177.119   <none>          443/TCP                      3h21m
kube-system   traefik           LoadBalancer   10.43.164.240   172.31.33.123   80:31556/TCP,443:32678/TCP   3h21m
```

| Service | Type | Publié sur la machine ? |
| :--- | :--- | :--- |
| `campus-backend`, `kubernetes`, `kube-dns`, `metrics-server` | `ClusterIP` | **non** : joignables seulement dans le cluster |
| `campus-frontend` | `NodePort` | **oui**, port `30080` |
| `campus-postgres` | `NodePort` | **oui**, port `30432` : la **base de données** est publiée |
| `traefik` | `LoadBalancer` | **oui**, ports `80` et `443`, sur l'adresse de la machine (`EXTERNAL-IP`) |

`curl …/version` : `"message": "Unauthorized"`, `"code": 401`. L'API refuse sans identifiant, mais elle **répond** : un robot sait qu'elle est là.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À noter dans le registre</strong></p>

**À faire, en expert sécurité :** pour chaque commande, demandez-vous « qu'est-ce qu'un attaquant ferait de ça ? ». Notez chaque danger trouvé sur une ligne de `~/livrables/RISQUES.md` : **ce qui est mal réglé, et ce qu'un attaquant en fait**, puis la **commande de preuve** et l'extrait qui le montre (comme la ligne d'exemple n° 0). Les colonnes P, I et priorité se remplissent à l'exercice 4.

| Commande | Ce que vous voyez | La question de l'expert |
| :--- | :--- | :--- |
| `ss -tln` | `6443` (API) et `10250` (kubelet) écoutent sur **toutes** les adresses | Si le pare-feu AWS s'ouvre par erreur, qui peut frapper à ces portes ? |
| `kubectl get svc -A` | `campus-postgres` en `NodePort` `30432`, `campus-frontend` en `30080`, `traefik` sur `80`/`443` | Lequel de ces Services ne devrait **jamais** sortir du cluster ? Que tente un robot qui le trouve ? |
| `curl …/version` | `401 Unauthorized`, mais l'API **répond** | Que gagne un robot à savoir que l'API Kubernetes est là ? Que tentera-t-il ensuite ? |

</div>

---

## Exercice 2 : Ce que peut faire un pod compromis

Une faille de l'application donne un shell à l'attaquant dans le backend.

**a) Objectif :** mesurer ce qu'obtient un attaquant entré dans le pod backend : quel utilisateur, quel jeton, le droit d'écrire, quelles limites.

**Terminal `lab`**

```bash
# À compléter : affiche l'utilisateur (UID) du processus dans le pod backend
kubectl exec -n campus deploy/campus-backend -- id

# Liste le jeton d'accès à l'API Kubernetes monté dans le pod
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount/

# Essaie de créer un fichier à la racine du pod (aucune erreur = écriture possible)
kubectl exec -n campus deploy/campus-backend -- touch /app-modifiee

# Affiche les limites de ressources du backend
kubectl get deploy campus-backend -n campus -o yaml | grep resources
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Une commande Linux de deux lettres affiche l'identité du processus : `uid`, `gid` et groupes. `uid=0` veut dire root.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`uid=0(root)`, puis `ca.crt  namespace  token`, aucune erreur pour `touch`, et `resources: {}` (aucune limite).

</div>

**b) Objectif :** savoir si, depuis le frontend, un attaquant peut joindre directement la base de données.

**Terminal `lab`**

```bash
# Depuis le frontend, teste le port 5432 de la base (« open » = joignable)
kubectl exec -n campus deploy/campus-frontend -- nc -zv -w 3 campus-postgres 5432

# À compléter : liste les règles de pare-feu entre pods, dans tous les namespaces
kubectl get networkpolicy -A
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* L'objet qui filtre le trafic entre pods est la NetworkPolicy : dans `kubectl get`, on écrit `networkpolicy`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`campus-postgres … open`, puis `No resources found`.

</div>

**c) Objectif :** vérifier que **n'importe quel** Pod du namespace, pas seulement le frontend, joint la base. Vous jouez l'attaquant qui a pu lancer son propre Pod.

**À faire :** ouvrez `pod-espion.yaml` dans `micro`. Le fichier ressemble à ce squelette : remplacez chaque `???`.

```yaml
apiVersion: v1
kind: Pod                      # le type d'objet : la plus petite unité que Kubernetes lance
metadata:
  name: espion
  namespace: campus               # le namespace où tourne le Campus
spec:
  containers:
  - name: outil
    image: busybox:1.37        # une petite image qui contient nc (test de port)
    command: ["sleep", "3600"] # attend une heure, sans rien faire
```

| Ligne avec `???` | Ce qu'il faut écrire |
| :--- | :--- |
| `kind:` | le type d'objet le plus simple : un ou plusieurs conteneurs lancés ensemble |
| `namespace:` | le namespace du Campus, celui de toutes les commandes de cet exercice |

**Terminal `lab`**

```bash
# Ouvre le fichier : remplacez les deux ???, puis Ctrl+S et Ctrl+Q
micro pod-espion.yaml

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' pod-espion.yaml

# Crée le Pod espion, puis attend qu'il soit prêt
kubectl apply -f pod-espion.yaml
kubectl wait --for=condition=Ready pod/espion -n campus --timeout=60s

# Depuis le Pod espion, teste le port 5432 de la base
kubectl exec -n campus espion -- nc -zv -w 3 campus-postgres 5432
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le premier mot de `kind` commence toujours par une majuscule (`Deployment`, `Service`…). C'est l'enveloppe des conteneurs, vue dans les rappels Kubernetes.
* Si `kubectl apply` répond `namespaces "…" not found`, relisez les commandes précédentes : elles portent toutes `-n` suivi du bon namespace.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`pod/espion created`, `condition met`, puis `campus-postgres (10.43.x.x:5432) open` : un Pod qui n'a rien à voir avec l'application joint la base.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À noter dans le registre</strong></p>

**À faire, en expert sécurité :** pour chaque commande, demandez-vous « qu'est-ce qu'un attaquant ferait de ça ? ». Notez chaque danger trouvé sur une ligne de `~/livrables/RISQUES.md` : **ce qui est mal réglé, et ce qu'un attaquant en fait**, puis la **commande de preuve** et l'extrait qui le montre (comme la ligne d'exemple n° 0). Les colonnes P, I et priorité se remplissent à l'exercice 4.

| Commande | Ce que vous voyez | La question de l'expert |
| :--- | :--- | :--- |
| `kubectl exec … id` | `uid=0(root)` | Que peut faire root dans le conteneur ? Et si une faille du noyau le laisse sortir ? |
| `ls …/serviceaccount/` | `ca.crt  namespace  token` : le jeton est monté | Avec ce jeton, que peut demander l'attaquant à l'API Kubernetes ? |
| `touch /app-modifiee` | aucune erreur : la racine du conteneur est modifiable | Que peut-il déposer ou modifier : un outil, un script, le code de l'application ? |
| `grep resources` | `resources: {}` : aucune limite | S'il lance un mineur de cryptomonnaie, qui en souffre ? |
| `nc … campus-postgres 5432` (frontend, puis espion) | `open` depuis **n'importe quel** Pod | Une fois dans un Pod, que tente-t-il sur la base ? |
| `kubectl get networkpolicy -A` | `No resources found` | Quelle barrière manque pour l'arrêter ? |

</div>

---

## Exercice 3 : Secrets, images et hôte Docker

**a) Objectif :** suivre le mot de passe de la base partout où il se trouve : dans le Secret, dans le pod, puis dans le dépôt Git.

**Terminal `lab`**

```bash
# Affiche le mot de passe tel que le Secret le stocke
kubectl get secret campus-postgres-secret -n campus -o yaml | grep PASSWORD

# À compléter : décode la valeur (base64 est un encodage, pas un chiffrement)
echo Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA== | base64 -d

# Cherche le mot de passe dans les variables d'environnement du backend
kubectl exec -n campus deploy/campus-backend -- env | grep -i password

# Cherche le mot de passe dans les valeurs du chart Helm (donc dans Git)
grep -n "password" ~/formation/campus-app/campus-chart/values.yaml
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `base64` encode par défaut. L'option d'une lettre qui fait l'inverse est l'initiale de *decode* ; la slide ConfigMaps et Secrets la montre.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`POSTGRES_PASSWORD: Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA==`, puis `campus_secure_password` trois fois : décodé, dans `env`, dans `values.yaml`.

</div>

**b) Objectif :** évaluer la chaîne d'approvisionnement et l'hôte : comment les images sont désignées, combien de failles elles portent, qui peut piloter Docker.

**Terminal `lab`**

```bash
# Liste les images des Deployments (colonne IMAGES) : tag ou digest ?
kubectl get deploy -n campus -o wide

# Affiche le bilan du scan (vide ? relancez dans une minute)
grep "^Total" ~/atelier03/scan-backend.txt

# À compléter : liste les membres du groupe qui peut piloter Docker : ils sont root sur la machine
getent group docker
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le socket `/var/run/docker.sock` appartient au groupe Linux `docker` : tout membre peut lancer `docker run -v /:/hote`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des images par **tag** (`regaieg/campus:backend-1.0.0`…), une ligne `Total: … (HIGH: …, CRITICAL: …)`, puis la ligne `docker:x:…` suivie des comptes membres du groupe.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À noter dans le registre</strong></p>

**À faire, en expert sécurité :** pour chaque commande, demandez-vous « qu'est-ce qu'un attaquant ferait de ça ? ». Notez chaque danger trouvé sur une ligne de `~/livrables/RISQUES.md` : **ce qui est mal réglé, et ce qu'un attaquant en fait**, puis la **commande de preuve** et l'extrait qui le montre (comme la ligne d'exemple n° 0). Les colonnes P, I et priorité se remplissent à l'exercice 4.

| Commande | Ce que vous voyez | La question de l'expert |
| :--- | :--- | :--- |
| `kubectl get secret …`, puis le décodage `base64 -d` | le mot de passe en base64, lisible en une commande | Qui peut lire ce Secret ? Que fait-il de ce mot de passe ? |
| `kubectl exec … env` (filtré sur `password`) | le mot de passe en clair dans les variables du backend | Un attaquant dans le Pod le voit-il ? Et `kubectl describe`, les journaux ? |
| `grep -n "password" …/values.yaml` | le mot de passe écrit dans Git | Qui a accès au dépôt, et à tout son historique ? |
| images des Deployments | des **tags** (`backend-1.0.0`), pas de digest | Si quelqu'un remplace l'image dans le registre sous le même tag, qui s'en aperçoit ? |
| bilan du scan Trivy | des failles `HIGH` et `CRITICAL` | Lesquelles sont exploitables depuis Internet ? |
| `getent group docker` | les comptes membres du groupe `docker` | Ces comptes sont-ils root sur la machine ? Pourquoi ? |

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Les référentiels</strong></p>

Ces constats correspondent aux **CIS Benchmarks** : CIS Docker (§4 images, §5 exécution) et CIS Kubernetes (§5.1 RBAC, §5.2 sécurité des pods, §5.3 NetworkPolicies, §5.4 Secrets). Pour k3s, voir le *CIS Hardening Guide* : <https://docs.k3s.io/security>. Vous mesurerez votre écart à l'Atelier 14.

</div>

---

## Exercice 4 : Prioriser face à un attaquant automatisé

```text
 Balayer ───► Reconnaître ───► Choisir l'attaque ───► Exploiter ───► Rebondir
 tout Internet  logiciel,       CVE connue, mot de     essais en        jeton, secrets,
 en continu     version         passe par défaut       parallèle        réseau interne
               ◄─────────── ce que l'IA accélère : des heures, plus des semaines ──────────►
```

### Comment noter P et I

**P, la probabilité** : demandez-vous « depuis où, et avec quelle facilité ? »

| P | L'attaquant… | Exemple |
| :---: | :--- | :--- |
| 1 | a besoin d'un accès interne **et** d'une compétence rare | exploiter une faille de runc pour s'échapper |
| 2 | a besoin d'un **premier accès** (un Pod, un compte) | un shell dans le backend par une faille applicative |
| 3 | réussit **depuis Internet ou depuis n'importe quel Pod**, avec un script | une base joignable par le réseau, mot de passe faible |

**I, l'impact** : demandez-vous « si ça marche, qu'est-ce qu'on perd ? »

| I | On perd… |
| :---: | :--- |
| 1 | une gêne, aucune donnée |
| 2 | un composant en panne, ou une fuite limitée |
| 3 | **les données**, ou le **contrôle** du cluster |

**Criticité = P × I** : **P1** (6 à 9) cette semaine · **P2** (3 ou 4) ce trimestre · **P3** (1 ou 2) à surveiller.

<div class="admonition example" markdown>
<p class="admonition-title"><strong>Exemple raisonné : « le backend tourne en root »</strong></p>

1. **P ?** Pour s'en servir, l'attaquant doit d'abord entrer dans le Pod (une faille de l'application) : c'est un premier accès, **P = 2**.
2. **I ?** Root dans le conteneur : il lit et modifie tout, installe ses outils, et une faille du noyau le fait sortir sur la machine : **I = 3**.
3. **P × I = 6** : **P1**, à traiter cette semaine.

Même raisonnement pour « aucune limite de ressources » : premier accès nécessaire (P = 2), mais il « ne fait que » ralentir la machine (I = 2) : 4, **P2**.

</div>

**Conseil :** notez la situation **telle qu'elle est aujourd'hui**, pas le pire cas. Si vous n'êtes pas d'accord à deux, écrivez pourquoi : c'est une réponse à part entière.

**À faire :** dans `RISQUES.md` :

1. Notez P (probabilité) et I (impact) pour chaque risque, avec la méthode ci-dessus, calculez P×I et la priorité.
2. Choisissez les **trois** risques à traiter en premier, avec une première mesure en une phrase.
3. Répondez à la partie 4 : qu'est-ce qu'un robot trouverait d'abord ?
4. Pour chacune des trois priorités, notez le **référentiel** qui demande la mesure (colonne « Référentiel » de la partie 3), à l'aide du tableau ci-dessous.

| Référentiel | Ce qu'il couvre | Exemple de règle |
| :--- | :--- | :--- |
| **CIS Docker Benchmark** | l'hôte Docker, les images, l'exécution | 4.1 « créer un utilisateur pour le conteneur » (pas de root) |
| **CIS Kubernetes / k3s Benchmark** | l'API server, le kubelet, les politiques | 5.2 « limiter les conteneurs privilégiés » ; 5.3 NetworkPolicies |
| **NSA/CISA Kubernetes Hardening Guide** | durcissement des pods, réseau, journaux | pods non root, système de fichiers en lecture seule |
| **Fournisseurs cloud** (EKS Best Practices, AKS baseline, GKE hardening) | les mêmes règles, appliquées à leur service | « ne jamais exposer l'API server sur Internet » |

Présentez ensuite vos trois priorités à votre voisin en deux minutes.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Parmi vos trois priorités, lesquelles existent aussi dans **votre** cluster de production ?
2. Une CVE critique est publiée sur l'image du backend. Combien de temps vous faudrait-il aujourd'hui pour livrer une image corrigée ?

</div>

---

## À retenir

* Un audit regarde **de l'extérieur** (ce qui est exposé) et **de l'intérieur** (ce que permet un pod compromis).
* Un risque se **prouve** par une commande ; il se **classe** par probabilité × impact.
* Les robots d'attaque exploitent une faille publiée en quelques heures : exposer le moins possible et corriger vite deviennent prioritaires.

Les ateliers suivants traitent ces risques un par un : images et Docker (module 2), cluster (module 3), pipeline et détection (module 4).

---

## Critères de Validation (Checklist)

- [ ] `~/livrables/RISQUES.md` contient au moins **8 risques**, chacun avec sa commande de preuve.
- [ ] Chaque risque a un vecteur, une probabilité, un impact et une priorité.
- [ ] Les trois priorités sont choisies et justifiées.

---

## Nettoyage

**Objectif :** remettre la machine propre. **Gardez** `~/livrables/RISQUES.md`.

**Terminal `lab`**

```bash
# Revient au dossier personnel
cd ~

# Supprime le dossier de travail de l'atelier
rm -rf ~/atelier03

# Supprime le Campus (namespace campus)
kubectl delete namespace campus
```

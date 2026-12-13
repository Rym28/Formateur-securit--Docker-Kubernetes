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
* **C'est vous qui écrivez** le livrable, le registre des risques `RISQUES.xlsx`, **sur votre PC** : au moins **8 risques**, chacun avec sa preuve. Gardez-le : il resservira à l'Atelier 14.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/03-Analyser-Risques-Architecture/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Votre registre, sur votre PC, n'est pas touché.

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

**a) Objectif :** remettre le Campus dans son état de départ et copier les fichiers de l'atelier.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas ; `--wait=true` : attend la fin de la suppression)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus dans son état de départ (non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de l'atelier dans ~/atelier03
cp -r ~/formation/ateliers/03-Analyser-Risques-Architecture/starter ~/atelier03

# Se place dans ce dossier
cd ~/atelier03
```

**b) Objectif :** lancer dès maintenant le scan de l'image du backend (quelques minutes ; vous lirez son résultat à l'exercice 3), puis attendre que le Campus soit prêt.

**Terminal `lab`**

```bash
# Affiche le petit script qui lance le scan
cat scan-backend.sh

# Lance le scan en arrière-plan
bash scan-backend.sh

# Attend que les 3 Deployments du Campus soient prêts (jusqu'à 3 minutes) (`--for=condition=Available` : attend que la condition soit vraie ; `--all` : tous les objets de ce type ; `--timeout` : abandonne après ce délai)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s
```

Ce que fait `scan-backend.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| Scan | `trivy image -q --scanners vuln --severity HIGH,CRITICAL` sur l'image du backend | ne garder que les failles graves |
| Arrière-plan | `nohup … &` : le scan continue sans vous, même si le terminal se ferme | il dure plusieurs minutes : vous travaillez pendant ce temps |
| Résultat | écrit dans `~/atelier03/scan-backend.txt` | vous le lirez à l'exercice 3 |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`Scan lancé en arrière-plan…`, puis trois lignes `deployment.apps/… condition met`.

</div>

**c) Objectif :** préparer votre livrable **sur votre PC**, où il est plus simple à remplir.

**PC**

1. Téléchargez le modèle Excel : [RISQUES.xlsx](starter/RISQUES.xlsx). Enregistrez-le dans un dossier de travail, par exemple `Documents\formation-securite\`.
2. Ouvrez-le dans **Excel** (ou LibreOffice Calc). Il a trois onglets : **Registre** (vos risques), **Priorités** (l'exercice 4) et **Aide** (les échelles P et I, les vecteurs V1 à V7).
3. Lisez la ligne d'exemple n° 0, puis remplissez les **cellules jaunes** **au fil des exercices**. Les colonnes **P×I** et **Priorité** se calculent seules. Pour une preuve, copiez l'extrait depuis le terminal (sélection, puis clic droit) et collez-le dans la colonne « Preuve ».
4. Enregistrez souvent (`Ctrl+S`).

Vous préférez un fichier texte ? Le même registre existe en Markdown : [RISQUES.md](starter/RISQUES.md), à ouvrir dans VS Code.

<details class="tip" markdown>
<summary><strong>Les colonnes du registre</strong></summary>

| Colonne | Ce que vous écrivez | Quand |
| :--- | :--- | :--- |
| **Risque** | ce qui est mal réglé, et ce qu'un attaquant en fait | exercices 1 à 3 |
| **Preuve** | la commande, et l'extrait qui le montre | exercices 1 à 3 |
| **Vecteur** | la « porte d'entrée » du risque, parmi les 7 du cours (tableau ci-dessous) | exercices 1 à 3 |
| **P, I, P×I, Priorité** | les notes et la priorité | exercice 4 |

| Code | Vecteur (porte d'entrée) | Exemple sur le Campus |
| :---: | :--- | :--- |
| **V1** | Images | image par tag, failles HIGH/CRITICAL |
| **V2** | Permissions excessives | backend en root, groupe `docker` |
| **V3** | Isolation et réseau | PostgreSQL en NodePort, aucune NetworkPolicy, aucune limite |
| **V4** | RBAC (droits dans le cluster) | jeton monté, liaison trop large |
| **V5** | Registres | registre sans mot de passe |
| **V6** | Chaîne d'approvisionnement | pipeline ou dépendance piégés |
| **V7** | Secrets | mot de passe en clair (Secret, `env`, `values.yaml`) |

La ligne d'exemple n° 0 (PostgreSQL publié sur un NodePort) parle du **réseau** : vecteur **V3**. Un risque peut toucher deux vecteurs : écrivez les deux (`V3, V7`).

</details>

---

## Exercice 1 : Ce que voit un robot depuis l'extérieur

**Objectif :** voir la machine comme un robot qui balaie Internet : quels ports sont ouverts, quels Services sont publiés, et que répond l'API Kubernetes ?

**Terminal `lab`**

```bash
# Liste les ports en écoute ; colonne « Local Address » : 0.0.0.0 ou * = toutes les adresses
ss -tln

# À compléter : liste les Services de tous les namespaces ; colonne TYPE : NodePort et LoadBalancer sont publiés sur la machine
kubectl get svc -A

# À compléter : demande sa version à l'API Kubernetes, sans aucun identifiant (sur le port de l'API server) (`-s` : silencieux, `-k` : accepte le certificat du lab)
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

![Terminal lab : services du cluster (base en NodePort 30432) et API server qui répond 401](images/atelier03-01-services-exposes.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À noter dans le registre</strong></p>

**À faire, en expert sécurité :** pour chaque commande, demandez-vous « qu'est-ce qu'un attaquant ferait de ça ? ». Notez chaque danger trouvé sur une ligne de votre registre (sur votre PC) : **ce qui est mal réglé, et ce qu'un attaquant en fait**, puis la **commande de preuve** et l'extrait qui le montre (comme la ligne d'exemple n° 0). Les colonnes P, I et priorité se remplissent à l'exercice 4.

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

# Affiche les limites de ressources du backend (`-o yaml` : l'objet complet, en YAML)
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

![Terminal lab : l'API tourne en root, a un jeton de compte de service, un disque modifiable et aucune limite de ressources](images/atelier03-02-conteneur-api-root.png)

**b) Objectif :** savoir si, depuis le frontend, un attaquant peut joindre directement la base de données.

**Terminal `lab`**

```bash
# Depuis le frontend, teste le port 5432 de la base (« open » = joignable) (`nc -zv -w N` : teste l'ouverture du port sans rien envoyer, en affichant le résultat, abandon après N secondes)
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

**À faire, en expert sécurité :** pour chaque commande, demandez-vous « qu'est-ce qu'un attaquant ferait de ça ? ». Notez chaque danger trouvé sur une ligne de votre registre (sur votre PC) : **ce qui est mal réglé, et ce qu'un attaquant en fait**, puis la **commande de preuve** et l'extrait qui le montre (comme la ligne d'exemple n° 0). Les colonnes P, I et priorité se remplissent à l'exercice 4.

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

![Terminal lab : le pod espion ouvre le port de la base, aucune NetworkPolicy, le mot de passe se décode en base64](images/atelier03-03-espion-base-secret.png)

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

**À faire, en expert sécurité :** pour chaque commande, demandez-vous « qu'est-ce qu'un attaquant ferait de ça ? ». Notez chaque danger trouvé sur une ligne de votre registre (sur votre PC) : **ce qui est mal réglé, et ce qu'un attaquant en fait**, puis la **commande de preuve** et l'extrait qui le montre (comme la ligne d'exemple n° 0). Les colonnes P, I et priorité se remplissent à l'exercice 4.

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

## Exercice 4 : Par quoi commencer ?

Vous avez une liste de dangers. On ne peut pas tout corriger le même jour : il faut décider **par quoi commencer**. Pour cela, on donne deux notes à chaque risque.

### Étape 1 : Noter chaque risque

Pour chaque ligne de votre registre, posez-vous **deux questions**.

**P : l'attaque est-elle facile ?**

| P | L'attaquant… |
| :---: | :--- |
| 1 | a besoin d'un accès interne **et** d'une compétence rare |
| 2 | doit d'abord **entrer** quelque part (un Pod, un compte) |
| 3 | réussit **depuis le réseau ou depuis n'importe quel Pod**, avec un simple script |

**I : si elle réussit, qu'est-ce qu'on perd ?**

| I | On perd… |
| :---: | :--- |
| 1 | presque rien : une gêne |
| 2 | un composant en panne, ou quelques données |
| 3 | **toutes les données**, ou le **contrôle** du cluster |

Multipliez : **P × I**. Plus le nombre est grand, plus c'est urgent : **6 à 9 = P1** (cette semaine), **3 ou 4 = P2** (ce trimestre), **1 ou 2 = P3** (à surveiller).

<div class="admonition example" markdown>
<p class="admonition-title"><strong>Exemple : « le backend tourne en root »</strong></p>

* **P = 2** : pour s'en servir, l'attaquant doit d'abord entrer dans le Pod.
* **I = 3** : root, il fait ce qu'il veut dans le conteneur, et peut parfois sortir sur la machine.
* **P × I = 6** : **P1**, à traiter cette semaine.

</div>

Pas d'accord à deux sur une note ? Ce n'est pas grave : choisissez, et écrivez pourquoi en une phrase.

### Étape 2 : Choisir vos trois priorités

Dans l'onglet **Priorités** de votre registre, saisissez le N° des **trois** risques qui ont le plus grand P × I : leur texte et leur P × I s'affichent seuls. Pour chacun, écrivez **une** mesure, en une phrase simple. Par exemple : « Passer `campus-postgres` en `ClusterIP` ».

Présentez ensuite vos trois priorités à votre voisin, en deux minutes.

<details class="tip" markdown>
<summary><strong>Pour aller plus loin (facultatif) : quel référentiel demande votre mesure ?</strong></summary>

Un référentiel est une liste de règles reconnues (le CIS publie celles de Docker et de Kubernetes). Citer la règle montre que votre mesure n'est pas un avis personnel. Pour la trouver : **regardez de quoi parle votre risque**, puis prenez la ligne correspondante.

| Votre risque parle de… | Référentiel à citer |
| :--- | :--- |
| une **image** (root dans le Dockerfile, tag, failles) | CIS Docker § 4 |
| un **conteneur** lancé avec trop de droits (`--privileged`, root) | CIS Docker § 5 |
| les **droits** dans le cluster (RBAC, jeton monté) | CIS Kubernetes § 5.1 |
| la **sécurité d'un pod** (root, privilégié, `hostPath`) | CIS Kubernetes § 5.2 |
| le **réseau** entre pods (aucune NetworkPolicy, base exposée) | CIS Kubernetes § 5.3 |
| les **secrets** (mot de passe en clair, base64) | CIS Kubernetes § 5.4 |

**Exemple.** Votre priorité 1 : « PostgreSQL est publié sur un NodePort ». Mesure : « Passer `campus-postgres` en `ClusterIP` ». Le risque parle du **réseau** : vous écrivez **CIS Kubernetes § 5.3** dans la dernière colonne de la partie 3.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Parmi vos trois priorités, lesquelles existent aussi dans **votre** cluster de production ?

</div>

---

## À retenir

* Un audit regarde **de l'extérieur** (ce qui est exposé) et **de l'intérieur** (ce que permet un pod compromis).
* Un risque se **prouve** par une commande ; il se **classe** par probabilité × impact.
* Les robots d'attaque exploitent une faille publiée en quelques heures : exposer le moins possible et corriger vite deviennent prioritaires.

Les ateliers suivants traitent ces risques un par un : images et Docker (module 2), cluster (module 3), pipeline et détection (module 4).

---

## Critères de Validation (Checklist)

- [ ] Votre registre (sur votre PC) contient au moins **8 risques**, chacun avec sa commande de preuve.
- [ ] Chaque risque a un vecteur, une probabilité, un impact et une priorité.
- [ ] Les trois priorités sont choisies, chacune avec une mesure en une phrase.

---

## Nettoyage

**Objectif :** remettre la machine propre. Votre registre est sur votre PC : **gardez-le** pour l'Atelier 14.

**Terminal `lab`**

```bash
# Revient au dossier personnel
cd ~

# Supprime le dossier de travail de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
rm -rf ~/atelier03

# Supprime le Campus (namespace campus)
kubectl delete namespace campus
```

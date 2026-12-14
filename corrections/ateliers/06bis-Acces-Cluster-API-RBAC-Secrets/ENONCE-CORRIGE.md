# Énoncé corrigé — Atelier 06bis : Protéger l'accès au cluster : API server, RBAC, comptes de service et Secrets (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Rappeler** RBAC : lire un rôle et une liaison, tester un droit avec `kubectl auth can-i`.
* **Vérifier** comment l'API server de k3s accueille un inconnu, et ce que vaut le kubeconfig d'administration.
* **Exploiter**, puis **corriger**, le jeton d'un pod combiné à un binding `cluster-admin` oublié.
* **Donner** un accès en lecture seule à un développeur, et le **prouver** avec `kubectl auth can-i`.
* **Chiffrer** les Secrets dans la base de k3s, et le **prouver** en lisant la base.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 06</strong></p>

Mêmes objectifs que l'Atelier 06, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier.
* Dans les fichiers YAML, remplacez chaque **`???`** : le tableau sous la consigne dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Le **Résultat attendu** vous dit si votre commande est juste. Bloqué ? Ouvrez l'indice, relisez le cours, puis demandez au formateur.
* Répondez enfin aux questions.
* L'exercice 5 **redémarre k3s** : les pods continuent de tourner, `kubectl` est indisponible une trentaine de secondes.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/06bis-Acces-Cluster-API-RBAC-Secrets/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Lundi matin, l'hébergeur de l'Université Horizon signale 4 000 tentatives de connexion sur le port 6443 du cluster. Personne ne sait dire qui a accès à l'API, ni avec quels droits. En cherchant, l'équipe tombe sur un binding `debug-campus`, créé « pour dépanner » il y a six mois.

```text
       qui ?                         l'API server vérifie…                    et stocke dans
  kubectl (certificat)  ──┐      1. qui êtes-vous ?   (authentification)
  pod (jeton de compte  ──┼──►   2. avez-vous le droit ? (RBAC)       ──►   la base de k3s
   de service)            │      3. la demande est-elle admise ?            (Secrets compris)
  robot (rien)          ──┘         (admission, Atelier 08)
```

---

## Étape 0 : Préparer le Campus

**Objectif :** remettre le Campus dans son état de départ et préparer le dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas ; `--wait=true` : attend la fin de la suppression)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus de départ (`-f` : le fichier à appliquer)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Attend que toutes ses applications soient prêtes (`--for=condition=Available` : attend que la condition soit vraie ; `--all` : tous les objets de ce type ; `--timeout` : abandonne après ce délai)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s

# Copie les fichiers de l'atelier dans ~/atelier06, puis s'y place
cp -r ~/formation/ateliers/06bis-Acces-Cluster-API-RBAC-Secrets ~/atelier06
cd ~/atelier06
```

---

## Exercice 1 : Rappel RBAC : qui peut faire quoi, et où

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* À chaque requête, l'API vérifie **qui** la fait (un utilisateur, un groupe ou un compte de service), **quoi** (un verbe sur une ressource : `list` sur `pods`) et **où** (un namespace, ou tout le cluster).
* Un **rôle** liste le *quoi* : `Role` pour un namespace, `ClusterRole` pour tout le cluster. Une **liaison** donne ce rôle à un *qui* : `RoleBinding`, ou `ClusterRoleBinding` pour tout le cluster.
* Sans liaison, tout est refusé.

</div>

Cet exercice ne crée rien : il lit ce que k3s a déjà installé. Ces trois lectures serviront dans tout l'atelier.

**a) Objectif :** lire un rôle : ce que permet `view`, le rôle « lecture seule » fourni par Kubernetes, puis `cluster-admin`.

**Terminal `lab`**

```bash
# Les règles du rôle view (les 12 premières lignes) (`describe` : affiche l'objet en clair)
kubectl describe clusterrole view | head -12

# view permet-il de lire les Secrets ? (`grep -w` : le mot entier ; aucune ligne = non)
kubectl describe clusterrole view | grep -w secrets

# Les règles du rôle cluster-admin
kubectl describe clusterrole cluster-admin
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

```text
PolicyRule:
  Resources       Non-Resource URLs  Resource Names  Verbs
  ---------       -----------------  --------------  -----
  bindings        []                 []              [get list watch]
  configmaps      []                 []              [get list watch]
  …
  *.*             []                 []              [*]
                  [*]                []              [*]
```

| Colonne | Ce qu'elle dit |
| :--- | :--- |
| `Resources` | la ressource visée (`pods`, `configmaps`…) ; `*.*` : toutes |
| `Non-Resource URLs` | des adresses de l'API qui ne sont pas des objets (comme `/healthz`) ; `[*]` : toutes |
| `Verbs` | ce qu'on a le droit d'en faire : `get` (lire un objet), `list` (les lister), `watch` (suivre les changements) ; `[*]` : tout, y compris `create` et `delete` |

`view` : une ligne par ressource, toujours `[get list watch]` : lecture seule. Le `grep` n'affiche rien : `view` ne lit **pas** les Secrets, volontairement. `cluster-admin` tient en deux lignes de `*` : tout, sur tout.

</div>

**b) Objectif :** lire une liaison : à qui le cluster donne-t-il `cluster-admin` ?

Un rôle ne donne rien tant qu'aucune liaison ne le relie à quelqu'un. Cherchons qui reçoit `cluster-admin`.

**Terminal `lab`**

```bash
# La liaison cluster-admin (`-o wide` : ajoute les colonnes du « qui »)
kubectl get clusterrolebinding cluster-admin -o wide
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

```text
NAME            ROLE                        AGE   USERS   GROUPS           SERVICEACCOUNTS
cluster-admin   ClusterRole/cluster-admin   …             system:masters
```

| Colonne | Ce qu'elle dit |
| :--- | :--- |
| `ROLE` | le *quoi* : le rôle donné |
| `USERS`, `GROUPS`, `SERVICEACCOUNTS` | le *qui* : un utilisateur, un groupe, ou un compte de service (`namespace/nom`) |

Tout membre du groupe `system:masters` a tous les droits. Vous verrez à l'exercice 2 b) que vous en faites partie.

</div>

**c) Objectif :** tester un droit sans tout relire, avec `kubectl auth can-i`.

k3s compte plus de 80 rôles et liaisons : les lire un par un serait trop long. `kubectl auth can-i` pose directement la question à l'API.

**Terminal `lab`**

```bash
# Vous : avez-vous le droit de tout faire ? ('*' '*' : tous les verbes, sur toutes les ressources)
kubectl auth can-i '*' '*'

# Le compte de service default de campus peut-il lister les pods de campus ?
# (`--as` : pose la question à la place de ce compte ; son nom s'écrit system:serviceaccount:<namespace>:<compte>)
kubectl auth can-i list pods -n campus --as=system:serviceaccount:campus:default
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`yes`, puis `no`. Vous avez tous les droits (groupe `system:masters`). Le compte `default` n'en a aucun : aucune liaison ne le cite, donc tout lui est refusé. Retenez ce `no` : à l'exercice 3, une seule liaison va le changer.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pour qu'un compte lise les pods d'un **seul** namespace, quels deux objets créez-vous ?
2. Pourquoi le rôle `view` ne permet-il pas de lire les Secrets ?

</div>

---

## Exercice 2 : L'API server vue par un attaquant

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* k3s refuse les requêtes anonymes : un robot reçoit `401`.
* Le kubeconfig d'administration est une clé root, valable un an, **impossible à révoquer**.

</div>

**a) Objectif :** voir l'API server comme un robot : où écoutent l'API et le kubelet, et que répond l'API à une requête anonyme ?

**Enquête :** voyez l'API server comme un robot qui balaie Internet. Trouvez **trois** choses :

1. Sur quelles adresses écoute l'**API server** (port `6443`) ?
2. Sur quelles adresses écoute le **kubelet** (port `10250`) ?
3. Que répond l'API à une requête **sans identité** ?

**Avant de chercher**, prédisez la réponse à la question 3.

**Terminal `lab`** : à vous de trouver les commandes.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Questions 1 et 2 : la commande qui liste les ports en écoute, filtrée sur le port (Atelier 01, exercice 2 ; Atelier 03, exercice 1).
* Question 3 : `curl` sur `https://127.0.0.1:6443/api`, avec `-s` (silencieux) et `-k` (accepte le certificat du lab).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`*:6443` et `*:10250` (toutes les adresses), puis une réponse qui contient `"code": 401`.

```text
LISTEN 0      4096               *:6443             *:*
LISTEN 0      4096               *:10250            *:*
{
  "kind": "Status",
  "status": "Failure",
  "message": "Unauthorized",
  "reason": "Unauthorized",
  "code": 401
}
```

| Sortie | Ce qu'elle dit |
| :--- | :--- |
| `LISTEN … *:6443` | un programme attend des connexions sur le port 6443 ; `*` = sur **toutes** les adresses de la machine, pas seulement `127.0.0.1` |
| `*:10250` | même chose pour le kubelet, l'agent qui lance les pods sur le nœud |
| `"code": 401`, `"Unauthorized"` | l'API a bien répondu, mais refuse une requête **sans identité** : 401 veut dire « qui êtes-vous ? » (403 voudrait dire « je sais qui vous êtes, et c'est non ») |

Un robot qui balaie Internet voit donc la même chose que vous : une API Kubernetes qui répond. Seul ce refus le sépare du cluster.

</div>

**b) Objectif :** savoir qui vous êtes pour le cluster : lire votre kubeconfig d'administration, demander à l'API qui vous êtes, puis jusqu'à quand.

**1. Lire le kubeconfig**

Le kubeconfig est le fichier que `kubectl` lit pour parler au cluster : **où** est l'API, et **avec quelle identité** s'y présenter. Sur `lab`, c'est `~/.kube/config`, une copie du fichier que k3s crée à l'installation.

**Terminal `lab`**

```bash
# Affiche le kubeconfig utilisé par kubectl (les secrets sont masqués à l'affichage)
kubectl config view
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

```text
apiVersion: v1
clusters:
- cluster:
    certificate-authority-data: DATA+OMITTED
    server: https://127.0.0.1:6443
  name: default
contexts:
- context:
    cluster: default
    user: default
  name: default
current-context: default
kind: Config
users:
- name: default
  user:
    client-certificate-data: DATA+OMITTED
    client-key-data: DATA+OMITTED
```

| Partie | Ce qu'elle dit |
| :--- | :--- |
| `clusters` → `server` | **où** est l'API : le port 6443 de l'exercice 2 a) |
| `clusters` → `certificate-authority-data` | le certificat qui permet à `kubectl` de reconnaître le **vrai** cluster |
| `users` → `client-certificate-data` et `client-key-data` | **votre identité** : un certificat et sa clé privée. Celui qui a ces deux lignes est vous |
| `contexts`, `current-context` | le lien entre les deux : ce cluster, avec cet utilisateur |
| `DATA+OMITTED` | `kubectl` masque les secrets à l'écran ; ils sont bien **en clair** dans le fichier (`--raw` les affiche) |

Le nom `default` ne dit rien de vos droits : ils sont écrits **dans** le certificat. Demandons-les à l'API.

</div>

**2. Demander à l'API qui vous êtes**

**Terminal `lab`**

```bash
# Demande à l'API : avec ce kubeconfig, qui suis-je ?
kubectl auth whoami
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

```text
ATTRIBUTE                                           VALUE
Username                                            system:admin
Groups                                              [system:masters system:authenticated]
Extra: authentication.kubernetes.io/credential-id   [X509SHA256=…]
```

| Ligne | Ce qu'elle veut dire |
| :--- | :--- |
| `Username  system:admin` | votre **nom** d'utilisateur pour le cluster (le `CN` du certificat) |
| `Groups  system:masters` | votre **groupe** (le `O` du certificat) : `system:masters` a tous les droits, et l'API ne lui applique **aucune** règle RBAC |
| `system:authenticated` | ajouté à toute personne identifiée |
| `X509SHA256=…` | l'empreinte du certificat : l'API vous a reconnu **par ce certificat**, sans mot de passe |

</div>

**3. Jusqu'à quand ?**

Un certificat a une date de fin. Le script ci-dessous la lit dans votre kubeconfig.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat scripts/voir-identite-admin.sh

# Affiche le titulaire et la date de fin du certificat
bash scripts/voir-identite-admin.sh
```

Ce que fait `voir-identite-admin.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Extraction | `kubectl config view --raw` : le certificat client de votre kubeconfig, encodé en base64 | c'est lui qui prouve votre identité à l'API |
| 2. Décodage | `base64 -d` | rendre le certificat lisible par `openssl` |
| 3. Lecture | `openssl x509 -noout -subject -enddate` | qui vous êtes pour le cluster, et jusqu'à quand |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`subject=O = system:masters, CN = system:admin` : le même groupe et le même nom que `kubectl auth whoami`, lus cette fois dans le certificat. Puis `notAfter=…`, la date de fin, un an après l'installation : jusque-là, quiconque copie ce fichier est administrateur du cluster.

C'est pourquoi un kubeconfig d'administration se garde comme un mot de passe : il n'a ni mot de passe, ni second facteur.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans le résultat de `kubectl config view`, quelles lignes un attaquant doit-il voler pour devenir administrateur du cluster ? Jusqu'à quand le resterait-il ?
2. Ce kubeconfig est copié dans une variable Bitbucket. Que faites-vous le jour où un développeur quitte l'équipe ?

</div>

---

## Exercice 3 : Le jeton du pod et le binding oublié

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Chaque pod reçoit par défaut un **jeton** pour parler à l'API. Seul, il ne donne presque rien.
* Avec un seul binding trop large, il donne **tout le cluster**.

</div>

**a) Objectif :** mesurer ce que vaut le jeton monté dans le backend, quand un attaquant l'utilise pour demander les Secrets du système.

**Terminal `lab`**

```bash
# Liste le dossier du jeton, dans le pod du backend
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount

# Affiche le script d'attaque (il est commenté)
cat scripts/voler-jeton.sh

# Lance l'attaque
bash scripts/voler-jeton.sh
```

Ce que fait `voler-jeton.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Entrer | `kubectl exec` dans le pod du backend | l'attaquant qui a pris l'application est déjà là |
| 2. Jeton | lit `/var/run/secrets/kubernetes.io/serviceaccount/token`, monté automatiquement dans le pod | la carte d'identité du pod auprès de l'API |
| 3. Appel | `curl` vers l'API, avec ce jeton, pour lister les Secrets de `kube-system` | mesurer ce que vaut ce jeton |
| 4. Affichage | `jq` : le message de refus, ou le nom des Secrets obtenus | refus = jeton sans droit ; des noms = fuite |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`ca.crt  namespace  token`, puis `secrets is forbidden: User "system:serviceaccount:campus:default" cannot list…`. Le compte `default` n'a pas de droits.

</div>

**b) Objectif :** comprendre l'effet d'un seul binding trop large, en rejouant l'attaque.

**Prédire, puis vérifier :** un collègue crée un binding « de dépannage » qui donne `cluster-admin` au compte `default` de `campus`. **Avant** de rejouer l'attaque, écrivez ce que l'attaquant va obtenir cette fois. Puis vérifiez.

**Terminal `lab`**

```bash
# VOLONTAIREMENT NON SÉCURISÉ — démonstration : donne cluster-admin au compte default de campus (`--clusterrole` : le rôle donné ; `--serviceaccount` : le compte qui le reçoit (namespace:nom))
kubectl create clusterrolebinding debug-campus --clusterrole=cluster-admin --serviceaccount=campus:default

# Relance la même attaque
bash scripts/voler-jeton.sh
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

la liste des Secrets du système, dont `k3s-serving` (le certificat et la clé du serveur).

</div>

**c) Objectif :** détecter le problème comme un auditeur, sans passer par le pod.

**Enquête :** vous êtes l'auditeur. **Sans passer par le pod**, prouvez :

1. que le compte de service `default` du namespace `campus` peut lire les Secrets de `kube-system` ;
2. quel binding lui donne ce droit, et vers quel rôle.

**Terminal `lab`** : à vous de trouver les deux commandes.

<details class="tip" markdown>
<summary><strong>Indice 1</strong></summary>

* Question 1 : `kubectl auth can-i`, avec `--as` pour emprunter l'identité du compte (cours, « Vérifier un droit : kubectl auth can-i »).
* Question 2 : listez les `clusterrolebindings` avec `-o wide`, et filtrez sur `cluster-admin`.

</details>

<details class="tip" markdown>
<summary><strong>Indice 2 : l'identité d'un compte de service</strong></summary>

`--as=system:serviceaccount:<namespace>:<nom>`, ici `--as=system:serviceaccount:campus:default`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`yes`, puis plusieurs lignes : toutes les liaisons qui donnent le rôle `cluster-admin`.

| Liaison (`NAME`) | À qui (`GROUPS` ou `SERVICEACCOUNTS`) | Normal ? |
| :--- | :--- | :--- |
| `cluster-admin` | le groupe `system:masters` | oui : c'est votre kubeconfig d'administration (exercice 2 b) |
| `helm-kube-system-traefik`, `…-traefik-crd`, `…-gateway-api-crd` | des comptes de `kube-system` | oui : k3s s'en sert pour installer Traefik |
| `debug-campus` | `campus/default` | **non** : le compte d'une **application** a tous les droits du cluster |

La colonne `ROLE` dit quel rôle est donné ; les colonnes `USERS`, `GROUPS` et `SERVICEACCOUNTS` disent à qui. Un auditeur repère la ligne suspecte : un compte qui n'appartient pas au système.

</div>

![Terminal lab : le jeton volé est refusé, puis lit les secrets de kube-system une fois le binding cluster-admin créé](images/atelier06-01-jeton-vole-cluster-admin.png)

**Mission :** corriger le cluster. La correction est **acceptée** quand les quatre tests de l'étape f) passent :

| N° | Exigence | Ce qui est attendu |
| :---: | :--- | :--- |
| 1 | Plus aucun jeton dans le pod du backend | `No such file or directory` |
| 2 | Le compte `default` ne lit plus les Secrets du système | `no` |
| 3 | Le binding de dépannage n'existe plus | aucune ligne `debug-campus` |
| 4 | Le Campus fonctionne toujours | `HTTP/1.1 200` |

**d) Objectif :** supprimer le binding, et donner au backend un compte dédié, sans droit et sans jeton monté.

Le coupable est trouvé : la liaison `debug-campus`. On la supprime d'abord. Puis on traite la cause : le backend utilise le compte `default`, partagé par tous les pods du namespace, et reçoit un jeton dont il n'a pas besoin. On lui donne un compte à lui, sans droit et sans jeton.

**1. Supprimer le binding de dépannage**

**Terminal `lab`**

```bash
# À compléter : supprime le binding de dépannage (le type d'objet que vous avez créé plus haut)
kubectl delete clusterrolebinding debug-campus
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le binding a été créé par `kubectl create clusterrolebinding debug-campus …` : on le supprime avec le même type d'objet.

</details>

**2. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro manifests/sa-campus-backend.yaml
```

**3. Compléter le fichier**

**À faire :** dans `micro`, remplacez le `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `automountServiceAccountToken: ???` | le backend n'appelle jamais l'API : **aucun** jeton ne doit être monté dans ses pods |

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `automountServiceAccountToken` est un interrupteur : il attend `true` ou `false`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 06 — Identité dédiée du backend du Campus
# Le backend n'appelle jamais l'API Kubernetes : son compte de service
# n'a aucun droit (aucun RoleBinding) et aucun jeton n'est monté dans ses pods.
apiVersion: v1
kind: ServiceAccount
metadata:
  name: campus-backend
  namespace: campus
  labels:
    app.kubernetes.io/name: campus-backend
automountServiceAccountToken: false
```

</details>

**4. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' manifests/sa-campus-backend.yaml

# Crée le compte
kubectl apply -f manifests/sa-campus-backend.yaml

# À compléter : le Deployment campus-backend utilise désormais le compte campus-backend (ses pods sont recréés)
kubectl set serviceaccount deployment campus-backend campus-backend -n campus

# Attend que les nouveaux pods du backend soient prêts (`--timeout` : abandonne après ce délai)
kubectl rollout status deployment/campus-backend -n campus --timeout=180s
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Changer le compte d'un Deployment : `kubectl set serviceaccount` (même famille que `kubectl set image`).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0`, `serviceaccount/campus-backend created`, puis `deployment.apps/campus-backend serviceaccount updated`, puis `deployment "campus-backend" successfully rolled out` : le backend a redémarré avec son nouveau compte.

</div>

**e) Objectif :** retirer aussi le jeton du compte `default`.

Le backend a maintenant son propre compte, sans jeton. Mais les autres pods de `campus`, et ceux qu'on créera demain, utilisent encore le compte `default`, qui, lui, reçoit toujours un jeton. On le lui retire aussi.

**Terminal `lab`**

```bash
# À compléter : modifie un seul champ du compte default de campus : plus de jeton automatique
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken":false}'
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Modifier un seul champ d'un objet, sans réécrire le fichier : cours, « kubectl : d'autres commandes des ateliers ».

</details>

**f) Objectif :** passer les quatre tests d'acceptation. Ces commandes sont données : ce sont les critères.

Le binding est supprimé, le backend a son propre compte, et le compte `default` n'a plus de jeton. Reste à le prouver, et à vérifier qu'on n'a rien cassé.

**Terminal `lab`**

```bash
# Test 1 : le dossier du jeton n'existe plus dans le pod
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount

# Test 2 : le compte default ne lit plus les Secrets
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default

# Test 3 : plus de binding de dépannage
kubectl get clusterrolebindings | grep debug-campus

# Test 4 (non-régression) : le backend tourne désormais SANS jeton. Le Campus fonctionne-t-il encore ?
# (-s : sans barre de progression ; -i : affiche aussi l'en-tête HTTP de la réponse ;
#  head -1 : ne garde que la 1re ligne, celle qui donne le code de retour)
curl -s -i localhost:30080/api/dashboard | head -1
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`No such file or directory`, `no`, aucune ligne pour le test 3, puis `HTTP/1.1 200`. Ce `200` est la preuve attendue : le backend n'avait jamais besoin de parler à l'API Kubernetes, on pouvait donc lui retirer son jeton sans rien casser. (Un `504` ? Le nouveau backend démarre encore : attendez 20 secondes et relancez le test 4.)

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sur **votre** cluster de production, savez-vous justifier chaque ligne de `kubectl get clusterrolebindings -o wide | grep -w cluster-admin` ?
2. Lesquelles de vos applications ont réellement besoin de parler à l'API Kubernetes ?

</div>

---

## Exercice 4 : Un accès en lecture seule pour un développeur

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* RBAC = **qui** (compte) + **quoi** (Role : ressources et verbes) + **où** (namespace), reliés par un **RoleBinding**.
* `kubectl auth can-i --as` vérifie un droit sans se connecter avec le compte.

</div>

**a) Objectif :** donner à un développeur un accès en lecture seule : le compte `dev-lecteur`, son Role et la liaison.

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro starter/rbac-dev-lecteur.yaml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `kind: ???` (partie 2) | un ensemble de droits valable dans **un seul namespace**, pas dans tout le cluster |
| `verbs: ???` (première règle) | les **trois** verbes de lecture, entre crochets (la seconde règle vous montre l'écriture) |
| `name: ???` (sous `subjects`) | le compte qui reçoit les droits : celui créé en partie 1 |
| `name: ???` (sous `roleRef`) | les droits donnés : le nom du Role de la partie 2 |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 06 : accès en lecture seule au namespace campus, pour un développeur
---
# 1. L'identité
apiVersion: v1
kind: ServiceAccount
metadata:
  name: dev-lecteur
  namespace: campus
automountServiceAccountToken: false
---
# 2. Les droits : lire, et seulement dans campus (Role, pas ClusterRole). Pas de Secrets.
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-seule
  namespace: campus
rules:
  - apiGroups: [""]                     # groupe « core »
    resources: ["pods", "pods/log", "services", "configmaps", "events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]                 # Deployments et ReplicaSets
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]
---
# 3. La liaison : qui reçoit ces droits
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: dev-lecteur-lecture-seule
  namespace: campus
subjects:
  - kind: ServiceAccount
    name: dev-lecteur
    namespace: campus
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: lecture-seule
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' starter/rbac-dev-lecteur.yaml

# Crée les trois objets
kubectl apply -f starter/rbac-dev-lecteur.yaml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0`, puis trois lignes qui finissent par `created` : le compte `dev-lecteur`, le rôle `lecture-seule` et la liaison `dev-lecteur-lecture-seule`. Une erreur à la place : relisez l'indentation du fichier, et vos trois valeurs.

</div>


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* RBAC = **qui** (`subjects`) + **quoi** (le Role : ressources et verbes) + **où** (le namespace), reliés par le RoleBinding.
* Deux sortes de Role : l'un vaut pour un namespace, l'autre (préfixé *Cluster*) pour tout le cluster. Pour un développeur, le plus petit.
* Lire, c'est trois verbes : `get` (un objet), `list` (tous), `watch` (suivre les changements).

</details>

**b) Objectif :** vérifier les droits du développeur sans se connecter avec son compte.

Le développeur a ses droits. Avant de lui confier l'accès, on vérifie qu'il a exactement ceux-là : ni plus, ni moins.

**Mission :** prouvez, **sans vous connecter avec son compte**, que le développeur `dev-lecteur` a exactement les droits voulus. Écrivez vous-même les **quatre** vérifications :

| N° | Question | Réponse attendue |
| :---: | :--- | :--- |
| 1 | Peut-il **lister** les pods de `campus` ? | `yes` |
| 2 | Peut-il **lire** les Secrets de `campus` ? | `no` |
| 3 | Peut-il **supprimer** des pods de `campus` ? | `no` |
| 4 | Peut-il lister les pods de **`kube-system`** ? | `no` |

**Terminal `lab`** : une commande par question.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le modèle : `kubectl auth can-i <verbe> <ressource> -n <namespace> --as=system:serviceaccount:campus:dev-lecteur`.
* Les verbes : `list`, `get`, `delete`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`yes`, `no`, `no`, `no`.

</div>

**c) Objectif :** jouer le développeur, avec un jeton de deux heures de `dev-lecteur` (le script `kubectl-dev.sh` n'utilise pas votre kubeconfig d'administrateur).

`can-i` répond à la place du développeur. Allons plus loin : jouez-le vraiment, avec son propre jeton, sans votre kubeconfig d'administration.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat scripts/kubectl-dev.sh

# Le développeur liste les pods de campus
bash scripts/kubectl-dev.sh get pods -n campus

# Il tente de lire les Secrets
bash scripts/kubectl-dev.sh get secrets -n campus

# Il tente d'entrer dans le pod du backend
bash scripts/kubectl-dev.sh exec -n campus deploy/campus-backend -- id
```

Ce que fait `kubectl-dev.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Jeton | `kubectl create token dev-lecteur -n campus --duration=2h` | un jeton court, pour le seul compte du développeur |
| 2. Adresse et certificat | lit l'adresse de l'API et son certificat d'autorité dans votre kubeconfig | kubectl doit savoir où est l'API, et pouvoir lui faire confiance |
| 3. Appel | `kubectl --kubeconfig=/dev/null --token=…`, avec les arguments que vous donnez | votre kubeconfig d'administrateur est ignoré : seuls les droits du développeur comptent |

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME                  READY   STATUS    …
campus-backend-…      1/1     Running   …
Error from server (Forbidden): secrets is forbidden: User "system:serviceaccount:campus:dev-lecteur" cannot list resource "secrets" …
Error from server (Forbidden): … cannot create resource "pods/exec" …
```

</details>

![Terminal lab : dev-lecteur peut lister les pods du Campus, mais pas lire les secrets, supprimer ni sortir du namespace](images/atelier06-02-role-dev-lecteur.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi ce jeton expire-t-il au bout de deux heures, alors que le certificat d'administration dure un an ?

</div>

---

## Exercice 5 : Chiffrer les Secrets dans la base de k3s

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Par défaut, k3s range les Secrets **en clair** dans sa base : une sauvegarde volée suffit.
* Le réglage `secrets-encryption` les chiffre ; les Secrets déjà créés doivent être **réécrits**.

</div>

**a) Objectif :** prouver qu'un Secret est lisible **directement dans le fichier** de la base de k3s, sans passer par l'API.

**Terminal `lab`**

```bash
# Lit le Secret dans la base de k3s (lecture seule)
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
```

Ce que fait `lire-secret-brut.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Ouvrir la base | lit le fichier `/var/lib/rancher/k3s/server/db/state.db` avec `sqlite3` (d'où `sudo`) | k3s y range tous les objets du cluster : c'est son « etcd » |
| 2. Trouver le Secret | prend la ligne `/registry/secrets/campus/campus-postgres-secret`, dans sa version la plus récente | chaque objet a une ligne par modification |
| 3. Afficher | le début de la valeur, puis les suites de caractères lisibles qu'elle contient | voir si la valeur est en clair, ou chiffrée |

Le script ne passe **pas** par l'API : ni identité, ni RBAC. Il suffit d'être root sur la machine, ou d'avoir une copie du fichier (une sauvegarde, par exemple).

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`campus_secure_password` apparaît dans les « Textes lisibles ».

</div>

**b) Objectif :** activer le chiffrement des Secrets (k3s redémarre, environ 30 secondes).

Le mot de passe est lisible dans le fichier de la base : quiconque copie ce fichier, ou une sauvegarde, le lit. On active le chiffrement.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat scripts/activer-chiffrement.sh

# Active le chiffrement et redémarre k3s
bash scripts/activer-chiffrement.sh
```

Ce que fait `activer-chiffrement.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Réglage | ajoute `secrets-encryption: true` à `/etc/rancher/k3s/config.yaml`, s'il n'y est pas déjà | le reste de la configuration est conservé |
| 2. Redémarrage | `sudo systemctl restart k3s` | k3s ne lit sa configuration qu'au démarrage ; les pods continuent de tourner |
| 3. Attente | relance `kubectl get nodes` jusqu'à ce que l'API réponde | environ 30 secondes |
| 4. État | `sudo k3s secrets-encrypt status` | vérifier que le chiffrement est actif ; les Secrets déjà créés restent en clair tant qu'on ne les réécrit pas |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`secrets-encryption: true`, `L'API répond.`, puis `Encryption Status: Enabled`.

</div>

**c) Objectif :** chiffrer aussi les Secrets déjà créés, et le prouver en relisant la base.

Le chiffrement est actif, mais seulement pour les Secrets écrits à partir de maintenant. Ceux qui existent déjà restent en clair dans la base.

**Prédire, puis vérifier :** le chiffrement est activé. **Avant** de réécrire les Secrets, relancez `sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret` : le mot de passe est-il encore lisible ? Pourquoi ? Puis chiffrez les Secrets déjà créés en les réécrivant, et relisez la base.

**Terminal `lab`**

```bash
# À compléter : relit tous les Secrets et les réécrit tels quels (l'API les enregistre alors chiffrés)
kubectl get secrets -A -o json | kubectl replace -f - > /dev/null

# Relit le Secret dans la base de k3s
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* On ne crée rien et on ne modifie aucune valeur : on **remplace** chaque Secret par lui-même. La slide « Les Secrets de k3s : chiffrer, puis réécrire » donne la commande.

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Début de la valeur : b'k8s:enc:aescbc:v1:aescbckey:\x8f\x1a…'
Textes lisibles     : ['k8s:enc:aescbc:v1:aescbckey:']
```

Un message `Conflict` sur `k3s-serving` est sans gravité : k3s vient de réécrire ce Secret lui-même, donc déjà chiffré.

</details>

**d) Objectif :** constater que, par l'API, rien ne change pour qui a le droit de lire le Secret.

La base est chiffrée. Et pour qui passe par l'API, qu'est-ce qui change ?

**Terminal `lab`**

```bash
# Affiche le mot de passe encodé, tel que l'API le rend
kubectl get secret campus-postgres-secret -n campus -o yaml | grep POSTGRES_PASSWORD

# Décode la valeur
echo Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA== | base64 -d
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`POSTGRES_PASSWORD: Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA==`, puis `campus_secure_password`.

La valeur rendue par l'API est en **base64** : c'est un simple encodage, que `base64 -d` défait sans aucune clé. Ce n'est **pas** un chiffrement. Le chiffrement de l'étape b) protège le fichier de la base ; il ne change rien pour qui a le droit de lire le Secret par l'API : c'est le rôle du RBAC.

</div>

![Terminal lab : dans la base de k3s, le secret est lisible en clair, puis illisible (k8s:enc:aescbc) après chiffrement](images/atelier06-03-etcd-avant-apres-chiffrement.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La clé de chiffrement est dans `/var/lib/rancher/k3s/server/cred/encryption-config.json`, sur la même machine. Contre quoi le chiffrement protège-t-il, et contre quoi ne protège-t-il pas ?
2. Sur votre k3s à plusieurs serveurs, sur quelles machines faut-il activer ce réglage ?

</div>

---

## À retenir

* L'API server **authentifie** (k3s refuse l'anonyme), **autorise** (RBAC), puis **admet**. Le kubeconfig d'administration est une clé root, non révocable.
* Un pod n'a besoin d'un jeton que s'il parle à l'API : sinon, **compte dédié, sans jeton monté, sans droit**. Un binding `cluster-admin` se justifie ligne par ligne.
* Un accès humain : **Role** limité au namespace, sans Secrets, jeton **court**.
* `secrets-encryption: true`, puis **réécrire** les Secrets existants.

L'Atelier 07 s'occupe de ce qui reste ouvert : ce qu'un pod peut faire sur son nœud, et qui il peut joindre sur le réseau.

---

## Critères de Validation (Checklist)

- [ ] Vous savez lire un rôle, une liaison, et tester un droit avec `kubectl auth can-i`.
- [ ] Vous avez lu les Secrets de `kube-system` avec le jeton du pod, puis l'avez rendu impossible.
- [ ] Le backend tourne sous le compte `campus-backend`, sans jeton monté.
- [ ] `dev-lecteur` lit les pods de `campus`, mais ni les Secrets, ni `kube-system`.
- [ ] La base de k3s ne montre plus `campus_secure_password` en clair.

---

## Nettoyage

Le chiffrement des Secrets **reste activé** : c'est le bon réglage.

**Objectif :** remettre la machine propre : binding, Campus (comptes et rôles compris) et dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime le binding de dépannage, s'il existe encore
kubectl delete clusterrolebinding debug-campus --ignore-not-found

# Supprime le namespace campus et tout ce qu'il contient
kubectl delete namespace campus

# Supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
rm -rf ~/atelier06
```

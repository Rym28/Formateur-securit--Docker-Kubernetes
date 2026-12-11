# Atelier 09 : Fil rouge du module 3, un modèle RBAC et réseau pour un cluster d'entreprise

### Objectifs Pédagogiques :
* **Traduire** un besoin métier (qui travaille, sur quoi, avec quelles limites) en une matrice de droits.
* **Écrire** les Roles et les liaisons du moindre privilège pour cinq personas, humains et programmes.
* **Concevoir** une matrice de flux, puis les NetworkPolicies qui cloisonnent la recette et la production.
* **Prouver** que le modèle tient, par des droits refusés et des connexions bloquées.
* **Défendre** vos choix devant un pair.

> Programme Dawan CYB102776-F : Module 3 « Renforcer la sécurité d'un cluster Kubernetes » · Atelier fil rouge : « Proposer un modèle de RBAC et de Network Policies pour un cluster d'entreprise » · Objectifs 1 et 2 · Durée : 60 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** un script crée le cluster partagé. Aucun fichier des ateliers 06 et 07 n'est nécessaire, mais vous en réutilisez les notions.
* **Gatekeeper** (atelier 08) doit être désinstallé : l'étape 0 le vérifie.
* **Livrable :** `~/livrables/MODELE-RBAC-NETPOL.md`, et les manifests correspondants dans `~/modele/`. Gardez-les : l'atelier 14 s'en sert pour votre plan de durcissement.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **PC (PowerShell)** ou **Terminal `lab`**.

</div>

---

## Contexte Métier

Le cluster k3s de l'Université Horizon a eu du succès : il devient **partagé**. La recette et la production du Campus y cohabitent, avec la supervision. Aujourd'hui, les quatre personnes de l'équipe, le runner Bitbucket et Prometheus utilisent **le même kubeconfig d'administration**. Il suffit qu'un seul fuite (poste volé, variable de pipeline affichée dans un journal) pour perdre tout le cluster. Et un robot d'attaque piloté par IA qui entre par la recette, moins surveillée, n'a qu'un saut à faire pour atteindre la base de production : le réseau est plat.

La direction vous demande un **modèle** : qui peut faire quoi, qui peut parler à qui, et la preuve que cela fonctionne.

```text
                          ┌─────────────── campus-prod ────────────────┐
 navigateur ─► Traefik ─► │ frontend ──8080──► backend ──5432──► postgres
 (Ingress)   (kube-system)└───────────────────────▲────────────────────┘
                   │                              │ 8080 /actuator/prometheus
                   │                   prometheus (monitoring)
                   │                              │ 8080
                   │      ┌───────────────────────▼────────────────────┐
                   └────► │ frontend ──8080──► backend ──5432──► postgres
                          └────────────── campus-recette ──────────────┘
              recette ✘ production : aucun flux, dans aucun sens
```

### Les personas

| Persona | ServiceAccount de test | Ce qu'il doit pouvoir faire | Ce qu'il ne doit **pas** pouvoir faire |
| :--- | :--- | :--- | :--- |
| **Développeur** | `developpeur` (`personas`) | en recette : travailler librement, Secrets compris ; en production : lire les objets et les **logs** | en production : lire les Secrets, modifier, ouvrir un shell |
| **Astreinte** | `astreinte` (`personas`) | en production : tout lire sauf les Secrets, **redémarrer** un Deployment | ouvrir un shell dans un pod (`exec`), lire les Secrets |
| **Runner Bitbucket** | `runner-bitbucket`, un dans `campus-recette`, un dans `campus-prod` | mettre à jour les Deployments **de son seul namespace** | toucher à l'autre environnement, lire les Secrets, `exec`, attribuer des droits |
| **Auditeur** | `auditeur` (`personas`) | lire **tout** le cluster : namespaces, nœuds et RBAC compris | lire les Secrets, modifier quoi que ce soit |
| **Prometheus** | `prometheus` (`monitoring`) | découvrir pods, services et endpoints des deux environnements | lire les Secrets |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* **C'est vous qui écrivez.** Le besoin est donné, le modèle est le vôtre. Les fichiers de départ contiennent des `???` à remplacer et des lignes `# À ÉCRIRE`.
* Les encadrés **« Indice »**, repliés, donnent une **piste**, jamais la réponse. Cherchez d'abord.
* Un script d'auto-évaluation passe **14 contrôles**. Lancez-le autant de fois que vous voulez.
* Les encadrés **« À vous de répondre »** préparent la restitution : notez vos réponses dans le livrable.
* Les parties marquées **Facultatif** ne comptent ni dans les 60 minutes ni dans le score.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` et `Ctrl+Q`.

</div>

| Temps conseillé | Partie |
| :---: | :--- |
| 5 min | Étape 0 : préparer le cluster partagé |
| 10 min | Exercice 1 : concevoir (les deux matrices) |
| 17 min | Exercice 2 : RBAC |
| 15 min | Exercice 3 : NetworkPolicies et PSA |
| 8 min | Exercice 4 : vérifier, corriger, finir le livrable |
| 5 min | Restitution croisée |

---

## Étape 0 : Préparer le cluster partagé

**À faire :** connectez-vous à `lab`.

**PC (PowerShell)**

```bash
# Ouvre un terminal sur la machine de lab
ssh lab
```

**À faire :** vérifiez le départ, puis lancez le script. Il prend **2 à 3 minutes** : pendant ce temps, commencez l'exercice 1.

**Terminal `lab`**

```bash
# Raccourci vers le dossier de l'atelier
A=~/formation/ateliers/09-Modele-RBAC-NetPol-Entreprise
# Gatekeeper (atelier 08) ne doit plus être là
kubectl get namespace gatekeeper-system 2>/dev/null || echo "Gatekeeper absent : départ propre"
# Copie le gabarit du livrable (-n : n'écrase jamais votre travail) et les deux squelettes
mkdir -p ~/livrables ~/modele
cp -n $A/starter/MODELE-RBAC-NETPOL.md ~/livrables/
cp -n $A/starter/*.yaml ~/modele/
# Crée les namespaces, les deux Campus, le pod prometheus et les ServiceAccounts
bash $A/scripts/preparer-cluster.sh
```

| Ce que crée le script | Ce qu'il ne crée **pas** |
| :--- | :--- |
| `campus-recette` et `campus-prod`, avec le Campus de départ dans chacun | aucun Role, aucune liaison |
| `monitoring`, avec un pod `prometheus` factice (mêmes identité et labels que le vrai, installé à l'atelier 11) | aucune NetworkPolicy |
| `personas`, qui contient les identités des humains | aucun label Pod Security Admission |

Le script supprime aussi le namespace `campus` des ateliers précédents, pour libérer de la mémoire. Les ateliers suivants le recréent.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
== 4/4 Attente des pods (2 à 3 minutes : deux backends Java démarrent)
  ✔ campus-recette : prêt
  ✔ campus-prod : prêt
  ✔ monitoring : prêt

Cluster partagé prêt. Aucun droit, aucun cloisonnement : à vous de proposer le modèle.
```

</details>

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**Terminal `lab`**

```bash
# Supprime les droits déclarés dans votre fichier (dont les objets de cluster)
kubectl delete -f ~/modele/rbac.yaml --ignore-not-found
# Supprime les quatre namespaces et tout leur contenu
kubectl delete namespace campus-prod campus-recette monitoring personas --ignore-not-found
# Met vos fichiers de côté et reprend les squelettes (votre livrable n'est pas touché)
mv ~/modele ~/modele-$(date +%H%M)
```

Reprenez ensuite l'étape 0.

</details>

---

## Exercice 1 : Concevoir avant d'écrire

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un modèle se discute sur un tableau, pas sur du YAML : c'est la matrice qu'on fait valider par la direction, et c'est elle qu'on relit dans un an.
* Dans RBAC comme dans une NetworkPolicy, on **n'écrit que des autorisations** : ce qui n'est pas écrit est refusé, à condition d'avoir posé le refus par défaut côté réseau.

</div>

### Étape 1 : Remplir la matrice RBAC

**À faire :** ouvrez le livrable dans un **second** terminal `lab` (`micro ~/livrables/MODELE-RBAC-NETPOL.md`). À partir du tableau des personas, complétez la **première** matrice du §2. Vous remplirez la seconde (rôle utilisé, type de liaison) pendant l'exercice 2.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : les rôles prédéfinis et les deux liaisons</strong></p>

| ClusterRole prédéfini | Ce qu'il permet dans un namespace | Secrets ? | `exec` ? | Donner des droits ? |
| :--- | :--- | :---: | :---: | :---: |
| `view` | lire la plupart des objets, logs compris | non | non | non |
| `edit` | `view`, plus créer, modifier et supprimer | **oui** | **oui** | non |
| `admin` | `edit`, plus gérer les Roles et les RoleBindings du namespace | **oui** | **oui** | **oui** |
| `cluster-admin` | tout, partout | **oui** | **oui** | **oui** |

| La liaison | Vers un `Role` | Vers un `ClusterRole` |
| :--- | :--- | :--- |
| **RoleBinding** | droits dans **son** namespace | droits du ClusterRole, mais limités à **son** namespace |
| **ClusterRoleBinding** | impossible | droits dans **tous** les namespaces, et sur les objets de cluster |

La case la plus utile est « RoleBinding vers ClusterRole » : le rôle est écrit une fois, et accordé namespace par namespace.

</div>

### Étape 2 : Remplir la matrice des flux

**À faire :** complétez le §3 du livrable à partir du schéma du contexte : le port, oui ou non, et une raison en quelques mots. Lisez la ligne d'exemple n° 0.

<details class="tip" markdown>
<summary><strong>Indice : le port à écrire est celui du pod</strong></summary>

Une NetworkPolicy voit le trafic **après** le Service : elle filtre sur le port du **conteneur** (`containerPort`, `targetPort`). `kubectl -n campus-prod get pods,svc -o wide` et `kubectl -n campus-prod describe svc campus-backend` vous donnent les deux.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi **deux** runners, un par environnement, plutôt qu'un seul compte qui déploie partout ?
2. L'astreinte n'a pas `exec`. Que pourrait faire un attaquant qui vole son accès si elle l'avait, alors qu'elle ne peut « pas lire les Secrets » ?

</div>

---

## Exercice 2 : Écrire le modèle RBAC

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un rôle prédéfini suffit souvent ; on n'écrit un rôle que pour faire **plus étroit**.
* Un droit se vérifie des **deux côtés** : ce qui doit passer, et ce qui doit être refusé.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : pourquoi des ServiceAccounts pour des humains ?</strong></p>

Kubernetes n'a pas d'objet « utilisateur » : une personne est un nom et des groupes, fournis par un certificat client ou un annuaire (OIDC). Ici, des ServiceAccounts rangés dans `personas` **jouent leur rôle**, pour tout tester sans annuaire. En production, gardez les mêmes Roles et changez seulement le sujet de la liaison : `kind: Group`, `name: developpeurs`. On lie à un **groupe** plutôt qu'à une personne : une arrivée ou un départ se règle dans l'annuaire, pas dans le cluster.

</div>

### Étape 1 : Compléter `rbac.yaml`

**À faire :** ouvrez `~/modele/rbac.yaml` (`micro ~/modele/rbac.yaml`). Remplacez chaque `???`, puis écrivez ce qui est marqué `# À ÉCRIRE`. Le fichier suit l'ordre du tableau des personas.

| Bloc | À obtenir | À écrire |
| :---: | :--- | :--- |
| 1 | Le développeur travaille librement en recette, sans pouvoir distribuer de droits | 2 valeurs |
| 2 | Développeur **et** astreinte lisent la production, logs compris, sans les Secrets | 4 valeurs |
| 3 | L'astreinte redémarre un Deployment de production | le Role à compléter, **1 RoleBinding** |
| 4 | Chaque runner met à jour les Deployments de son namespace : lecture, `patch`, `update` | le Role à compléter, puis **les 2 mêmes objets** pour la production |
| 5 | L'auditeur lit tout, partout | les verbes, **2 liaisons** |
| 6 | Prometheus découvre pods, services et endpoints dans les deux environnements | le rôle à compléter, **1 ou 2 liaisons** |

<details class="tip" markdown>
<summary><strong>Indice : gagner du temps sur les liaisons</strong></summary>

`kubectl` écrit le YAML à votre place, sans rien créer :

```bash
# Affiche le YAML d'un RoleBinding (exemple sans rapport avec le modèle)
kubectl -n default create rolebinding exemple --clusterrole=view \
  --serviceaccount=default:mon-compte --dry-run=client -o yaml
```

Remplacez `--clusterrole` par `--role` pour viser un Role, ou `create rolebinding` par `create clusterrolebinding` pour une liaison valable partout. Ajoutez `>> ~/modele/rbac.yaml` pour écrire à la fin du fichier, en plaçant une ligne `---` avant.

</details>

<details class="tip" markdown>
<summary><strong>Indice : quel verbe pour « redémarrer » ?</strong></summary>

`kubectl rollout restart` n'est pas un verbe RBAC. Regardez ce que la commande envoie vraiment : `kubectl -n campus-recette rollout restart deploy/campus-frontend -v=6` affiche la méthode HTTP et l'adresse de chaque appel. `GET` correspond à `get`, `PATCH` à `patch`, `PUT` à `update`. Pour le groupe d'API des Deployments : `kubectl api-resources | grep deployments`, la partie avant le `/`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : « tous les namespaces » et les objets de cluster</strong></summary>

Un nœud ou un namespace n'appartient à aucun namespace : un RoleBinding ne peut pas y donner accès. Relisez le tableau des deux liaisons, à l'exercice 1.

</details>

### Étape 2 : Vérifier, puis appliquer

**À faire :** faites relire le fichier par l'API server, puis appliquez-le.

**Terminal `lab`**

```bash
# Reste-t-il un trou ? (aucune ligne attendue)
grep -n '???' ~/modele/rbac.yaml
# Validation par l'API server, sans rien créer
kubectl apply --dry-run=server -f ~/modele/rbac.yaml
# Création
kubectl apply -f ~/modele/rbac.yaml
```

<details class="tip" markdown>
<summary><strong>Indice : « The RoleBinding … is invalid: roleRef … cannot change roleRef »</strong></summary>

Le rôle visé par une liaison ne se modifie pas après sa création : supprimez la liaison (`kubectl -n <namespace> delete rolebinding <nom>`), puis réappliquez le fichier.

</details>

**À faire :** posez quelques questions à RBAC au nom de chaque persona.

**Terminal `lab`**

```bash
# Le préfixe des identités des humains
P=system:serviceaccount:personas
# Le développeur lit les logs de production : yes attendu
kubectl auth can-i get pods --subresource=log -n campus-prod --as=$P:developpeur
# … mais pas les Secrets : no attendu
kubectl auth can-i get secrets -n campus-prod --as=$P:developpeur
# L'astreinte redémarre vraiment le frontend de production
kubectl -n campus-prod rollout restart deploy/campus-frontend --as=$P:astreinte
# … mais n'ouvre pas de shell : refus attendu
kubectl -n campus-prod exec deploy/campus-frontend --as=$P:astreinte -- id
# Le runner de recette essaie de déployer en production : refus attendu
kubectl -n campus-prod set image deploy/campus-backend backend=regaieg/campus:backend-1.0.0 \
  --as=system:serviceaccount:campus-recette:runner-bitbucket
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
yes
no
deployment.apps/campus-frontend restarted
Error from server (Forbidden): pods "campus-frontend-…" is forbidden: User "system:serviceaccount:personas:astreinte" cannot create resource "pods/exec" in API group "" in the namespace "campus-prod"
Error from server (Forbidden): deployments.apps "campus-backend" is forbidden: User "system:serviceaccount:campus-recette:runner-bitbucket" cannot get resource "deployments" in API group "apps" in the namespace "campus-prod"
```

Selon la version de `kubectl`, le verbe cité pour `pods/exec` est `create` ou `get` : dans les deux cas, c'est refusé.

</details>

**À faire :** complétez la seconde matrice du §2 du livrable (rôle utilisé, type de liaison).

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le runner de production ne peut pas lire les Secrets. Avec son seul droit `patch` sur les Deployments, comment pourrait-il quand même en obtenir le contenu ? (Pensez à ce que contient un Deployment.)
2. Pourquoi ne pas donner `admin` au développeur en recette ?

</div>

---

## Exercice 3 : Cloisonner le réseau et imposer un profil PSA

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* RBAC protège l'**API** ; il n'empêche pas un pod compromis d'ouvrir une connexion vers la base voisine. C'est le rôle des NetworkPolicies.
* Un fichier **sans namespace** s'applique à plusieurs environnements : un seul modèle à relire, aucune dérive entre recette et production.

</div>

### Étape 1 : Compléter `netpol-campus.yaml`

Les politiques 2 (DNS) et 3 (frontend) sont données : vous les avez vues à l'atelier 07.

**À faire :** ouvrez `~/modele/netpol-campus.yaml` et traduisez les lignes 3, 4 et 5 de votre matrice des flux.

* **Politique 1 :** fermez l'entrée **et** la sortie de tous les pods du namespace.
* **Politique 4, `backend` :** il reçoit le frontend de **son** namespace, **ou** le pod `prometheus` **du** namespace `monitoring` ; il ne sort que vers la base.
* **Politique 5, `postgres` :** à écrire en entier ; la base ne reçoit que le backend, et n'appelle personne.

<details class="tip" markdown>
<summary><strong>Indice : le « ou » et le « et » de la politique 4</strong></summary>

Chaque **tiret** sous `from` est une source possible (OU). Dans un **même** tiret, `namespaceSelector` et `podSelector` doivent être vrais ensemble (ET). Comptez : combien de sources le backend accepte-t-il ? C'est le nombre de tirets. La règle d'entrée de la politique 3 montre un cas avec ET.

</details>

<details class="tip" markdown>
<summary><strong>Indice : où est interdite la liaison recette ↔ production ?</strong></summary>

Nulle part, et c'est normal : on n'écrit jamais une interdiction. Un `podSelector` **seul** ne cherche que dans le namespace de la politique. Le frontend de recette n'est donc pas une source autorisée pour le backend de production, même avec le bon label.

</details>

### Étape 2 : Appliquer en recette, puis en production

**À faire :** appliquez le même fichier d'abord en recette, vérifiez que le Campus répond encore, puis passez en production.

**Terminal `lab`**

```bash
# Adresse du nœud, où écoute Traefik (port 80)
NOEUD=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
# Le même modèle, en recette
kubectl -n campus-recette apply -f ~/modele/netpol-campus.yaml
# Le Campus de recette répond-il, par l'Ingress puis jusqu'au backend ?
curl -s -m 5 -o /dev/null -w 'HTTP %{http_code}\n' -H 'Host: campus-recette.horizon.test' http://$NOEUD/
curl -s -m 5 -w '\n' -H 'Host: campus-recette.horizon.test' http://$NOEUD/actuator/health/readiness
# Si oui : la production
kubectl -n campus-prod apply -f ~/modele/netpol-campus.yaml
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
networkpolicy.networking.k8s.io/default-deny created
networkpolicy.networking.k8s.io/sortie-dns created
networkpolicy.networking.k8s.io/frontend created
networkpolicy.networking.k8s.io/backend created
networkpolicy.networking.k8s.io/postgres created
HTTP 200
{"status":"UP"}
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : HTTP 200, mais le backend ne répond plus (502 ou 504)</strong></summary>

Traefik atteint le frontend, qui n'atteint pas le backend. Deux politiques décrivent ce flux : la **sortie** du frontend et l'**entrée** du backend. Comparez labels et ports avec `kubectl -n campus-recette describe netpol backend` et `kubectl -n campus-recette get pods --show-labels`.

</details>

### Étape 3 : Choisir un profil PSA par namespace

**À faire :** choisissez un profil `enforce` pour `campus-prod`, `campus-recette` et `monitoring`, reportez-le avec sa justification au §4 du livrable, puis posez les labels. Attention : le backend du Campus de départ tourne encore en root.

**Terminal `lab`**

```bash
# Quels pods existants un profil refuserait-il ? (simulation : rien n'est modifié)
kubectl label --dry-run=server --overwrite ns campus-prod pod-security.kubernetes.io/enforce=restricted
kubectl label --dry-run=server --overwrite ns campus-prod pod-security.kubernetes.io/enforce=baseline
kubectl label --dry-run=server --overwrite ns monitoring  pod-security.kubernetes.io/enforce=restricted
```

La commande qui **pose** le label est la même, sans `--dry-run=server`. Ajoutez `pod-security.kubernetes.io/warn=<profil>` pour préparer l'étape suivante sans rien bloquer.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Warning: existing pods in namespace "campus-prod" violate the new PodSecurity enforce level "restricted:latest"
Warning: campus-backend-… (and 2 other pods): allowPrivilegeEscalation != false, unrestricted capabilities, runAsNonRoot != true, seccompProfile
namespace/campus-prod labeled (server dry run)
namespace/campus-prod labeled (server dry run)
namespace/monitoring labeled (server dry run)
```

</details>

<details class="tip" markdown>
<summary><strong>Facultatif : cloisonner aussi <code>monitoring</code></strong></summary>

Un Prometheus compromis voit tout le cluster : c'est une cible de choix. Écrivez `~/modele/netpol-monitoring.yaml` : refus par défaut, sortie DNS, et sortie du pod `prometheus` vers les seuls backends des deux environnements. Relancez ensuite l'auto-évaluation : le contrôle 14 doit rester vert.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Prometheus ne devrait lire que `/actuator/prometheus`, mais la politique lui ouvre tout le port 8080. Pourquoi une NetworkPolicy ne peut-elle pas faire mieux ? Que proposez-vous ?
2. Le développeur a tous les droits en recette : peut-il y supprimer vos NetworkPolicies ? La production reste-t-elle protégée ?

</div>

---

## Exercice 4 : Prouver que le modèle tient

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un modèle sans test est une intention. Un script relançable le transforme en contrôle permanent, à chaque changement.

</div>

### Étape 1 : Lancer l'auto-évaluation

**À faire :** lancez le script, lisez chaque `✘` et la cause affichée dessous (`→`), corrigez **un** fichier à la fois, réappliquez, recommencez.

**Terminal `lab`**

```bash
# Les 14 contrôles : RBAC (1 à 7), PSA (8), réseau (9 à 14)
bash ~/formation/ateliers/09-Modele-RBAC-NetPol-Entreprise/scripts/verifier-modele.sh
```

| Contrôles | Ce qu'ils prouvent |
| :--- | :--- |
| 1 à 7 | chaque persona peut faire son travail, **et** se voit refuser le reste (`kubectl auth can-i --as=…`) |
| 8 | les trois namespaces imposent un profil PSA |
| 9, 10, 11, 14 | les flux utiles passent : votre cloisonnement n'a rien cassé |
| 12 | un pod quelconque du namespace ne joint pas la base : le refus par défaut est en place |
| 13 | ni la recette ni la production n'atteignent l'autre |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
RBAC : qui a le droit de faire quoi
  ✔  1. Développeur : travaille librement en recette
  ✔  2. Développeur : lecture et logs en production, sans Secrets ni modification
  …
Réseau : qui parle à qui (compter 30 à 60 secondes)
  …
  ✔ 13. recette ↔ production : bloqué dans les deux sens
  ✔ 14. monitoring → backend:8080 (métriques) : ouvert

Score : 14/14
```

Avant tout travail, le même script affiche **5/14** : les contrôles 5, 9, 10, 11 et 14 passent sur un cluster sans aucune règle. Ce sont des témoins de non-régression, pas des protections.

</details>

<details class="tip" markdown>
<summary><strong>Indice : un contrôle réseau reste en échec</strong></summary>

* **Seul le 12 ou le 13 échoue :** quelque chose est trop ouvert. Le refus par défaut est-il là (`kubectl -n campus-prod get netpol`) ? Une politique a-t-elle un tiret de trop ?
* **Les 10 et 11 échouent ensemble :** souvent le DNS. La politique `sortie-dns` est-elle appliquée dans ce namespace ?
* **Une seule ligne `→`, pour un seul namespace :** vous avez corrigé le fichier sans le réappliquer dans les deux.
* Laissez 5 à 10 secondes entre l'application d'une politique et le test.

</details>

### Étape 2 : Terminer le livrable

**À faire :** complétez les §1, §5, §6 et §7 de `~/livrables/MODELE-RBAC-NETPOL.md`. Le §5 est celui que la direction lira : un choix discutable que vous assumez, un risque qui reste. Puis vérifiez qu'il ne reste pas de case vide.

**Terminal `lab`**

```bash
# Vos trois pièces : le livrable et les manifests
ls -l ~/livrables/MODELE-RBAC-NETPOL.md ~/modele/
# Lignes encore à compléter (points de suspension ou cellules vides)
grep -nE '…|\| \|' ~/livrables/MODELE-RBAC-NETPOL.md
```

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* **Le kubeconfig partagé :** `/etc/rancher/k3s/k3s.yaml` appartient au groupe `system:masters`, que RBAC **ne peut pas** limiter. Réservez-le au dépannage, et donnez à chacun son accès nominatif (atelier 06).
* **Le runner :** s'il utilise aujourd'hui ce kubeconfig, c'est la première chose à changer. Un ServiceAccount par environnement, et dans Bitbucket un **environnement de déploiement** par cible, avec ses propres variables sécurisées.
* **Le réseau :** les NetworkPolicies de k3s fonctionnent sans rien installer, sauf si le serveur a été lancé avec `--disable-network-policy`. Cherchez cette option dans `/etc/rancher/k3s/config.yaml` et dans le service systemd.
* **Un seul nœud, recette et production ensemble :** RBAC et réseau cloisonnent, mais le noyau, le disque et la mémoire restent communs. Les quotas limitent le risque ; deux clusters le suppriment.

</div>

---

## Restitution croisée (5 min)

**À faire :** échangez vos livrables. Chacun relit celui de l'autre pendant 2 minutes, puis pose **deux** questions de cette liste :

1. Je suis un attaquant dans le pod backend de **recette**. Jusqu'où puis-je aller ?
2. J'ai volé le jeton du runner de **production**. Quel est le pire que je puisse faire ?
3. Un nouveau service `campus-mail` arrive : quelles lignes de vos deux matrices changent ?
4. Quel droit avez-vous accordé « parce que c'était plus simple » ?

Notez dans le §5 la remarque la plus utile que vous avez reçue.

---

## À retenir

* Un modèle commence par une **matrice** (persona, namespace, verbes ; source, destination, port), pas par du YAML.
* Un rôle prédéfini accordé par **RoleBinding** couvre la plupart des besoins ; on écrit un rôle pour faire plus étroit. `edit` et `admin` lisent les Secrets, `view` non.
* Un programme a **son** identité, par environnement : le vol d'un jeton de recette ne donne rien en production.
* `patch` sur un Deployment est un droit puissant : il permet de changer l'image et de monter un Secret. La revue de code et l'admission le compensent.
* Réseau : refus par défaut, DNS, puis chaque flux utile. La séparation recette ↔ production découle du `podSelector` seul, limité à son namespace.
* Un modèle se **prouve**, par des refus autant que par des succès, et se reteste à chaque changement.

Le cluster sait maintenant qui a le droit d'agir et qui peut parler à qui. Mais les erreurs entrent toujours par les fichiers : un manifest, un chart ou un Terraform mal écrits ne sont découverts qu'au déploiement. L'atelier 10 les analyse **avant** qu'ils n'atteignent le cluster.

---

## Critères de Validation (Checklist)

- [ ] `~/livrables/MODELE-RBAC-NETPOL.md` contient les deux matrices complètes, les profils PSA justifiés et au moins un risque restant.
- [ ] `~/modele/rbac.yaml` et `~/modele/netpol-campus.yaml` s'appliquent sans erreur et ne contiennent plus de `???`.
- [ ] Aucune liaison n'utilise `cluster-admin`, aucun rôle écrit ne contient `*`.
- [ ] Le même `netpol-campus.yaml` est appliqué dans `campus-recette` et `campus-prod`.
- [ ] `verifier-modele.sh` affiche `Score : 14/14`, ou chaque `✘` restant est expliqué au §6 du livrable.
- [ ] Vous avez répondu à deux questions de votre pair.

---

## Nettoyage

**Terminal `lab`**

```bash
# Supprime les droits, y compris les objets de cluster qui ne sont dans aucun namespace
kubectl delete -f ~/modele/rbac.yaml --ignore-not-found
# Supprime les quatre namespaces (pods, ServiceAccounts et NetworkPolicies compris)
kubectl delete namespace campus-prod campus-recette monitoring personas
# Vérifie : plus aucun objet de cluster du modèle (aucune ligne attendue)
kubectl get clusterrole,clusterrolebinding | grep -E 'auditeur|audit-cluster|prometheus'
```

Gardez `~/livrables/` et `~/modele/` : ils servent à l'atelier 14.

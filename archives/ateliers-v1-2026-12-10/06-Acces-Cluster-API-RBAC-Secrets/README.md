# Atelier 06 : Protéger l'accès au cluster : API server, RBAC, ServiceAccounts et Secrets

### Objectifs Pédagogiques :
* **Localiser** l'API server de k3s, **vérifier** qu'il refuse les requêtes anonymes et **identifier** ce que contient le kubeconfig d'administration.
* **Exploiter** le jeton d'un ServiceAccount depuis un pod, puis **supprimer** le droit excessif qui le rendait dangereux (compte dédié, jeton non monté).
* **Écrire** un accès en lecture seule pour un développeur (Role, RoleBinding) et le **tester** avec un kubeconfig dédié.
* **Prouver** qu'un Secret est stocké en clair dans le datastore de k3s, **activer** le chiffrement au repos et **vérifier** le résultat.

> Programme Dawan CYB102776-F : Module 3 « Renforcer la sécurité d'un cluster Kubernetes » · Objectifs 1 et 2 · Durée : 70 min (hors passages facultatifs)

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 redéploie le Campus dans son état de départ (`ateliers/commun/campus-depart.yaml`).
* **Attention :** l'exercice 4 **redémarre k3s** et active le chiffrement des Secrets. Les pods continuent de tourner pendant le redémarrage ; seul `kubectl` est indisponible une trentaine de secondes. Le chiffrement reste activé à la fin de l'atelier : c'est le bon réglage.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **Terminal `lab`** ou **PC (PowerShell)**.

</div>

---

## Contexte Métier

Lundi matin, l'équipe de l'Université Horizon reçoit un message de son hébergeur : « une adresse IP inconnue a tenté 4 000 connexions sur le port 6443 de votre serveur cette nuit ». Les robots d'attaque, pilotés par IA, cherchent en continu des API Kubernetes exposées et des jetons qui traînent.

L'équipe se pose enfin les bonnes questions : qui peut parler à l'API du cluster ? Avec quelle identité ? Que peut faire un pod compromis avec le jeton qu'on lui a donné ? Et si quelqu'un copie le disque du serveur, que lit-il ?

```text
   Qui ?                        Comment ?                    Avec quels droits ?          Où sont les données ?
 ┌─────────────────┐        ┌──────────────────┐         ┌──────────────────┐        ┌────────────────────────┐
 │ Administrateur  │──cert─►│                  │         │                  │        │ Datastore k3s (SQLite) │
 │ Développeur     │─jeton─►│   API server     │──RBAC──►│ Role / Binding   │──────► │ state.db : Secrets     │
 │ Pod (backend)   │─jeton─►│   port 6443      │         │ ClusterRole...   │        │ en clair ? chiffrés ?  │
 │ Robot anonyme   │──────► │  (authentifie)   │         │  (autorise)      │        │                        │
 └─────────────────┘        └──────────────────┘         └──────────────────┘        └────────────────────────┘
     Exercice 1                  Exercice 1                Exercices 2 et 3               Exercice 4
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **Tout est donné** dans les exercices 1, 2 et 4 : lancez les commandes, puis lisez ce qu'elles affichent.
* Les passages marqués **facultatif** sortent des 70 minutes : gardez-les pour la fin.
* **C'est vous qui écrivez** dans l'exercice 3 : un squelette à trous (`???`) et une liste de consignes ; les encadrés **« Indice »** donnent une piste, jamais la réponse. Cherchez d'abord.
* Les encadrés **« Résultat attendu »** sont repliés : ouvrez-les **après** avoir lancé les commandes.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer le Campus

**À faire :** connectez-vous à `lab`, redéployez le Campus dans son état de départ et préparez le dossier de travail.

**PC (PowerShell)**

```powershell
# Ouvre un terminal sur la machine de lab
ssh lab
```

**Terminal `lab`**

```bash
# Se place dans le dossier de l'atelier
cd ~/formation/ateliers/06-Acces-Cluster-API-RBAC-Secrets
# Déploie (ou remet à l'état de départ) le Campus : namespace campus, base, backend, frontend
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Attend que les trois Deployments soient prêts (le backend met environ une minute)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s
# Crée le dossier de travail de l'atelier
mkdir -p ~/atelier06
```

Résultat attendu : `deployment.apps/campus-backend condition met` (et de même pour `campus-frontend` et `campus-postgres`).

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**Terminal `lab`**

```bash
# Supprime le binding de débogage s'il existe encore
kubectl delete clusterrolebinding debug-campus --ignore-not-found
# Supprime le namespace campus et tout ce qu'il contient (comptes de service et rôles compris)
kubectl delete namespace campus --ignore-not-found
# Supprime le dossier de travail
rm -rf ~/atelier06
```

Puis reprenez l'étape 0. Si vous aviez déjà activé le chiffrement (exercice 4), il le reste : `sudo k3s secrets-encrypt status` affiche `Enabled`. Faites alors l'exercice 4 à partir de l'étape 3 (vérification).

</details>

---

## Exercice 1 : Regarder l'API server comme un attaquant

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* L'API server est **la** porte d'entrée du cluster : tout passe par lui, `kubectl` comme les pods.
* Il **authentifie** chaque requête (qui êtes-vous ?) avant de l'**autoriser** (RBAC : en avez-vous le droit ?). Un anonyme doit être refusé.
* Le kubeconfig de k3s contient un **certificat client administrateur** : qui le copie possède le cluster.

</div>

### Étape 1 : Où écoute l'API server ?

**Terminal `lab`**

```bash
# Liste les ports TCP en écoute et le processus propriétaire (filtre sur l'API server et le kubelet)
sudo ss -tlnp | grep -E ':6443|:6444|:10250'
# Adresse de l'API server inscrite dans votre kubeconfig
kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}'; echo
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
LISTEN 0  4096   127.0.0.1:6444   0.0.0.0:*  users:(("k3s-server",pid=1234,fd=...))
LISTEN 0  4096           *:6443         *:*  users:(("k3s-server",pid=1234,fd=...))
LISTEN 0  4096           *:10250        *:*  users:(("k3s-server",pid=1234,fd=...))
https://127.0.0.1:6443
```

(colonnes abrégées ; l'ordre des lignes peut varier)

</details>

`*:6443` : l'API écoute sur **toutes les interfaces** ; seul le pare-feu la sépare d'Internet. `6444` (l'API server interne) est réservé à la machine, et `10250` est l'API du kubelet (journaux et `exec` des pods), elle aussi à ne jamais exposer.

### Étape 2 : Frapper à la porte sans s'identifier

**À faire :** envoyez une requête **anonyme** (sans certificat ni jeton) à l'API, comme le ferait un robot qui scanne Internet. `-k` ignore la vérification du certificat du serveur : le robot ne connaît pas votre autorité de certification.

**Terminal `lab`**

```bash
# Requête anonyme : liste des ressources de l'API
curl -sk https://127.0.0.1:6443/api; echo
# Le même appel, en n'affichant que le code HTTP
curl -sk -o /dev/null -w '%{http_code}\n' https://127.0.0.1:6443/api
# Le réglage d'authentification anonyme avec lequel k3s a lancé l'API server (lu dans son journal)
sudo journalctl -u k3s | grep -m1 -o 'anonymous-auth=[a-z]*'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
{"kind":"Status","apiVersion":"v1","metadata":{},"status":"Failure","message":"Unauthorized","reason":"Unauthorized","code":401}
401
anonymous-auth=false
```

Si la dernière commande n'affiche rien, le journal a été tourné depuis le démarrage : passez, le code `401` suffit.

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre 401 et 403</strong></p>

| Code | Signification | Quand ? |
| :--- | :--- | :--- |
| `401 Unauthorized` | « Je ne sais pas qui vous êtes » : **authentification** refusée | k3s lance l'API server avec `--anonymous-auth=false` : une requête sans identité est rejetée d'emblée |
| `403 Forbidden` | « Je sais qui vous êtes, mais vous n'avez pas le droit » : **autorisation** (RBAC) refusée | sur un cluster où l'accès anonyme est laissé actif (kubeadm par défaut), la requête devient l'utilisateur `system:anonymous`, puis RBAC refuse ; certaines routes (`/version`, `/healthz`) peuvent même répondre `200` |

Le format du `401` trahit déjà un Kubernetes ; une réponse `200` sur `/version` donne en plus sa **version exacte**, donc ses CVE. Mieux vaut que le robot n'atteigne pas le port du tout.

</div>

### Étape 3 : Lire le kubeconfig d'administration

Votre `~/.kube/config` est une copie de `/etc/rancher/k3s/k3s.yaml`. L'identité qu'il porte est un **certificat client** : décodez-le.

**Terminal `lab`**

```bash
# Extrait le certificat client du kubeconfig, le décode (base64) et affiche son sujet, son émetteur et sa date de fin
kubectl config view --raw -o jsonpath='{.users[0].user.client-certificate-data}' | base64 -d \
  | openssl x509 -noout -subject -issuer -enddate
# Droits des fichiers kubeconfig
ls -l ~/.kube/config /etc/rancher/k3s/k3s.yaml
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
subject=O = system:masters, CN = system:admin
issuer=CN = k3s-client-ca@1765370000
notAfter=Dec 10 09:12:00 2027 GMT
-rw------- 1 ubuntu ubuntu 2957 Dec 10 09:12 /home/ubuntu/.kube/config
-rw------- 1 root   root   2957 Dec 10 09:12 /etc/rancher/k3s/k3s.yaml
```

(dates et tailles différentes chez vous)

</details>

| Champ | Valeur | Ce que Kubernetes en fait |
| :--- | :--- | :--- |
| `CN` (Common Name) | `system:admin` | le **nom d'utilisateur** |
| `O` (Organization) | `system:masters` | le **groupe** : ce groupe a tous les droits, **sans passer par RBAC**, et aucun binding ne peut le lui retirer |
| `notAfter` | dans un an | Kubernetes ne sait pas **révoquer** un certificat client : volé, il reste valable jusqu'à cette date (ou jusqu'au changement de l'autorité de certification) |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un collègue vous envoie son kubeconfig k3s par messagerie « pour que vous puissiez dépanner ». Qu'a-t-il partagé exactement, et pour combien de temps ?
2. Beaucoup de tutoriels k3s conseillent `write-kubeconfig-mode: "644"` « pour ne plus taper sudo ». Quelle conséquence sur une machine où d'autres comptes (un runner CI, un utilisateur de supervision) ont un shell ?
3. Le port 6443 écoute sur toutes les interfaces. Qu'est-ce qui empêche, ici, un robot d'Internet de l'atteindre ? (L'étape 4, facultative, le vérifie.)

</div>

<details class="tip" markdown>
<summary><strong>Étape 4 (facultative, 3 min) : vérifier depuis votre PC</strong></summary>

**PC (PowerShell)**

```powershell
# Port SSH, ouvert à votre IP : TcpTestSucceeded attendu à True
Test-NetConnection -ComputerName <IP_DE_VOTRE_VM> -Port 22
# Port de l'API Kubernetes : False attendu, après une vingtaine de secondes (le security group jette les paquets)
Test-NetConnection -ComputerName <IP_DE_VOTRE_VM> -Port 6443
```

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

| Protection | Où et comment |
| :--- | :--- |
| Pas d'API sur Internet | pare-feu ou security group : 6443 ouvert seulement au réseau d'administration (VPN, bastion). Pour administrer depuis un poste : tunnel SSH `ssh -L 6443:127.0.0.1:6443 serveur`, puis `server: https://127.0.0.1:6443` dans le kubeconfig |
| Kubeconfig lisible par root seul | ne posez pas `write-kubeconfig-mode: "644"` dans `/etc/rancher/k3s/config.yaml` ; vérifiez avec `ls -l /etc/rancher/k3s/k3s.yaml` (attendu : `-rw-------`) |
| Certificat de l'API au bon nom | `tls-san: ["k3s.mondomaine.fr"]` ajoute ce nom au certificat de l'API : on peut alors l'appeler par ce nom **sans** `insecure-skip-tls-verify: true` (option qui ouvre la porte à l'interception) |
| Pas de kubeconfig admin dans la CI | le runner Bitbucket reçoit son **propre** compte de service, limité à son namespace (atelier 12), jamais une copie de `k3s.yaml` |
| Jeton de jonction | `/var/lib/rancher/k3s/server/token` permet d'ajouter un nœud au cluster : à protéger comme le kubeconfig |

</div>

---

## Exercice 2 : Le jeton du pod et le binding de débogage oublié

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Chaque pod reçoit par défaut le **jeton** du ServiceAccount `default` de son namespace : quiconque prend la main sur le pod (faille applicative) récupère ce jeton.
* Le jeton seul ne vaut que **les droits RBAC** de son compte. Le danger vient du binding trop large ajouté « juste pour tester ».
* Remédiation : un compte **dédié** par application, **aucun** jeton monté si l'application n'appelle pas l'API, et des droits minimaux sinon.

</div>

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Démonstration d'attaque (cluster de lab uniquement)</strong></p>

Vous jouez l'attaquant qui a obtenu un shell dans le backend du Campus (par exemple par une faille d'une bibliothèque Java). `kubectl exec` simule ce shell.

</div>

### Étape 1 : Voler le jeton et appeler l'API

**Terminal `lab`**

```bash
# Contenu du dossier monté automatiquement dans chaque pod : jeton, autorité de certification, namespace
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
# Depuis le pod, avec le jeton volé : tente de lister les Secrets du namespace système kube-system
kubectl exec -n campus deploy/campus-backend -- sh -c '
  SA=/var/run/secrets/kubernetes.io/serviceaccount
  curl -s --cacert $SA/ca.crt -H "Authorization: Bearer $(cat $SA/token)" \
    https://kubernetes.default.svc/api/v1/namespaces/kube-system/secrets'
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `/var/run/secrets/kubernetes.io/serviceaccount/token` | le jeton (JWT) du ServiceAccount du pod, monté **sans que personne ne l'ait demandé** |
| `https://kubernetes.default.svc` | l'adresse de l'API server **vue depuis un pod** (Service `kubernetes` du namespace `default`) |
| `-H "Authorization: Bearer …"` | présente le jeton comme identité |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
ca.crt
namespace
token
{
  "kind": "Status",
  ...
  "message": "secrets is forbidden: User \"system:serviceaccount:campus:default\" cannot list resource \"secrets\" in API group \"\" in the namespace \"kube-system\"",
  "reason": "Forbidden",
  "code": 403
}
```

</details>

Le jeton est **valide** (le code est `403`, pas `401` : l'API sait qui vous êtes), mais le compte `default` n'a aucun droit. Pour l'instant.

### Étape 2 : Le binding de débogage oublié

Il y a trois mois, le backend devait lire une ConfigMap ; ça ne marchait pas. Quelqu'un a trouvé sur un forum la commande qui « règle tout », l'a lancée, et l'a oubliée. Erreur très fréquente dans les équipes autoformées.

**Terminal `lab`**

```bash
# VOLONTAIREMENT NON SÉCURISÉ — démonstration : donne cluster-admin au compte default du namespace campus
kubectl create clusterrolebinding debug-campus --clusterrole=cluster-admin --serviceaccount=campus:default
# Rejoue exactement la même attaque ; jq (sur lab) n'affiche que les noms des Secrets
kubectl exec -n campus deploy/campus-backend -- sh -c '
  SA=/var/run/secrets/kubernetes.io/serviceaccount
  curl -s --cacert $SA/ca.crt -H "Authorization: Bearer $(cat $SA/token)" \
    https://kubernetes.default.svc/api/v1/namespaces/kube-system/secrets' | jq -r '.items[].metadata.name'
# Lit le Secret k3s-serving : quelles clés contient-il ?
kubectl exec -n campus deploy/campus-backend -- sh -c '
  SA=/var/run/secrets/kubernetes.io/serviceaccount
  curl -s --cacert $SA/ca.crt -H "Authorization: Bearer $(cat $SA/token)" \
    https://kubernetes.default.svc/api/v1/namespaces/kube-system/secrets/k3s-serving' | jq '.data | keys'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
chart-values-traefik
chart-values-traefik-crd
k3s-serving
lab.node-password.k3s
sh.helm.release.v1.traefik-crd.v1
sh.helm.release.v1.traefik.v1
[
  "tls.crt",
  "tls.key"
]
```

(liste proche de celle-ci selon la version de k3s)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qu'a changé la commande `kubectl create clusterrolebinding` ? Le jeton, lui, a-t-il changé ?
2. `k3s-serving` contient `tls.key` : la clé privée du certificat de l'API server. Qu'est-ce qu'un attaquant peut en faire ?
3. Avec `cluster-admin`, quelle action « suivante » l'attaquant pourrait-il tenter pour devenir root sur le nœud ? (Vous la verrez à l'atelier 07.)

</div>

### Étape 3 : Détecter

**À faire :** posez la question à RBAC, sans passer par le pod : `--as` permet à un administrateur de se faire passer pour une autre identité.

**Terminal `lab`**

```bash
# Le compte default de campus peut-il lire les Secrets de kube-system ?
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default
# Liste tous ses droits dans le namespace campus (les 3 premières lignes suffisent)
kubectl auth can-i --list -n campus --as=system:serviceaccount:campus:default | head -3
# Liste les ClusterRoleBindings qui donnent cluster-admin, avec leurs bénéficiaires
kubectl get clusterrolebindings -o wide | grep -w cluster-admin
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
yes
Resources   Non-Resource URLs   Resource Names   Verbs
*.*         []                  []               [*]
            [*]                 []               [*]
cluster-admin                  ClusterRole/cluster-admin  ...  system:masters
debug-campus                   ClusterRole/cluster-admin  ...                  campus/default
helm-kube-system-traefik       ClusterRole/cluster-admin  ...                  kube-system/helm-traefik
helm-kube-system-traefik-crd   ClusterRole/cluster-admin  ...                  kube-system/helm-traefik-crd
```

(colonnes abrégées)

</details>

`*.*` et `[*]` : toutes les ressources, tous les verbes. `debug-campus` est l'intrus ; les bindings `helm-kube-system-*` sont ceux du contrôleur Helm intégré à k3s (à connaître : ce sont aussi des comptes très puissants).

### Étape 4 : Remédier

**À faire :** supprimez le binding, créez un compte dédié au backend sans jeton monté, faites-le utiliser par le Deployment, et coupez aussi le montage automatique pour le compte `default`.

**Terminal `lab`**

```bash
# 1. Supprime le binding de débogage
kubectl delete clusterrolebinding debug-campus
# 2. Crée le ServiceAccount campus-backend (automountServiceAccountToken: false, aucun droit)
kubectl apply -f manifests/sa-campus-backend.yaml
# 3. Le backend utilise ce compte, et aucun jeton n'est monté dans ses pods
kubectl patch deployment campus-backend -n campus --type merge \
  -p '{"spec":{"template":{"spec":{"serviceAccountName":"campus-backend","automountServiceAccountToken":false}}}}'
# 4. Plus de jeton automatique non plus pour les pods qui utiliseraient encore le compte default
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken":false}'
# Attend le remplacement du pod backend
kubectl rollout status deployment/campus-backend -n campus --timeout=180s
```

| Mesure | Risque évité |
| :--- | :--- |
| Suppression du ClusterRoleBinding | le jeton d'un pod applicatif ne vaut plus « administrateur du cluster » |
| ServiceAccount **dédié** `campus-backend` | un droit donné un jour au backend ne profite pas à tous les pods du namespace (qui partagent `default`) |
| `automountServiceAccountToken: false` | pas de jeton dans le pod = rien à voler, même si un droit est ajouté par erreur plus tard |
| Role minimal (si l'application appelait l'API) | par exemple `get` sur **une** ConfigMap nommée (`resourceNames`), dans **un** namespace, avec un `RoleBinding` : jamais `cluster-admin` |

### Étape 5 : Vérifier

**Terminal `lab`**

```bash
# Plus de jeton dans le pod : le dossier n'existe plus
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
# Le compte default ne lit plus les Secrets de kube-system
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default
# Le compte campus-backend ne peut rien faire sur les ressources du namespace
kubectl auth can-i --list -n campus --as=system:serviceaccount:campus:campus-backend
# Le Campus répond toujours (API du backend, à travers le frontend)
curl -s http://localhost:30080/api/departments | head -c 150; echo
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
ls: cannot access '/var/run/secrets/kubernetes.io/serviceaccount': No such file or directory
command terminated with exit code 2
no
Resources                                       Non-Resource URLs   Resource Names   Verbs
selfsubjectreviews.authentication.k8s.io        []                  []               [create]
selfsubjectaccessreviews.authorization.k8s.io   []                  []               [create]
selfsubjectrulesreviews.authorization.k8s.io    []                  []               [create]
                                                [/api/*]            []               [get]
...
[{"id":2,"code":"PLAT","name":"Equipe plateforme OKD",...
```

Seuls restent les droits de base donnés à toute identité authentifiée (se décrire, lire la liste des API) : aucune ressource du namespace.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi avoir fait les **deux** : supprimer le binding **et** ne plus monter le jeton ? Une seule mesure ne suffisait-elle pas ?
2. *(Facultatif)* Dans votre cluster k3s, combien d'applications utilisent le compte `default` de leur namespace ? Comment le savoir en une commande ? (Indice : `kubectl get pods -A -o custom-columns=…`.)

</div>

---

## Exercice 3 : Un accès en lecture seule pour un développeur

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* RBAC répond à « **qui** peut faire **quoi** sur **quelles ressources**, **où** » avec trois objets : l'identité, le rôle (les droits), la liaison.
* **Role + RoleBinding** = un seul namespace ; **ClusterRole + ClusterRoleBinding** = tout le cluster. On part toujours du plus étroit.
* Lire un Secret, c'est lire son contenu : un accès « en lecture » ne doit pas inclure les Secrets.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre les objets RBAC</strong></p>

| Objet | Rôle | Portée |
| :--- | :--- | :--- |
| `ServiceAccount` / utilisateur (certificat) / groupe | **Qui** | un ServiceAccount vit dans un namespace |
| `Role` | **Quoi** : une liste de règles (groupe d'API, ressources, verbes) | **un** namespace |
| `ClusterRole` | **Quoi**, pour des ressources du cluster entier (nœuds, namespaces) ou réutilisable partout | tout le cluster |
| `RoleBinding` | **Qui** reçoit un Role (ou un ClusterRole) **dans ce namespace** | un namespace |
| `ClusterRoleBinding` | **Qui** reçoit un ClusterRole **partout** | tout le cluster : le plus dangereux |

Les verbes de lecture sont `get` (un objet), `list` (tous) et `watch` (suivre les changements). Les droits ne font que **s'additionner** : il n'existe pas de règle « interdire ».

**À proscrire :** `resources: ["*"]` ou `verbs: ["*"]` (le rôle s'élargit tout seul à chaque nouvelle ressource), ainsi que les verbes et ressources qui permettent de s'octroyer plus de droits : `escalate`, `bind`, `impersonate`, `pods/exec`, `create` sur `pods` (un pod peut monter n'importe quel Secret du namespace).

</div>

### Étape 1 : Écrire le rôle et la liaison

**À faire :** copiez le squelette dans votre dossier de travail, ouvrez-le (`micro ~/atelier06/rbac-dev-lecteur.yaml`) et remplacez chaque `???`.

**Terminal `lab`**

```bash
# Copie le squelette à trous dans le dossier de travail
cp starter/rbac-dev-lecteur.yaml ~/atelier06/
```

Spécifications :

* Le compte `dev-lecteur` (déjà écrit) appartient au namespace `campus`.
* Il peut **consulter** (`get`, `list`, `watch`) dans `campus` : les pods, leurs journaux (sous-ressource `pods/log`), les services, les configmaps et les événements (`events`) ; ainsi que les deployments et les replicasets.
* Il ne peut **rien** modifier, ni lire les Secrets, ni entrer dans un pod (`exec`).
* Ses droits s'arrêtent au namespace `campus`.
* Aucun `*` dans le fichier.

<details class="tip" markdown>
<summary><strong>Indice : quel « kind » pour le rôle et la liaison ?</strong></summary>

Relisez le tableau « Comprendre les objets RBAC » : la consigne dit « ses droits s'arrêtent au namespace ». Le `roleRef` d'une liaison désigne le rôle par son `kind` et son `name` (celui de `metadata.name`).

</details>

<details class="tip" markdown>
<summary><strong>Indice : le groupe d'API des Deployments</strong></summary>

`kubectl api-resources | grep -E 'deployments|replicasets'` : la colonne `APIVERSION` donne `groupe/version`. Dans `apiGroups`, on n'écrit que le groupe, sans la version.

</details>

**À faire :** vérifiez votre fichier sans rien créer, puis appliquez-le et interrogez RBAC.

**Terminal `lab`**

```bash
# Validation par l'API server, sans rien créer
kubectl apply --dry-run=server -f ~/atelier06/rbac-dev-lecteur.yaml
# Création
kubectl apply -f ~/atelier06/rbac-dev-lecteur.yaml
# Quatre questions à RBAC, au nom de dev-lecteur
kubectl auth can-i list pods        -n campus      --as=system:serviceaccount:campus:dev-lecteur
kubectl auth can-i get secrets      -n campus      --as=system:serviceaccount:campus:dev-lecteur
kubectl auth can-i delete pods      -n campus      --as=system:serviceaccount:campus:dev-lecteur
kubectl auth can-i list pods        -n kube-system --as=system:serviceaccount:campus:dev-lecteur
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
serviceaccount/dev-lecteur created (server dry run)
role.rbac.authorization.k8s.io/lecture-seule created (server dry run)
rolebinding.rbac.authorization.k8s.io/dev-lecteur-lecture-seule created (server dry run)
...
yes
no
no
no
```

</details>

Toujours bloqué après les indices ? Le fichier complet est donné en fin d'atelier : « Annexe : `rbac-dev-lecteur.yaml` complet, en cas de blocage ».

### Étape 2 : Remettre un kubeconfig au développeur

k3s n'a pas d'annuaire d'utilisateurs. Le plus simple est de donner au développeur un **jeton à durée limitée** de son ServiceAccount, dans un kubeconfig qui lui est propre.

**Terminal `lab`**

```bash
# Fichier kubeconfig du développeur (créé vide, lisible par vous seul)
export KCFG=~/atelier06/dev-lecteur.kubeconfig
install -m 600 /dev/null $KCFG
# Adresse de l'API et autorité de certification du cluster, reprises de votre kubeconfig
SERVER=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
kubectl config view --raw --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > ~/atelier06/ca.crt
# Jeton du compte dev-lecteur, valable 2 heures
TOKEN=$(kubectl create token dev-lecteur -n campus --duration=2h)
# Assemble le kubeconfig : cluster, identité, contexte (namespace campus par défaut)
kubectl --kubeconfig $KCFG config set-cluster lab --server=$SERVER --certificate-authority=$HOME/atelier06/ca.crt --embed-certs=true
kubectl --kubeconfig $KCFG config set-credentials dev-lecteur --token=$TOKEN
kubectl --kubeconfig $KCFG config set-context dev --cluster=lab --user=dev-lecteur --namespace=campus
kubectl --kubeconfig $KCFG config use-context dev
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `kubectl create token … --duration=2h` | demande à l'API un jeton **signé et daté** pour ce compte : il expire seul, rien n'est stocké dans un Secret |
| `--embed-certs=true` | copie le certificat de l'autorité **dans** le kubeconfig : le développeur vérifie qu'il parle au bon serveur (pas de `insecure-skip-tls-verify`) |
| `--namespace=campus` | namespace par défaut du contexte : le développeur n'a pas à taper `-n campus` |

**À faire :** jouez le développeur : chaque commande utilise **son** kubeconfig.

**Terminal `lab`**

```bash
# Qui suis-je pour l'API ?
kubectl --kubeconfig $KCFG auth whoami
# Lire les pods de campus : autorisé
kubectl --kubeconfig $KCFG get pods
# Lire les Secrets : refusé
kubectl --kubeconfig $KCFG get secrets
# Supprimer un pod : refusé
kubectl --kubeconfig $KCFG delete pod -l app.kubernetes.io/name=campus-frontend
# Entrer dans le backend : refusé
kubectl --kubeconfig $KCFG exec deploy/campus-backend -- id
# Lire un autre namespace : refusé
kubectl --kubeconfig $KCFG get pods -n kube-system
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
ATTRIBUTE                                           VALUE
Username                                            system:serviceaccount:campus:dev-lecteur
...
NAME                               READY   STATUS    RESTARTS   AGE
campus-backend-...                 1/1     Running   0          12m
campus-frontend-...                1/1     Running   0          40m
campus-postgres-...                1/1     Running   0          40m
Error from server (Forbidden): secrets is forbidden: User "system:serviceaccount:campus:dev-lecteur" cannot list resource "secrets" ...
Error from server (Forbidden): pods "campus-frontend-..." is forbidden: ... cannot delete resource "pods" ...
Error from server (Forbidden): pods "campus-backend-..." is forbidden: ... cannot create resource "pods/exec" ...
Error from server (Forbidden): pods is forbidden: ... cannot list resource "pods" ... in the namespace "kube-system"
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi `kubectl exec` est-il refusé alors que vous avez donné `get` sur les pods ? Quel verbe, sur quelle ressource, faudrait-il ?
2. Le développeur perd son PC dans le train avec ce kubeconfig. Que risquez-vous, et pendant combien de temps ? Comment couper l'accès **tout de suite** ?
3. Un collègue propose `kind: ClusterRole` + `ClusterRoleBinding` « pour ne pas avoir à le refaire dans chaque namespace ». Qu'obtiendrait alors le développeur ? Quelle combinaison donnerait le même rôle réutilisable, mais limité à `campus` ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin (facultatif) : un vrai utilisateur</strong></summary>

* **Certificat client** à son nom (`/CN=prenom.nom/O=campus-devs`), signé par l'API `CertificateSigningRequest` ; le `RoleBinding` cible alors le groupe `campus-devs` (`kind: Group`). Limite : un certificat ne se révoque pas.
* **OIDC** (Keycloak, Entra ID, Google) branché sur l'API server : jetons courts et comptes coupés à un seul endroit. C'est la cible en production.

</details>

---

## Exercice 4 : Les Secrets au repos

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un Secret Kubernetes n'est qu'**encodé** en base64 : qui a le droit de le lire le lit en clair.
* Sur disque, dans le datastore de k3s (SQLite par défaut, etcd en multi-serveurs), il est **en clair** tant que le chiffrement au repos n'est pas activé.
* Le chiffrement protège les **copies** du datastore (sauvegarde, snapshot de disque) ; il ne protège pas contre un root sur le nœud, qui a aussi la clé.

</div>

### Étape 1 : Prouver que le Secret est en clair

**Terminal `lab`**

```bash
# Ce que voit quiconque a le droit « get secrets » : du base64, décodé en une commande
kubectl get secret campus-postgres-secret -n campus -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d; echo
# Ce que voit quiconque lit le disque du serveur : le Secret tel que stocké dans la base SQLite de k3s
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
```

| Élément du script | Ce qu'il fait |
| :--- | :--- |
| `/var/lib/rancher/k3s/server/db/state.db` | le datastore de k3s : tout l'état du cluster, dans un fichier SQLite |
| `SELECT hex(value) FROM kine WHERE name='/registry/secrets/campus/campus-postgres-secret' ORDER BY id DESC LIMIT 1` | `kine` est la table où k3s range chaque objet, **une ligne par révision** ; on lit la plus récente |
| `python3 …` | affiche le début de la valeur et les textes lisibles qu'elle contient |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
campus_secure_password
Début de la valeur : b'k8s\x00\n\x0c\n\x02v1\x12\x06Secret\x12\xc4\x02\n\xc1\x01\n\x16campus-pos'
Textes lisibles     : ['Secret', 'campus-postgres-secret', 'campus', ..., 'POSTGRES_PASSWORD', 'campus_secure_password', ...]
```

</details>

Le mot de passe est lisible **sans passer par l'API**, donc sans authentification ni RBAC : il suffit d'une copie de `state.db` (sauvegarde oubliée sur un partage, snapshot de disque, ancien serveur revendu).

### Étape 2 : Activer le chiffrement des Secrets dans k3s

**À faire :** ajoutez `secrets-encryption: true` à la configuration de k3s (sans écraser les réglages existants), puis redémarrez k3s.

**Terminal `lab`**

```bash
# État actuel du chiffrement
sudo k3s secrets-encrypt status
# Ajoute le réglage à la fin de config.yaml, seulement s'il n'y est pas déjà (le fichier est créé s'il n'existe pas)
sudo grep -qs '^secrets-encryption:' /etc/rancher/k3s/config.yaml || echo 'secrets-encryption: true' | sudo tee -a /etc/rancher/k3s/config.yaml
# Redémarre k3s (les pods continuent de tourner)
sudo systemctl restart k3s
# Attend que l'API réponde de nouveau
until kubectl get nodes >/dev/null 2>&1; do sleep 3; done; kubectl get nodes
# Nouvel état du chiffrement
sudo k3s secrets-encrypt status
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Avant :

```text
Encryption Status: Disabled, no configuration file found
```

Après :

```text
Encryption Status: Enabled
Current Rotation Stage: start
Server Encryption Hashes: All hashes match

Active  Key Type  Name
------  --------  ----
 *      AES-CBC   aescbckey
```

</details>

Au démarrage, k3s a généré une clé AES et écrit le fichier de configuration du chiffrement de l'API server. Mais il ne chiffre que ce qui est **écrit** à partir de maintenant : relancez le script de l'étape 1, le Secret existant est toujours en clair.

### Étape 3 : Rechiffrer les Secrets existants et reprouver

**À faire :** réécrivez tous les Secrets du cluster à l'identique : chaque réécriture passe par l'API server, qui les chiffre.

**Terminal `lab`**

```bash
# Relit tous les Secrets et les réécrit tels quels : l'API server les enregistre chiffrés
kubectl get secrets -A -o json | kubectl replace -f - > /dev/null && echo "Secrets réécrits"
# Relit le Secret du Campus dans la base SQLite
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
# Par l'API, rien ne change pour les applications autorisées
kubectl get secret campus-postgres-secret -n campus -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d; echo
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Secrets réécrits
Début de la valeur : b'k8s:enc:aescbc:v1:aescbckey:\x8f\x1a...'
Textes lisibles     : ['k8s:enc:aescbc:v1:aescbckey:']
campus_secure_password
```

`k8s:enc:aescbc:v1:aescbckey:` signifie : chiffré (`enc`) par le fournisseur `aescbc`, avec la clé nommée `aescbckey`. La suite est illisible.

</details>

Si `kubectl replace` signale un `Conflict`, un contrôleur a modifié un Secret entre la lecture et l'écriture : relancez la commande.

**À faire :** regardez où est la clé, et ce qui reste dans la base (la dernière commande est facultative).

**Terminal `lab`**

```bash
# Le fichier qui contient la clé de chiffrement (lisible par root seul)
sudo ls -l /var/lib/rancher/k3s/server/cred/encryption-config.json
# Le nom du fournisseur et de la clé (la clé elle-même n'est pas affichée)
sudo jq -r '.resources[0].providers[0] | keys[0] + " / " + (.aescbc.keys[0].name // "?")' /var/lib/rancher/k3s/server/cred/encryption-config.json
# Toutes les révisions du Secret encore présentes dans la base : 1 = en clair, 0 = chiffrée
sudo sqlite3 /var/lib/rancher/k3s/server/db/state.db \
  "SELECT id, instr(value, CAST('campus_secure_password' AS BLOB)) > 0 AS en_clair FROM kine WHERE name='/registry/secrets/campus/campus-postgres-secret' ORDER BY id;"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
-rw------- 1 root root 241 Dec 10 10:05 /var/lib/rancher/k3s/server/cred/encryption-config.json
aescbc / aescbckey
1873|1
2410|0
```

(numéros différents chez vous ; une ligne en clair peut subsister tant que k3s n'a pas compacté les anciennes révisions)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La clé de chiffrement est sur le **même disque** que la base. Contre quoi le chiffrement protège-t-il alors ? Contre quoi ne protège-t-il pas ?
2. Une ancienne révision en clair peut rester dans `state.db` (et dans toutes les sauvegardes déjà faites). Que faut-il faire du mot de passe PostgreSQL après avoir activé le chiffrement ?
3. Le chiffrement au repos protège-t-il le Secret contre le développeur qui a `get secrets`, ou contre le pod qui le reçoit en variable d'environnement ? Qu'est-ce qui protège alors ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : sortir les secrets du cluster</strong></summary>

* **HashiCorp Vault** (ou un gestionnaire cloud : AWS Secrets Manager, Azure Key Vault) garde les secrets **hors** du cluster, avec journal d'accès, rotation et secrets dynamiques (un mot de passe PostgreSQL créé pour une heure).
* **External Secrets Operator** recopie ces secrets dans des Secrets Kubernetes à partir d'un gestionnaire externe : les manifests ne contiennent plus que des références.
* **Sealed Secrets** chiffre un Secret avec la clé publique du cluster : la version chiffrée peut être versionnée dans Git (et passer dans Bitbucket) sans risque ; seul le contrôleur du cluster la déchiffre.
* **KMS** : l'API server peut confier la clé de chiffrement à un service externe (AWS KMS, Vault Transit) au lieu d'un fichier sur le disque.
* La rotation de la clé k3s se fait avec `sudo k3s secrets-encrypt rotate-keys` (lisez la documentation k3s de votre version avant : une rotation interrompue peut rendre les Secrets illisibles).

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

Sur votre serveur k3s de production, trois vérifications de deux minutes :

```bash
# Le chiffrement des Secrets est-il actif ?
sudo k3s secrets-encrypt status
# Qui a cluster-admin ? (cherchez les comptes applicatifs et les bindings « debug », « test », « tmp »)
kubectl get clusterrolebindings -o wide | grep -w cluster-admin
# Quels pods reçoivent encore un jeton d'API sans en avoir besoin ? (colonne vide = jeton monté par défaut)
kubectl get pods -A -o custom-columns=NS:.metadata.namespace,POD:.metadata.name,SA:.spec.serviceAccountName,AUTOMOUNT:.spec.automountServiceAccountToken
```

* Activez le chiffrement **avant** de créer les Secrets de production si vous montez un nouveau cluster (`secrets-encryption: true` dans `/etc/rancher/k3s/config.yaml` dès l'installation) ; sur un cluster existant, faites comme ici, puis **changez** les mots de passe.
* Les sauvegardes de `/var/lib/rancher/k3s/server/` contiennent **aussi** `cred/encryption-config.json` : stockez la clé à part, sinon la sauvegarde contient le coffre et sa clé.
* Les variables sécurisées de Bitbucket Pipelines (« Secured ») suivent la même logique : masquées dans les journaux, mais en clair pour toute étape du pipeline qui les lit.

</div>

---

## À retenir

* L'API server (port 6443) est la porte unique du cluster : jamais exposée à Internet, elle **authentifie** (401 si anonyme) puis **autorise** (403 si RBAC refuse).
* Le kubeconfig k3s porte un certificat `O=system:masters` : un accès total, irrévocable jusqu'à son expiration. Il reste en mode `600`, sur le serveur.
* Un pod reçoit par défaut un jeton d'API : compte **dédié**, `automountServiceAccountToken: false`, et **aucun** binding `cluster-admin` sur un compte applicatif.
* RBAC au moindre privilège : `Role` + `RoleBinding` dans un namespace, verbes explicites, pas de `*`, pas de Secrets ni de `pods/exec` pour un accès « lecture ».
* Les Secrets sont en clair dans le datastore tant que `secrets-encryption` n'est pas activé ; activer ne rechiffre pas l'existant (réécrire les Secrets), et la clé sur le même disque ne protège pas d'un root.

L'accès à l'API est maîtrisé, mais un pod reste libre de tout : tourner en root, demander `privileged`, monter le disque du nœud, et parler à n'importe quel autre pod. L'atelier 07 ferme ces deux portes : Pod Security Admission et NetworkPolicies.

---

## Critères de Validation (Checklist)

- [ ] `curl -sk https://127.0.0.1:6443/api` renvoie `401` et vous savez expliquer la différence avec `403`.
- [ ] Vous avez lu le sujet du certificat du kubeconfig (`O = system:masters, CN = system:admin`).
- [ ] `kubectl get clusterrolebinding debug-campus` répond `NotFound`.
- [ ] `kubectl get deploy campus-backend -n campus -o jsonpath='{.spec.template.spec.serviceAccountName}'` affiche `campus-backend`, et le pod backend ne contient plus de jeton.
- [ ] `kubectl --kubeconfig ~/atelier06/dev-lecteur.kubeconfig get pods` fonctionne ; `get secrets` et `delete pod` sont refusés.
- [ ] `sudo k3s secrets-encrypt status` affiche `Encryption Status: Enabled`.
- [ ] `sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret` montre une valeur commençant par `k8s:enc:aescbc:v1:`.

---

## Nettoyage

Le chiffrement des Secrets reste activé (bon réglage, attendu par les ateliers suivants). Supprimez le reste :

**Terminal `lab`**

```bash
# Supprime le Campus et ce que l'atelier y a créé (dev-lecteur, son rôle, campus-backend)
kubectl delete namespace campus
# Supprime le kubeconfig du développeur, son jeton et le certificat copié
rm -rf ~/atelier06
```

---

## Annexe : `rbac-dev-lecteur.yaml` complet, en cas de blocage

À n'utiliser que si vous restez bloqué à l'exercice 3, étape 1, après les indices. Remplacez le contenu de `~/atelier06/rbac-dev-lecteur.yaml` par ce fichier, puis reprenez à la vérification (`--dry-run=server`).

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: dev-lecteur
  namespace: campus
automountServiceAccountToken: false
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-seule
  namespace: campus
rules:
  - apiGroups: [""]
    resources: ["pods", "pods/log", "services", "configmaps", "events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]
---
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

Comparez avec votre version : les erreurs fréquentes sont `apiGroups: ["apps/v1"]` (la version n'a rien à faire là) et un `roleRef.kind` qui ne correspond pas au `kind` du rôle.

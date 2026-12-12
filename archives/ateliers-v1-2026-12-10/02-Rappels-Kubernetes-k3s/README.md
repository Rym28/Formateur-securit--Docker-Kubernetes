# Atelier 02 : Rappels Kubernetes par la pratique sur k3s

### Objectifs Pédagogiques :
* **Situer** chaque composant d'un cluster Kubernetes (API server, etcd, scheduler, controller-manager, kubelet, kube-proxy, runtime) et **repérer** ce que k3s regroupe, remplace ou ajoute, fichier par fichier.
* **Suivre** une requête à travers les objets du Campus : Ingress, Services, endpoints, DNS, labels et selectors, ConfigMap et Secret.
* **Diagnostiquer** et **piloter** une application avec `kubectl` : `logs`, `exec`, `describe`, événements, `scale`, `rollout`, `rollout undo`.
* **Écrire** un Service à partir d'un squelette et le joindre par son nom DNS.
* **Installer**, mettre à jour et revenir en arrière avec **Helm**, et **repérer** ce qu'un chart et un kubeconfig révèlent d'un point de vue sécurité.

> Programme Dawan CYB102776-F : rappels préalables aux Modules 3 « Renforcer la sécurité d'un cluster Kubernetes » et 4 « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · Objectif 1 · Durée : 60 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 (re)déploie le Campus dans le namespace `campus` à partir de `~/formation/ateliers/commun/campus-depart.yaml` et supprime les restes d'un essai précédent.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **PC (PowerShell)** ou **Terminal `lab`**.
* Cet atelier est un **rappel** : il ne corrige encore rien. Chaque fois que vous croisez un réglage dangereux, notez-le : l'[Atelier 03](../03-Analyser-Risques-Architecture/README.md) vous demandera de le prouver et de le classer.

</div>

---

## Contexte Métier

L'équipe de développement de l'Université Horizon s'est formée seule. Elle fait tourner le Campus Summer Portal sur **son propre cluster k3s** et le livre avec **Bitbucket Pipelines**. Tout fonctionne… mais personne n'a jamais ouvert le capot : « k3s, c'est du Kubernetes, on fait `kubectl apply` et ça marche ». Avant de durcir quoi que ce soit, il faut savoir **ce qui tourne, où, et qui le pilote** : on ne protège pas ce qu'on ne sait pas nommer.

```text
 Navigateur ──► Ingress Traefik (port 80) ou NodePort 30080
                      │
                      ▼
               Service campus-frontend ──► pod campus-frontend (Nginx, 8080)
                                                │  /api/ et /actuator/ relayés
                                                ▼
               Service campus-backend  ──► pod campus-backend (Spring Boot, 8080)
                                                │  jdbc:postgresql://campus-postgres:5432
                                                ▼
               Service campus-postgres ──► pod campus-postgres (PostgreSQL 16)
                                           (NodePort 30432 : « pour pgAdmin depuis le bureau »)
```

| Ce que vous allez manipuler | Où | Durée |
| :--- | :--- | :---: |
| Déploiement du Campus | Étape 0 | 3 min |
| Le cluster k3s lui-même : processus, fichiers, kubeconfig | Exercice 1 (étapes 1 et 3) | 12 min |
| Les objets du Campus et la façon dont ils se trouvent | Exercice 2 | 17 min |
| Un Service que vous écrivez | Exercice 3 | 8 min |
| Le pilotage au quotidien : journaux, échelle, déploiements | Exercice 4 | 12 min |
| Le chart Helm du Campus : le lire et calculer son rendu | Exercice 5 (étape 1) | 8 min |
| *Facultatif :* runtime de k3s (exercice 1, étape 2), cycle de vie d'une release Helm (exercice 5, étape 2) | « Pour aller plus loin » | + 15 min |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **Tout est donné**, sauf à l'exercice 3 : **c'est vous qui écrivez** un Service à partir d'un squelette à trous (`???`).
* Les encadrés **« Comprendre … »** sont votre **aide-mémoire** : ils reprennent l'apport du matin. Parcourez-les, puis revenez-y quand une question vous arrête ; inutile de tout lire avant de taper.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez.
* Les encadrés **« Résultat attendu »** montrent ce que votre terminal doit afficher : ouvrez-les **après** avoir lancé les commandes. Les noms de pods, adresses IP et âges diffèrent chez vous.
* Tout ce qui porte la mention **« Pour aller plus loin »** (encadré ou étape) est facultatif, hors des 60 minutes : passez, vous y reviendrez s'il reste du temps. La suite n'en dépend pas.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.
* `k` est un alias de `kubectl` sur `lab` : les deux fonctionnent.

</div>

---

## Étape 0 : Préparer le Campus

**À faire :** connectez-vous à `lab`, vérifiez le nœud, puis déployez le Campus. Le backend met une à deux minutes à démarrer : il démarre pendant que vous explorez le cluster.

**PC (PowerShell)**

```bash
# Ouvre un terminal sur la machine de lab
ssh lab
```

**Terminal `lab`**

```bash
# Le nœud unique du cluster doit être Ready
kubectl get nodes
# Déploie le Campus tel qu'en « production » (namespace campus, volontairement non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Prépare un dossier de travail pour cet atelier
mkdir -p ~/atelier02
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME   STATUS   ROLES                  AGE   VERSION
lab    Ready    control-plane,master   2h    v1.32.3+k3s1
namespace/campus created
secret/campus-postgres-secret created
deployment.apps/campus-postgres created
service/campus-postgres created
configmap/campus-backend-config created
deployment.apps/campus-backend created
service/campus-backend created
deployment.apps/campus-frontend created
service/campus-frontend created
ingress.networking.k8s.io/campus created
```

Si le Campus était déjà déployé, les lignes se terminent par `unchanged` ou `configured` : c'est normal.

</details>

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** supprimez la release Helm, son namespace, le Campus et le dossier de travail, puis reprenez l'étape 0.

**Terminal `lab`**

```bash
# Désinstalle la release Helm de l'exercice 5 (« not found » : rien à faire)
helm uninstall campus -n campus-helm
# Supprime le namespace de la release Helm
kubectl delete namespace campus-helm --ignore-not-found
# Supprime le namespace campus et tout ce qu'il contient (pod outil, Service campus-api compris)
kubectl delete namespace campus --ignore-not-found
# Supprime le dossier de travail
rm -rf ~/atelier02
```

</details>

---

## Exercice 1 : Ouvrir le capot du cluster k3s

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un cluster Kubernetes, c'est un **plan de contrôle** qui décide et des **nœuds** qui exécutent ; tout passe par **un seul point d'entrée**, l'API server.
* k3s est un Kubernetes **certifié** dont tous les composants tiennent dans **un seul binaire** et **un seul service** systemd, avec des modules ajoutés par défaut.
* Quelques fichiers de k3s valent, à eux seuls, **les clés du cluster** : il faut savoir où ils sont.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre l'architecture de Kubernetes</strong></p>

```text
                    kubectl, Helm, Bitbucket Pipelines, contrôleurs…
                                        │  HTTPS 6443 (certificat ou jeton)
  ┌─────────────────── PLAN DE CONTRÔLE ▼ (control plane) ────────────────────┐
  │                                                                            │
  │   ┌──────────────┐   seul composant qui lit et écrit   ┌───────────────┐  │
  │   │  API server  │◄──────────────────────────────────►│     etcd      │  │
  │   │ authentifie, │                                     │ (état désiré  │  │
  │   │ autorise,    │                                     │  + Secrets)   │  │
  │   │ admet        │                                     └───────────────┘  │
  │   └──▲────────▲──┘                                                        │
  │      │        │ « surveille et corrige »                                  │
  │ ┌────┴─────┐ ┌┴──────────────────┐                                        │
  │ │scheduler │ │controller-manager │                                        │
  │ │choisit le│ │ReplicaSet, Deploy-│                                        │
  │ │nœud      │ │ment, endpoints…   │                                        │
  │ └──────────┘ └───────────────────┘                                        │
  └──────────────────────────────▲─────────────────────────────────────────────┘
                                 │ HTTPS (le kubelet « tire » ses ordres)
  ┌──────────────────── NŒUD ────┴───────────────────────────────────────────┐
  │  kubelet (port 10250) ──► runtime (containerd + runc) ──► conteneurs     │
  │  kube-proxy : règles iptables qui font marcher les Services              │
  │  CNI : donne une IP à chaque pod et relie les pods entre eux             │
  └───────────────────────────────────────────────────────────────────────────┘
```

| Composant | Son rôle | Ce qui arrive s'il est compromis |
| :--- | :--- | :--- |
| **API server** | **Point d'entrée unique** : chaque requête (humain, pipeline, contrôleur, kubelet) y est **authentifiée** (qui ?), **autorisée** par RBAC (a-t-il le droit ?), **admise** (respecte-t-elle les règles ?), puis enregistrée dans etcd | Tout le cluster : c'est la porte d'entrée |
| **etcd** | La base clé-valeur qui contient **tout l'état désiré**, Secrets compris | Lecture de tous les Secrets ; écriture = création de n'importe quel objet |
| **scheduler** | Choisit le nœud de chaque nouveau pod (ressources libres, contraintes) | Placer un pod là où l'attaquant le veut |
| **controller-manager** | Des boucles qui comparent l'état désiré et l'état réel, et corrigent (recréer un pod, remplir les endpoints d'un Service…) | Détourner la « réconciliation » |
| **kubelet** | L'agent de chaque nœud : lance les pods demandés via le runtime, remonte leur état, sert `logs` et `exec` | Exécution de commandes dans tous les pods du nœud |
| **kube-proxy** | Traduit chaque Service en règles réseau (iptables) sur le nœud | Détourner le trafic |
| **runtime** (containerd, runc) | Crée réellement les conteneurs (namespaces, cgroups) | Évasion vers l'hôte (CVE runc) |

**Analogie :** l'API server est le **guichet unique** d'une mairie, etcd son **registre**, le scheduler le service qui **attribue les bureaux**, les contrôleurs les **agents qui vérifient** que tout est conforme au registre, et chaque kubelet le **concierge** d'un bâtiment qui exécute ce que le registre dit. Personne ne parle directement au registre : tout passe par le guichet.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre ce que k3s change</strong></p>

k3s (Rancher, aujourd'hui SUSE, projet CNCF) est un Kubernetes **certifié conforme** : les mêmes objets, la même API, le même `kubectl`. Ce qui change, c'est l'**emballage** et les **choix par défaut**.

| Sujet | Kubernetes « classique » (kubeadm) | k3s (votre production) |
| :--- | :--- | :--- |
| Composants du plan de contrôle | Un pod par composant dans `kube-system` (`kube-apiserver-…`, `etcd-…`) | **Un seul processus** `k3s server` : API server, scheduler, controller-manager, kubelet, kube-proxy, contrôleurs réseau. Aucun pod `kube-apiserver` à lister |
| Service système | kubelet seul dans systemd | **Un service** `k3s` (journal : `journalctl -u k3s`) |
| Base de données | etcd | **SQLite** via **kine** (traducteur etcd → SQL) sur un nœud : `/var/lib/rancher/k3s/server/db/state.db` ; **etcd embarqué** en haute disponibilité (`--cluster-init`) ; ou base externe (MySQL, PostgreSQL) |
| Runtime | containerd installé à part | **containerd embarqué**, distinct de celui de Docker : `sudo k3s crictl ps` voit les pods, `docker ps` ne les voit pas |
| Réseau des pods (CNI) | Au choix (Calico, Cilium…) | **Flannel** (VXLAN), pods en `10.42.0.0/16`, Services en `10.43.0.0/16` |
| NetworkPolicies | Dépend du CNI | **Contrôleur kube-router** intégré : les NetworkPolicies **sont appliquées**… si vous en écrivez |
| Entrée HTTP | Rien par défaut | **Traefik** (installé par un chart Helm, Ingress Controller) |
| Services `LoadBalancer` | Rien hors cloud | **ServiceLB** (Klipper) : pods `svclb-…` qui ouvrent les ports 80/443 **sur le nœud** |
| Stockage | Rien | **local-path** : volumes dans un dossier du nœud |
| Métriques | À installer | **metrics-server** : `kubectl top` fonctionne |

Les fichiers à connaître (tous réservés à root) :

| Chemin | Contenu | Enjeu de sécurité |
| :--- | :--- | :--- |
| `/etc/rancher/k3s/config.yaml` | Les options de k3s (équivalent des drapeaux de la ligne de commande). **Absent** sur une installation par défaut | C'est là que vous activerez le chiffrement des Secrets et l'audit (ateliers 06 et 11) |
| `/etc/rancher/k3s/k3s.yaml` | Le kubeconfig **administrateur** généré par k3s (votre `~/.kube/config` en est une copie) | Qui le lit **est** administrateur du cluster |
| `/etc/rancher/k3s/registries.yaml` | Miroirs et identifiants des registres d'images | Atelier 05 |
| `/var/lib/rancher/k3s/server/manifests/` | **Auto-déploiement** : tout fichier YAML posé ici est appliqué par k3s, en administrateur, sans passer par votre RBAC ni votre pipeline | Une **porte dérobée** idéale : surveillez ce dossier |
| `/var/lib/rancher/k3s/server/tls/` | Les **autorités de certification** du cluster et leurs clés privées | Qui a une clé de CA fabrique les certificats qu'il veut, administrateur compris |
| `/var/lib/rancher/k3s/server/token` | Le jeton qui permet à un nouveau nœud de **rejoindre** le cluster | Ajouter un faux nœud, récupérer des secrets |
| `/var/lib/rancher/k3s/server/db/state.db` | La base SQLite : tout l'état du cluster | Les Secrets y sont, **en clair** par défaut |

**En résumé :** sur un nœud serveur k3s, `root` = administrateur du cluster. Protéger l'hôte, c'est protéger le cluster.

</div>

### Étape 1 : Le nœud, les pods système et le processus k3s

**À faire :** listez le nœud en détail, tous les pods du cluster, puis le service `k3s`.

**Terminal `lab`**

```bash
# Le nœud, avec son IP, son système et son runtime
kubectl get nodes -o wide
# Tous les pods de tous les namespaces (-A)
kubectl get pods -A
# Le service systemd de k3s : état et arbre des processus qu'il porte
systemctl status k3s --no-pager | head -20
# Les modules ajoutés par k3s, chacun déclaré comme un objet « Addon »
kubectl get addons -n kube-system
```

| Élément | Ce qu'il montre |
| :--- | :--- |
| `-o wide` | Colonnes supplémentaires : IP interne, image du système, version du noyau, **runtime** |
| `-A` | Tous les namespaces (`--all-namespaces`) |
| `--no-pager` | Affiche d'un bloc, sans ouvrir `less` |
| `addons` | Une ressource propre à k3s : un objet par fichier du dossier `server/manifests/` |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME  STATUS  ROLES                 VERSION        INTERNAL-IP    OS-IMAGE            CONTAINER-RUNTIME
lab   Ready   control-plane,master  v1.32.3+k3s1   172.31.20.15   Ubuntu 24.04.2 LTS  containerd://2.0.4-k3s2

NAMESPACE     NAME                                      READY   STATUS      RESTARTS
campus        campus-backend-6d9c7b8f4-x2k8p            0/1     Running     0
campus        campus-frontend-7f5d8c9b6-q8wrt           1/1     Running     0
campus        campus-postgres-5b8f7d6c4-m4n7s           1/1     Running     0
kube-system   coredns-ccb96694c-7xk2d                   1/1     Running     0
kube-system   helm-install-traefik-crd-9wz2l            0/1     Completed   0
kube-system   helm-install-traefik-hs4pn                0/1     Completed   1
kube-system   local-path-provisioner-5cf85fd84d-2jqvb   1/1     Running     0
kube-system   metrics-server-5985cbc9d7-wl4fz           1/1     Running     0
kube-system   svclb-traefik-3d1a0b2e-k9fjc              2/2     Running     0
kube-system   traefik-5d45fc8cc9-vb8xr                  1/1     Running     0

● k3s.service - Lightweight Kubernetes
     Active: active (running) since …
     CGroup: /system.slice/k3s.service
             ├─ 1184 "/usr/local/bin/k3s server"
             ├─ 1221 "containerd "
             ├─ 1876 /var/lib/rancher/k3s/data/…/bin/containerd-shim-runc-v2 -namespace k8s.io -id …
             …

NAME             SOURCE                                                      CHECKSUM
ccm              /var/lib/rancher/k3s/server/manifests/ccm.yaml              …
coredns          /var/lib/rancher/k3s/server/manifests/coredns.yaml          …
local-storage    /var/lib/rancher/k3s/server/manifests/local-storage.yaml    …
metrics-server   /var/lib/rancher/k3s/server/manifests/metrics-server        …
rolebindings     /var/lib/rancher/k3s/server/manifests/rolebindings.yaml     …
runtimes         /var/lib/rancher/k3s/server/manifests/runtimes.yaml         …
traefik          /var/lib/rancher/k3s/server/manifests/traefik.yaml          …
```

(colonnes abrégées ; les versions exactes de l'OS et de containerd peuvent différer légèrement)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Cherchez un pod `kube-apiserver`, `etcd` ou `kube-scheduler` dans la liste : où ces composants tournent-ils sur k3s ?
2. Les pods `helm-install-traefik…` sont `Completed` : qui a installé Traefik, et à partir de quel fichier ?
3. Si le processus `k3s server` s'arrête, les conteneurs du Campus s'arrêtent-ils ? (Piste : `systemctl show k3s -p KillMode`.)

</div>

### Étape 2 (Pour aller plus loin, facultatif) : Le runtime de k3s n'est pas celui de Docker

**À faire :** comparez ce que voient Docker et le runtime de k3s.

**Terminal `lab`**

```bash
# Les conteneurs vus par Docker (le Docker CE installé à l'atelier 00)
docker ps
# Les conteneurs vus par le containerd embarqué de k3s (crictl est fourni par le binaire k3s)
sudo k3s crictl ps
# Les images présentes dans ce containerd
sudo k3s crictl images | grep -E "campus|postgres"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
CONTAINER ID   IMAGE   COMMAND   CREATED   STATUS   PORTS   NAMES

CONTAINER       IMAGE           CREATED          STATE     NAME             ATTEMPT   POD ID          POD
4a1c9e7f0b2d3   3b8e…           3 minutes ago    Running   backend          0         9f0e…           campus-backend-6d9c7b8f4-x2k8p
7d2e5f1a9c8b4   c1f4…           3 minutes ago    Running   frontend         0         1a2b…           campus-frontend-7f5d8c9b6-q8wrt
…

docker.io/library/postgres     16-alpine        …
docker.io/regaieg/campus       backend-1.0.0    …
docker.io/regaieg/campus       frontend-1.0.0   …
```

`docker ps` est vide (sauf si un atelier Docker a laissé un conteneur) : les pods sont invisibles pour Docker.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi `docker ps` ne montre-t-il pas les pods ? Combien de containerd tournent sur `lab` ?
2. Un outil de supervision qui ne regarde que Docker (socket `/var/run/docker.sock`) verrait-il un pod malveillant lancé dans k3s ?

</div>

### Étape 3 : Les fichiers clés et le kubeconfig

**À faire :** listez les fichiers de k3s, puis regardez **qui** vous êtes pour le cluster.

**Terminal `lab`**

```bash
# Le dossier de configuration : config.yaml n'existe pas sur une installation par défaut
sudo ls -l /etc/rancher/k3s/
# Le dossier d'auto-déploiement
sudo ls /var/lib/rancher/k3s/server/manifests/
# Les autorités de certification et leurs clés privées
sudo ls /var/lib/rancher/k3s/server/tls/ | head -12
# La base SQLite et ses fichiers de journal
sudo ls -lh /var/lib/rancher/k3s/server/db/
# Votre kubeconfig : clusters, utilisateurs, contextes (les certificats sont masqués)
kubectl config view --minify
# L'identité contenue dans le certificat client de votre kubeconfig
kubectl config view --raw -o jsonpath='{.users[0].user.client-certificate-data}' | base64 -d | openssl x509 -noout -subject -enddate
# Ce que l'API server pense de vous
kubectl auth whoami
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `--minify` | N'affiche que ce qui sert au contexte courant |
| `--raw` | Affiche **aussi** les certificats et clés (normalement masqués par `DATA+OMITTED`) |
| `jsonpath='{.users[0]…}'` | Extrait un seul champ du kubeconfig |
| `base64 -d \| openssl x509 -subject -enddate` | Décode le certificat et affiche son **sujet** (l'identité) et sa date d'expiration |
| `kubectl auth whoami` | Demande à l'API server comment il vous a identifié |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
-rw------- 1 root root 2961 … k3s.yaml

ccm.yaml  coredns.yaml  local-storage.yaml  metrics-server  rolebindings.yaml  runtimes.yaml  traefik.yaml

client-admin.crt
client-admin.key
client-auth-proxy.crt
client-auth-proxy.key
client-ca.crt
client-ca.key
…

-rw-r--r-- 1 root root 6.1M … state.db
-rw-r--r-- 1 root root  32K … state.db-shm
-rw-r--r-- 1 root root 4.0M … state.db-wal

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

subject=O = system:masters, CN = system:admin
notAfter=… (un an après l'installation)

ATTRIBUTE   VALUE
Username    system:admin
Groups      [system:masters system:authenticated]
```

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre le kubeconfig</strong></p>

```text
 kubeconfig
 ├── clusters:  OÙ    →  default : https://127.0.0.1:6443 + certificat de la CA du serveur
 ├── users:     QUI   →  default : certificat client + clé privée (CN=system:admin, O=system:masters)
 └── contexts:  LIEN  →  default = cluster default + user default (+ namespace éventuel)
     current-context: default
```

| Notion | Ce qu'il faut retenir |
| :--- | :--- |
| Le certificat client | Le **CN** devient le nom d'utilisateur, le **O** le groupe. Le groupe `system:masters` a **tous les droits**, sans passer par RBAC |
| Révocation | Kubernetes ne sait **pas révoquer** un certificat client : une copie volée reste valable jusqu'à son expiration (un an sur k3s), sauf à changer l'autorité de certification |
| Sur k3s | Le `k3s.yaml` généré est **le** compte administrateur. Le copier sur les postes de l'équipe ou dans une variable Bitbucket, c'est distribuer les clés du cluster |

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vous êtes `system:admin`, groupe `system:masters`. Une règle RBAC pourrait-elle vous retirer un droit ?
2. Si votre `~/.kube/config` est volé demain, que pouvez-vous faire pour l'invalider ?
3. Un fichier déposé dans `/var/lib/rancher/k3s/server/manifests/` passe-t-il par le RBAC de l'utilisateur qui l'a déposé ? Qui peut écrire dans ce dossier ?

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* `sudo ls -l /etc/rancher/k3s/` : `k3s.yaml` doit rester en `600 root`. L'option `write-kubeconfig-mode: "644"`, souvent conseillée dans les tutoriels « pour ne plus taper sudo », le rend lisible par **tous** les comptes du serveur.
* Comptez les copies de `k3s.yaml` : postes des développeurs, variables Bitbucket, wiki. Chacune est un accès administrateur d'un an. L'atelier 06 remplace ce partage par des comptes dédiés et un RBAC limité.
* `sudo ls /var/lib/rancher/k3s/server/manifests/` sur vos serveurs : tout fichier que vous n'y avez pas mis doit être expliqué.

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : voir l'auto-déploiement à l'œuvre</strong></summary>

**À faire :** déposez un ConfigMap inoffensif dans le dossier d'auto-déploiement, constatez qu'il apparaît sans aucun `kubectl apply`, puis supprimez-le.

**Terminal `lab`**

```bash
# Écrit un ConfigMap inoffensif dans le dossier d'auto-déploiement (en root)
printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: demo-auto\n  namespace: default\ndata:\n  message: "depose par fichier"\n' | sudo tee /var/lib/rancher/k3s/server/manifests/demo-auto.yaml
# Quelques secondes plus tard, le ConfigMap existe dans le cluster
kubectl get configmap demo-auto -n default
# k3s l'a enregistré comme Addon
kubectl get addon demo-auto -n kube-system
# Nettoyage : le fichier, l'Addon et le ConfigMap
sudo rm /var/lib/rancher/k3s/server/manifests/demo-auto.yaml
kubectl delete addon demo-auto -n kube-system --ignore-not-found
kubectl delete configmap demo-auto -n default --ignore-not-found
```

Aucun pipeline, aucun `kubectl`, aucune trace dans l'historique Git : seulement un fichier sur le disque du serveur. C'est pourquoi l'atelier 11 surveillera ce dossier avec Falco.

</details>

---

## Exercice 2 : Suivre une requête à travers les objets du Campus

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Les objets Kubernetes ne se connaissent pas par leur nom mais par leurs **labels** : un Service, un ReplicaSet ou une NetworkPolicy désignent des pods par un **selector**.
* Un Service a un **nom DNS stable** et une IP virtuelle ; ses **endpoints** sont les IP des pods qui correspondent à son selector.
* Un Secret n'est **pas chiffré** : il est encodé en base64.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre les objets du Campus</strong></p>

```text
Namespace campus
│
├── Deployment campus-backend ──crée──► ReplicaSet campus-backend-6d9c… ──crée──► Pod(s)
│        (version voulue,                 (nombre de copies                   labels :
│         stratégie de mise à jour)        d'une version)                      app.kubernetes.io/name=campus-backend
│                                                                              tier=backend
├── Service campus-backend   selector: app.kubernetes.io/name=campus-backend ─┘ (choisit les pods par label)
├── ConfigMap campus-backend-config ──► variables d'environnement du backend (URL de la base, Actuator)
├── Secret campus-postgres-secret   ──► mot de passe de la base (backend et postgres)
├── Ingress campus                  ──► Traefik : « / » vers le Service campus-frontend
└── ServiceAccount default          ──► identité de tous les pods, faute d'en avoir créé une
```

| Objet | Rôle | Point de vigilance sécurité |
| :--- | :--- | :--- |
| **Pod** | Un ou plusieurs conteneurs qui partagent une IP | Objet éphémère : jamais créé à la main en production |
| **Deployment / ReplicaSet** | Le Deployment décrit la version voulue ; il crée un ReplicaSet par version, qui maintient N pods | `rollout undo` repasse sur l'ancien ReplicaSet |
| **Service ClusterIP** | IP virtuelle et nom DNS **internes** au cluster | Joignable par **tous** les pods du cluster, tant qu'aucune NetworkPolicy ne l'interdit |
| **Service NodePort** | ClusterIP + un port (30000-32767) ouvert sur **toutes les interfaces** de chaque nœud | Surface d'attaque : seul le pare-feu de l'hôte ou du cloud protège encore |
| **Ingress** | Règles HTTP (hôte, chemin) appliquées par un Ingress Controller (Traefik sur k3s) | Sans section `tls:`, tout passe en clair |
| **Namespace** | Un espace de noms : périmètre des droits RBAC, des quotas, des NetworkPolicies et de Pod Security | Un namespace **n'isole rien** par lui-même, ni réseau ni noyau |
| **ConfigMap / Secret** | Configuration injectée en variables ou en fichiers | Secret = base64, lisible par quiconque a `get secrets` ; stocké en clair dans la base par défaut |
| **ServiceAccount** | L'identité d'un pod auprès de l'API server ; son jeton est monté dans le pod | Monté **par défaut**, même si l'application n'appelle jamais l'API |

**Labels et selectors :** un label est une étiquette `clé: valeur` posée sur un objet ; un selector est une **requête** sur ces étiquettes. Le Service n'est pas « lié » à un Deployment : il prend **tous** les pods du namespace qui portent les bons labels, y compris un pod étranger qui les porterait aussi.

**DNS :** chaque Service reçoit le nom `<service>.<namespace>.svc.cluster.local`, résolu par CoreDNS (`10.43.0.10` sur k3s). Dans le même namespace, `<service>` suffit ; depuis un autre, `<service>.<namespace>`.

</div>

### Étape 1 : Les objets et les labels

**À faire :** attendez que le backend soit prêt, puis listez les objets du Campus et leurs labels.

**Terminal `lab`**

```bash
# Attend (2 min au plus) que les trois Deployments soient disponibles
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s
# Les objets du namespace campus (pods, Services, Deployments, ReplicaSets)
kubectl get all -n campus
# Les pods avec leurs labels
kubectl get pods -n campus --show-labels
# Seulement les pods dont le label tier vaut backend (-l = selector)
kubectl get pods -n campus -l tier=backend
# Le selector du Service campus-backend
kubectl get service campus-backend -n campus -o jsonpath='{.spec.selector}{"\n"}'
# Les endpoints : les IP des pods choisis par chaque Service
kubectl get endpoints -n campus -o wide
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
deployment.apps/campus-backend condition met
deployment.apps/campus-frontend condition met
deployment.apps/campus-postgres condition met

NAME                       TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)
service/campus-backend     ClusterIP   10.43.118.42    <none>        8080/TCP
service/campus-frontend    NodePort    10.43.201.7     <none>        8080:30080/TCP
service/campus-postgres    NodePort    10.43.77.190    <none>        5432:30432/TCP
…

{"app.kubernetes.io/name":"campus-backend"}

NAME              ENDPOINTS
campus-backend    10.42.0.12:8080
campus-frontend   10.42.0.11:8080
campus-postgres   10.42.0.10:5432
```

(sorties abrégées)

</details>

### Étape 2 : Interroger les Services par leur nom DNS

**À faire :** lancez un pod outil avec `curl`, puis suivez la chaîne frontend → backend → postgres depuis l'intérieur du cluster.

**Terminal `lab`**

```bash
# Lance un pod « outil » qui ne fait qu'attendre (image curl épinglée ; --command : remplace la commande curl par sleep)
kubectl run outil -n campus --image=curlimages/curl:8.11.1 --restart=Never --command -- sleep 3600
# Attend qu'il soit prêt
kubectl wait --for=condition=Ready pod/outil -n campus --timeout=60s
# Résout le nom complet du Service backend
kubectl exec -n campus outil -- nslookup campus-backend.campus.svc.cluster.local
# Appelle l'API du backend directement, par son nom court
kubectl exec -n campus outil -- curl -s campus-backend:8080/api/dashboard
# Appelle la même API à travers le frontend (Nginx relaie /api/ vers campus-backend)
kubectl exec -n campus outil -- curl -s campus-frontend:8080/api/dashboard
# Depuis lab : le frontend par son NodePort, puis par l'Ingress Traefik (port 80)
curl -s localhost:30080/api/dashboard ; echo
curl -s -o /dev/null -w "Ingress : HTTP %{http_code}\n" http://localhost/
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Server:		10.43.0.10
Address:	10.43.0.10:53

Name:	campus-backend.campus.svc.cluster.local
Address: 10.43.118.42

{"departments":4,"publishedOffers":6,"applications":3,"pendingApplications":2,"acceptedApplications":1}
{"departments":4,"publishedOffers":6,"applications":3,"pendingApplications":2,"acceptedApplications":1}
{"departments":4,"publishedOffers":6,"applications":3,"pendingApplications":2,"acceptedApplications":1}
Ingress : HTTP 200
```

(les chiffres du tableau de bord peuvent différer ; l'adresse du `nslookup` est le `CLUSTER-IP` du Service, pas l'IP du pod)

</details>

<details class="tip" markdown>
<summary><strong>Voir le Campus dans le navigateur de votre PC</strong></summary>

**PC (PowerShell)**

```bash
# Tunnel SSH : le port 8080 du PC mène au NodePort 30080 de lab (laissez la fenêtre ouverte)
ssh -L 8080:localhost:30080 lab
```

Ouvrez `http://localhost:8080` dans votre navigateur. Aucun port du Campus n'est ouvert sur Internet : le tunnel passe par SSH.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le pod `outil` n'a rien à voir avec le Campus. A-t-il pu joindre le backend ? Pourrait-il joindre `campus-postgres:5432` ? Qu'est-ce qui, dans Kubernetes, pourrait l'en empêcher ?
2. Le frontend relaie `/api/`. Que relaie-t-il d'autre ? (Indice : `campus-app/frontend/nginx.conf`, ou `kubectl exec -n campus deploy/campus-frontend -- cat /etc/nginx/conf.d/default.conf`.)

</div>

### Étape 3 : Casser un selector, puis le réparer

**À faire :** remplacez le selector du Service `campus-backend` par une valeur fausse, observez l'effet, puis réparez en réappliquant le fichier de départ.

**Terminal `lab`**

```bash
# Remplace la valeur du selector par une faute de frappe (campus-backnd)
kubectl patch service campus-backend -n campus -p '{"spec":{"selector":{"app.kubernetes.io/name":"campus-backnd"}}}'
# Les endpoints du Service : plus aucune IP
kubectl get endpoints campus-backend -n campus
# Le pod backend tourne toujours…
kubectl get pods -n campus -l app.kubernetes.io/name=campus-backend
# … mais le frontend ne le joint plus
curl -s -o /dev/null -w "API via frontend : HTTP %{http_code}\n" localhost:30080/api/dashboard
# Réparation : le fichier de départ est la référence (approche déclarative)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Les endpoints sont revenus, l'API répond
kubectl get endpoints campus-backend -n campus
curl -s -o /dev/null -w "API via frontend : HTTP %{http_code}\n" localhost:30080/api/dashboard
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
service/campus-backend patched
NAME             ENDPOINTS   AGE
campus-backend   <none>      12m
NAME                             READY   STATUS    RESTARTS   AGE
campus-backend-6d9c7b8f4-x2k8p   1/1     Running   0          12m
API via frontend : HTTP 502
…
service/campus-backend configured
…
NAME             ENDPOINTS         AGE
campus-backend   10.42.0.12:8080   12m
API via frontend : HTTP 200
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi Nginx répond-il `502 Bad Gateway`, alors que le pod backend est `Running` ?
2. Inversement : un pod malveillant lancé dans `campus` avec le label `app.kubernetes.io/name: campus-backend` recevrait-il une partie du trafic du Service ? Qui a le droit de poser ce label ?

</div>

### Étape 4 : ConfigMap et Secret

**À faire :** lisez la configuration du backend, puis le Secret de la base.

**Terminal `lab`**

```bash
# La configuration du backend : en clair, c'est normal pour un ConfigMap
kubectl get configmap campus-backend-config -n campus -o yaml | grep -A4 "^data:"
# Le Secret tel que l'API le rend : des valeurs en base64
kubectl get secret campus-postgres-secret -n campus -o jsonpath='{.data}{"\n"}'
# Décode le mot de passe : base64 est un encodage, pas un chiffrement
kubectl get secret campus-postgres-secret -n campus -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d ; echo
# Le même mot de passe, vu de l'intérieur du conteneur backend (variable d'environnement)
kubectl exec -n campus deploy/campus-backend -- env | grep -i password
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
data:
  MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE: '*'
  SPRING_DATASOURCE_URL: jdbc:postgresql://campus-postgres:5432/campus
  SPRING_DATASOURCE_USERNAME: campus
kind: ConfigMap
{"POSTGRES_DB":"Y2FtcHVz","POSTGRES_PASSWORD":"Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA==","POSTGRES_USER":"Y2FtcHVz"}
campus_secure_password
SPRING_DATASOURCE_PASSWORD=campus_secure_password
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qui peut lire ce mot de passe ? Citez trois chemins différents (API, conteneur, …).
2. `MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE: '*'` : qu'expose ce réglage, et à qui, sachant ce que relaie le frontend ?

</div>

---

## Exercice 3 : Écrire un Service

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un Service se résume à trois choses : **qui** (le selector), **quel port il offre** (`port`) et **vers quel port du pod** (`targetPort`).

</div>

**C'est vous qui écrivez.** L'équipe veut un second point d'entrée **interne** vers l'API, plus lisible pour les autres équipes : `http://campus-api.campus/…` sur le port **80**.

**À faire :** créez `~/atelier02/campus-api-svc.yaml` (`micro ~/atelier02/campus-api-svc.yaml`), collez le squelette, remplacez chaque `???`, appliquez-le, puis vérifiez-le depuis le pod `outil`.

```yaml
apiVersion: v1
kind: ???
metadata:
  name: ???
  namespace: ???
spec:
  type: ???                     # interne au cluster uniquement
  selector:
    ???: ???                    # les pods du backend, par le label commun aux ateliers
  ports:
    - name: http
      port: ???                 # le port offert par le Service
      targetPort: ???           # le port sur lequel écoute Spring Boot dans le pod
```

* Le Service s'appelle `campus-api`, dans le namespace `campus`.
* Il n'est joignable que depuis l'intérieur du cluster.
* Il choisit les pods du backend par le label `app.kubernetes.io/name`.
* Il offre le port `80` et l'envoie au port d'écoute du backend.
* **Vérification :** depuis le pod `outil`, `curl -s campus-api.campus/api/dashboard` répond le même JSON qu'à l'exercice 2, et `kubectl get endpoints campus-api -n campus` montre l'IP du pod backend.

<details class="tip" markdown>
<summary><strong>Indice : le type et le port du pod</strong></summary>

Le type par défaut d'un Service est celui qui reste **interne** : relisez le tableau « Comprendre les objets du Campus ». Le port du pod backend figure dans la sortie de `kubectl get endpoints` de l'exercice 2.

</details>

<details class="tip" markdown>
<summary><strong>Indice : appliquer et vérifier</strong></summary>

`kubectl apply -f <fichier>`. Une erreur `error validating` indique la ligne en cause ; des endpoints `<none>` signifient que le selector ne correspond à aucun pod : comparez-le avec `kubectl get pods -n campus --show-labels`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Votre Service est `ClusterIP`. Est-il pour autant « privé » ? Qui peut le joindre ?
2. Quel type auriez-vous choisi pour le joindre depuis le bureau, et quel risque cela ajoute-t-il ?

</div>

---

## Exercice 4 : Diagnostiquer et piloter le Campus

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* `logs`, `describe` et les **événements** sont les trois premières sources de diagnostic… et les premières traces d'une attaque.
* Un Deployment se met à l'échelle et se met à jour **progressivement** ; une mauvaise version ne coupe pas le service et se défait en une commande.

</div>

### Étape 1 : Journaux, description, événements, exec

**Terminal `lab`**

```bash
# Les 15 dernières lignes du journal du backend
kubectl logs -n campus deploy/campus-backend --tail=15
# La description du pod backend : image, variables, sondes, événements en bas
kubectl describe pod -n campus -l app.kubernetes.io/name=campus-backend | tail -25
# Les événements du namespace, du plus ancien au plus récent
kubectl get events -n campus --sort-by=.lastTimestamp | tail -15
# Sous quel utilisateur tourne le backend ?
kubectl exec -n campus deploy/campus-backend -- id
# Le frontend, lui ?
kubectl exec -n campus deploy/campus-frontend -- id
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
… INFO … o.s.b.w.embedded.tomcat.TomcatWebServer : Tomcat started on port 8080 (http) with context path ''
… INFO … c.o.campus.CampusApplication          : Started CampusApplication in 24.8 seconds
…
Events:
  Type    Reason     Age   From               Message
  Normal  Scheduled  15m   default-scheduler  Successfully assigned campus/campus-backend-… to lab
  Normal  Pulled     15m   kubelet            Container image "regaieg/campus:backend-1.0.0" already present on machine
  Normal  Created    15m   kubelet            Created container: backend
  Normal  Started    15m   kubelet            Started container backend
  Warning Unhealthy  14m   kubelet            Readiness probe failed: … connection refused
…
uid=0(root) gid=0(root) groups=0(root)
uid=101(nginx) gid=101(nginx) groups=101(nginx)
```

(le `Readiness probe failed` du début est normal : Spring Boot démarrait)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le backend tourne en `uid=0`. Qu'est-ce que cela change pour un attaquant qui exploite une faille de l'application ?
2. Combien de temps les événements sont-ils conservés par Kubernetes ? Où faudrait-il les envoyer pour une enquête la semaine suivante ? (L'atelier 11 y répond.)

</div>

### Étape 2 : Mettre à l'échelle, livrer une mauvaise version, revenir en arrière

**À faire :** passez le frontend à 3 répliques, livrez une image qui n'existe pas, constatez que le service continue, puis revenez à la version précédente.

**Terminal `lab`**

```bash
# Passe le frontend à 3 répliques
kubectl scale deployment campus-frontend -n campus --replicas=3
# Les 3 pods et le Service qui les répartit (3 IP dans les endpoints)
kubectl get pods -n campus -l tier=frontend -o wide
kubectl get endpoints campus-frontend -n campus
# Livre une version dont l'image n'existe pas (tag volontairement faux)
kubectl set image deployment/campus-frontend -n campus frontend=regaieg/campus:frontend-9.9.9
# Suit le déploiement 30 s : il reste bloqué
kubectl rollout status deployment/campus-frontend -n campus --timeout=30s
# Un nouveau pod en échec de téléchargement, les 3 anciens servent toujours
kubectl get pods -n campus -l tier=frontend
curl -s -o /dev/null -w "Campus : HTTP %{http_code}\n" localhost:30080/
# L'historique des révisions du Deployment
kubectl rollout history deployment/campus-frontend -n campus
# Revient à la révision précédente
kubectl rollout undo deployment/campus-frontend -n campus
kubectl rollout status deployment/campus-frontend -n campus
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `scale --replicas=3` | Change le nombre de copies voulu ; le ReplicaSet crée les pods manquants |
| `set image … frontend=…` | Change l'image du conteneur nommé `frontend` : nouvelle version, donc **nouveau ReplicaSet** |
| `rollout status --timeout=30s` | Attend la fin du déploiement, abandonne au bout de 30 s |
| `rollout history` | Une révision par ReplicaSet conservé |
| `rollout undo` | Réactive le ReplicaSet de la révision précédente |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
deployment.apps/campus-frontend scaled
…
deployment.apps/campus-frontend image updated
Waiting for deployment "campus-frontend" rollout to finish: 1 out of 3 new replicas have been updated...
error: timed out waiting for the condition

NAME                               READY   STATUS             RESTARTS   AGE
campus-frontend-7f5d8c9b6-q8wrt    1/1     Running            0          20m
campus-frontend-7f5d8c9b6-r2t5v    1/1     Running            0          2m
campus-frontend-7f5d8c9b6-z7p4c    1/1     Running            0          2m
campus-frontend-85c4d6f7b9-h6k2m   0/1     ImagePullBackOff   0          35s
Campus : HTTP 200

REVISION  CHANGE-CAUSE
1         <none>
2         <none>

deployment.apps/campus-frontend rolled back
deployment "campus-frontend" successfully rolled out
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi les trois anciens pods n'ont-ils pas été arrêtés pendant la mauvaise livraison ?
2. Le tag `frontend-9.9.9` n'existe pas. Et s'il existait, mais avait été poussé sur Docker Hub par quelqu'un d'autre que l'équipe ? Qu'est-ce qui garantit aujourd'hui que `frontend-1.0.0` est bien l'image de l'équipe ?

</div>

---

## Exercice 5 : Déployer le Campus avec Helm

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un **chart** Helm est un paquet de templates ; les **values** les paramètrent ; une **release** est une installation, avec un historique de **révisions**.
* `helm template` montre exactement ce qui sera envoyé au cluster : c'est ce rendu qu'on analyse en sécurité (atelier 10).
* Un chart transporte ses valeurs… y compris les mots de passe qu'on y a laissés.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre Helm</strong></p>

```text
 campus-chart/                          helm install / upgrade
 ├── Chart.yaml   (nom, version)               │
 ├── values.yaml  (réglages par défaut) ──┐    ▼
 └── templates/   (manifests à trous) ────┴─► rendu YAML ──► API server ──► objets
                         ▲                                      │
          --set clé=valeur, -f mes-valeurs.yaml                 └─► Secret sh.helm.release.v1.<release>.v<N>
          (priorité sur values.yaml)                                (l'historique de la release, values comprises)
```

| Commande | Ce qu'elle fait |
| :--- | :--- |
| `helm template` | Calcule le rendu **sans rien envoyer** au cluster |
| `helm install` / `helm upgrade` | Crée la release / en crée une nouvelle révision |
| `helm get values` (`--all`) | Les valeurs fournies par l'utilisateur (toutes, défauts compris) |
| `helm history` / `helm rollback` | L'historique des révisions / le retour à une révision : il crée une **nouvelle** révision |
| `helm uninstall` | Supprime les objets de la release et son historique |

</div>

### Étape 1 : Lire le chart et calculer son rendu

**Terminal `lab`**

```bash
# Le chart du Campus
ls -R ~/formation/campus-app/campus-chart
# Ses valeurs par défaut
cat ~/formation/campus-app/campus-chart/values.yaml
# Le rendu complet, limité aux types d'objets produits
helm template campus ~/formation/campus-app/campus-chart | grep "^kind:"
# Le rendu de l'Ingress : quelle classe d'Ingress demande-t-il ?
helm template campus ~/formation/campus-app/campus-chart | grep -B2 -A3 "ingressClassName"
# Les classes d'Ingress qui existent sur k3s
kubectl get ingressclass
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
kind: Secret
kind: ConfigMap
kind: Service
kind: Service
kind: Service
kind: Deployment
kind: Deployment
kind: Deployment
kind: Ingress
…
spec:
  ingressClassName: nginx
  rules:
    - host: campus.local
…
NAME      CONTROLLER                      PARAMETERS   AGE
traefik   traefik.io/ingress-controller   <none>       2h
```

</details>

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Un chart écrit pour un autre cluster</strong></p>

Le chart demande la classe `nginx`, qui n'existe pas sur k3s (Traefik), et sa seconde règle, sans nom d'hôte, entrerait en concurrence avec l'Ingress `campus` déjà en place. À l'étape suivante, la release s'installe donc **sans Ingress** (`--set ingress.enabled=false`) ; sur un cluster où le chart doit être exposé, on passerait `--set ingress.className=traefik`.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans `values.yaml`, quelle valeur ne devrait jamais figurer dans un fichier versionné dans Git ?
2. Comparez avec `campus-depart.yaml` : qu'a le chart que le manifest de départ n'a pas (pensez `resources`, type du Service postgres, Actuator) ?

</div>

### Étape 2 (Pour aller plus loin, facultatif) : Installer, mettre à jour, revenir en arrière, désinstaller

Dix à douze minutes. Faites-la si vous utilisez peu Helm ou si vous êtes en avance ; sinon, passez à « À retenir ».

**Terminal `lab`**

```bash
# Installe la release « campus » dans un namespace dédié, sans Ingress
helm install campus ~/formation/campus-app/campus-chart -n campus-helm --create-namespace --set ingress.enabled=false
# La release et ses objets
helm list -n campus-helm
kubectl get deploy,svc -n campus-helm
# Les valeurs que VOUS avez fournies, puis toutes les valeurs (défauts compris)
helm get values campus -n campus-helm
helm get values campus -n campus-helm --all | grep -A3 credentials
# Nouvelle révision : 3 répliques du backend (--reuse-values garde ingress.enabled=false)
helm upgrade campus ~/formation/campus-app/campus-chart -n campus-helm --reuse-values --set backend.replicaCount=3
kubectl get deploy campus-backend -n campus-helm
# L'historique des révisions
helm history campus -n campus-helm
# Retour à la révision 1 (2 répliques)
helm rollback campus 1 -n campus-helm
helm history campus -n campus-helm
kubectl get deploy campus-backend -n campus-helm
# Où Helm garde-t-il cet historique ?
kubectl get secrets -n campus-helm
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `-n campus-helm --create-namespace` | Installe dans ce namespace, créé s'il n'existe pas : la release ne touche pas au namespace `campus` |
| `--set ingress.enabled=false` | Surcharge une valeur de `values.yaml` en ligne de commande |
| `--reuse-values` | Repart des valeurs de la révision précédente, puis applique les nouveaux `--set` |
| `helm rollback campus 1` | Réapplique la révision 1… sous un **nouveau** numéro de révision |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME: campus
NAMESPACE: campus-helm
STATUS: deployed
REVISION: 1
…
USER-SUPPLIED VALUES:
ingress:
  enabled: false

  credentials:
    database: campus
    password: campus_secure_password
    username: campus
…
NAME             READY   UP-TO-DATE   AVAILABLE
campus-backend   1/3     3            1
…
REVISION  STATUS      CHART               APP VERSION  DESCRIPTION
1         superseded  campus-chart-1.0.0  1.0.0        Install complete
2         superseded  campus-chart-1.0.0  1.0.0        Upgrade complete
3         deployed    campus-chart-1.0.0  1.0.0        Rollback to 1
…
NAME                           TYPE                 DATA   AGE
campus-postgres-secret         Opaque               3      3m
sh.helm.release.v1.campus.v1   helm.sh/release.v1   1      3m
sh.helm.release.v1.campus.v2   helm.sh/release.v1   1      2m
sh.helm.release.v1.campus.v3   helm.sh/release.v1   1      1m
```

Les pods du backend mettent une à deux minutes à être prêts (la limite CPU du chart ralentit le démarrage de Java) : inutile d'attendre qu'ils le soient pour continuer.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Après le rollback, la révision courante porte le numéro 3, pas 1. Pourquoi est-ce utile pour un audit ?
2. Les Secrets `sh.helm.release.v1.campus.vN` contiennent le chart et ses valeurs. Qui peut lire le mot de passe de la base sans jamais ouvrir `values.yaml` ?

</div>

**À faire :** désinstallez la release et supprimez son namespace.

**Terminal `lab`**

```bash
# Supprime les objets de la release et son historique
helm uninstall campus -n campus-helm
# Supprime le namespace
kubectl delete namespace campus-helm
```

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* Si vos pipelines font `helm upgrade --install`, cherchez dans vos `values*.yaml` et vos variables Bitbucket les mots de passe en clair, et regardez qui a `get secrets` sur les namespaces de vos releases : les Secrets `sh.helm.release…` les contiennent aussi.
* Traefik de k3s est lui-même une release Helm (`kubectl get helmcharts -n kube-system`) : ses réglages se changent par un `HelmChartConfig` dans le dossier `server/manifests/`, pas par `helm upgrade`.

</div>

---

## À retenir

* Tout passe par l'**API server** : authentification (certificat, jeton), autorisation (RBAC), admission, puis etcd. Sur k3s, tout le plan de contrôle est **un seul processus** et etcd est remplacé par **SQLite via kine** sur un nœud unique.
* k3s ajoute par défaut **Traefik, ServiceLB, local-path, metrics-server, Flannel et le contrôleur NetworkPolicy** ; son runtime containerd est **distinct de Docker** (`sudo k3s crictl`).
* Les fichiers sensibles de k3s : `k3s.yaml` (admin `system:masters`, irrévocable un an), `server/tls/` (les CA), `server/token`, `server/db/state.db` (Secrets en clair), `server/manifests/` (auto-déploiement en administrateur).
* Les objets se trouvent par **labels et selectors** ; un Service a un nom DNS `service.namespace.svc.cluster.local` et des **endpoints** ; un namespace n'isole rien par lui-même.
* Un **Secret** n'est qu'**encodé** en base64 ; un chart Helm et ses releases transportent les valeurs, mots de passe compris.
* `logs`, `describe`, événements, `rollout status/undo` et `helm history/rollback` sont les outils de diagnostic et de retour arrière.

Le Campus tourne, et vous savez maintenant le lire. Vous avez croisé en route un backend root, un Secret lisible, une base en NodePort, un Actuator tout ouvert et un pod quelconque qui joint tout le monde : l'Atelier 03 vous demande de **prouver** et de **classer** ces risques.

---

## Critères de Validation (Checklist)

- [ ] `kubectl get nodes -o wide` montre `lab` `Ready`, en `v1.32.3+k3s1`, avec un runtime `containerd://…-k3s…`.
- [ ] Vous savez expliquer ce que contient chacun des dossiers `server/manifests/`, `server/tls/` et `server/db/`.
- [ ] Le certificat de votre kubeconfig affiche `O = system:masters, CN = system:admin`.
- [ ] Depuis le pod `outil`, `nslookup campus-backend.campus.svc.cluster.local` répond l'IP du Service, et `curl campus-backend:8080/api/dashboard` répond du JSON.
- [ ] Un selector faux a vidé les endpoints (`HTTP 502`), le fichier de départ les a rétablis (`HTTP 200`).
- [ ] Le mot de passe de la base a été décodé depuis le Secret.
- [ ] `kubectl exec -n campus outil -- curl -s campus-api.campus/api/dashboard` répond (Service écrit par vous).
- [ ] `kubectl rollout undo` a ramené le frontend sur l'image `frontend-1.0.0`.
- [ ] `helm template` a montré les types d'objets du chart et la classe d'Ingress `nginx`, absente de k3s.
- [ ] *(Facultatif)* `helm history campus -n campus-helm` a montré 3 révisions, dont `Rollback to 1`, avant la désinstallation.

---

## Nettoyage

**À faire :** supprimez le pod outil et votre Service, puis remettez le Campus dans son état de départ (1 réplique du frontend). Laissez le namespace `campus` : l'Atelier 03 l'analyse.

**Terminal `lab`**

```bash
# Supprime le pod outil (sans attendre l'arrêt gracieux)
kubectl delete pod outil -n campus --now
# Supprime votre Service
kubectl delete -f ~/atelier02/campus-api-svc.yaml
# Remet le Campus dans l'état décrit par le fichier de départ (1 réplique du frontend)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Supprime la release Helm et son namespace si ce n'est pas déjà fait (« not found » : rien à faire)
helm uninstall campus -n campus-helm
kubectl delete namespace campus-helm --ignore-not-found
```

`kubectl apply` remet chaque champ écrit dans le fichier à sa valeur, `replicas: 1` compris : c'est l'approche **déclarative**, le fichier fait foi.

---

## Annexe : `campus-api-svc.yaml` en cas de blocage

Un Service ressemble à celui de `campus-backend` dans `~/formation/ateliers/commun/campus-depart.yaml` : relisez les Services du fichier (`grep -n -A12 "^kind: Service" ~/formation/ateliers/commun/campus-depart.yaml`) et adaptez-le aux quatre consignes de l'exercice 3 (nom, type, port offert, port du pod). Toujours bloqué ? Demandez au formateur : l'important est d'avoir vu `curl campus-api.campus/api/dashboard` répondre.

# Atelier 00 : Préparer l'environnement : machine de lab et cluster k3s

### Objectifs Pédagogiques :
* **Créer** votre propre machine de lab dans le cloud, en une commande lancée depuis **AWS CloudShell** : Docker, un cluster **k3s** avec ses réglages par défaut, et les outils de sécurité de la formation.
* **Vous y connecter** depuis CloudShell et depuis votre PC, sous le nom court `lab`.
* **Vérifier** l'environnement, puis **ouvrir** une application du cluster dans votre navigateur par un **tunnel SSH**, sans exposer aucun port sur Internet.
* **Maîtriser** son coût : arrêt le soir, reprise le matin, suppression en fin de formation.

> Programme Dawan CYB102776-F : préparation de l'environnement des ateliers 01 à 14 (aucun module) · Durée : 15 min de manipulation (+ 10 min d'installation automatique pendant l'apport suivant)

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Sur votre PC :** un navigateur suffit pour créer la machine. Pour afficher les applications web des ateliers, il faut aussi un client SSH : Windows 10/11 en a un (`ssh` dans PowerShell).
* **Fourni par le formateur :** votre accès **AWS Academy Learner Lab**.
* **Votre machine :** une VM Ubuntu 24.04 (EC2), **rien que pour vous**, dans votre propre compte Learner Lab. Seul le port 22 (SSH) est ouvert, et seulement depuis les adresses que vous autorisez.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **AWS CloudShell** (le terminal de la console AWS), **PC (PowerShell)**, **Terminal `lab`** ou **Navigateur** (celui de votre PC).

</div>

---

## Contexte Métier

L'équipe de développement de l'Université Horizon s'est formée seule. Elle fait tourner le **Campus Summer Portal** sur son propre cluster **k3s** et le livre avec **Bitbucket Pipelines**. Tout fonctionne… mais rien n'a été pensé pour la sécurité. Les robots d'attaque, désormais pilotés par IA, scannent Internet en continu à la recherche d'API Kubernetes, de sockets Docker et de bases exposées.

Pendant trois jours, vous allez reproduire cette situation sur une machine à vous, **`lab`**, puis la durcir pas à pas. Le cluster est installé **comme l'équipe l'a fait** : k3s avec ses réglages par défaut, sans chiffrement des Secrets ni journal d'audit. Les ateliers suivants corrigent ces manques un par un.

```text
 Navigateur ─► AWS CloudShell ── lancer-lab.sh ──► crée, arrête, redémarre, supprime
                     │
                     └── ssh lab ─────────┐        Machine « lab » (EC2, Ubuntu 24.04)
                                          ▼        ┌──────────────────────────────────────────────┐
 Votre PC                            port 22 seul  │ Docker      k3s (1 nœud : API, SQLite,         │
   PowerShell : ssh lab ─────────────────►         │             Traefik, NetworkPolicies…)         │
   localhost:8080 ── tunnel SSH ─────────►         │   Campus : frontend ─► backend ─► PostgreSQL   │
                                                   │ Trivy · hadolint · kubesec · Checkov · Helm    │
                                                   └──────────────────────────────────────────────┘
          Internet : aucun autre port ouvert (ni 6443, ni 30080, ni 2375)
```

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Budget du Learner Lab</strong></p>

La machine consomme vos crédits AWS tant qu'elle tourne : arrêtez-la **chaque soir** (section « Le soir, le matin, la fin »).

</div>

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* **Tout est donné.** Lancez chaque bloc tel quel, en remplaçant seulement les valeurs entre `< >`.
* Les encadrés **« Résultat attendu »** sont repliés : ouvrez-les **après** avoir lancé les commandes.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si quelque chose ne se passe pas comme prévu.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter (voir l'annexe).

</div>

---

## Exercice 1 : Créer votre machine de lab

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une seule commande crée tout votre environnement ; elle sert aussi chaque matin.
* k3s est installé **avec ses réglages par défaut**, comme dans beaucoup d'équipes : c'est le point de départ du durcissement.

</div>

### Étape 1 : Ouvrir CloudShell

1. Sur **AWS Academy**, ouvrez votre cours **Learner Lab** → **Modules** → **Launch AWS Academy Learner Lab**.
2. Cliquez sur **Start Lab** et attendez que le voyant passe au **vert**.
3. Cliquez sur **AWS**, à gauche du voyant : la console AWS s'ouvre.
4. En haut à droite, vérifiez la région : **N. Virginia** (`us-east-1`).
5. Cliquez sur l'icône **CloudShell** (`>_`) de la barre du haut. Un terminal s'ouvre.

### Étape 2 : Lancer la création

**À faire :** affichez l'adresse publique de votre PC. Elle sera autorisée à se connecter à `lab`.

**PC (PowerShell)**

```powershell
# Affiche l'adresse IP publique de votre PC
(Invoke-WebRequest -UseBasicParsing https://checkip.amazonaws.com).Content
```

**À faire :** lancez la création, en remplaçant `<IP_DE_VOTRE_PC>` par cette adresse. Dans CloudShell, collez avec `Ctrl+Maj+V`.

**AWS CloudShell**

```bash
# Crée la machine « lab » et installe Docker, k3s et les outils de la formation
curl -fsSL https://raw.githubusercontent.com/<COMPTE>/<DEPOT>/main/ateliers/00-Environnement-k3s/scripts/lancer-lab.sh | bash -s -- --ip-pc <IP_DE_VOTRE_PC>
```

L'installation prend environ 10 minutes. **Le formateur commence l'apport suivant pendant ce temps.** Elle est finie à la ligne :

```text
==> Environnement prêt.
```

| Ce que fait la commande | Pourquoi |
| :--- | :--- |
| crée un pare-feu qui n'ouvre que le **port 22**, à CloudShell et à votre PC | aucun service de la formation n'est visible depuis Internet |
| crée la VM, **sans rôle IAM** | une machine volontairement vulnérable ne doit donner aucun droit sur AWS |
| réserve une adresse IP fixe | `ssh lab` marche encore demain matin |
| installe Docker CE, k3s `v1.32.3+k3s1`, Helm, Trivy, hadolint, kubesec, yq, Checkov | les outils des ateliers, en versions épinglées (Docker : dernière version stable) |
| prépare `~/.kube/config` (mode 600) | `kubectl` et `helm` fonctionnent sans `sudo` ; ce fichier donne les pleins pouvoirs sur le cluster |

<details class="tip" markdown>
<summary><strong>Indice : la création échoue ou CloudShell s'est fermé</strong></summary>

* **« AWS refuse l'accès »** : la session du Learner Lab est arrêtée. **Start Lab**, rouvrez CloudShell, puis relancez la commande.
* **CloudShell s'est fermé** : l'installation continue sur `lab`. Rouvrez CloudShell et relancez la même commande : elle affiche le résultat une fois l'installation finie, ou vous dit de regarder le journal.
* **« ne répond pas en SSH »** : relancez la commande. Si cela persiste, ajoutez `--ssh-ouvert` à la fin : SSH accepte alors toutes les adresses, toujours avec une clé obligatoire.
* **« l'installation ne s'est pas terminée »** : elle est peut-être encore en cours ; suivez-la avec `ssh lab tail -f /var/log/installer-lab.log` (`Ctrl+C` pour sortir). Après une erreur de téléchargement, relancez `ssh lab sudo bash /home/ubuntu/formation/ateliers/00-Environnement-k3s/scripts/installer-lab.sh` : les étapes déjà faites sont sautées.

</details>

---

## Exercice 2 : Vérifier la machine et y relier votre PC

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* La seule porte d'entrée de `lab` est SSH, authentifié par **clé** et filtré par **adresse IP**.
* Une entrée `Host lab` sur votre PC remplace une longue commande par `ssh lab`, et sert ensuite aux tunnels.

</div>

### Étape 1 : Vérifier l'environnement

**À faire :** ouvrez un terminal sur `lab`.

**AWS CloudShell**

```bash
# Ouvre une session sur la machine de lab (pour revenir dans CloudShell : exit)
ssh lab
```

**À faire :** lancez le script de vérification, puis regardez le cluster.

**Terminal `lab`**

```bash
# Vérifie chaque outil et l'état du cluster : ✔ ou ✘ sur chaque ligne
bash ~/formation/ateliers/00-Environnement-k3s/scripts/verifier-lab.sh
# Affiche le nœud du cluster
kubectl get nodes -o wide
# Affiche les composants que k3s installe par défaut
kubectl get pods -n kube-system
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Machine : lab   Utilisateur : ubuntu

Outils
  ✔ docker                 Docker version 29.x.x, build …
  ✔ docker sans sudo       le démon répond (groupe docker actif)
  ✔ docker compose         Docker Compose version v2.x.x
  ✔ kubectl                Client Version: v1.32.3+k3s1
  ✔ helm                   v3.16.4+g7877b45
  ✔ trivy                  Version: 0.58.1
  ✔ hadolint               Haskell Dockerfile Linter 2.12.0
  ✔ kubesec                version 2.14.2
  ✔ checkov                3.2.x
  ✔ yq                     yq (https://github.com/mikefarah/yq/) version v4.44.3
  …
Cluster k3s
  ✔ kubeconfig             /home/ubuntu/.kube/config (mode 600)
  ✔ nœud lab               Ready (v1.32.3+k3s1)
  ✔ pods kube-system       7 pods Running ou Completed

Tout est prêt.

NAME   STATUS   ROLES                  AGE   VERSION        INTERNAL-IP    …   CONTAINER-RUNTIME
lab    Ready    control-plane,master   12m   v1.32.3+k3s1   172.31.20.15   …   containerd://2.0.x-k3s…

NAME                                      READY   STATUS      RESTARTS   AGE
coredns-…                                 1/1     Running     0          12m
helm-install-traefik-crd-…                0/1     Completed   0          12m
helm-install-traefik-…                    0/1     Completed   1          12m
local-path-provisioner-…                  1/1     Running     0          12m
metrics-server-…                          1/1     Running     0          12m
svclb-traefik-…                           2/2     Running     0          11m
traefik-…                                 1/1     Running     0          11m
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : une ligne ✘</strong></summary>

* **`docker sans sudo` en ✘** (`permission denied … /var/run/docker.sock`) : votre session a été ouverte pendant l'installation. `exit`, puis `ssh lab`.
* **`kubeconfig` absent** ou **`kubectl` : `The connection to the server localhost:8080 was refused`** : `kubectl` ne trouve pas `~/.kube/config`. Relancez `installer-lab.sh` avec `sudo` (indice de l'exercice 1) : il recopie le fichier. Vérifiez aussi que `echo $KUBECONFIG` affiche `/home/ubuntu/.kube/config` (sinon : reconnectez-vous).
* **`pods kube-system` en ✘** juste après l'installation : les composants démarrent encore. Attendez une minute et relancez le script.
* **Nœud `NotReady`** durablement : `sudo systemctl status k3s` puis `sudo journalctl -u k3s -n 50` ; montrez la sortie au formateur.

</details>

### Étape 2 : Se connecter depuis votre PC

Les applications web des ateliers s'ouvrent dans votre navigateur par un tunnel SSH, qui part de votre PC.

**À faire :** dans la page du Learner Lab, cliquez sur **AWS Details** → **Download PEM**. Le fichier `labsuser.pem` arrive dans **Téléchargements**. Puis rangez-le et déclarez `lab`, en remplaçant `<IP_DE_LAB>` par l'adresse affichée à la fin de l'exercice 1.

**PC (PowerShell)**

```powershell
# Crée le dossier des clés SSH s'il n'existe pas, et y range la clé
mkdir -Force $HOME\.ssh
Move-Item $HOME\Downloads\labsuser.pem $HOME\.ssh\lab.pem
# Ne laisse que la lecture à votre compte (sinon ssh refuse la clé)
icacls $HOME\.ssh\lab.pem /inheritance:r /grant:r "${env:USERNAME}:(R)"
# Ajoute l'entrée « lab » au fichier de configuration SSH (encodage ASCII, sans BOM)
Add-Content -Path $HOME\.ssh\config -Encoding ascii -Value @"

Host lab
  HostName <IP_DE_LAB>
  User ubuntu
  IdentityFile ~/.ssh/lab.pem
  ServerAliveInterval 60
"@
# Se connecte avec le nom court (répondez yes à la première connexion)
ssh lab
```

L'invite devient `ubuntu@lab`. Les blocs **Terminal `lab`** des ateliers se tapent ici, ou dans la session ouverte depuis CloudShell : c'est la même machine.

<details class="tip" markdown>
<summary><strong>Indice : la connexion depuis le PC échoue</strong></summary>

* **`Connection timed out`** : votre adresse a changé (VPN, partage de connexion) ou votre réseau bloque le port 22. Relancez la commande de l'exercice 1 avec votre adresse actuelle. Si cela ne suffit pas, travaillez dans CloudShell : seuls les affichages dans le navigateur du PC vous manqueront.
* **`UNPROTECTED PRIVATE KEY FILE`** ou **`bad permissions`** : relancez la ligne `icacls`.
* **`Permission denied (publickey)`** : le fichier vient d'un autre Learner Lab, ou le navigateur l'a nommé `labsuser (1).pem`. Retéléchargez-le.

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

Le cluster de `lab` est un k3s **standard** : ce que vous réglerez ici (fichier `/etc/rancher/k3s/config.yaml`, `registries.yaml`, NetworkPolicies, audit) se reporte tel quel sur vos serveurs.

| | `lab` (formation) | Une production k3s typique |
| :--- | :--- | :--- |
| Nœuds | **1** nœud, à la fois serveur (plan de contrôle) et agent (charge de travail) | plusieurs nœuds : 1 ou 3 serveurs, et des agents |
| Base du cluster | **SQLite** : `/var/lib/rancher/k3s/server/db/state.db` | **etcd embarqué** (`--cluster-init`, 3 serveurs pour la haute disponibilité) ou base externe (PostgreSQL, MySQL) |
| Identique | même binaire, mêmes composants par défaut (containerd, Flannel, kube-router pour les NetworkPolicies, Traefik, ServiceLB, CoreDNS, local-path), même emplacement des fichiers (`/etc/rancher/k3s/`, `/var/lib/rancher/k3s/`), même jeton de jonction des nœuds (`/var/lib/rancher/k3s/server/token`) | |
| Différent | les manipulations qui touchent la base (chiffrement des Secrets, sauvegarde) se font sur **chaque serveur**, et l'API (port 6443) est joignable par les agents | |

Les ateliers vous demanderont régulièrement : « et dans votre cluster ? ». Notez dès maintenant la version de k3s de votre production (`kubectl get nodes`) : vous la comparerez à l'Atelier 13.

</div>

---

## Exercice 3 : Test de fumée : le Campus dans votre navigateur

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le cluster déploie une vraie application à trois composants : il est prêt pour les ateliers.
* Un **tunnel SSH** amène une page web du cluster jusqu'au navigateur de votre PC, **sans ouvrir aucun port** sur Internet.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : pourquoi un tunnel plutôt qu'un port ouvert</strong></p>

Le Campus est publié sur le **NodePort 30080** de `lab`. Le plus simple serait d'ouvrir ce port dans le groupe de sécurité AWS et de taper `http://<IP>:30080`. Ce serait une erreur :

* des robots balaient **toute** la plage d'adresses IPv4 d'Internet en quelques minutes, et des outils pilotés par IA enchaînent seuls découverte, identification du logiciel et tentative d'exploitation ;
* le fichier de départ du Campus, volontairement non sécurisé, publie aussi **PostgreSQL** sur le NodePort 30432, avec un mot de passe faible : ouvert sur Internet, il serait attaqué avant la fin de l'atelier.

```text
 PC : navigateur ── http://localhost:8080
                        │  (le port 8080 du PC entre dans le tunnel)
                        ▼
                 ssh -L 8080:localhost:30080 lab   ══ chiffré, port 22, votre IP seule ══►  lab : localhost:30080 ─► Campus
```

Le tunnel réutilise la seule porte ouverte (SSH, déjà authentifiée par votre clé) : rien de plus n'est exposé.

</div>

### Étape 1 : Déployer le Campus

**À faire :** déployez le fichier de départ du Campus et attendez que ses trois pods soient prêts (le backend Spring Boot met environ une minute).

**Terminal `lab`**

```bash
# Déploie le Campus « tel qu'en production » (volontairement non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Attend que tous les pods du namespace campus soient prêts (3 minutes au plus)
kubectl wait --for=condition=Ready pods --all -n campus --timeout=180s
# Affiche les pods et les services
kubectl get pods,svc -n campus
# Interroge le frontend depuis lab : titre de la page
curl -s localhost:30080 | grep -i "<title>"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
pod/campus-backend-…    condition met
pod/campus-frontend-…   condition met
pod/campus-postgres-…   condition met
NAME                                   READY   STATUS    RESTARTS   AGE
pod/campus-backend-6d9…                1/1     Running   0          75s
pod/campus-frontend-5c4…               1/1     Running   0          75s
pod/campus-postgres-7b8…               1/1     Running   0          75s

NAME                      TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)          AGE
service/campus-backend    ClusterIP   10.43.120.17    <none>        8080/TCP         75s
service/campus-frontend   NodePort    10.43.88.201    <none>        8080:30080/TCP   75s
service/campus-postgres   NodePort    10.43.15.64     <none>        5432:30432/TCP   75s
  <title>Campus Summer Portal</title>
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : <code>kubectl wait</code> expire (<code>timed out</code>)</strong></summary>

Regardez l'état des pods : `kubectl get pods -n campus`. `ContainerCreating` ou `ErrImagePull` : l'image se télécharge encore ou Docker Hub limite les téléchargements ; attendez une minute et relancez `kubectl wait`. `CrashLoopBackOff` sur le backend : il a démarré avant PostgreSQL ; il redémarre seul, relancez `kubectl wait`.

</details>

### Étape 2 : Ouvrir le Campus par un tunnel SSH

**À faire :** ouvrez une **seconde** fenêtre PowerShell sur votre PC et créez le tunnel. Laissez cette fenêtre ouverte : le tunnel vit tant qu'elle vit.

**PC (PowerShell)** (nouvelle fenêtre)

```powershell
# Relie le port 8080 du PC au port 30080 de lab, sans ouvrir de terminal (-N)
ssh -N -L 8080:localhost:30080 lab
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `-L 8080:localhost:30080` | ce qui arrive sur le port **8080 du PC** est transporté dans SSH, puis livré à `localhost:30080` **vu depuis `lab`** |
| `-N` | n'ouvre pas de terminal : la fenêtre ne sert qu'au tunnel (elle reste « muette ») |
| `lab` | l'entrée de votre `~/.ssh/config` : adresse, utilisateur et clé |

**Navigateur**

Ouvrez <http://localhost:8080> : la page **Campus Summer Portal** s'affiche, avec les stages et les candidatures lus dans la base. Fermez ensuite le tunnel avec `Ctrl+C` dans sa fenêtre.

<details class="tip" markdown>
<summary><strong>Indice : la page ne s'ouvre pas</strong></summary>

* **`bind [127.0.0.1]:8080: Address already in use`** : un logiciel de votre PC utilise déjà le port 8080. Prenez-en un autre : `ssh -N -L 18080:localhost:30080 lab`, puis <http://localhost:18080>.
* **La page s'affiche sans données** : le backend démarre encore ; rechargez dans 30 secondes.
* **Rien ne répond** : la fenêtre du tunnel a-t-elle été fermée ? `curl -s localhost:30080` répond-il sur `lab` ?

</details>

### Étape 3 : Supprimer le Campus

**À faire :** supprimez le namespace `campus` : chaque atelier redéploie ce dont il a besoin.

**Terminal `lab`**

```bash
# Supprime le namespace campus et tout ce qu'il contient
kubectl delete namespace campus
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Citez deux services du Campus qui seraient joignables depuis Internet si l'on ouvrait la plage des NodePorts (30000-32767) dans le groupe de sécurité.
2. Dans votre production, comment vos développeurs accèdent-ils aux interfaces d'administration (Grafana, base de données, tableau de bord) ? Par un port ouvert, un VPN, un tunnel ?

</div>

---

## Le soir, le matin, la fin

Ces commandes se lancent dans **AWS CloudShell** (invite `~ $`), jamais dans le terminal `lab`.

### Le soir : arrêter

**AWS CloudShell**

```bash
# Arrête la machine : disque, cluster et fichiers sont conservés
curl -fsSL https://raw.githubusercontent.com/<COMPTE>/<DEPOT>/main/ateliers/00-Environnement-k3s/scripts/lancer-lab.sh | bash -s -- --stop
```

### Le matin : redémarrer

**Start Lab** (voyant vert), lien **AWS**, puis CloudShell en `us-east-1`.

**AWS CloudShell**

```bash
# Redémarre la machine, autorise l'adresse du jour de votre PC et met à jour les ateliers
curl -fsSL https://raw.githubusercontent.com/<COMPTE>/<DEPOT>/main/ateliers/00-Environnement-k3s/scripts/lancer-lab.sh | bash -s -- --ip-pc <IP_DE_VOTRE_PC>
```

Au redémarrage, **Docker et k3s repartent seuls** (services systemd) : le cluster, les namespaces et les objets créés la veille sont toujours là. Ce qui est perdu ou à refaire :

| Conservé | Perdu ou à relancer |
| :--- | :--- |
| fichiers de `/home/ubuntu` (dépôt, livrables `.md`), images Docker, objets Kubernetes, volumes persistants | contenu de `/tmp` ; conteneurs Docker **arrêtés** (pas supprimés : `docker start <nom>` les relance) ; `kubectl port-forward` et tunnels SSH ; variables tapées dans le terminal (`export …`) ; données d'un volume `emptyDir` si le pod est recréé |

### Fin de formation : récupérer, puis tout supprimer

**À faire :** copiez d'abord vos livrables sur votre PC.

**PC (PowerShell)**

```powershell
# Copie le dossier ~/livrables de lab dans le dossier courant du PC
scp -r lab:~/livrables .
```

**À faire :** supprimez la machine, son adresse IP et son pare-feu. **C'est définitif**, et aucune confirmation n'est demandée.

**AWS CloudShell**

```bash
# Supprime définitivement votre environnement
curl -fsSL https://raw.githubusercontent.com/<COMPTE>/<DEPOT>/main/ateliers/00-Environnement-k3s/scripts/lancer-lab.sh | bash -s -- --destroy
```

---

## À retenir

* `lab` n'expose **que SSH**, authentifié par clé et filtré par adresse IP ; toutes les interfaces web passent par un **tunnel SSH** (`ssh -N -L <port PC>:localhost:<port lab> lab`).
* Un port ouvert sur Internet est découvert en **minutes** par des robots, aujourd'hui pilotés par IA : n'exposer que le strict nécessaire est la première mesure de sécurité.
* Le cluster est un **k3s par défaut**, comme en production : un nœud, base SQLite, Traefik, NetworkPolicies, **sans** chiffrement des Secrets **ni** journal d'audit (Ateliers 06 et 11).
* `~/.kube/config` donne **les pleins pouvoirs** sur le cluster : mode 600, jamais copié ni versionné.
* **Une seule commande**, dans CloudShell, crée la machine et la redémarre le matin ; `--stop` l'arrête le soir, `--destroy` la supprime.

L'environnement est prêt, mais volontairement **tel qu'une équipe autoformée le laisse** : `ubuntu` est root sans `sudo` grâce au groupe `docker`, le Campus tourne en root avec une base publiée sur un NodePort. L'Atelier 01 commence par comprendre ce qui sépare (ou non) un conteneur de l'hôte.

---

## Critères de Validation (Checklist)

- [ ] Dans CloudShell, la commande s'est terminée par `==> Environnement prêt.`
- [ ] `ssh lab` ouvre une session `ubuntu@lab`, depuis CloudShell **et** depuis votre PC.
- [ ] `verifier-lab.sh` se termine par `Tout est prêt.`
- [ ] `kubectl get nodes` affiche `lab` en `Ready`, version `v1.32.3+k3s1`.
- [ ] Le Campus s'est affiché dans le navigateur du PC à l'adresse `http://localhost:8080`, par tunnel SSH.
- [ ] `kubectl get namespace campus` répond `NotFound` (le namespace a été supprimé).

---

## Annexe : l'éditeur `micro`

Les ateliers modifient des fichiers sur `lab` avec **`micro`**, un éditeur dans le terminal qui reprend les raccourcis de Windows.

**Terminal `lab`**

```bash
# Ouvre (ou crée) un fichier dans micro
micro essai.txt
```

| Action | Raccourci |
| :--- | :--- |
| Enregistrer | `Ctrl+S` |
| Quitter | `Ctrl+Q` |
| Copier, couper, coller (dans micro) | `Ctrl+C`, `Ctrl+X`, `Ctrl+V` |
| Coller un texte copié dans le navigateur | clic droit dans le terminal (Windows Terminal, MobaXterm) ou `Ctrl+Maj+V` |
| Chercher | `Ctrl+F` |
| Annuler | `Ctrl+Z` |
| Tout sélectionner | `Ctrl+A` |

L'installation a réglé `micro` pour la formation : un texte collé garde son indentation, `micro` n'ajoute pas tout seul de guillemets ni de parenthèses, et la touche `Tab` insère 2 espaces (YAML refuse les tabulations).

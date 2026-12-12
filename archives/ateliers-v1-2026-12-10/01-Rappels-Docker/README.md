# Atelier 01 : Rappels Docker par la pratique : processus, isolation, images et daemon

### Objectifs Pédagogiques :
* **Montrer** qu'un conteneur est un simple processus de l'hôte, isolé par des **namespaces**, limité par des **cgroups** et bridé par des **capabilities** et **seccomp**.
* **Provoquer** puis **lire** une limite de ressources atteinte (`OOMKilled`, fork refusé).
* **Construire** une image, **lire** ses couches, **exploiter** le cache, et **distinguer** image, conteneur, couche d'écriture et volume ; **désigner** une image par son tag ou par son **digest**.
* **Constater** les deux risques Docker les plus répandus en production : un port publié sur toutes les interfaces, et l'accès au socket Docker, qui équivaut à être root sur l'hôte.

> Programme Dawan CYB102776-F : rappels pour le Module 1 « Comprendre les risques et principes de sécurité des conteneurs » et le Module 2 « Sécuriser les images, registres et exécutions Docker » · Objectifs 1 et 2 · Durée : 60 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne et `docker info` répond **sans** `sudo`.
* **Atelier autonome :** il n'utilise que Docker, pas le cluster. L'étape 0 copie les fichiers de départ dans `~/atelier01`.
* **Mode :** **tout est donné**, sauf le Dockerfile de l'exercice 4, que vous complétez.
* Cet atelier **observe** ; il ne durcit rien encore. Le durcissement (utilisateur non root, capabilities retirées, système de fichiers en lecture seule…) est le sujet de l'Atelier 04.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **Terminal `lab`** ou **PC (PowerShell)**.

</div>

---

## Contexte Métier

L'équipe de développement de l'Université Horizon utilise Docker tous les jours : elle construit les images du Campus Summer Portal, les teste avec `docker compose`, puis les envoie sur son cluster k3s par Bitbucket Pipelines. Docker « marche ». Mais personne dans l'équipe ne sait dire **ce qui sépare un conteneur de l'hôte**, ni ce qu'un attaquant obtient s'il prend la main sur un conteneur, sur le compte de déploiement ou sur le socket Docker.

Or les robots d'attaque, désormais pilotés par IA, cherchent précisément cela : des ports Docker ouverts, des conteneurs lancés en root, des sockets exposés. Avant de durcir quoi que ce soit, vous allez **voir** de vos yeux où passe la frontière.

```text
                       Machine « lab » (un seul noyau Linux)
 ┌──────────────────────────────────────────────────────────────────────────┐
 │  docker (client) ──► /var/run/docker.sock ──► dockerd (root) ──► containerd ──► runc
 │                                                                       │
 │   ┌──────────────┐  ┌──────────────┐   processus « ordinaires »       │
 │   │ conteneur A  │  │ conteneur B  │◄── isolés (namespaces), limités ◄┘
 │   │ sleep 3600   │  │ nginx        │    (cgroups), bridés (capabilities,
 │   └──────────────┘  └──────────────┘    seccomp)
 │                    NOYAU PARTAGÉ (le même pour tous)
 └──────────────────────────────────────────────────────────────────────────┘
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **Tout est donné.** Lancez chaque bloc tel quel, puis lisez ce qu'il affiche : c'est la sortie qui compte, pas la commande.
* Les encadrés **« Comprendre … »** reprennent l'apport qui précède : parcourez-les, et revenez-y après la formation.
* Les manipulations marquées **facultatif** sont hors des 60 minutes : sautez-les si vous prenez du retard, rien n'en dépend ensuite.
* Les encadrés **« Résultat attendu »** sont repliés : ouvrez-les **après** avoir lancé les commandes. Vos numéros (PID, identifiants, adresses) seront différents.
* Les encadrés **« Indice »** donnent une piste, jamais la réponse.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer le terminal `lab` (2 min)

**À faire :** connectez-vous à `lab`, vérifiez que Docker répond sans `sudo`, puis copiez les fichiers de départ.

**PC (PowerShell)**

```powershell
# Ouvre un terminal sur la machine de lab
ssh lab
```

**Terminal `lab`**

```bash
# Vérifie que le démon Docker répond sans sudo (groupe docker actif)
docker info --format 'Docker {{.ServerVersion}}, cgroups v{{.CgroupVersion}}'
# Copie les fichiers de départ de l'atelier dans ~/atelier01
cp -r ~/formation/ateliers/01-Rappels-Docker/starter ~/atelier01
# Se place dans ce dossier
cd ~/atelier01
# Liste les fichiers : un Dockerfile à compléter et une page HTML
ls
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Docker 29.x.x, cgroups v2
Dockerfile  index.html
```

</details>

Si `docker info` répond `permission denied … docker.sock`, vous ne vous êtes pas reconnecté depuis l'installation : `exit`, puis `ssh lab`.

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** supprimez les conteneurs, les images, le volume et le dossier de l'atelier, puis reprenez l'étape 0.

**Terminal `lab`**

```bash
# Supprime les conteneurs de l'atelier (les messages « No such container » sont normaux)
docker rm -f isole gourmand web1 web2 expose 2>/dev/null
# Supprime les images construites et le volume de l'atelier
docker rmi atelier01/annonces:1.0 atelier01/annonces:1.1 2>/dev/null
docker volume rm notes 2>/dev/null
# Supprime le dossier de travail
rm -rf ~/atelier01
```

</details>

---

## Exercice 1 : Un conteneur est un processus (12 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un conteneur n'est **pas** une petite machine virtuelle : c'est un processus Linux de l'hôte, visible avec `ps`, lancé en root par défaut.
* Ce processus voit un monde à part (son nom d'hôte, son réseau, ses processus) grâce aux **namespaces** ; mais il tourne sur le **même noyau** que l'hôte.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : conteneur ou machine virtuelle ?</strong></p>

```text
      MACHINES VIRTUELLES                         CONTENEURS
 ┌─────────┐ ┌─────────┐ ┌─────────┐      ┌─────────┐ ┌─────────┐ ┌─────────┐
 │  App A  │ │  App B  │ │  App C  │      │  App A  │ │  App B  │ │  App C  │
 │ biblio. │ │ biblio. │ │ biblio. │      │ biblio. │ │ biblio. │ │ biblio. │
 │ NOYAU A │ │ NOYAU B │ │ NOYAU C │      └────┬────┘ └────┬────┘ └────┬────┘
 └────┬────┘ └────┬────┘ └────┬────┘           └─── namespaces + cgroups ┘
 ┌────┴───────────┴───────────┴────┐      ┌─────────────────────────────────┐
 │  Hyperviseur (frontière matérielle)│   │  UN SEUL NOYAU, partagé par tous │
 └─────────────────────────────────┘      └─────────────────────────────────┘
```

| | Machine virtuelle | Conteneur |
| :--- | :--- | :--- |
| Ce qui est isolé | Une machine entière, avec **son** noyau | Un **processus**, sur le noyau de l'hôte |
| Frontière | Matérielle (hyperviseur, instructions CPU dédiées) | **Logique** : des réglages du noyau |
| Démarrage, poids | Dizaines de secondes, Go | Moins d'une seconde, Mo |
| Si l'attaquant trouve une faille du noyau | Il reste dans **sa** VM | Il atteint **l'hôte et tous les conteneurs** (évasion, *container breakout*) |

Une analogie : une VM est une **maison** (murs, compteur, porte à soi) ; un conteneur est une **chambre dans une colocation** : une porte fermée et un loyer limité, mais la plomberie et le tableau électrique (le noyau) sont communs. Une fuite dans la plomberie inonde toutes les chambres.

Trois mécanismes du noyau fabriquent la « chambre » :

| Mécanisme | Répond à la question | Exemples | Atelier où on le règle |
| :--- | :--- | :--- | :--- |
| **Namespaces** | Que **voit**-il ? | `pid` (ses processus), `net` (son IP, ses ports), `mnt` (ses fichiers), `uts` (son nom d'hôte), `ipc`, `user` (ses utilisateurs), `cgroup` | 01 (voir), 04, 07 (`hostPID`, `hostNetwork` interdits) |
| **cgroups** | Que peut-il **consommer** ? | mémoire, CPU, nombre de processus, E/S disque | 01 (exercice 2), 04, 07 (`requests` / `limits`) |
| **Capabilities, seccomp, AppArmor** | Que peut-il **faire** ? | droits de root découpés en ~40 morceaux ; liste des appels système autorisés | 01 (exercice 3), 04, 07 (`capabilities.drop: ["ALL"]`, `seccompProfile`) |

</div>

### Étape 1 : Voir le conteneur depuis l'hôte

**À faire :** lancez un conteneur qui ne fait qu'attendre, puis retrouvez-le dans la liste des processus **de l'hôte**.

**Terminal `lab`**

```bash
# Lance en arrière-plan (-d) un conteneur nommé isole qui attend une heure
docker run -d --name isole alpine:3.20 sleep 3600
# Récupère le PID, sur l'hôte, du processus principal du conteneur
PID=$(docker inspect -f '{{.State.Pid}}' isole)
echo "PID sur l'hôte : $PID"
# Affiche ce processus comme n'importe quel autre : utilisateur, PID, parent, commande
ps -o user,pid,ppid,cmd -p "$PID"
# Affiche son parent : le « shim » de containerd, qui surveille le conteneur
ps -o pid,cmd -p "$(ps -o ppid= -p "$PID")"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
PID sur l'hôte : 4321
USER         PID    PPID CMD
root        4321    4298 sleep 3600
    PID CMD
   4298 /usr/bin/containerd-shim-runc-v2 -namespace moby -id 8f2c… -address /run/containerd/containerd.sock
```

</details>

### Étape 2 : Lister ses namespaces

**À faire :** listez les namespaces du processus, puis comparez deux d'entre eux avec ceux de l'hôte (le PID 1 de l'hôte est `systemd`).

**Terminal `lab`**

```bash
# Liste les namespaces dans lesquels vit le processus du conteneur
sudo lsns -p "$PID"
# Namespace réseau : celui du conteneur, puis celui de l'hôte (PID 1)
sudo readlink /proc/"$PID"/ns/net /proc/1/ns/net
# Namespace utilisateur : celui du conteneur, puis celui de l'hôte
sudo readlink /proc/"$PID"/ns/user /proc/1/ns/user
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
        NS TYPE   NPROCS   PID USER COMMAND
4026531834 time      130     1 root /sbin/init
4026531837 user      130     1 root /sbin/init
4026532301 mnt         1  4321 root sleep 3600
4026532302 uts         1  4321 root sleep 3600
4026532303 ipc         1  4321 root sleep 3600
4026532304 pid         1  4321 root sleep 3600
4026532306 net         1  4321 root sleep 3600
4026532370 cgroup      1  4321 root sleep 3600
net:[4026532306]
net:[4026531840]
user:[4026531837]
user:[4026531837]
```

Les numéros diffèrent pour `net` (un réseau à part) ; ils sont **identiques** pour `user` : le conteneur partage les utilisateurs de l'hôte.

</details>

### Étape 3 : Comparer l'intérieur et l'extérieur

**À faire :** posez les mêmes questions dans le conteneur (`docker exec`) et sur l'hôte.

**Terminal `lab`**

```bash
# Dans le conteneur : nom d'hôte, adresses réseau, processus visibles, version du noyau
docker exec isole hostname
docker exec isole ip addr
docker exec isole ps
docker exec isole uname -r
# Sur l'hôte : les mêmes questions
hostname
ip -br addr
ps -e --no-headers | wc -l
uname -r
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
8f2c1d0a9b7e                                  ← nom d'hôte = identifiant court du conteneur
1: lo: <LOOPBACK,UP,LOWER_UP> … inet 127.0.0.1/8
2: eth0@if12: <BROADCAST,MULTICAST,UP,LOWER_UP> … inet 172.17.0.2/16
PID   USER     TIME  COMMAND
    1 root      0:00 sleep 3600                ← « sleep » se croit PID 1
    7 root      0:00 ps
6.8.0-1021-aws                                 ← noyau du conteneur…
lab
lo        UNKNOWN  127.0.0.1/8 ::1/128
ens5      UP       172.31.20.15/20 …
docker0   UP       172.17.0.1/16 …
cni0      UP       10.42.0.1/24 …              ← réseau des pods k3s
…
187                                           ← processus visibles sur l'hôte
6.8.0-1021-aws                                 ← … identique à celui de l'hôte
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans le conteneur, `sleep` a le PID 1 ; sur l'hôte, il a le PID noté à l'étape 1. Quel namespace explique cette différence ?
2. `uname -r` donne la même réponse dedans et dehors. Qu'en déduisez-vous si une faille est publiée dans le noyau Linux de `lab` ?
3. Sous quel utilisateur de **l'hôte** tourne le processus du conteneur ? Qu'est-ce que cela laisse craindre, sachant que le namespace `user` est partagé ?

</div>

---

## Exercice 2 : Les cgroups limitent ce qu'il consomme (7 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* **Par défaut, un conteneur n'a aucune limite** : il peut prendre toute la mémoire ou créer des milliers de processus, et faire tomber l'hôte (déni de service, minage de cryptomonnaie).
* Une limite est un simple fichier du cgroup ; quand elle est atteinte, le noyau tue (mémoire) ou refuse (processus).

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : les cgroups</strong></p>

Un **cgroup** (*control group*) est un compteur que le noyau tient pour un groupe de processus, avec un plafond. Docker crée un cgroup par conteneur ; Kubernetes en crée un par pod et par conteneur.

| Option `docker run` | Fichier du cgroup (v2) | Équivalent Kubernetes | Quand le plafond est atteint |
| :--- | :--- | :--- | :--- |
| `--memory 64m` | `memory.max` | `resources.limits.memory` | le noyau **tue** le processus : `OOMKilled`, code 137 |
| `--cpus 0.5` | `cpu.max` | `resources.limits.cpu` | le processus est **ralenti** (*throttling*), jamais tué |
| `--pids-limit 20` | `pids.max` | réglage du kubelet (`podPidsLimit`) | le noyau **refuse** de créer un processus de plus |

Une analogie : le cgroup est le **disjoncteur** de la chambre. Sans disjoncteur, un radiateur en trop fait sauter le compteur de toute la colocation.

</div>

**À faire :** lisez la limite mémoire d'un conteneur sans option, puis avec `--memory 64m`.

**Terminal `lab`**

```bash
# Limite mémoire d'un conteneur lancé SANS option
docker run --rm alpine:3.20 cat /sys/fs/cgroup/memory.max
# Limite mémoire d'un conteneur lancé avec --memory 64m (en octets)
docker run --rm --memory 64m alpine:3.20 cat /sys/fs/cgroup/memory.max
```

**À faire :** lancez un programme qui dévore la mémoire dans un conteneur limité à 64 Mo, puis demandez à Docker pourquoi il s'est arrêté.

**Terminal `lab`**

```bash
# « tail /dev/zero » lit un flux sans fin de zéros et garde tout en mémoire
#   --memory 64m --memory-swap 64m : 64 Mo de mémoire, et pas de swap en plus
docker run --name gourmand --memory 64m --memory-swap 64m alpine:3.20 tail /dev/zero
# Affiche si le noyau l'a tué pour dépassement mémoire, et son code de sortie
docker inspect -f 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}' gourmand
```

**À faire (facultatif, 2 min) :** limitez le nombre de processus à 20, puis tentez d'en créer 50 (une « fork bomb » bornée, sans danger : chaque processus attend 5 secondes et s'arrête).

**Terminal `lab`**

```bash
# Tente de créer 50 processus « sleep 5 » dans un conteneur limité à 20 processus
docker run --rm --pids-limit 20 alpine:3.20 sh -c 'for i in $(seq 1 50); do sleep 5 & done; wait'
# Même commande sans limite : aucun message d'erreur
docker run --rm alpine:3.20 sh -c 'for i in $(seq 1 50); do sleep 5 & done; wait'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
max
67108864
OOMKilled=true ExitCode=137
sh: can't fork: Resource temporarily unavailable
```

La première commande `tail` ne rend la main qu'une fois tuée (quelques secondes). La seconde boucle, sans limite, se termine au bout de 5 secondes sans rien afficher.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Que vaut `memory.max` sans option ? Que se passerait-il sur `lab` si le Campus avait une fuite mémoire, ou si un attaquant y lançait un mineur de cryptomonnaie ?
2. Le code de sortie 137 vaut 128 + 9. Quel signal le noyau a-t-il envoyé ? Où verrez-vous la même information dans Kubernetes ?

</div>

---

## Exercice 3 : Les capabilities limitent ce qu'il peut faire (10 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* « root » dans un conteneur n'a pas tous les pouvoirs de root : Docker ne lui laisse que **14 capabilities** sur une quarantaine, et seccomp filtre ses appels système.
* Mais c'est bien l'**UID 0 de l'hôte** : si l'isolation cède (faille, volume mal monté, option `--privileged`), l'attaquant est root sur la machine.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : capabilities et seccomp</strong></p>

Historiquement, Linux connaît deux catégories : root (UID 0), qui peut tout, et les autres. Les **capabilities** découpent les pouvoirs de root en une quarantaine de morceaux, attribuables séparément :

| Capability | Ce qu'elle permet | Laissée par Docker ? |
| :--- | :--- | :---: |
| `CAP_CHOWN` | changer le propriétaire de n'importe quel fichier | oui |
| `CAP_NET_RAW` | fabriquer des paquets réseau bruts (`ping`, mais aussi usurpation ARP) | oui |
| `CAP_NET_BIND_SERVICE` | écouter sur un port inférieur à 1024 | oui |
| `CAP_SETUID` / `CAP_SETGID` | changer d'utilisateur | oui |
| `CAP_SYS_ADMIN` | monter des systèmes de fichiers, et une centaine d'autres choses : « le nouveau root » | **non** |
| `CAP_NET_ADMIN` | modifier les interfaces, les routes, le pare-feu | **non** |
| `CAP_SYS_PTRACE` | espionner un autre processus | **non** |

**Seccomp** ajoute un second filtre : la liste des **appels système** (les demandes au noyau) autorisés. Le profil par défaut de Docker en bloque plusieurs dizaines (`reboot`, `mount`, chargement de modules du noyau…).

Une analogie : root est un **passe-partout** ; les capabilities sont le trousseau découpé en clés séparées ; Docker ne confie au conteneur que 14 clés. Le principe du **moindre privilège** consiste à ne lui laisser que celles dont il a besoin, souvent **aucune** (`--cap-drop ALL`).

</div>

### Étape 1 : Lire les capabilities d'un conteneur par défaut

**Terminal `lab`**

```bash
# Capabilities (Cap*) et mode seccomp du processus principal d'un conteneur par défaut
docker run --rm alpine:3.20 grep -E '^(CapEff|Seccomp):' /proc/1/status
# Traduit le masque hexadécimal en noms de capabilities (outil capsh, sur l'hôte)
capsh --decode=00000000a80425fb
# Pour comparer : capabilities d'un processus root de l'hôte
sudo grep CapEff /proc/self/status
```

| Ligne | Lecture |
| :--- | :--- |
| `CapEff` | les capabilities **effectives**, sous forme de masque : un bit par capability |
| `Seccomp: 2` | un filtre seccomp est actif (0 = aucun filtre) |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
CapEff:	00000000a80425fb
Seccomp:	2
0x00000000a80425fb=cap_chown,cap_dac_override,cap_fowner,cap_fsetid,cap_kill,cap_setgid,cap_setuid,cap_setpcap,cap_net_bind_service,cap_net_raw,cap_sys_chroot,cap_mknod,cap_audit_write,cap_setfcap
CapEff:	000001ffffffffff
```

</details>

### Étape 2 : Tout retirer, puis tout donner

**À faire :** comparez la même action (`chown`, réservée à root) dans un conteneur par défaut et dans un conteneur sans aucune capability ; puis regardez ce que donne `--privileged`.

**Terminal `lab`**

```bash
# Conteneur par défaut : root change le propriétaire de /tmp (aucun message = réussite)
docker run --rm alpine:3.20 sh -c 'chown nobody /tmp && echo "chown : réussi"'
# Conteneur sans aucune capability : toujours root (id), mais chown est refusé
docker run --rm --cap-drop ALL alpine:3.20 sh -c 'id; grep CapEff /proc/1/status; chown nobody /tmp'
# Conteneur --privileged : toutes les capabilities ET plus de filtre seccomp
docker run --rm --privileged alpine:3.20 grep -E '^(CapEff|Seccomp):' /proc/1/status
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
chown : réussi
uid=0(root) gid=0(root) groups=0(root),…
CapEff:	0000000000000000
chown: /tmp: Operation not permitted
CapEff:	000001ffffffffff
Seccomp:	0
```

</details>

### Étape 3 (facultative, 2 min) : Root dans le conteneur, root sur l'hôte

**À faire :** vérifiez qui est le propriétaire, **sur l'hôte**, d'un fichier créé par le conteneur `isole`.

**Terminal `lab`**

```bash
# Le conteneur isole (root) crée un fichier dans sa propre arborescence
docker exec isole touch /preuve-root
# Retrouve ce fichier depuis l'hôte, via la racine du processus, et affiche son propriétaire
sudo ls -ln /proc/"$PID"/root/preuve-root
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
-rw-r--r-- 1 0 0 0 déc. 10 10:12 /proc/4321/root/preuve-root
```

Propriétaire `0` : l'UID 0 de l'hôte, c'est-à-dire root. Sans *user namespace* (désactivé par défaut dans Docker comme dans k3s), il n'y a **aucune traduction** entre le root du conteneur et celui de l'hôte.

</details>

<details class="tip" markdown>
<summary><strong>Indice : <code>$PID</code> est vide</strong></summary>

Vous avez ouvert un nouveau terminal : la variable est perdue. Refaites `PID=$(docker inspect -f '{{.State.Pid}}' isole)`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Avec `--cap-drop ALL`, le conteneur est toujours `uid=0(root)`, mais `chown` échoue. Qu'est-ce qui décide vraiment des pouvoirs d'un processus : son UID ou ses capabilities ?
2. Une documentation d'outil de supervision vous demande de lancer son agent avec `--privileged`. Que lui donnez-vous exactement ? Quel est l'équivalent dans un manifest Kubernetes ?

</div>

---

## Exercice 4 : L'image, ses couches et son identité (17 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une image est une **pile de couches en lecture seule** ; un conteneur y ajoute **une couche d'écriture**, propre à lui et perdue à sa suppression. Les données durables vont dans un **volume**.
* Ce qui entre dans une couche **y reste**, même effacé plus loin : c'est la source des secrets qui fuient dans les images (Atelier 04).
* Un **tag** est une étiquette **déplaçable** ; un **digest** est l'empreinte **immuable** du contenu.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : image, couches, conteneur, volume</strong></p>

```text
 Dockerfile                                Image atelier01/annonces:1.0
 ──────────                                ────────────────────────────────────────────
 FROM nginx:1.27-alpine        ────►  ┌──────────────────────────────────┐
 RUN apk add --no-cache curl   ────►  │ couche 3 : index.html             │ lecture
 COPY index.html …             ────►  │ couche 2 : curl et ses biblio.    │ seule,
                                      │ couches 1 : Alpine + Nginx (base) │ partagées
                                      └──────────────────────────────────┘
                     docker run ×2           │                   │
                                ┌────────────┴───┐   ┌───────────┴────┐
                                │ couche d'écri- │   │ couche d'écri- │  une par conteneur,
                                │ ture de web1   │   │ ture de web2   │  supprimée avec lui
                                └────────────────┘   └────────────────┘
                                         │
                                  volume « notes » ◄── hors des couches, survit au conteneur
```

| Notion | Ce que c'est | Enjeu de sécurité |
| :--- | :--- | :--- |
| **Image** | Un modèle figé : couches + métadonnées (commande, utilisateur, ports, variables) | Tout ce qui est dans une couche est **publié** avec l'image, même « supprimé » ensuite |
| **Couche** | Le résultat d'une instruction `RUN`, `COPY` ou `ADD` : les fichiers ajoutés, modifiés, effacés | Chaque paquet ajouté est une surface d'attaque (et des CVE) de plus |
| **Cache** | Docker réutilise une couche tant que l'instruction et tout ce qui la précède n'ont pas changé | Un `RUN apt-get update` en cache peut garder des paquets **anciens** : reconstruire régulièrement |
| **Conteneur** | Une image + une couche d'écriture + un processus | Un attaquant peut modifier les fichiers du conteneur (page web, binaire) : d'où le système de fichiers **en lecture seule** |
| **Volume** | Un dossier géré par Docker, monté dans le conteneur | Survit au conteneur : on y met les données, jamais le code ; il peut contenir des données sensibles |
| **Tag** (`nginx:1.27-alpine`) | Un nom choisi par l'éditeur, qu'il peut **réattribuer** à tout moment | Le contenu derrière un tag peut changer (mise à jour… ou compromission du registre) |
| **Digest** (`nginx@sha256:6564…`) | L'empreinte SHA-256 du contenu | Immuable : la moindre modification change le digest. C'est ce qu'il faut épingler en production |

Une analogie : l'image est un **tirage de livre** ; chaque conteneur est un exemplaire sur lequel le lecteur peut écrire au crayon (couche d'écriture) ; le volume est un **cahier** à part, qu'on garde quand on rend le livre. Le digest est l'**ISBN** de l'édition exacte, le tag est le titre « dernière édition ».

</div>

### Étape 1 : Compléter et construire le Dockerfile

L'équipe veut servir une page d'annonces du Campus avec Nginx.

**À faire :** ouvrez le Dockerfile de départ (`micro Dockerfile`) et remplacez chaque `???`. Enregistrez (`Ctrl+S`) et quittez (`Ctrl+Q`).

| À compléter | Spécification |
| :--- | :--- |
| `FROM ???` | Nginx en version **1.27**, variante **Alpine** (image préchargée sur `lab`) |
| `COPY ??? ???` | le fichier `index.html` du dossier, vers `/usr/share/nginx/html/index.html` dans l'image |
| `EXPOSE ???` | le port sur lequel Nginx écoute dans cette image : le port HTTP standard |

<details class="tip" markdown>
<summary><strong>Indice : le nom exact de l'image de base</strong></summary>

`docker images nginx` liste les images Nginx présentes sur `lab` : la colonne de gauche donne `nom:tag`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : l'ordre des arguments de <code>COPY</code></strong></summary>

`COPY <source dans le dossier> <destination dans l'image>` : comme `cp`.

</details>

**À faire :** construisez l'image, puis listez ses couches.

**Terminal `lab`**

```bash
# Construit l'image atelier01/annonces:1.0 à partir du Dockerfile du dossier courant (.)
docker build -t atelier01/annonces:1.0 .
# Liste les couches de l'image, de la plus récente à la plus ancienne
docker history atelier01/annonces:1.0
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
IMAGE          CREATED          CREATED BY                                      SIZE
56ceee61519a   10 seconds ago   EXPOSE [80/tcp]                                 0B
<missing>      10 seconds ago   COPY index.html /usr/share/nginx/html/index.…   12.3kB
<missing>      11 seconds ago   RUN /bin/sh -c apk add --no-cache curl # bui…   4.1MB
<missing>      20 months ago    RUN /bin/sh -c set -x     && apkArch="$(cat …   38.7MB
<missing>      20 months ago    CMD ["nginx" "-g" "daemon off;"]                0B
…
```

(colonnes abrégées) Les trois lignes du haut sont vos instructions ; tout le reste vient de l'image de base, construite il y a des mois par d'autres. Si la construction échoue, le message cite la ligne du Dockerfile en cause : corrigez, relancez. Toujours bloqué : voir l'annexe.

</details>

### Étape 2 : Observer le cache

**À faire :** changez la page (version 1.1), reconstruisez sous un nouveau tag et repérez les étapes reprises du cache.

**Terminal `lab`**

```bash
# Remplace « version 1.0 » par « version 1.1 » dans la page
sed -i 's/version 1.0/version 1.1/' index.html
# Reconstruit sous le tag 1.1 : repérez les lignes marquées CACHED
docker build -t atelier01/annonces:1.1 .
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
 => CACHED [2/3] RUN apk add --no-cache curl
 => [3/3] COPY index.html /usr/share/nginx/html/index.html
```

`RUN apk add` est repris du cache ; seule la couche `COPY` est refaite.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi `RUN apk add` est-il placé **avant** `COPY index.html` ? Que se passerait-il dans l'ordre inverse ?
2. Le cache a gardé le `curl` installé lors de la première construction. Si une faille est publiée demain dans `curl`, votre prochaine construction la corrigera-t-elle ? Que faudrait-il faire ?
3. `curl` est-il utile pour **servir** une page web ? Qu'apporterait-il à un attaquant entré dans le conteneur ?

</div>

### Étape 3 : Image, conteneur, couche d'écriture et volume

**À faire :** lancez deux conteneurs de la même image, « défigurez » la page du premier, puis comparez.

**Terminal `lab`**

```bash
# Lance deux conteneurs de la même image
docker run -d --name web1 atelier01/annonces:1.0
docker run -d --name web2 atelier01/annonces:1.0
# Un « attaquant » réécrit la page d'accueil dans web1 (possible : root et système de fichiers inscriptible)
docker exec web1 sh -c 'echo "<h1>Site piraté</h1>" > /usr/share/nginx/html/index.html'
# Ce que web1 et web2 servent maintenant
docker exec web1 curl -s localhost
docker exec web2 curl -s localhost | grep h1
# Liste ce qui a changé dans la couche d'écriture de web1 (A : ajouté, C : modifié, D : supprimé)
docker diff web1
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
<h1>Site piraté</h1>
  <h1>Université Horizon - Campus Summer Portal</h1>
C /usr
C /usr/share
C /usr/share/nginx
C /usr/share/nginx/html
C /usr/share/nginx/html/index.html
A /run/nginx.pid
A /var/cache/nginx/client_temp
…
```

Seul `web1` est touché : l'image et `web2` sont intacts. `docker diff` montre aussi ce que Nginx écrit lui-même (`/run`, `/var/cache/nginx`) : c'est ce qu'il faudra prévoir pour passer en lecture seule (Atelier 04).

</details>

**À faire (facultatif, 2 min) :** écrivez une note dans un volume depuis un premier conteneur, supprimez-le, puis relisez-la depuis un second.

**Terminal `lab`**

```bash
# Crée un volume nommé notes
docker volume create notes
# Un premier conteneur (--rm : supprimé à la fin) écrit dans le volume monté sur /data
docker run --rm -v notes:/data alpine:3.20 sh -c 'echo "note du jour 1" > /data/note.txt'
# Un second conteneur, tout neuf, relit la note
docker run --rm -v notes:/data alpine:3.20 cat /data/note.txt
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
notes
note du jour 1
```

</details>

### Étape 4 : Tag ou digest

**À faire :** affichez le digest de l'image de base, puis tirez-la **par son digest**.

**Terminal `lab`**

```bash
# Liste les images nginx avec leur digest
docker images --digests nginx
# Range dans une variable la référence par digest de nginx:1.27-alpine
REF=$(docker image inspect -f '{{index .RepoDigests 0}}' nginx:1.27-alpine)
echo "$REF"
# Tire l'image par son digest : Docker vérifie que le contenu correspond exactement à l'empreinte
docker pull "$REF"
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
REPOSITORY   TAG           DIGEST                                                                    IMAGE ID       CREATED         SIZE
nginx        1.27-alpine   sha256:65645c7bb6a0661892a8b03b89d0743208a18dd2f3f17a54ef4b76fb8e2f2a10   65645c7bb6a0   20 months ago   74.5MB
nginx@sha256:65645c7bb6a0661892a8b03b89d0743208a18dd2f3f17a54ef4b76fb8e2f2a10
…
Status: Image is up to date for nginx@sha256:65645c7bb6a0…
```

Votre digest peut différer si l'éditeur a republié l'image depuis : c'est justement le sujet de la question 1.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. L'éditeur de Nginx publie demain une nouvelle image sous le même tag `1.27-alpine`. Que récupère un `docker pull nginx:1.27-alpine` ? Et un `docker pull nginx@sha256:…` ?
2. Un attaquant qui a volé le jeton Docker Hub d'un éditeur pousse une image piégée sous un tag existant. Lequel des deux modes de référence vous protège ?

</div>

---

## Exercice 5 : Réseau publié et daemon Docker (10 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* `-p 8081:80` publie le port sur **toutes** les interfaces de l'hôte, y compris l'interface publique, et Docker ouvre lui-même le pare-feu : **ufw ne le protège pas**.
* Le socket `/var/run/docker.sock` est la télécommande du démon `dockerd`, qui tourne en root : y avoir accès, c'est être root sur l'hôte.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : publication de port et pare-feu</strong></p>

```text
 Internet ──► interface publique de lab (ens5) :8081
                 │
                 ▼  table nat, chaîne PREROUTING ──► chaîne DOCKER : DNAT vers 172.17.0.x:80
                 │                                   (règle écrite par dockerd au « docker run -p »)
                 ▼
             chaîne FORWARD (vers le conteneur)  ◄── ufw filtre la chaîne INPUT (vers l'hôte) :
                 │                                    ce trafic ne passe jamais devant lui
                 ▼
             conteneur nginx :80
```

| Écriture | Écoute sur | Qui peut joindre le conteneur |
| :--- | :--- | :--- |
| `-p 8081:80` | `0.0.0.0:8081` et `[::]:8081` : toutes les interfaces | tout le monde, Internet compris si rien en amont ne filtre (groupe de sécurité, pare-feu réseau) |
| `-p 127.0.0.1:8081:80` | `127.0.0.1:8081` | seulement les programmes de `lab` (et un tunnel SSH) |

Sur `lab`, le groupe de sécurité AWS bloque tout sauf SSH : vous êtes protégé **en amont**. Sur un serveur sans filtrage en amont, `-p 5432:5432` publie la base de données sur Internet, et les robots la trouvent en quelques minutes.

</div>

### Étape 1 : Constater l'écoute sur toutes les interfaces

**Terminal `lab`**

```bash
# Publie le port 80 du conteneur sur le port 8081 de lab
docker run -d --name expose -p 8081:80 atelier01/annonces:1.0
# Liste les ports en écoute sur lab (TCP) et filtre le 8081
sudo ss -tlnp | grep 8081
# Affiche la règle de redirection que Docker a ajoutée au pare-feu (table nat)
sudo iptables -t nat -S DOCKER | grep 8081
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
LISTEN 0  4096   0.0.0.0:8081   0.0.0.0:*   users:(("docker-proxy",pid=5120,fd=7))
LISTEN 0  4096      [::]:8081      [::]:*   users:(("docker-proxy",pid=5127,fd=7))
-A DOCKER ! -i docker0 -p tcp -m tcp --dport 8081 -j DNAT --to-destination 172.17.0.5:80
```

</details>

### Étape 2 : Publier sur la boucle locale seulement

**Terminal `lab`**

```bash
# Supprime le conteneur publié sur toutes les interfaces
docker rm -f expose
# Le relance en publiant le port sur 127.0.0.1 seulement
docker run -d --name expose -p 127.0.0.1:8081:80 atelier01/annonces:1.0
# Vérifie l'adresse d'écoute
sudo ss -tlnp | grep 8081
# Le service répond toujours depuis lab
curl -s localhost:8081 | grep h1
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
LISTEN 0  4096   127.0.0.1:8081   0.0.0.0:*   users:(("docker-proxy",pid=5301,fd=7))
  <h1>Université Horizon - Campus Summer Portal</h1>
```

</details>

### Étape 3 : Le socket Docker, une porte vers root

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : client, socket, démon</strong></p>

La commande `docker` n'est qu'un **client** : elle envoie des requêtes HTTP au démon `dockerd` à travers le fichier spécial `/var/run/docker.sock`. Le démon, lui, tourne en **root** et exécute tout ce qu'on lui demande : lancer un conteneur `--privileged`, monter la racine `/` de l'hôte, etc.

| Qui peut parler au démon | Pourquoi c'est dangereux |
| :--- | :--- |
| Les membres du groupe **`docker`** (droits du socket : `srw-rw---- root docker`) | Être dans le groupe `docker` revient à être root, **sans mot de passe ni trace dans `sudo`** |
| Un conteneur qui monte `-v /var/run/docker.sock:/var/run/docker.sock` (Portainer, Traefik, agents de CI…) | Prendre la main sur ce conteneur, c'est prendre la main sur l'hôte |
| Le démon exposé en TCP (`-H tcp://0.0.0.0:2375`, sans TLS) | N'importe qui sur Internet devient root : c'est l'une des cibles favorites des robots de scan |

</div>

**À faire :** regardez les droits du socket et vos groupes, interrogez le démon « à la main », puis faites la démonstration.

**Terminal `lab`**

```bash
# Droits du socket : propriétaire root, groupe docker
ls -l /var/run/docker.sock
# Vos groupes : docker en fait partie
id
# Parle directement à l'API du démon, sans la commande docker : version du moteur
curl -s --unix-socket /var/run/docker.sock http://localhost/version | jq -r .Version
```

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Démonstration : du groupe docker à root, sans sudo</strong></p>

Sans `sudo`, l'utilisateur `ubuntu` ne peut pas lire `/etc/shadow` (les empreintes des mots de passe). Avec le seul groupe `docker`, il lui suffit de demander au démon un conteneur qui monte la racine de l'hôte. La démonstration **lit** seulement : elle ne modifie rien.

**Terminal `lab`**

```bash
# Sans sudo : lecture refusée
head -1 /etc/shadow
# Avec le groupe docker : un conteneur monte / de l'hôte sur /hote et lit le fichier
docker run --rm -v /:/hote alpine:3.20 head -1 /hote/etc/shadow
# Même chose, en devenant root DANS l'arborescence de l'hôte (chroot)
docker run --rm -v /:/hote alpine:3.20 chroot /hote id
```

```text
head: cannot open '/etc/shadow' for reading: Permission denied
root:*:20065:0:99999:7:::
uid=0(root) gid=0(root) groups=0(root)
```

Ici, `ubuntu` a déjà `sudo`, mais pensez au compte de déploiement, à l'agent de CI ou au développeur à qui l'on a « juste » donné le groupe `docker` : ils sont root sur la machine, et rien ne l'enregistre dans le journal de `sudo`.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* **Vos nœuds k3s n'utilisent pas Docker** : k3s embarque **containerd**. Le socket équivalent est `/run/k3s/containerd/containerd.sock`, lisible par root seul ; listez les conteneurs du cluster avec `sudo k3s crictl ps`. Docker n'est utile que sur les machines qui **construisent** des images : s'il traîne sur un nœud de production, retirez-le.
* **Vérifiez sur vos serveurs** : `getent group docker` (qui est root sans le dire ?), `sudo ss -tlnp | grep -E '2375|2376'` (démon exposé ?), `sudo ss -tlnp | grep docker-proxy` (ports publiés sur `0.0.0.0` ?).
* **Bitbucket Pipelines** : le service `docker` des pipelines tourne chez Atlassian, isolé ; mais un **runner auto-hébergé** (Atelier 12) qui a accès au socket Docker de la machine donne à tout pipeline, donc à tout commit, les droits root sur cette machine.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un collègue propose d'ajouter le compte de déploiement au groupe `docker` « pour éviter de taper sudo ». Que lui répondez-vous ?
2. Sur un serveur protégé par ufw (`ufw default deny incoming`), vous lancez `docker run -p 5432:5432 postgres:16-alpine`. La base est-elle joignable depuis Internet ? Pourquoi ? Comment la publier correctement ?

</div>

---

## À retenir

* Un conteneur est un **processus de l'hôte** : les **namespaces** décident de ce qu'il voit, les **cgroups** de ce qu'il consomme, les **capabilities** et **seccomp** de ce qu'il peut faire. Tous les conteneurs partagent **le même noyau**.
* **Par défaut**, Docker ne limite ni la mémoire, ni le CPU, ni le nombre de processus, et lance le conteneur en **root**, l'UID 0 de l'hôte, avec 14 capabilities. `--privileged` supprime presque toute l'isolation.
* Une image est une pile de **couches en lecture seule** : ce qui y entre y reste ; un conteneur n'y ajoute qu'une couche d'écriture, perdue à sa suppression ; les données durables vont dans un **volume**.
* Un **tag** se déplace, un **digest** non : en production, on sait toujours quel contenu exact tourne.
* `-p PORT:PORT` publie sur **toutes les interfaces** et contourne ufw : publier sur `127.0.0.1` ou filtrer en amont.
* Le **socket Docker** et le **groupe `docker`** donnent les droits **root** sur l'hôte.

Vous savez maintenant **où** passe la frontière entre un conteneur et l'hôte, et combien elle est mince par défaut. L'Atelier 02 fait le même tour d'horizon côté Kubernetes, sur le cluster k3s ; l'Atelier 04 durcira l'image et l'exécution de ces conteneurs.

---

## Critères de Validation (Checklist)

- [ ] Je retrouve le processus d'un conteneur avec `ps` sur l'hôte et je liste ses namespaces avec `lsns -p`.
- [ ] `docker inspect` du conteneur `gourmand` affiche `OOMKilled=true ExitCode=137`.
- [ ] Je sais décoder un masque `CapEff` avec `capsh --decode` et j'ai vu `chown` refusé avec `--cap-drop ALL`.
- [ ] `docker history atelier01/annonces:1.0` montre mes trois instructions, et la reconstruction en `1.1` montre `RUN apk add` en `CACHED`.
- [ ] `docker diff web1` montre `/usr/share/nginx/html/index.html` modifié, alors que `web2` sert toujours la page d'origine.
- [ ] `sudo ss -tlnp | grep 8081` montre `127.0.0.1:8081` après correction.
- [ ] Je sais expliquer pourquoi le groupe `docker` équivaut à root, démonstration à l'appui.

---

## Nettoyage

**À faire :** supprimez tout ce que l'atelier a créé. Les images de base `alpine:3.20` et `nginx:1.27-alpine` sont conservées : d'autres ateliers les utilisent.

**Terminal `lab`**

```bash
# Supprime les conteneurs de l'atelier (gourmand est déjà arrêté : -f le supprime aussi)
docker rm -f isole gourmand web1 web2 expose
# Supprime les deux images construites
docker rmi atelier01/annonces:1.0 atelier01/annonces:1.1
# Supprime le volume (« no such volume » est normal si vous avez sauté la partie facultative)
docker volume rm notes
# Supprime le dossier de travail
rm -rf ~/atelier01
# Vérifie : aucun conteneur de l'atelier ne reste
docker ps -a
```

---

## Annexe : Dockerfile complet, en cas de blocage

À n'utiliser que si vous restez bloqué à l'exercice 4, étape 1, après les indices. Ouvrez `micro ~/atelier01/Dockerfile`, effacez tout (`Ctrl+A` puis `Suppr`), collez le fichier ci-dessous, enregistrez et quittez, puis reprenez la construction.

```dockerfile
# Atelier 01 : image « annonces » du Campus (page statique servie par Nginx)
FROM nginx:1.27-alpine
RUN apk add --no-cache curl
COPY index.html /usr/share/nginx/html/index.html
EXPOSE 80
```

Cette image n'est **pas** durcie (root, `curl` en trop, système de fichiers inscriptible) : c'est le point de départ de l'Atelier 04.

# Atelier 00 : Préparer l'environnement : machine de lab et cluster k3s

### Objectifs Pédagogiques :
* **Créer** votre machine de lab `lab` en **une commande**, depuis **AWS CloudShell** : Docker, un cluster **k3s** par défaut et les outils de la formation.
* **Vous y connecter** depuis CloudShell et depuis votre PC, avec le raccourci `ssh lab`.
* **Ouvrir** une application du cluster dans votre navigateur par un **tunnel SSH**, sans ouvrir de port.
* **Maîtriser** son coût : arrêt le soir, reprise le matin, suppression en fin de formation.

> Programme Dawan CYB102776-F : préparation de l'environnement des ateliers 01 à 14 (aucun module) · Durée : 20 min, dont 3 min d'installation automatique

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Il vous faut : un navigateur, votre accès **AWS Academy Learner Lab** (donné par la formatrice) et **PowerShell** sur votre PC.
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Le commentaire `#` au-dessus de chaque commande dit ce qu'elle fait.
* Chaque bloc indique **où taper** : **AWS CloudShell**, **PC (PowerShell)** ou **Terminal `lab`**.
* Remplacez seulement les valeurs entre `< >` (sans garder les `< >`). Comparez avec le **Résultat attendu**.

</div>

---

## Vue d'ensemble

| Étape | Où | Ce que vous faites | Durée |
| :--- | :--- | :--- | :--- |
| Exercice 1 | Navigateur, puis CloudShell | Ouvrir CloudShell, lancer **une** commande qui crée `lab` | 8 min |
| Exercice 2 | CloudShell, puis PC | Vérifier `lab`, puis s'y connecter depuis le PC | 7 min |
| Exercice 3 | `lab`, puis PC | Afficher le Campus dans le navigateur par un tunnel SSH | 5 min |
| Chaque soir et matin | CloudShell | `bash ~/lancer-lab.sh --stop`, puis `bash ~/lancer-lab.sh --ip-pc …` | 1 min |

```text
 Navigateur ─► AWS CloudShell ── lancer-lab.sh ──► crée, arrête, redémarre, supprime
                     │
                     └── ssh lab ─────────┐        Machine « lab » (EC2, Ubuntu 24.04)
                                          ▼        ┌──────────────────────────────────────────────┐
 Votre PC                            port 22 seul  │ Docker    k3s (1 nœud)                       │
   PowerShell : ssh lab ─────────────────►         │   Campus : frontend ─► backend ─► base       │
   localhost:8080 ── tunnel SSH ─────────►         │ Trivy · hadolint · kubesec · Checkov · Helm  │
                                                   └──────────────────────────────────────────────┘
          Internet : aucun autre port ouvert
```

**Contexte :** l'équipe de l'Université Horizon fait tourner le **Campus Summer Portal** sur un k3s installé avec ses réglages par défaut. Vous reproduisez cette situation sur `lab`, une machine rien que pour vous, puis vous la durcirez atelier après atelier.

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Budget du Learner Lab</strong></p>

La machine consomme vos crédits AWS tant qu'elle tourne : arrêtez-la **chaque soir** (section « Le soir, le matin, la fin »).

</div>

---

## Exercice 1 : Créer votre machine de lab (8 min)

### Étape 1 : Ouvrir CloudShell

**Résumé :** vous démarrez le Learner Lab et ouvrez le terminal de la console AWS.

**Navigateur**

1. Sur **AWS Academy** : votre cours **Learner Lab** → **Modules** → **Launch AWS Academy Learner Lab**.
2. Cliquez sur **Start Lab** et attendez que le voyant passe au **vert** (1 à 2 min).
3. Cliquez sur **AWS**, à gauche du voyant : la console AWS s'ouvre dans un nouvel onglet.
4. En haut à droite, vérifiez la région : **N. Virginia** (`us-east-1`).
5. Cliquez sur l'icône **CloudShell** (`>_`) dans la barre du haut. Un terminal s'ouvre en bas de la page (invite `~ $`).

### Étape 2 : Noter l'adresse de votre PC

**Résumé :** seules les adresses connues pourront se connecter à `lab` : CloudShell (automatique) et votre PC.

**Navigateur**

1. Ouvrez <https://checkip.amazonaws.com>.
2. Notez l'adresse affichée, par exemple `203.0.113.25`.

### Étape 3 : Créer la machine

**Résumé :** vous lancez la création. Remplacez `<IP_DE_VOTRE_PC>` par l'adresse notée. Dans CloudShell, collez avec `Ctrl+Maj+V`.

**AWS CloudShell**

```bash
# Crée la machine « lab » et installe Docker, k3s et les outils de la formation (environ 4 min)
curl -fsSL https://raw.githubusercontent.com/Rym28/-Dawan-Formation-S-curit-Docker-Et-Kubernetes/main/ateliers/00-Environnement-k3s/scripts/lancer-lab.sh | bash -s -- --ip-pc <IP_DE_VOTRE_PC>
```

Avec l'adresse de l'exemple, la fin de la commande serait : `… | bash -s -- --ip-pc 203.0.113.25`.

**Laissez CloudShell ouvert** pendant ces 4 minutes : les étapes `[1/5]` à `[5/5]` défilent, puis l'installation sur `lab` (`1/9` à `9/9`).

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
==> [1/5] Accès AWS (région us-east-1) et recherche de la machine « lab »
    aucune machine « lab » pour le moment
==> [2/5] Pare-feu : SSH seulement, depuis des adresses connues
    CloudShell autorisé (3.236.x.x)
    votre PC autorisé (203.0.113.25)
==> [3/5] Création de la machine (t3.large, Ubuntu 24.04, 50 Gio)
    lab : i-0abc…, adresse fixe 52.86.230.17
==> [4/5] Raccourci « ssh lab » dans CloudShell
    « ssh lab » fonctionne
==> [5/5] Installation et vérification
    Docker, k3s et les outils s'installent (environ 3 min). Ctrl+C quitte l'affichage, pas l'installation.
==> [10:08:50] 1/9 Nom d'hôte « lab »
    OK : nom d'hôte fixé à lab
…
==> [10:10:53] 9/9 Confort du terminal : complétion kubectl et helm, alias k, KUBECONFIG
    OK : bloc formation-lab ajouté à /home/ubuntu/.bashrc
==> Machine de lab prête en 2 min 4 s. Journal : /var/log/installer-lab.log

==> Environnement prêt.
    Adresse de lab   : 52.86.230.17   (notez-la : elle sert depuis votre PC)
    Dans CloudShell  : ssh lab
    Depuis votre PC  : ssh lab, une fois la clé labsuser.pem installée (Atelier 00, exercice 2)
```

</details>

**Notez l'adresse de lab** (ici `52.86.230.17`) : elle est fixe pour toute la formation, et vous en aurez besoin à l'exercice 2.

Ce que la commande a mis en place :

* un pare-feu qui n'ouvre que le **port 22**, pour CloudShell et votre PC ;
* une VM **sans rôle IAM** (compromise, elle ne donne aucun droit sur AWS), avec une adresse IP fixe ;
* Docker, k3s `v1.37.3+k3s1`, Helm, Trivy, hadolint, kubesec, Checkov, yq ;
* `~/.kube/config` (mode 600), qui donne **tous les droits** sur le cluster ;
* dans CloudShell, le raccourci `ssh lab` et une copie du script, `~/lancer-lab.sh`, pour le soir et le matin.

<details class="tip" markdown>
<summary><strong>Indice : la création échoue</strong></summary>

| Message | Que faire |
| :--- | :--- |
| `AWS refuse l'accès` | La session du Learner Lab est arrêtée : **Start Lab**, rouvrez CloudShell, relancez la commande. |
| `--ip-pc attend une adresse IPv4` | Vous avez laissé `< >` ou une faute dans l'adresse. Recopiez-la depuis checkip. |
| `adresse IP fixe refusée (5 au plus par compte)` | Le compte a déjà 5 adresses fixes : prévenez la formatrice. |
| CloudShell s'est fermé, ou `l'installation ne s'est pas terminée` | Relancez **la même commande** : elle reprend là où elle en était, sans rien recréer. |
| `ne répond pas en SSH` | Relancez la commande. Si cela persiste, ajoutez `--ssh-ouvert` à la fin. |

</details>

---

## Exercice 2 : Vérifier la machine et y relier votre PC (7 min)

### Étape 1 : Vérifier l'environnement

**Résumé :** vous ouvrez une session sur `lab` depuis CloudShell, puis vous lancez le script de vérification.

**AWS CloudShell**

```bash
# Ouvre une session sur la machine de lab (pour revenir dans CloudShell : exit)
ssh lab
```

L'invite devient `ubuntu@lab:~$` : vous êtes sur `lab`.

**Terminal `lab`**

```bash
# Vérifie chaque outil et le cluster : ✔ ou ✘ sur chaque ligne
bash ~/formation/ateliers/00-Environnement-k3s/scripts/verifier-lab.sh

# Affiche les composants que k3s installe par défaut
kubectl get pods -n kube-system
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Machine : lab   Utilisateur : ubuntu

Outils
  ✔ docker                 Docker version 29.10.2, build 57d3ebd
  ✔ docker sans sudo       le démon répond (groupe docker actif)
  ✔ kubectl                Client Version: v1.37.3+k3s1
  ✔ helm                   v3.16.4+g7877b45
  ✔ trivy                  Version: 0.76.2
  …
Cluster k3s
  ✔ kubeconfig             /home/ubuntu/.kube/config (mode 600)
  ✔ nœud lab               Ready (v1.37.3+k3s1)
  ✔ pods kube-system       8 pods Running ou Completed

Tout est prêt.

NAME                                      READY   STATUS      RESTARTS   AGE
coredns-…                                 1/1     Running     0          5m
helm-install-traefik-…                    0/1     Completed   1          5m
local-path-provisioner-…                  1/1     Running     0          5m
metrics-server-…                          1/1     Running     0          5m
svclb-traefik-…                           2/2     Running     0          5m
traefik-…                                 1/1     Running     0          5m
…
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : une ligne ✘</strong></summary>

* **`docker sans sudo` en ✘** : votre session a été ouverte pendant l'installation. Tapez `exit`, puis `ssh lab`.
* **`pods kube-system` en ✘** : les composants démarrent encore. Attendez une minute et relancez le script.
* **Autre ligne ✘** : dans CloudShell, relancez la commande de création ; si cela persiste, montrez la sortie à la formatrice.

</details>

Revenez dans CloudShell avec `exit`.

### Étape 2 : Se connecter depuis votre PC

Les pages web des ateliers s'ouvrent dans **votre** navigateur, par un tunnel SSH qui part de votre PC. Votre PC doit donc pouvoir se connecter à `lab`.

**Résumé :** vous téléchargez la clé de connexion du Learner Lab.

**Navigateur**

1. Dans la page du Learner Lab, cliquez sur **AWS Details** → **Download PEM**.
2. Le fichier `labsuser.pem` arrive dans votre dossier **Téléchargements**.

**Résumé :** vous rangez la clé dans le dossier SSH de votre PC, et vous la protégez.

**PC (PowerShell)**

```powershell
# Crée le dossier des clés SSH (s'il existe déjà, rien ne change)
mkdir -Force $HOME\.ssh

# Range la clé dans ce dossier, sous le nom lab.pem
Move-Item $HOME\Downloads\labsuser.pem $HOME\.ssh\lab.pem

# Ne laisse que la lecture à votre compte (sinon ssh refuse la clé)
icacls $HOME\.ssh\lab.pem /inheritance:r /grant:r "${env:USERNAME}:(R)"
```

**Résumé :** vous déclarez le raccourci `lab` sur le PC, puis vous vous connectez. Remplacez `<IP_DE_LAB>` par l'**adresse de lab** notée à l'exercice 1 (pas celle de votre PC).

**PC (PowerShell)**

```powershell
# Ajoute le raccourci « lab » au fichier de configuration SSH du PC
Add-Content -Path $HOME\.ssh\config -Encoding ascii -Value "", "Host lab", "  HostName <IP_DE_LAB>", "  User ubuntu", "  IdentityFile ~/.ssh/lab.pem", "  ServerAliveInterval 60"

# Se connecte avec le raccourci (répondez yes à la première connexion)
ssh lab
```

Résultat attendu : l'invite devient `ubuntu@lab:~$`. C'est la même machine que depuis CloudShell : les blocs **Terminal `lab`** se tapent dans l'une ou l'autre session.

<details class="tip" markdown>
<summary><strong>Indice : la connexion depuis le PC échoue</strong></summary>

| Message | Que faire |
| :--- | :--- |
| `Connection timed out` | L'adresse de votre PC a changé (VPN, partage de connexion) : relancez `bash ~/lancer-lab.sh --ip-pc <NOUVELLE_IP>` dans CloudShell. En attendant, travaillez dans CloudShell. |
| `UNPROTECTED PRIVATE KEY FILE` | Relancez la ligne `icacls`. |
| `Permission denied (publickey)` | Le fichier vient d'un autre Learner Lab, ou s'appelle `labsuser (1).pem` : retéléchargez-le et refaites le `Move-Item`. |
| `Could not resolve hostname lab` | Le bloc `Host lab` n'a pas été ajouté : relancez la ligne `Add-Content`. |

</details>

---

## Exercice 3 : Le Campus dans votre navigateur (5 min)

Le Campus est publié sur le port **30080** de `lab`. Ouvrir ce port sur Internet ? Des robots le trouveraient en quelques minutes, avec la base PostgreSQL publiée à côté. On passe donc par un **tunnel SSH**, qui réutilise la seule porte ouverte, le port 22.

```text
 PC : navigateur ── http://localhost:8080 ══ tunnel SSH (port 22) ══►  lab : localhost:30080 ─► Campus
```

**Résumé :** vous déployez le Campus, vous attendez ses trois pods, puis vous l'interrogez depuis `lab`.

**Terminal `lab`**

```bash
# Déploie le Campus « tel qu'en production » (volontairement non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Attend que les pods du namespace campus soient prêts (3 minutes au plus)
kubectl wait --for=condition=Ready pods --all -n campus --timeout=180s

# Affiche les pods et les services
kubectl get pods,svc -n campus

# Interroge la page d'accueil et garde son titre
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

Le backend démarre lentement, ou l'image se télécharge encore. Attendez une minute et relancez la commande `kubectl wait`.

</details>

**Résumé :** vous ouvrez le tunnel dans une **seconde** fenêtre PowerShell. Laissez-la ouverte : le tunnel vit tant qu'elle vit.

**PC (PowerShell)** (nouvelle fenêtre)

```powershell
# Relie le port 8080 du PC au port 30080 de lab (-N : pas de terminal, la fenêtre reste muette)
ssh -N -L 8080:localhost:30080 lab
```

**Navigateur**

1. Ouvrez <http://localhost:8080> : la page **Campus Summer Portal** s'affiche.
2. Revenez dans la fenêtre du tunnel et fermez-le avec `Ctrl+C`.

<details class="tip" markdown>
<summary><strong>Indice : la page ne s'ouvre pas</strong></summary>

* **`Address already in use`** : le port 8080 de votre PC est déjà pris. Utilisez `ssh -N -L 18080:localhost:30080 lab`, puis <http://localhost:18080>.
* **La page s'affiche sans données** : le backend démarre encore ; rechargez dans 30 secondes.

</details>

**Résumé :** vous supprimez le Campus : chaque atelier redéploie ce dont il a besoin.

**Terminal `lab`**

```bash
# Supprime le namespace campus et tout ce qu'il contient
kubectl delete namespace campus
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Citez deux services du Campus qui seraient joignables depuis Internet si l'on ouvrait les ports 30000 à 32767 dans le pare-feu AWS.
2. Dans votre entreprise, comment accède-t-on aux interfaces d'administration (base de données, tableau de bord) : port ouvert, VPN, tunnel ?

</div>

---

## Le soir, le matin, la fin

Ces commandes se tapent dans **AWS CloudShell** (invite `~ $`), **jamais** dans le terminal `lab`. Elles utilisent la copie du script, `~/lancer-lab.sh`, laissée dans CloudShell à l'exercice 1.

| Quand | Commande (AWS CloudShell) | Effet |
| :--- | :--- | :--- |
| Chaque soir | `bash ~/lancer-lab.sh --stop` | Arrête `lab` ; disque, cluster et fichiers sont conservés |
| Chaque matin | `bash ~/lancer-lab.sh --ip-pc <IP_DE_VOTRE_PC>` | Redémarre `lab`, autorise l'adresse du jour de votre PC, met à jour les ateliers |
| Fin de formation | `bash ~/lancer-lab.sh --destroy` | Supprime `lab`, son adresse IP et son pare-feu : **définitif** |

**Le matin**, dans l'ordre : **Start Lab** (voyant vert) → console **AWS** → **CloudShell** → notez l'adresse de votre PC sur <https://checkip.amazonaws.com> → commande du matin. L'adresse de `lab` ne change pas : rien à modifier sur votre PC. Docker et k3s repartent seuls ; seuls les tunnels SSH et le contenu de `/tmp` sont perdus.

**En fin de formation**, copiez d'abord vos livrables sur votre PC, **puis** supprimez la machine.

**PC (PowerShell)**

```powershell
# Copie le dossier ~/livrables de lab dans le dossier courant du PC
scp -r lab:~/livrables .
```

<details class="tip" markdown>
<summary><strong>Indice : <code>~/lancer-lab.sh</code> est introuvable</strong></summary>

Reprenez la commande `curl` de l'exercice 1 en remplaçant seulement la fin : `… | bash -s -- --stop` (ou `--ip-pc <IP_DE_VOTRE_PC>`, ou `--destroy`). Elle recrée aussi la copie `~/lancer-lab.sh`.

</details>

---

## À retenir

* `lab` n'expose **que SSH** (clé + adresses IP filtrées) ; les pages web passent par un **tunnel SSH**.
* Un port ouvert sur Internet est trouvé en **minutes** par des robots : on n'expose que le strict nécessaire.
* Le cluster est un **k3s par défaut** : sans chiffrement des Secrets ni journal d'audit (Ateliers 06 et 10).
* `~/.kube/config` donne **tous les droits** sur le cluster : jamais copié ni versionné.
* Dans CloudShell : `bash ~/lancer-lab.sh --stop` le soir, `--ip-pc <IP>` le matin, `--destroy` à la fin.

---

## Critères de Validation (Checklist)

- [ ] Dans CloudShell, la création s'est terminée par `==> Environnement prêt.`, et vous avez noté l'adresse de `lab`.
- [ ] `ssh lab` ouvre une session `ubuntu@lab`, depuis CloudShell **et** depuis votre PC.
- [ ] `verifier-lab.sh` se termine par `Tout est prêt.`
- [ ] Le Campus s'est affiché à l'adresse `http://localhost:8080`, par tunnel SSH.
- [ ] Le namespace `campus` a été supprimé.

---

## Annexe : l'éditeur `micro`

Les ateliers modifient des fichiers sur `lab` avec **`micro`**, qui reprend les raccourcis de Windows.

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
| Coller un texte copié dans le navigateur | clic droit dans le terminal, ou `Ctrl+Maj+V` |
| Chercher | `Ctrl+F` |
| Annuler | `Ctrl+Z` |

La touche `Tab` insère 2 espaces (YAML refuse les tabulations).

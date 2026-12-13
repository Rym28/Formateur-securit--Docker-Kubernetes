# Atelier 00 : Préparer l'environnement : machine de lab et cluster k3s

### Objectifs Pédagogiques :
* **Créer** votre machine de lab `lab` en **une commande**, depuis **AWS CloudShell** : Docker, un cluster **k3s** par défaut et les outils de la formation.
* **Vous y connecter** depuis CloudShell et depuis votre PC, avec le raccourci `ssh lab`.
* **Maîtriser** son coût : arrêt le soir, reprise le matin, suppression en fin de formation.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Il vous faut : un navigateur, votre accès **AWS Academy Learner Lab** (donné par la formatrice) et **PowerShell** sur votre PC.
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Le commentaire `#` au-dessus de chaque commande dit ce qu'elle fait.
* Chaque bloc indique **où taper** : **AWS CloudShell**, **PC (PowerShell)** ou **Terminal `lab`**.
* Remplacez seulement les valeurs entre `< >` (sans garder les `< >`). Comparez avec le **Résultat attendu**.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

* **La création s'est arrêtée en route** : relancez la même commande de création ; elle reprend là où elle en était, sans rien recréer.
* **Vous voulez une machine neuve** : copiez d'abord vos livrables (`scp -r lab:~/livrables .` depuis PowerShell), puis, dans CloudShell, `bash ~/lancer-lab.sh --destroy`, et relancez la commande de création de l'exercice 1 (environ 4 minutes).

</details>

---

## Vue d'ensemble

| Étape | Où | Ce que vous faites | Durée |
| :--- | :--- | :--- | :--- |
| Exercice 1 | Navigateur, puis CloudShell | Ouvrir CloudShell, lancer **une** commande qui crée `lab` | 8 min |
| Exercice 2 | CloudShell, puis PC | Vérifier `lab`, puis s'y connecter depuis le PC | 7 min |
| Chaque soir et matin | CloudShell | `bash ~/lancer-lab.sh --stop`, puis `bash ~/lancer-lab.sh` | 1 min |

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

    ![AWS Academy : menu Modules, puis Launch AWS Academy Learner Lab](images/atelier00-01-modules.png)

2. Cliquez sur **Start Lab** et attendez que le voyant **AWS** passe au **vert** (1 à 2 min).

    ![Learner Lab : bouton Start Lab, voyant AWS vert](images/atelier00-02-start-lab-voyant-vert.png)

3. Cliquez sur **AWS**, à gauche du voyant : la console AWS s'ouvre dans un nouvel onglet.
4. En haut à droite, vérifiez la région : **N. Virginia** (`us-east-1`).
5. Cliquez sur l'icône **CloudShell** (`>_`) dans la barre du haut. Un terminal s'ouvre en bas de la page (invite `~ $`).

### Étape 2 : Créer la machine

**Résumé :** vous lancez la création. Dans CloudShell, collez avec `Ctrl+Maj+V`.

**AWS CloudShell**

```bash
# Crée la machine « lab » et installe Docker, k3s et les outils de la formation (environ 4 min) (`-f` : échoue sur une erreur HTTP, `-sS` : silencieux sauf erreur, `-L` : suit les redirections)
curl -fsSL https://raw.githubusercontent.com/Rym28/-Dawan-Formation-S-curit-Docker-Et-Kubernetes/main/ateliers/00-Environnement-k3s/scripts/lancer-lab.sh | bash
```

**Laissez CloudShell ouvert** pendant ces 4 minutes : les étapes `[1/5]` à `[5/5]` défilent, puis l'installation sur `lab` (`1/9` à `9/9`).

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
==> [1/5] Accès AWS (région us-east-1) et recherche de la machine « lab »
    aucune machine « lab » pour le moment
==> [2/5] Pare-feu : SSH seulement (port 22), clé obligatoire
    CloudShell autorisé (3.236.x.x)
    SSH ouvert à toute adresse : clé SSH obligatoire, mot de passe et root refusés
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

* un pare-feu qui n'ouvre que le **port 22** ; la connexion exige une **clé SSH** (celle que le script a créée dans CloudShell, et `labsuser.pem` sur votre PC) : mot de passe et root sont refusés. Vous n'avez rien à refaire si l'adresse de votre PC change ;
* une VM **sans rôle IAM** (compromise, elle ne donne aucun droit sur AWS), avec une adresse IP fixe ;
* Docker, k3s `v1.37.3+k3s1`, Helm, Trivy, hadolint, kubesec, Checkov, yq ;
* `~/.kube/config` (mode 600), qui donne **tous les droits** sur le cluster ;
* dans CloudShell, le raccourci `ssh lab` et une copie du script, `~/lancer-lab.sh`, pour le soir et le matin.

<details class="tip" markdown>
<summary><strong>Indice : la création échoue</strong></summary>

| Message | Que faire |
| :--- | :--- |
| `AWS refuse l'accès` | La session du Learner Lab est arrêtée : **Start Lab**, rouvrez CloudShell, relancez la commande. |
| `adresse IP fixe refusée (5 au plus par compte)` | Le compte a déjà 5 adresses fixes : prévenez la formatrice. |
| CloudShell s'est fermé, ou `l'installation ne s'est pas terminée` | Relancez **la même commande** : elle reprend là où elle en était, sans rien recréer. |
| `ne répond pas en SSH` | Relancez la commande. Si cela persiste, prévenez la formatrice. |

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

# Affiche les composants que k3s installe par défaut (`-n` : le namespace)
kubectl get pods -n kube-system
```

<details class="success" markdown>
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
coredns-…                                 1/1     Running     0          8m18s
helm-install-gateway-api-crd-…            0/1     Completed   0          8m18s
helm-install-traefik-…                    0/1     Completed   0          8m18s
helm-install-traefik-crd-…                0/1     Completed   0          8m18s
local-path-provisioner-…                  1/1     Running     0          8m18s
metrics-server-…                          1/1     Running     0          8m18s
svclb-traefik-…                           2/2     Running     0          7m52s
traefik-…                                 1/1     Running     0          7m53s
```

Les pods `helm-install-…` en `Completed` sont normaux : ce sont des tâches qui ont installé Traefik et ses définitions, puis se sont terminées.

</details>

<details class="tip" markdown>
<summary><strong>Indice : une ligne ✘</strong></summary>

* **`docker sans sudo` en ✘** : votre session a été ouverte pendant l'installation. Tapez `exit`, puis `ssh lab`.
* **`pods kube-system` en ✘** : les composants démarrent encore. Attendez une minute et relancez le script.
* **Autre ligne ✘** : dans CloudShell, relancez la commande de création ; si cela persiste, montrez la sortie à la formatrice.

</details>

Revenez dans CloudShell avec `exit`.

### Étape 2 : Se connecter depuis votre PC

Les pages web des ateliers (le Campus dès l'Atelier 02, Grafana à l'Atelier 11) s'ouvrent dans **votre** navigateur, par un tunnel SSH qui part de votre PC. Votre PC doit donc pouvoir se connecter à `lab`.

**Résumé :** vous téléchargez la clé de connexion du Learner Lab.

**Navigateur**

1. Dans la page du Learner Lab, cliquez sur **AWS Details** (en haut, à droite de **End Lab**), puis sur **Download PEM**, en face de **SSH key**.

    ![Learner Lab : panneau AWS Details, bouton Download PEM en face de SSH key](images/atelier00-03-aws-details-pem.png)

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

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

l'invite devient `ubuntu@lab:~$`. C'est la même machine que depuis CloudShell : les blocs **Terminal `lab`** se tapent dans l'une ou l'autre session.

</div>

<details class="tip" markdown>
<summary><strong>Indice : la connexion depuis le PC échoue</strong></summary>

| Message | Que faire |
| :--- | :--- |
| `Connection timed out` | `lab` est arrêtée (le soir, ou session du Learner Lab expirée) : lancez `bash ~/lancer-lab.sh` dans CloudShell. Si l'adresse affichée n'est plus celle notée, voir « Le soir, le matin, la fin ». Un réseau d'entreprise peut aussi bloquer le port 22 en sortie : travaillez alors dans CloudShell. |
| `UNPROTECTED PRIVATE KEY FILE` | Relancez la ligne `icacls`. |
| `Permission denied (publickey)` | Le fichier vient d'un autre Learner Lab, ou s'appelle `labsuser (1).pem` : retéléchargez-le et refaites le `Move-Item`. |
| `Could not resolve hostname lab` | Le bloc `Host lab` n'a pas été ajouté : relancez la ligne `Add-Content`. |

</details>

---

## Le soir, le matin, la fin

Ces commandes se tapent dans **AWS CloudShell** (invite `~ $`), **jamais** dans le terminal `lab`. Elles utilisent la copie du script, `~/lancer-lab.sh`, laissée dans CloudShell à l'exercice 1.

| Quand | Commande (AWS CloudShell) | Effet |
| :--- | :--- | :--- |
| Chaque soir | `bash ~/lancer-lab.sh --stop` | Arrête `lab` ; disque, cluster et fichiers sont conservés |
| Chaque matin | `bash ~/lancer-lab.sh` | Redémarre `lab` et met à jour les ateliers |
| Fin de formation | `bash ~/lancer-lab.sh --destroy` | Supprime `lab`, son adresse IP et son pare-feu : **définitif** |

**Le matin**, dans l'ordre : **Start Lab** (voyant vert) → console **AWS** → **CloudShell** → commande du matin. L'adresse de `lab` ne change pas : rien à modifier sur votre PC. Docker et k3s repartent seuls ; seuls les tunnels SSH et le contenu de `/tmp` sont perdus.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Faut-il redonner la clé SSH chaque matin ? Non.</strong></p>

La clé `labsuser.pem` s'installe **une seule fois** sur votre PC (exercice 2). Elle reste la même d'une session du Learner Lab à l'autre. L'adresse de `lab` est fixe, et le pare-feu accepte toute adresse (la clé reste obligatoire) : chaque matin, `ssh lab` suffit, même si votre PC a changé de réseau.

Il n'y a quelque chose à refaire que dans les trois cas du tableau ci-dessous.

</div>

| Situation | Signe | Que faire |
| :--- | :--- | :--- |
| `lab` a été **supprimée puis recréée** (`--destroy`, ou machine disparue) | `bash ~/lancer-lab.sh` affiche une **autre adresse** que celle notée ; `ssh lab` depuis le PC donne `Connection timed out` | Remplacez l'ancienne adresse par la nouvelle dans la configuration SSH du PC (commande ci-dessous). La clé ne change pas. |
| Même adresse, mais **nouvelle machine** | `REMOTE HOST IDENTIFICATION HAS CHANGED` | `ssh-keygen -R <IP_DE_LAB>` sur le PC, puis `ssh lab` (répondez `yes`). |
| La machine a été créée avec **`--ssh-restreint`** (SSH limité à CloudShell) | `Connection timed out` depuis le PC, alors que `ssh lab` marche dans CloudShell | Dans CloudShell : `bash ~/lancer-lab.sh --ssh-restreint --ip-pc <IP_DE_VOTRE_PC>` (l'adresse de votre PC s'affiche sur <https://checkip.amazonaws.com>). À refaire si votre PC change de réseau. |

**PC (PowerShell)**

```powershell
# Remplace l'ancienne adresse de lab par la nouvelle dans la configuration SSH du PC
(Get-Content $HOME\.ssh\config) -replace '<ANCIENNE_IP>', '<NOUVELLE_IP>' | Set-Content -Encoding ascii $HOME\.ssh\config

# Vérifie : la ligne HostName du bloc lab porte la nouvelle adresse
Select-String -Path $HOME\.ssh\config -Pattern 'Host lab' -Context 0,1
```

**En fin de formation**, copiez d'abord vos livrables sur votre PC, **puis** supprimez la machine.

**PC (PowerShell)**

```powershell
# Copie le dossier ~/livrables de lab dans le dossier courant du PC
scp -r lab:~/livrables .
```

<details class="tip" markdown>
<summary><strong>Indice : <code>~/lancer-lab.sh</code> est introuvable</strong></summary>

Reprenez la commande `curl` de l'exercice 1 en remplaçant seulement la fin : `… | bash -s -- --stop` (ou rien pour le matin, ou `--destroy`). Elle recrée aussi la copie `~/lancer-lab.sh`.

</details>

---

## À retenir

* `lab` n'expose **que SSH**, avec **clé obligatoire** (ni mot de passe, ni root) ; les pages web passent par un **tunnel SSH**.
* Un port ouvert sur Internet est trouvé en **minutes** par des robots : on n'expose que le strict nécessaire.
* Le cluster est un **k3s par défaut** : sans chiffrement des Secrets ni journal d'audit (Ateliers 06 et 10).
* `~/.kube/config` donne **tous les droits** sur le cluster : jamais copié ni versionné.
* Dans CloudShell : `bash ~/lancer-lab.sh --stop` le soir, `bash ~/lancer-lab.sh` le matin, `--destroy` à la fin.

---

## Critères de Validation (Checklist)

- [ ] Dans CloudShell, la création s'est terminée par `==> Environnement prêt.`, et vous avez noté l'adresse de `lab`.
- [ ] `ssh lab` ouvre une session `ubuntu@lab`, depuis CloudShell **et** depuis votre PC.
- [ ] `verifier-lab.sh` se termine par `Tout est prêt.`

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

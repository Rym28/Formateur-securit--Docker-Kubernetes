# Énoncé corrigé — Atelier 14bis : Construire un plan de durcissement par étapes (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Mesurer** l'état de sécurité d'un cluster k3s : benchmark CIS (kube-bench), failles des images déployées (`trivy k8s`), indicateurs maison, retard de version.
* **Corriger** un écart CIS et trois « quick wins », puis **remesurer** : une amélioration se prouve.
* **Préparer** une mise à jour de k3s par une sauvegarde vérifiée.
* **Rédiger** le plan de durcissement par vagues de **votre** environnement, avec responsables, preuves et rituels.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 14</strong></p>

Mêmes objectifs que l'Atelier 14, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Dans les exercices 1 à 3, les commandes sont données, **sauf quelques trous `___`** à compléter. Le commentaire `#` au-dessus de la commande dit ce qu'elle doit faire.
* Dans les fichiers de correction, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* **L'exercice 4 est à vous** : vous écrivez le livrable `~/livrables/PLAN-DURCISSEMENT.md`. Il s'appuie sur vos livrables précédents (registre des risques `RISQUES.xlsx` ou `RISQUES.md`, politique d'analyse, modèle RBAC, chaîne de contrôle).
* L'exercice 2 **redémarre k3s** une fois.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/14bis-Audits-Plan-Durcissement/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Fin de la formation. L'équipe de l'Université Horizon repart avec des dizaines d'idées, et une semaine chargée. Le risque : ne rien faire, parce que tout semble urgent. Les attaques automatisées, elles, n'attendent pas : une CVE critique est exploitée en quelques heures. Le plan doit dire **quoi faire d'abord**, **qui** le fait, et **comment on saura que c'est fait**.

```text
   MESURER ───────► CORRIGER ───────► REMESURER ───────► PLANIFIER ───────► AUDITER chaque mois
   kube-bench        écart CIS,        même commande,      vagues J+7,         la même mesure,
   trivy k8s         quick wins        même rapport        J+30, J+90          une date, une personne
   etat-securite
```

---

## Étape 0 : Préparer

**a) Objectif :** préparer le Campus et les fichiers de l'atelier dans `~/atelier14`.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas ; `--wait=true` : attend la fin de la suppression)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les scripts dans ~/atelier14
cp -r ~/formation/ateliers/14bis-Audits-Plan-Durcissement/scripts ~/atelier14

# Ajoute les fichiers de correction dans le même dossier
cp ~/formation/ateliers/14bis-Audits-Plan-Durcissement/manifests/* ~/atelier14/

# Se place dans ce dossier
cd ~/atelier14
```

**b) Objectif :** préparer le plan de durcissement (un plan déjà commencé n'est pas écrasé). Votre registre des risques de l'Atelier 03 (`RISQUES.xlsx`) est sur votre PC : ouvrez-le à côté. Si vous ne l'avez plus, un exemple complet est copié ici.

**Terminal `lab`**

```bash
# Crée le dossier des livrables (s'il n'existe pas)
mkdir -p ~/livrables

# Copie le modèle de plan, sans écraser un plan déjà commencé (`--update=none` : ne remplace pas un fichier déjà là)
cp --update=none ~/formation/ateliers/14bis-Audits-Plan-Durcissement/starter/PLAN-DURCISSEMENT.md ~/livrables/

# Copie un registre des risques d'exemple, au cas où vous n'auriez plus le vôtre
cp --update=none ~/formation/ateliers/14bis-Audits-Plan-Durcissement/starter/RISQUES-exemple.md ~/livrables/
```

**c) Objectif :** lancer dès maintenant le scan des images du Campus, qui dure plusieurs minutes, en arrière-plan.

**Terminal `lab`**

```bash
# Attend que tous les Deployments du Campus soient prêts (jusqu'à 5 minutes) (`--for=condition=Available` : attend que la condition soit vraie ; `--all` : tous les objets de ce type ; `--timeout` : abandonne après ce délai)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=300s

# Lance le scan des images du Campus en arrière-plan (résultat dans trivy-campus.txt)
bash scanner-images.sh
```

---

## Exercice 1 : Mesurer l'état de départ

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une mesure n'a de valeur que si on peut la **rejouer à l'identique** : même outil, même version, même commande.
* Le CIS Benchmark existe **pour k3s** : kube-bench le connaît.

</div>

**a) Objectif :** mesurer l'état de sécurité du cluster avec un script dont vous vérifiez d'abord qu'il ne fait que lire.

**Enquête, puis mesure :** on vous donne un script d'audit, `etat-securite.sh`. **Avant de le lancer**, prouvez qu'il ne fait que **lire** : quelles commandes `kubectl` contient-il ? Y en a-t-il une qui modifie le cluster (`apply`, `delete`, `patch`, `create`…) ? Puis lancez-le.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Une ligne par appel : `grep -n kubectl etat-securite.sh`. Lisez le verbe qui suit `kubectl` sur chaque ligne.

</details>

**Terminal `lab`**

```bash
# Affiche les lignes du script qui appellent kubectl : seulement des « kubectl get »
grep -n kubectl etat-securite.sh

# Lance le script et garde sa sortie dans etat-avant.txt
bash etat-securite.sh | tee etat-avant.txt
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

une liste de contrôles `✔` ou `✘`, des indicateurs, puis une ligne `SCORE : …`.

</div>

**b) Objectif :** mesurer l'écart au benchmark CIS de k3s (le script télécharge kube-bench la première fois, puis lance toujours la même commande).

**Terminal `lab`**

```bash
# Lance kube-bench (profil k3s-cis-1.11) et garde le rapport dans cis-avant.txt
bash lancer-kube-bench.sh cis-avant.txt

# Affiche les contrôles en échec
grep "^\[FAIL\]" cis-avant.txt

# Affiche la correction proposée pour le contrôle 1.2.30 (`-A6` : affiche aussi les 6 lignes qui suivent)
grep -A6 "^1.2.30" cis-avant.txt
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

trois `FAIL`. `1.2.30`, que vous corrigerez. `1.2.26` (`--etcd-cafile`), sans objet ici : la base de ce k3s est SQLite, pas etcd ; sur un k3s à plusieurs serveurs avec etcd embarqué, il faut le vérifier. `4.2.4` (`--read-only-port` du kubelet) : k3s ne passe pas cette option, kube-bench ne peut donc pas la vérifier ; c'est un bon candidat pour votre plan (`kubelet-arg: read-only-port=0`).

</div>

![Terminal lab : état de sécurité de départ (écarts marqués d'une croix) et trois FAIL de kube-bench](images/atelier14-01-etat-depart-cis.png)

**c) Objectif :** mesurer le retard de version de k3s, lire le scan des images, puis noter ces mesures dans le plan.

**Terminal `lab`**

```bash
# Affiche la version de k3s installée (colonne VERSION)
kubectl get nodes

# Affiche la dernière version de la branche 1.37 (elle termine le lien affiché)
curl -s -o /dev/null -w '%{redirect_url}\n' https://update.k3s.io/v1-release/channels/v1.37

# Affiche la dernière version stable de k3s
curl -s -o /dev/null -w '%{redirect_url}\n' https://update.k3s.io/v1-release/channels/stable

# Affiche le résultat du scan des images (vide : pas fini, relancez dans une minute)
cat trivy-campus.txt
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`v1.37.3+k3s…` dans la colonne `VERSION` ; deux liens qui se terminent par la dernière version publiée (mesuré le 13/12/2026 : `…/releases/tag/v1.37.3+k3s1` pour les deux) ; enfin un tableau des failles `HIGH` et `CRITICAL` par image.

</div>

**À faire :** reportez ces mesures dans la partie 1 du plan, colonne « Lab, départ ».

**Terminal `lab`**

```bash
# Ouvre le plan dans l'éditeur (Ctrl+S pour enregistrer, Ctrl+Q pour quitter)
micro ~/livrables/PLAN-DURCISSEMENT.md
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Votre version de k3s est-elle la dernière de sa branche ? Combien de versions mineures de retard sur `stable` ?
2. Les images du Campus étaient « propres » le jour de leur construction. Pourquoi ne le sont-elles plus ?

</div>

---

## Exercice 2 : Sauvegarder, puis corriger l'écart CIS

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* On sauvegarde **avant** de toucher à la configuration du cluster.
* Une sauvegarde qui n'a jamais été relue n'est pas une sauvegarde.

</div>

**a) Objectif :** sauvegarder la base de k3s et ses clés avant toute correction, dans un dossier lisible par root seul, et vérifier la copie.

**Terminal `lab`**

```bash
# Crée un dossier lisible par root seul : la sauvegarde contient TOUS les Secrets
sudo install -d -m 700 /root/sauvegarde-k3s

# Copie la base SQLite de k3s, proprement, même si k3s tourne
sudo sqlite3 /var/lib/rancher/k3s/server/db/state.db ".backup '/root/sauvegarde-k3s/state.db'"

# Copie le jeton, les identifiants, les certificats et la configuration de k3s
sudo cp -a /var/lib/rancher/k3s/server/token /var/lib/rancher/k3s/server/cred /var/lib/rancher/k3s/server/tls /etc/rancher/k3s /root/sauvegarde-k3s/

# Vérifie que la copie de la base est intacte
sudo sqlite3 /root/sauvegarde-k3s/state.db 'PRAGMA integrity_check;'
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`ok`.

</div>

**b) Objectif :** corriger un écart CIS par un fichier de configuration de k3s, sans perdre les réglages des ateliers précédents.

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro 30-cis.yaml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `kube-apiserver-arg???:` | le caractère qui **ajoute** ces arguments à ceux des autres fichiers, au lieu de les remplacer (sinon l'audit et le chiffrement disparaissent) |
| `service-account-extend-token-expiration=???` | CIS 1.2.30 : les jetons de compte de service ne doivent **pas** voir leur durée prolongée |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Écarts CIS corrigés (kube-bench, profil k3s-cis-1.11)
# À copier dans /etc/rancher/k3s/config.yaml.d/, puis redémarrer k3s.
# Le « + » AJOUTE ces arguments à ceux des autres fichiers (audit, chiffrement).
kube-apiserver-arg+:
  - "service-account-extend-token-expiration=false"    # CIS 1.2.30
kube-controller-manager-arg+:
  - "terminated-pod-gc-threshold=10"                   # CIS 1.3.1
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0) : sinon k3s refuserait de redémarrer
grep -c '???' 30-cis.yaml

# Crée le dossier des fichiers de configuration complémentaires de k3s
sudo mkdir -p /etc/rancher/k3s/config.yaml.d

# Copie la correction dans ce dossier
sudo cp 30-cis.yaml /etc/rancher/k3s/config.yaml.d/

# Redémarre k3s pour appliquer la correction
sudo systemctl restart k3s

# Vérifie que le nœud est revenu (erreur de connexion : attendez 10 secondes et relancez)
kubectl get nodes
```


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* La ligne `kube-controller-manager-arg` du même fichier montre déjà la bonne forme de clé.
* Vous avez rencontré ce caractère à l'Atelier 10, dans `20-audit.yaml`.
* Un réglage qu'on **désactive** prend la valeur `false`.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`lab   Ready   control-plane …`. Le `+` de `kube-apiserver-arg+` **ajoute** ces arguments à ceux des autres fichiers : l'audit de l'Atelier 10 et le chiffrement de l'Atelier 06 sont conservés.

</div>

---

## Exercice 3 : Trois quick wins, puis remesurer

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Les meilleures corrections sont souvent **petites** : un label, un type de Service, un réglage.
* On remesure avec **exactement** les mêmes commandes : une amélioration se prouve.

</div>

| Quick win | Ce qu'il ferme |
| :--- | :--- |
| **A.** Services `campus-postgres` et `campus-frontend` en `ClusterIP` | la base publiée sur un port de la machine |
| **B.** Label Pod Security : `enforce=baseline`, `warn=restricted` | les pods privilégiés |
| **C.** Plus de jeton de compte de service monté | le vol de jeton depuis un pod |

**a) Objectif :** A. fermer les deux NodePorts, et vérifier que le site répond toujours.

Le correctif est un *patch JSON* : une liste d'opérations à appliquer au Service.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `"value": "???"` | le type de Service joignable **seulement depuis le cluster** |

**À faire :** dans `micro` (commande ci-dessous), remplacez chaque `???` comme le dit le tableau, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```json
[
  {"op": "replace", "path": "/spec/type", "value": "ClusterIP"},
  {"op": "remove", "path": "/spec/ports/0/nodePort"}
]
```

</details>

**Terminal `lab`**

```bash
# Ouvre le correctif : remplacez le ???, puis Ctrl+S et Ctrl+Q
micro patch-clusterip.json

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' patch-clusterip.json

# Applique le correctif au Service de la base (`--type` : la façon d'appliquer la modification ; `--patch-file` : la modification est lue dans ce fichier)
kubectl patch service campus-postgres -n campus --type=json --patch-file=patch-clusterip.json

# Applique le même correctif au Service du site
kubectl patch service campus-frontend -n campus --type=json --patch-file=patch-clusterip.json

# Vérifie que le Campus répond toujours (`-s` : silencieux, `-I` : n'affiche que les en-têtes de la réponse)
curl -sI http://localhost/ | head -n 1
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Quatre types de Service, du plus fermé au plus ouvert : le premier est le type par défaut, interne au cluster. Il s'écrit en un mot, avec deux majuscules.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`HTTP/1.1 200 OK`.

</div>

**b) Objectif :** B. protéger le namespace `campus` par Pod Security Admission.

**Terminal `lab`**

```bash
# À compléter : refuse ce que le profil de base interdit, et avertit pour le profil strict (`--overwrite` : remplace la valeur si l'étiquette existe déjà)
kubectl label namespace campus pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted --overwrite
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les deux profils PSA du cours : `baseline`, puis `restricted` (tableau des quick wins ci-dessus, ligne B).

</details>

**c) Objectif :** C. retirer le jeton automatique des pods, puis les recréer (la base d'abord : le backend y recrée ses tables).

**Terminal `lab`**

```bash
# À compléter : ne monte plus de jeton automatique dans les pods du compte « default »
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken": false}'

# Recrée le pod de la base
kubectl rollout restart deployment/campus-postgres -n campus

# Attend que la base soit prête
kubectl rollout status deployment/campus-postgres -n campus
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Même réglage qu'à l'Atelier 06, pour le compte `campus-backend` : un interrupteur, en JSON (sans guillemets).

</details>

**d) Objectif :** recréer le backend et le site, et vérifier que le Campus fonctionne.

**Terminal `lab`**

```bash
# Recrée les pods du backend et du site
kubectl rollout restart deployment/campus-backend deployment/campus-frontend -n campus

# Attend le backend (jusqu'à 3 minutes)
kubectl rollout status deployment/campus-backend -n campus --timeout=180s

# Attend le site (jusqu'à 2 minutes)
kubectl rollout status deployment/campus-frontend -n campus --timeout=120s

# Vérifie que le Campus répond toujours
curl -sI http://localhost/ | head -n 1
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`HTTP/1.1 200 OK`.

</div>

**e) Objectif :** prouver les trois quick wins : trois refus attendus.

**Mission :** prouvez vous-même vos trois quick wins. Chaque preuve est un **refus**. Écrivez les trois commandes :

| Quick win | Ce que vous devez prouver | Refus attendu |
| :--- | :--- | :--- |
| A. NodePorts fermés | l'ancien port de la base (`30432`) ne répond plus | `Couldn't connect to server` |
| B. Pod Security | un pod **privilégié** est refusé dans `campus` (essai à blanc, rien n'est créé) | `forbidden: violates PodSecurity` |
| C. Jeton retiré | le pod du backend n'a plus de jeton | `No such file or directory` |

**Terminal `lab`** : une commande par ligne du tableau.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* A : `curl --max-time 3 http://localhost:<port>`.
* B : `kubectl run essai -n campus --image=busybox:1.36 --privileged --dry-run=server` (Atelier 07).
* C : listez le dossier du jeton dans le pod, comme à l'Atelier 06 (`kubectl exec … -- ls /var/run/secrets/kubernetes.io/serviceaccount`).

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
curl: (7) Failed to connect to localhost port 30432 … Couldn't connect to server
Error from server (Forbidden): pods "essai" is forbidden: violates PodSecurity "baseline:latest": privileged …
ls: cannot access '/var/run/secrets/kubernetes.io/serviceaccount': No such file or directory
```

</details>

**f) Objectif :** remesurer avec exactement les mêmes commandes qu'à l'exercice 1.

**Prédire, puis vérifier :** **avant** de remesurer, prédisez : combien de `FAIL` kube-bench restera-t-il ? Le `SCORE` montera-t-il de combien ? Puis remesurez avec **exactement** les mêmes commandes qu'à l'exercice 1.

**Terminal `lab`**

```bash
# Relance kube-bench, rapport dans cis-apres.txt
bash lancer-kube-bench.sh cis-apres.txt

# Affiche les contrôles encore en échec
grep "^\[FAIL\]" cis-apres.txt

# Relance le script d'état et garde sa sortie dans etat-apres.txt
bash etat-securite.sh | tee etat-apres.txt
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

deux `FAIL` restent, `1.2.26` (sans objet avec SQLite) et `4.2.4` (à mettre dans votre plan) ; `1.2.30` est passé en `PASS`. Le `SCORE` de `etat-securite.sh` monte.

</div>

![Terminal lab : après les quick wins, le site répond, la base n'est plus exposée, le pod privilégié est refusé, plus de jeton monté, deux FAIL restants](images/atelier14-02-apres-quick-wins.png)

**À faire :** reportez les mesures d'arrivée dans la partie 1 du plan (`micro ~/livrables/PLAN-DURCISSEMENT.md`).

---

## Exercice 4 : Écrire votre plan

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Prioriser, c'est surtout décider ce qu'on ne fait **pas** cette semaine.
* Une action sans responsable, sans échéance ou sans preuve n'est pas une action : c'est un souhait.

</div>

**Objectif :** écrire votre plan de durcissement : des risques vérifiés, des actions en trois vagues, chacune avec un responsable et une preuve.

**À faire :** remplissez `~/livrables/PLAN-DURCISSEMENT.md` pour **votre** environnement (k3s, Bitbucket, serveurs Docker), dans cet ordre.

| Partie | Temps | Ce qu'on attend |
| :--- | :---: | :--- |
| 2. Risques prioritaires | 6 min | 5 à 8 risques tirés de votre registre (`RISQUES.xlsx` ou `RISQUES.md`), **vérifiés pour votre production** ; au moins un pour k3s, un pour Bitbucket, un pour Docker |
| 3. Vague 1 (J+7) | 10 min | 3 à 5 actions de moins d'une demi-journée, chacune avec **une** personne et **une commande de preuve** |
| 3. Vagues 2 et 3 (J+30, J+90) | 5 min | l'action, le responsable, la preuve |
| 3. Retour arrière, risques acceptés | 3 min | pour l'action la plus risquée ; au moins un risque accepté, daté |
| 4 et 5. Indicateurs, rituels | 3 min | les valeurs de `etat-securite.sh` ; la **date** du premier audit mensuel |
| 6. Ma vague 1 en cinq lignes | 3 min | ce que vous présenterez |

Pour ordonner les vagues :

* ce qui **ferme une exposition** passe avant ce qui durcit l'intérieur ;
* ce qui **observe** (`warn`, `audit`, `dryrun`) passe avant ce qui **bloque** ;
* ce qui permet de **revenir en arrière** (sauvegarde testée) passe avant ce qui peut casser ;
* une **montée de version** (k3s, images) se planifie : branche suivie, essai sur le lab, fenêtre de maintenance.

| Module | Où trouver vos idées d'actions |
| :--- | :--- |
| 1. Risques | `RISQUES.xlsx` (ou `RISQUES.md`) |
| 2. Images et registres | Ateliers 04 et 05, `POLITIQUE-ANALYSE-IMAGES.md` |
| 3. Cluster | Ateliers 06 à 08, `MODELE-RBAC-NETPOL.md` |
| 4. Pipeline et supervision | Ateliers 09 à 13, `CHAINE-CONTROLE.md` |
| 5. Amélioration continue | cet atelier : mesures, sauvegarde, mises à jour, audits planifiés |

<details class="tip" markdown>
<summary><strong>Indice : tout me semble urgent</strong></summary>

Pour chaque action candidate à la vague 1, trois questions. Un seul « non » : elle passe en vague 2.

1. Est-ce terminé en moins d'une demi-journée, essais compris ?
2. Est-ce que je sais l'annuler en moins de dix minutes ?
3. Est-ce que cela ferme un risque P1, **ou** me donne une information qui me manque ?

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Si une seule action de la vague 1 devait aboutir, laquelle ? Pourquoi celle-là ?
2. Quel est aujourd'hui votre délai entre la publication d'un correctif critique et sa mise en production ? Quel délai visez-vous ?

</div>

---

## Restitution (tous ensemble)

Chaque stagiaire présente sa **vague 1** en 4 minutes (partie 6 du plan), puis le groupe pose une question. Ensuite, emportez vos livrables.

**Objectif :** récupérer vos livrables de la machine `lab` sur votre PC.

**PC (PowerShell)**

```powershell
# Copie tous vos livrables de lab dans le dossier courant du PC
scp -r lab:~/livrables .
```

> Ces documents décrivent vos faiblesses : ne les rangez pas dans un dépôt public.

---

## À retenir

* On **mesure** avant de corriger, et on **remesure** avec la même commande : une amélioration se prouve.
* Les quick wins (fermer une exposition, un label, un réglage) ferment beaucoup de risque pour peu d'effort.
* Une image propre **vieillit** ; une version de k3s aussi : la veille, la sauvegarde testée et la mise à jour planifiée font partie de la sécurité.
* Un plan tient en **vagues** courtes, avec une personne, une preuve et une date par action, et un **audit mensuel** qui a lieu.

---

## Critères de Validation (Checklist)

- [ ] `cis-avant.txt` et `cis-apres.txt` existent, et `1.2.30` n'est plus en `FAIL` dans `cis-apres.txt`.
- [ ] La sauvegarde de k3s répond `ok` à `PRAGMA integrity_check`.
- [ ] Les trois quick wins sont prouvés par trois refus, et le Campus répond.
- [ ] **Livrable :** `~/livrables/PLAN-DURCISSEMENT.md` a ses mesures, une vague 1 complète, ses indicateurs et la date du premier audit.

---

## Nettoyage

Les réglages de k3s (`30-cis.yaml`, audit, chiffrement) **restent** : ce sont les bons. La sauvegarde reste dans `/root/sauvegarde-k3s`.

**Objectif :** remettre la machine propre : le Campus et le dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime le Campus
kubectl delete namespace campus

# Revient au dossier personnel et supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
cd ~
rm -rf ~/atelier14
```

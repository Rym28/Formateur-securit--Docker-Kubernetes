# Atelier 14 : Construire un plan de durcissement par étapes

### Objectifs Pédagogiques :
* **Mesurer** l'état de sécurité d'un cluster k3s : benchmark CIS (kube-bench), failles des images déployées (`trivy k8s`), indicateurs maison, retard de version.
* **Corriger** un écart CIS et trois « quick wins », puis **remesurer** : une amélioration se prouve.
* **Préparer** une mise à jour de k3s par une sauvegarde vérifiée.
* **Rédiger** le plan de durcissement par vagues de **votre** environnement, avec responsables, preuves et rituels.

> **Programme Dawan CYB102776-F, module 5** « Limiter l'impact d'une compromission et améliorer en continu » · **atelier fil rouge final** · Durée : 90 min, puis 35 min de restitution
>
> Points traités : architecture cloisonnée · mises à jour (cluster, nœuds, images) · audit régulier (benchmarks, revues de configuration et d'images) · feuille de route d'amélioration continue.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné** dans les exercices 1 à 3. Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* **L'exercice 4 est à vous** : vous écrivez le livrable `~/livrables/PLAN-DURCISSEMENT.md`. Il s'appuie sur vos livrables précédents (`RISQUES.md`, politique d'analyse, modèle RBAC, chaîne de contrôle).
* L'exercice 2 **redémarre k3s** une fois.

</div>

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

## Étape 0 : Préparer (5 min)

**Résumé :** vous déployez le Campus, puis vous copiez les scripts et les fichiers de l'atelier dans `~/atelier14`.

**Terminal `lab`**

```bash
# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les scripts dans ~/atelier14
cp -r ~/formation/ateliers/14-Audits-Plan-Durcissement/scripts ~/atelier14

# Ajoute les fichiers de correction dans le même dossier
cp ~/formation/ateliers/14-Audits-Plan-Durcissement/manifests/* ~/atelier14/

# Se place dans ce dossier
cd ~/atelier14
```

**Résumé :** vous préparez vos livrables. Un plan ou un `RISQUES.md` déjà présent n'est pas écrasé.

**Terminal `lab`**

```bash
# Crée le dossier des livrables (s'il n'existe pas)
mkdir -p ~/livrables

# Copie le modèle de plan, sans écraser un plan déjà commencé
cp --update=none ~/formation/ateliers/14-Audits-Plan-Durcissement/starter/PLAN-DURCISSEMENT.md ~/livrables/

# Copie un registre des risques d'exemple, seulement si vous n'avez pas le vôtre
cp --update=none ~/formation/ateliers/14-Audits-Plan-Durcissement/starter/RISQUES-exemple.md ~/livrables/RISQUES.md
```

**Résumé :** vous attendez le Campus, puis vous lancez le scan de ses images. Il dure plusieurs minutes : il tourne en arrière-plan.

**Terminal `lab`**

```bash
# Attend que tous les Deployments du Campus soient prêts (jusqu'à 5 minutes)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=300s

# Lance le scan des images du Campus en arrière-plan (résultat dans trivy-campus.txt)
bash scanner-images.sh
```

---

## Exercice 1 : Mesurer l'état de départ (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une mesure n'a de valeur que si on peut la **rejouer à l'identique** : même outil, même version, même commande.
* Le CIS Benchmark existe **pour k3s** : kube-bench le connaît.

</div>

**Résumé :** vous vérifiez que le script d'état ne fait que lire, puis vous le lancez et gardez sa sortie.

**Terminal `lab`**

```bash
# Affiche les lignes du script qui appellent kubectl : seulement des « kubectl get »
grep -n kubectl etat-securite.sh

# Lance le script et garde sa sortie dans etat-avant.txt
bash etat-securite.sh | tee etat-avant.txt
```

Résultat attendu : une liste de contrôles `✔` ou `✘`, des indicateurs, puis une ligne `SCORE : …`.

**Résumé :** vous mesurez l'écart au benchmark CIS de k3s. Le script télécharge kube-bench la première fois, puis lance toujours la même commande.

**Terminal `lab`**

```bash
# Lance kube-bench (profil k3s-cis-1.11) et garde le rapport dans cis-avant.txt
bash lancer-kube-bench.sh cis-avant.txt

# Affiche les contrôles en échec
grep "^\[FAIL\]" cis-avant.txt

# Affiche la correction proposée pour le contrôle 1.2.30
grep -A6 "^1.2.30" cis-avant.txt
```

Résultat attendu : deux `FAIL`. `1.2.30`, que vous corrigerez. `1.2.26` (`--etcd-cafile`), sans objet ici : la base de ce k3s est SQLite, pas etcd. Sur un k3s à plusieurs serveurs avec etcd embarqué, il faut le vérifier.

**Résumé :** vous comparez votre version de k3s aux dernières versions publiées, puis vous lisez le scan des images.

**Terminal `lab`**

```bash
# Affiche la version de k3s installée (colonne VERSION)
kubectl get nodes

# Affiche la dernière version de la branche 1.37 (elle termine le lien « location »)
curl -sI https://update.k3s.io/v1-release/channels/v1.37 | grep -i location

# Affiche la dernière version stable de k3s
curl -sI https://update.k3s.io/v1-release/channels/stable | grep -i location

# Affiche le résultat du scan des images (vide : pas fini, relancez dans une minute)
cat trivy-campus.txt
```

Résultat attendu : `v1.37.3+k3s…` dans la colonne `VERSION` ; deux liens qui se terminent par la dernière version publiée (le 12/12/2026 : `v1.37.3` pour les deux) ; enfin un tableau des failles `HIGH` et `CRITICAL` par image.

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

## Exercice 2 : Sauvegarder, puis corriger l'écart CIS (15 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* On sauvegarde **avant** de toucher à la configuration du cluster.
* Une sauvegarde qui n'a jamais été relue n'est pas une sauvegarde.

</div>

**Résumé :** vous sauvegardez la base de k3s et ses clés dans un dossier lisible par root seul, puis vous vérifiez la copie.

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

Résultat attendu : `ok`.

**Résumé :** vous lisez le fichier de correction, vous le copiez dans la configuration de k3s, puis vous redémarrez k3s.

**Terminal `lab`**

```bash
# Affiche la correction : CIS 1.2.30 (et 1.3.1)
cat 30-cis.yaml

# Crée le dossier des fichiers de configuration complémentaires de k3s
sudo mkdir -p /etc/rancher/k3s/config.yaml.d

# Copie la correction dans ce dossier
sudo cp 30-cis.yaml /etc/rancher/k3s/config.yaml.d/

# Redémarre k3s pour appliquer la correction
sudo systemctl restart k3s

# Vérifie que le nœud est revenu (erreur de connexion : attendez 10 secondes et relancez)
kubectl get nodes
```

Résultat attendu : `lab   Ready   control-plane …`. Le `+` de `kube-apiserver-arg+` **ajoute** ces arguments à ceux des autres fichiers : l'audit de l'Atelier 10 et le chiffrement de l'Atelier 06 sont conservés.

---

## Exercice 3 : Trois quick wins, puis remesurer (20 min)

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

**Résumé :** A. vous fermez les deux NodePorts, puis vous vérifiez que le site répond toujours.

**Terminal `lab`**

```bash
# Affiche le correctif : type ClusterIP, et plus de port ouvert sur la machine
cat patch-clusterip.json

# Applique le correctif au Service de la base
kubectl patch service campus-postgres -n campus --type=json --patch-file=patch-clusterip.json

# Applique le même correctif au Service du site
kubectl patch service campus-frontend -n campus --type=json --patch-file=patch-clusterip.json

# Vérifie que le Campus répond toujours
curl -sI http://localhost/ | head -n 1
```

Résultat attendu : `HTTP/1.1 200 OK`.

**Résumé :** B. vous posez le label Pod Security sur le namespace `campus`.

**Terminal `lab`**

```bash
# Refuse ce que « baseline » interdit, et avertit pour « restricted »
kubectl label namespace campus pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted --overwrite
```

**Résumé :** C. vous retirez le jeton automatique, puis vous recréez les pods. La base d'abord : le backend y recrée ses tables.

**Terminal `lab`**

```bash
# Ne monte plus de jeton automatique dans les pods du compte « default »
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken": false}'

# Recrée le pod de la base
kubectl rollout restart deployment/campus-postgres -n campus

# Attend que la base soit prête
kubectl rollout status deployment/campus-postgres -n campus
```

**Résumé :** vous recréez le backend et le site, vous attendez qu'ils soient prêts, puis vous vérifiez le Campus.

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

Résultat attendu : `HTTP/1.1 200 OK`.

**Résumé :** vous prouvez les trois quick wins : trois refus attendus.

**Terminal `lab`**

```bash
# A. Tente de joindre l'ancien port de la base (30432)
curl --max-time 3 http://localhost:30432

# B. Tente de créer un pod privilégié (essai à blanc, rien n'est créé)
kubectl run essai -n campus --image=busybox:1.36 --privileged --dry-run=server

# C. Cherche le jeton dans un pod du backend
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
curl: (7) Failed to connect to localhost port 30432 … Couldn't connect to server
Error from server (Forbidden): pods "essai" is forbidden: violates PodSecurity "baseline:latest": privileged …
ls: cannot access '/var/run/secrets/kubernetes.io/serviceaccount': No such file or directory
```

</details>

**Résumé :** vous remesurez avec exactement les mêmes commandes qu'à l'exercice 1.

**Terminal `lab`**

```bash
# Relance kube-bench, rapport dans cis-apres.txt
bash lancer-kube-bench.sh cis-apres.txt

# Affiche les contrôles encore en échec
grep "^\[FAIL\]" cis-apres.txt

# Relance le script d'état et garde sa sortie dans etat-apres.txt
bash etat-securite.sh | tee etat-apres.txt
```

Résultat attendu : un seul `FAIL` reste, `1.2.26` (sans objet avec SQLite) ; `1.2.30` est passé en `PASS`. Le `SCORE` de `etat-securite.sh` monte.

**À faire :** reportez les mesures d'arrivée dans la partie 1 du plan (`micro ~/livrables/PLAN-DURCISSEMENT.md`).

---

## Exercice 4 : Écrire votre plan (30 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Prioriser, c'est surtout décider ce qu'on ne fait **pas** cette semaine.
* Une action sans responsable, sans échéance ou sans preuve n'est pas une action : c'est un souhait.

</div>

**À faire :** remplissez `~/livrables/PLAN-DURCISSEMENT.md` pour **votre** environnement (k3s, Bitbucket, serveurs Docker), dans cet ordre.

| Partie | Temps | Ce qu'on attend |
| :--- | :---: | :--- |
| 2. Risques prioritaires | 6 min | 5 à 8 risques tirés de `RISQUES.md`, **vérifiés pour votre production** ; au moins un pour k3s, un pour Bitbucket, un pour Docker |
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
| 1. Risques | `RISQUES.md` |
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

## Restitution (45 min, tous ensemble)

Chaque stagiaire présente sa **vague 1** en 4 minutes (partie 6 du plan), puis le groupe pose une question. Ensuite, emportez vos livrables.

**Résumé :** vous copiez vos livrables de la machine `lab` vers votre PC.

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

**Résumé :** vous supprimez le Campus, puis le dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime le Campus
kubectl delete namespace campus

# Revient au dossier personnel et supprime le dossier de l'atelier
cd ~
rm -rf ~/atelier14
```

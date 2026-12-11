# Atelier 13 : Audits réguliers, vulnérabilités et mises à jour

### Objectifs Pédagogiques :
* **Mesurer** la conformité CIS de votre cluster k3s avec kube-bench et de votre hôte Docker avec docker-bench-security, puis **corriger** un écart et **remesurer**.
* **Repérer** les images déjà déployées qui ont vieilli, et **décider** quoi corriger d'après les délais de votre politique.
* **Remplacer** une image par son **digest** avec un rolling update, en prouvant que le service n'a pas été interrompu.
* **Préparer** une mise à jour de k3s : ordre, sauvegarde du datastore, retour arrière.
* **Écrire** un `CronJob` d'audit nocturne qui tourne avec le minimum de droits.

> Programme Dawan CYB102776-F : Module 5 « Limiter l'impact d'une compromission et améliorer en continu » · Objectifs 2 et 4 · Durée : 50 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 redéploie le Campus et télécharge les outils d'audit. Aucun autre atelier n'est nécessaire.
* **Utile si vous l'avez :** votre politique de l'atelier 05, `~/livrables/POLITIQUE-ANALYSE-IMAGES.md` (section 5, les délais de correction).
* Le libellé en gras au-dessus de chaque bloc indique où taper : ici, toujours **Terminal `lab`**.

</div>

---

## Contexte Métier

Il y a trois jours, le Campus Summer Portal de l'Université Horizon était ouvert à tous les vents. L'équipe l'a durci. Elle voudrait maintenant passer à autre chose… mais un cluster durci ne le **reste** pas : un collègue ajoute un droit « temporaire », une image propre en septembre contient une faille critique en décembre, k3s n'est plus à jour. Et les robots d'attaque pilotés par IA essaient une nouvelle CVE dans les jours, parfois les heures, qui suivent sa publication.

L'équipe n'a pas de service sécurité : ces contrôles doivent donc être **rapides, répétables et automatiques**.

```text
        ┌──────────────► MESURER ──────────────┐
        │   kube-bench · docker-bench · trivy  │
        │                                      ▼
   AUTOMATISER                             CORRIGER
   CronJob nocturne                   réglage k3s · digest · mise à jour
        ▲                                      │
        └────────────── REMESURER ◄────────────┘
```

| Ce qui vieillit | Outil ou procédure | Exercice | Temps conseillé |
| :--- | :--- | :---: | :---: |
| La configuration du cluster | kube-bench (CIS, profil k3s) | 1 | 14 min |
| L'hôte Docker | docker-bench-security (CIS Docker) | 2 | 6 min |
| Les images en production | `trivy k8s`, puis rolling update par digest | 3 | 12 min |
| k3s lui-même | sauvegarde, montée de version | 4 | 7 min |
| La vigilance de l'équipe | `CronJob` d'audit | 5 | 10 min |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés **« À vous de répondre »** contiennent les questions : notez vos réponses, elles alimentent votre plan de durcissement à l'atelier 14.
* **Exercices 1 à 4 : tout est donné.** Recopiez chaque bloc, lancez-le, lisez ce qu'il affiche.
* **Exercice 5 : c'est vous qui écrivez.** Une liste dit ce qu'il faut obtenir, les indices sont repliés.
* Les sorties des encadrés **« Résultat attendu »** sont des **exemples** : vos compteurs (contrôles, CVE) seront différents, surtout si vous avez déjà durci le cluster aux ateliers 06 à 11.
* Les étapes marquées **(facultatif)** sont hors du temps prévu.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer le Campus et les outils d'audit

**À faire :** déployez le Campus, puis lancez les téléchargements et le scan Trivy **en arrière-plan** : ils avancent pendant que vous travaillez sur l'exercice 1.

**Terminal `lab`**

```bash
# Déploie le Campus de départ (sans effet s'il est déjà identique)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Crée le dossier de travail et s'y place
mkdir -p ~/atelier13 && cd ~/atelier13
# Télécharge kube-bench (binaire + règles CIS), version épinglée
curl -fsSL -o kube-bench.tgz https://github.com/aquasecurity/kube-bench/releases/download/v0.17.0/kube-bench_0.17.0_linux_amd64.tar.gz
# Extrait le binaire et le dossier cfg/ dans ~/atelier13/kube-bench
mkdir -p kube-bench && tar -xzf kube-bench.tgz -C kube-bench
# Télécharge docker-bench-security, version épinglée
[ -d docker-bench ] || git clone -q --depth 1 --branch v1.6.1 https://github.com/docker/docker-bench-security.git docker-bench
# Attend que les trois composants du Campus soient prêts
kubectl wait --for=condition=Available deployment --all -n campus --timeout=300s
# Lance le scan du namespace campus en arrière-plan (exercice 3)
nohup trivy k8s --include-namespaces campus --disable-node-collector --scanners vuln --severity HIGH,CRITICAL --report summary --timeout 20m > trivy-campus.txt 2> trivy.log &
# Précharge l'image de l'exercice 5 dans le containerd de k3s
sudo k3s crictl pull docker.io/alpine/k8s:1.32.3 > crictl.log 2>&1 &
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
deployment.apps/campus-backend condition met
deployment.apps/campus-frontend condition met
deployment.apps/campus-postgres condition met
```

Le shell affiche aussi `[1] 12345` et `[2] 12346` : les numéros des deux tâches d'arrière-plan. Laissez-les tourner.

</details>

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé, ou Campus qui ne démarre plus)</strong></summary>

Si vos ateliers précédents ont posé des règles (PSA `restricted`, NetworkPolicies, Gatekeeper) sur `campus`, le Campus de départ peut être refusé. Supprimez le namespace, puis reprenez l'étape 0.

**Terminal `lab`**

```bash
# Supprime le Campus, avec ses labels et ses NetworkPolicies
kubectl delete namespace campus --ignore-not-found
# Supprime l'audit de l'exercice 5
kubectl delete namespace audit --ignore-not-found
kubectl delete clusterrole,clusterrolebinding audit-lecture --ignore-not-found
# Supprime le dossier de travail
rm -rf ~/atelier13
```

Si Gatekeeper refuse encore le déploiement (`denied the request`), supprimez ses contraintes : `kubectl delete constraints --all`.

</details>

---

## Exercice 1 : Mesurer, corriger, remesurer avec kube-bench

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un **benchmark** remplace « je crois que c'est sécurisé » par une liste de contrôles numérotés, comparables d'un mois sur l'autre.
* `FAIL` n'est pas toujours urgent, et `WARN` n'est pas toujours anodin : c'est à vous de trier.
* Une correction n'existe que lorsqu'une **seconde mesure** la prouve.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre kube-bench sur k3s</strong></p>

Le **CIS Kubernetes Benchmark** suppose un cluster classique : API server, scheduler et controller-manager dans des pods, réglages dans `/etc/kubernetes`. Dans k3s, tout tient dans **un seul processus** `k3s server`, et les réglages viennent de `/etc/rancher/k3s/`. kube-bench fournit donc des profils dédiés à k3s.

| Choix fait ici | Pourquoi |
| :--- | :--- |
| Profil `k3s-cis-1.11` | c'est celui de kube-bench pour k3s v1.29 à v1.32. Avec le profil générique, la plupart des contrôles échoueraient à tort |
| Binaire lancé sur l'hôte, pas `Job` Kubernetes | les contrôles k3s lisent le journal du service (`journalctl -u k3s`), absent de l'image kube-bench. Dans un pod, ils échoueraient **sans que votre cluster soit en cause** |
| `sudo` | il faut lire les certificats et le journal de k3s, réservés à root |

</div>

### Étape 1 : Mesurer

**À faire :** lancez l'audit, gardez le rapport, puis affichez le bilan et les échecs.

**Terminal `lab`**

```bash
# Se place dans le dossier de kube-bench
cd ~/atelier13/kube-bench
# Lance les contrôles et garde le rapport complet dans avant.txt
sudo ./kube-bench run --targets master,node,policies --benchmark k3s-cis-1.11 --config-dir ./cfg --config ./cfg/config.yaml > ../avant.txt
# Affiche le bilan général
grep -A5 "== Summary total" ../avant.txt
# Affiche les contrôles en échec
grep "^\[FAIL\]" ../avant.txt
# Affiche les contrôles à vérifier à la main qui concernent l'API server
grep "^\[WARN\] 1.2" ../avant.txt
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `--targets master,node,policies` | contrôle le serveur, le kubelet et les règles RBAC / pods. `etcd` est omis : le lab stocke ses données dans **SQLite** |
| `[PASS]` / `[FAIL]` | contrôle **automatique** réussi / échoué |
| `[WARN]` | contrôle **manuel** : kube-bench ne sait pas conclure seul ou laisse le choix à l'équipe |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
== Summary total ==
…  checks PASS
…  checks FAIL
…  checks WARN
0  checks INFO

[FAIL] 1.2.30 Ensure that the --service-account-extend-token-expiration parameter is set to false (Automated)

[WARN] 1.2.9 Ensure that the admission control plugin EventRateLimit is set (Manual)
[WARN] 1.2.16 Ensure that the --audit-log-path argument is set (Manual)
…
```

`1.2.30` doit figurer dans vos échecs : c'est celui que vous allez corriger. D'autres `FAIL` peuvent apparaître : notez leurs numéros. Si vous avez activé l'audit log à l'atelier 11, `1.2.16` à `1.2.19` sont en `PASS`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : presque tous les contrôles 1.2 sont en <code>FAIL</code></strong></summary>

kube-bench lit la ligne « Running kube-apiserver » écrite dans le journal **au démarrage** de k3s. Si le journal a été purgé depuis, il ne trouve rien. Vérifiez avec `sudo journalctl -u k3s | grep -c 'Running kube-apiserver'` : si la réponse est `0`, redémarrez k3s (`sudo systemctl restart k3s`) et relancez la mesure.

</details>

### Étape 2 : Lire la remédiation

**À faire :** affichez ce que kube-bench recommande pour `1.2.30`.

**Terminal `lab`**

```bash
# Affiche la remédiation du contrôle 1.2.30 (seconde partie du rapport)
grep -A6 "^1.2.30" ../avant.txt
```

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre le risque du contrôle 1.2.30</strong></p>

Un pod reçoit un jeton de ServiceAccount prévu pour durer **une heure**. Pour ne pas casser de vieux programmes, l'API server prolonge par défaut ces jetons jusqu'à **un an**. Un jeton volé dans un pod compromis (atelier 06) reste alors utilisable tant que le pod existe. Avec `service-account-extend-token-expiration=false`, il expire au bout d'une heure environ ; le kubelet en fournit un nouveau au pod, pas à l'attaquant.

À vérifier avant la production : une application très ancienne qui lit son jeton une seule fois au démarrage perdrait l'accès à l'API après une heure. Les bibliothèques clientes actuelles le relisent.

</div>

### Étape 3 : Corriger

k3s lit `/etc/rancher/k3s/config.yaml`, puis tous les fichiers de `/etc/rancher/k3s/config.yaml.d/`, par ordre alphabétique. **Un fichier par sujet** : chaque réglage se relit, se versionne et se retire séparément.

**À faire :** créez le fichier de réglages CIS, puis redémarrez k3s. Les pods continuent de tourner.

**Terminal `lab`**

```bash
# Crée le dossier des réglages complémentaires de k3s
sudo mkdir -p /etc/rancher/k3s/config.yaml.d
# Écrit le réglage corrigé dans son propre fichier
sudo tee /etc/rancher/k3s/config.yaml.d/30-cis.yaml > /dev/null <<'EOF'
# Écarts CIS corrigés (kube-bench, profil k3s-cis-1.11)
kube-apiserver-arg+:
  - "service-account-extend-token-expiration=false"    # CIS 1.2.30
kube-controller-manager-arg+:
  - "terminated-pod-gc-threshold=10"                   # CIS 1.3.1
EOF
# Redémarre k3s pour qu'il relise ses réglages
sudo systemctl restart k3s
# Attend que l'API réponde de nouveau
until kubectl get nodes >/dev/null 2>&1; do sleep 3; done; kubectl get nodes
```

| Ligne | Ce qu'elle fait |
| :--- | :--- |
| `kube-apiserver-arg+` | le `+` **ajoute** ces arguments à ceux des autres fichiers. Sans lui, votre fichier **remplacerait** la liste, et l'audit log de l'atelier 11 disparaîtrait en silence |
| `service-account-extend-token-expiration=false` | supprime la prolongation des jetons |
| `terminated-pod-gc-threshold=10` | ne garde que 10 pods terminés. Contrôle **manuel** : le bon seuil dépend de vous, et 10 limite aussi ce que vous pourrez relire après un incident |

### Étape 4 : Remesurer

**À faire :** relancez exactement la même mesure, puis comparez les deux rapports.

**Terminal `lab`**

```bash
# Relance le même audit, dans un second rapport
sudo ./kube-bench run --targets master,node,policies --benchmark k3s-cis-1.11 --config-dir ./cfg --config ./cfg/config.yaml > ../apres.txt
# N'affiche que les contrôles dont le résultat a changé (< avant, > après)
diff <(grep '^\[' ../avant.txt) <(grep '^\[' ../apres.txt)
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
< [FAIL] 1.2.30 Ensure that the --service-account-extend-token-expiration parameter is set to false (Automated)
---
> [PASS] 1.2.30 Ensure that the --service-account-extend-token-expiration parameter is set to false (Automated)
…
< [WARN] 1.3.1 Ensure that the --terminated-pod-gc-threshold argument is set as appropriate (Manual)
---
> [PASS] 1.3.1 Ensure that the --terminated-pod-gc-threshold argument is set as appropriate (Manual)
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : k3s ne redémarre pas</strong></summary>

`sudo journalctl -u k3s -n 30 --no-pager` donne la cause : le plus souvent une indentation ou un nom d'argument mal orthographié. Pour revenir en arrière : `sudo rm /etc/rancher/k3s/config.yaml.d/30-cis.yaml`, puis `sudo systemctl restart k3s`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La section 5 (règles RBAC et pods) est presque entièrement en `WARN`. Le Campus y respecte-t-il les règles ? Pourquoi kube-bench ne tranche-t-il pas ?
2. Faut-il viser 100 % de `PASS` ? Citez un contrôle que vous accepteriez de laisser en `WARN`, et ce que vous écririez pour le justifier.
3. Le contrôle `1.2.27` (chiffrement des Secrets) est un simple `WARN`, alors que `1.2.30` est un `FAIL`. Lequel est le plus grave pour vous ?

</div>

---

## Exercice 2 : Auditer l'hôte Docker

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le **CIS Docker Benchmark** juge l'hôte, le daemon, les images et les conteneurs en cours.
* Il concerne vos **serveurs Docker** et vos machines de build, **pas k3s** : k3s utilise son propre containerd.

</div>

**À faire :** lancez l'audit (une à deux minutes), puis affichez le score et les écarts du daemon.

**Terminal `lab`**

```bash
# Se place dans le dossier de docker-bench-security
cd ~/atelier13/docker-bench
# Lance l'audit : -b sans couleurs, -p sans le texte des remédiations
sudo sh docker-bench-security.sh -b -p > ../docker-bench.txt 2>&1
# Affiche le nombre de contrôles et le score
tail -n 6 ../docker-bench.txt
# Compte les écarts par section (1 hôte, 2 daemon, 4 images, 5 conteneurs)
grep -oE '^\[WARN\] [0-9]+' ../docker-bench.txt | sort | uniq -c
# Affiche les écarts du daemon Docker (section 2)
grep -E '^\[WARN\] 2\.' ../docker-bench.txt
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
[INFO] Checks: …
[INFO] Score: …

[WARN] 2.2  - Ensure network traffic is restricted between containers on the default bridge (Scored)
[WARN] 2.9  - Enable user namespace support (Scored)
[WARN] 2.12  - Ensure that authorization for Docker client commands is enabled (Scored)
[WARN] 2.14  - Ensure containers are restricted from acquiring new privileges (Scored)
[WARN] 2.15  - Ensure live restore is enabled (Scored)
[WARN] 2.16  - Ensure Userland Proxy is Disabled (Scored)
```

Le score ajoute un point par contrôle réussi et en retire un par écart : il n'a de sens que **comparé à lui-même**, d'un mois sur l'autre.

</details>

| Contrôle | Le risque | Le réglage dans `/etc/docker/daemon.json` |
| :--- | :--- | :--- |
| 1.1.3 à 1.1.18 | aucune trace si quelqu'un remplace un binaire ou un réglage de Docker | aucun : ce sont des règles `auditd` sur l'hôte |
| 2.2 | deux conteneurs sans rapport se parlent sur le réseau par défaut : mouvement latéral | `"icc": false` |
| 2.14 | un programme `setuid` gagne des droits dans le conteneur (atelier 04) | `"no-new-privileges": true` |
| 2.15 | redémarrer Docker pour le corriger arrête tous les conteneurs : on repousse donc le correctif | `"live-restore": true` |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Les conteneurs du Campus sont-ils jugés par cet audit ? Comment le vérifiez-vous en une commande `docker` ?
2. Lequel de ces réglages poseriez-vous en premier sur vos serveurs Docker, et que testeriez-vous avant ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin (facultatif) : corriger le daemon</strong></summary>

Le fichier `/etc/docker/daemon.json` peut déjà exister : **fusionnez**, n'écrasez pas. Le redémarrage arrête les conteneurs Docker en cours, pas ceux de k3s.

**Terminal `lab`**

```bash
# Crée un fichier vide s'il n'existe pas, puis en garde une copie
[ -s /etc/docker/daemon.json ] || echo '{}' | sudo tee /etc/docker/daemon.json
sudo cp /etc/docker/daemon.json /etc/docker/daemon.json.avant
# Ajoute les trois réglages à ceux qui existent
jq '. + {"icc": false, "no-new-privileges": true, "live-restore": true}' /etc/docker/daemon.json.avant | sudo tee /etc/docker/daemon.json
# Vérifie la syntaxe AVANT de redémarrer, puis redémarre Docker
sudo dockerd --validate --config-file /etc/docker/daemon.json && sudo systemctl restart docker
```

Remesurez seulement ces contrôles : `cd ~/atelier13/docker-bench && sudo sh docker-bench-security.sh -b -p -c check_2_2,check_2_14,check_2_15`.

</details>

---

## Exercice 3 : L'image propre qui vieillit

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une image ne change pas, mais **ce que l'on sait d'elle** change : zéro CVE au build, une critique deux semaines plus tard.
* Le scan du pipeline ne suffit pas : il faut aussi scanner **ce qui tourne**.
* Un tag peut être réécrit ; un **digest** désigne un contenu, et un seul.

</div>

### Étape 1 : Lire le scan du namespace

**À faire :** affichez le rapport lancé à l'étape 0.

**Terminal `lab`**

```bash
# Le scan est-il terminé ? (aucune ligne « trivy » = terminé)
jobs
# Affiche le rapport résumé du namespace campus
cat ~/atelier13/trivy-campus.txt
```

S'il tourne encore, passez à l'étape 2 et revenez-y : le premier scan télécharge la base de vulnérabilités et celle des bibliothèques Java.

| Option utilisée à l'étape 0 | Ce qu'elle fait |
| :--- | :--- |
| `trivy k8s --include-namespaces campus` | demande au cluster ce qui **tourne** dans `campus`, puis scanne ces images |
| `--disable-node-collector` | ne lance pas de Job d'inspection sur les nœuds (kube-bench l'a déjà fait) |
| `--scanners vuln --severity HIGH,CRITICAL` | ne garde que les CVE graves |
| `--report summary` | une ligne par objet ; `all` donnerait le détail de chaque CVE |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Summary Report for default

Workload Assessment
┌───────────┬────────────────────────────┬─────────────────┐
│ Namespace │          Resource          │ Vulnerabilities │
│           │                            ├────────┬────────┤
│           │                            │   C    │   H    │
├───────────┼────────────────────────────┼────────┼────────┤
│ campus    │ Deployment/campus-backend  │   …    │   …    │
│ campus    │ Deployment/campus-frontend │   …    │   …    │
│ campus    │ Deployment/campus-postgres │   …    │   …    │
└───────────┴────────────────────────────┴────────┴────────┘
```

(tableau simplifié ; `C` = CRITICAL, `H` = HIGH)

</details>

<details class="tip" markdown>
<summary><strong>Indice : le rapport est vide ou incomplet</strong></summary>

Lisez `~/atelier13/trivy.log`. `TOOMANYREQUESTS` signale une limite de téléchargement : attendez une minute. Pour contourner, scannez une image à la fois : `trivy image --scanners vuln --severity HIGH,CRITICAL postgres:16-alpine`.

</details>

**À faire :** ouvrez la section 5 de votre politique (`~/livrables/POLITIQUE-ANALYSE-IMAGES.md`) et appliquez vos délais aux trois images. Si vous ne l'avez pas, prenez cet exemple : CRITICAL corrigeable en **7 jours** sur un service exposé, **30 jours** pour HIGH.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Laquelle des trois images corrigez-vous en premier ? Comptez-vous seulement les CVE, ou aussi l'**exposition** du composant ?
2. Pour chaque image, qu'est-ce que « corriger » veut dire : reconstruire, ou changer de version ? Qui le fait ?

</div>

### Étape 2 : Livrer par digest, sans interruption

Une fois l'image corrigée et reconstruite (atelier 05), il reste à la livrer. Le digest garantit que le contenu qui tourne est **exactement** celui que le scanner a validé. Vous répétez ici la manœuvre sur le frontend : même image, désignée par son digest.

**À faire :** passez à deux réplicas et récupérez le digest du contenu qui tourne.

**Terminal `lab`**

```bash
# Deux réplicas : l'un sert pendant que l'autre est remplacé
kubectl scale deployment campus-frontend -n campus --replicas=2
# Attend que les deux pods soient prêts
kubectl rollout status deployment/campus-frontend -n campus
# Lit le digest de l'image réellement exécutée
IMAGE=$(kubectl get pods -n campus -l app.kubernetes.io/name=campus-frontend -o jsonpath='{.items[0].status.containerStatuses[0].imageID}')
# Affiche la référence : dépôt@sha256:…
echo "$IMAGE"
```

**À faire :** lancez une sonde qui interroge le site quatre fois par seconde, changez l'image **pendant** qu'elle tourne, puis comptez les réponses.

**Terminal `lab`**

```bash
# Sonde en arrière-plan : 160 requêtes, une toutes les 0,25 s, code HTTP noté dans un fichier
(for i in $(seq 160); do curl -s -o /dev/null -m 2 -w '%{http_code}\n' http://localhost:30080/; sleep 0.25; done) > ~/atelier13/sonde.txt &
# Garde le numéro de la sonde pour l'attendre ensuite
SONDE=$!
# Remplace le tag par le digest : déclenche un rolling update
kubectl set image deployment/campus-frontend -n campus frontend="$IMAGE"
# Suit le remplacement des pods
kubectl rollout status deployment/campus-frontend -n campus
# Attend la fin de la sonde, puis compte les réponses par code HTTP
wait $SONDE; sort ~/atelier13/sonde.txt | uniq -c
# Vérifie ce que le Deployment demande maintenant
kubectl get deployment campus-frontend -n campus -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
deployment "campus-frontend" successfully rolled out
    160 200
docker.io/regaieg/campus@sha256:…
```

160 réponses `200` : aucun visiteur n'a vu la livraison. Un ou deux `000` sont possibles : une requête est arrivée sur un pod pendant son arrêt, avant que kube-proxy ne l'ait retiré. En production, une pause `preStop` de quelques secondes supprime ce cas.

</details>

| Ce qui a évité la coupure | Où c'est réglé |
| :--- | :--- |
| Un nouveau pod est créé **avant** d'en retirer un ancien | stratégie `RollingUpdate` par défaut : `maxSurge: 25%`, arrondi au-dessus (1 pod) ; `maxUnavailable: 25%`, arrondi en dessous (0 pod) |
| Le trafic n'arrive que sur un pod qui répond | `readinessProbe` du frontend |
| Retour arrière en une commande | `kubectl rollout undo deployment/campus-frontend -n campus` |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi ne faut-il **pas** refaire cette manœuvre sur `campus-postgres` tel qu'il est déployé ? (Regardez son volume.)
2. Une image épinglée par digest ne reçoit plus aucun correctif « toute seule ». Qui, dans votre chaîne Bitbucket, met le digest à jour ?

</div>

---

## Exercice 4 : Préparer la mise à jour de k3s

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une mise à jour se prépare : **version cible**, **sauvegarde**, **ordre des nœuds**, **retour arrière**.
* La méthode de sauvegarde dépend du datastore : SQLite (un seul serveur) ou etcd (plusieurs serveurs).

</div>

### Étape 1 : Situer sa version et connaître les règles

**Terminal `lab`**

```bash
# Version installée sur le nœud
kubectl get nodes
# Dernière version publiée pour la branche 1.32, puis version stable recommandée
curl -s https://update.k3s.io/v1-release/channels | jq -r '.data[] | select(.name == "v1.32" or .name == "stable") | "\(.name) : \(.latest)"'
```

| Règle | Pourquoi |
| :--- | :--- |
| **Serveurs d'abord, agents ensuite** | un agent plus récent que son API server n'est pas pris en charge |
| **Jamais de saut de version mineure** : 1.32 → 1.33 → 1.34… | des API sont retirées à chaque mineure, et les données du datastore se convertissent pas à pas |
| **Correctif** (1.32.3 → 1.32.13) : direct | aucune API retirée : c'est la mise à jour à faire **vite** |
| **Un nœud à la fois** : `cordon` → `drain` → mise à jour → `uncordon` | `cordon` interdit les nouveaux pods, `drain` déplace ceux qui tournent, `uncordon` rouvre le nœud |
| **Sauvegarde avant, vérification après** | k3s ne sait pas annuler une migration du datastore : on revient en **restaurant** |

Kubernetes ne corrige une version mineure que pendant **14 mois** environ. Au-delà, une CVE publiée sur l'API server ne sera **jamais** corrigée dans votre branche.

### Étape 2 : Sauvegarder le datastore

**À faire :** sauvegardez l'état complet du cluster avant toute mise à jour, puis vérifiez la copie.

**Terminal `lab`**

```bash
# Crée un dossier lisible par root seul : la sauvegarde contient TOUS les Secrets
sudo install -d -m 700 /root/sauvegarde-k3s
# Copie cohérente de la base SQLite, même pendant que k3s y écrit
sudo sqlite3 /var/lib/rancher/k3s/server/db/state.db ".backup '/root/sauvegarde-k3s/state.db'"
# Copie le jeton du serveur, les clés de chiffrement et certificats, et la configuration
sudo cp -a /var/lib/rancher/k3s/server/token /var/lib/rancher/k3s/server/cred /var/lib/rancher/k3s/server/tls /etc/rancher/k3s /root/sauvegarde-k3s/
# Vérifie que la copie est saine (réponse attendue : ok) et lisible
sudo sqlite3 /root/sauvegarde-k3s/state.db 'PRAGMA integrity_check;'
sudo ls -lh /root/sauvegarde-k3s
```

| Élément | Pourquoi |
| :--- | :--- |
| `.backup` plutôt que `cp state.db` | SQLite garde des écritures dans un fichier à part (`state.db-wal`) : une simple copie à chaud peut être incomplète |
| `token`, `cred/`, `tls/` | sans la clé de chiffrement des Secrets (atelier 06), la base restaurée serait illisible |
| `install -d -m 700` | une sauvegarde ouverte à tous annule le chiffrement : elle contient la base **et** la clé |

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* **Quel datastore ?** `sudo ls /var/lib/rancher/k3s/server/db/` : `state.db` = SQLite, la méthode ci-dessus s'applique ; un dossier `etcd/` = etcd intégré, utilisez `sudo k3s etcd-snapshot save --name avant-maj`. Sur le lab, cette commande échoue : il n'y a pas d'etcd.
* Avec etcd, k3s prend déjà un instantané toutes les 12 heures et en garde cinq… **sur le même disque**. Copiez-les ailleurs, chiffrés (`etcd-s3` dans `config.yaml`).
* **Un seul nœud ?** `drain` n'a nulle part où déplacer les pods : il arrêterait l'application. Un redémarrage de k3s, lui, laisse tourner les conteneurs. Planifiez quand même une fenêtre de maintenance.
* **Plusieurs nœuds ?** `kubectl drain <nœud> --ignore-daemonsets --delete-emptydir-data` : attention, la seconde option **efface** les données des volumes `emptyDir`.

</div>

### Étape 3 (facultatif) : Monter k3s d'un correctif

Sautez cette étape si vous avez déjà utilisé plus de 40 minutes : le formateur peut la montrer.

**À faire :** relancez le script d'installation officiel avec une version plus récente **de la même mineure**.

**Terminal `lab`**

```bash
# Remplace le binaire k3s et redémarre le service ; les réglages de /etc/rancher/k3s/ sont conservés
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION=v1.32.13+k3s1 sh -
# Attend que l'API réponde, puis affiche la nouvelle version
until kubectl get nodes >/dev/null 2>&1; do sleep 3; done; kubectl get nodes
# Vérifie qu'aucun pod n'est resté en erreur
kubectl get pods -A | grep -vE 'Running|Completed'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME   STATUS   ROLES                  AGE   VERSION
lab    Ready    control-plane,master   3d    v1.32.13+k3s1
```

La dernière commande n'affiche que la ligne d'en-tête.

</details>

Sur vos serveurs, si k3s a été installé avec des options (`INSTALL_K3S_EXEC`), redonnez-les au script : il réécrit le service systemd. Les réglages rangés dans `config.yaml`, eux, sont conservés : c'est une bonne raison de les y mettre.

<details class="tip" markdown>
<summary><strong>Pour aller plus loin (facultatif) : automatiser avec system-upgrade-controller</strong></summary>

Le **system-upgrade-controller** de Rancher met à jour les nœuds à votre place, d'après un objet `Plan`. **Lecture seule :** le fichier n'est pas appliqué sur le lab.

**Terminal `lab`**

```bash
# Affiche les deux plans commentés : serveurs, puis agents
cat ~/formation/ateliers/13-Audits-Vulnerabilites-Mises-A-Jour/manifests/plan-mise-a-jour-k3s.yaml
```

| Ligne | Règle de l'étape 1 qu'elle applique |
| :--- | :--- |
| `concurrency: 1` | un nœud à la fois |
| `cordon: true` / `drain:` | isoler, puis évacuer le nœud |
| `prepare: … ["prepare", "server-plan"]` | les agents attendent la fin des serveurs |
| `version: v1.32.13+k3s1` | une version **choisie**. `channel: …/stable` suivrait seul les versions, y compris les mineures |

Ce contrôleur est très puissant : ses Jobs sont privilégiés et modifient l'hôte. Réservez l'accès au namespace `system-upgrade` aux administrateurs du cluster.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelle est la version de k3s de **votre** production ? Combien de versions mineures la séparent de la version stable, et donc combien de mises à jour faut-il enchaîner ?
2. Où sont vos sauvegardes aujourd'hui ? Quand avez-vous **restauré** pour la dernière fois ?

</div>

---

## Exercice 5 : Automatiser la vigilance

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un `CronJob` lance un audit chaque nuit, sans que personne y pense.
* Un outil d'audit est une **cible** : il voit tout le cluster. On lui donne le droit de lire, et seulement ce dont il a besoin.

</div>

### Étape 1 : Compléter le CronJob

L'équipe a déjà écrit le script d'audit : liaisons `cluster-admin`, conteneurs sans `runAsNonRoot`, images sans digest. Il manque l'identité, les droits, l'horaire et le durcissement du pod.

**À faire :** copiez le squelette, ouvrez-le et remplacez chaque `???`.

**Terminal `lab`**

```bash
# Copie le squelette dans le dossier de travail (sans écraser votre version)
cp -n ~/formation/ateliers/13-Audits-Vulnerabilites-Mises-A-Jour/starter/audit-nocturne.yaml ~/atelier13/
# Ouvre le fichier
cd ~/atelier13 && micro audit-nocturne.yaml
```

* **`ClusterRole`**
    * première règle : **lire** (une ressource, et la liste) les pods ;
    * seconde règle : la même chose pour les liaisons de rôles à l'échelle du cluster ;
    * rien d'autre : ni joker `*`, ni Secrets.
* **`ClusterRoleBinding`** : relie ce rôle au compte créé plus haut dans le fichier.
* **`CronJob`**
    * chaque nuit à 2 h 00, jamais deux audits en même temps ;
    * tourne sous le compte `auditeur`.
* **Sécurité du pod** : le namespace `audit` applique le profil PSA `restricted` ; un pod non conforme sera **refusé**. `/tmp` doit rester inscriptible alors que le système de fichiers est en lecture seule.

<details class="tip" markdown>
<summary><strong>Indice : quel <code>apiGroups</code> ?</strong></summary>

`kubectl api-resources | grep -E '^(pods|clusterrolebindings) '` : la colonne `APIVERSION` donne `groupe/version`. Quand elle ne contient que `v1`, le groupe est la chaîne **vide**.

</details>

<details class="tip" markdown>
<summary><strong>Indice : l'horaire et la concurrence</strong></summary>

L'ordre des champs : minute, heure, jour du mois, mois, jour de la semaine ; `*` veut dire « tous ». Pour la concurrence, `kubectl explain cronjob.spec.concurrencyPolicy` liste les trois valeurs possibles.

</details>

<details class="tip" markdown>
<summary><strong>Indice : que demande le profil <code>restricted</code> ?</strong></summary>

Les réglages de l'atelier 07 : pas de root, pas d'escalade, **toutes** les capabilities retirées, le profil seccomp du runtime. `micro` : `Ctrl+F` puis `???` retrouve ce qu'il reste à compléter.

</details>

### Étape 2 : Vérifier les droits, puis lancer l'audit tout de suite

**À faire :** appliquez le fichier, vérifiez ce que le compte **peut** et **ne peut pas** faire, puis déclenchez l'audit sans attendre la nuit.

**Terminal `lab`**

```bash
# Applique le namespace, le compte, les droits et le CronJob
kubectl apply -f audit-nocturne.yaml
# L'auditeur peut lister les pods de tout le cluster : yes
kubectl auth can-i list pods -A --as=system:serviceaccount:audit:auditeur
# Il ne peut pas lire les Secrets : no
kubectl auth can-i list secrets -A --as=system:serviceaccount:audit:auditeur
# Il ne peut rien supprimer : no
kubectl auth can-i delete pods -A --as=system:serviceaccount:audit:auditeur
# Crée un Job à partir du CronJob, tout de suite
kubectl create job audit-1 --from=cronjob/audit-nocturne -n audit
# Attend sa fin, puis lit le rapport
kubectl wait --for=condition=Complete job/audit-1 -n audit --timeout=120s
kubectl logs job/audit-1 -n audit
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
yes
no
no
…
=== Audit nocturne du 2026-12-10T14:50:12Z ===
--- 1. Liaisons cluster-admin (hors system:masters et kube-system) ---
--- 2. Conteneurs sans runAsNonRoot (hors kube-system) ---
  ALERTE campus/campus-backend-… conteneur backend
  ALERTE campus/campus-frontend-… conteneur frontend
  ALERTE campus/campus-postgres-… conteneur postgres
--- 3. Images sans digest (hors kube-system) ---
  ALERTE postgres:16-alpine
  ALERTE regaieg/campus:backend-1.0.0
=== Fin de l'audit ===
```

Le frontend n'est plus dans la section 3 : vous l'avez épinglé à l'exercice 3. L'audit se voit aussi lui-même (`alpine/k8s:1.32.3`) : son image n'est pas épinglée par digest. D'autres lignes apparaissent si des namespaces des ateliers précédents existent encore.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le Job ne se termine pas</strong></summary>

* Aucun pod : `kubectl describe job audit-1 -n audit` ; `violates PodSecurity "restricted"` nomme le champ manquant.
* `Error` et `cannot list resource … in API group …` dans le journal : le message donne la ressource **et** le groupe à mettre dans le `ClusterRole`.
* Pour relancer après correction : `kubectl delete job audit-1 -n audit`, `kubectl apply -f audit-nocturne.yaml`, puis recréez le Job.

</details>

### Étape 3 : Provoquer une dérive

**À faire :** donnez un droit excessif « temporaire », comme le ferait un collègue pressé, puis voyez si l'audit le signale. Retirez-le aussitôt.

**Terminal `lab`**

```bash
# Le droit « temporaire » : le compte par défaut du Campus devient administrateur du cluster
kubectl create clusterrolebinding depannage-temporaire --clusterrole=cluster-admin --serviceaccount=campus:default
# Relance l'audit et affiche la première section du rapport
kubectl create job audit-2 --from=cronjob/audit-nocturne -n audit
kubectl wait --for=condition=Complete job/audit-2 -n audit --timeout=120s
kubectl logs job/audit-2 -n audit | sed -n 2,3p
# Retire immédiatement le droit excessif
kubectl delete clusterrolebinding depannage-temporaire
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
--- 1. Liaisons cluster-admin (hors system:masters et kube-system) ---
  ALERTE depannage-temporaire -> ServiceAccount campus/default
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Ce rapport reste dans les journaux d'un pod : qui le lira demain matin ? Comment en faire une **alerte** avec les outils de l'atelier 11 ?
2. L'audit passe à 2 h. Un attaquant ajoute une liaison à 2 h 05 et la retire à 4 h. Quel outil la verrait quand même ?

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* Versionnez ce `CronJob` dans Bitbucket, comme le reste de vos manifests : l'audit doit être **relu** et **redéployable**.
* kube-bench se planifie sur **l'hôte** (une ligne `cron` de root sur chaque serveur k3s), pour la raison vue à l'exercice 1.
* Pour les CVE des images en production, **Trivy Operator** scanne le cluster en continu ; un pipeline Bitbucket **planifié** (*Schedules*) qui relance `trivy image` sur les digests déployés suffit pour commencer.

</div>

---

## À retenir

* Un cluster durci **dérive** : mesurer, corriger, remesurer, puis automatiser.
* kube-bench juge la configuration du cluster ; sur k3s, il faut le **profil k3s** et le lancer sur l'hôte. docker-bench juge vos serveurs Docker. Ni l'un ni l'autre ne remplace votre tri.
* Les images propres vieillissent : on scanne aussi **ce qui tourne**, et la politique dit sous quel délai on corrige.
* Un **digest** rend la livraison exacte et réversible ; réplicas, `readinessProbe` et `RollingUpdate` évitent la coupure.
* k3s se met à jour serveurs d'abord, **une mineure à la fois**, après une sauvegarde qu'on sait restaurer.
* Un audit automatique a, lui aussi, droit au **moindre privilège**.

Vous savez maintenant mesurer. Il reste à décider **dans quel ordre** traiter tout ce que ces trois jours ont révélé, avec qui et pour quand : c'est le plan de durcissement de l'atelier 14.

---

## Critères de Validation (Checklist)

- [ ] `avant.txt` et `apres.txt` existent, et leur `diff` montre `1.2.30` passer de `FAIL` à `PASS`.
- [ ] Vous savez expliquer deux écarts de docker-bench et le réglage qui les corrige.
- [ ] Vous avez désigné l'image du Campus à corriger en premier, avec un délai.
- [ ] `kubectl get deployment campus-frontend -n campus -o jsonpath='{.spec.template.spec.containers[0].image}'` contient `@sha256:`, et la sonde n'a (presque) reçu que des `200`.
- [ ] `sudo sqlite3 /root/sauvegarde-k3s/state.db 'PRAGMA integrity_check;'` répond `ok`.
- [ ] `kubectl get cronjob -n audit` affiche `audit-nocturne` avec l'horaire `0 2 * * *`.
- [ ] `kubectl auth can-i list secrets -A --as=system:serviceaccount:audit:auditeur` répond `no`.
- [ ] `kubectl get clusterrolebinding depannage-temporaire` répond `NotFound`.

---

## Nettoyage

Gardez le réglage CIS et la sauvegarde. Supprimez l'audit et le Campus : l'atelier 14 repart d'un Campus neuf.

**Terminal `lab`**

```bash
# Supprime le CronJob, ses Jobs et son compte
kubectl delete namespace audit --ignore-not-found
# Supprime les droits de l'auditeur (objets hors namespace)
kubectl delete clusterrole,clusterrolebinding audit-lecture --ignore-not-found
# Supprime le Campus
kubectl delete namespace campus --ignore-not-found
```

---

## Annexe : les blocs à trous du `CronJob`, en cas de blocage

À n'utiliser qu'après les indices. Le reste du fichier (namespace, compte, script) ne change pas.

```yaml
# ClusterRole : lecture seule, deux ressources
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list"]
  - apiGroups: ["rbac.authorization.k8s.io"]
    resources: ["clusterrolebindings"]
    verbs: ["get", "list"]
```

```yaml
# ClusterRoleBinding : qui reçoit le rôle
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: audit-lecture
subjects:
  - kind: ServiceAccount
    name: auditeur
    namespace: audit
```

```yaml
# CronJob : extraits à reporter à leur place (ne copiez pas ce bloc d'un seul tenant)
schedule: "0 2 * * *"
concurrencyPolicy: Forbid
serviceAccountName: auditeur
podSecurityContext:              # c'est le premier « securityContext » du fichier, celui du pod
  runAsNonRoot: true
  seccompProfile:
    type: RuntimeDefault
securityContext:                 # celui du conteneur
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities:
    drop: ["ALL"]
volumeMounts:
  - name: tmp
    mountPath: /tmp
```

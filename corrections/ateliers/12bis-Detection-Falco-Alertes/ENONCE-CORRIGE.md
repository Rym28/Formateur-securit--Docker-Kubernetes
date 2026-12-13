# Énoncé corrigé — Atelier 12bis : Détecter une intrusion : Falco et alertes (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Installer** Falco, qui observe les appels système de chaque conteneur, et **déclencher** des alertes réalistes : shell, lecture de `/etc/shadow`, outil réseau, pod privilégié.
* **Lire** une règle de détection propre à votre application, et la voir passer en `Critical`.
* **Router** les alertes : toutes vers Loki, les seules critiques vers un webhook (Discord, Slack, Teams).

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 12</strong></p>

Mêmes objectifs que l'Atelier 12, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez **deux terminaux** sur votre machine : `ssh lab` (Atelier 00). Le premier sert à attaquer, le second à regarder les alertes.
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier.
* Dans les fichiers YAML, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* Les « attaques » sont des commandes inoffensives qui **ressemblent** à ce que ferait un intrus.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/12bis-Detection-Falco-Alertes/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Les deux équipes de l'Université Horizon ont déjà des tableaux de bord : CPU, mémoire, erreurs. Elles demandent maintenant de **vrais outils de détection d'intrusion**. Les journaux de l'Atelier 10 disent qui a parlé à l'API. Ils ne voient pas un attaquant qui, une fois dans un pod, ouvre un shell, lit des mots de passe et scanne le réseau.

```text
  processus dans un pod ──► appels système ──► noyau ──► Falco (sonde eBPF, sur chaque nœud)
   (shell, nc, cat…)                                          │ règles : « ceci est anormal »
                                                              ▼
                                                     Falcosidekick ──► Loki                    (tout)
                                                                   └─► webhook (Discord…)      (Critical seulement)
```

Falco **détecte**, il ne bloque pas. Et sans règle, pas d'alerte.

---

## Étape 0 : Installer Falco

**a) Objectif :** préparer le Campus et les fichiers de l'atelier dans `~/atelier12`.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas ; `--wait=true` : attend la fin de la suppression)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de réglage dans ~/atelier12
cp -r ~/formation/ateliers/12bis-Detection-Falco-Alertes/starter ~/atelier12

# Ajoute les manifestes dans le même dossier
cp ~/formation/ateliers/12bis-Detection-Falco-Alertes/manifests/* ~/atelier12/

# Ajoute les scripts dans le même dossier
cp ~/formation/ateliers/12bis-Detection-Falco-Alertes/scripts/* ~/atelier12/

# Se place dans ce dossier
cd ~/atelier12
```

**b) Objectif :** installer Loki, qui gardera toutes les alertes (si vous avez fait l'Atelier 10, il est déjà là : la commande ne change rien).

**Terminal `lab`**

```bash
# Ajoute le dépôt Helm de Grafana (Loki)
helm repo add grafana https://grafana.github.io/helm-charts

# Ajoute le dépôt Helm de Falco
helm repo add falcosecurity https://falcosecurity.github.io/charts

# Télécharge la liste à jour des charts
helm repo update

# Installe Loki dans le namespace monitoring, avec ses réglages (`upgrade --install` : installe si absent, sinon met à jour ; `--version` : une version figée du chart, la même pour tous ; `--create-namespace` : crée le namespace s'il n'existe pas)
helm upgrade --install loki grafana/loki-stack --version 2.10.3 -n monitoring --create-namespace -f valeurs-loki.yaml
```

**c) Objectif :** terminer la règle du Campus, puis installer Falco avec ses réglages et ses règles.

Avant l'installation, terminez la règle « outil de reconnaissance réseau » du Campus :

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro regles-campus.yaml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `k8s.ns.name = "???"` | le namespace du Campus : la règle ne surveille que lui |
| `proc.name in (???)` | la **liste** des outils réseau, définie juste au-dessus avec `- list:` |
| `priority: ???` | le niveau le plus grave de Falco, en majuscules : aucun pod du Campus ne lance jamais ces outils |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# --- Outils de reconnaissance réseau : aucun pod du Campus n'en a besoin ------
- list: campus_outils_reseau
  items: [nc, ncat, netcat, nmap, socat]

- rule: Campus - Outil de reconnaissance reseau
  desc: Un outil de scan ou de connexion brute est lance dans un pod du Campus (scan interne, mouvement lateral)
  condition: >
    spawned_process
    and container
    and k8s.ns.name = "campus"
    and proc.name in (campus_outils_reseau)
  output: "Outil reseau lance dans le Campus | outil=%proc.name commande=%proc.cmdline pod=%k8s.pod.name image=%container.image.repository"
  priority: CRITICAL
  tags: [campus, network, mitre_discovery, T1046]
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0) : sinon Falco refuserait de démarrer (`-c` : compte les lignes trouvées)
grep -c '???' regles-campus.yaml

# Installe Falco : réglages dans valeurs-falco.yaml, règles du Campus dans regles-campus.yaml (`--set-file` : une valeur lue dans un fichier)
helm upgrade --install falco falcosecurity/falco --version 9.2.2 -n falco --create-namespace \
  -f valeurs-falco.yaml --set-file 'customRules.regles-campus\.yaml=regles-campus.yaml'

# Attend que Falco tourne sur le nœud (jusqu'à 4 minutes) (`--timeout` : abandonne après ce délai)
kubectl -n falco rollout status daemonset/falco --timeout=240s
```


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* La slide « Lire une règle Falco et router l'alerte » montre une règle complète du Campus.
* Une `list` se réutilise par son **nom**, entre parenthèses, dans la condition.
* Les niveaux de Falco, du moins au plus grave : `INFO`, `NOTICE`, `WARNING`, `ERROR`, puis le plus grave (la règle du dessus utilise `ERROR`).
* Falco ne démarre pas ? `kubectl -n falco logs daemonset/falco | grep -i error` cite la ligne fautive.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`daemon set "falco" successfully rolled out`.

</div>

| Réglage de `valeurs-falco.yaml` | Ce qu'il fait |
| :--- | :--- |
| `driver.kind: modern_ebpf` | écoute le noyau sans module à compiler |
| règles `incubating` | ajoute des règles récentes : outils réseau, gestionnaires de paquets, pods privilégiés |
| `rule_matching: all` | une action peut déclencher plusieurs règles, dont les vôtres |
| `falcosidekick.config.loki` | chaque alerte part dans Loki |

---

## Exercice 1 : Déclencher et lire des alertes

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un intrus peut effacer des journaux, pas agir sans appels système : Falco le voit.
* Chaque alerte donne la **règle**, la **gravité**, la **commande exacte** et le **pod**.

</div>

**a) Objectif :** suivre les alertes du Campus en direct, dans le **second** terminal.

**Terminal `lab`** (second terminal)

```bash
# Affiche les alertes du namespace campus en continu : heure, gravité, règle, pod (Ctrl+C pour arrêter)
bash ~/atelier12/suivre-alertes.sh
```

**b) Objectif :** jouer l'attaquant qui a pris le pod `campus-postgres`, une action à la fois, en regardant le second terminal après chacune.

**Terminal `lab`**

```bash
# 1. Ouvre un shell dans le pod (tapez « exit » pour en sortir) (`-it` : un terminal interactif)
kubectl -n campus exec -it deploy/campus-postgres -- sh
```

**c) Objectif :** déclencher les alertes d'une intrusion : chercher des mots de passe, installer des outils, sonder un voisin, déposer un fichier.

**Mission :** vous êtes l'intrus qui a pris le pod `campus-postgres`. Réalisez les **quatre** actions ci-dessous, une à la fois, **depuis l'extérieur du pod** (`kubectl -n campus exec deploy/campus-postgres -- <commande>`). **Avant chacune**, prédisez si Falco sonnera, et avec quelle gravité. Regardez le second terminal après chaque action.

| N° | Action de l'intrus | Votre prédiction (alerte ? gravité ?) |
| :---: | :--- | :--- |
| 2 | lire les empreintes de mots de passe du système (`/etc/shadow`), sans les afficher | … |
| 3 | lancer le gestionnaire de paquets d'Alpine, pour installer ses outils | … |
| 4 | tester si le port `8080` du backend répond (le début d'un scan interne) | … |
| 5 | déposer un fichier dans `/etc` | … |

**Terminal `lab`** : à vous d'écrire les quatre commandes.

<details class="tip" markdown>
<summary><strong>Indice 1 : les outils</strong></summary>

* 2 : `cat`, redirigé vers `/dev/null` pour ne rien afficher.
* 3 : le gestionnaire de paquets d'Alpine s'appelle `apk` ; `apk info` suffit.
* 4 : `nc -z -w 1 <service> <port>` teste un port sans rien envoyer.
* 5 : `touch` crée un fichier vide.

</details>

<details class="tip" markdown>
<summary><strong>Indice 2 : la forme d'une commande</strong></summary>

`kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null`

</details>

**d) Objectif :** déclencher l'alerte d'un pod privilégié, lancé pour sortir vers le nœud.

**Terminal `lab`**

```bash
# 6a. Affiche le pod privilégié (il ne fait que dormir)
cat pod-privilegie.yaml

# 6b. Crée ce pod
kubectl apply -f pod-privilegie.yaml
```

<details class="success" markdown>
<summary><strong>Résultat attendu (second terminal, extrait)</strong></summary>

```text
07:29:30	Notice	Terminal shell in container	campus-postgres-…
07:29:22	Warning	Read sensitive file untrusted	campus-postgres-…
07:29:23	Error	Launch Package Management Process in Container	campus-postgres-…
07:29:27	Notice	Launch Suspicious Network Tool in Container	campus-postgres-…
07:29:27	Critical	Campus - Outil de reconnaissance reseau	campus-postgres-…
07:29:28	Error	Campus - Ecriture sous etc	campus-postgres-…
07:32:41	Informational	Launch Privileged Container	pod-privilegie
```

Rien ? Attendez une dizaine de secondes : juste après son démarrage, Falco relève encore les informations des pods.

</details>

| Action | Règle | Ce qu'elle trahit |
| :--- | :--- | :--- |
| shell interactif | `Terminal shell in container` | quelqu'un travaille **dans** le conteneur |
| `/etc/shadow` | `Read sensitive file untrusted` | recherche d'identifiants |
| `apk` | `Launch Package Management Process in Container` | l'image change en cours d'exécution |
| `nc` | `Launch Suspicious Network Tool…` et **`Campus - Outil de reconnaissance reseau`** | exploration du réseau interne |
| fichier dans `/etc` | **`Campus - Ecriture sous etc`** | persistance, configuration détournée |
| pod privilégié | `Launch Privileged Container` | tentative de sortie vers le nœud |

Ces alertes couvrent les trois cas cités par le programme : **pods privilégiés** (dernière ligne), **escalades** (`/etc/shadow`, écriture sous `/etc`, pod privilégié : l'attaquant cherche plus de droits) et **scans internes** (`nc`).

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vos sauvegardes lancent `kubectl exec … pg_dump` chaque nuit. Quelle règle sonnera ? Que faire d'une règle qui sonne toutes les nuits pour rien ?
2. Lesquelles de ces actions auraient été **empêchées** par le durcissement des Ateliers 07 et 08 ?

</div>

---

## Exercice 2 : Lire une règle écrite pour le Campus

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Les règles livrées avec Falco sont génériques. **Votre** application rend certaines actions évidemment anormales : écrivez-les, en `Critical`.

</div>

**Objectif :** comprendre une règle écrite pour **votre** application, brique par brique.

**Terminal `lab`**

```bash
# Affiche les règles écrites pour le Campus
cat regles-campus.yaml
```

| Brique | Ce qu'elle veut dire |
| :--- | :--- |
| `list: campus_outils_reseau` | les programmes qu'aucun pod du Campus ne lance jamais |
| `spawned_process and container` | un programme vient de démarrer, dans un conteneur |
| `k8s.ns.name = "campus"` | seulement dans le namespace du Campus |
| `%proc.cmdline`, `%k8s.pod.name` | la commande complète et le pod, dans le message |
| `priority: CRITICAL` | assez grave pour réveiller quelqu'un |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La règle cherche un programme nommé `nc`. Comment un attaquant y échapperait-il ? Quel contrôle de l'Atelier 07 rendrait ce scan inutile ?
2. Quelle règle écririez-vous pour **votre** application ?

</div>

---

## Exercice 3 : Router les alertes

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une alerte que personne ne reçoit ne sert à rien ; une alerte toutes les cinq minutes non plus. On garde **tout** dans Loki, on **route** seulement le grave.

</div>

**a) Objectif :** retrouver dans Loki les dernières alertes `Critical`.

**Terminal `lab`**

```bash
# Affiche le script (chaque étape est commentée)
cat alertes-loki.sh

# Affiche les 3 dernières alertes Critical gardées dans Loki
bash alertes-loki.sh
```

Ce que fait `alertes-loki.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| 1. Tunnel | `kubectl port-forward svc/loki 3100:3100`, en arrière-plan | Loki n'est pas exposé hors du cluster |
| 2. Attente | interroge Loki jusqu'à ce qu'il réponde `ready` | deux minutes au plus |
| 3. Requête | LogQL `{source="syscall", priority="Critical"}`, trois résultats | seulement les alertes graves de Falco |
| 4. Fin | affiche le texte des alertes, puis ferme le tunnel | lecture seule : rien n'est modifié |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `Critical` avec `Outil reseau lance dans le Campus | outil=nc …`.

</div>

![Terminal lab : une alerte Critical de Falco, Outil reseau lance dans le Campus, gardée dans Loki](images/atelier12-01-alerte-falco-loki.png)

**b) Objectif :** router les alertes graves vers un récepteur de test (il joue le rôle de Discord ou Teams : il écrit tout ce qu'il reçoit).

**Terminal `lab`**

```bash
# Crée le récepteur de test dans le namespace falco
kubectl apply -f recepteur-webhook.yaml

# Attend qu'il soit prêt
kubectl -n falco rollout status deployment/recepteur-alertes --timeout=90s
```

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro valeurs-webhook.yaml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `address: http://???.falco…` | le **nom du Service** du récepteur (celui du Deployment que vous créez juste avant) |
| `minimumpriority: ???` | seules les alertes les plus graves partent vers le récepteur (en minuscules) |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Route les alertes critiques vers un webhook (ici, un récepteur de test dans le cluster)
falcosidekick:
  config:
    webhook:
      address: http://recepteur-alertes.falco.svc.cluster.local:8080/
      minimumpriority: critical
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' valeurs-webhook.yaml
```


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Dans le cluster, un Service s'appelle `nom.namespace.svc.cluster.local` : le namespace (`falco`) est déjà écrit, il manque le nom. `kubectl -n falco get svc` le donne.
* On garde tout dans Loki, on ne **route** que le grave : le même niveau que la règle du Campus, mais en minuscules.

</details>

**c) Objectif :** ajouter ce routage à Falco, sans perdre ses autres réglages.

**Terminal `lab`**

```bash
# À compléter : met à jour Falco en GARDANT les réglages actuels, et ajoute le webhook
helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values -f valeurs-webhook.yaml

# Attend le redémarrage du routeur d'alertes (Falcosidekick)
kubectl -n falco rollout status deployment/falco-falcosidekick --timeout=90s
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* L'option est `--reuse-values` : sans elle, `helm upgrade` repartirait des valeurs par défaut du chart et oublierait vos réglages de l'étape 0.

</details>

**d) Objectif :** passer les tests d'acceptation : votre routage est **accepté** si seul le grave arrive au récepteur.

| N° | Exigence | Ce qui est attendu |
| :---: | :--- | :--- |
| 1 | L'alerte **Critical** (outil réseau) arrive au récepteur | `1` ou plus |
| 2 | L'alerte **Warning** (`/etc/shadow`) n'y arrive **pas** | `0` |

**Avant** de lancer, prédisez les deux nombres.

**Terminal `lab`**

```bash
# Alerte « Warning » : lecture de /etc/shadow
kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null

# Alerte « Critical » : outil réseau
kubectl -n campus exec deploy/campus-postgres -- nc -z -w 1 campus-backend 8080

# Compte les alertes « outil réseau » reçues par le récepteur
kubectl -n falco logs deployment/recepteur-alertes | grep -c "Campus - Outil de reconnaissance reseau"

# Compte les alertes « /etc/shadow » reçues par le récepteur
kubectl -n falco logs deployment/recepteur-alertes | grep -c "Read sensitive file untrusted"
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`1` (ou plus), puis `0`. Seule l'alerte critique est arrivée. La lecture de `/etc/shadow` reste dans Loki, sans déranger personne.

</div>

![Terminal lab : le récepteur a reçu les alertes graves (2), pas les alertes de moindre priorité (0)](images/atelier12-02-alertes-routees.png)

> **Chez vous :** `falcosidekick.config.discord.webhookurl` (ou `slack`, `teams`) envoie vers un vrai salon. Cette adresse est un **secret** : qui la connaît peut écrire dans votre salon. Ne l'écrivez dans aucun fichier du dépôt.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Choisissez **trois** alertes de cet atelier qui doivent réveiller quelqu'un la nuit. Pour chacune : qui la reçoit, et quel est son premier geste ?

</div>

---

## À retenir

* Trois regards complémentaires : l'**audit** (qui parle à l'API), les **journaux** (ce que fait l'application), **Falco** (ce que fait un processus dans un pod).
* Sans règle, pas d'alerte : ajoutez celles que **votre** application rend évidentes.
* Tout dans Loki ; vers les humains, **peu** d'alertes, mais des vraies, vers quelqu'un qui sait quoi faire.

---

## Critères de Validation (Checklist)

- [ ] Vous avez vu passer un shell, une lecture de `/etc/shadow`, un outil réseau et un pod privilégié.
- [ ] La règle `Campus - Outil de reconnaissance reseau` s'est déclenchée en `Critical`.
- [ ] Le récepteur de webhook a reçu l'alerte critique, et pas l'avertissement.

---

## Nettoyage

**Objectif :** libérer la mémoire : retirer Falco et Loki, puis le dossier de l'atelier.

**Terminal `lab`**

```bash
# Désinstalle Falco
helm uninstall falco -n falco

# Désinstalle Loki
helm uninstall loki -n monitoring

# Supprime les namespaces de l'atelier (et le Campus)
kubectl delete namespace falco monitoring campus

# Revient au dossier personnel et supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
cd ~
rm -rf ~/atelier12
```

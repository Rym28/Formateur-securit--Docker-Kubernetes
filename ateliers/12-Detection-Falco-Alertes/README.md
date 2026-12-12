# Atelier 12 : Détecter une intrusion : Falco et alertes

### Objectifs Pédagogiques :
* **Installer** Falco, qui observe les appels système de chaque conteneur, et **déclencher** des alertes réalistes : shell, lecture de `/etc/shadow`, outil réseau, pod privilégié.
* **Lire** une règle de détection propre à votre application, et la voir passer en `Critical`.
* **Router** les alertes : toutes vers Loki, les seules critiques vers un webhook (Discord, Slack, Teams).

> **Programme Dawan CYB102776-F, module 4** « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · Durée : 60 min
>
> Point traité : mettre en place des alertes sur les comportements anormaux (pods privilégiés, escalades, scans internes).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez **deux terminaux** sur votre machine : `ssh lab` (Atelier 00). Le premier sert à attaquer, le second à regarder les alertes.
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* Les « attaques » sont des commandes inoffensives qui **ressemblent** à ce que ferait un intrus.

</div>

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

## Étape 0 : Installer Falco (7 min)

**Résumé :** vous déployez le Campus, puis vous copiez les fichiers de l'atelier dans `~/atelier12`.

**Terminal `lab`**

```bash
# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de réglage dans ~/atelier12
cp -r ~/formation/ateliers/12-Detection-Falco-Alertes/starter ~/atelier12

# Ajoute les manifestes dans le même dossier
cp ~/formation/ateliers/12-Detection-Falco-Alertes/manifests/* ~/atelier12/

# Ajoute les scripts dans le même dossier
cp ~/formation/ateliers/12-Detection-Falco-Alertes/scripts/* ~/atelier12/

# Se place dans ce dossier
cd ~/atelier12
```

**Résumé :** vous ajoutez les dépôts Helm, puis vous installez Loki, qui gardera toutes les alertes. Si vous avez fait l'Atelier 10, Loki est déjà là : la commande ne change rien.

**Terminal `lab`**

```bash
# Ajoute le dépôt Helm de Grafana (Loki)
helm repo add grafana https://grafana.github.io/helm-charts

# Ajoute le dépôt Helm de Falco
helm repo add falcosecurity https://falcosecurity.github.io/charts

# Télécharge la liste à jour des charts
helm repo update

# Installe Loki dans le namespace monitoring, avec ses réglages
helm upgrade --install loki grafana/loki-stack --version 2.10.3 -n monitoring --create-namespace -f valeurs-loki.yaml
```

**Résumé :** vous installez Falco avec ses réglages et les règles du Campus, puis vous attendez qu'il démarre.

**Terminal `lab`**

```bash
# Installe Falco : réglages dans valeurs-falco.yaml, règles du Campus dans regles-campus.yaml
helm upgrade --install falco falcosecurity/falco --version 9.2.2 -n falco --create-namespace \
  -f valeurs-falco.yaml --set-file 'customRules.regles-campus\.yaml=regles-campus.yaml'

# Attend que Falco tourne sur le nœud (jusqu'à 4 minutes)
kubectl -n falco rollout status daemonset/falco --timeout=240s
```

Résultat attendu : `daemon set "falco" successfully rolled out`.

| Réglage de `valeurs-falco.yaml` | Ce qu'il fait |
| :--- | :--- |
| `driver.kind: modern_ebpf` | écoute le noyau sans module à compiler |
| règles `incubating` | ajoute des règles récentes : outils réseau, gestionnaires de paquets, pods privilégiés |
| `rule_matching: all` | une action peut déclencher plusieurs règles, dont les vôtres |
| `falcosidekick.config.loki` | chaque alerte part dans Loki |

---

## Exercice 1 : Déclencher et lire des alertes (23 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un intrus peut effacer des journaux, pas agir sans appels système : Falco le voit.
* Chaque alerte donne la **règle**, la **gravité**, la **commande exacte** et le **pod**.

</div>

**Résumé :** dans le **second** terminal, vous laissez tourner l'affichage des alertes du Campus.

**Terminal `lab`** (second terminal)

```bash
# Affiche les alertes du namespace campus en continu : heure, gravité, règle, pod (Ctrl+C pour arrêter)
bash ~/atelier12/suivre-alertes.sh
```

**Résumé :** dans le premier terminal, vous jouez l'attaquant qui a pris le pod `campus-postgres`. Une action à la fois : regardez le second terminal après chacune.

**Terminal `lab`**

```bash
# 1. Ouvre un shell dans le pod (tapez « exit » pour en sortir)
kubectl -n campus exec -it deploy/campus-postgres -- sh
```

**Résumé :** l'attaquant cherche des mots de passe, installe ses outils, sonde un voisin, puis dépose un fichier.

**Terminal `lab`**

```bash
# 2. Lit les empreintes de mots de passe du système
kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null

# 3. Utilise le gestionnaire de paquets, pour installer ses outils
kubectl -n campus exec deploy/campus-postgres -- apk info > /dev/null

# 4. Teste si le port 8080 du backend répond : le début d'un scan interne
kubectl -n campus exec deploy/campus-postgres -- nc -z -w 1 campus-backend 8080

# 5. Dépose un fichier dans /etc
kubectl -n campus exec deploy/campus-postgres -- touch /etc/porte-derobee
```

**Résumé :** l'attaquant lance un pod privilégié, pour sortir vers le nœud.

**Terminal `lab`**

```bash
# 6a. Affiche le pod privilégié (il ne fait que dormir)
cat pod-privilegie.yaml

# 6b. Crée ce pod
kubectl apply -f pod-privilegie.yaml
```

<details class="example" markdown>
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

## Exercice 2 : Lire une règle écrite pour le Campus (10 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Les règles livrées avec Falco sont génériques. **Votre** application rend certaines actions évidemment anormales : écrivez-les, en `Critical`.

</div>

**Résumé :** vous lisez les deux règles du Campus, à l'aide du tableau.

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

## Exercice 3 : Router les alertes (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une alerte que personne ne reçoit ne sert à rien ; une alerte toutes les cinq minutes non plus. On garde **tout** dans Loki, on **route** seulement le grave.

</div>

**Résumé :** un script interroge Loki et affiche les dernières alertes `Critical`. Lisez-le, puis lancez-le.

**Terminal `lab`**

```bash
# Affiche le script (chaque étape est commentée)
cat alertes-loki.sh

# Affiche les 3 dernières alertes Critical gardées dans Loki
bash alertes-loki.sh
```

Résultat attendu : des lignes `Critical` avec `Outil reseau lance dans le Campus | outil=nc …`.

**Résumé :** vous déployez un récepteur de test. Il joue le rôle de Discord ou Teams : il écrit dans son journal tout ce qu'il reçoit.

**Terminal `lab`**

```bash
# Crée le récepteur de test dans le namespace falco
kubectl apply -f recepteur-webhook.yaml

# Attend qu'il soit prêt
kubectl -n falco rollout status deployment/recepteur-alertes --timeout=90s

# Affiche le réglage : seules les alertes « critical » partent vers le récepteur
cat valeurs-webhook.yaml
```

**Résumé :** vous ajoutez ce réglage à Falco, sans toucher aux autres.

**Terminal `lab`**

```bash
# Met à jour Falco : garde les réglages actuels (--reuse-values) et ajoute le webhook
helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values -f valeurs-webhook.yaml

# Attend le redémarrage du routeur d'alertes (Falcosidekick)
kubectl -n falco rollout status deployment/falco-falcosidekick --timeout=90s
```

**Résumé :** vous déclenchez une alerte `Warning` puis une alerte `Critical`. Attendez 5 secondes, puis comptez ce que le récepteur a reçu.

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

Résultat attendu : `1` (ou plus), puis `0`. Seule l'alerte critique est arrivée. La lecture de `/etc/shadow` reste dans Loki, sans déranger personne.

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

**Résumé :** Falco et Loki occupent la mémoire : vous les retirez, puis vous supprimez le dossier.

**Terminal `lab`**

```bash
# Désinstalle Falco
helm uninstall falco -n falco

# Désinstalle Loki
helm uninstall loki -n monitoring

# Supprime les namespaces de l'atelier (et le Campus)
kubectl delete namespace falco monitoring campus

# Revient au dossier personnel et supprime le dossier de l'atelier
cd ~
rm -rf ~/atelier12
```

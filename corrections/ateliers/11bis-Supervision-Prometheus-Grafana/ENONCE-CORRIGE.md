# Énoncé corrigé — Atelier 11bis : Superviser la sécurité : Prometheus, Grafana et alertes (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Installer** Prometheus et Grafana, et **collecter** les métriques de l'API du Campus.
* **Repérer** dans les métriques deux comportements anormaux : un balayage de l'API et des essais de jetons sur l'API server.
* **Déclencher** des alertes Prometheus sur ces comportements.
* **Lire** un tableau de bord Grafana orienté sécurité.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 11</strong></p>

Mêmes objectifs que l'Atelier 11, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00). L'exercice 4 utilise aussi **PowerShell** sur votre PC et votre navigateur.
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier.
* Dans les fichiers YAML, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* Les « attaques » sont des commandes inoffensives qui **ressemblent** à ce que ferait un intrus.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/11bis-Supervision-Prometheus-Grafana/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

Les journaux de l'Atelier 10 racontent **chaque** événement. Mais personne ne lit 10 000 lignes par heure. L'équipe de l'Université Horizon veut **compter** : combien de pages inconnues demandées, combien de jetons refusés, combien de redémarrages. Un chiffre qui s'envole se voit sur un graphique, et déclenche une alerte.

```text
 API du Campus (/actuator/prometheus) ─┐
 API server, kubelet, état des pods ───┼──► Prometheus (lit toutes les 15 s) ──► règles d'alerte ──► alerte « firing »
                                       │                                   └──► Grafana (tableau « Campus - Sécurité »)
```

| Outil | Rôle | Équivalent côté journaux (Atelier 10) |
| :--- | :--- | :--- |
| **Prometheus** | **collecte** et garde les chiffres, évalue les règles d'alerte | Loki |
| **Grafana** | **affiche** les chiffres en graphiques | l'interface de Loki |
| **PodMonitor** | dit à Prometheus **quels pods** lire | la collecte de Promtail |

Les journaux **racontent**, les métriques **comptent** : on repère sur un graphique, on explique dans les journaux.

---

## Étape 0 : Préparer le Campus et installer la supervision

**a) Objectif :** préparer le Campus et les fichiers de l'atelier, et lire les réglages de la supervision.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas ; `--wait=true` : attend la fin de la suppression)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus de départ (sans effet s'il est déjà là)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de l'atelier dans ~/atelier11
cp -r ~/formation/ateliers/11bis-Supervision-Prometheus-Grafana/starter ~/atelier11

# Se place dans ce dossier
cd ~/atelier11

# Affiche les réglages de la supervision (chaque ligne est commentée)
cat valeurs-prometheus.yaml
```

**b) Objectif :** installer Prometheus et Grafana (chart *kube-prometheus-stack*, version figée) dans un namespace à part, `supervision` (environ une minute).

**Terminal `lab`**

```bash
# Déclare le dépôt Helm de la communauté Prometheus
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts

# Télécharge la liste à jour des charts
helm repo update

# Tire au hasard le mot de passe admin de Grafana (il n'est écrit dans aucun fichier) (`openssl rand -base64 N` : N octets tirés au hasard, écrits en texte)
GRAFANA_MDP="$(openssl rand -base64 18)"

# Installe Prometheus et Grafana, et attend qu'ils soient prêts (6 min au plus) (`upgrade --install` : installe si absent, sinon met à jour ; `--version` : une version figée du chart, la même pour tous ; `--create-namespace` : crée le namespace s'il n'existe pas ; `--set` : change une valeur du chart ; `--wait` : attend que tout soit prêt ; `--timeout` : délai maximal)
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack --version 94.4.0 -n supervision --create-namespace -f valeurs-prometheus.yaml --set grafana.adminPassword="$GRAFANA_MDP" --wait --timeout 6m

# Oublie le mot de passe dans ce terminal : il reste dans le Secret de Grafana
unset GRAFANA_MDP

# Liste les pods de la supervision
kubectl get pods -n supervision
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

5 pods `Running`, dont `prometheus-kube-prometheus-stack-prometheus-0`, `kube-prometheus-stack-grafana-…` et `…-node-exporter-…`.

</div>

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Pourquoi un namespace à part ?</strong></p>

`node-exporter` lit les mesures du **nœud** : il a besoin du réseau et des fichiers de la machine. La règle Pod Security `restricted` (Atelier 07) le refuserait, à raison. Un outil d'infrastructure de ce type va donc dans un namespace dédié, avec une **exception documentée**, jamais à côté des applications.

</div>

---

## Exercice 1 : Collecter les métriques de l'API du Campus

**a) Objectif :** faire lire à Prometheus les métriques que l'API du Campus publie déjà : écrire le PodMonitor.

**Terminal `lab`**

```bash
# Affiche 3 lignes des métriques publiées par l'API (compteurs de requêtes) (`-m3` : s'arrête aux 3 premières lignes)
kubectl exec -n campus deploy/campus-frontend -- curl -s campus-backend:8080/actuator/prometheus | grep -m3 http_server_requests_seconds_count
```

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro podmonitor-campus.yaml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| `app.kubernetes.io/name: ???` | l'étiquette des pods de l'API du Campus |
| `path: ???` | l'adresse où l'API publie ses métriques (la première commande ci-dessous l'appelle) |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 11 : demande à Prometheus de lire les métriques de l'API du Campus
# (Spring Boot Actuator expose /actuator/prometheus sur le port 8080)
apiVersion: monitoring.coreos.com/v1
kind: PodMonitor
metadata:
  name: campus-backend
  namespace: campus
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: campus-backend              # les pods de l'API
  podMetricsEndpoints:
  - portNumber: 8080                # port du conteneur
    path: /actuator/prometheus                       # adresse des métriques
    interval: 15s                   # lecture toutes les 15 secondes
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' podmonitor-campus.yaml

# Crée le PodMonitor
kubectl apply -f podmonitor-campus.yaml
```


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un PodMonitor choisit ses pods par **étiquette**, comme un Service : celle de l'API est `campus-backend`… sous quelle clé ? Elle est déjà écrite à gauche.
* L'adresse des métriques figure dans l'URL de la première commande, après le port 8080.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `http_server_requests_seconds_count{…status="200",uri="/api/dashboard"…}`, puis `podmonitor.monitoring.coreos.com/campus-backend created`.

</div>

**b) Objectif :** vérifier en **PromQL** que Prometheus lit bien la nouvelle cible (une à deux minutes ; le script `requete-prometheus.sh` affiche une ligne par réponse).

**Terminal `lab`**

```bash
# Attend 90 secondes que Prometheus lise le PodMonitor
sleep 90

# Affiche le script (il interroge Prometheus sur le port 30090)
cat requete-prometheus.sh

# À compléter : la cible du Campus est-elle lue ? (la métrique qui vaut 1 quand Prometheus joint sa cible)
bash requete-prometheus.sh 'up{namespace="campus"}'
```

Ce que fait `requete-prometheus.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| Requête | envoie votre requête PromQL à l'API de Prometheus (port 30090 de `lab`) | pas besoin du navigateur |
| Affichage | `jq` : une ligne par résultat, ses étiquettes puis sa valeur | un résultat lisible dans le terminal |

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Pour chaque cible, Prometheus crée lui-même la métrique `up` : 1 si la cible répond, 0 sinon.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

une ligne `… job=campus/campus-backend … pod=campus-backend-… => 1`. Relancez la dernière commande si elle n'affiche rien.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. `/actuator/prometheus` est lisible par **n'importe quel pod** du cluster. Que révèle-t-il à un attaquant ? Quel objet de l'Atelier 07 le réserverait à Prometheus ?

</div>

---

## Exercice 2 : Écrire deux règles d'alerte

**Objectif :** écrire deux règles d'alerte : un **balayage** de l'API du Campus (beaucoup de pages inconnues), et des **essais de jetons** sur l'API server.

Une alerte = une métrique, une fenêtre, un seuil et une durée. Quatre valeurs sont à écrire :

**1. Ouvrir le fichier**

**Terminal `lab`**

```bash
# Ouvre le fichier dans l'éditeur micro
micro regles-securite.yaml
```

**2. Compléter le fichier**

**À faire :** dans `micro`, remplacez les `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

| Ligne | Remplacez `???` par |
| :--- | :--- |
| règle 1 : `status="???"` | le code HTTP d'une page **qui n'existe pas** |
| règle 1 : `> ???` | le seuil : plus de **vingt** réponses de ce type en 5 minutes |
| règle 1 : `severity: ???` | le niveau le plus grave : un balayage doit réveiller quelqu'un |
| règle 2 : `result="???"` | le résultat d'une authentification **refusée** |

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 11 : deux alertes sur des comportements anormaux
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: campus-securite
  namespace: campus
spec:
  groups:
  - name: campus-securite
    rules:
    # 1. Un client demande beaucoup d'adresses qui n'existent pas : balayage (scan) de l'API
    - alert: CampusBalayageAPI
      expr: sum(increase(http_server_requests_seconds_count{application="campus-backend", status="404"}[5m])) > 20
      for: 30s
      labels:
        severity: critical
      annotations:
        summary: "Plus de 20 réponses 404 en 5 minutes sur l'API du Campus : balayage probable"
    # 2. L'API server refuse beaucoup de jetons : quelqu'un essaie des jetons volés ou devinés
    - alert: JetonsRefusesAPIServer
      expr: sum(increase(authentication_attempts{job="apiserver", result="error"}[5m])) > 20
      for: 30s
      labels:
        severity: warning
      annotations:
        summary: "Plus de 20 jetons refusés en 5 minutes par l'API server : essais de jetons"
```

</details>

**3. Appliquer et vérifier**

**Terminal `lab`**

```bash
# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' regles-securite.yaml

# Crée les règles
kubectl apply -f regles-securite.yaml

# Attend 60 secondes que Prometheus les charge
sleep 60

# Affiche l'état des deux règles
bash alertes.sh
```


<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* La slide « De la métrique à l'alerte : une règle Prometheus » montre une règle complète, avec son code HTTP, son seuil et son niveau.
* Deux niveaux sont utilisés ici : `warning` (la règle 2) et un niveau plus grave.
* Les valeurs entre guillemets sont des étiquettes : elles s'écrivent en minuscules, sans espace.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`CampusBalayageAPI => inactive` et `JetonsRefusesAPIServer => inactive` : les règles sont chargées, rien d'anormal pour l'instant.

</div>

| État | Sens |
| :--- | :--- |
| `inactive` | la condition est fausse |
| `pending` | la condition est vraie depuis moins de 30 s (`for: 30s`) |
| `firing` | l'alerte est **déclenchée** |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi attendre 30 secondes (`for: 30s`) avant de déclencher l'alerte ? Que se passerait-il avec un seuil de 1 au lieu de 20 ?

</div>

---

## Exercice 3 : Rejouer deux attaques et voir les alertes

**a) Objectif :** jouer un essai de jetons volés, et le mesurer en PromQL.

**Attaque, puis mesure :** jouez un essai de jetons (30 faux jetons envoyés à l'API server, un premier, puis 30 autres après 35 secondes). Puis **mesurez-le vous-même** en PromQL.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Relisez votre règle `JetonsRefusesAPIServer` (exercice 2) : la requête est la même, sans le `> seuil`. La valeur d'un jeton refusé pour le label `result` y est écrite.

</details>

**Terminal `lab`**

```bash
# Affiche le script de l'attaque
cat essayer-jetons.sh

# Lance l'attaque (environ 40 secondes)
bash essayer-jetons.sh

# À compléter : combien de jetons refusés en 5 minutes ? (la même expression que votre règle d'alerte, sans le seuil)
bash requete-prometheus.sh 'sum(increase(authentication_attempts{job="apiserver", result="error"}[5m]))'
```

Ce que fait `essayer-jetons.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| Premier essai | un faux jeton envoyé à l'API server, puis une pause de 35 secondes | Prometheus note le point de départ |
| 30 essais | `curl` vers l'API server (port 6443) avec 30 faux jetons | chaque essai est refusé (401) et compté par l'API server |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`30 jetons essayés (tous refusés)`, puis un nombre proche de **30 à 40**. Si le résultat est `0` ou très inférieur, attendez 15 secondes et relancez la dernière commande.

</div>

**b) Objectif :** jouer un balayage de l'API du Campus, et le mesurer en PromQL.

**Attaque, puis mesure :** jouez un balayage (depuis un pod, 60 adresses d'administration classiques demandées à l'API du Campus : `/admin`, `/.env`, `/backup.sql`…). Puis mesurez-le en PromQL : quel code HTTP répond l'API à une adresse qui n'existe pas ?

**Terminal `lab`**

```bash
# Affiche le script du balayage
cat balayer-api.sh

# Lance le balayage (environ 40 secondes)
bash balayer-api.sh

# À compléter : combien de réponses 404 en 5 minutes ? (la même expression que votre règle CampusBalayageAPI, sans le seuil)
bash requete-prometheus.sh 'sum(increase(http_server_requests_seconds_count{status="404"}[5m]))'
```

Ce que fait `balayer-api.sh` :

| Étape du script | Ce qu'elle fait | Pourquoi |
| :--- | :--- | :--- |
| Pod | `kubectl run balayage --image=curlimages/curl … --rm` | l'attaque vient de l'intérieur du cluster ; le pod disparaît à la fin |
| Premier essai | une requête, puis une pause de 35 secondes | Prometheus note le point de départ |
| Balayage | 60 requêtes vers des adresses classiques (`/admin`, `/.env`, `/backup.sql`…) | elles n'existent pas : l'API répond 404, et Prometheus les compte |

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`Balayage termine : 60 requetes envoyees`, puis un nombre proche de **60 à 70**. Si le résultat est `0` ou très inférieur, attendez 15 secondes (le temps que Prometheus relise l'API) et relancez la dernière commande.

</div>

**c) Objectif :** voir les deux alertes se déclencher.

**Prédire, puis vérifier :** vos deux mesures dépassent-elles les seuils de vos règles ? **Avant** de lire l'état des alertes, prédisez : lesquelles seront `firing` ? Puis vérifiez.

**Terminal `lab`**

```bash
# Attend une minute (la condition doit rester vraie 30 secondes)
sleep 60

# Affiche l'état des deux alertes
bash alertes.sh
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`CampusBalayageAPI => firing` et `JetonsRefusesAPIServer => firing`. Une alerte peut déjà être revenue à `inactive` si plus de 5 minutes sont passées : relancez son attaque, puis `bash alertes.sh` une minute plus tard.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le balayage venait d'un pod **dans** le cluster. Quel outil qui surveille les appels système du noyau (comme Falco) verrait le même attaquant, et qu'apporte chacun des deux ?
2. Ici, les alertes restent dans Prometheus (Alertmanager est désactivé). Qui, dans votre équipe, devrait les recevoir, et par quel canal ?

</div>

---

## Exercice 4 : Le tableau de bord « Campus - Sécurité »

**a) Objectif :** créer le tableau de bord ; Grafana le charge seul grâce à l'étiquette `grafana_dashboard: "1"`.

**Terminal `lab`**

```bash
# Affiche le début du fichier : une ConfigMap qui contient le tableau
head -12 tableau-securite.yaml

# Crée la ConfigMap du tableau de bord
kubectl apply -f tableau-securite.yaml
```

**b) Objectif :** ouvrir Grafana et Prometheus dans votre navigateur par un **tunnel SSH** (ports 30300 et 30090, fermés par le pare-feu AWS), comme à l'Atelier 00.

**Terminal `lab`**

```bash
# Affiche le mot de passe admin de Grafana, tiré au hasard à l'installation (à copier) (`-o jsonpath=…` : n'affiche qu'un champ de l'objet)
kubectl -n supervision get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

**PC (PowerShell)**

```powershell
# Ouvre un tunnel : localhost:3000 → Grafana, localhost:9090 → Prometheus (laissez cette fenêtre ouverte)
ssh -N -L 3000:localhost:30300 -L 9090:localhost:30090 lab
```

**Navigateur (PC)**

1. Ouvrez <http://localhost:3000>. Identifiant `admin`, mot de passe : celui affiché plus haut.
2. Menu **Dashboards** → **Campus - Sécurité**.
3. Relancez une attaque de l'exercice 3 dans le terminal `lab`, puis regardez le panneau correspondant monter (rafraîchissement : 30 s).

    ![Tableau Campus - Sécurité dans Grafana : pic de réponses 404 (balayage) et de jetons refusés, pods non prêts par namespace](images/atelier11-01-tableau-campus-securite.png)

4. Ouvrez <http://localhost:9090/alerts> : la page **Alerts** de Prometheus montre vos deux règles et leur état.

    ![Page Alerts de Prometheus filtrée sur FIRING : CampusBalayageAPI et JetonsRefusesAPIServer déclenchées (Watchdog est une alerte témoin, toujours active)](images/atelier11-03-alertes-firing.png)

5. Ouvrez <http://localhost:9090/targets?search=campus> : la cible de l'exercice 1 (`podMonitor/campus/campus-backend/0`) est `UP`.

    ![Page Target health de Prometheus : la cible campus-backend lue par le PodMonitor, état UP](images/atelier11-02-prometheus-cible.png)

| Panneau | Ce qu'il peut trahir |
| :--- | :--- |
| Réponses 4xx par adresse | un balayage (adresses inconnues en rafale) |
| Jetons refusés | un jeton volé ou deviné |
| Redémarrages de conteneurs | un plantage, un manque de mémoire, une exploitation |
| Pods non prêts | une panne, une image refusée, une règle d'admission qui bloque |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le mot de passe de Grafana a été tiré au hasard, et Grafana n'est joignable que par le tunnel. Pourquoi ne pas simplement ouvrir le port 30300 au pare-feu ? Comment exposeriez-vous Grafana en production ? (Ingress en HTTPS, authentification unique, ou accès réservé au réseau interne)
2. Choisissez **un** panneau à afficher en permanence dans votre équipe, et justifiez.

</div>

Fermez le tunnel : `Ctrl+C` dans la fenêtre PowerShell.

---

## À retenir

* Les **métriques comptent** ce que les journaux racontent : un chiffre qui s'envole se voit et déclenche une alerte.
* Un **PodMonitor** dit à Prometheus quels pods lire ; une **PrometheusRule** dit quand alerter (seuil + durée).
* Deux signaux de sécurité simples : les **404 en rafale** (balayage) et les **jetons refusés** (essais d'accès).
* Les outils d'infrastructure (node-exporter) vont dans un **namespace dédié**, avec une exception de sécurité documentée.

L'Atelier 12 regarde **à l'intérieur** des conteneurs : Falco détecte un shell, un outil réseau ou un pod privilégié.

---

## Critères de Validation (Checklist)

- [ ] `up{namespace="campus"}` vaut `1` : Prometheus lit l'API du Campus.
- [ ] Les deux règles sont passées de `inactive` à `firing` après les attaques.
- [ ] Le tableau « Campus - Sécurité » s'affiche dans Grafana et montre les attaques.

---

## Nettoyage

**Objectif :** remettre la machine propre (supervision, PodMonitor, règles, dossier), en gardant le Campus.

**Terminal `lab`**

```bash
# Supprime le PodMonitor et les règles d'alerte
kubectl delete -f podmonitor-campus.yaml -f regles-securite.yaml

# Désinstalle Prometheus et Grafana
helm uninstall kube-prometheus-stack -n supervision

# Supprime le namespace de la supervision
kubectl delete namespace supervision

# Revient au dossier personnel et supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
cd ~
rm -rf ~/atelier11
```

# Atelier 11 : Superviser la sécurité : Prometheus, Grafana et alertes

### Objectifs Pédagogiques :
* **Installer** Prometheus et Grafana, et **collecter** les métriques de l'API du Campus.
* **Repérer** dans les métriques deux comportements anormaux : un balayage de l'API et des essais de jetons sur l'API server.
* **Déclencher** des alertes Prometheus sur ces comportements.
* **Lire** un tableau de bord Grafana orienté sécurité.

> **Programme Dawan CYB102776-F, module 4** « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · Durée : 60 min
>
> Points traités : centraliser les événements de sécurité (ici, les **métriques** du cluster et des pods) · mettre en place des alertes sur les comportements anormaux (scans, essais d'accès).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00). L'exercice 4 utilise aussi **PowerShell** sur votre PC et votre navigateur.
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* Les « attaques » sont des commandes inoffensives qui **ressemblent** à ce que ferait un intrus.

</div>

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

## Étape 0 : Préparer le Campus et installer la supervision (5 min)

**Résumé :** vous déployez le Campus, vous copiez les fichiers de l'atelier, puis vous lisez les réglages de la supervision.

**Terminal `lab`**

```bash
# Déploie le Campus de départ (sans effet s'il est déjà là)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de l'atelier dans ~/atelier11
cp -r ~/formation/ateliers/11-Supervision-Prometheus-Grafana/starter ~/atelier11

# Se place dans ce dossier
cd ~/atelier11

# Affiche les réglages de la supervision (chaque ligne est commentée)
cat valeurs-prometheus.yaml
```

**Résumé :** vous installez Prometheus et Grafana (chart *kube-prometheus-stack*, version figée) dans un namespace à part, `supervision`. L'installation prend environ une minute.

**Terminal `lab`**

```bash
# Déclare le dépôt Helm de la communauté Prometheus
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts

# Télécharge la liste à jour des charts
helm repo update

# Installe Prometheus et Grafana, et attend qu'ils soient prêts (6 min au plus)
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack --version 94.4.0 -n supervision --create-namespace -f valeurs-prometheus.yaml --wait --timeout 6m

# Liste les pods de la supervision
kubectl get pods -n supervision
```

Résultat attendu : 5 pods `Running`, dont `prometheus-kube-prometheus-stack-prometheus-0`, `kube-prometheus-stack-grafana-…` et `…-node-exporter-…`.

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Pourquoi un namespace à part ?</strong></p>

`node-exporter` lit les mesures du **nœud** : il a besoin du réseau et des fichiers de la machine. La règle Pod Security `restricted` (Atelier 07) le refuserait, à raison. Un outil d'infrastructure de ce type va donc dans un namespace dédié, avec une **exception documentée**, jamais à côté des applications.

</div>

---

## Exercice 1 : Collecter les métriques de l'API du Campus (12 min)

**Résumé :** l'API du Campus publie déjà ses chiffres sur `/actuator/prometheus`. Vous les regardez, puis vous lisez le PodMonitor qui demande à Prometheus de les lire.

**Terminal `lab`**

```bash
# Affiche 3 lignes des métriques publiées par l'API (compteurs de requêtes)
kubectl exec -n campus deploy/campus-frontend -- curl -s campus-backend:8080/actuator/prometheus | grep -m3 http_server_requests_seconds_count

# Affiche le PodMonitor (chaque ligne est commentée)
cat podmonitor-campus.yaml

# Crée le PodMonitor
kubectl apply -f podmonitor-campus.yaml
```

Résultat attendu : des lignes `http_server_requests_seconds_count{…status="200",uri="/api/dashboard"…}`, puis `podmonitor.monitoring.coreos.com/campus-backend created`.

**Résumé :** Prometheus prend la nouvelle cible en compte en une à deux minutes. Le script `requete-prometheus.sh` lui pose une question en **PromQL** et affiche une ligne par réponse.

**Terminal `lab`**

```bash
# Attend 90 secondes que Prometheus lise le PodMonitor
sleep 90

# Affiche le script (il interroge Prometheus sur le port 30090)
cat requete-prometheus.sh

# La cible du Campus est-elle lue ? (1 = oui)
bash requete-prometheus.sh 'up{namespace="campus"}'
```

Résultat attendu : une ligne `… job=campus/campus-backend … pod=campus-backend-… => 1`. Relancez la dernière commande si elle n'affiche rien.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. `/actuator/prometheus` est lisible par **n'importe quel pod** du cluster. Que révèle-t-il à un attaquant ? Quel objet de l'Atelier 07 le réserverait à Prometheus ?

</div>

---

## Exercice 2 : Écrire deux règles d'alerte (10 min)

**Résumé :** vous lisez deux règles d'alerte : un **balayage** de l'API du Campus (beaucoup de pages inconnues), et des **essais de jetons** sur l'API server. Puis vous les créez.

**Terminal `lab`**

```bash
# Affiche les deux règles (chaque ligne est commentée)
cat regles-securite.yaml

# Crée les règles
kubectl apply -f regles-securite.yaml

# Attend 60 secondes que Prometheus les charge
sleep 60

# Affiche l'état des deux règles
bash alertes.sh
```

Résultat attendu : `CampusBalayageAPI => inactive` et `JetonsRefusesAPIServer => inactive` : les règles sont chargées, rien d'anormal pour l'instant.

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

## Exercice 3 : Rejouer deux attaques et voir les alertes (18 min)

**Résumé :** l'attaquant essaie 30 faux jetons sur l'API server. Le script envoie d'abord un essai, attend 35 secondes, puis envoie les 30 autres.

**Terminal `lab`**

```bash
# Affiche le script de l'attaque
cat essayer-jetons.sh

# Lance l'attaque (environ 40 secondes)
bash essayer-jetons.sh

# Combien de jetons refusés en 2 minutes ?
bash requete-prometheus.sh 'sum(increase(authentication_attempts{job="apiserver", result="error"}[2m]))'
```

Résultat attendu : `30 jetons essayés (tous refusés)`, puis un nombre proche de **30 à 40**. Si le résultat est `0`, attendez 15 secondes et relancez la dernière commande.

**Résumé :** depuis un pod du cluster, l'attaquant demande 60 adresses d'administration classiques à l'API du Campus (`/admin`, `/.env`, `/backup.sql`…). Elles n'existent pas : réponses 404.

**Terminal `lab`**

```bash
# Affiche le script du balayage
cat balayer-api.sh

# Lance le balayage (environ 40 secondes)
bash balayer-api.sh

# Combien de réponses 404 en 2 minutes ?
bash requete-prometheus.sh 'sum(increase(http_server_requests_seconds_count{status="404"}[2m]))'
```

Résultat attendu : `Balayage termine : 60 requetes envoyees`, puis un nombre proche de **60 à 70**.

**Résumé :** vous attendez une minute, puis vous regardez l'état des alertes.

**Terminal `lab`**

```bash
# Attend une minute (la condition doit rester vraie 30 secondes)
sleep 60

# Affiche l'état des deux alertes
bash alertes.sh
```

Résultat attendu : `CampusBalayageAPI => firing` et `JetonsRefusesAPIServer => firing`. Une alerte peut déjà être revenue à `inactive` si plus de 2 minutes sont passées : relancez son attaque, puis `bash alertes.sh` une minute plus tard.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le balayage venait d'un pod **dans** le cluster. Quelle alerte de l'Atelier 12 (Falco) verrait le même attaquant, et qu'apporte chacune des deux ?
2. Ici, les alertes restent dans Prometheus (Alertmanager est désactivé). Qui, dans votre équipe, devrait les recevoir, et par quel canal ?

</div>

---

## Exercice 4 : Le tableau de bord « Campus - Sécurité » (15 min)

**Résumé :** vous créez le tableau de bord. Grafana le charge seul grâce à l'étiquette `grafana_dashboard: "1"`.

**Terminal `lab`**

```bash
# Affiche le début du fichier : une ConfigMap qui contient le tableau
head -12 tableau-securite.yaml

# Crée la ConfigMap du tableau de bord
kubectl apply -f tableau-securite.yaml
```

**Résumé :** Grafana et Prometheus écoutent sur `lab` (ports 30300 et 30090), fermés par le pare-feu AWS. Vous ouvrez un **tunnel SSH** depuis votre PC, comme à l'Atelier 00.

**PC (PowerShell)**

```powershell
# Ouvre un tunnel : localhost:3000 → Grafana, localhost:9090 → Prometheus (laissez cette fenêtre ouverte)
ssh -N -L 3000:localhost:30300 -L 9090:localhost:30090 lab
```

**Navigateur (PC)**

1. Ouvrez <http://localhost:3000>. Identifiant `admin`, mot de passe `campus-grafana`.
2. Menu **Dashboards** → **Campus - Sécurité**.
3. Relancez une attaque de l'exercice 3 dans le terminal `lab`, puis regardez le panneau correspondant monter (rafraîchissement : 30 s).
4. Ouvrez <http://localhost:9090/alerts> : la page **Alerts** de Prometheus montre vos deux règles et leur état.

| Panneau | Ce qu'il peut trahir |
| :--- | :--- |
| Réponses 4xx par adresse | un balayage (adresses inconnues en rafale) |
| Jetons refusés | un jeton volé ou deviné |
| Redémarrages de conteneurs | un plantage, un manque de mémoire, une exploitation |
| Pods non prêts | une panne, une image refusée, une règle d'admission qui bloque |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le mot de passe de Grafana est dans `valeurs-prometheus.yaml`. Qu'en penser pour un vrai cluster ? (Atelier 06 : Secrets)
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

**Résumé :** vous supprimez la supervision (elle consomme de la mémoire), le PodMonitor, les règles et le dossier de l'atelier. Le Campus reste en place.

**Terminal `lab`**

```bash
# Supprime le PodMonitor et les règles d'alerte
kubectl delete -f podmonitor-campus.yaml -f regles-securite.yaml

# Désinstalle Prometheus et Grafana
helm uninstall kube-prometheus-stack -n supervision

# Supprime le namespace de la supervision
kubectl delete namespace supervision

# Revient au dossier personnel et supprime le dossier de l'atelier
cd ~
rm -rf ~/atelier11
```

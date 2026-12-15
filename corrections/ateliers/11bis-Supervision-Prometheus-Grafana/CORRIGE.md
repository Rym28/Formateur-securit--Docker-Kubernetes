# Corrigé — Atelier 11bis : Supervision de sécurité (Prometheus, Grafana, alertes) (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (65 min, version mission : environ 5 minutes de plus que l'atelier 11)** : Étape 0 : 5 (installation ≈ 1 min) · Ex. 1 collecte : 12 · Ex. 2 règles : 10 · Ex. 3 attaques et alertes : 18 · Ex. 4 Grafana : 15.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 3 a) mesure | `result="___"` | `error` → environ 30 à 40 |
| 3 b) mesure | `status="___"` | `404` → environ 60 à 70 |
| 3 c) prédiction | quelles alertes `firing` ? | les deux, si les mesures dépassent les seuils écrits à l'exercice 2 |

> *À dire (3 a-b) :* « Une alerte, c'est une requête que vous savez déjà écrire, plus un seuil et une durée. Mesurer d'abord, alerter ensuite. »

---

## Exercice 1 : Collecter les métriques de l'API du Campus

### Corrigé étape par étape

#### a) Faire lire à Prometheus les métriques que l'API du Campus publie déjà : écrire le PodMonitor.

Fichier complet (`solutions/podmonitor-campus.yaml`) :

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
      app.kubernetes.io/name: campus-backend   # les pods de l'API
  podMetricsEndpoints:
  - portNumber: 8080                # port du conteneur
    path: /actuator/prometheus      # adresse des métriques
    interval: 15s                   # lecture toutes les 15 secondes
```

Trous complétés : `app.kubernetes.io/name: campus-backend   # les pods de l'API` ; `path: /actuator/prometheus      # adresse des métriques`

```bash
kubectl exec -n campus deploy/campus-frontend -- curl -s campus-backend:8080/actuator/prometheus | grep -m3 http_server_requests_seconds_count
```

```bash
grep -c '???' podmonitor-campus.yaml
kubectl apply -f podmonitor-campus.yaml
```

#### b) Vérifier en PromQL que Prometheus lit bien la nouvelle cible (une à deux minutes ; le script `requete-prometheus.sh` affiche une ligne par réponse).

```bash
sleep 90
cat requete-prometheus.sh
bash requete-prometheus.sh 'up{namespace="campus"}'
```

Trous complétés : `bash requete-prometheus.sh 'up{namespace="campus"}'`

Résultat : des lignes `http_server_requests_seconds_count{…status="200",uri="/api/dashboard"…}`, puis `podmonitor.monitoring.coreos.com/campus-backend created` ; une ligne `… job=campus/campus-backend … pod=campus-backend-… => 1`. Relancez la dernière commande si elle n'affiche rien.

Réponses :
1. Le nom et la version des bibliothèques, les adresses de l'API, le volume d'activité : de quoi choisir une attaque. Une NetworkPolicy qui réserve le port à Prometheus (Atelier 07).
   > *À dire :* « Les métriques racontent l'intérieur de l'application. Elles doivent être lues par la supervision, pas par n'importe qui. »

---

## Exercice 2 : Écrire deux règles d'alerte

### Corrigé étape par étape

#### Écrire deux règles d'alerte : un balayage de l'API du Campus (beaucoup de pages inconnues), et des essais de jetons sur l'API server.

Fichier complet (`solutions/regles-securite.yaml`) :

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

Trous complétés : `expr: sum(increase(http_server_requests_seconds_count{application="campus-backend", status="404"}[5m])) > 20` ; `severity: critical` ; `expr: sum(increase(authentication_attempts{job="apiserver", result="error"}[5m])) > 20`

```bash
grep -c '???' regles-securite.yaml
kubectl apply -f regles-securite.yaml
sleep 60
bash alertes.sh
```

Résultat : `CampusBalayageAPI => inactive` et `JetonsRefusesAPIServer => inactive` : les règles sont chargées, rien d'anormal pour l'instant.

Réponses :
1. Éviter les fausses alertes sur un pic d'une seconde. Avec un seuil de 1, la moindre faute de frappe déclencherait l'alerte : plus personne ne la lirait.
   > *À dire :* « Une alerte qui sonne pour rien, on finit par ne plus l'entendre. Le seuil et la durée, c'est ce qui la rend crédible. »

---

## Exercice 3 : Rejouer deux attaques et voir les alertes

### Corrigé étape par étape

#### a) Jouer un essai de jetons volés, et le mesurer en PromQL.

```bash
cat essayer-jetons.sh
bash essayer-jetons.sh
bash requete-prometheus.sh 'sum(increase(authentication_attempts{job="apiserver", result="error"}[5m]))'
```

Trous complétés : `bash requete-prometheus.sh 'sum(increase(authentication_attempts{job="apiserver", result="error"}[5m]))'`

#### b) Jouer un balayage de l'API du Campus, et le mesurer en PromQL.

```bash
cat balayer-api.sh
bash balayer-api.sh
bash requete-prometheus.sh 'sum(increase(http_server_requests_seconds_count{status="404"}[5m]))'
```

Trous complétés : `bash requete-prometheus.sh 'sum(increase(http_server_requests_seconds_count{status="404"}[5m]))'`

#### c) Voir les deux alertes se déclencher.

```bash
sleep 60
bash alertes.sh
```

Résultat : `30 jetons essayés (tous refusés)`, puis un nombre proche de **30 à 40**. Si le résultat est `0` ou très inférieur, attendez 15 secondes et relancez la dernière commande ; `Balayage termine : 60 requetes envoyees`, puis un nombre proche de **60 à 70** ; `CampusBalayageAPI => firing` et `JetonsRefusesAPIServer => firing`. Une alerte peut déjà être revenue à `inactive` si plus de 5 minutes sont passées : relancez son attaque, puis `bash alertes.sh` une minute plus tard.

Réponses :
1. Falco voit l'outil lancé dans le pod (appels système) ; Prometheus voit l'**effet** sur l'application (404 en rafale). Falco dit qui et comment, Prometheus combien et depuis quand.
   > *À dire :* « Falco voit le voleur qui force la serrure ; Prometheus voit le compteur de tentatives qui s'affole. Les deux ensemble racontent l'histoire. »
2. L'astreinte ou l'exploitation, par Alertmanager vers Teams, Slack ou un outil d'astreinte.
   > *À dire :* « Une alerte que personne ne reçoit n'existe pas. »

---

## Exercice 4 : Le tableau de bord « Campus - Sécurité »

### Corrigé étape par étape

#### a) Créer le tableau de bord ; Grafana le charge seul grâce à l'étiquette `grafana_dashboard: "1"`.

```bash
head -12 tableau-securite.yaml
kubectl apply -f tableau-securite.yaml
```

#### b) Ouvrir Grafana et Prometheus dans votre navigateur par un tunnel SSH (ports 30300 et 30090, fermés par le pare-feu AWS), comme à l'Atelier 00.

```bash
kubectl -n supervision get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

Réponses :
1. Ouvrir le port 30300 exposerait la page de connexion de Grafana à Internet, en HTTP. En production : Ingress en HTTPS, authentification unique, ou accès réservé au réseau interne.
   > *À dire :* « Un tableau de bord de sécurité est une cible : il montre où sont les faiblesses. On n'y accède que par un chemin protégé. »
2. Ouverte. Bon choix : « jetons refusés » ou « 4xx par adresse » (signaux d'attaque) plutôt que la mémoire.
   > *À dire :* « On affiche ce qui annonce une attaque, pas seulement ce qui annonce une panne. »

---

## Pièges fréquents

* `path: actuator/prometheus` sans barre initiale (cible `down`) ; `status=404` sans guillemets (règle refusée par l'opérateur : `kubectl apply` cite l'erreur PromQL).

---

## Pour le formateur

### Mesuré sur `lab-test` (k3s v1.37.3, chart 94.4.0, opérateur v0.95.2, 12/12/2026)

* Installation `--wait` : 57 s, 5 pods. Cibles : apiserver, coredns, kubelet (×3), kube-state-metrics, node-exporter, Grafana, opérateur, Prometheus.
* PodMonitor pris en compte en ≈ 1 min 30 : `up{namespace="campus"} => 1`.
* Règles chargées en < 60 s (`inactive`).
* `essayer-jetons.sh` : `authentication_attempts{job="apiserver",result="error"}` (et non `failure`) ; `increase[5m]` ≈ 41 → `JetonsRefusesAPIServer => firing`.
* `balayer-api.sh` : 60 réponses 404 comptées sous `uri="/**"` ; `increase[5m]` ≈ 70 → `CampusBalayageAPI => firing`.
* Tableau « Campus - Sécurité » chargé par le sidecar en < 40 s ; source de données `uid=prometheus`.

### Ce qui peut casser

| Symptôme | Cause | Remède |
| :--- | :--- | :--- |
| `node-exporter` ne démarre pas (`violates PodSecurity "restricted"`) | installation dans `monitoring`, namespace marqué `restricted` par l'Atelier 08 | installer dans `supervision`, comme l'énoncé |
| `up{namespace="campus"}` vide | moins de 2 min après le PodMonitor | attendre et relancer |
| requête à `0` après une attaque | `increase()` ne compte pas la toute première valeur d'une série | les scripts font un premier essai puis une pause : relancer l'attaque |
| alerte revenue à `inactive` | plus de 5 min depuis l'attaque (fenêtre `[5m]`) | relancer l'attaque, `alertes.sh` une minute après |
| Grafana injoignable dans le navigateur | tunnel SSH non ouvert ou fermé | relancer `ssh -N -L 3000:localhost:30300 -L 9090:localhost:30090 lab` (en secours, la formatrice peut ouvrir le port le temps de l'exercice : `bash ~/lancer-lab.sh --ouvrir-grafana`, puis `--fermer-grafana`) |
| mot de passe Grafana inconnu | tiré au hasard à l'installation | `kubectl -n supervision get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' \| base64 -d` |
| manque de mémoire | Loki, Falco et Prometheus ensemble sur 8 Go | faire le nettoyage de l'atelier (désinstallation) |

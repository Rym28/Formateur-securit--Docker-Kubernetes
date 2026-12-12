# Corrigé — Atelier 11 : Supervision de sécurité (Prometheus, Grafana, alertes)

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

Inspiré de l'atelier 08-bis de la formation DevOps (kube-prometheus-stack, tableau de bord par ConfigMap) et du Lab-04 de la formatrice, recentré sur la **sécurité** (programme, module 4 : centraliser les événements, alerter sur les comportements anormaux).

## Timing (60 min)

Étape 0 : 5 (installation ≈ 1 min) · Ex. 1 collecte : 12 · Ex. 2 règles : 10 · Ex. 3 attaques et alertes : 18 · Ex. 4 Grafana : 15.

## Trous à compléter

Fichiers complets dans `solutions/`.

| Exercice | Attendu |
| :--- | :--- |
| 1 | `podmonitor-campus.yaml` : `app.kubernetes.io/name: campus-backend`, `path: /actuator/prometheus` |
| 1 | `bash requete-prometheus.sh 'up{namespace="campus"}'` |
| 2 | `regles-securite.yaml` : `status="404"`, `> 20`, `severity: critical`, `result="error"` |

Erreurs fréquentes : `path: actuator/prometheus` sans barre initiale (cible `down`) ; `status=404` sans guillemets (règle refusée par l'opérateur : `kubectl apply` cite l'erreur PromQL).

## Mesuré sur `lab-test` (k3s v1.37.3, chart 94.4.0, opérateur v0.95.2, 12/12/2026)

* Installation `--wait` : 57 s, 5 pods. Cibles : apiserver, coredns, kubelet (×3), kube-state-metrics, node-exporter, Grafana, opérateur, Prometheus.
* PodMonitor pris en compte en ≈ 1 min 30 : `up{namespace="campus"} => 1`.
* Règles chargées en < 60 s (`inactive`).
* `essayer-jetons.sh` : `authentication_attempts{job="apiserver",result="error"}` (et non `failure`) ; `increase[2m]` ≈ 41 → `JetonsRefusesAPIServer => firing`.
* `balayer-api.sh` : 60 réponses 404 comptées sous `uri="/**"` ; `increase[2m]` ≈ 70 → `CampusBalayageAPI => firing`.
* Tableau « Campus - Sécurité » chargé par le sidecar en < 40 s ; source de données `uid=prometheus`.

## Réponses

**Exercice 1**
1. Le nom et la version des bibliothèques, les adresses de l'API (`uri`), le volume d'activité, la mémoire : de quoi choisir une attaque. Une NetworkPolicy qui n'autorise le port 8080 du backend qu'au frontend et au namespace `supervision` (Atelier 07).

**Exercice 2**
1. Éviter les fausses alertes sur un pic d'une seconde (fatigue d'alerte). Avec un seuil de 1, la moindre faute de frappe d'un utilisateur déclencherait l'alerte : plus personne ne la lirait.

**Exercice 3**
1. Falco (Atelier 12) voit l'outil `curl` lancé dans un pod et le réseau sortant (appels système) ; Prometheus voit l'**effet** sur l'application (404 en rafale). Falco dit **qui** et **comment**, Prometheus dit **combien** et **depuis quand**.
2. L'astreinte ou l'équipe d'exploitation, par Alertmanager vers Teams, Slack ou un outil d'astreinte ; une alerte non reçue n'existe pas.

**Exercice 4**
1. Mot de passe en clair dans un fichier versionné : à mettre dans un Secret (`grafana.admin.existingSecret`), idéalement avec une authentification d'entreprise (SSO) et Grafana non exposé.
2. Ouverte. Bon choix : « jetons refusés » ou « 4xx par adresse » (signaux d'attaque) plutôt que la mémoire.

## Ce qui peut casser

| Symptôme | Cause | Remède |
| :--- | :--- | :--- |
| `node-exporter` ne démarre pas (`violates PodSecurity "restricted"`) | installation dans `monitoring`, namespace marqué `restricted` par l'Atelier 08 | installer dans `supervision`, comme l'énoncé |
| `up{namespace="campus"}` vide | moins de 2 min après le PodMonitor | attendre et relancer |
| requête à `0` après une attaque | `increase()` ne compte pas la toute première valeur d'une série | les scripts font un premier essai puis une pause : relancer l'attaque |
| alerte revenue à `inactive` | plus de 2 min depuis l'attaque (fenêtre `[2m]`) | relancer l'attaque, `alertes.sh` une minute après |
| Grafana injoignable dans le navigateur | tunnel SSH non ouvert ou fermé | relancer `ssh -N -L 3000:localhost:30300 -L 9090:localhost:30090 lab` (en secours, la formatrice peut ouvrir le port le temps de l'exercice : `bash ~/lancer-lab.sh --ouvrir-grafana`, puis `--fermer-grafana`) |
| mot de passe Grafana inconnu | tiré au hasard à l'installation | `kubectl -n supervision get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' \| base64 -d` |
| manque de mémoire | Loki, Falco et Prometheus ensemble sur 8 Go | faire le nettoyage de l'atelier (désinstallation) |

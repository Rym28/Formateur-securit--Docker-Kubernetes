# Lab 04 — Monitoring de sécurité avec Prometheus et Grafana

## Objectif

Les métriques révèlent les anomalies volumétriques invisibles dans les logs : pic de requêtes refusées, explosion de crash loops, création massive de pods. Prometheus collecte ces métriques en continu. Grafana les visualise. Ce lab installe la stack complète, génère un événement réel, et l'observe dans Grafana.

**La règle : ce qui n'est pas mesuré ne peut pas être détecté.**

> **Note :** ce lab est **autonome** — il n'a pas besoin du Lab 03. Si tu as suivi le Lab 03, assure-toi d'avoir fait le nettoyage complet avant de commencer.

---

## Prérequis — Vérifier un départ propre

```bash
kubectl get namespace monitoring 2>/dev/null && echo "ATTENTION: namespace monitoring existe encore" || echo "OK: namespace monitoring absent"
```

> Si le namespace existe encore, attends qu'il soit supprimé ou force :
> ```bash
> kubectl delete namespace monitoring --ignore-not-found
> kubectl get namespace monitoring --watch
> ```
> Ctrl+C quand il disparaît.

---

## Étape 1 — Installer kube-prometheus-stack

Ajouter le dépôt Helm :

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
```

Installer la stack complète :

```bash
helm install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  --set prometheus.prometheusSpec.retention=7d \
  --set grafana.adminPassword=SecurePassword123 \
  --wait --timeout=300s
```

Vérifier que les pods sont en Running :

```bash
kubectl get pods -n monitoring | grep -E "prometheus|grafana|alertmanager"
```

> `kube-prometheus-stack` déploie Prometheus, Grafana, Alertmanager, et un ensemble de règles préconfigurées pour Kubernetes. L'installation prend 2 à 5 minutes.

---

## Étape 2 — Accéder à Grafana

Attends que Grafana soit en état Ready :

```bash
kubectl wait --for=condition=Ready pod \
  -l app.kubernetes.io/name=grafana \
  -n monitoring \
  --timeout=120s
```

Expose Grafana via NodePort sur le port 32000 :

```bash
kubectl -n monitoring patch service kube-prometheus-stack-grafana \
  -p '{"spec": {"type": "NodePort","ports":[{"port":80,"nodePort":32000,"targetPort":3000}]}}'
```

Ouvre dans ton navigateur :

```
http://<EC2-PUBLIC-IP>:32000
```

Récupère les credentials :

```bash
echo "Username: $(kubectl -n monitoring get secret kube-prometheus-stack-grafana \
  -o jsonpath='{.data.admin-user}' | base64 --decode)"
echo "Password: $(kubectl -n monitoring get secret kube-prometheus-stack-grafana \
  -o jsonpath='{.data.admin-password}' | base64 --decode)"
```

> Connecte-toi avec les credentials affichés. Tu dois voir la page d'accueil Grafana avec plusieurs dashboards Kubernetes déjà présents.

---

## Étape 3 — Vérifier que Prometheus est la datasource active

Vérifie que Prometheus est bien déclaré `isDefault: true` :

```bash
kubectl get configmap kube-prometheus-stack-grafana-datasource -n monitoring -o yaml | grep isDefault
```

> La sortie doit afficher `isDefault: true`. Si c'est `false`, corrige :
> ```bash
> kubectl edit configmap kube-prometheus-stack-grafana-datasource -n monitoring
> # → mettre isDefault: true, sauvegarder
> kubectl delete pod -n monitoring -l app.kubernetes.io/name=grafana
> kubectl wait --for=condition=Ready pod -l app.kubernetes.io/name=grafana -n monitoring --timeout=120s
> ```

Dans Grafana → **Connections → Data sources**, vérifie que **Prometheus** apparaît avec la mention `default`.

---

## Étape 4 — Générer un pod en CrashLoop

Lance un pod avec une commande qui se termine immédiatement avec un code d'erreur :

```bash
kubectl run crash-test \
  --image=alpine:3.18 \
  --restart=Always \
  -- sh -c "exit 1"
```

Observe le comportement en temps réel :

```bash
kubectl get pod crash-test --watch
```

> Le pod passe d'abord en `Error`, puis Kubernetes tente de le redémarrer. Après quelques tentatives, il passe en `CrashLoopBackOff`. Arrête le watch avec `Ctrl+C` après avoir observé ce statut.

---

## Étape 5 — Observer dans Grafana avec Prometheus

### 5.1 — Explorer les métriques en temps réel

Dans Grafana, dans la **barre latérale gauche**, clique sur **Explore** (icône boussole 🧭).

En haut, dans le menu déroulant, vérifie que la datasource sélectionnée est **Prometheus**.

Bascule de **Builder** vers **Code** en cliquant sur le bouton en haut à droite de la zone de requête.

Clique sur **Metrics browser**, cherche `kube_pod_container_status_waiting_reason` et sélectionne-la.

Appuie sur **Run query** (bouton bleu en haut à droite).

> **Ce que tu observes :** le pod `crash-test` apparaît avec la valeur `1` et le label `reason="CrashLoopBackOff"`. Prometheus scrape les métriques Kubernetes toutes les 15 secondes.

### 5.2 — Deux dashboards préconfigurés à connaître

Accède-y via **Dashboards → Browse** dans la barre latérale.

**Dashboard : Kubernetes / Compute Resources / Pod**

Affiche la consommation CPU et mémoire de chaque pod. Utile pour détecter un pod qui consomme anormalement de ressources.

**Dashboard : Kubernetes / API server**

Affiche toutes les requêtes vers l'API Kubernetes avec leur code de retour (200, 403, 401...). Un pic de 403 signale des tentatives d'accès refusées.

---

## Nettoyage

```bash
# Supprimer le pod de test
kubectl delete pod crash-test --ignore-not-found

# Supprimer kube-prometheus-stack
helm uninstall kube-prometheus-stack -n monitoring

# Supprimer les ressources résiduelles
kubectl delete all -l release=kube-prometheus-stack -n monitoring --ignore-not-found
kubectl delete configmap -l release=kube-prometheus-stack -n monitoring --ignore-not-found
kubectl delete secret -l release=kube-prometheus-stack -n monitoring --ignore-not-found
kubectl delete crd -l release=kube-prometheus-stack --ignore-not-found 2>/dev/null || true

# Supprimer le namespace
kubectl delete namespace monitoring --ignore-not-found

# Supprimer le dépôt Helm
helm repo remove prometheus-community
```

> Vérifie :
> ```bash
> kubectl get namespace monitoring
> ```
> Doit retourner `Error from server (NotFound)`.

---

## Points clés

- `kube-prometheus-stack` déploie Prometheus + Grafana + Alertmanager en une seule commande Helm
- Prometheus scrape les métriques Kubernetes toutes les 15 secondes sous forme de séries temporelles
- `kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"}` détecte les pods en échec persistant
- Dans Grafana Explore, toujours vérifier la datasource sélectionnée dans le menu déroulant en haut
- Les dashboards Kubernetes préconfigurés couvrent l'essentiel sans configuration manuelle

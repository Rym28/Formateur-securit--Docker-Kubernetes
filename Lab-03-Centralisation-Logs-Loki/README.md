# Lab 03 — Centralisation des logs avec Loki

## Objectif

Dans un cluster Kubernetes, les logs des pods disparaissent quand un pod redémarre ou est supprimé. Loki résout ce problème : il centralise les logs de tous les pods en temps réel dans un seul endroit interrogeable.

> **⚠️ Choix de ce lab :** ce lab utilise **Loki seul, sans Grafana**. La connexion Grafana ↔ Loki pose des problèmes de DNS/réseau fréquents sur AWS EC2 selon la configuration du cluster. On interroge Loki directement via son API HTTP — c'est plus fiable et ça t'apprend l'outil sous-jacent. Grafana + Prometheus arrivent au Lab 04.

**La règle : un log non centralisé est un log perdu.**

---

## Étape 1 — Installer loki-stack

Ajoute le dépôt Helm Grafana :

```bash
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update
```

Installe `loki-stack` avec Grafana **désactivé** (on n'en a pas besoin ici) :

```bash
helm install loki grafana/loki-stack \
  --namespace monitoring \
  --create-namespace \
  --set grafana.enabled=false
```

Attends que Loki et Promtail soient en `Running` :

```bash
kubectl get pods -n monitoring -w
```

> Arrête le watch avec `Ctrl+C` quand `loki-0` et tous les pods `promtail-*` affichent `1/1 Running`. Cela prend 1 à 2 minutes.

Vérifie que le service ClusterIP Loki est bien créé :

```bash
kubectl get svc loki -n monitoring
```

> Tu dois voir `loki` avec `TYPE=ClusterIP` et `PORT(S)=3100/TCP`.

---

## Étape 2 — Exposer Loki temporairement via NodePort pour les tests

Loki est un service ClusterIP (interne au cluster). Pour pouvoir l'interroger depuis ton terminal EC2, expose-le temporairement :

```bash
kubectl -n monitoring patch service loki \
  -p '{"spec": {"type": "NodePort","ports":[{"port":3100,"nodePort":32100,"targetPort":3100,"protocol":"TCP"}]}}'
```

Assigne manuellement l'IP publique de ton instance EC2 :

```bash
NODE_IP=<EC2-PUBLIC-IP>
```

> Remplace `<EC2-PUBLIC-IP>` par ton IP publique EC2, visible dans la console AWS ou via `curl -s ifconfig.me`.

Vérifie que Loki répond :

```bash
curl -s http://${NODE_IP}:32100/ready
```

> Doit retourner `ready`.

---

## Étape 3 — Générer des logs réels

Crée un pod qui génère des logs :

```bash
kubectl run log-generator \
  --image=alpine:3.19 \
  --restart=Never \
  -- sh -c "for i in \$(seq 1 30); do echo \"EVENT \$i: suspicious access attempt from 10.0.0.1\"; sleep 1; done"
```

Attends que le pod finisse :

```bash
sleep 35
kubectl get pod log-generator
```

> Le pod doit être en état `Completed`.

---

## Étape 4 — Interroger Loki via son API HTTP

### 4.1 — Voir les labels disponibles

```bash
curl -s "http://${NODE_IP}:32100/loki/api/v1/labels" | jq .
```

> Tu verras des labels comme `namespace`, `pod`, `container`, `app`. Ce sont les dimensions de filtrage de Loki.

### 4.2 — Requête LogQL : tous les logs du pod

```bash
curl -s -G "http://${NODE_IP}:32100/loki/api/v1/query_range" \
  --data-urlencode 'query={pod="log-generator"}' \
  --data-urlencode "start=$(date -d '1 hour ago' +%s)000000000" \
  --data-urlencode "end=$(date +%s)000000000" \
  --data-urlencode "limit=50" \
  --data-urlencode "direction=forward" \
  | jq -r '.data.result[].values[][1]'
```

> Tu dois voir tes 30 lignes `EVENT N: suspicious access attempt from 10.0.0.1`.
>
> **Note importante :** `direction=forward` est obligatoire ici. Sans lui, Loki cherche en ordre inverse depuis `end` et peut retourner un résultat vide si les logs sont anciens de plus de quelques minutes. Toujours utiliser `direction=forward` pour des pods `Completed`.

### 4.3 — Filtrer par mot-clé (équivalent LogQL `|=`)

```bash
curl -s -G "http://${NODE_IP}:32100/loki/api/v1/query_range" \
  --data-urlencode 'query={namespace="default"} |= "suspicious"' \
  --data-urlencode "start=$(date -d '1 hour ago' +%s)000000000" \
  --data-urlencode "end=$(date +%s)000000000" \
  --data-urlencode "limit=50" \
  --data-urlencode "direction=forward" \
  | jq -r '.data.result[].values[][1]'
```

### 4.4 — Logs du namespace monitoring (Loki lui-même)

```bash
curl -s -G "http://${NODE_IP}:32100/loki/api/v1/query_range" \
  --data-urlencode 'query={namespace="monitoring"}' \
  --data-urlencode "start=$(date -d '1 hour ago' +%s)000000000" \
  --data-urlencode "end=$(date +%s)000000000" \
  --data-urlencode "limit=20" \
  --data-urlencode "direction=forward" \
  | jq -r '.data.result[].values[][1]' | head -10
```

---

## Étape 5 — Comprendre ce que tu viens de faire

- **Promtail** tourne comme DaemonSet sur chaque nœud et collecte les logs de tous les containers via les fichiers `/var/log/pods/...` — sans aucune modification des applications.
- **Loki** indexe les **labels** (namespace, pod, container) mais **pas le contenu** des logs — c'est pourquoi il est léger et rapide.
- **LogQL** est la syntaxe de requête : `{label="valeur"}` sélectionne les streams, `|= "mot"` filtre les lignes.
- L'API HTTP `/loki/api/v1/query_range` est exactement ce que Grafana appelle en interne — tu viens d'utiliser Loki comme Grafana le ferait.

---

## Nettoyage

```bash
# Supprimer le pod de test
kubectl delete pod log-generator --ignore-not-found

# Supprimer loki-stack
helm uninstall loki -n monitoring

# Nettoyage complet du namespace monitoring
kubectl delete all -l app=loki -n monitoring --ignore-not-found
kubectl delete all -l app=promtail -n monitoring --ignore-not-found
kubectl delete configmap loki-loki-stack -n monitoring --ignore-not-found

# Supprimer le namespace
kubectl delete namespace monitoring --ignore-not-found

# Supprimer le dépôt Helm
helm repo remove grafana
```

> Vérifie :
> ```bash
> kubectl get namespace monitoring
> ```
> Doit retourner `Error from server (NotFound)`.

---

## Points clés

- `loki-stack` déploie Loki + Promtail en une commande — Promtail collecte **automatiquement** les logs de tous les pods
- Loki indexe les labels, pas le contenu — il est conçu pour être léger et s'intégrer avec des systèmes de métriques
- L'URL interne Kubernetes pour Loki est `http://loki.monitoring.svc.cluster.local:3100` (forme complète) ou `http://loki:3100` (depuis un pod dans le même namespace `monitoring`)
- `|= "mot-clé"` filtre les lignes contenant un mot-clé — base de la détection par pattern
- Toujours ajouter `direction=forward` aux requêtes `query_range` — sans lui, Loki cherche en ordre inverse depuis `end` et retourne vide sur des pods `Completed`
- `jq -r '.data.result[].values[][1]'` extrait directement les lignes de log du JSON Loki

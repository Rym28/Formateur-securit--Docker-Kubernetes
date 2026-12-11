# Lab 05 — Détection de comportements anormaux avec Falco

## Objectif

Prometheus détecte les anomalies de métriques. Loki centralise les logs applicatifs. Falco fait quelque chose de différent : il surveille les **appels système** (syscalls) au niveau du kernel Linux, directement à l'intérieur de chaque container. Un attaquant qui ouvre un shell dans un pod, écrit dans des répertoires système, ou tente une élévation de privilèges ne peut pas cacher ces actions à Falco — elles passent toutes par le kernel.

**La règle : un comportement suspect au niveau kernel est la signature d'une intrusion.**

> **Choix de ce lab :** Falco seul, **sans Grafana, sans Loki**. Les alertes sont lues directement dans les logs du DaemonSet Falco avec `kubectl logs`. C'est la méthode la plus fiable et la plus directe.

---

## Prérequis — Vérifier un départ propre

```bash
kubectl get namespace falco 2>/dev/null && echo "ATTENTION: namespace falco existe encore" || echo "OK"
```

> Si le namespace existe encore :
> ```bash
> kubectl delete namespace falco --ignore-not-found
> ```

---

## Étape 1 — Installer Falco

Falco tourne comme un **DaemonSet** : un pod Falco sur chaque nœud surveille tous les containers qui s'y exécutent. Il utilise le driver **eBPF** — une technologie kernel Linux moderne qui permet d'inspecter les syscalls sans modifier le kernel.

Ajoute le dépôt Helm :

```bash
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm repo update
```

Installe Falco sans Falcosidekick :

```bash
helm install falco falcosecurity/falco \
  --namespace falco \
  --create-namespace \
  --set driver.kind=ebpf \
  --set falcosidekick.enabled=false \
  --wait --timeout=180s
```

Attends que le DaemonSet soit prêt :

```bash
kubectl rollout status daemonset/falco -n falco
```

Vérifie que Falco tourne et émet déjà des alertes :

```bash
kubectl logs -n falco -l app.kubernetes.io/name=falco --tail=5 -c falco
```

> Tu dois voir des lignes JSON avec des champs `"rule"`, `"priority"`, `"output"`. Falco détecte immédiatement les connexions des pods système vers l'API Kubernetes — c'est normal et attendu.

---

## Étape 2 — Créer un pod de test

```bash
kubectl run falco-test \
  --image=alpine:3.19 \
  --restart=Never \
  -- sleep 3600

kubectl wait --for=condition=Ready pod/falco-test --timeout=60s
```

---

## Étape 3 — Déclencher des alertes Falco

Falco génère beaucoup de `Notice` sur les pods système. Pour voir clairement tes alertes, ouvre **deux terminaux** côte à côte.

### Terminal 1 — Surveiller Falco en temps réel (laisser tourner)

```bash
kubectl logs -n falco -l app.kubernetes.io/name=falco -c falco -f \
  | grep --line-buffered -v "Contact K8S API Server" \
  | jq -r '[.time, .priority, .rule, .output] | @tsv' 2>/dev/null \
  || kubectl logs -n falco -l app.kubernetes.io/name=falco -c falco -f \
     | grep --line-buffered -v "Contact K8S API Server"
```

> Ce filtre exclut le bruit des `Contact K8S API Server` (comportement normal des pods système) et affiche les vrais événements suspects. Laisse cette commande tourner.

### Terminal 2 — Déclencher les alertes

**Alerte 1 : Terminal shell dans un container**

C'est la règle `Terminal shell in container` — l'une des plus importantes en production car elle indique qu'un attaquant a obtenu un accès interactif.

```bash
kubectl exec -it falco-test -- sh
```

Dans le shell, tape quelques commandes puis quitte :

```bash
ls /etc
whoami
exit
```

> Dans le Terminal 1, l'alerte `rule: Terminal shell in container` avec `priority: Notice` apparaît dans les secondes qui suivent — attends 10 à 15 secondes si elle n'est pas immédiatement visible.

**Alerte 2 : Écriture dans un répertoire binaire système**

```bash
kubectl exec falco-test -- sh -c "touch /bin/backdoor 2>/dev/null || true"
```

> Dans le Terminal 1 : alerte `Write below binary dir` avec `priority: Error`.

**Alerte 3 : Modification de `/etc`**

```bash
kubectl exec falco-test -- sh -c "touch /etc/malicious 2>/dev/null || true"
```

> Dans le Terminal 1 : alerte avec `priority: Warning`.

---

## Étape 4 — Lire les alertes sans terminal dédié

Si tu n'utilises pas deux terminaux, utilise `--tail` avec une valeur élevée et filtre sur le pod concerné :

```bash
kubectl logs -n falco -l app.kubernetes.io/name=falco -c falco --tail=200 \
  | grep -v "Contact K8S API Server" \
  | grep -i "falco-test"
```

Pour voir toutes les alertes Warning et Error (hors Notice) :

```bash
kubectl logs -n falco -l app.kubernetes.io/name=falco -c falco --tail=500 \
  | grep -v "Contact K8S API Server" \
  | grep -E '"priority":"(Warning|Error|Critical)"'
```

---

## Étape 5 — Comprendre ce que Falco a détecté

Chaque alerte Falco est un objet JSON avec ces champs clés :

| Champ | Signification |
|---|---|
| `rule` | La règle déclenchée (ex: `Terminal shell in container`) |
| `priority` | Sévérité : `Notice` / `Warning` / `Error` / `Critical` |
| `output` | Description lisible de l'événement |
| `output_fields.k8s.pod.name` | Le pod concerné |
| `output_fields.proc.cmdline` | La commande exacte exécutée |
| `tags` | Mapping MITRE ATT&CK (ex: `T1059` = Command Execution) |

Les règles déclenchées dans ce lab :

| Règle | Ce qu'elle détecte | Pourquoi c'est important |
|---|---|---|
| `Terminal shell in container` | Shell interactif ouvert dans un pod | Accès attaquant, mouvement latéral |
| `Write below binary dir` | Écriture dans `/bin`, `/usr/bin`, `/sbin` | Persistence, remplacement de binaires |
| `Write below etc` | Modification de `/etc` | Altération de configuration système |

---

## Nettoyage

```bash
# Supprimer le pod de test
kubectl delete pod falco-test --ignore-not-found

# Supprimer Falco
helm uninstall falco -n falco
kubectl delete namespace falco --ignore-not-found

# Supprimer le dépôt Helm
helm repo remove falcosecurity
```

> Vérifie :
> ```bash
> kubectl get namespace falco
> ```
> Doit retourner `Error from server (NotFound)`.

---

## Points clés

- Falco surveille les **syscalls au niveau kernel** — une application compromise ne peut pas lui échapper
- Le driver **eBPF** est plus stable que le module kernel sur les clusters modernes
- Falco produit beaucoup de `Notice` sur les pods système (`Contact K8S API Server`) — c'est normal, filtre-les avec `grep -v` pour voir les vraies alertes
- Toujours spécifier `-c falco` dans `kubectl logs` pour éviter le message `Defaulted container`
- `Terminal shell in container` est la règle la plus utile en pratique — elle détecte toute session `kubectl exec -it`
- En production, Falcosidekick route ces alertes vers Loki, Slack, PagerDuty — le moteur de détection fonctionne indépendamment de la destination

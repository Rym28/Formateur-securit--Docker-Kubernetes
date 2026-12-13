# Corrigé — Atelier 12bis : Détection d'intrusion : Falco et alertes (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (65 min, version mission : environ 5 minutes de plus que l'atelier 12)** : Étape 0 : 7 · Ex. 1 : 23 · Ex. 2 : 10 · Ex. 3 : 20.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 c) action 2 | lire `/etc/shadow` | `kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null` → `Warning` *Read sensitive file untrusted* |
| 1 c) action 3 | gestionnaire de paquets | `… -- apk info > /dev/null` → `Error` *Launch Package Management Process in Container* |
| 1 c) action 4 | tester un port | `… -- nc -z -w 1 campus-backend 8080` → `Notice` *Launch Suspicious Network Tool* et `Critical` *Campus - Outil de reconnaissance reseau* |
| 1 c) action 5 | fichier dans `/etc` | `… -- touch /etc/porte-derobee` → `Error` *Campus - Ecriture sous etc* |
| 3 d) prédiction | les deux nombres | `1` (ou plus), puis `0` |

> *À dire (1 c) :* « Chaque geste d'un intrus a une signature dans le noyau. Les prédictions fausses montrent ce qu'on croyait invisible. »

---

## Étape 0 : installer Falco

### Corrigé étape par étape

#### a) Préparer le Campus et les fichiers de l'atelier dans `~/atelier12`.

```bash
kubectl delete namespace campus --ignore-not-found --wait=true
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
cp -r ~/formation/ateliers/12bis-Detection-Falco-Alertes/starter ~/atelier12
cp ~/formation/ateliers/12bis-Detection-Falco-Alertes/manifests/* ~/atelier12/
cp ~/formation/ateliers/12bis-Detection-Falco-Alertes/scripts/* ~/atelier12/
cd ~/atelier12
```

#### b) Installer Loki, qui gardera toutes les alertes (si vous avez fait l'Atelier 10, il est déjà là : la commande ne change rien).

```bash
helm repo add grafana https://grafana.github.io/helm-charts
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm repo update
helm upgrade --install loki grafana/loki-stack --version 2.10.3 -n monitoring --create-namespace -f valeurs-loki.yaml
```

#### c) Terminer la règle du Campus, puis installer Falco avec ses réglages et ses règles.

Fichier complet (`solutions/regles-campus.yaml`) :

```yaml
# Règles Falco du Campus Summer Portal (atelier 12)

# --- Règle donnée en exemple ------------------------------------------------
- rule: Campus - Ecriture sous etc
  desc: Un processus ecrit sous /etc dans un conteneur du Campus (configuration detournee, persistance)
  condition: >
    open_write and container
    and k8s.ns.name = "campus"
    and fd.name startswith /etc/
  output: "Fichier ecrit sous /etc dans le Campus | fichier=%fd.name commande=%proc.cmdline pod=%k8s.pod.name image=%container.image.repository"
  priority: ERROR
  tags: [campus, filesystem, mitre_persistence]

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

Trous complétés : `and k8s.ns.name = "campus"` ; `and proc.name in (campus_outils_reseau)` ; `priority: CRITICAL`

```bash
grep -c '???' regles-campus.yaml
helm upgrade --install falco falcosecurity/falco --version 9.2.2 -n falco --create-namespace \
  -f valeurs-falco.yaml --set-file 'customRules.regles-campus\.yaml=regles-campus.yaml'
kubectl -n falco rollout status daemonset/falco --timeout=240s
```

---

## Exercice 1 : Déclencher et lire des alertes

### Corrigé étape par étape

#### a) Suivre les alertes du Campus en direct, dans le second terminal.

```bash
bash ~/atelier12/suivre-alertes.sh
```

#### b) Jouer l'attaquant qui a pris le pod `campus-postgres`, une action à la fois, en regardant le second terminal après chacune.

```bash
kubectl -n campus exec -it deploy/campus-postgres -- sh
```

#### c) Déclencher les alertes d'une intrusion : chercher des mots de passe, installer des outils, sonder un voisin, déposer un fichier.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### d) Déclencher l'alerte d'un pod privilégié, lancé pour sortir vers le nœud.

```bash
cat pod-privilegie.yaml
kubectl apply -f pod-privilegie.yaml
```

Réponses :
1. `Terminal shell in container` si `-it`, sinon les règles d'exécution ; on ajoute une **exception** précise (utilisateur, commande, pod) au lieu de supprimer la règle.
   > *À dire :* « On n'éteint pas l'alarme parce que le chat passe la nuit : on apprend à l'alarme à reconnaître le chat. »
2. Lecture seule, non-root et `drop ALL` empêchent `apk` et l'écriture dans `/etc` ; PSA refuse le pod privilégié. Le shell n'est pas empêché.
   > *À dire :* « La prévention ferme des portes, la détection surveille celles qui restent. Il faut les deux. »

---

## Exercice 2 : Lire une règle écrite pour le Campus

### Corrigé étape par étape

#### Comprendre une règle écrite pour votre application, brique par brique.

```bash
cat regles-campus.yaml
```

Réponses :
1. Renommer le binaire, utiliser `/dev/tcp` en bash, un script Python. Les NetworkPolicies (atelier 07) rendent le scan inutile.
   > *À dire :* « Une règle sur un nom de programme se contourne en le renommant. Le vrai remède, c'est que le scan ne mène nulle part. »
2. Ouverte.
   > *À dire :* « Une bonne règle décrit ce que votre application ne fait jamais : c'est là qu'une alerte veut vraiment dire quelque chose. »

---

## Exercice 3 : Router les alertes

### Corrigé étape par étape

#### a) Retrouver dans Loki les dernières alertes `Critical`.

```bash
cat alertes-loki.sh
bash alertes-loki.sh
```

#### b) Router les alertes graves vers un récepteur de test (il joue le rôle de Discord ou Teams : il écrit tout ce qu'il reçoit).

Fichier complet (`solutions/valeurs-webhook.yaml`) :

```yaml
# Route les alertes critiques vers un webhook (ici, un récepteur de test dans le cluster)
falcosidekick:
  config:
    webhook:
      address: http://recepteur-alertes.falco.svc.cluster.local:8080/
      minimumpriority: critical
```

Trous complétés : `address: http://recepteur-alertes.falco.svc.cluster.local:8080/` ; `minimumpriority: critical`

```bash
kubectl apply -f recepteur-webhook.yaml
kubectl -n falco rollout status deployment/recepteur-alertes --timeout=90s
```

```bash
grep -c '???' valeurs-webhook.yaml
```

#### c) Ajouter ce routage à Falco, sans perdre ses autres réglages.

```bash
helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values -f valeurs-webhook.yaml
kubectl -n falco rollout status deployment/falco-falcosidekick --timeout=90s
```

Trous complétés : `helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values -f valeurs-webhook.yaml`

#### d) Passer les tests d'acceptation : votre routage est accepté si seul le grave arrive au récepteur.

```bash
kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null
kubectl -n campus exec deploy/campus-postgres -- nc -z -w 1 campus-backend 8080
kubectl -n falco logs deployment/recepteur-alertes | grep -c "Campus - Outil de reconnaissance reseau"
kubectl -n falco logs deployment/recepteur-alertes | grep -c "Read sensitive file untrusted"
```

Résultat : des lignes `Critical` avec `Outil reseau lance dans le Campus | outil=nc …` ; `1` (ou plus), puis `0`. Seule l'alerte critique est arrivée. La lecture de `/etc/shadow` reste dans Loki, sans déranger personne.

Réponses :
1. Ouverte : outil réseau dans un pod de production, pod privilégié hors `kube-system`, binding `cluster-admin` créé. Destinataire nommé, premier geste écrit.
   > *À dire :* « Une alerte de nuit doit avoir un nom de destinataire et un premier geste écrit. Sinon, elle réveille quelqu'un qui ne sait pas quoi faire. »

---

## Pièges fréquents

* `???` oublié dans les règles (le pod Falco redémarre en boucle : `kubectl -n falco logs` cite la règle) ; `helm upgrade` sans `--reuse-values` (les règles du Campus disparaissent : plus d'alerte `outil=nc`).

---

## Pour le formateur

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| Falco `CrashLoopBackOff` | noyau sans BTF, mémoire | `kubectl -n falco logs ds/falco -c falco` |
| aucune alerte | Falco relève encore les métadonnées | attendre 10 s, rejouer |
| `alertes-loki.sh` n'affiche rien | Loki pas prêt, ou port 3100 déjà pris | `kubectl -n monitoring get pods` ; fermer l'ancien `port-forward` de l'atelier 10 |
| le récepteur ne reçoit rien | Falcosidekick pas redémarré | `rollout status deployment/falco-falcosidekick` |
| compteur à `0` pour l'outil réseau | alerte pas encore transmise | attendre 5 s, relancer le `grep -c` |

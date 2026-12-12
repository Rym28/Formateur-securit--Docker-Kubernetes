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

Fichiers : `regles-campus.yaml` : `k8s.ns.name = "campus"`, `proc.name in (campus_outils_reseau)`, `priority: CRITICAL`

---

## Exercice 1 : Déclencher et lire des alertes

```bash
bash ~/atelier12/suivre-alertes.sh
kubectl -n campus exec -it deploy/campus-postgres -- sh
kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null
kubectl -n campus exec deploy/campus-postgres -- apk info > /dev/null
kubectl -n campus exec deploy/campus-postgres -- nc -z -w 1 campus-backend 8080
kubectl -n campus exec deploy/campus-postgres -- touch /etc/porte-derobee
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

Fichiers : `valeurs-webhook.yaml` : `address: http://recepteur-alertes.falco.svc.cluster.local:8080/`, `minimumpriority: critical`

```bash
cat alertes-loki.sh
bash alertes-loki.sh
kubectl apply -f recepteur-webhook.yaml
kubectl -n falco rollout status deployment/recepteur-alertes --timeout=90s
helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values -f valeurs-webhook.yaml
kubectl -n falco rollout status deployment/falco-falcosidekick --timeout=90s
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

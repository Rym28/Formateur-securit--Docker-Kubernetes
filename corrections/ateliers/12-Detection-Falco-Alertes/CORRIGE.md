# Corrigé — Atelier 12 : Détection d'intrusion : Falco et alertes

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (60 min)

Étape 0 : 7 · Ex. 1 : 23 · Ex. 2 : 10 · Ex. 3 : 20.

L'interface web de Falcosidekick est désactivée (`webui.enabled: false` dans `valeurs-falco.yaml`) : les alertes se lisent dans le second terminal et dans Loki (`alertes-loki.sh`).

## Trous à compléter

Fichiers complets dans `solutions/`.

| Exercice | Attendu |
| :--- | :--- |
| 0 | `regles-campus.yaml` : `k8s.ns.name = "campus"`, `proc.name in (campus_outils_reseau)`, `priority: CRITICAL` |
| 3 | `valeurs-webhook.yaml` : `address: http://recepteur-alertes.falco.svc.cluster.local:8080/`, `minimumpriority: critical` |
| 3 | `helm upgrade falco … --reuse-values -f valeurs-webhook.yaml` |

Erreurs fréquentes : `???` oublié dans les règles (le pod Falco redémarre en boucle : `kubectl -n falco logs` cite la règle) ; `helm upgrade` sans `--reuse-values` (les règles du Campus disparaissent : plus d'alerte `outil=nc`).

## Réponses

**Exercice 1**
1. `Terminal shell in container` si `-it`, sinon les règles d'exécution ; on ajoute une **exception** précise (utilisateur, commande, pod de sauvegarde) au lieu de supprimer la règle.
2. Lecture seule, non-root et `drop ALL` (atelier 07) empêchent `apk` et l'écriture dans `/etc` ; PSA refuse le pod privilégié ; Gatekeeper peut refuser des images. Le shell et `cat /etc/shadow` ne sont pas empêchés par tout cela (le fichier n'est lisible qu'en root).

**Exercice 2**
1. Renommer ou copier le binaire, utiliser `/dev/tcp` en bash, un script Python. Les NetworkPolicies (atelier 07) rendent le scan inutile ; une règle sur les connexions sortantes inattendues serait plus robuste.
2. Ouverte.

**Exercice 3**
1. Ouverte : outil réseau dans un pod de production, pod privilégié hors `kube-system`, binding `cluster-admin` créé (audit). Destinataire nommé, premier geste écrit.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| Falco `CrashLoopBackOff` | noyau sans BTF, mémoire | `kubectl -n falco logs ds/falco -c falco` |
| aucune alerte | Falco relève encore les métadonnées | attendre 10 s, rejouer |
| `alertes-loki.sh` n'affiche rien | Loki pas prêt, ou port 3100 déjà pris | `kubectl -n monitoring get pods` ; fermer l'ancien `port-forward` de l'atelier 10 |
| le récepteur ne reçoit rien | Falcosidekick pas redémarré | `rollout status deployment/falco-falcosidekick` |
| compteur à `0` pour l'outil réseau | alerte pas encore transmise | attendre 5 s, relancer le `grep -c` |

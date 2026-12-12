# Atelier 10 : Centraliser les journaux de sécurité : audit de l'API server et Loki

### Objectifs Pédagogiques :
* **Activer** le journal d'audit de l'API server de k3s, avec une politique qui trie le bruit et ne recopie jamais un Secret.
* **Enquêter** sur une attaque : qui a lu les Secrets, qui a créé une porte dérobée, quand, depuis où.
* **Centraliser** les journaux des pods et l'audit dans Loki, et les **interroger** après la disparition des preuves locales.

> **Programme Dawan CYB102776-F, module 4** « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · Durée : 45 min
>
> Point traité : centraliser les logs et les événements de sécurité (journaux d'audit, événements du cluster, journaux des pods).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* L'exercice 1 **redémarre k3s** : les pods continuent de tourner, `kubectl` ne répond plus pendant une trentaine de secondes.
* **Gardez Loki installé à la fin** : l'Atelier 12 y envoie ses alertes.

</div>

---

## Contexte Métier

Vendredi, l'équipe de l'Université Horizon découvre un `ClusterRoleBinding` que personne ne reconnaît : il donne tous les droits à un compte de service. Qui l'a créé ? Quand ? Les tableaux de bord montrent du CPU et de la mémoire : aucune réponse. Et les journaux du pod concerné ont disparu avec lui.

```text
  quelqu'un parle à l'API server ──► journal d'audit de k3s ──┐
  un pod écrit ses messages      ──► journaux des pods     ──┴──► Promtail ──► Loki (hors de portée, interrogeable)
```

| Source | Question à laquelle elle répond |
| :--- | :--- |
| **Audit de l'API server** | qui a demandé quoi au cluster, quand, depuis quelle adresse, avec quel résultat |
| **Journaux des pods** | ce que l'application a fait ou subi |

---

## Étape 0 : Préparer le dossier et lancer Loki (3 min)

**Résumé :** vous déployez le Campus de départ et copiez les fichiers de l'atelier.

**Terminal `lab`**

```bash
# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de l'atelier dans ~/atelier10
cp -r ~/formation/ateliers/10-Journaux-Audit-Loki/starter ~/atelier10

# Se place dans ce dossier
cd ~/atelier10

# Liste son contenu
ls
```

Résultat attendu : `audit  loki  manifests  scripts`.

**Résumé :** vous installez Loki (le stockage) et Promtail (la collecte des journaux des pods **et** du fichier d'audit). Loki démarre pendant l'exercice 1.

**Terminal `lab`**

```bash
# Ajoute le dépôt de charts Helm de Grafana
helm repo add grafana https://grafana.github.io/helm-charts

# Met à jour la liste des charts de ce dépôt
helm repo update grafana

# Installe Loki et Promtail dans le namespace monitoring, avec les valeurs de l'atelier
helm upgrade --install loki grafana/loki-stack --version 2.10.3 -n monitoring --create-namespace -f loki/valeurs-loki.yaml
```

Résultat attendu : `STATUS: deployed`.

---

## Exercice 1 : Activer l'audit de l'API server (12 min)

**Résumé :** par défaut, k3s n'écrit **aucun** journal d'audit. Vous lisez la politique d'audit, puis le fichier qui l'active.

**Terminal `lab`**

```bash
# La politique : quoi écrire, et avec quel niveau de détail (chaque règle est commentée)
cat audit/audit-policy.yaml

# Le fichier qui demande à k3s d'utiliser cette politique
cat audit/20-audit.yaml
```

| Niveau | Ce qui est écrit | Utilisé pour |
| :--- | :--- | :--- |
| `None` | rien | les sondes de santé, le bruit des composants |
| `Metadata` | qui, quoi, quand, d'où, résultat | les **Secrets** : savoir qui les lit, sans recopier leur valeur |
| `Request` | + le contenu envoyé | création de pods (on y voit `privileged: true`) |
| `RequestResponse` | + la réponse | `kubectl exec`, changements de droits |

**Résumé :** vous copiez les deux fichiers à leur place. La politique n'est lisible que par root (`600`).

**Terminal `lab`**

```bash
# Crée le dossier des journaux et le dossier des réglages supplémentaires de k3s
sudo mkdir -p /var/lib/rancher/k3s/server/logs /etc/rancher/k3s/config.yaml.d

# Installe la politique d'audit (lisible par root seulement)
sudo install -m 600 audit/audit-policy.yaml /var/lib/rancher/k3s/server/audit-policy.yaml

# Installe le fichier qui active l'audit
sudo install -m 644 audit/20-audit.yaml /etc/rancher/k3s/config.yaml.d/20-audit.yaml
```

k3s lit `config.yaml`, **puis** tous les fichiers de `config.yaml.d/`. Le `+` de `kube-apiserver-arg+` **ajoute** ces arguments sans remplacer les autres (le chiffrement des Secrets de l'Atelier 06 est conservé).

**Résumé :** vous redémarrez k3s pour activer l'audit, puis vous vérifiez que le journal existe.

**Terminal `lab`**

```bash
# Redémarre k3s (une trentaine de secondes)
sudo systemctl restart k3s

# Vérifie que le cluster répond (en cas d'erreur, attendez 10 s et relancez)
kubectl get nodes

# Le journal d'audit existe et grossit
sudo ls -lh /var/lib/rancher/k3s/server/logs/
```

Résultat attendu : le nœud `Ready`, puis un fichier `audit.log`.

<details class="tip" markdown>
<summary><strong>Indice : k3s ne redémarre pas</strong></summary>

Lisez l'erreur : `sudo journalctl -u k3s -n 50 --no-pager | grep -i audit`.

Pour revenir en arrière, supprimez le fichier : `sudo rm /etc/rancher/k3s/config.yaml.d/20-audit.yaml`, puis redémarrez : `sudo systemctl restart k3s`.

</details>

---

## Exercice 2 : Jouer l'attaque, puis enquêter (15 min)

Un attaquant contrôle le pod `campus-postgres`. Il utilise le jeton du compte de service monté dans ce pod. Le script `scripts/lire-secrets-depuis-pod.sh` joue sa commande : depuis le pod, demander la liste des Secrets à l'API server.

**Résumé :** vous attendez que le Campus soit prêt, puis l'attaquant fait un premier essai.

**Terminal `lab`**

```bash
# Attend que les Deployments du Campus soient prêts
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s

# Premier essai de l'attaquant : lister les Secrets depuis le pod
bash scripts/lire-secrets-depuis-pod.sh
```

Résultat attendu : `403 Forbidden` : le compte du pod n'a pas le droit.

**Résumé :** avec un accès administrateur volé, l'attaquant s'ouvre une porte dérobée, relit les Secrets, puis referme la porte pour effacer sa trace.

**Terminal `lab`**

```bash
# Crée la porte dérobée : tous les droits pour le compte « default » du namespace campus
kubectl create clusterrolebinding porte-derobee --clusterrole=cluster-admin --serviceaccount=campus:default

# Second essai : les Secrets s'affichent
bash scripts/lire-secrets-depuis-pod.sh

# Supprime la porte dérobée
kubectl delete clusterrolebinding porte-derobee
```

Résultat attendu : le second essai affiche le début de la liste des Secrets (`SecretList`).

**Résumé :** vous menez l'enquête dans le journal d'audit. Le script `scripts/enquete-audit.sh` filtre le journal et affiche une ligne courte par action.

**Terminal `lab`**

```bash
# Qui a touché aux Secrets du Campus ? (les 4 derniers accès)
sudo bash scripts/enquete-audit.sh secrets

# Qui a créé puis supprimé la porte dérobée, et au profit de qui ?
sudo bash scripts/enquete-audit.sh porte-derobee
```

<details class="example" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
{"quand":"07:28:40","qui":"system:serviceaccount:campus:default","verbe":"list","code":403,"depuis":"10.42.0.7"}
{"quand":"07:29:33","qui":"system:serviceaccount:campus:default","verbe":"list","code":200,"depuis":"10.42.0.7"}
{"quand":"07:29:31","qui":"system:admin","verbe":"create","pour":[{"kind":"ServiceAccount","name":"default","namespace":"campus"}]}
{"quand":"07:29:40","qui":"system:admin","verbe":"delete","pour":null}
```

Heures en UTC. Le binding a disparu du cluster, **pas** du journal.

</details>

**Résumé :** troisième source, après l'audit et les journaux des pods : les **événements** du cluster (Pod créé, image tirée, échec, redémarrage). Vous affichez ceux du Campus, puis seulement les alertes (`Warning`) de tout le cluster.

**Terminal `lab`**

```bash
# Les événements du namespace campus
kubectl get events -n campus

# Seulement les alertes, dans tous les namespaces
kubectl get events -A --field-selector type=Warning
```

Résultat attendu : des lignes `Normal` (`Scheduled`, `Pulled`, `Started`…), puis quelques `Warning` (ou `No resources found`). Kubernetes **efface les événements après une heure** : pour les garder, on les exporte vers Loki (par exemple avec *kubernetes-event-exporter*).

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Racontez l'attaque en trois lignes : qui, quoi, quand. Quelle ligne aurait dû déclencher une alerte ?
2. Le binding a été créé par `system:admin`, l'identité du kubeconfig partagé par toute l'équipe. Que vous apprend le journal sur la **personne** ? Que faut-il changer ?

</div>

---

## Exercice 3 : Mettre les traces hors de portée avec Loki (15 min)

Promtail collecte les journaux de **tous** les pods, et ici le fichier d'audit. Loki les range par **étiquettes** (namespace, pod, job). On l'interroge en **LogQL**.

**Résumé :** vous lancez un pod qui écrit 10 messages suspects puis s'arrête, et vous le supprimez : ses journaux locaux disparaissent.

**Terminal `lab`**

```bash
# Crée le pod « generateur » (lisez le fichier si vous le souhaitez)
kubectl apply -f manifests/generateur.yaml

# Attendez 15 s, puis vérifiez qu'il est terminé (STATUS « Completed »)
kubectl -n campus get pod generateur

# Supprime le pod
kubectl -n campus delete pod generateur
```

**Résumé :** vous ouvrez l'accès à Loki sur `lab` seulement (`127.0.0.1`), et vous attendez qu'il soit prêt.

**Terminal `lab`**

```bash
# Attend que Loki soit démarré
kubectl -n monitoring rollout status statefulset/loki --timeout=180s

# Ouvre l'accès à Loki sur le port 3100 de lab, en arrière-plan (&)
kubectl -n monitoring port-forward svc/loki 3100:3100 > /dev/null 2>&1 &

# Attend que Loki réponde (jusqu'à une minute)
bash scripts/attendre-loki.sh
```

Résultat attendu : `Loki est prêt.`

**Résumé :** le script `scripts/requete-loki.sh` envoie une requête LogQL à Loki et affiche les 5 premières lignes trouvées dans la dernière heure.

**Terminal `lab`**

```bash
# Les journaux du pod supprimé
bash scripts/requete-loki.sh '{namespace="campus", pod="generateur"} |= "suspecte"'

# L'audit : les traces de la porte dérobée
bash scripts/requete-loki.sh '{job="k3s-audit"} |= "porte-derobee"'
```

Résultat attendu : `EVENEMENT 1 : tentative d acces suspecte…` à `EVENEMENT 5`, puis des lignes d'audit qui contiennent `porte-derobee`.

| Morceau de LogQL | Ce qu'il fait |
| :--- | :--- |
| `{namespace="campus", pod="…"}` | choisit une source par ses étiquettes |
| `\|= "suspecte"` | garde les lignes qui contiennent ce texte |

**Résumé :** l'attaquant, root sur la machine, vide le journal d'audit local. Que reste-t-il ?

**Terminal `lab`**

```bash
# VOLONTAIREMENT DESTRUCTEUR (démonstration sur votre machine de lab) : vide le journal d'audit
sudo truncate -s 0 /var/lib/rancher/k3s/server/logs/audit.log

# Compte les lignes « porte-derobee » dans le fichier local
sudo grep -c porte-derobee /var/lib/rancher/k3s/server/logs/audit.log

# Pose la même question à Loki
bash scripts/requete-loki.sh '{job="k3s-audit"} |= "porte-derobee"'
```

Résultat attendu : `0` dans le fichier, mais Loki affiche toujours les lignes.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Ici, Loki tourne sur la **même** machine que k3s. La preuve est-elle vraiment à l'abri ? Que changez-vous en production ?
2. Vous avez déjà Grafana. Comment transformer ces requêtes en tableaux et en alertes ?

</div>

---

## À retenir

* k3s n'écrit **aucun** journal d'audit par défaut : une politique et quelques arguments suffisent. Jamais `Request` ni `RequestResponse` sur les Secrets.
* L'audit répond à **qui a fait quoi**. Une identité partagée (`system:admin`) rend la réponse inutile.
* Un journal qui reste sur la machine attaquée est un journal **perdu** : on centralise (Loki), et on interroge en LogQL.

L'Atelier 12 ajoute ce que l'audit ne voit pas : ce qui se passe **à l'intérieur** d'un conteneur.

---

## Critères de Validation (Checklist)

- [ ] `/var/lib/rancher/k3s/server/logs/audit.log` a existé et contenait la création de `porte-derobee`.
- [ ] Vous avez retrouvé un accès refusé (`403`), puis réussi (`200`), du compte `campus:default`.
- [ ] Loki rend les journaux du pod `generateur` supprimé, et la trace de `porte-derobee` après vidage du fichier local.

---

## Nettoyage

**Résumé :** vous arrêtez l'accès à Loki et supprimez ce que l'atelier a créé. **L'audit reste activé, et Loki reste installé pour l'Atelier 12.**

**Terminal `lab`**

```bash
# Arrête le port-forward vers Loki
pkill -f "port-forward svc/loki"

# Supprime la porte dérobée si elle existe encore
kubectl delete clusterrolebinding porte-derobee --ignore-not-found

# Supprime le Campus
kubectl delete namespace campus

# Revient au dossier personnel et supprime le dossier de l'atelier
cd ~
rm -rf ~/atelier10
```

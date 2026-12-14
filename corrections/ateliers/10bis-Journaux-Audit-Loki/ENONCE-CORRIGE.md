# Énoncé corrigé — Atelier 10bis : Centraliser les journaux de sécurité : audit de l'API server et Loki (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Activer** le journal d'audit de l'API server de k3s, avec une politique qui trie le bruit et ne recopie jamais un Secret.
* **Enquêter** sur une attaque : qui a lu les Secrets, qui a créé une porte dérobée, quand, depuis où.
* **Centraliser** les journaux des pods et l'audit dans Loki, et les **interroger** après la disparition des preuves locales.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 10</strong></p>

Mêmes objectifs que l'Atelier 10, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier.
* Dans la politique d'audit (YAML), remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* L'exercice 1 **redémarre k3s** : les pods continuent de tourner, `kubectl` ne répond plus pendant une trentaine de secondes.
* **Gardez Loki installé à la fin** : l'Atelier 12 y envoie ses alertes.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/10bis-Journaux-Audit-Loki/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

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

## Étape 0 : Préparer le dossier et lancer Loki

**a) Objectif :** remettre le Campus dans son état de départ et préparer les fichiers de l'atelier.

**Terminal `lab`**

```bash
# Supprime un Campus laissé par un autre atelier, s'il existe (sinon, rien ne se passe) (`--ignore-not-found` : pas d'erreur s'il n'existe pas ; `--wait=true` : attend la fin de la suppression)
kubectl delete namespace campus --ignore-not-found --wait=true

# Déploie le Campus de départ (`-f` : le fichier à appliquer)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Attend que les Deployments du Campus soient prêts (`--for=condition=Available` : attend que la condition soit vraie ; `--all` : tous les objets de ce type ; `--timeout` : abandonne après ce délai)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s

# Copie les fichiers de l'atelier dans ~/atelier10 (`-r` : copie le dossier et tout son contenu)
cp -r ~/formation/ateliers/10bis-Journaux-Audit-Loki/starter ~/atelier10

# Se place dans ce dossier
cd ~/atelier10

# Liste son contenu
ls
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`deployment.apps/campus-backend condition met` (et de même pour `campus-frontend` et `campus-postgres`), puis `audit  loki  manifests  scripts`.

</div>

**b) Objectif :** installer Loki (le stockage) et Promtail (la collecte des journaux des pods **et** du fichier d'audit).

Le Campus tourne. Il reste à installer de quoi garder les journaux hors du nœud : Loki et Promtail.

**Terminal `lab`**

```bash
# Ajoute le dépôt de charts Helm de Grafana
helm repo add grafana https://grafana.github.io/helm-charts

# Met à jour la liste des charts de ce dépôt
helm repo update grafana

# Installe Loki et Promtail dans le namespace monitoring, avec les valeurs de l'atelier (`upgrade --install` : installe si absent, sinon met à jour ; `--version` : une version figée du chart, la même pour tous ; `--create-namespace` : crée le namespace s'il n'existe pas ; `-f` : le fichier de réglages (values))
helm upgrade --install loki grafana/loki-stack --version 2.10.3 -n monitoring --create-namespace -f loki/valeurs-loki.yaml

# Attend que Loki soit démarré (jusqu'à 3 minutes) (`--timeout` : abandonne après ce délai)
kubectl -n monitoring rollout status statefulset/loki --timeout=180s
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`STATUS: deployed`, puis `statefulset rolling update complete 1 pods at revision loki-…` : Loki est prêt.

</div>

---

## Exercice 1 : Activer l'audit de l'API server

**a) Objectif :** écrire la politique d'audit : par défaut, k3s n'écrit **aucun** journal d'audit.

Quatre niveaux de détail existent :

| Niveau | Ce qui est écrit | Utilisé pour |
| :--- | :--- | :--- |
| `None` | rien | les sondes de santé, le bruit des composants |
| `Metadata` | qui, quoi, quand, d'où, résultat | savoir qui lit un objet, **sans** recopier sa valeur |
| `Request` | + le contenu envoyé | création de pods (on y voit `privileged: true`) |
| `RequestResponse` | + la réponse | ce qu'il faut garder **en entier** |

Dans `audit/audit-policy.yaml`, trois règles attendent leur niveau :

| Règle | Remplacez `???` par |
| :--- | :--- |
| 1. Secrets et ConfigMaps | savoir **qui** les lit, **sans** écrire leur valeur dans le journal |
| 2. Entrer dans un pod | **tout** garder : la demande et la réponse |
| 4. Le bruit | ne **rien** écrire |

**À faire :** dans `micro` (commande ci-dessous), remplacez chaque `???` comme le dit le tableau, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Politique d'audit de l'API server k3s (atelier 10)
# Niveaux : None (rien), Metadata (qui, quoi, quand), Request (+ la demande), RequestResponse (+ la réponse).
# L'ORDRE COMPTE : pour chaque requête, la première règle qui correspond s'applique.
apiVersion: audit.k8s.io/v1
kind: Policy
# N'écrit pas deux fois la même requête : on garde la réponse, pas l'arrivée
omitStages:
  - RequestReceived
rules:
  # 1. Secrets et ConfigMaps : qui les lit ou les modifie, SANS leur contenu
  - level: None
    resources:
      - group: ""
        resources: ["secrets", "configmaps", "serviceaccounts/token"]

  # 2. Entrer dans un pod (kubectl exec, attach, port-forward) : tout garder
  - level: None
    resources:
      - group: ""
        resources: ["pods/exec", "pods/attach", "pods/portforward"]

  # 3. Modifier les droits RBAC : tout garder (quel rôle, donné à qui)
  - level: RequestResponse
    verbs: ["create", "update", "patch", "delete"]
    resources:
      - group: "rbac.authorization.k8s.io"

  # 4. Le bruit : sondes de santé, baux, événements. Ne rien écrire.
  - level: None
    nonResourceURLs: ["/healthz*", "/livez*", "/readyz*", "/version", "/openapi/*"]
  …
```

</details>

**Terminal `lab`**

```bash
# Ouvre la politique : remplacez les trois ???, puis Ctrl+S et Ctrl+Q
micro audit/audit-policy.yaml

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0) (`-c` : compte les lignes trouvées)
grep -c '???' audit/audit-policy.yaml

# Le fichier qui demande à k3s d'utiliser cette politique
cat audit/20-audit.yaml
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Un Secret en `Request` ou `RequestResponse` serait **recopié en clair** dans le journal : la slide « Le journal d'audit de l'API server » dit lequel des trois niveaux convient.
* Les niveaux s'écrivent exactement comme dans le tableau, avec leurs majuscules.
* L'ordre compte : pour chaque requête, la première règle qui correspond s'applique.

</details>

**b) Objectif :** installer la politique et son activation, la politique lisible par root seulement (`600`).

La politique est écrite, mais pas encore à sa place : k3s la lit dans un dossier système.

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

**c) Objectif :** activer l'audit (redémarrage de k3s) et vérifier que le journal se remplit.

Les fichiers sont en place, mais k3s ne les lit qu'au démarrage : il faut le redémarrer.

**Terminal `lab`**

```bash
# Redémarre k3s (une trentaine de secondes)
sudo systemctl restart k3s

# Vérifie que le cluster répond (en cas d'erreur, attendez 10 s et relancez)
kubectl get nodes

# Le journal d'audit existe et grossit (`-lh` : détails, tailles en Ko/Mo)
sudo ls -lh /var/lib/rancher/k3s/server/logs/
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

le nœud `Ready`, puis un fichier `audit.log`.

</div>

<details class="tip" markdown>
<summary><strong>Indice : k3s ne redémarre pas</strong></summary>

Lisez l'erreur : `sudo journalctl -u k3s -n 50 --no-pager | grep -i audit`.

Pour revenir en arrière, supprimez le fichier : `sudo rm /etc/rancher/k3s/config.yaml.d/20-audit.yaml`, puis redémarrez : `sudo systemctl restart k3s`.

</details>

---

## Exercice 2 : Jouer l'attaque, puis enquêter

Un attaquant contrôle le pod `campus-postgres`. Il utilise le jeton du compte de service monté dans ce pod. Le script `scripts/lire-secrets-depuis-pod.sh` joue sa commande : depuis le pod, demander la liste des Secrets à l'API server.

**a) Objectif :** voir l'attaquant échouer une première fois.

**Terminal `lab`**

```bash
# Premier essai de l'attaquant : lister les Secrets depuis le pod
bash scripts/lire-secrets-depuis-pod.sh
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`403 Forbidden` : le compte du pod n'a pas le droit.

</div>

**b) Objectif :** jouer l'attaque : ouvrir une porte dérobée, lire les Secrets, puis effacer sa trace.

Le pod n'a aucun droit. L'attaquant change donc de tactique : avec un accès administrateur volé, il s'en donne.

**Prédire, puis vérifier :** vous jouez l'attaquant qui a volé un accès administrateur : il ouvre une porte dérobée, lit les Secrets, puis la referme pour effacer sa trace. **Avant** de jouer l'attaque, prédisez : une fois la porte refermée, restera-t-il une trace quelque part ? Où ?

**Terminal `lab`**

```bash
# Crée la porte dérobée : tous les droits pour le compte « default » du namespace campus (`--clusterrole` : le rôle donné ; `--serviceaccount` : le compte qui le reçoit (namespace:nom))
kubectl create clusterrolebinding porte-derobee --clusterrole=cluster-admin --serviceaccount=campus:default

# Second essai : les Secrets s'affichent
bash scripts/lire-secrets-depuis-pod.sh

# Supprime la porte dérobée
kubectl delete clusterrolebinding porte-derobee
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

le second essai affiche le début de la liste des Secrets (`SecretList`).

</div>

![Terminal lab : le pod est refusé (403), puis lit la liste des secrets une fois le binding porte-derobee créé](images/atelier10-01-porte-derobee-secrets.png)

**c) Objectif :** reconstituer l'attaque dans le journal d'audit.

L'attaque a réussi, et la porte dérobée a disparu : `kubectl get` ne montre plus rien. Le journal d'audit, lui, a tout noté.

**Enquête :** reconstituez l'attaque dans le journal d'audit. Répondez à **quatre** questions :

1. **Qui** a lu les Secrets du Campus, et a-t-il réussi du premier coup ?
2. **Depuis où** (quelle adresse) ?
3. **Qui** a créé la porte dérobée, et au profit de quel compte ?
4. **Quand** a-t-elle été supprimée ?

Le script `scripts/enquete-audit.sh` affiche une ligne courte par action ; il prend **un mot à chercher** en argument. Lisez-le, puis trouvez quels mots lui donner.

**Terminal `lab`**

```bash
# Affiche le script d'enquête (il est commenté)
cat scripts/enquete-audit.sh
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Questions 1 et 2 : cherchez le type d'objet volé, `secrets`.
* Questions 3 et 4 : cherchez le nom du binding créé par l'attaquant à l'étape b).
* Le journal appartient à root : lancez le script avec `sudo bash scripts/enquete-audit.sh <mot>`.

</details>

<details class="success" markdown>
<summary><strong>Résultat attendu (extrait)</strong></summary>

```text
{"quand":"07:28:40","qui":"system:serviceaccount:campus:default","verbe":"list","code":403,"depuis":"10.42.0.7"}
{"quand":"07:29:33","qui":"system:serviceaccount:campus:default","verbe":"list","code":200,"depuis":"10.42.0.7"}
{"quand":"07:29:31","qui":"system:admin","verbe":"create","pour":[{"kind":"ServiceAccount","name":"default","namespace":"campus"}]}
{"quand":"07:29:40","qui":"system:admin","verbe":"delete","pour":null}
```

Heures en UTC. Le binding a disparu du cluster, **pas** du journal.

</details>

**d) Objectif :** utiliser la troisième source, après l'audit et les journaux des pods : les **événements** du cluster (Pod créé, image tirée, échec, redémarrage), puis seulement les alertes.

L'audit dit qui a fait quoi sur l'API. Les événements du cluster racontent, eux, ce qui est arrivé aux pods.

**Terminal `lab`**

```bash
# Les événements du namespace campus
kubectl get events -n campus

# À compléter : seulement les alertes, dans tous les namespaces (`--field-selector` : filtre sur un champ (ici le type d'événement))
kubectl get events -A --field-selector type=Warning
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Les événements Kubernetes ont deux types : `Normal` et `Warning` (les alertes).

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `Normal` (`Scheduled`, `Pulled`, `Started`…), puis quelques `Warning` (ou `No resources found`). Kubernetes **efface les événements après une heure** : pour les garder, on les exporte vers Loki (par exemple avec *kubernetes-event-exporter*).

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Racontez l'attaque en trois lignes : qui, quoi, quand. Quelle ligne aurait dû déclencher une alerte ?
2. Le binding a été créé par `system:admin`, l'identité du kubeconfig partagé par toute l'équipe. Que vous apprend le journal sur la **personne** ? Que faut-il changer ?

</div>

---

## Exercice 3 : Mettre les traces hors de portée avec Loki

Promtail collecte les journaux de **tous** les pods, et ici le fichier d'audit. Loki les range par **étiquettes** (namespace, pod, job). On l'interroge en **LogQL**.

**a) Objectif :** voir des journaux disparaître du cluster quand un pod est supprimé, et les retrouver ailleurs.

**Prédire, puis vérifier :** un pod écrit 10 messages suspects, s'arrête, puis il est supprimé. **Avant**, prédisez : après la suppression, `kubectl logs` pourra-t-il encore afficher ces messages ? Et Loki ?

**Terminal `lab`**

```bash
# Crée le pod « generateur » (lisez le fichier si vous le souhaitez)
kubectl apply -f manifests/generateur.yaml

# Attendez 15 s, puis vérifiez qu'il est terminé (STATUS « Completed »)
kubectl -n campus get pod generateur

# Supprime le pod
kubectl -n campus delete pod generateur
```

**b) Objectif :** ouvrir l'accès à Loki pour `lab` seulement (`127.0.0.1`).

Le pod est supprimé : `kubectl logs` ne peut plus rien en montrer. Promtail a pourtant déjà envoyé ses journaux à Loki ; il faut un accès pour l'interroger.

**Terminal `lab`**

```bash
# Ouvre l'accès à Loki sur le port 3100 de lab, en arrière-plan (&)
kubectl -n monitoring port-forward svc/loki 3100:3100 > /dev/null 2>&1 &

# Attend que Loki réponde (jusqu'à une minute)
bash scripts/attendre-loki.sh

# Attend que promtail, qui envoie les journaux à Loki, soit prêt (jusqu'à 3 minutes)
kubectl -n monitoring wait --for=condition=Ready pod -l app.kubernetes.io/name=promtail --timeout=180s
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`Loki est prêt.`, puis `pod/loki-promtail-… condition met`.

</div>

**c) Objectif :** retrouver dans Loki ce qui a disparu du cluster (le script `scripts/requete-loki.sh` envoie une requête LogQL et affiche 5 lignes de la dernière heure).

Loki est joignable. On lui demande ce que le cluster a oublié : les journaux du pod supprimé, et les traces de la porte dérobée.

**Terminal `lab`**

```bash
# Les journaux du pod supprimé
bash scripts/requete-loki.sh '{namespace="campus", pod="generateur"} |= "suspecte"'

# À compléter : dans l'audit, les lignes qui contiennent le nom du binding créé par l'attaquant
bash scripts/requete-loki.sh '{job="k3s-audit"} |= "porte-derobee"'
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* `|=` garde les lignes qui contiennent un texte. Le texte cherché est le nom du `clusterrolebinding` créé, puis supprimé, à l'exercice 2.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `EVENEMENT 1 : tentative d acces suspecte…`, `EVENEMENT 2`…, puis des lignes d'audit (JSON) qui contiennent `porte-derobee`.

**Aucune ligne ?** promtail envoie les journaux avec quelques secondes de retard : attendez 30 secondes et relancez. **Ne passez pas à d) tant que les lignes `porte-derobee` n'apparaissent pas** : d) vide le journal local, pour de bon.

</div>

| Morceau de LogQL | Ce qu'il fait |
| :--- | :--- |
| `{namespace="campus", pod="…"}` | choisit une source par ses étiquettes |
| `\|= "suspecte"` | garde les lignes qui contiennent ce texte |

**d) Objectif :** vérifier ce qu'il reste quand l'attaquant vide le journal d'audit local.

Loki garde une copie hors du nœud. C'est justement ce qui compte quand l'attaquant, root sur la machine, efface le fichier local.

**Prédire, puis vérifier :** l'attaquant, root sur la machine, vide le journal d'audit local. **Avant** de le faire, prédisez : que restera-t-il dans le fichier ? Et dans Loki ?

**Terminal `lab`**

```bash
# VOLONTAIREMENT DESTRUCTEUR (démonstration sur votre machine de lab) : vide le journal d'audit
sudo truncate -s 0 /var/lib/rancher/k3s/server/logs/audit.log

# Compte les lignes « porte-derobee » dans le fichier local
sudo grep -c porte-derobee /var/lib/rancher/k3s/server/logs/audit.log

# Pose la même question à Loki
bash scripts/requete-loki.sh '{job="k3s-audit"} |= "porte-derobee"'
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`0` dans le fichier, mais Loki affiche toujours les lignes.

</div>

![Terminal lab : les journaux du pod supprimé et les lignes d'audit restent dans Loki, même après avoir vidé le fichier local](images/atelier10-03-loki-garde-la-preuve.png)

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

**Objectif :** remettre la machine propre. **L'audit reste activé, et Loki reste installé pour l'Atelier 12.**

**Terminal `lab`**

```bash
# Arrête le port-forward vers Loki
pkill -f "port-forward svc/loki"

# Supprime la porte dérobée si elle existe encore
kubectl delete clusterrolebinding porte-derobee --ignore-not-found

# Supprime le Campus
kubectl delete namespace campus

# Revient au dossier personnel et supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
cd ~
rm -rf ~/atelier10
```

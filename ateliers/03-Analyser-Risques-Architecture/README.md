# Atelier 03 : Analyser une architecture conteneurisée et lister ses risques

### Objectifs Pédagogiques :
* **Observer** le Campus comme un attaquant : depuis l'extérieur, puis depuis un pod compromis.
* **Prouver** chaque risque par une commande et son résultat.
* **Classer** les risques (probabilité × impact) et **choisir** les trois à traiter en premier.

> **Programme Dawan CYB102776-F, module 1** « Comprendre les risques et principes de sécurité des conteneurs » · **atelier fil rouge du module** · Durée : 45 min
>
> Points traités : architecture conteneurisée et VM · risques propres aux conteneurs (images non maîtrisées, permissions, isolation) · lien avec les référentiels (CIS, fournisseurs cloud).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* **C'est vous qui écrivez** le livrable `~/livrables/RISQUES.md` : au moins **8 risques**, chacun avec sa preuve. Il resservira à l'Atelier 14.

</div>

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Votre machine de lab, et rien d'autre</strong></p>

Sonder des ports, lire des secrets ou abuser de Docker sur un système sans autorisation écrite est un délit (articles 323-1 et suivants du Code pénal). Ici, vous auditez **votre** machine.

</div>

---

## Contexte Métier

Un établissement voisin a été piraté cette semaine : une base de données ouverte sur Internet et un mot de passe faible, trouvés par un robot en pleine nuit. La direction de l'Université Horizon demande : « **Et nous ?** » Vous êtes l'auditeur. Votre règle : **un risque sans preuve n'est qu'une opinion**.

```text
        Robot d'attaque (Internet)              Pod compromis (déjà dedans)
                 │ que voit-il ?                        │ que peut-il atteindre ?
                 ▼                                      ▼
 ┌────────────────────────── machine lab ─────────────────────────────────┐
 │  hôte : SSH, Docker, k3s (API server, kubelet)                         │
 │  namespace campus :  frontend ──► backend ──► postgres                 │
 └────────────────────────────────────────────────────────────────────────┘
```

---

## Étape 0 : Préparer l'audit (3 min)

**Résumé :** vous redéployez le Campus dans son état de départ, puis vous copiez les fichiers de l'atelier et le modèle du livrable.

**Terminal `lab`**

```bash
# Déploie le Campus dans son état de départ (non sécurisé)
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Copie les fichiers de l'atelier dans ~/atelier03
cp -r ~/formation/ateliers/03-Analyser-Risques-Architecture/starter ~/atelier03

# Se place dans ce dossier
cd ~/atelier03

# Crée le dossier des livrables
mkdir -p ~/livrables

# Copie le modèle du livrable (--update=none : n'écrase pas une version déjà commencée)
cp --update=none RISQUES.md ~/livrables/
```

**Résumé :** vous lancez le scan de l'image du backend en arrière-plan (il dure quelques minutes ; vous lirez son résultat à l'exercice 3), puis vous attendez que le Campus soit prêt.

**Terminal `lab`**

```bash
# Affiche le petit script qui lance le scan
cat scan-backend.sh

# Lance le scan en arrière-plan
bash scan-backend.sh

# Attend que les 3 Deployments du Campus soient prêts (jusqu'à 3 minutes)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s
```

Résultat attendu : `Scan lancé en arrière-plan…`, puis trois lignes `deployment.apps/… condition met`.

Ouvrez le livrable dans un **second** terminal (`ssh lab`, puis `micro ~/livrables/RISQUES.md`) et lisez la ligne d'exemple n° 0. Remplissez le registre **au fil des exercices**.

---

## Exercice 1 : Ce que voit un robot depuis l'extérieur (10 min)

**Résumé :** vous listez ce qui est ouvert sur la machine : les ports en écoute, les Services publiés, et l'API Kubernetes.

**Terminal `lab`**

```bash
# Liste les ports en écoute ; colonne « Local Address » : 0.0.0.0 ou * = toutes les adresses
sudo ss -tlnp

# Liste les Services ; colonne TYPE : NodePort et LoadBalancer sont publiés sur la machine
kubectl get svc -A

# Demande sa version à l'API Kubernetes, sans aucun identifiant
curl -sk https://localhost:6443/version
```

Résultat attendu : l'API (`6443`) et le kubelet (`10250`) écoutent sur toutes les adresses ; `campus-postgres` est un `NodePort` (`5432:30432/TCP`).

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À noter dans le registre</strong></p>

Quels services seraient joignables si le pare-feu AWS s'ouvrait par erreur ? Lequel est le plus dangereux ?

</div>

---

## Exercice 2 : Ce que peut faire un pod compromis (12 min)

Une faille de l'application donne un shell à l'attaquant dans le backend.

**Résumé :** vous regardez ce que l'attaquant obtient dans le pod backend : son utilisateur, un jeton d'accès à l'API, le droit d'écrire, ses limites.

**Terminal `lab`**

```bash
# Affiche l'utilisateur du processus dans le pod backend
kubectl exec -n campus deploy/campus-backend -- id

# Liste le jeton d'accès à l'API Kubernetes monté dans le pod
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount/

# Essaie de créer un fichier à la racine du pod (aucune erreur = écriture possible)
kubectl exec -n campus deploy/campus-backend -- touch /app-modifiee

# Affiche les limites de ressources du backend
kubectl get deploy campus-backend -n campus -o yaml | grep resources
```

Résultat attendu : `uid=0(root)`, puis `ca.crt  namespace  token`, aucune erreur pour `touch`, et `resources: {}` (aucune limite).

**Résumé :** vous testez le réseau : depuis le frontend, l'attaquant peut-il joindre directement la base de données ?

**Terminal `lab`**

```bash
# Depuis le frontend, teste le port 5432 de la base (« open » = joignable)
kubectl exec -n campus deploy/campus-frontend -- nc -zv -w 3 campus-postgres 5432

# Liste les NetworkPolicies (règles de pare-feu entre pods)
kubectl get networkpolicy -A
```

Résultat attendu : `campus-postgres … open`, puis `No resources found`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À noter dans le registre</strong></p>

Root, jeton monté, écriture possible, aucune limite, réseau ouvert : pour chacun, qu'en fait l'attaquant ?

</div>

---

## Exercice 3 : Secrets, images et hôte Docker (10 min)

**Résumé :** vous suivez le mot de passe de la base : dans le Secret, dans le pod, puis dans le dépôt Git.

**Terminal `lab`**

```bash
# Affiche le mot de passe tel que le Secret le stocke
kubectl get secret campus-postgres-secret -n campus -o yaml | grep PASSWORD

# Décode la valeur : base64 est un encodage, pas un chiffrement
echo Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA== | base64 -d

# Cherche le mot de passe dans les variables d'environnement du backend
kubectl exec -n campus deploy/campus-backend -- env | grep -i password

# Cherche le mot de passe dans les valeurs du chart Helm (donc dans Git)
grep -n "password" ~/formation/campus-app/campus-chart/values.yaml
```

Résultat attendu : `POSTGRES_PASSWORD: Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA==`, puis `campus_secure_password` trois fois : décodé, dans `env`, dans `values.yaml`.

**Résumé :** vous regardez les images utilisées, le résultat du scan lancé à l'étape 0, et qui peut piloter Docker.

**Terminal `lab`**

```bash
# Liste les images des Deployments (colonne IMAGES) : tag ou digest ?
kubectl get deploy -n campus -o wide

# Affiche le bilan du scan (vide ? relancez dans une minute)
grep "^Total" ~/atelier03/scan-backend.txt

# Liste les membres du groupe docker : ils sont root sur la machine
getent group docker
```

Résultat attendu : des images par **tag** (`regaieg/campus:backend-1.0.0`…), une ligne `Total: … (HIGH: …, CRITICAL: …)`, puis la ligne `docker:x:…` suivie des comptes membres du groupe.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À noter dans le registre</strong></p>

Le chemin du mot de passe, les images par tag, le nombre de failles HIGH et CRITICAL, le groupe `docker`.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Les référentiels</strong></p>

Ces constats correspondent aux **CIS Benchmarks** : CIS Docker (§4 images, §5 exécution) et CIS Kubernetes (§5.1 RBAC, §5.2 sécurité des pods, §5.3 NetworkPolicies, §5.4 Secrets). Pour k3s, voir le *CIS Hardening Guide* : <https://docs.k3s.io/security>. Vous mesurerez votre écart à l'Atelier 14.

</div>

---

## Exercice 4 : Prioriser face à un attaquant automatisé (10 min)

```text
 Balayer ───► Reconnaître ───► Choisir l'attaque ───► Exploiter ───► Rebondir
 tout Internet  logiciel,       CVE connue, mot de     essais en        jeton, secrets,
 en continu     version         passe par défaut       parallèle        réseau interne
               ◄─────────── ce que l'IA accélère : des heures, plus des semaines ──────────►
```

**À faire :** dans `RISQUES.md` :

1. Notez P (probabilité) et I (impact) pour chaque risque, calculez P×I et la priorité.
2. Choisissez les **trois** risques à traiter en premier, avec une première mesure en une phrase.
3. Répondez à la partie 4 : qu'est-ce qu'un robot trouverait d'abord ?
4. Pour chacune des trois priorités, notez le **référentiel** qui demande la mesure (colonne « Référentiel » de la partie 3), à l'aide du tableau ci-dessous.

| Référentiel | Ce qu'il couvre | Exemple de règle |
| :--- | :--- | :--- |
| **CIS Docker Benchmark** | l'hôte Docker, les images, l'exécution | 4.1 « créer un utilisateur pour le conteneur » (pas de root) |
| **CIS Kubernetes / k3s Benchmark** | l'API server, le kubelet, les politiques | 5.2 « limiter les conteneurs privilégiés » ; 5.3 NetworkPolicies |
| **NSA/CISA Kubernetes Hardening Guide** | durcissement des pods, réseau, journaux | pods non root, système de fichiers en lecture seule |
| **Fournisseurs cloud** (EKS Best Practices, AKS baseline, GKE hardening) | les mêmes règles, appliquées à leur service | « ne jamais exposer l'API server sur Internet » |

Présentez ensuite vos trois priorités à votre voisin en deux minutes.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Parmi vos trois priorités, lesquelles existent aussi dans **votre** cluster de production ?
2. Une CVE critique est publiée sur l'image du backend. Combien de temps vous faudrait-il aujourd'hui pour livrer une image corrigée ?

</div>

---

## À retenir

* Un audit regarde **de l'extérieur** (ce qui est exposé) et **de l'intérieur** (ce que permet un pod compromis).
* Un risque se **prouve** par une commande ; il se **classe** par probabilité × impact.
* Les robots d'attaque exploitent une faille publiée en quelques heures : exposer le moins possible et corriger vite deviennent prioritaires.

Les ateliers suivants traitent ces risques un par un : images et Docker (module 2), cluster (module 3), pipeline et détection (module 4).

---

## Critères de Validation (Checklist)

- [ ] `~/livrables/RISQUES.md` contient au moins **8 risques**, chacun avec sa commande de preuve.
- [ ] Chaque risque a un vecteur, une probabilité, un impact et une priorité.
- [ ] Les trois priorités sont choisies et justifiées.

---

## Nettoyage

**Résumé :** vous supprimez le dossier de travail et le Campus. **Gardez** `~/livrables/RISQUES.md`.

**Terminal `lab`**

```bash
# Revient au dossier personnel
cd ~

# Supprime le dossier de travail de l'atelier
rm -rf ~/atelier03

# Supprime le Campus (namespace campus)
kubectl delete namespace campus
```

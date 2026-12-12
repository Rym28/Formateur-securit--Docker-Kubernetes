# Atelier 14 : Construire un plan de durcissement par étapes

### Objectifs Pédagogiques :
* **Mesurer** l'état de sécurité d'un cluster avec un script en lecture seule, qui donne un score comparable dans le temps.
* **Prioriser** vos risques et les traduire en actions réparties en trois vagues : J+7, J+30, J+90.
* **Rédiger** le plan de durcissement de **votre** environnement : effort, impact, responsable et preuve pour chaque action.
* **Appliquer** deux ou trois quick wins sur le lab et **prouver** le progrès en remesurant.
* **Défendre** votre première vague en cinq minutes, comme devant votre direction.

> Programme Dawan CYB102776-F : Module 5 « Limiter l'impact d'une compromission et améliorer en continu » · Objectifs 1 à 4 · Durée : 60 min · **Atelier fil rouge final**

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 redéploie le Campus de départ. Si vous n'avez pas fait l'atelier 03, un registre des risques d'exemple est fourni.
* **Livrable :** `~/livrables/PLAN-DURCISSEMENT.md`, le plan de **votre** environnement (k3s, Bitbucket Pipelines, serveurs Docker). C'est le document que vous emportez.
* **Travail :** plan à deux si vous administrez le même cluster ; quick wins chacun sur votre `lab`.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **Terminal `lab`** ou **PC (PowerShell)**.

</div>

---

## Contexte Métier

La direction de l'Université Horizon a lu un article sur les attaques menées par des IA. Elle convoque l'équipe du Campus Summer Portal : « Sommes-nous protégés ? Que faut-il faire, dans quel ordre, et combien de temps cela prend-il ? »

En trois jours, l'équipe a trouvé des dizaines de défauts. Tout corriger d'un coup mettrait la production en panne ; ne rien planifier, c'est ne rien corriger. Elle ne peut pas arrêter de livrer non plus. Il lui faut un **plan** : court, daté, avec des preuves.

```text
 MESURER            PRIORISER              AGIR PAR VAGUES                  REMESURER
 etat-securite.sh → RISQUES.md →  J+7 quick wins → J+30 socle → J+90  →  etat-securite.sh
 score de départ    (atelier 03)  essayés sur    le gros du   ce qui    score d'arrivée
                                  le lab         travail      dure      + audit mensuel
```

| Terrain | Rôle dans cet atelier |
| :--- | :--- |
| **Votre environnement** | le sujet du plan : k3s en production, Bitbucket Pipelines, serveurs Docker |
| **Le lab** | le terrain d'essai : on y vérifie qu'une action marche et ce qu'elle casse, **avant** la production |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* **C'est vous qui écrivez.** Le plan n'a pas de solution dans cet énoncé : il dépend de votre production. La grille de l'exercice 4 vous dit s'il est complet.
* Pour les quick wins, les commandes sont en annexe, **en cas de blocage**.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez. Les **« Résultat attendu »** s'ouvrent après les commandes.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` et `Ctrl+Q` ; `Ctrl+F` puis `???` retrouve ce qu'il reste à remplir.
* **Surveillez l'heure :**

| Séquence | Temps conseillé |
| :--- | :---: |
| Étape 0 | 4 min |
| Exercice 1 : mesurer | 8 min |
| Exercice 2 : écrire le plan | 24 min |
| Exercice 3 : quick wins et nouvelle mesure | 13 min |
| Exercice 4 : restitution | 11 min |

</div>

---

## Étape 0 : Préparer le Campus et le livrable

**À faire :** remettez le Campus dans son état **de départ** (un score n'a de sens que si le point de départ est connu), puis copiez le gabarit du plan.

**Terminal `lab`**

```bash
# Supprime le Campus des ateliers précédents, avec ses labels et ses NetworkPolicies
kubectl delete namespace campus --ignore-not-found
# Redéploie le Campus de départ, non sécurisé
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Copie le gabarit du plan dans vos livrables (sans écraser un plan déjà commencé)
mkdir -p ~/livrables ~/atelier14
cp -n ~/formation/ateliers/14-Plan-Durcissement-Par-Etapes/starter/PLAN-DURCISSEMENT.md ~/livrables/
# Vérifie que votre registre des risques de l'atelier 03 est là
ls -l ~/livrables/
# Attend que le Campus soit prêt (le backend met une à deux minutes)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=300s
```

Pas de `RISQUES.md` dans la liste ? Prenez l'exemple fourni :

**Terminal `lab`**

```bash
# Registre d'exemple, à adapter à votre environnement
cp -n ~/formation/ateliers/14-Plan-Durcissement-Par-Etapes/starter/RISQUES-exemple.md ~/livrables/RISQUES.md
```

<details class="warning" markdown>
<summary><strong>Le déploiement est refusé (<code>denied the request</code>)</strong></summary>

Les contraintes Gatekeeper de l'atelier 08 font leur travail : elles rejettent le Campus de départ. Retirez-les pour cet atelier (`kubectl delete constraints --all`), puis relancez `kubectl apply`.

</details>

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (quick wins déjà appliqués)</strong></summary>

Relancez simplement le bloc de l'étape 0 : tous les quick wins de cet atelier vivent dans le namespace `campus` et disparaissent avec lui. Votre plan dans `~/livrables/` n'est pas touché.

</details>

---

## Exercice 1 : Mesurer l'état de départ

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Sans mesure de départ, vous ne pourrez jamais **prouver** un progrès, ni voir une régression.
* Un score sert à se comparer **à soi-même**. Il ne dit pas si vous êtes « en sécurité ».

</div>

### Étape 1 : Lire le script avant de le lancer

Vous allez lancer un script avec des droits d'administrateur du cluster. La première règle de sécurité vaut aussi pour les outils du formateur : **on lit d'abord**.

**À faire :** vérifiez que le script ne fait que lire.

**Terminal `lab`**

```bash
# Se place dans le dossier de l'atelier
cd ~/formation/ateliers/14-Plan-Durcissement-Par-Etapes
# Parcourt le script (q pour quitter)
less scripts/etat-securite.sh
# Cherche toute commande kubectl et sudo qu'il contient
grep -nE 'kubectl [a-z]|sudo ' scripts/etat-securite.sh
# Cherche une commande qui modifierait le cluster : aucune ligne attendue
grep -nE 'kubectl (apply|create|delete|patch|label|annotate|edit|scale|exec|set)' scripts/etat-securite.sh
```

| N° | Ce que le script vérifie | Atelier concerné |
| :---: | :--- | :---: |
| 1 | chaque conteneur est **garanti** non root (`runAsNonRoot: true`) | 04, 07 |
| 2 | aucun conteneur privilégié | 07, 08 |
| 3 | aucun jeton de ServiceAccount monté dans les pods | 06 |
| 4 | limites CPU et mémoire partout | 08 |
| 5 | images épinglées par digest, jamais `latest` | 05, 13 |
| 6 | chaque namespace a un label Pod Security `enforce` | 07 |
| 7 | chaque namespace a une NetworkPolicy default-deny | 07, 09 |
| 8 | aucun Service `NodePort` | 02, 07 |
| 9 | Secrets chiffrés dans le datastore k3s | 06 |
| 10 | audit log de l'API server actif | 11 |
| 11 | aucune liaison `cluster-admin` en dehors du système | 06, 13 |

Les namespaces de k3s et Kubernetes (`kube-system`, `kube-public`, `kube-node-lease`) sont ignorés. Seuls les namespaces qui contiennent au moins un pod actif sont jugés.

### Étape 2 : Prendre la mesure de départ

**Terminal `lab`**

```bash
# Lance la mesure et garde le rapport de départ
bash scripts/etat-securite.sh | tee ~/atelier14/depart.txt
```

<details class="example" markdown>
<summary><strong>Résultat attendu (lab où seul le Campus tourne)</strong></summary>

```text
Namespaces évalués : campus

--- Pods ---
✘  1. Conteneurs garantis non root (runAsNonRoot) : 3 écart(s)
        - campus/campus-backend-… (backend)
        …
✔  2. Aucun conteneur privilégié
✘  3. Aucun jeton de ServiceAccount monté : 3 écart(s)
✘  4. Limites CPU et mémoire sur chaque conteneur : 3 écart(s)
✘  5. Images épinglées par digest (jamais latest) : 3 écart(s)

--- Cloisonnement ---
✘  6. Label PSA enforce sur chaque namespace (baseline ou restricted) : 1 écart(s)
✘  7. NetworkPolicy default-deny dans chaque namespace (entrées) : 1 écart(s)
✘  8. Aucun Service exposé en NodePort : 2 écart(s)

--- Cluster ---
✘  9. Secrets chiffrés dans le datastore k3s : 1 écart(s)
✘ 10. Audit log de l'API server actif : 1 écart(s)
✔ 11. Aucune liaison cluster-admin hors système

SCORE : 2 / 11 (18 %)
```

(détail abrégé) Votre score est plus haut si vous avez activé le chiffrement des Secrets (atelier 06) et l'audit log (atelier 11). Si Falco, Loki ou Gatekeeper tournent encore, leurs namespaces sont jugés eux aussi : c'est normal, ce sont de **vrais** pods de votre cluster.

</details>

**À faire :** ouvrez votre plan (`micro ~/livrables/PLAN-DURCISSEMENT.md`). Complétez l'en-tête, puis la colonne « Lab, départ » de la section 1 avec votre score et, si vous les avez, vos mesures de l'atelier 13 (`~/atelier13/`).

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Falco a besoin d'un conteneur privilégié : l'écart n° 2 est donc **justifié**. Comment l'écrire dans le plan, sans laisser croire à un oubli ?
2. Citez un risque grave du Campus que ce script ne voit **pas** du tout.
3. Un collègue propose de viser 11 / 11 dès la première semaine. Que lui répondez-vous ?

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

Vous pouvez lancer ce script sur votre cluster, **après l'avoir relu avec votre équipe** :

* lancez-le **sur le nœud serveur k3s** : les contrôles 9 et 10 lisent le journal du service. Ailleurs, ils s'affichent « non vérifiable » et ne comptent pas dans le score ;
* vérifiez d'abord la cible avec `kubectl config current-context` ;
* le rapport liste vos faiblesses : ne l'envoyez pas par messagerie, et rangez-le avec le plan.

</div>

---

## Exercice 2 : Écrire votre plan

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Prioriser, c'est surtout décider ce qu'on ne fait **pas** cette semaine.
* Un bon plan commence petit : une première vague terminée vaut mieux que trois vagues entamées.
* Une action se juge sur sa **preuve**, pas sur l'intention.

</div>

### Étape 1 : Choisir vos risques (5 min)

**À faire :** relisez votre registre, puis remplissez la section 2 du plan avec **cinq à huit** risques.

**Terminal `lab`**

```bash
# Affiche votre registre des risques (q pour quitter)
less ~/livrables/RISQUES.md
```

* Partez des P1, mais posez la question pour **votre** production : ce risque y existe-t-il aussi ? Si vous ne savez pas, écrivez « à vérifier » : ce sera une action de la vague 1.
* Couvrez les **trois** terrains : au moins un risque pour k3s, un pour Bitbucket Pipelines, un pour vos serveurs Docker.

<details class="tip" markdown>
<summary><strong>Indice : des questions pour trouver les risques de votre production</strong></summary>

* **k3s :** le port 6443 est-il joignable depuis Internet ? Combien de personnes ont un kubeconfig administrateur ? Quelle version, et quel retard (atelier 13) ?
* **Bitbucket :** quel compte le pipeline utilise-t-il pour déployer ? Les variables sensibles sont-elles *secured* ? La branche de production est-elle protégée ?
* **Serveurs Docker :** qui est dans le groupe `docker` ? Un conteneur monte-t-il `docker.sock` ? L'API du daemon écoute-t-elle sur le réseau (port 2375) ?
* **Partout :** si un serveur est chiffré par un attaquant cette nuit, avec quoi repartez-vous demain matin ?

</details>

### Étape 2 : Répartir les actions en vagues (14 min)

**À faire :** remplissez la section 3. Visez **3 à 5 actions** en vague 1, **3 ou plus** en vague 2, **2 ou plus** en vague 3. Rédigez la vague 1 complètement ; pour les deux autres, l'action, le responsable et la preuve suffisent aujourd'hui.

```text
              IMPACT fort
                  │
   VAGUE 1 (J+7)  │  VAGUE 2 ou 3 : à planifier,
   quick wins     │  à découper, à essayer sur le lab
 ─────────────────┼─────────────────────────  EFFORT fort
   quand on a     │
   cinq minutes   │  à ne pas faire
                  │
```

| Colonne | Ce qu'on attend | Insuffisant | Suffisant |
| :--- | :--- | :--- | :--- |
| Action | un verbe et un objet précis | « sécuriser SSH » | « interdire la connexion SSH par mot de passe » |
| Effort | votre temps **réel**, essais compris | « rapide » | `S`, `M` ou `L` |
| Responsable | **une** personne | « l'équipe » | un prénom |
| Critère de vérification | une commande et son résultat | « c'est fait » | « `sshd -T` affiche `passwordauthentication no` » |

Pour que l'ordre des vagues tienne debout :

* ce qui **ferme une exposition** passe avant ce qui durcit l'intérieur ;
* ce qui **observe** (modes `warn` et `audit`) passe avant ce qui **bloque** (`enforce`, pipeline en échec) ;
* ce qui permet de **revenir en arrière** (sauvegarde testée) passe avant ce qui peut casser ;
* ce qui demande de **reconstruire** des images ne tient pas en sept jours pour toutes vos applications.

<details class="tip" markdown>
<summary><strong>Indice : où retrouver des idées d'actions, module par module</strong></summary>

| Module | Thèmes à passer en revue | Vos traces |
| :--- | :--- | :--- |
| 1. Risques | exposition réseau, référentiels CIS | `~/livrables/RISQUES.md` |
| 2. Images et registres | utilisateur, taille, secrets, scan, registre, options d'exécution | atelier 05, `POLITIQUE-ANALYSE-IMAGES.md` |
| 3. Cluster | RBAC, Secrets, Pod Security, NetworkPolicies, admission | atelier 09, `MODELE-RBAC-NETPOL.md` |
| 4. Pipeline et supervision | barrières du pipeline, audit log, alertes | atelier 12, `CHAINE-CONTROLE.md` |
| 5. Amélioration continue | versions, sauvegardes, audits planifiés | atelier 13 |

Vos cinq livrables contiennent déjà l'essentiel : le plan les met **dans l'ordre**.

</details>

<details class="tip" markdown>
<summary><strong>Indice : tout me semble urgent</strong></summary>

Pour chaque action candidate à la vague 1, répondez à ces trois questions. Un seul « non » : elle passe en vague 2.

1. Est-ce terminé en moins d'une demi-journée, essais compris ?
2. Est-ce que je sais l'annuler en moins de dix minutes ?
3. Est-ce que cela ferme un risque P1 **ou** me donne une information qui me manque ?

</details>

**À faire :** terminez la section 3 par le **retour arrière** de votre action la plus risquée et par **un risque accepté** au moins, avec une date de réexamen.

### Étape 3 : Indicateurs et rituels (5 min)

**À faire :** remplissez les sections 4 et 5. Reportez les valeurs de la partie « Indicateurs » du script, puis fixez des cibles que vous pouvez **tenir**.

| Indicateur | Ce qu'il révèle | Le piège |
| :--- | :--- | :--- |
| % de pods garantis non root | l'avancement du durcissement des images | ajouter `runAsNonRoot` sans essayer l'image : le pod ne démarre plus |
| Namespaces en default-deny | la part du cluster où un intrus reste bloqué | un default-deny suivi d'une règle qui rouvre tout |
| Liaisons `cluster-admin` | le nombre de clés du royaume | oublier les comptes de service et le pipeline |
| CVE critiques ouvertes | votre dette | compter sans regarder l'exposition |
| **Délai de correction** | votre vitesse face à des attaques automatisées | mesurer depuis la découverte, et non depuis la **publication** du correctif |

Pour les rituels, la règle est simple : **une date, une personne, une trace écrite**. Un audit mensuel de 45 minutes qui a lieu vaut mieux qu'un audit complet jamais fait.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Lequel de vos indicateurs votre direction comprendrait-elle sans explication ?
2. Si une seule action de la vague 1 devait aboutir, laquelle ? Pourquoi celle-là ?
3. Que se passe-t-il pour votre plan si l'un de vous deux est absent trois semaines ?

</div>

---

## Exercice 3 : Appliquer des quick wins et remesurer

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Quelques commandes changent nettement l'exposition d'un cluster, **si** elles sont choisies et vérifiées.
* On applique une action, on vérifie que l'application marche encore, puis on passe à la suivante. Jamais trois à la fois.

</div>

### Étape 1 : Appliquer A, B et C

**À faire :** écrivez les commandes qui obtiennent chaque résultat, dans l'ordre. Après chacune, vérifiez que le Campus répond toujours.

| Quick win | Ce qu'il faut obtenir | Preuve attendue |
| :--- | :--- | :--- |
| **A. Fermer les NodePort** | les Services `campus-postgres` et `campus-frontend` passent en `ClusterIP`. Le site reste servi par l'Ingress Traefik, port 80 | `kubectl get svc -n campus` : aucun `NodePort` ; le port 30432 ne répond plus |
| **B. Label Pod Security** | `campus` **refuse** ce que le profil `baseline` interdit, et **avertit** de ce qui manque pour `restricted` | un pod privilégié est refusé |
| **C. Jetons de ServiceAccount** | les pods de `campus` ne reçoivent plus de jeton de l'API | le dossier du jeton n'existe plus dans le conteneur |

Le Campus répond-il toujours ? C'est la commande à relancer après chaque quick win.

**Terminal `lab`**

```bash
# Le site, à travers l'Ingress Traefik : 200 attendu
curl -s -o /dev/null -w '%{http_code}\n' http://localhost/
```

<details class="tip" markdown>
<summary><strong>Indice A : changer le type d'un Service</strong></summary>

Deux champs à modifier ensemble : `spec.type`, et le numéro `nodePort` du premier port, à retirer. `kubectl edit svc campus-postgres -n campus` suffit (éditeur `vi` par défaut ; pour `micro`, écrivez `KUBE_EDITOR=micro` devant la commande).

</details>

<details class="tip" markdown>
<summary><strong>Indice B : les trois modes de Pod Security</strong></summary>

`kubectl label namespace campus <clé>=<valeur>`. Les clés commencent par `pod-security.kubernetes.io/` et se terminent par le mode : `enforce` refuse, `warn` avertit. Pourquoi pas `enforce=restricted` tout de suite ? Regardez l'avertissement affiché au prochain redémarrage des pods.

</details>

<details class="tip" markdown>
<summary><strong>Indice C : le jeton est toujours là</strong></summary>

Le réglage `automountServiceAccountToken` existe sur le ServiceAccount `default` de `campus`, mais il n'est lu qu'à la **création** d'un pod : il faut redémarrer les Deployments. Redémarrez **postgres d'abord**, attendez qu'il soit prêt, puis le backend et le frontend : la base du Campus de départ est dans un volume `emptyDir`, elle repart vide, et le backend recrée ses tables à son démarrage.

</details>

**À faire :** prouvez les trois résultats.

**Terminal `lab`**

```bash
# A : le port de la base est-il encore ouvert sur le nœud ? « FERMÉ » attendu
timeout 3 bash -c '</dev/tcp/127.0.0.1/30432' 2>/dev/null && echo OUVERT || echo FERMÉ
# B : un pod privilégié est-il refusé ? (essai à blanc, rien n'est créé)
kubectl run essai -n campus --image=busybox:1.36 --privileged --dry-run=server
# C : le jeton est-il encore monté dans le backend ? « No such file or directory » attendu
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
FERMÉ
Error from server (Forbidden): pods "essai" is forbidden: violates PodSecurity "baseline:latest": privileged (container "essai" must not set securityContext.privileged=true)
ls: cannot access '/var/run/secrets/kubernetes.io/serviceaccount': No such file or directory
command terminated with exit code 2
```

Ici, **trois refus sont trois succès**.

</details>

### Étape 2 (facultatif) : Ajouter D, le default-deny

À faire s'il vous reste plus de cinq minutes avant la restitution. Un default-deny seul couperait le Campus : il s'applique **avec** les flux autorisés. Le fichier fourni reprend le modèle de l'atelier 07.

**Terminal `lab`**

```bash
# Applique le default-deny et les cinq règles qui rouvrent les flux utiles
kubectl apply -f ~/formation/ateliers/14-Plan-Durcissement-Par-Etapes/manifests/netpol-campus.yaml
# Le site répond-il toujours ? 200 attendu
curl -s -o /dev/null -w '%{http_code}\n' http://localhost/
# Un pod intrus joint-il la base ? « BLOQUÉ » attendu
kubectl run intrus --rm -i --restart=Never --image=busybox:1.36 -- sh -c 'nc -z -w 3 campus-postgres.campus 5432 && echo OUVERT || echo BLOQUÉ'
```

### Étape 3 : Remesurer

**À faire :** relancez le même script et comparez.

**Terminal `lab`**

```bash
# Mesure d'arrivée
bash ~/formation/ateliers/14-Plan-Durcissement-Par-Etapes/scripts/etat-securite.sh | tee ~/atelier14/arrivee.txt
# Compare les deux scores
grep -H '^SCORE' ~/atelier14/depart.txt ~/atelier14/arrivee.txt
# Affiche les contrôles qui ont changé d'état
diff <(grep -E '^(✔|✘)' ~/atelier14/depart.txt) <(grep -E '^(✔|✘)' ~/atelier14/arrivee.txt)
```

<details class="example" markdown>
<summary><strong>Résultat attendu (en partant de 2 / 11)</strong></summary>

```text
/home/ubuntu/atelier14/depart.txt:SCORE : 2 / 11 (18 %)
/home/ubuntu/atelier14/arrivee.txt:SCORE : 5 / 11 (45 %)
```

Les contrôles 3, 6 et 8 passent à `✔`. Avec D, le contrôle 7 aussi : 6 / 11 (54 %). Si d'autres namespaces sont jugés (Falco, Loki…), les contrôles 3 et 6 peuvent rester à `✘` ; leur **nombre d'écarts**, lui, a baissé.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le score n'a pas bougé</strong></summary>

Lisez les lignes de détail : elles nomment les objets en écart. Pour ne juger que le Campus, ajoutez les autres namespaces à la liste ignorée, par exemple `NS_EXCLUS="kube-system,kube-public,kube-node-lease,falco" bash …/etat-securite.sh`, et relancez la mesure **dans les mêmes conditions** pour les deux scores.

</details>

**À faire :** reportez le score d'arrivée en section 1 du plan.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Ces trois quick wins sont-ils dans **votre** vague 1 ? Pour chacun, qu'est-ce qui pourrait casser en production et pas sur le lab ?
2. Quelqu'un relance `kubectl apply` avec l'ancien manifest, ou le pipeline redéploie. Que deviennent vos quick wins ? Où faut-il les écrire pour qu'ils durent ?

</div>

---

## Exercice 4 : Restituer

### Étape 1 : S'auto-évaluer (2 min)

**À faire :** cochez ce qui est **vraiment** dans votre plan, et notez votre total sur 14.

| N° | Critère | ☐ |
| :---: | :--- | :---: |
| 1 | L'en-tête décrit votre environnement réel (version de k3s, Bitbucket, serveurs Docker) | ☐ |
| 2 | L'état des lieux contient des mesures, chacune avec sa commande | ☐ |
| 3 | Cinq risques au moins viennent de votre registre, avec leur criticité | ☐ |
| 4 | k3s, Bitbucket **et** les serveurs Docker sont couverts | ☐ |
| 5 | La vague 1 compte trois à cinq actions, toutes d'effort `S` | ☐ |
| 6 | Chaque action traite un risque identifié et cite un module | ☐ |
| 7 | Chaque action a **un** responsable nommé | ☐ |
| 8 | Chaque action a un critère de vérification : une commande et son résultat | ☐ |
| 9 | L'ordre se tient : fermer, observer, puis bloquer ; sauvegarder avant de changer | ☐ |
| 10 | Le retour arrière de l'action la plus risquée est écrit | ☐ |
| 11 | Un risque accepté au moins, avec une date de réexamen | ☐ |
| 12 | Cinq indicateurs, avec valeur actuelle et cibles J+30 et J+90 | ☐ |
| 13 | Les rituels ont une fréquence, une personne et une trace ; le premier audit est daté | ☐ |
| 14 | Le score du lab a progressé, départ et arrivée notés | ☐ |

**12 ou plus :** présentable à votre direction. **9 à 11 :** complétez les responsables et les preuves, ce sont les manques les plus fréquents. **Moins de 9 :** réduisez le nombre d'actions et terminez la vague 1.

### Étape 2 : Présenter sa vague 1 (4 min par personne)

**À faire :** remplissez la section 6 du plan, puis présentez-la : trois minutes de parole, une minute de questions. Celui qui écoute joue la **direction** et pose au moins deux de ces questions :

* « Qu'est-ce qui risque de s'arrêter lundi matin ? »
* « Comment saurai-je que c'est fait ? »
* « Si je vous donne deux fois moins de temps, que gardez-vous ? »
* « Et si on ne fait rien ? »

### Étape 3 : Emporter ses livrables (1 min)

La machine `lab` est supprimée après la formation. Récupérez vos fichiers **maintenant**.

**PC (PowerShell)**

```powershell
# Copie tous vos livrables dans le dossier courant du PC
scp -r lab:~/livrables .
# Copie aussi le script de mesure, pour vos audits mensuels
scp lab:~/formation/ateliers/14-Plan-Durcissement-Par-Etapes/scripts/etat-securite.sh .
```

---

## À retenir

* La sécurité n'est pas un état à atteindre, c'est une **boucle** : mesurer, prioriser, agir, remesurer.
* Les quick wins ferment vite des expositions et donnent la crédibilité nécessaire pour financer la suite.
* Une action utile a un **risque**, un **responsable**, une **échéance** et une **preuve**.
* On **observe** avant de **bloquer**, et on sait revenir en arrière avant de commencer.
* Ce qui n'est pas dans Git sera défait au prochain déploiement.
* Un audit mensuel court et tenu vaut mieux qu'un grand audit annuel.

Vous êtes arrivés avec un cluster qui fonctionnait. Vous repartez avec un cluster dont vous connaissez les faiblesses, un ordre pour les traiter et une date pour commencer.

---

## Critères de Validation (Checklist)

- [ ] `~/livrables/PLAN-DURCISSEMENT.md` existe, et `grep -c '???' ~/livrables/PLAN-DURCISSEMENT.md` a nettement baissé : plus aucun `???` dans les sections 1 à 3.
- [ ] `~/atelier14/depart.txt` et `~/atelier14/arrivee.txt` montrent un score en hausse.
- [ ] `kubectl get svc -n campus` n'affiche plus aucun `NodePort`.
- [ ] `kubectl run essai -n campus --image=busybox:1.36 --privileged --dry-run=server` est refusé.
- [ ] `curl -s -o /dev/null -w '%{http_code}\n' http://localhost/` répond encore `200`.
- [ ] Grille d'auto-évaluation remplie, vague 1 présentée à l'oral.
- [ ] La date du premier audit mensuel est dans votre agenda, et vos livrables sont sur votre PC.

---

## Nettoyage

Après avoir copié vos livrables :

**Terminal `lab`**

```bash
# Supprime le Campus, ses labels et ses NetworkPolicies
kubectl delete namespace campus --ignore-not-found
```

---

## Annexe : commandes des quick wins, en cas de blocage

Cette annexe ne concerne que l'exercice 3 : le plan, lui, n'a pas de solution toute faite.

**Terminal `lab`**

```bash
# A. Passe les deux Services en ClusterIP et retire leur numéro de NodePort
for s in campus-postgres campus-frontend; do
  kubectl patch service "$s" -n campus --type=json \
    -p '[{"op":"replace","path":"/spec/type","value":"ClusterIP"},{"op":"remove","path":"/spec/ports/0/nodePort"}]'
done

# B. Refuse ce que baseline interdit, avertit de ce qui manque pour restricted
kubectl label namespace campus pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted --overwrite

# C. Ne monte plus le jeton du compte default, puis recrée les pods : la base d'abord
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken": false}'
kubectl rollout restart deployment/campus-postgres -n campus
kubectl rollout status deployment/campus-postgres -n campus
kubectl rollout restart deployment/campus-backend deployment/campus-frontend -n campus
kubectl rollout status deployment/campus-backend -n campus --timeout=180s
kubectl rollout status deployment/campus-frontend -n campus
```

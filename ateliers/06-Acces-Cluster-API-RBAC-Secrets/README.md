# Atelier 06 : Protéger l'accès au cluster : API server, RBAC, comptes de service et Secrets

### Objectifs Pédagogiques :
* **Vérifier** comment l'API server de k3s accueille un inconnu, et ce que vaut le kubeconfig d'administration.
* **Exploiter**, puis **corriger**, le jeton d'un pod combiné à un binding `cluster-admin` oublié.
* **Donner** un accès en lecture seule à un développeur, et le **prouver** avec `kubectl auth can-i`.
* **Chiffrer** les Secrets dans la base de k3s, et le **prouver** en lisant la base.

> **Programme Dawan CYB102776-F, module 3** « Renforcer la sécurité d'un cluster Kubernetes » · Durée : 70 min
>
> Points traités : namespaces, RBAC et comptes de service · protéger l'API server, l'accès au cluster et les Secrets.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* L'exercice 4 **redémarre k3s** : les pods continuent de tourner, `kubectl` est indisponible une trentaine de secondes.

</div>

---

## Contexte Métier

Lundi matin, l'hébergeur de l'Université Horizon signale 4 000 tentatives de connexion sur le port 6443 du cluster. Personne ne sait dire qui a accès à l'API, ni avec quels droits. En cherchant, l'équipe tombe sur un binding `debug-campus`, créé « pour dépanner » il y a six mois.

```text
       qui ?                         l'API server vérifie…                    et stocke dans
  kubectl (certificat)  ──┐      1. qui êtes-vous ?   (authentification)
  pod (jeton de compte  ──┼──►   2. avez-vous le droit ? (RBAC)       ──►   la base de k3s
   de service)            │      3. la demande est-elle admise ?            (Secrets compris)
  robot (rien)          ──┘         (admission, Atelier 08)
```

---

## Étape 0 : Préparer le Campus (2 min)

**Résumé :** vous déployez le Campus de départ, attendez qu'il soit prêt, puis vous allez dans le dossier de l'atelier.

**Terminal `lab`**

```bash
# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Attend que toutes ses applications soient prêtes
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s

# Se place dans le dossier de l'atelier
cd ~/formation/ateliers/06-Acces-Cluster-API-RBAC-Secrets
```

---

## Exercice 1 : L'API server vue par un attaquant (10 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* k3s refuse les requêtes anonymes : un robot reçoit `401`.
* Le kubeconfig d'administration est une clé root, valable un an, **impossible à révoquer**.

</div>

**Résumé :** vous regardez où écoutent l'API server (port 6443) et le kubelet (port 10250), puis vous envoyez une requête anonyme, comme un robot.

**Terminal `lab`**

```bash
# Montre l'adresse d'écoute de l'API server
sudo ss -tlnp | grep 6443

# Montre l'adresse d'écoute du kubelet
sudo ss -tlnp | grep 10250

# Envoie une requête sans identité à l'API (-k : accepte le certificat du lab)
curl -sk https://127.0.0.1:6443/api
```

Résultat attendu : `*:6443` et `*:10250` (toutes les adresses), puis une réponse qui contient `"code": 401`.

**Résumé :** un petit script affiche l'identité contenue dans votre kubeconfig d'administration, et sa date de fin.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat scripts/voir-identite-admin.sh

# Affiche le titulaire et la date de fin du certificat
bash scripts/voir-identite-admin.sh
```

Résultat attendu : `subject=O = system:masters, CN = system:admin`, puis `notAfter=…` (un an après l'installation).

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sur votre machine, qu'est-ce qui empêche Internet d'atteindre le port 6443 ? Et sur votre production ?
2. Ce kubeconfig est copié dans une variable Bitbucket. Que faites-vous le jour où un développeur quitte l'équipe ?

</div>

---

## Exercice 2 : Le jeton du pod et le binding oublié (23 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Chaque pod reçoit par défaut un **jeton** pour parler à l'API. Seul, il ne donne presque rien.
* Avec un seul binding trop large, il donne **tout le cluster**.

</div>

**Résumé :** vous voyez le jeton monté dans le backend, puis un script l'utilise, depuis le pod, pour demander les Secrets du système.

**Terminal `lab`**

```bash
# Liste le dossier du jeton, dans le pod du backend
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount

# Affiche le script d'attaque (il est commenté)
cat scripts/voler-jeton.sh

# Lance l'attaque
bash scripts/voler-jeton.sh
```

Résultat attendu : `ca.crt  namespace  token`, puis `secrets is forbidden: User "system:serviceaccount:campus:default" cannot list…`. Le compte `default` n'a pas de droits.

**Résumé :** vous créez le binding « de dépannage », puis vous rejouez la même attaque.

**Terminal `lab`**

```bash
# VOLONTAIREMENT NON SÉCURISÉ — démonstration : donne cluster-admin au compte default de campus
kubectl create clusterrolebinding debug-campus --clusterrole=cluster-admin --serviceaccount=campus:default

# Relance la même attaque
bash scripts/voler-jeton.sh
```

Résultat attendu : la liste des Secrets du système, dont `k3s-serving` (le certificat et la clé du serveur).

**Résumé :** vous détectez le problème comme un auditeur, sans passer par le pod.

**Terminal `lab`**

```bash
# Le compte default de campus peut-il lire les Secrets de kube-system ?
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default

# Liste les bindings qui donnent cluster-admin, et à qui
kubectl get clusterrolebindings -o wide | grep -w cluster-admin
```

Résultat attendu : `yes`, puis une ligne `debug-campus … campus/default`.

**Résumé :** vous corrigez : suppression du binding, et un compte dédié au backend, sans droit et sans jeton monté.

**Terminal `lab`**

```bash
# Supprime le binding
kubectl delete clusterrolebinding debug-campus

# Affiche le compte dédié (automountServiceAccountToken: false = pas de jeton monté)
cat manifests/sa-campus-backend.yaml

# Crée le compte
kubectl apply -f manifests/sa-campus-backend.yaml

# Le backend utilise désormais ce compte (ses pods sont recréés)
kubectl set serviceaccount deployment campus-backend campus-backend -n campus
```

**Résumé :** le compte `default` ne monte plus de jeton non plus ; vous attendez la fin de la mise à jour du backend.

**Terminal `lab`**

```bash
# Plus de jeton automatique pour le compte default de campus
kubectl patch serviceaccount default -n campus -p '{"automountServiceAccountToken":false}'

# Attend que les nouveaux pods du backend soient prêts
kubectl rollout status deployment/campus-backend -n campus --timeout=180s
```

**Résumé :** vous vérifiez la correction, et que le Campus fonctionne toujours.

**Terminal `lab`**

```bash
# Le dossier du jeton n'existe plus dans le pod
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount

# Le compte default ne lit plus les Secrets
kubectl auth can-i list secrets -n kube-system --as=system:serviceaccount:campus:default

# Le Campus répond toujours (première ligne de la réponse)
curl -s -i localhost:30080/api/dashboard | head -1
```

Résultat attendu : `No such file or directory`, `no`, puis `HTTP/1.1 200`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Sur **votre** cluster de production, savez-vous justifier chaque ligne de `kubectl get clusterrolebindings -o wide | grep -w cluster-admin` ?
2. Lesquelles de vos applications ont réellement besoin de parler à l'API Kubernetes ?

</div>

---

## Exercice 3 : Un accès en lecture seule pour un développeur (15 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* RBAC = **qui** (compte) + **quoi** (Role : ressources et verbes) + **où** (namespace), reliés par un **RoleBinding**.
* `kubectl auth can-i --as` vérifie un droit sans se connecter avec le compte.

</div>

**Résumé :** vous créez le compte `dev-lecteur`, son Role de lecture et la liaison, à partir d'un fichier commenté.

**Terminal `lab`**

```bash
# Affiche le fichier : un compte, un Role de lecture, une liaison
cat starter/rbac-dev-lecteur.yaml

# Crée les trois objets
kubectl apply -f starter/rbac-dev-lecteur.yaml
```

**Résumé :** vous posez quatre questions à RBAC, au nom du développeur.

**Terminal `lab`**

```bash
# Peut-il lister les pods de campus ?
kubectl auth can-i list pods -n campus --as=system:serviceaccount:campus:dev-lecteur

# Peut-il lire les Secrets de campus ?
kubectl auth can-i get secrets -n campus --as=system:serviceaccount:campus:dev-lecteur

# Peut-il supprimer des pods de campus ?
kubectl auth can-i delete pods -n campus --as=system:serviceaccount:campus:dev-lecteur

# Peut-il lister les pods de kube-system ?
kubectl auth can-i list pods -n kube-system --as=system:serviceaccount:campus:dev-lecteur
```

Résultat attendu : `yes`, `no`, `no`, `no`.

**Résumé :** vous jouez le développeur. Le script `kubectl-dev.sh` lance kubectl **sans** votre kubeconfig d'administrateur, avec un jeton de deux heures de `dev-lecteur`.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat scripts/kubectl-dev.sh

# Le développeur liste les pods de campus
bash scripts/kubectl-dev.sh get pods -n campus

# Il tente de lire les Secrets
bash scripts/kubectl-dev.sh get secrets -n campus

# Il tente d'entrer dans le pod du backend
bash scripts/kubectl-dev.sh exec -n campus deploy/campus-backend -- id
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME                  READY   STATUS    …
campus-backend-…      1/1     Running   …
Error from server (Forbidden): secrets is forbidden: User "system:serviceaccount:campus:dev-lecteur" cannot list resource "secrets" …
Error from server (Forbidden): … cannot create resource "pods/exec" …
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi ce jeton expire-t-il au bout de deux heures, alors que le certificat d'administration dure un an ?

</div>

---

## Exercice 4 : Chiffrer les Secrets dans la base de k3s (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Par défaut, k3s range les Secrets **en clair** dans sa base : une sauvegarde volée suffit.
* Le réglage `secrets-encryption` les chiffre ; les Secrets déjà créés doivent être **réécrits**.

</div>

**Résumé :** un script lit le mot de passe de la base du Campus **directement dans le fichier** de k3s, sans passer par l'API.

**Terminal `lab`**

```bash
# Lit le Secret dans la base de k3s (lecture seule)
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
```

Résultat attendu : `campus_secure_password` apparaît dans les « Textes lisibles ».

**Résumé :** un script active le chiffrement, redémarre k3s et attend qu'il soit de nouveau prêt (environ 30 secondes).

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat scripts/activer-chiffrement.sh

# Active le chiffrement et redémarre k3s
bash scripts/activer-chiffrement.sh
```

Résultat attendu : `secrets-encryption: true`, `L'API répond.`, puis `Encryption Status: Enabled`.

**Résumé :** vous réécrivez tous les Secrets existants (l'API les enregistre alors chiffrés), puis vous relisez la base.

**Terminal `lab`**

```bash
# Relit tous les Secrets et les réécrit tels quels
kubectl get secrets -A -o json | kubectl replace -f - > /dev/null

# Relit le Secret dans la base de k3s
sudo bash scripts/lire-secret-brut.sh campus campus-postgres-secret
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Début de la valeur : b'k8s:enc:aescbc:v1:aescbckey:\x8f\x1a…'
Textes lisibles     : ['k8s:enc:aescbc:v1:aescbckey:']
```

Un message `Conflict` sur `k3s-serving` est sans gravité : k3s vient de réécrire ce Secret lui-même, donc déjà chiffré.

</details>

**Résumé :** par l'API, rien ne change pour qui a le droit de lire le Secret.

**Terminal `lab`**

```bash
# Affiche le mot de passe encodé, tel que l'API le rend
kubectl get secret campus-postgres-secret -n campus -o yaml | grep POSTGRES_PASSWORD

# Décode la valeur
echo Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA== | base64 -d
```

Résultat attendu : `POSTGRES_PASSWORD: Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA==`, puis `campus_secure_password`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La clé de chiffrement est dans `/var/lib/rancher/k3s/server/cred/encryption-config.json`, sur la même machine. Contre quoi le chiffrement protège-t-il, et contre quoi ne protège-t-il pas ?
2. Sur votre k3s à plusieurs serveurs, sur quelles machines faut-il activer ce réglage ?

</div>

---

## À retenir

* L'API server **authentifie** (k3s refuse l'anonyme), **autorise** (RBAC), puis **admet**. Le kubeconfig d'administration est une clé root, non révocable.
* Un pod n'a besoin d'un jeton que s'il parle à l'API : sinon, **compte dédié, sans jeton monté, sans droit**. Un binding `cluster-admin` se justifie ligne par ligne.
* Un accès humain : **Role** limité au namespace, sans Secrets, jeton **court**.
* `secrets-encryption: true`, puis **réécrire** les Secrets existants.

L'Atelier 07 s'occupe de ce qui reste ouvert : ce qu'un pod peut faire sur son nœud, et qui il peut joindre sur le réseau.

---

## Critères de Validation (Checklist)

- [ ] Vous avez lu les Secrets de `kube-system` avec le jeton du pod, puis l'avez rendu impossible.
- [ ] Le backend tourne sous le compte `campus-backend`, sans jeton monté.
- [ ] `dev-lecteur` lit les pods de `campus`, mais ni les Secrets, ni `kube-system`.
- [ ] La base de k3s ne montre plus `campus_secure_password` en clair.

---

## Nettoyage

Le chiffrement des Secrets **reste activé** : c'est le bon réglage.

**Résumé :** vous supprimez le binding (au cas où) et le Campus, comptes et rôles compris.

**Terminal `lab`**

```bash
# Supprime le binding de dépannage, s'il existe encore
kubectl delete clusterrolebinding debug-campus --ignore-not-found

# Supprime le namespace campus et tout ce qu'il contient
kubectl delete namespace campus
```

# Corrigé — Atelier 03 : Analyser une architecture et lister ses risques

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (45 min)** : Étape 0 : 3 · Ex. 1 : 10 · Ex. 2 : 12 · Ex. 3 : 10 · Ex. 4 : 10 (dont 2 min de restitution à deux).

---

## Exercice 1 : Ce que voit un robot depuis l'extérieur

### Corrigé étape par étape

#### Voir la machine comme un robot qui balaie Internet : quels ports sont ouverts, quels Services sont publiés, et que répond l'API Kubernetes ?

```bash
ss -tln
kubectl get svc -A
curl -sk https://localhost:6443/version
```

Trous complétés : `kubectl get svc -A` ; `curl -sk https://localhost:6443/version`

Résultat : l'API (`6443`) et le kubelet (`10250`) écoutent sur toutes les adresses ; `campus-postgres` est un `NodePort` (`5432:30432/TCP`).

Réponses :
1. PostgreSQL (NodePort 30432) et le frontend (30080), l'API Kubernetes (6443) et le kubelet (10250). Le plus dangereux : la **base**, avec un mot de passe faible.
   > *À dire :* « Un robot balaie Internet en continu. S'il trouve le port de la base, il essaie les mots de passe classiques : en quelques minutes, il a les données. »

---

## Exercice 2 : Ce que peut faire un pod compromis

### Corrigé étape par étape

#### a) Mesurer ce qu'obtient un attaquant entré dans le pod backend : quel utilisateur, quel jeton, le droit d'écrire, quelles limites.

```bash
kubectl exec -n campus deploy/campus-backend -- id
kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount/
kubectl exec -n campus deploy/campus-backend -- touch /app-modifiee
kubectl get deploy campus-backend -n campus -o yaml | grep resources
```

Trous complétés : `kubectl exec -n campus deploy/campus-backend -- id`

#### b) Savoir si, depuis le frontend, un attaquant peut joindre directement la base de données.

```bash
kubectl exec -n campus deploy/campus-frontend -- nc -zv -w 3 campus-postgres 5432
kubectl get networkpolicy -A
```

Trous complétés : `kubectl get networkpolicy -A`

#### c) Vérifier que n'importe quel Pod du namespace, pas seulement le frontend, joint la base. Vous jouez l'attaquant qui a pu lancer son propre Pod.

Fichier complet (`solutions/pod-espion.yaml`) :

```yaml
# Atelier 03 - Exercice 2 : un Pod « espion », comme celui qu'un attaquant ferait tourner
# après avoir volé un accès au cluster. Il ne fait rien d'autre qu'attendre : vous l'utilisez
# pour tester ce que le réseau du Campus laisse passer.
apiVersion: v1
kind: Pod                      # le type d'objet : la plus petite unité que Kubernetes lance
metadata:
  name: espion
  namespace: campus            # le namespace où tourne le Campus
spec:
  containers:
  - name: outil
    image: busybox:1.37        # une petite image qui contient nc (test de port)
    command: ["sleep", "3600"] # attend une heure, sans rien faire
```

Trous complétés : `kind: Pod                      # le type d'objet : la plus petite unité que Kubernetes lance` ; `namespace: campus            # le namespace où tourne le Campus`

```yaml
apiVersion: v1
kind: Pod                      # le type d'objet : la plus petite unité que Kubernetes lance
metadata:
  name: espion
  namespace: campus               # le namespace où tourne le Campus
spec:
  containers:
  - name: outil
    image: busybox:1.37        # une petite image qui contient nc (test de port)
    command: ["sleep", "3600"] # attend une heure, sans rien faire
```

Trous complétés : `kind: Pod                      # le type d'objet : la plus petite unité que Kubernetes lance` ; `namespace: campus               # le namespace où tourne le Campus`

```bash
micro pod-espion.yaml
grep -c '???' pod-espion.yaml
kubectl apply -f pod-espion.yaml
kubectl wait --for=condition=Ready pod/espion -n campus --timeout=60s
kubectl exec -n campus espion -- nc -zv -w 3 campus-postgres 5432
```

Résultat : `uid=0(root)`, puis `ca.crt namespace token`, aucune erreur pour `touch`, et `resources: {}` (aucune limite) ; `campus-postgres … open`, puis `No resources found` ; `pod/espion created`, `condition met`, puis `campus-postgres (10.43.x.x:5432) open` : un Pod qui n'a rien à voir avec l'application joint la base.

Réponses :
1. root → lire ou modifier tout le conteneur ; jeton monté → interroger l'API Kubernetes ; écriture → déposer un outil ; aucune limite → miner, affamer le nœud ; réseau ouvert → joindre la base directement.
   > *À dire :* « Un seul pod compromis, et l'attaquant a déjà cinq leviers. Chaque réglage par défaut est une porte qu'on lui a laissée. »

---

## Exercice 3 : Secrets, images et hôte Docker

### Corrigé étape par étape

#### a) Suivre le mot de passe de la base partout où il se trouve : dans le Secret, dans le pod, puis dans le dépôt Git.

```bash
kubectl get secret campus-postgres-secret -n campus -o yaml | grep PASSWORD
echo Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA== | base64 -d
kubectl exec -n campus deploy/campus-backend -- env | grep -i password
grep -n "password" ~/formation/campus-app/campus-chart/values.yaml
```

Trous complétés : `echo Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA== | base64 -d`

#### b) Évaluer la chaîne d'approvisionnement et l'hôte : comment les images sont désignées, combien de failles elles portent, qui peut piloter Docker.

```bash
kubectl get deploy -n campus -o wide
grep "^Total" ~/atelier03/scan-backend.txt
getent group docker
```

Trous complétés : `getent group docker`

Résultat : `POSTGRES_PASSWORD: Y2FtcHVzX3NlY3VyZV9wYXNzd29yZA==`, puis `campus_secure_password` trois fois : décodé, dans `env`, dans `values.yaml` ; des images par **tag** (`regaieg/campus:backend-1.0.0`…), une ligne `Total: … (HIGH: …, CRITICAL: …)`, puis la ligne `docker:x:…` suivie des comptes membres du groupe.

Réponses :
1. Mot de passe : Secret (base64), variable `env` du pod, `values.yaml` dans Git ; images par **tag** ; plusieurs failles HIGH/CRITICAL ; groupe `docker` = root sur l'hôte.
   > *À dire :* « Le même mot de passe à trois endroits, dont un dans Git : c'est trois chances de le perdre. Et base64 n'est pas un chiffrement, c'est un déguisement. »

---

## Exercice 4 : Par quoi commencer ?

### Corrigé étape par étape

Réponses :
1. Ouverte : relever ce qui existe chez eux (NodePort de base, kubeconfig partagé…).
   > *À dire :* « Ce lab n'est pas une caricature : c'est un cluster installé avec les réglages par défaut. La question, c'est : qu'est-ce qui est pareil chez vous ? »
Question orale, si le temps le permet (thème « attaques assistées par IA ») : « Une CVE critique est publiée sur l'image du backend : combien de temps vous faudrait-il pour livrer une image corrigée ? » Repère : l'exploitation suit la publication en heures ou en jours ; viser **7 jours** pour une CRITICAL exposée.
   > *À dire :* « Les attaquants automatisés lisent les mêmes bulletins que nous, et plus vite. Un mois pour corriger, c'est un mois de porte ouverte. »

---

## Questions de l'expert : réponses attendues (encadrés « À noter dans le registre »)

**Exercice 1**
* `6443` / `10250` sur toutes les adresses : seul le pare-feu AWS les protège ; ouvert par erreur, un robot les trouve en minutes et tente les failles connues de l'API et du kubelet.
* `campus-postgres` en NodePort : la base ne doit **jamais** sortir du cluster ; un robot tente les mots de passe par défaut (`postgres`/`postgres`…), puis vole les données.
* `401` sur `/version` : l'API se signale ; le robot sait que c'est un Kubernetes et cherche une version vulnérable ou un accès anonyme mal fermé.
  > *À dire :* « Un robot ne cherche pas votre entreprise : il cherche des portes ouvertes. Chaque port qui répond, même par un refus, le fait rester. »

**Exercice 2**
* root : il lit tout dans le conteneur, installe des outils, et une faille du noyau ou de runc le fait sortir sur la machine.
* jeton monté : il parle à l'API avec l'identité du Pod ; selon le RBAC, il lit des Secrets ou crée des Pods.
* écriture possible : il dépose un outil (scanner, mineur) ou modifie l'application pour piéger les utilisateurs.
* aucune limite : un mineur prend toute la machine, tous les services ralentissent.
* `open` sur 5432 depuis n'importe quel Pod, aucune NetworkPolicy : il rebondit sur la base et teste le mot de passe ; il manque un default-deny réseau.
  > *À dire :* « Entrer dans un Pod, c'est le début. Ce qui compte, c'est ce qu'il peut faire ensuite : chaque réglage absent est une marche de plus pour l'attaquant. »

**Exercice 3**
* Secret en base64 : quiconque peut lire le Secret (RBAC trop large) a le mot de passe.
* mot de passe en variable d'environnement : visible par un attaquant dans le Pod, et dans `kubectl describe` ou certains journaux.
* mot de passe dans `values.yaml` : publié à tous ceux qui lisent le dépôt, pour toujours dans l'historique Git.
* images par tag : une image remplacée dans le registre passe inaperçue ; seul le digest le garantit.
* failles HIGH/CRITICAL : celles des composants exposés (Tomcat, bibliothèques web) sont exploitables à distance.
* groupe `docker` : ses membres lancent `docker run -v /:/hote` et sont donc root sur la machine.
  > *À dire :* « Un mot de passe qu'on retrouve à trois endroits, c'est trois fuites possibles. L'expert suit le secret partout où il passe. »

## Pour le formateur

### Registre attendu (au moins 8 risques)

| Risque | Vecteur | P×I indicatif |
| :--- | :---: | :---: |
| PostgreSQL publié sur NodePort 30432, mot de passe faible | V3, V7 | 9 (P1) |
| Kubelet et API server à l'écoute sur toutes les interfaces | V3 | 6 (P1, protégé seulement par le pare-feu AWS) |
| Backend en root, système de fichiers modifiable | V2 | 6 |
| Jeton de compte de service monté dans tous les pods | V4 | 4 à 6 |
| Aucune NetworkPolicy : tout pod joint la base | V3 | 6 |
| Aucune limite de ressources | V3 | 4 |
| Mot de passe en clair : Secret base64, variable d'environnement, `values.yaml` dans Git | V7 | 6 |
| Images par tag, failles HIGH/CRITICAL dans le backend | V1, V6 | 6 |
| Groupe `docker` = root sur l'hôte | V2 | 4 |
| Actuator exposé (`/actuator/env`) | V7 | 4 |

### Grille rapide

8 risques prouvés, notés et classés : acquis. Moins de 6 ou sans preuve : à reprendre en restitution.

### Référentiels (exercice 4, partie facultative)

| Risque typique | Référentiel |
| :--- | :--- |
| backend en root, pas de `securityContext` | CIS Docker 4.1 ; CIS Kubernetes 5.2.x (PSA) ; NSA/CISA « pods non root » |
| PostgreSQL en NodePort, aucun cloisonnement | CIS Kubernetes 5.3.2 (NetworkPolicies) ; EKS Best Practices « network security » |
| jeton de ServiceAccount monté, binding trop large | CIS Kubernetes 5.1.5 / 5.1.6 ; NSA/CISA « RBAC moindre privilège » |
| Secrets en clair dans la base | CIS Kubernetes 1.2.x (chiffrement au repos) ; AKS baseline « secrets dans Key Vault » |
| images non analysées, tag mutable | CIS Docker 4.x ; GKE hardening « Binary Authorization » |

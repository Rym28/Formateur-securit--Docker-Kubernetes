# Corrigé — Atelier 03 : Analyser une architecture conteneurisée et lister ses principaux risques

> **Confidentiel formateur.** Ne pas diffuser avant la restitution croisée. Les extraits sont **indicatifs** : adresses, compteurs de CVE et dates diffèrent à chaque session.

---

## 1. Conduite de l'atelier (60 min)

| Temps | Séquence | À surveiller |
| :---: | :--- | :--- |
| 0 – 5 | Étape 0 | Vérifier que le scan Trivy **tourne** (`cat ~/atelier03/trivy.log`) : la base Java est volumineuse au premier lancement |
| 5 – 15 | Exercice 1 | Le mot de passe dans la copie mémoire est le moment fort : laisser chercher |
| 15 – 27 | Exercice 2 | Ne pas détailler la correction : on constate |
| 27 – 35 | Exercice 3 | Faire compter les endroits où se trouve le mot de passe |
| 35 – 45 | Exercice 4 | Groupe `docker` → kubeconfig administrateur, sans `sudo` |
| 45 – 55 | Exercice 5 | Annoncer « crayons posés » sur les preuves à 45 min, même à 7 risques |
| 55 – 60 | Exercice 6 | Chronométrer 2 min par personne |

**Coup de pouce à 25 min** si un stagiaire a moins de 4 risques : l'orienter vers 1.2 (Services), 2.1 (utilisateur) et 3.2 (dépôt), les plus rapides à prouver.

---

## 2. `RISQUES.md` de référence

Variables utilisées ci-dessous : `IP=$(hostname -I | awk '{print $1}')`.

| N° | Risque | Preuve (commande → extrait) | Vecteur | Référence | P | I | P×I | Prio. | Corrigé à l'atelier |
| :---: | :--- | :--- | :---: | :--- | :---: | :---: | :---: | :---: | :---: |
| 1 | PostgreSQL exposé sur toutes les interfaces du nœud (NodePort 30432) : essais de mots de passe depuis tout réseau qui atteint la machine | `kubectl get svc -A` → `campus-postgres NodePort … 5432:30432/TCP` ; `timeout 3 bash -c "</dev/tcp/$IP/30432" && echo OUVERT` → `OUVERT` | V3 | CIS K8s 5.3 « Network Policies and CNI » ; guide NSA/CISA, séparation réseau | 3 | 3 | 9 | P1 | 07, 09 |
| 2 | Actuator entièrement exposé à travers le frontend : la copie mémoire livre le mot de passe à un visiteur anonyme | `curl -s -o ~/atelier03/heap localhost:30080/actuator/heapdump` puis `strings ~/atelier03/heap \| grep -m1 campus_secure` → `campus_secure_password` | V7 | Hors CIS : OWASP Top 10 « Security Misconfiguration » | 3 | 3 | 9 | P1 | 07 |
| 3 | Mot de passe faible et en clair dans le dépôt (chart et manifest) | `grep -rn "password:" ~/formation/campus-app/campus-chart/values.yaml` → `password: campus_secure_password` | V7 | CIS K8s 5.4 « Secrets Management » (stockage externe) ; CIS Docker 4 (secrets hors du Dockerfile, par analogie) | 2 | 3 | 6 | P1 | 06, 10 |
| 4 | Aucune NetworkPolicy : un pod de n'importe quel namespace joint la base | `kubectl get networkpolicy -A` → `No resources found` ; `kubectl run test --rm -i --restart=Never --image=curlimages/curl:8.11.1 -- -sv -m 3 telnet://campus-postgres.campus:5432` → `Connected to campus-postgres.campus` | V3 | CIS K8s 5.3.2 « Ensure that all Namespaces have Network Policies defined » | 3 | 3 | 9 | P1 | 07, 09 |
| 5 | Images avec CVE critiques ou hautes, aucun scan avant déploiement | `jq -r '.Results[].Vulnerabilities[]?.Severity' ~/atelier03/regaieg_campus_backend-1.0.0.json \| sort \| uniq -c` → `… CRITICAL`, `… HIGH` | V6 | CIS Docker 4 « Ensure images are scanned and rebuilt to include security patches » | 3 | 3 | 9 | P1 | 04, 05, 12 |
| 6 | Groupe `docker` = root : lecture du kubeconfig administrateur sans `sudo` | `id` → `…(docker)` ; `docker run --rm -v /etc/rancher/k3s:/h alpine:3.21 grep -c client-key-data /h/k3s.yaml` → `1` | V2 | CIS Docker 1 « Ensure only trusted users are allowed to control Docker daemon » | 2 | 3 | 6 | P1 | 04, 14 |
| 7 | Namespace sans Pod Security Admission : un pod privilégié est accepté, donc root sur l'hôte | Voir §3, piste 2.5 → `pod/essai created (server dry run)` | V3 | CIS K8s 5.2.1 (mécanisme de contrôle actif) et 5.2.2 (conteneurs privilégiés) | 2 | 3 | 6 | P1 | 07, 08 |
| 8 | Backend exécuté en root, sans `securityContext` | `kubectl exec -n campus deploy/campus-backend -- id` → `uid=0(root)` | V2 | CIS K8s 5.2.7 (conteneurs root) et 5.7.3 ; CIS Docker 4.1 « Ensure that a user for the container has been created » | 2 | 3 | 6 | P1 | 04, 07 |
| 9 | Secrets non chiffrés : base64 dans l'API, en clair dans SQLite (donc dans les sauvegardes) | `sudo sh -c 'strings /var/lib/rancher/k3s/server/db/state.db*' \| grep -m1 campus_secure` → `campus_secure_password` | V7 | CIS K8s 1.2 (`--encryption-provider-config`) ; k3s `secrets-encryption` | 1 | 3 | 3 | P2 | 06 |
| 10 | Kubeconfig `system:masters` unique, copié sur le poste d'administration, irrévocable pendant un an | `kubectl config view --raw -o jsonpath='{.users[0].user.client-certificate-data}' \| base64 -d \| openssl x509 -noout -subject -enddate` → `O = system:masters, CN = system:admin` | V4 | CIS K8s 5.1.1 (usage de `cluster-admin`) et 3.1 (pas de certificat client pour les utilisateurs) | 2 | 3 | 6 | P1 | 06, 09 |
| 11 | Jeton du ServiceAccount `default` monté dans des pods qui n'en ont pas besoin | `kubectl exec -n campus deploy/campus-backend -- ls /var/run/secrets/kubernetes.io/serviceaccount` → `ca.crt namespace token` | V4 | CIS K8s 5.1.5 et 5.1.6 | 2 | 2 | 4 | P2 | 06 |
| 12 | Aucune limite de ressources : un pod compromis épuise le nœud (minage, déni de service) | `kubectl get pods -n campus -o custom-columns=NOM:.metadata.name,QOS:.status.qosClass` → `BestEffort` | V3 | CIS Docker 5 (mémoire et CPU limités) ; guide NSA/CISA | 2 | 2 | 4 | P2 | 07, 08 |
| 13 | Images désignées par tag mobile, tirées de Docker Hub public sans vérification d'origine | `kubectl get pods -n campus -o jsonpath='{range .items[*]}{.spec.containers[*].image}{"\n"}{end}'` → `regaieg/campus:backend-1.0.0` (pas de `@sha256:`) | V1, V5 | CIS Docker 4 « trusted base images », « Content trust » ; CIS K8s 5.5.1 (provenance des images) | 2 | 3 | 6 | P1 | 05, 08 |
| 14 | Ingress en HTTP seul : candidatures d'étudiants lisibles sur le réseau | `kubectl describe ingress campus -n campus` → aucune section `TLS:` ; `curl -sI http://localhost/` → `HTTP/1.1 200 OK` sans redirection | V7 | Hors CIS : ANSSI (TLS), RGPD art. 32 | 2 | 2 | 4 | P2 | 14 |
| 15 | Pas de journal d'audit de l'API server : une intrusion ne laisse pas de trace exploitable | `systemctl cat k3s \| grep -c audit` → `0` ; `sudo ls /etc/rancher/k3s/config.yaml` → `No such file or directory` | hors taxonomie (aggrave tous les autres) | CIS K8s 1.2 (`--audit-log-path`) et 3.2.1 (politique d'audit minimale) | 2 | 2 | 4 | P2 | 11 |
| 16 | API server (6443) et kubelet (10250) à l'écoute sur toutes les interfaces ; le certificat signe « k3s » | `sudo ss -tlnp \| grep -E "6443\|10250"` → `*:6443`, `*:10250` ; `openssl s_client -connect $IP:6443 </dev/null 2>/dev/null \| openssl x509 -noout -issuer` → `CN = k3s-server-ca@…` | V3 | CIS K8s 1.2 et 4.2 (accès anonyme) : **conformes** ; reste l'exposition | 2 | 2 | 4 | P2 | 06, 14 |

Un stagiaire peut noter différemment : accepter tout écart d'un point **s'il est argumenté**. Le n° 9 est noté P = 1 car il faut root sur l'hôte ; une sauvegarde mal protégée le fait passer à 2 (donc P1).

### Matrice de référence

| Impact ↓ / Probabilité → | P = 1 | P = 2 | P = 3 |
| :--- | :---: | :---: | :---: |
| **I = 3** | 9 | 3, 6, 7, 8, 10, 13 | **1, 2, 4, 5** |
| **I = 2** | | 11, 12, 14, 15, 16 | |
| **I = 1** | | | |

### Les trois premiers (proposition)

| Rang | N° | Pourquoi | Première mesure |
| :---: | :---: | :--- | :--- |
| 1 | 2 | Exploitable par un visiteur anonyme du site, sans outil ; donne le mot de passe | Exposer `health` seulement ; retirer `/actuator/` de Nginx |
| 2 | 1 | Avec le n° 2, la base est lisible de l'extérieur | Service en `ClusterIP` ; changer le mot de passe |
| 3 | 4 | Transforme **tout** pod compromis en accès à la base | NetworkPolicy *default deny*, puis ouvertures explicites |

Les n° 5, 6 ou 7 en troisième position sont tout aussi défendables. Faire remarquer que les n° 1 et 2 se corrigent en **cinq minutes** : priorité et effort sont deux axes distincts (repris à l'atelier 14).

### §6 : le point de vue du robot

1. Si le pare-feu est ouvert, dans l'ordre probable : le port 80 (Ingress) puis `/actuator/…`, chemin présent dans toutes les listes de balayage ; l'API server 6443, dont le certificat annonce k3s ; PostgreSQL sur 30432, trouvé par un balayage de tous les ports et reconnu à son protocole.
2. De quelques heures à quelques jours. Réponse attendue : « moins que notre cycle de mise à jour ».
3. Ce qui est visible et reconnaissable par une machine passe à P = 3.

---

## 3. Réponses par piste

**1.1** Sur toutes les interfaces : 22 (sshd), 6443 (k3s), 10250 (kubelet, dans k3s), et souvent 10256 (santé de kube-proxy). Sur `127.0.0.1` seulement : 6444, 10248, 10249, 10257, 10259…
**1.2** `campus-frontend` (30080), `campus-postgres` (30432), `traefik` (`LoadBalancer`, 80/443 par ServiceLB, plus deux NodePorts aléatoires que personne n'a demandés).
**1.3** Voir risque 2. `env` est masqué par défaut depuis Spring Boot 3 ; `heapdump`, `threaddump`, `mappings` et `configprops` répondent. `mappings` donne la carte complète de l'API. Le sommaire `/actuator` sans barre finale peut provoquer une redirection de Nginx, et `/actuator/` un 404 de Spring : interroger alors `campus-backend:8080/actuator` depuis un pod.
**1.4** Voir risque 14. Traefik écoute aussi sur 443, avec un certificat auto-signé par défaut, sans route pour le Campus.
**1.5** `curl -sk https://$IP:6443/version` et `curl -sk https://$IP:10250/pods` → `401 Unauthorized` : **bon point**, l'accès anonyme est refusé. Reste l'empreinte : le certificat de l'API server révèle `k3s`.

**2.1** frontend `uid=101`, backend `uid=0`. Pour postgres, `exec … id` répond `uid=0(root)` mais le serveur tourne sous `postgres` (`kubectl exec -n campus deploy/campus-postgres -- ps`) : l'image démarre en root puis abandonne ses droits. Aucun `securityContext` dans le manifest.
**2.2** ServiceAccount `default`, jeton monté. Droits actuels : découverte de l'API et « auto-examen » (`selfsubjectaccessreviews`…), donc presque rien.
**2.3** Voir risque 4.
**2.4** `BestEffort` : aucune réservation, évincé en premier, et aucun plafond.
**2.5** Accepté :

```bash
# Demande à l'API server de contrôler un pod privilégié, sans le créer
kubectl apply --dry-run=server -f - <<'EOF'
# VOLONTAIREMENT NON SÉCURISÉ — démonstration
apiVersion: v1
kind: Pod
metadata:
  name: essai
  namespace: campus
spec:
  containers:
    - name: essai
      image: alpine:3.21
      command: ["sleep", "60"]
      securityContext:
        privileged: true
EOF
```

**3.1** `kubectl get secret campus-postgres-secret -n campus -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d`
**3.2** `campus-depart.yaml` et `campus-chart/values.yaml` (et `docker-compose.local.yml` selon la recherche). Le mot de passe contient le nom de l'application et « password » : dans les premiers essais d'un dictionnaire ciblé.
**3.3** Variante précise :

```bash
# Lit la dernière version du Secret dans la base SQLite de k3s
sudo sqlite3 /var/lib/rancher/k3s/server/db/state.db "SELECT hex(value) FROM kine WHERE name='/registry/secrets/campus/campus-postgres-secret' ORDER BY id DESC LIMIT 1;" | xxd -r -p | strings
```

Sans `hex()`, la valeur binaire s'arrête au premier octet nul et n'affiche que `k8s`.
**3.4** `system:admin` / `system:masters`, un an.
**Total des endroits :** manifest, chart, Secret (API), SQLite, variable d'environnement, mémoire du backend, historique Git. Sept est une excellente réponse, quatre est suffisant.

**4.1** Compteurs variables. Commande pour choisir : `jq -r '.Results[].Vulnerabilities[]? | select(.Severity=="CRITICAL" and .FixedVersion!=null) | "\(.VulnerabilityID) \(.PkgName) \(.InstalledVersion) -> \(.FixedVersion)"' <rapport> | sort -u`. Le backend (Spring Boot 3.2.4, Tomcat embarqué) est le plus chargé ; dans `postgres:16-alpine`, beaucoup viennent de `gosu`, compilé avec une ancienne bibliothèque Go, et sont peu exploitables.
**4.2** Par tag, Docker Hub ; quiconque possède le compte `regaieg` ou un jeton de ce compte.
**4.3** Voir risque 6. `docker run -v` fonctionne **sans `sudo`** alors que `cat /etc/rancher/k3s/k3s.yaml` est refusé. (`kubectl` de k3s fonctionne, car `~/.kube/config` est une copie.)
**4.4** Nulle part : ni `audit-log-path`, ni `config.yaml`. `journalctl -u k3s` ne dit pas qui a lu quel Secret.

### « À vous de répondre »

* **Ex. 1.** (1) Oui, au registre, avec la probabilité **si la protection saute** ou en précisant « atténué par le groupe de sécurité ». Le pare-feu est une seule couche, et leur production n'a peut-être pas la même. (2) `MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE: "*"` dans le ConfigMap, plus le relais `/actuator/` de Nginx : confort de développement.
* **Ex. 2.** (1) Les droits s'ajoutent : le jour où quelqu'un lie un rôle au compte `default` « pour que ça marche », tous les pods en héritent sans bruit. (2) L'absence de NetworkPolicy (n° 4).
* **Ex. 3.** (1) Non : l'ancienne valeur reste dans l'historique Git et dans les copies, et PostgreSQL ne change pas son mot de passe tout seul. Il faut le **changer dans la base**, sortir le secret du dépôt, redéployer. (2) `state.db` (tous les Secrets), `server/tls/` (clés des autorités), `server/token`, `k3s.yaml` : de quoi prendre le cluster.
* **Ex. 4.** (1) Non. Regarder : le paquet est-il chargé, la fonction vulnérable appelée, le service joignable, un exploit public (catalogue KEV de la CISA, score EPSS) ? (2) Avec un tag fixe autre que `latest`, `imagePullPolicy` vaut `IfNotPresent` : l'image du cache sert encore, et la piégée arrive au prochain nœud, après un nettoyage du cache ou une réinstallation. Avec un digest : jamais.
* **Ex. 5.** (1) Visiteur → `/actuator/heapdump` → mot de passe → NodePort 30432 → données des étudiants (n° 2, 3, 1). Sans le NodePort : même chaîne par un pod (n° 4). (2) Fermer Actuator (n° 2). Ne pas s'en contenter : le mot de passe est aussi dans le dépôt.

---

## 4. Grille d'auto-évaluation (sur 20)

| Critère | Excellent | Suffisant | Points |
| :--- | :--- | :--- | :---: |
| Nombre de risques prouvés | 12 ou plus : 6 | 8 : 4 · (0,5 par risque en dessous) | /6 |
| Qualité des preuves | Toutes rejouables, extrait pertinent : 4 | Commandes présentes, extraits incomplets : 2 | /4 |
| Couverture des vecteurs | 6 ou 7 : 2 | 5 : 1 | /2 |
| Références | Section **et** intitulé corrects : 2 | Référentiel cité sans section : 1 | /2 |
| Priorisation | Notes argumentées, matrice remplie, enchaînements vus : 4 | Notes cohérentes : 2 | /4 |
| Point de vue du robot et restitution | §6 rempli, impact compris par un non-technicien : 2 | L'un des deux : 1 | /2 |

**Acquis** (objectif 1 du programme) à partir de **12 / 20**, avec au moins 8 risques prouvés. Retirer 2 points si une clé, un jeton ou un certificat a été recopié dans le livrable.

---

## 5. Pièges et dépannage

| Symptôme | Cause | Remède |
| :--- | :--- | :--- |
| « `ss` ne montre pas 30432, donc c'est fermé » | Les NodePorts sont des règles iptables | Tester la connexion ; c'est l'enseignement de la piste 1.2 |
| Aucun rapport dans `~/atelier03` | Trivy télécharge encore ses bases, ou limite de débit | `cat ~/atelier03/trivy.log` ; relancer ; sinon fournir un rapport préparé la veille |
| `heapdump` répond 502/504 ou fichier tronqué | Fichier volumineux à travers Nginx, machine chargée | Réessayer, ou appeler `campus-backend:8080` depuis un pod |
| `strings` ne trouve rien dans la copie mémoire | Fichier incomplet, ou page d'erreur | `ls -lh` et `file` sur le fichier (plusieurs dizaines de Mo attendus) |
| `kubectl run --rm` affiche une erreur à la fin | `curl` sort en délai dépassé (code 28) | Normal : lire la ligne `Connected` |
| Tout est noté P1 | Échelle mal comprise | Faire comparer deux risques : « lequel corrigez-vous si vous n'avez qu'une heure ? » |

**À préparer la veille :** trois rapports Trivy de secours, et un compte Docker Hub si les machines partagent la même adresse IP de sortie.

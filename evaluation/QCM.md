# QCM formatifs — Sécuriser Docker et Kubernetes (Dawan CYB102776-F)

Une seule bonne réponse par question. Comptez une minute par question, sans document, puis correction collective.

Entre crochets : module (M) et objectif (O) du programme.

---

## QCM du jour 1 : rappels, risques, images

**1.** [M1 · O1] Qu'est-ce qui sépare un conteneur de son hôte ?

- A. Un noyau dédié, comme pour une machine virtuelle
- B. Des mécanismes du noyau de l'hôte : namespaces, cgroups, capabilities, seccomp
- C. Un hyperviseur léger fourni par Docker

**2.** [M1 · O1] Un utilisateur sans `sudo` est ajouté au groupe `docker` du serveur. Conséquence ?

- A. Il peut lancer ses conteneurs, sans autre droit sur l'hôte
- B. Il ne peut agir que sur les conteneurs qu'il a créés
- C. Il peut obtenir les droits root sur l'hôte

**3.** [M1 · O1] `docker run -p 8081:80 web` sur un serveur public : où le port 8081 écoute-t-il ?

- A. Sur toutes les interfaces, même si ufw n'autorise pas ce port
- B. Sur `127.0.0.1` seulement
- C. Seulement sur les interfaces autorisées par ufw

**4.** [M1 · O1] Dans un manifest Kubernetes, un `Secret` est…

- A. chiffré avec la clé du cluster
- B. encodé en base64, donc lisible par qui peut le lire
- C. haché, donc impossible à retrouver

**5.** [M2 · O2] Un Dockerfile fait `COPY cle.txt .` puis, plus bas, `RUN rm cle.txt`. La clé est-elle dans l'image ?

- A. Oui : la couche du `COPY` la contient toujours
- B. Non : elle a été supprimée
- C. Seulement si l'image est publiée

**6.** [M2 · O2] Quel est le principal gain de sécurité d'un build multi-stage ?

- A. L'image est chiffrée
- B. Le conteneur ne peut plus tourner en root
- C. Les outils de construction ne sont pas dans l'image livrée

**7.** [M2 · O2] Que fait `--cap-drop ALL` ?

- A. Il interdit tout accès au réseau
- B. Il retire à root, dans le conteneur, ses pouvoirs particuliers sur le noyau
- C. Il rend le système de fichiers non modifiable

**8.** [M1 · O1] Pourquoi une base PostgreSQL publiée en `NodePort` est-elle un risque prioritaire ?

- A. Le port est ouvert sur chaque nœud et des robots balaient Internet en continu
- B. PostgreSQL ne fonctionne pas derrière un NodePort
- C. Les NodePorts désactivent le mot de passe

---

## QCM du jour 2 : registre, accès au cluster, réseau, admission

**1.** [M2 · O2] Pourquoi déployer par digest (`image@sha256:…`) plutôt que par tag ?

- A. Le téléchargement est plus rapide
- B. Un tag peut être déplacé vers une autre image, pas un digest
- C. Un digest garantit l'absence de CVE

**2.** [M2 · O3] Dans un pipeline, `trivy image app:1.0` affiche 12 failles critiques, mais l'étape est verte. Pourquoi ?

- A. Trivy ne bloque jamais un pipeline
- B. Les failles critiques sont ignorées par défaut
- C. Sans `--exit-code 1`, Trivy renvoie 0 quoi qu'il trouve

**3.** [M3 · O2] Que donne le fichier `/etc/rancher/k3s/k3s.yaml` à qui le copie ?

- A. Un accès administrateur complet au cluster
- B. Un accès en lecture seule
- C. Rien sans mot de passe supplémentaire

**4.** [M3 · O2] Un pod n'appelle jamais l'API Kubernetes. Que faire de son jeton de ServiceAccount ?

- A. Le renouveler chaque semaine
- B. Ne pas le monter : `automountServiceAccountToken: false`
- C. Lui donner `cluster-admin`, pour éviter les erreurs

**5.** [M3 · O2] Sur un k3s installé par défaut, où les Secrets sont-ils lisibles en clair sur le nœud ?

- A. Nulle part : k3s les chiffre toujours
- B. Dans les images des pods
- C. Dans le datastore (SQLite ou etcd), tant que `secrets-encryption` n'est pas activé

**6.** [M3 · O2] Dans un namespace en `enforce: restricted`, `kubectl apply` d'un Deployment non conforme réussit, mais aucun pod n'apparaît. Pourquoi ?

- A. PSA contrôle les pods : le Deployment est accepté, ses pods sont refusés
- B. L'image est introuvable
- C. PSA attend une approbation manuelle

**7.** [M3 · O4] Après un default-deny en entrée et en sortie, le backend ne trouve plus sa base par son nom. Quelle ouverture manque en premier ?

- A. L'Ingress Traefik
- B. La sortie vers le DNS du cluster (port 53)
- C. Un Service de type LoadBalancer

**8.** [M3 · O2] Dans une règle `from:`, `namespaceSelector` et `podSelector` sont dans **deux** éléments de liste séparés (deux tirets). Cela signifie…

- A. l'un ET l'autre doivent correspondre
- B. la règle est invalide
- C. l'un OU l'autre suffit

---

## QCM final : pipelines, détection, amélioration continue

**1.** [M4 · O3] À quoi sert de scanner un manifest avant de le déployer ?

- A. À trouver les CVE de l'image
- B. À repérer une mauvaise configuration avant qu'elle n'atteigne le cluster
- C. À accélérer le déploiement

**2.** [M4 · O3] Un mot de passe a été poussé dans Git, puis retiré au commit suivant. Que faire ?

- A. Le changer : il reste dans l'historique
- B. Rien : il n'est plus dans le fichier
- C. Passer le dépôt en privé suffit

**3.** [M4 · O3] Quel est l'intérêt d'un runner auto-hébergé pour déployer sur k3s ?

- A. Il est sans risque pour la machine qui l'héberge
- B. Il rend les scans inutiles
- C. Il atteint le cluster sans exposer l'API Kubernetes à Internet

**4.** [M4 · O3] Quels droits donner au compte qui déploie depuis le pipeline ?

- A. `cluster-admin`, pour ne pas être bloqué
- B. Un Role limité à son namespace, sans lecture des Secrets
- C. Ceux du développeur qui a lancé le pipeline

**5.** [M4 · O4] Vous voulez savoir **qui** a lu un Secret hier soir par l'API. Où regarder ?

- A. Dans les audit logs de l'API server
- B. Dans les logs du pod
- C. Dans les métriques Prometheus

**6.** [M4 · O4] Quel outil détecte l'ouverture d'un shell dans un conteneur en production ?

- A. Trivy
- B. Checkov
- C. Falco

**7.** [M4 · O4] Pourquoi centraliser les logs de sécurité hors du nœud ?

- A. Pour réduire leur taille
- B. Parce qu'un attaquant root sur le nœud peut effacer le fichier local
- C. Parce que Kubernetes l'impose

**8.** [M5 · O4] Une image avait zéro CVE critique au build. Trois semaines plus tard, elle en a deux, sans avoir changé. Pourquoi ?

- A. L'image a été modifiée dans le registre
- B. Le premier scan était faux
- C. De nouvelles failles ont été publiées depuis

**9.** [M5 · O2] Dans quel ordre mettre à jour un cluster k3s à plusieurs nœuds ?

- A. Les serveurs d'abord, puis les agents, une version mineure à la fois
- B. Les agents d'abord, puis les serveurs
- C. Tous en même temps, directement vers la dernière version

**10.** [M5 · O4] Quelle action a sa place dans la vague « J+7 » d'un plan de durcissement ?

- A. Réécrire toute l'architecture réseau
- B. Fermer les NodePorts inutiles et supprimer les bindings `cluster-admin` oubliés
- C. Migrer vers un autre orchestrateur

**11.** [M5 · O4] À quoi reconnaît-on une bonne action de plan de durcissement ?

- A. Elle a un responsable, une échéance et une preuve vérifiable
- B. Elle utilise l'outil le plus récent
- C. Elle traite tous les risques à la fois

**12.** [M5 · O4] Un attaquant a pris le contrôle d'un pod du frontend. Quelle mesure limite le plus son **déplacement** vers la base ?

- A. Un tag d'image précis
- B. Un certificat TLS sur l'Ingress
- C. Des NetworkPolicies en refus par défaut

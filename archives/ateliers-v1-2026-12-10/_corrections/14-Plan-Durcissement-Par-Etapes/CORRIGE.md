# Corrigé — Atelier 14 : Construire un plan de durcissement par étapes

> **Confidentiel formateur.** Le plan de référence (§3) ne se distribue pas pendant l'atelier : il sert à relancer un stagiaire bloqué et à évaluer. Il repose sur des **hypothèses** sur leur environnement, pas sur des faits.

---

## 1. Conduite de l'atelier (60 min)

| Temps | Séquence | À surveiller |
| :---: | :--- | :--- |
| 0 – 4 | Étape 0 | Pendant le démarrage du Campus, faire ouvrir `RISQUES.md` |
| 4 – 12 | Exercice 1 | Insister sur la lecture du script : le réflexe compte plus que le score |
| 12 – 36 | Exercice 2 | Passer voir chaque plan à **20 min** : s'il n'y a pas encore une action complète, en rédiger une ensemble |
| 36 – 49 | Exercice 3 | Annoncer l'annexe à 42 min à ceux qui n'ont pas fini A |
| 49 – 60 | Exercice 4 | Chronométrer 4 min par personne. Garder la minute de copie des livrables |

**En retard à 36 min :** exercice 3 réduit à A et B (2 min avec l'annexe), mesure d'arrivée, puis restitution. **Ne jamais sacrifier la restitution ni la copie des livrables.**
**En avance :** quick win D.

Le plan porte sur leur vraie production : ne pas exiger de détails qu'ils ne souhaitent pas écrire, et ne conserver aucune copie sans leur accord.

---

## 2. Réponses attendues

### Exercice 1

1. Dans « Risques acceptés » : Falco doit être privilégié pour observer le noyau ; contreparties (namespace dédié, image épinglée, accès restreint au namespace) ; nom du décideur ; date de réexamen. L'exclure du calcul avec `NS_EXCLUS` est acceptable **si** c'est écrit dans le plan.
2. Au choix : mot de passe faible et présent dans le dépôt ; Actuator ouvert à travers Nginx (`/actuator/heapdump`) ; CVE des images ; Ingress en HTTP ; kubeconfig administrateur partagé (c'est un certificat `system:masters`, invisible dans les liaisons) ; droits du pipeline ; absence de sauvegarde. Conclusion attendue : 11 / 11 ne veut pas dire « sécurisé ».
3. Non root, limites et digests demandent de reconstruire ou d'essayer **chaque** image. Le faire en une semaine, c'est provoquer une panne, puis perdre la confiance de l'équipe et l'envie de continuer.

### Exercice 2

1. Le plus souvent le **délai de correction** : « une faille critique publiée lundi est corrigée chez nous vendredi ».
2. Réponse ouverte. Bonne justification : ferme une exposition joignable depuis Internet, ou rend possible tout le reste (sauvegarde restaurable).
3. Attendu : un suppléant par action de la vague 1, plan et manifests dans un dépôt partagé. Si un accès n'est détenu que par une seule personne, c'est un risque à ajouter au plan.

### Exercice 3

1. **A** : un outil du bureau (pgAdmin) se connecte peut-être par le NodePort ; le remplacer par `kubectl port-forward`. **B** : `baseline` refuse `hostPath`, `hostNetwork` et les conteneurs privilégiés (agents de supervision, sauvegardes) ; commencer par `warn` et `audit` en production. **C** : une application qui interroge l'API (Spring Cloud Kubernetes, opérateurs) perd son accès ; lui donner un compte dédié.
2. Un `kubectl apply` de l'ancien manifest remet les Services en `NodePort`, car `spec.type` y figure. Le label PSA et le réglage du compte `default` n'y figurent pas : ils survivent à un `apply`, mais pas à la recréation du namespace. Il faut les écrire dans le chart Helm ou les manifests versionnés dans Bitbucket ; le pipeline devient alors la seule voie de modification.

---

## 3. Plan de durcissement de référence (équipe k3s + Bitbucket)

Hypothèses : un cluster k3s de production (un serveur, quelques agents), deux responsables (**A** et **B**), livraison par Bitbucket Pipelines, quelques serveurs Docker hors cluster.

### Risques retenus

| N° | Risque | Concerne | P×I | Traité par |
| :---: | :--- | :--- | :---: | :---: |
| R1 | API server, base ou interface d'administration joignables depuis Internet | k3s, serveurs Docker | 9 | 1.1, 1.2 |
| R2 | Réseau plat : un pod compromis atteint tout | k3s | 9 | 2.2 |
| R3 | Images avec CVE critiques, jamais rescannées | Bitbucket, k3s | 9 | 2.4, 3.2 |
| R4 | Kubeconfig administrateur unique et partagé, aussi utilisé par le pipeline | k3s, Bitbucket | 6 | 2.3 |
| R5 | Pods en root ou privilégiés acceptés | k3s | 6 | 1.4, 2.1, 3.1 |
| R6 | Cluster ou serveur perdu (panne, rançongiciel) sans restauration possible | tous | 6 | 1.3 |
| R7 | Intrusion invisible : ni audit log, ni détection | k3s | 4 | 1.5, 2.5 |
| R8 | k3s et Docker en retard de versions | k3s, serveurs Docker | 6 | 3.3 |

### Vague 1 : quick wins (J+7)

| N° | Action | Risque | Module | Effort | Impact | Qui | Critère de vérification |
| :---: | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| 1.1 | Fermer 6443, 10250, 2375 et SSH à Internet (pare-feu : adresse du bureau ou VPN) | R1 | 1 | S | 3 | A | depuis un partage de connexion mobile, `nc -zv -w 3 <serveur> 6443` échoue |
| 1.2 | Passer les bases et outils internes en `ClusterIP` ; accès par `kubectl port-forward` | R1 | 3 | S | 3 | B | `kubectl get svc -A` : aucun `NodePort` non justifié |
| 1.3 | Sauvegarder le datastore, le `token` et les clés vers un stockage externe chiffré, et restaurer une fois sur une VM | R6 | 5 | S | 3 | A | sur la VM restaurée, `kubectl get nodes,deploy -A` affiche les objets attendus |
| 1.4 | Poser `warn=restricted` et `audit=restricted` sur tous les namespaces applicatifs, sans rien bloquer | R5 | 3 | S | 2 | B | `kubectl get ns -L pod-security.kubernetes.io/warn` : colonne remplie |
| 1.5 | Activer le chiffrement des Secrets et l'audit log de k3s (**après** 1.3) | R7 | 3, 4 | S | 2 | A | `sudo k3s secrets-encrypt status` → `Enabled` ; `audit.log` grossit |

### Vague 2 : socle (J+30)

| N° | Action | Risque | Module | Effort | Qui | Critère de vérification | Dépend de |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| 2.1 | PSA `enforce=baseline` partout ; `restricted` sur le namespace le plus exposé | R5 | 3 | M | B | un pod privilégié est refusé (`--dry-run=server`) | 1.4 |
| 2.2 | Default-deny et flux autorisés, un namespace à la fois | R2 | 3 | M | B | un pod intrus ne joint plus la base ; le site répond | essai sur le lab |
| 2.3 | Un accès nominatif par personne ; un ServiceAccount limité à son namespace pour le pipeline ; renouveler l'ancien kubeconfig et le ranger hors ligne | R4 | 3, 4 | M | A | avec l'identité du pipeline, `kubectl auth can-i list secrets -A` → `no` | 1.5 |
| 2.4 | Barrière dans `bitbucket-pipelines.yml` : secrets, manifests, image Trivy ; bloquante sur CRITICAL corrigeable | R3 | 2, 4 | M | B | une branche d'essai avec une image vulnérable échoue | politique d'analyse |
| 2.5 | Falco et alertes routées vers le canal de l'équipe | R7 | 4 | M | A | un shell ouvert dans un pod d'essai déclenche une alerte en moins d'une minute | |
| 2.6 | `daemon.json` durci et revue du groupe `docker` sur les serveurs Docker | R5 | 2 | S | A | `docker-bench-security` : 2.14 et 2.15 en `PASS` | |

### Vague 3 : généralisation (J+90)

| N° | Action | Risque | Module | Effort | Qui | Critère de vérification | Dépend de |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| 3.1 | Toutes les images maison non root, limites posées ; Gatekeeper en mode refus (tag, limites, registre autorisé) | R5 | 2, 3 | L | B | 100 % de pods garantis non root, hors exceptions écrites | 2.1 |
| 3.2 | Déploiement par digest depuis un registre privé ; rescan planifié des images en production | R3 | 2, 5 | M | B | contrôle n° 5 de `etat-securite.sh` à `✔` | 2.4 |
| 3.3 | Ramener k3s à une version maintenue, **une mineure à la fois**, puis un correctif par mois | R8 | 5 | L | A | `kubectl get nodes` : branche maintenue | 1.3 |
| 3.4 | `CronJob` d'audit nocturne relié aux alertes ; exercice de réponse à incident de deux heures | R7 | 5 | M | A + B | une liaison `cluster-admin` d'essai est signalée le lendemain | 2.5 |

**Action la plus risquée :** 2.2. Ce qui casse : un flux oublié (DNS, envoi de courriel, API externe). Comment le voir : erreurs `timeout` dans les journaux, sonde du site. Retour arrière : `kubectl delete networkpolicy default-deny -n <namespace>`, en moins d'une minute.

**Risque accepté :** Falco privilégié, dans un namespace dédié ; réexamen dans six mois.

### Indicateurs

| Indicateur | Départ (exemple) | J+30 | J+90 |
| :--- | :---: | :---: | :---: |
| Pods garantis non root | 10 % | 40 % | 100 % hors exceptions |
| Namespaces en default-deny | 0 % | 50 % | 100 % |
| Liaisons `cluster-admin` hors système | 3 | 1 | 1 (compte de secours) |
| CVE critiques corrigeables ouvertes | à mesurer | 0 sur les services exposés | 0 |
| Délai de correction d'une critique | inconnu | 14 jours | 7 jours, 48 h si exploitée |

### Rituels

| Rituel | Fréquence | Durée | Contenu | Trace |
| :--- | :--- | :---: | :--- | :--- |
| Veille CVE | hebdomadaire | 15 min | k3s, Traefik, images de base, alertes CERT-FR | ticket si concerné |
| Audit mensuel | 1er mardi | 45 min | `etat-securite.sh`, kube-bench, `trivy k8s` ; correctif k3s | rapport daté à côté du précédent |
| Revue trimestrielle | trimestre | 2 h | accès et RBAC, exceptions échues, montée de mineure, restauration d'essai | plan mis à jour |

---

## 4. Évaluer les plans

La grille de l'énoncé (14 critères) sert à l'auto-évaluation. Pour l'attestation, regarder surtout :

| Objectif du programme | Acquis si… |
| :--- | :--- |
| 1. Comprendre les risques | les risques sont propres à **leur** environnement et classés avec un argument |
| 2. Bonnes pratiques images, registres, nœuds, clusters | les actions sont précises, dans un ordre qui se tient |
| 3. Contrôles dans la CI/CD | une barrière Bitbucket au moins, avec sa condition de blocage |
| 4. Superviser et limiter l'impact | une action de détection, une de cloisonnement, des indicateurs et des rituels datés |

Défauts fréquents, et la question qui débloque :

| Défaut | Question à poser |
| :--- | :--- |
| Dix actions en vague 1 | « Laquelle tombera si vous êtes malade mercredi ? » |
| « Améliorer la sécurité du cluster » | « Quelle commande taperai-je pour le vérifier ? » |
| Tout porte sur k3s | « Qui peut pousser sur la branche de production ? » |
| `enforce=restricted` à J+7 | « Combien de vos images tournent en root aujourd'hui ? » |
| Aucune sauvegarde | « Le serveur est chiffré cette nuit : que faites-vous à 9 h ? » |

---

## 5. Quick wins : solution et pièges

Les commandes sont dans l'annexe de l'énoncé. Scores attendus quand seul le Campus est jugé : **2 / 11** au départ sur un cluster neuf, **5 / 11** après A, B et C, **6 / 11** avec D. Ajouter 1 pour le chiffrement des Secrets et 1 pour l'audit log s'ils sont déjà actifs (ateliers 06 et 11).

| Symptôme | Cause | Solution |
| :--- | :--- | :--- |
| `port 30080` ne répond plus après A | voulu : l'accès passe par l'Ingress | `curl http://localhost/` ; depuis le PC, tunnel `ssh -L 8080:localhost:80 lab` |
| Erreurs du backend après C | postgres redémarré **après** le backend : tables absentes | `kubectl rollout restart deployment/campus-backend -n campus` |
| Le contrôle 3 reste à `✘` | pods non recréés, ou autre namespace (Falco et Loki ont besoin de leur jeton) | lire les lignes de détail |
| Avertissements `would violate PodSecurity "restricted"` | mode `warn` : normal, le pod est créé | en faire une action de la vague 2 |
| 9 et 10 « non vérifiable » sur le lab | journal purgé, ou `sudo` qui demande un mot de passe | `sudo systemctl restart k3s`, relancer |
| D appliqué, le site répond `502` ou `504` | flux manquant, ou NodePort non remplacé par l'Ingress | `kubectl describe networkpolicy -n campus` |

## 6. À vérifier avant la session

* `etat-securite.sh` : syntaxe vérifiée (`bash -n`) et résultats contrôlés sur des **données simulées** (Campus de départ, puis une variante partiellement durcie). Les contrôles 9 et 10, qui lisent le journal de k3s, n'ont **pas** pu être essayés.
* Les quick wins et `netpol-campus.yaml` n'ont **pas** été appliqués sur un vrai cluster : faire un passage complet sur une VM `lab`.
* Décider si Falco et Loki (atelier 11) restent en place : ils consomment de la mémoire et modifient le score.

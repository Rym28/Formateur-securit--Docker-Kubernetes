# Corrigé — Atelier 02 : Rappels Kubernetes sur k3s

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

Exercices repris des ateliers Kubernetes de la formatrice (`C:\Traning\kubernetes\kubernetes-main` : premier Pod, Deployment et rollout, Service ClusterIP avec Pod `debug`, Secret), avec un regard sécurité. Le Campus n'est pas déployé ici : l'Atelier 03 le déploie dans son étape 0.

## Timing (50 min, en alternance avec le cours)

| Partie | Durée | Slides du cours juste avant |
| :--- | :---: | :--- |
| Étape 0 | 3 | plan, pourquoi orchestrer, architecture, k3s, objets, Pas 1 |
| Ex. 1 premier Pod, erreur d'image | 10 | Pas 2 à 4 |
| Ex. 2 Deployments, scale, retour arrière | 17 | YAML, Pas 5 à 8, DaemonSet |
| Ex. 3 Service et DNS | 10 | labels, Pas 9 |
| Ex. 4 NodePort | 10 | Pas 10, Ingress, réseau |

## Trous à compléter

Ne donnez la solution qu'après avoir fait relire la slide. Les fichiers complets sont dans `solutions/`.

| Exercice | Attendu | Slide |
| :--- | :--- | :--- |
| 1 | `kubectl apply -n campus-dev -f 1-pod-frontend-test.yaml` | Pas 5 (impératif ou déclaratif) |
| 1 | `kubectl describe pod frontend-typo -n campus-dev \| grep Failed` | Pas 4 (get, describe, logs) |
| 2 | `3-backend.yaml` : `replicas: 2`, `maxUnavailable: 0`, `app: campus-backend` | Pas 6 et 7 |
| 2 | `kubectl scale deployment campus-backend -n campus-dev --replicas=3` | Pas 7 |
| 2 | `kubectl rollout undo deployment/campus-backend -n campus-dev` | Pas 7 |
| 3 | `4-service-backend.yaml` : `app: campus-backend`, `targetPort: 8080` | Pas 9 |
| 3 | `kubectl get endpoints campus-backend -n campus-dev` | Pas 9 |
| 3 | `curl -s campus-backend:8080/api/dashboard` | Pas 9 |
| 4 | `5-frontend.yaml` : `type: NodePort`, `nodePort: 30088` | Pas 10 |
| 4 c) | `ssh -N -L 8080:localhost:30088 lab` (PC), puis <http://localhost:8080> | Pas 10 |

Erreurs fréquentes : `app:` du selector différent du template (`selector does not match template labels`) ; `targetPort: 80` (endpoints présents mais `curl` refusé) ; `nodePort` hors de 30000-32767 (`provided port is not in the valid range`).

## Réponses

**Exercice 1**
1. `logs` lit ce que l'application a écrit : le conteneur n'a jamais démarré, il n'y a rien. `kubectl describe pod`, section Events, donne la cause.
2. L'utilisateur défini par l'image (`USER`), souvent root. Rien dans le Pod ne l'interdit : c'est le rôle de `securityContext` (`runAsNonRoot`) et de Pod Security Admission (Atelier 07).

**Exercice 2**
1. `kubectl rollout undo deployment/<nom>` (ou `kubectl set image` vers la version saine).
2. Un Pod seul n'a pas de contrôleur. Un Pod de Deployment appartient à un ReplicaSet, qui recrée toute copie manquante.

**Exercice 3**
1. Par défaut, le réseau d'un cluster est **plat et ouvert** : tout pod joint tout Service. Une **NetworkPolicy** (deny par défaut + autorisations) l'en empêche.

**Exercice 4**
1. Un Ingress (Traefik sur k3s) en HTTPS, devant des Services ClusterIP : un seul point d'entrée, filtré.
2. La base serait joignable sur toutes les adresses du nœud : seul le pare-feu la protégerait. Une base reste en ClusterIP, joignable des seuls Pods autorisés.
3. Question ouverte. Bonnes réponses : VPN, bastion ou tunnel SSH, proxy avec authentification forte. À relever : tout port d'administration ouvert « temporairement ». Réutilisable à l'Atelier 14.

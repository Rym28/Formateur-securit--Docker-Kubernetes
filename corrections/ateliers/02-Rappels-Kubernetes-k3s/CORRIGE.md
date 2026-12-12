# Corrigé — Atelier 02 : Rappels Kubernetes sur k3s

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

Exercices repris des ateliers Kubernetes de la formatrice (`C:\Traning\kubernetes\kubernetes-main` : premier Pod, Deployment et rollout, Service ClusterIP avec Pod `debug`, Secret), avec un regard sécurité. Le Campus n'est pas déployé ici : l'Atelier 03 le déploie dans son étape 0.

## Timing (65 min)

| Partie | Durée |
| :--- | :---: |
| Étape 0 | 2 |
| Ex. 1 premier Pod | 10 |
| Ex. 2 Deployment et rollout | 20 |
| Ex. 3 Service | 15 |
| Ex. 4 Secret | 10 |
| Questions, marge | 8 |

## Réponses

**Exercice 1**
1. L'utilisateur défini par l'image (`USER`), souvent root. Rien dans le Pod ne l'interdit : c'est le rôle de `securityContext` (`runAsNonRoot`) et de Pod Security Admission (Atelier 07).

**Exercice 2**
1. `kubectl rollout undo deployment/<nom>` (ou `kubectl set image` vers la version saine).
2. Un Pod seul n'a pas de contrôleur. Un Pod de Deployment appartient à un ReplicaSet, qui recrée toute copie manquante.

**Exercice 3**
1. Par défaut, le réseau d'un cluster est **plat et ouvert** : tout pod joint tout Service. Une **NetworkPolicy** (deny par défaut + autorisations) l'en empêche.

**Exercice 4**
1. Tout compte qui a `get`/`list` sur `secrets` dans le namespace (ou un ClusterRole qui le donne), et tout compte qui peut créer un Pod montant ce Secret. Voir RBAC, Atelier 06.
2. Non : base64 se décode en une commande. Il faut un outil de chiffrement (Sealed Secrets, SOPS, External Secrets) ou ne pas versionner le Secret.

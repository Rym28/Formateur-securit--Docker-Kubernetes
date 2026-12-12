# Corrigé — Atelier 03 : Analyser une architecture et lister ses risques

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (45 min)

Étape 0 : 3 · Ex. 1 : 10 · Ex. 2 : 12 · Ex. 3 : 10 · Ex. 4 : 10 (dont 2 min de restitution à deux).

## Trous à compléter

Ne donnez la solution qu'après avoir fait relire le cours (rappels Linux et réseau, ConfigMaps et Secrets, architecture Docker).

| Exercice | Attendu |
| :--- | :--- |
| 1 | `kubectl get svc -A` (ou `services`) |
| 1 | `curl -sk https://localhost:6443/version` |
| 2 | `kubectl exec -n campus deploy/campus-backend -- id` |
| 2 | `kubectl get networkpolicy -A` (ou `netpol`) |
| 3 | `echo … \| base64 -d` (ou `--decode`) |
| 3 | `getent group docker` |
| 2 c) | `pod-espion.yaml` : `kind: Pod`, `namespace: campus` (fichier complet dans `solutions/`) |

## Preuves attendues par exercice

| Exercice | Commande | Ce que le stagiaire doit relever |
| :--- | :--- | :--- |
| 1 | `sudo ss -tlnp` | `6443` (API) et `10250` (kubelet) sur `*` / `0.0.0.0` |
| 1 | `kubectl get svc -A` | `campus-postgres` en `NodePort 5432:30432/TCP`, frontend en `NodePort 30080` |
| 2 | `… -- id` | `uid=0(root)` |
| 2 | `… -- ls …/serviceaccount/` | `ca.crt  namespace  token` |
| 2 | `… -- touch /app-modifiee` | aucune erreur : système de fichiers modifiable |
| 2 | `… -o yaml \| grep resources` | `resources: {}` |
| 2 | `nc -zv … 5432` / `get networkpolicy -A` | `open` / `No resources found` |
| 3 | Secret, `echo … \| base64 -d`, `env`, `values.yaml` | `campus_secure_password` partout |
| 3 | `kubectl get deploy -n campus -o wide` | images par tag, aucun digest |
| 3 | `grep "^Total" …/scan-backend.txt` | plusieurs failles HIGH et CRITICAL |
| 3 | `getent group docker` | les comptes membres = root sur l'hôte |

Si `scan-backend.txt` est vide à l'exercice 3 : le scan tourne encore (première base Trivy à télécharger) ; faire relancer le `grep` une minute plus tard.

## Registre attendu (au moins 8 risques)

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

## Réponses

1. Ouverte : relever ce qui existe chez eux (NodePort de base, kubeconfig partagé…).
2. Ouverte : rappeler que l'exploitation suit la publication en heures ou jours ; viser 7 jours pour une CRITICAL exposée.

## Grille rapide

8 risques prouvés, notés et classés : acquis. Moins de 6 ou sans preuve : à reprendre en restitution.

## Référentiels attendus (exercice 4, étape 4)

| Risque typique | Référentiel |
| :--- | :--- |
| backend en root, pas de `securityContext` | CIS Docker 4.1 ; CIS Kubernetes 5.2.x (PSA) ; NSA/CISA « pods non root » |
| PostgreSQL en NodePort, aucun cloisonnement | CIS Kubernetes 5.3.2 (NetworkPolicies) ; EKS Best Practices « network security » |
| jeton de ServiceAccount monté, binding trop large | CIS Kubernetes 5.1.5 / 5.1.6 ; NSA/CISA « RBAC moindre privilège » |
| Secrets en clair dans la base | CIS Kubernetes 1.2.x (chiffrement au repos) ; AKS baseline « secrets dans Key Vault » |
| images non analysées, tag mutable | CIS Docker 4.x ; GKE hardening « Binary Authorization » |

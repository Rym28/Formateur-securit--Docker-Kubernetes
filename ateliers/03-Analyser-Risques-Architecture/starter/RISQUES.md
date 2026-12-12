# Analyse des risques : Campus Summer Portal (Université Horizon)

> Livrable de l'atelier 03 (fil rouge du Module 1). Il sera repris à l'atelier 14 pour construire le plan de durcissement.

| Champ | Valeur |
| :--- | :--- |
| Auditeur | `<prénom>` |
| Date | `<AAAA-MM-JJ>` |
| Périmètre | machine `lab` (Docker, k3s), namespace `campus` |

## 1. Échelles

| Note | Probabilité (P) : l'attaque est… | Impact (I) : si elle réussit… |
| :---: | :--- | :--- |
| 1 | difficile (accès interne et compétence rare) | gêne limitée |
| 2 | possible (demande un premier accès) | fuite ou panne d'un composant |
| 3 | facile (automatisable, depuis Internet ou un pod) | fuite des données, prise de contrôle |

**Criticité = P × I.** **P1** (6 à 9) : cette semaine. **P2** (3 ou 4) : ce trimestre. **P3** (1 ou 2) : à surveiller.

Vecteurs : **V1** images · **V2** permissions excessives · **V3** isolation et réseau · **V4** RBAC · **V5** registres · **V6** chaîne d'approvisionnement · **V7** secrets.

## 2. Registre des risques (8 au moins)

| N° | Risque : ce qui est mal réglé, et ce qu'un attaquant en fait | Preuve (commande → extrait) | Vecteur | P | I | P×I | Priorité |
| :---: | :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| 0 (exemple) | PostgreSQL est publié sur un NodePort : joignable par le réseau, avec un mot de passe faible | `kubectl get svc -n campus` → `5432:30432/TCP` | V3 | 3 | 3 | 9 | P1 |
| 1 | | | | | | | |
| 2 | | | | | | | |
| 3 | | | | | | | |
| 4 | | | | | | | |
| 5 | | | | | | | |
| 6 | | | | | | | |
| 7 | | | | | | | |
| 8 | | | | | | | |

## 3. Les trois risques à traiter en premier

| Rang | N° | Pourquoi d'abord | Première mesure (une phrase) | Référentiel (ex. CIS Docker 4.1) |
| :---: | :---: | :--- | :--- | :--- |
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |

## 4. Face à un robot d'attaque piloté par IA

1. Ce qu'un scanner automatique trouverait en premier sur ce Campus : …
2. Ce que cela change à vos priorités : …

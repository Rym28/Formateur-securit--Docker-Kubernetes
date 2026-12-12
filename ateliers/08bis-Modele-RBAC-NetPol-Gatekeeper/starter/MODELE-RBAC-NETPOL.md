# Modèle RBAC et réseau — cluster partagé de l'Université Horizon

> Livrable de l'atelier 08 (fil rouge du Module 3). Les fichiers YAML du modèle sont fournis : votre travail est de les **lire**, de remplir ces matrices, de **justifier** chaque choix, puis de dire ce que vous changeriez pour **votre** cluster.

| Auteur | Date | Version | Prochaine revue |
| :--- | :--- | :--- | :--- |
| … | … | 1.0 | … |

## 1. Principes retenus

1. Aucun droit par défaut : une identité sans ligne dans la matrice ne peut rien faire.
2. …
3. …

## 2. Matrice RBAC : qui fait quoi, où

Verbes : **L** lecture (get, list, watch) · **M** mise à jour (patch, update) · **T** tout · **—** rien.

| Persona (ServiceAccount) | `campus-recette` | `campus-prod` | `monitoring` | Objets de cluster | Secrets ? | `exec` ? |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| *Exemple : stagiaire (aucun compte)* | *L* | *—* | *—* | *—* | *non* | *non* |
| Développeur (`personas/developpeur`) | | | | | | |
| Astreinte (`personas/astreinte`) | — | | | | | |
| Runner Bitbucket de recette | | | — | — | | |
| Runner Bitbucket de production | | | — | — | | |
| Auditeur (`personas/auditeur`) | | | | | | |
| Prometheus (`monitoring/prometheus`) | | | — | — | | |

| Persona | Rôle utilisé (prédéfini ou écrit) | Type de liaison (RoleBinding ou ClusterRoleBinding) |
| :--- | :--- | :--- |
| Développeur | | |
| Astreinte | | |
| Runners | | |
| Auditeur | | |
| Prometheus | | |

## 3. Matrice des flux réseau

Tout flux absent de ce tableau est **refusé**.

| N° | De | Vers | Port | Autorisé ? | Pourquoi |
| :---: | :--- | :--- | :---: | :---: | :--- |
| *0* | *tous les pods* | *CoreDNS (`kube-system`)* | *53 UDP/TCP* | *oui* | *sans DNS, aucun nom de service ne répond* |
| 1 | Traefik (`kube-system`) | frontend | | | |
| 2 | frontend | backend | | | |
| 3 | backend | postgres | | | |
| 4 | prometheus (`monitoring`) | backend | | | |
| 5 | frontend | postgres | | | |
| 6 | recette | production (et l'inverse) | | | |

## 4. Profil Pod Security Admission par namespace

| Namespace | `enforce` | `warn` / `audit` | Justification |
| :--- | :--- | :--- | :--- |
| `campus-prod` | | | |
| `campus-recette` | | | |
| `monitoring` | | | |

## 5. Choix et justifications

* **Choix le plus discutable**, et pourquoi nous l'assumons : …
* **Risque qui reste** malgré le modèle, et contrôle qui le compense : …

## 6. Vérification

* Score de `verifier-modele.sh` : … / 14, le …
* Contrôle en échec et action prévue : …

## 7. Transposition à notre production

* Les trois premières choses que nous appliquerons sur notre cluster : …

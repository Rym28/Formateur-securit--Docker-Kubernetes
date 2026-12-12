# Politique d'analyse des images de conteneurs

> Écrivez-la pour **votre** équipe : vous la remporterez. Une règle qu'on ne peut pas vérifier n'est pas une règle.

| | |
| :--- | :--- |
| **Périmètre** | ??? (applications, clusters, registres) |
| **Responsable** | ??? (une fonction, pas un outil) |
| **Date et prochaine révision** | ??? |

## 1. Images de base autorisées

| Usage | Image autorisée (tag précis) | Qui la met à jour, à quelle fréquence |
| :--- | :--- | :--- |
| Construction | ??? | ??? |
| Exécution | ??? | ??? |

Images interdites : ??? (exemple : tag `latest`, image d'un compte inconnu)

## 2. Règles du Dockerfile (non négociables)

* …
* Contrôle automatique : ???

## 3. Quand analyser

| Moment | Outil et commande | Bloquant ? |
| :--- | :--- | :---: |
| Avant la construction (Dockerfile) | ??? | ??? |
| Après la construction, **avant** le push | ??? | ??? |
| Chaque nuit, images en production | ??? | ??? |

## 4. Seuils et délais de correction

* Une image est **refusée** si : ???
* Faille sans correctif disponible : ???
* Secret trouvé dans une image : ???

| Sévérité | Délai, service exposé | Délai, service interne |
| :--- | :---: | :---: |
| CRITICAL | ??? | ??? |
| HIGH | ??? | ??? |

## 5. Exceptions

* Qui peut en accorder, pour quelle durée maximale, où sont-elles écrites : ???

## 6. Registre

* Registre autorisé : ???
* Qui (ou quoi) peut **pousser**, qui peut **tirer** : ???
* Rotation des mots de passe et jetons : ???

## 7. Traçabilité

* SBOM : format, moment, lieu de conservation : ???
* Répondre en 10 minutes à « sommes-nous touchés par la CVE X ? » : ???

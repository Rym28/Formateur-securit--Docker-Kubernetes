# Politique d'analyse des images de conteneurs

> Modèle à compléter : remplacez chaque `???` et chaque ligne `…`. Une règle qu'on ne peut pas vérifier par une commande ou un document n'est pas une règle : écrivez du concret.

| | |
| :--- | :--- |
| **Organisation / périmètre** | ??? (quelles applications, quels clusters, quels registres) |
| **Version et date** | 1.0, le ??? |
| **Responsable de la politique** | ??? (une fonction, pas un outil) |
| **Prochaine révision** | ??? |

## 1. Images de base autorisées

| Usage | Image autorisée | Épinglage exigé (tag précis, empreinte) | Qui la met à jour, à quelle fréquence |
| :--- | :--- | :--- | :--- |
| Construction Java | ??? | ??? | ??? |
| Exécution Java | ??? | ??? | ??? |
| Frontend | ??? | ??? | ??? |
| Base de données | ??? | ??? | ??? |

* Images interdites : ???
* Comment demander l'ajout d'une image de base : ???

## 2. Règles de construction (Dockerfile)

* Règles obligatoires (reprendre les critères de la grille que vous jugez non négociables) :
    * …
* Contrôle automatique : ???

## 3. Quand analyser

| Moment | Ce qui est analysé | Commande ou outil | Bloquant ? |
| :--- | :--- | :--- | :---: |
| Avant la construction (Dockerfile) | ??? | ??? | ??? |
| Après la construction, **avant** le push | ??? | ??? | ??? |
| Dans le registre, périodiquement | ??? | ??? | ??? |
| En production, chaque jour | ??? | ??? | ??? |

## 4. Seuils de blocage

* Une image est **refusée** si : ???
* Une image est acceptée avec suivi si : ???
* Vulnérabilités sans correctif disponible : ???
* Secret trouvé dans une image : ???

## 5. Délais de correction (à compter de la publication du correctif)

| Sévérité | Délai, service exposé à Internet | Délai, service interne | Que fait-on si le délai est dépassé ? |
| :--- | :---: | :---: | :--- |
| CRITICAL | ??? | ??? | ??? |
| HIGH | ??? | ??? | ??? |
| MEDIUM | ??? | ??? | ??? |
| LOW | ??? | ??? | ??? |

* Vulnérabilité **déjà exploitée** (catalogue CISA KEV, alerte CERT-FR) : ???

## 6. Exceptions

* Qui peut accorder une exception : ???
* Durée maximale : ???
* Où elle est écrite : ???

| CVE | Image et paquet | Justification (pourquoi ce n'est pas exploitable ici) | Responsable | Expire le |
| :--- | :--- | :--- | :--- | :--- |
| ??? | ??? | ??? | ??? | ??? |

## 7. Registre

* Registre(s) autorisé(s) : ???
* Qui (ou quoi) peut **pousser** : ???
* Qui (ou quoi) peut **tirer** : ???
* Rotation des mots de passe et jetons : ???
* Conservation et suppression des anciennes images : ???

## 8. Traçabilité

* SBOM : format ???, produit quand ???, conservé où ??? et combien de temps ???
* Comment répondre en moins de 10 minutes à « sommes-nous concernés par la CVE X ? » : ???
* Lien entre image déployée et code source (tag, empreinte, étiquettes) : ???

## 9. Responsabilités

| Action | Responsable | Remplaçant |
| :--- | :--- | :--- |
| Lire le rapport d'analyse quotidien | ??? | ??? |
| Corriger une image de base | ??? | ??? |
| Corriger une dépendance applicative | ??? | ??? |
| Accorder une exception | ??? | ??? |

## 10. Pour aller plus loin

* Signature des images (Cosign) et vérification à l'admission : ??? (échéance, ou « non retenu » et pourquoi)

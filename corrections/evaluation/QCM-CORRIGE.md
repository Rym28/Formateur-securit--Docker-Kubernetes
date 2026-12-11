# Corrigé des QCM (confidentiel)

## Jour 1

| Question | Réponse | À dire en correction |
| :---: | :---: | :--- |
| 1 | B | Le noyau est partagé : c'est la différence essentielle avec une VM. |
| 2 | C | `docker run -v /:/hote …` suffit (atelier 01). |
| 3 | A | Docker écrit ses propres règles iptables ; publier sur `127.0.0.1:8081:80`. |
| 4 | B | `base64 -d` suffit ; le chiffrement au repos est vu à l'atelier 06. |
| 5 | A | Les couches sont additives (atelier 04). |
| 6 | C | B demande l'instruction `USER`. |
| 7 | B | C correspond à `--read-only`. |
| 8 | A | Lien avec les attaques automatisées. |

## Jour 2

| Question | Réponse | À dire en correction |
| :---: | :---: | :--- |
| 1 | B | Un digest fige le contenu, il ne dit rien de ses failles. |
| 2 | C | Une barrière ne vaut que par son code retour. |
| 3 | A | Certificat client `O=system:masters`. |
| 4 | B | Un jeton absent ne se vole pas. |
| 5 | C | Réglage `secrets-encryption` ; réécrire ensuite les Secrets existants. |
| 6 | A | D'où `kubectl rollout status` dans la CI. |
| 7 | B | Symptôme classique : la résolution de nom échoue avant la connexion. |
| 8 | C | Un seul élément avec les deux sélecteurs = ET. |

## QCM final

| Question | Réponse | À dire en correction |
| :---: | :---: | :--- |
| 1 | B | Les CVE relèvent de `trivy image`. |
| 2 | A | Un secret poussé est un secret perdu : on le remplace. |
| 3 | C | Contrepartie : il exécute le code du dépôt sur l'hôte. |
| 4 | B | Moindre privilège. |
| 5 | A | Qui, quoi, quand, depuis où. |
| 6 | C | Trivy et Checkov analysent avant l'exécution. |
| 7 | B | Démontré à l'atelier 11. |
| 8 | C | D'où le scan régulier de la production. |
| 9 | A | Sauvegarder le datastore avant. |
| 10 | B | Fort impact, faible effort. |
| 11 | A | Sinon l'action n'est ni suivie ni vérifiable. |
| 12 | C | Le pod compromis reste isolé. |

## Grille des acquis (pour l'attestation)

| Objectif Dawan | Questions | Atelier fil rouge | Acquis si |
| :--- | :--- | :---: | :--- |
| O1. Comprendre les risques | J1 : 1, 2, 3, 4, 8 | 03 | 3 bonnes réponses sur 5 et livrable rendu |
| O2. Sécuriser images, registres, nœuds, clusters | J1 : 5, 6, 7 · J2 : 1, 3, 4, 5, 6, 8 · Final : 9 | 05, 09 | 6 sur 10 et livrables rendus |
| O3. Contrôles dans la CI/CD | J2 : 2 · Final : 1, 2, 3, 4 | 12 | 3 sur 5 et livrable rendu |
| O4. Superviser et limiter l'impact | J2 : 7 · Final : 5, 6, 7, 8, 10, 11, 12 | 14 | 5 sur 8 et livrable rendu |

Les seuils (environ 60 %) sont une proposition à valider par la formatrice.

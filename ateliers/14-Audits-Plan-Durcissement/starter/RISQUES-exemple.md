# Registre des risques : exemple de départ

> **Seulement si vous n'avez pas fait l'atelier 03.** Si `~/livrables/RISQUES.md` existe, utilisez le vôtre : vos risques, prouvés par vous, valent mieux que cette liste.
>
> Périmètre : le Campus Summer Portal de départ (`ateliers/commun/campus-depart.yaml`) sur k3s, livré par Bitbucket Pipelines. Les notes sont une proposition : discutez-les pour **votre** environnement.

**Criticité = P × I** (chacun de 1 à 3). **P1** : 6 à 9. **P2** : 3 ou 4. **P3** : 1 ou 2.

| N° | Risque : ce qui est mal configuré, et ce qu'un attaquant en fait | Comment le constater | P | I | P×I | Priorité |
| :---: | :--- | :--- | :---: | :---: | :---: | :---: |
| E1 | PostgreSQL est publié sur le nœud (NodePort 30432) : essais de mots de passe automatisés | `kubectl get svc -n campus` | 3 | 3 | 9 | P1 |
| E2 | Aucune NetworkPolicy : un pod compromis joint la base et tous les autres services | `kubectl get networkpolicy -A` | 3 | 3 | 9 | P1 |
| E3 | Images jamais rescannées après la livraison : CVE critiques connues et exploitables | `trivy k8s --include-namespaces campus --report summary` | 3 | 3 | 9 | P1 |
| E4 | Le backend s'exécute en root : une faille applicative donne un shell root dans le conteneur | `kubectl exec -n campus deploy/campus-backend -- id` | 2 | 3 | 6 | P1 |
| E5 | Aucun label Pod Security : un pod privilégié est accepté, donc root sur le nœud | `kubectl get ns campus --show-labels` | 2 | 3 | 6 | P1 |
| E6 | Un kubeconfig administrateur unique, partagé et copié sur plusieurs postes ou dans le pipeline | demandez à l'équipe où se trouvent les copies | 2 | 3 | 6 | P1 |
| E7 | Jeton de ServiceAccount monté dans des pods qui n'appellent jamais l'API | `kubectl get pods -n campus -o yaml`, volume `kube-api-access` | 2 | 2 | 4 | P2 |
| E8 | Secrets non chiffrés dans le datastore k3s et dans ses sauvegardes | `sudo k3s secrets-encrypt status` | 1 | 3 | 3 | P2 |
| E9 | Aucune limite CPU ni mémoire : un pod compromis (minage) épuise le nœud | `kubectl describe node lab`, section « Allocated resources » | 2 | 2 | 4 | P2 |
| E10 | Pas d'audit log : impossible de savoir qui a fait quoi après une intrusion | `sudo journalctl -u k3s`, recherche de `audit-log-path` | 2 | 2 | 4 | P2 |
| E11 | Pipeline sans barrière : une image vulnérable ou un secret poussé par erreur part en production | lisez `bitbucket-pipelines.yml` | 2 | 3 | 6 | P1 |
| E12 | k3s en retard de plusieurs versions : des CVE de l'API server ne seront jamais corrigées | `kubectl get nodes` | 2 | 3 | 6 | P1 |

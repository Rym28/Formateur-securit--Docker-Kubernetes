# Corrigé — Atelier 02 : Rappels Kubernetes sur k3s

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (50 min, en alternance avec le cours)** : Étape 0 : 3 · Ex. 1 premier Pod, erreur d'image : 10 · Ex. 2 Deployments, scale, retour arrière : 17 · Ex. 3 Service et DNS : 10 · Ex. 4 NodePort : 10

---

## Exercice 1 : Un premier Pod, et une erreur d'image

```bash
cat 1-pod-frontend-test.yaml
kubectl apply -n campus-dev -f 1-pod-frontend-test.yaml
kubectl get pods -n campus-dev
kubectl describe pod frontend-test -n campus-dev | grep Image:
kubectl logs frontend-test -n campus-dev --tail 5
kubectl run frontend-typo -n campus-dev --image=regaieg/campus:frontend-9.9.9
kubectl get pods -n campus-dev
kubectl describe pod frontend-typo -n campus-dev
kubectl delete -n campus-dev -f 1-pod-frontend-test.yaml
kubectl delete pod frontend-typo -n campus-dev
kubectl get pods -n campus-dev
```

Résultat : `frontend-test 1/1 Running`, puis `Image: regaieg/campus:frontend-1.0.0`, puis les lignes de démarrage de Nginx ; `No resources found in campus-dev namespace.`.

Réponses (b, lire les Events) :
1. `Scheduled … Successfully assigned campus-dev/frontend-typo to lab` : le Pod est placé sur la machine `lab`. Le problème n'est donc pas la place.
   > *À dire :* « Le Pod a trouvé sa machine. Ce n'est pas un problème de place : c'est après que ça coince. »
2. `Failed to pull image "regaieg/campus:frontend-9.9.9": … not found` : l'image n'existe pas. Le mot clé : **not found**.
   > *À dire :* « not found, c'est la réponse du registre : cette version n'existe pas. Une faute de frappe dans le tag, tout simplement. »
3. Kubernetes a déjà essayé deux fois en 25 secondes. Entre deux essais, il attend de plus en plus longtemps : c'est le **BackOff**, d'où `ImagePullBackOff`.
   > *À dire :* « Kubernetes n'abandonne jamais : il réessaie, en espaçant les essais. BackOff veut dire : je recule un peu, puis je réessaie. »
4. Corriger le tag de l'image (`frontend-1.0.0`) et recréer le Pod.
   > *À dire :* « On ne répare pas le Pod : on corrige ce qu'on lui demande, l'image, et on le recrée. »

Réponses :
1. `logs` lit ce que l'application a écrit : le conteneur n'a jamais démarré, il n'y a rien. On utilise `kubectl describe pod`, section **Events**.
   > *À dire :* « Les logs, c'est ce que dit l'application. Si elle n'a jamais démarré, elle n'a rien dit. Celui qui sait pourquoi, c'est Kubernetes : on lui demande avec describe. »
2. L'utilisateur prévu par l'image (`USER`), souvent **root**. Rien dans le Pod ne l'interdit : c'est le rôle du `securityContext` et de Pod Security (Atelier 07).
   > *À dire :* « Kubernetes ne change pas l'utilisateur tout seul : il reprend celui de l'image. Pas de USER, pas de securityContext : c'est root, comme dans Docker. »

---

## Exercice 2 : Deployments, mise à l'échelle et retour arrière

Fichiers : `3-backend.yaml` : `replicas: 2`, `maxUnavailable: 0`, `app: campus-backend`

```bash
cat 2-postgres-dev.yaml
kubectl apply -n campus-dev -f 2-postgres-dev.yaml
kubectl apply -n campus-dev -f 3-backend.yaml
kubectl rollout status deployment/campus-backend -n campus-dev --timeout=180s
kubectl get deployment,replicaset,pods -n campus-dev
kubectl annotate deployment/campus-backend -n campus-dev kubernetes.io/change-cause="version 1.0.0 : premier déploiement"
kubectl rollout history deployment/campus-backend -n campus-dev
kubectl scale deployment campus-backend -n campus-dev --replicas=3
kubectl get pods -n campus-dev -l app=campus-backend
kubectl set image deployment/campus-backend campus-backend=regaieg/campus:backend-9.9.9 -n campus-dev
kubectl annotate deployment/campus-backend -n campus-dev kubernetes.io/change-cause="version 9.9.9 : nouvelle image" --overwrite
kubectl get pods -n campus-dev -l app=campus-backend
kubectl rollout history deployment/campus-backend -n campus-dev
kubectl rollout undo deployment/campus-backend -n campus-dev
kubectl get deployment campus-backend -n campus-dev -o wide
```

Résultat : `successfully rolled out`, puis `campus-backend 2/2`, `campus-postgres 1/1`, un ReplicaSet par Deployment et 3 Pods `Running` ; 3 Pods `campus-backend-…`, dont un tout neuf (colonne `AGE`).

Réponses :
1. `kubectl rollout undo deployment/campus-backend -n campus-dev`.
   > *À dire :* « C'est le bouton retour arrière : Kubernetes garde la version précédente sous la main, on y revient en une commande. »
2. Les versions **2** et **3** : le retour arrière ne revient pas en arrière dans la liste, il **republie** la version 1 sous un nouveau numéro, 3, avec sa raison (`version 1.0.0 : premier déploiement`).
   > *À dire :* « Un retour arrière est une nouvelle version, qui reprend l'ancienne. L'historique ne s'efface jamais : on voit qu'on est revenu, et pourquoi. »
3. Un Pod seul n'a pas de « gardien ». Un Pod de Deployment appartient à un ReplicaSet, qui recrée toute copie manquante.
   > *À dire :* « Le Deployment, c'est un contrat : je veux deux copies. Un Pod disparaît, il en refait un. Un Pod seul n'a signé aucun contrat. »

---

## Exercice 3 : Un Service et son nom DNS

Fichiers : `4-service-backend.yaml` : `app: campus-backend`, `targetPort: 8080`

```bash
kubectl apply -n campus-dev -f 4-service-backend.yaml
kubectl get service campus-backend -n campus-dev
kubectl get endpoints campus-backend -n campus-dev
kubectl run outil -n campus-dev --image=curlimages/curl:8.11.1 --command -- sleep 3600
kubectl wait --for=condition=Ready pod/outil -n campus-dev
kubectl exec outil -n campus-dev -- curl -s campus-backend:8080/api/dashboard
```

Résultat : un Service `ClusterIP` en `10.43.x.x`, et 3 adresses `10.42.0.x:8080` derrière ; `{"departments":3,"publishedOffers":3,…}` : les données du Campus, lues sans aucune autorisation.

Réponses :
1. Le réseau du cluster est **ouvert par défaut** : tout Pod joint tout Service. Une **NetworkPolicy** l'en empêcherait.
   > *À dire :* « Dans un cluster, toutes les portes intérieures sont ouvertes au départ. N'importe quel pod peut sonner chez l'API. On posera des serrures à l'atelier 07. »

---

## Exercice 4 : Ouvrir le frontend hors du cluster

Fichiers : `5-frontend.yaml` : `type: NodePort`, `nodePort: 30088`

```bash
kubectl apply -n campus-dev -f 5-frontend.yaml
kubectl rollout status deployment/campus-frontend -n campus-dev
kubectl get services -n campus-dev
curl -s localhost:30088 | grep title
curl -s localhost:30088/api/dashboard
hostname -I
curl -s <ADRESSE>:30088 | grep title
bash ~/lancer-lab.sh --ouvrir-campus      # dans CloudShell
kubectl port-forward --address 0.0.0.0 svc/campus-frontend 8080:80 -n campus-dev
bash ~/lancer-lab.sh --fermer-campus      # dans CloudShell, après Ctrl+C
```

Résultat : le titre de la page du Campus, puis le même JSON qu'à l'exercice 3. Le frontend trouve maintenant l'API par le Service `campus-backend` : plus besoin du `hostAliases` de l'exercice 1 ; une liste d'adresses qui commence par `172.31.x.x`, puis le titre `Campus Summer Portal` : le NodePort répond sur **toutes** les adresses de la machine. Seul le pare-feu AWS (port 22 seulement) empêche Internet de l'atteindre ; `Forwarding from 0.0.0.0:8080 -> 8080`, puis le Campus dans le navigateur sur `http://<IP publique>:8080` ; après `Ctrl+C`, la page ne répond plus.

Réponses :
1. Le **NodePort** reste ouvert en permanence, que quelqu'un s'en serve ou non. Le `port-forward` n'existe que pendant que la commande tourne : c'est lui qu'on préfère pour un accès d'administration ponctuel. Pour un vrai service public, on choisit un **Ingress** en HTTPS devant des Services en ClusterIP.
   > *À dire :* « Le NodePort, c'est une porte toujours ouverte. Le port-forward, c'est une porte qu'on ouvre, qu'on traverse, et qu'on referme en partant. »
2. **Tout le monde** : le port 8080 était ouvert à toute adresse dans le pare-feu AWS. On le referme tout de suite, car un accès « temporaire » oublié devient permanent.
   > *À dire :* « Pendant quelques minutes, le site était sur Internet. C'est acceptable sur un lab sans données ; en production, jamais. Et le temporaire dure toujours si on ne le referme pas. »
3. En NodePort, la base serait joignable sur toutes les adresses du nœud : seul le pare-feu la protégerait. Un administrateur y accède ponctuellement par `kubectl port-forward svc/postgres 5432:5432`, sur `localhost` seulement, à travers un tunnel SSH ou un VPN.
   > *À dire :* « Une base de données ne parle qu'à son application. Pour l'administrer, on ouvre un passage chiffré, pour soi seul, le temps de l'opération. »

---

## Pièges fréquents

* `app:` du selector différent du template (`selector does not match template labels`) ; `targetPort: 80` (endpoints présents mais `curl` refusé) ; `nodePort` hors de 30000-32767 (`provided port is not in the valid range`).

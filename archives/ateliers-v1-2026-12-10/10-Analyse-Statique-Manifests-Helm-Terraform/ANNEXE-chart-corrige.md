# Atelier 10, annexe : le chart corrigé, en cas de blocage

À n'utiliser que si vous restez bloqué à l'exercice 2, étape 4, après les indices.

Dans `campus-chart/values.yaml`, le début de la section `backend:` :

```yaml
backend:
  replicaCount: 2
  podSecurityContext:
    runAsNonRoot: true
    runAsUser: 10001
    runAsGroup: 10001
    seccompProfile:
      type: RuntimeDefault
  securityContext:
    allowPrivilegeEscalation: false
    readOnlyRootFilesystem: true
    capabilities:
      drop: ["ALL"]
```

Dans `campus-chart/templates/backend.yaml`, le début de la description du pod (la suite, à partir de `ports:`, ne change pas) :

```yaml
    spec:
      automountServiceAccountToken: false
      securityContext:
        {{- toYaml .Values.backend.podSecurityContext | nindent 8 }}
      volumes:
        - name: tmp
          emptyDir: {}
      containers:
        - name: backend
          image: "{{ .Values.backend.image.repository }}:{{ .Values.backend.image.tag }}"
          imagePullPolicy: {{ .Values.backend.image.pullPolicy }}
          securityContext:
            {{- toYaml .Values.backend.securityContext | nindent 12 }}
          volumeMounts:
            - name: tmp
              mountPath: /tmp
```

Comparez avec votre version : la différence est le plus souvent un décalage de deux espaces, ou `podSecurityContext` et `securityContext` inversés.

# Evidencia de ejecución real (clúster kind local)

Este archivo contiene la salida real, capturada en una ejecución completa del
proyecto, de cada comando pedido por la tarea. **Reemplaza estos bloques por
capturas de pantalla de tu propia ejecución** siguiendo el [README](../README.md);
el flujo ya fue validado de extremo a extremo con estos mismos comandos.

## 1. Clúster y despliegue inicial (3 réplicas, imagen v1)

```
$ kind create cluster --config k8s/kind-cluster.yaml
Creating cluster "custodia-cluster" ...
 ✓ Ensuring node image (kindest/node:v1.32.2)
 ✓ Preparing nodes
 ✓ Writing configuration
 ✓ Starting control-plane
 ✓ Installing CNI
 ✓ Installing StorageClass
Set kubectl context to "kind-custodia-cluster"

$ kubectl apply -f k8s/deployment.yaml
deployment.apps/custodia-contract created

$ kubectl apply -f k8s/service.yaml
service/custodia-contract-svc created

$ kubectl rollout status deployment/custodia-contract --timeout=120s
Waiting for deployment "custodia-contract" rollout to finish: 0 of 3 updated replicas are available...
Waiting for deployment "custodia-contract" rollout to finish: 1 of 3 updated replicas are available...
Waiting for deployment "custodia-contract" rollout to finish: 2 of 3 updated replicas are available...
deployment "custodia-contract" successfully rolled out
```

### `kubectl get pods -o wide` (ANTES de cualquier cambio en caliente)

```
NAME                                 READY   STATUS    RESTARTS   AGE   IP           NODE
custodia-contract-66685f6fd7-d68s4   1/1     Running   0          77s   10.244.0.6   custodia-cluster-control-plane
custodia-contract-66685f6fd7-l2r89   1/1     Running   0          77s   10.244.0.7   custodia-cluster-control-plane
custodia-contract-66685f6fd7-lctqm   1/1     Running   0          77s   10.244.0.5   custodia-cluster-control-plane
```

### `kubectl get rs`

```
NAME                           DESIRED   CURRENT   READY   AGE
custodia-contract-66685f6fd7   3         3         3       77s
```

### `kubectl get svc custodia-contract-svc`

```
NAME                    TYPE       CLUSTER-IP      EXTERNAL-IP   PORT(S)
custodia-contract-svc   NodePort   10.96.113.175   <none>        3000:30080/TCP,8545:30545/TCP
```

### Verificación funcional (`curl http://localhost:30080/status`)

```json
{
  "pod": "custodia-contract-66685f6fd7-d68s4",
  "contrato": "0x5FbDB2315678afecb367f032d93F642f64180aa3",
  "version": "1.0.0",
  "totalRegistros": "2",
  "registros": [
    { "id": 0, "nombreDocumento": "Contrato-Servicio-001.pdf", "...": "..." },
    { "id": 1, "nombreDocumento": "Informe-Auditoria-Interna.pdf", "...": "..." }
  ]
}
```

---

## 2. Cambio en caliente #1: escalar de 3 a 5 réplicas

```
$ kubectl scale deployment/custodia-contract --replicas=5
deployment.apps/custodia-contract scaled

$ kubectl rollout status deployment/custodia-contract --timeout=120s
Waiting for deployment "custodia-contract" rollout to finish: 3 of 5 updated replicas are available...
Waiting for deployment "custodia-contract" rollout to finish: 4 of 5 updated replicas are available...
deployment "custodia-contract" successfully rolled out
```

### `kubectl get pods -o wide` (DESPUÉS de escalar a 5)

```
NAME                                 READY   STATUS    RESTARTS   AGE     IP
custodia-contract-66685f6fd7-d68s4   1/1     Running   0          2m14s   10.244.0.6
custodia-contract-66685f6fd7-l2r89   1/1     Running   0          2m14s   10.244.0.7
custodia-contract-66685f6fd7-lctqm   1/1     Running   0          2m14s   10.244.0.5
custodia-contract-66685f6fd7-n8n7s   1/1     Running   0          20s     10.244.0.9
custodia-contract-66685f6fd7-njlt8   1/1     Running   0          20s     10.244.0.8
```

### `kubectl get rs`

```
NAME                           DESIRED   CURRENT   READY   AGE
custodia-contract-66685f6fd7   5         5         5       2m14s
```

Ningún pod existente fue reiniciado ni quedó indisponible: Kubernetes solo
agregó 2 réplicas nuevas al mismo ReplicaSet, sin interrupción de servicio
(disponibilidad 5/5 al finalizar).

---

## 3. Cambio en caliente #2: rolling update de imagen v1 → v2

```
$ kubectl set image deployment/custodia-contract custodia-contract=custodia-contract:v2
deployment.apps/custodia-contract image updated

$ kubectl rollout status deployment/custodia-contract --timeout=180s
Waiting for deployment "custodia-contract" rollout to finish: 1 out of 5 new replicas have been updated...
Waiting for deployment "custodia-contract" rollout to finish: 2 out of 5 new replicas have been updated...
Waiting for deployment "custodia-contract" rollout to finish: 3 out of 5 new replicas have been updated...
Waiting for deployment "custodia-contract" rollout to finish: 4 out of 5 new replicas have been updated...
Waiting for deployment "custodia-contract" rollout to finish: 1 old replicas are pending termination...
Waiting for deployment "custodia-contract" rollout to finish: 4 of 5 updated replicas are available...
deployment "custodia-contract" successfully rolled out
```

### `kubectl get pods -o wide` (DESPUÉS del rolling update, todos con la imagen v2)

```
NAME                                 READY   STATUS    RESTARTS   AGE   IP
custodia-contract-6f85f46d8b-6x7fd   1/1     Running   0          36s   10.244.0.10
custodia-contract-6f85f46d8b-6z6ln   1/1     Running   0          36s   10.244.0.11
custodia-contract-6f85f46d8b-8gf76   1/1     Running   0          24s   10.244.0.13
custodia-contract-6f85f46d8b-b5v8v   1/1     Running   0          16s   10.244.0.14
custodia-contract-6f85f46d8b-dlvlb   1/1     Running   0          28s   10.244.0.12
```

### `kubectl get rs` (historial de ReplicaSets: el antiguo queda en 0/0/0, el nuevo en 5/5/5)

```
NAME                           DESIRED   CURRENT   READY   AGE
custodia-contract-66685f6fd7   0         0         0       3m16s
custodia-contract-6f85f46d8b   5         5         5       36s
```

### `kubectl rollout history deployment/custodia-contract`

```
REVISION  CHANGE-CAUSE
1         <none>
2         <none>
```

> Sugerencia: vuelve a ejecutar el `kubectl set image` usando `--record` o el
> flag `kubectl annotate deployment ... kubernetes.io/change-cause=...` antes
> de aplicar el cambio si quieres que esta columna muestre una descripción
> legible en tu propia captura.

### Verificación funcional post-actualización (`curl http://localhost:30080/status`)

```json
{
  "pod": "custodia-contract-6f85f46d8b-6z6ln",
  "contrato": "0x5FbDB2315678afecb367f032d93F642f64180aa3",
  "version": "2.0.0",
  "totalRegistros": "2",
  "registros": [
    { "id": 0, "nombreDocumento": "Contrato-Servicio-001.pdf", "clasificacion": "PUBLICO", "...": "..." },
    { "id": 1, "nombreDocumento": "Informe-Auditoria-Interna.pdf", "clasificacion": "CONFIDENCIAL", "...": "..." }
  ]
}
```

La respuesta confirma que el rolling update fue exitoso: el campo `version`
cambió de `1.0.0` a `2.0.0` y ahora cada registro incluye su `clasificacion`
(PUBLICO/CONFIDENCIAL), sin que el servicio dejara de responder en ningún momento.

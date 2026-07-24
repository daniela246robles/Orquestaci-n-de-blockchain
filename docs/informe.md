# Informe: Orquestación de un Smart Contract en Kubernetes

**Proyecto:** Cadena de Custodia Documental sobre blockchain de prueba
**Repositorio:** `<PEGAR AQUÍ LA URL PÚBLICA DE GITHUB>`
**Autor:** Daniela Robles
**Fecha:** 24 de julio de 2026

> Cómo convertir este archivo a PDF: ábrelo en VS Code con la extensión
> "Markdown PDF" (clic derecho → Export (pdf)), o pégalo en Google Docs /
> Word y exporta como PDF, insertando tus capturas de pantalla donde se
> indica con `[CAPTURA: ...]`.

---

## 1. Descripción del smart contract

El contrato `CadenaCustodia.sol` (Solidity ^0.8.24) sirve de respaldo
inmutable, sobre una red blockchain de prueba, para el proceso de cadena de
custodia que ya gestiona una aplicación externa de gestión documental: cada
vez que dicha aplicación guarda la cadena de custodia de un documento, se
registra también una transacción en el contrato que deja constancia
verificable (hash del documento, nombre, dirección del custodio y marca de
tiempo) de ese hecho.

Para este ejercicio se implementaron **dos versiones** del contrato, que
corresponden exactamente a la imagen `v1` y a la imagen `v2` desplegadas en
Kubernetes:

### v1 — Registro simple de custodia

**Objetivo:** dejar constancia, sin más, de que la cadena de custodia de un
documento fue guardada.

| Función | Descripción |
|---|---|
| `registrarCustodia(bytes32 hashDocumento, string nombreDocumento)` | Crea un nuevo registro de custodia asociado al `msg.sender` (el custodio) y al timestamp del bloque. |
| `totalRegistros()` | Devuelve cuántos registros existen. |
| `obtenerRegistro(uint256 id)` | Devuelve hash, nombre, custodio y timestamp de un registro. |
| `VERSION` (constante) | Identifica la versión del contrato desplegado (`"1.0.0"`). |

Todos los registros son visibles para cualquier dirección que consulte el
contrato: esta versión **no distingue** el tipo de documento.

### v2 — Clasificación pública/confidencial (nueva versión desplegada por rolling update)

**Objetivo:** además de dejar constancia de la custodia, **diferenciar**
si el documento es **público** o **confidencial**, restringiendo en este
segundo caso quién puede ver el detalle del registro.

| Función | Descripción |
|---|---|
| `registrarCustodia(bytes32 hashDocumento, string nombreDocumento, Clasificacion clasificacion)` | Igual que en v1, pero exige indicar `Clasificacion.PUBLICO` o `Clasificacion.CONFIDENCIAL`. |
| `obtenerRegistro(uint256 id)` | Para documentos **públicos** devuelve siempre el detalle completo. Para documentos **confidenciales**, solo el custodio original o un auditor autorizado (`autorizarAuditor`) reciben nombre y hash reales; cualquier otra dirección recibe `"[confidencial: acceso restringido]"`. |
| `autorizarAuditor(address auditor)` | Función de administrador que habilita a una dirección a consultar el detalle de documentos confidenciales. |
| `totalRegistros()` | Igual que en v1. |
| `VERSION` (constante) | `"2.0.0"`. |

Este cambio de v1 a v2 es el que se despliega mediante un **rolling
update** en Kubernetes (sección 4), sin interrumpir el servicio.

Cada Pod del clúster ejecuta, en un único contenedor: una red blockchain de
prueba (Hardhat Network, en memoria), el contrato ya compilado y
desplegado sobre esa red, y una pequeña API HTTP (`server.js`, con
`ethers.js`) que permite registrar y consultar cadenas de custodia sin
necesidad de hablar JSON-RPC directamente.

---

## 2. Pasos seguidos para el despliegue en Kubernetes

1. **Creación del clúster.** Se usó `kind` (Kubernetes in Docker) para
   levantar un clúster local de un solo nodo, reutilizando el Docker ya
   instalado en la máquina:
   ```bash
   kind create cluster --config k8s/kind-cluster.yaml
   kubectl cluster-info --context kind-custodia-cluster
   ```
2. **Construcción de la imagen del contrato (v1).** La imagen empaqueta
   Hardhat Network, el contrato compilado y la API HTTP:
   ```bash
   docker build -t custodia-contract:v1 .
   ```
3. **Carga de la imagen en el clúster.** Como `kind` ejecuta los nodos
   dentro de contenedores aislados del daemon de Docker del host, la
   imagen debe cargarse explícitamente:
   ```bash
   kind load docker-image custodia-contract:v1 --name custodia-cluster
   ```
4. **Aplicación de los manifiestos YAML** (Deployment con 3 réplicas y
   Service tipo NodePort):
   ```bash
   kubectl apply -f k8s/deployment.yaml
   kubectl apply -f k8s/service.yaml
   kubectl rollout status deployment/custodia-contract
   ```
5. **Verificación** de los 3 Pods corriendo y del Service respondiendo en
   `http://localhost:30080/status`.
6. **Cambio en caliente #1:** escalado de 3 a 5 réplicas (`kubectl scale`).
7. **Cambio en caliente #2:** rolling update de la imagen `v1` a la `v2`
   (`kubectl set image`), tras construir y cargar la imagen `v2`.

El detalle línea por línea de cada comando y su salida real está en la
sección 4 y en [`docs/evidencia-terminal.md`](evidencia-terminal.md).

---

## 3. Arquitectura de despliegue

```
                          ┌───────────────────────────────────────┐
                          │        Cliente / usuario final         │
                          │   (curl, Postman, app de gestión doc.) │
                          └───────────────────┬─────────────────────┘
                                              │ HTTP :30080 (NodePort)
                                              ▼
                          ┌───────────────────────────────────────┐
                          │   Service: custodia-contract-svc        │
                          │   type: NodePort                        │
                          │   puertos: 3000→30080 (HTTP/API)        │
                          │            8545→30545 (JSON-RPC)        │
                          └───────────────────┬─────────────────────┘
                                              │ selector: app=custodia-contract
                    ┌─────────────────────────┼─────────────────────────┐
                    ▼                         ▼                         ▼
        ┌───────────────────┐     ┌───────────────────┐     ┌───────────────────┐
        │  Pod (réplica 1)   │     │  Pod (réplica 2)   │     │  Pod (réplica N)   │  ← Deployment
        │ ┌───────────────┐ │     │ ┌───────────────┐ │     │ ┌───────────────┐ │    "custodia-contract"
        │ │ Hardhat Node  │ │     │ │ Hardhat Node  │ │     │ │ Hardhat Node  │ │    (ReplicaSet gestionado
        │ │ (blockchain   │ │     │ │ (blockchain   │ │     │ │ (blockchain   │ │     automáticamente por el
        │ │  de prueba)   │ │     │ │  de prueba)   │ │     │ │  de prueba)   │ │     controlador Deployment)
        │ ├───────────────┤ │     │ ├───────────────┤ │     │ ├───────────────┤ │
        │ │ CadenaCustodia│ │     │ │ CadenaCustodia│ │     │ │ CadenaCustodia│ │
        │ │ (contrato     │ │     │ │ (contrato     │ │     │ │ (contrato     │ │
        │ │  desplegado)  │ │     │ │  desplegado)  │ │     │ │  desplegado)  │ │
        │ ├───────────────┤ │     │ ├───────────────┤ │     │ ├───────────────┤ │
        │ │ API HTTP      │ │     │ │ API HTTP      │ │     │ │ API HTTP      │ │
        │ │ (server.js)   │ │     │ │ (server.js)   │ │     │ │ (server.js)   │ │
        │ └───────────────┘ │     │ └───────────────┘ │     │ └───────────────┘ │
        └───────────────────┘     └───────────────────┘     └───────────────────┘
```

**Componentes:**

- **Deployment** `custodia-contract`: declara el estado deseado (número de
  réplicas, imagen, probes de salud) y crea/gestiona un **ReplicaSet** por
  cada revisión. Al escalar o actualizar la imagen, Kubernetes reconcilia
  el número y la versión de los Pods automáticamente.
- **ReplicaSet**: generado y versionado por el Deployment; cada rolling
  update crea un ReplicaSet nuevo (con la imagen nueva) y reduce
  gradualmente el anterior a 0 réplicas, sin eliminarlo (queda como
  historial, ver `kubectl rollout history`).
- **Pods**: cada uno corre de forma autocontenida su propia red blockchain
  de prueba + el contrato ya desplegado + la API HTTP. Se eligió este
  diseño (en vez de una única blockchain compartida) para que el ejercicio
  demuestre réplicas realmente independientes y sin puntos únicos de
  fallo.
- **Service** (`NodePort`): balancea el tráfico HTTP entre todos los Pods
  `Running` y con `readinessProbe` en verde, exponiendo un único punto de
  entrada estable (`localhost:30080`) independiente de cuántas réplicas
  existan o cuáles estén siendo reemplazadas durante un rolling update. Se
  usó `Service NodePort` en lugar de `Ingress` porque el ejercicio corre en
  un clúster local de un solo nodo (`kind`) sin controlador de Ingress
  instalado; en un clúster productivo con múltiples servicios HTTP, un
  `Ingress` sería la opción recomendada para enrutar por dominio/ruta.

---

## 4. Evidencia: estado de los Pods antes/después de cada cambio

> Los bloques de código de esta sección son la salida **real** obtenida al
> ejecutar el flujo completo (ver `docs/evidencia-terminal.md` para el
> detalle íntegro). Sustituye cada bloque por tu propia captura de pantalla
> al reproducir los pasos del README.

### 4.1 Estado inicial — 3 réplicas, imagen v1

`[CAPTURA: kubectl get pods -o wide]`

```
NAME                                 READY   STATUS    RESTARTS   AGE
custodia-contract-66685f6fd7-d68s4   1/1     Running   0          77s
custodia-contract-66685f6fd7-l2r89   1/1     Running   0          77s
custodia-contract-66685f6fd7-lctqm   1/1     Running   0          77s
```

`[CAPTURA: kubectl get rs]`

```
NAME                           DESIRED   CURRENT   READY   AGE
custodia-contract-66685f6fd7   3         3         3       77s
```

### 4.2 Cambio en caliente #1 — Escalado a 5 réplicas

`[CAPTURA: kubectl scale deployment/custodia-contract --replicas=5]`

`[CAPTURA: kubectl get pods -o wide (después del escalado)]`

```
NAME                                 READY   STATUS    RESTARTS   AGE
custodia-contract-66685f6fd7-d68s4   1/1     Running   0          2m14s
custodia-contract-66685f6fd7-l2r89   1/1     Running   0          2m14s
custodia-contract-66685f6fd7-lctqm   1/1     Running   0          2m14s
custodia-contract-66685f6fd7-n8n7s   1/1     Running   0          20s
custodia-contract-66685f6fd7-njlt8   1/1     Running   0          20s
```

`[CAPTURA: kubectl get rs (después del escalado)]`

```
NAME                           DESIRED   CURRENT   READY   AGE
custodia-contract-66685f6fd7   5         5         5       2m14s
```

**Observación:** los 3 Pods originales nunca se reiniciaron; Kubernetes
solo agregó 2 réplicas nuevas al mismo ReplicaSet. El servicio estuvo
disponible en todo momento.

### 4.3 Cambio en caliente #2 — Rolling update de imagen v1 → v2

`[CAPTURA: kubectl set image deployment/custodia-contract custodia-contract=custodia-contract:v2]`

`[CAPTURA: kubectl rollout status deployment/custodia-contract]`

```
Waiting for deployment "custodia-contract" rollout to finish: 1 out of 5 new replicas have been updated...
...
Waiting for deployment "custodia-contract" rollout to finish: 1 old replicas are pending termination...
deployment "custodia-contract" successfully rolled out
```

`[CAPTURA: kubectl get pods -o wide (todos con la nueva imagen)]`

```
NAME                                 READY   STATUS    RESTARTS   AGE
custodia-contract-6f85f46d8b-6x7fd   1/1     Running   0          36s
custodia-contract-6f85f46d8b-6z6ln   1/1     Running   0          36s
custodia-contract-6f85f46d8b-8gf76   1/1     Running   0          24s
custodia-contract-6f85f46d8b-b5v8v   1/1     Running   0          16s
custodia-contract-6f85f46d8b-dlvlb   1/1     Running   0          28s
```

`[CAPTURA: kubectl get rs — historial de ReplicaSets]`

```
NAME                           DESIRED   CURRENT   READY   AGE
custodia-contract-66685f6fd7   0         0         0       3m16s
custodia-contract-6f85f46d8b   5         5         5       36s
```

El ReplicaSet anterior (`66685f6fd7`, imagen v1) queda en `0/0/0` en lugar
de eliminarse: es el historial que permitiría un `kubectl rollout undo` si
la nueva versión fallara.

`[CAPTURA: kubectl rollout history deployment/custodia-contract]`

```
REVISION  CHANGE-CAUSE
1         <none>
2         <none>
```

### 4.4 Verificación funcional de la nueva versión

`[CAPTURA: curl http://localhost:30080/status, mostrando "version": "2.0.0" y el campo "clasificacion"]`

```json
{
  "version": "2.0.0",
  "totalRegistros": "2",
  "registros": [
    { "nombreDocumento": "Contrato-Servicio-001.pdf", "clasificacion": "PUBLICO" },
    { "nombreDocumento": "Informe-Auditoria-Interna.pdf", "clasificacion": "CONFIDENCIAL" }
  ]
}
```

Durante los tres momentos (antes del escalado, después del escalado y
después del rolling update) el `Service` respondió sin interrupciones,
gracias a la estrategia `RollingUpdate` con `maxUnavailable: 1` /
`maxSurge: 1` configurada en `k8s/deployment.yaml`: Kubernetes siempre
mantuvo al menos 4 de las 5 réplicas disponibles mientras reemplazaba las
demás.

---

## 5. Repositorio

Código fuente completo (contrato v1 y v2, Dockerfile, manifiestos YAML y
README con instrucciones de replicación):

`<PEGAR AQUÍ LA URL PÚBLICA DE GITHUB>`

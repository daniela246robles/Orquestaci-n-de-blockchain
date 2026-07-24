# Cadena de Custodia Documental — Smart Contract orquestado en Kubernetes

Proyecto académico que despliega, en un clúster de Kubernetes con 3 réplicas,
un smart contract que deja constancia en una red blockchain de prueba
(Hardhat Network) de que la cadena de custodia de un documento —generada por
una aplicación de gestión documental— fue guardada. El proyecto incluye dos
versiones del contrato para demostrar un **rolling update**:

- **v1** (`contracts/CadenaCustodia.sol`, tag de imagen `custodia-contract:v1`):
  solo registra que la cadena de custodia de un documento fue guardada
  (hash, nombre, custodio y timestamp).
- **v2**: agrega clasificación **PÚBLICO / CONFIDENCIAL** por documento, con
  control de acceso (el detalle de un documento confidencial solo lo puede
  consultar su custodio original o un auditor autorizado).

Cada Pod ejecuta, en un mismo contenedor: una red Hardhat local (blockchain
de prueba), el contrato ya compilado y desplegado sobre esa red, y un
pequeño servidor HTTP (`server.js`, puerto 3000) que expone endpoints para
interactuar con el contrato vía `ethers.js`.

## Requisitos

- Docker (Desktop o Engine) funcionando.
- [kubectl](https://kubernetes.io/docs/tasks/tools/) instalado.
- [kind](https://kind.sigs.k8s.io/) instalado (clúster de Kubernetes local
  usando contenedores Docker como nodos). También funciona con Docker Desktop
  Kubernetes o minikube; solo ajusta el paso 2.
- Node.js 20+ (solo si quieres correr el contrato fuera de Docker, para
  desarrollo local).

## 1. Clonar el repositorio

```bash
git clone <URL-DE-TU-REPO>
cd smart-contract-k8s
```

## 2. Crear el clúster de Kubernetes (kind)

```bash
kind create cluster --config k8s/kind-cluster.yaml
kubectl cluster-info --context kind-custodia-cluster
```

Esto crea un clúster de un solo nodo llamado `custodia-cluster` y mapea los
puertos `30080` (HTTP) y `30545` (JSON-RPC) del NodePort hacia tu máquina.

## 3. Construir la imagen del smart contract (v1)

```bash
docker build -t custodia-contract:v1 .
kind load docker-image custodia-contract:v1 --name custodia-cluster
```

`kind load docker-image` es necesario porque kind corre en nodos aislados
que no comparten el daemon de Docker del host: sin este paso, Kubernetes no
encontraría la imagen (`ImagePullBackOff`).

## 4. Desplegar (Deployment + Service) con 3 réplicas

```bash
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl rollout status deployment/custodia-contract
```

Verifica el estado inicial:

```bash
kubectl get pods -o wide
kubectl get rs
kubectl get deployment custodia-contract
```

Prueba el servicio desde tu máquina:

```bash
curl http://localhost:30080/health
curl http://localhost:30080/status
```

## 5. Cambio en caliente #1 — Escalar a 5 réplicas

```bash
kubectl scale deployment/custodia-contract --replicas=5
kubectl rollout status deployment/custodia-contract

kubectl get pods -o wide
kubectl get rs
```

Toma capturas de `kubectl get pods` y `kubectl get rs` **antes y después**
de este comando.

## 6. Cambio en caliente #2 — Rolling update a la imagen v2

Construye y carga la nueva versión del contrato (con clasificación
público/confidencial):

```bash
docker build -t custodia-contract:v2 .
kind load docker-image custodia-contract:v2 --name custodia-cluster
```

> Nota: si clonaste el repo en el estado v1, primero aplica los cambios de
> la v2 (`git checkout` al commit/tag de la v2, o copia
> `contracts/CadenaCustodia.sol`, `scripts/deploy.js` y `server.js` de la
> versión 2 incluida en este repositorio) antes de construir la imagen v2.

Aplica el rolling update:

```bash
kubectl set image deployment/custodia-contract custodia-contract=custodia-contract:v2
kubectl rollout status deployment/custodia-contract

kubectl get pods -o wide
kubectl get rs
kubectl rollout history deployment/custodia-contract
```

Verifica que el servicio ya usa el contrato v2:

```bash
curl http://localhost:30080/status
```

La respuesta debe mostrar `"version": "2.0.0"` y un campo `clasificacion`
(`PUBLICO`/`CONFIDENCIAL`) por cada registro, y en ningún momento durante el
rolling update el servicio debe dejar de responder (Kubernetes mantiene
`maxUnavailable: 1` / `maxSurge: 1`, ver `k8s/deployment.yaml`).

## 7. Registrar una nueva cadena de custodia (opcional, para demo)

```bash
curl -X POST http://localhost:30080/custodia \
  -H "Content-Type: application/json" \
  -d '{"nombreDocumento":"Acta-Reunion.pdf","contenido":"contenido-del-documento","clasificacion":"CONFIDENCIAL"}'
```

## 8. Limpieza

```bash
kubectl delete -f k8s/service.yaml -f k8s/deployment.yaml
kind delete cluster --name custodia-cluster
```

## Estructura del repositorio

```
contracts/CadenaCustodia.sol   Smart contract (Solidity)
scripts/deploy.js               Script de despliegue del contrato (Hardhat)
server.js                       API HTTP que interactúa con el contrato (ethers.js)
hardhat.config.js               Configuración de Hardhat
Dockerfile                       Imagen: Hardhat Network + contrato + API
entrypoint.sh                    Arranca la red, despliega el contrato y la API
k8s/deployment.yaml              Deployment (réplicas, imagen, probes)
k8s/service.yaml                  Service (NodePort) para exponer los Pods
k8s/kind-cluster.yaml             Configuración del clúster local (kind)
docs/evidencia-terminal.md       Transcript de ejecución real (referencia)
docs/informe.md                  Informe del ejercicio
```

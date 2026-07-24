#!/bin/sh
set -e

echo "Iniciando Hardhat Network (red blockchain de prueba) en 0.0.0.0:8545 ..."
npx hardhat node --hostname 0.0.0.0 --port 8545 &
NODE_PID=$!

echo "Esperando a que la red este disponible..."
until curl -s -o /dev/null -X POST -H "Content-Type: application/json" \
  --data '{"jsonrpc":"2.0","method":"eth_chainId","params":[],"id":1}' \
  http://127.0.0.1:8545; do
  sleep 1
done

echo "Desplegando el smart contract Votacion..."
npx hardhat run scripts/deploy.js --network localhost

echo "Iniciando servidor de estado en el puerto 3000..."
node server.js &
SERVER_PID=$!

trap "kill $NODE_PID $SERVER_PID" TERM INT

wait $NODE_PID $SERVER_PID

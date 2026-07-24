FROM node:20-slim

RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY package.json ./
RUN npm install

COPY hardhat.config.js ./
COPY contracts ./contracts
COPY scripts ./scripts
COPY server.js ./server.js
COPY entrypoint.sh ./entrypoint.sh

RUN NODE_TLS_REJECT_UNAUTHORIZED=0 npx hardhat compile
RUN chmod +x entrypoint.sh

EXPOSE 8545 3000

ENTRYPOINT ["./entrypoint.sh"]

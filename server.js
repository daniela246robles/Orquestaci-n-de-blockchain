const os = require("os");
const path = require("path");
const fs = require("fs");
const express = require("express");
const { ethers } = require("ethers");

const PORT = process.env.PORT || 3000;
const RPC_URL = process.env.RPC_URL || "http://127.0.0.1:8545";

const deployedPath = path.join(__dirname, "deployed-contract.json");
const artifactPath = path.join(
  __dirname,
  "artifacts",
  "contracts",
  "CadenaCustodia.sol",
  "CadenaCustodia.json"
);

// Cuenta #0 por defecto de Hardhat Network. Es una clave publica y bien
// conocida que solo existe en esta red de prueba efimera dentro del pod.
const DEMO_PRIVATE_KEY =
  "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80";

function cargarContrato() {
  const deployed = JSON.parse(fs.readFileSync(deployedPath, "utf8"));
  const artifact = JSON.parse(fs.readFileSync(artifactPath, "utf8"));
  const provider = new ethers.JsonRpcProvider(RPC_URL);
  const wallet = new ethers.Wallet(DEMO_PRIVATE_KEY, provider);
  const contrato = new ethers.Contract(deployed.address, artifact.abi, wallet);
  return { contrato, deployed };
}

const app = express();
app.use(express.json());

app.get("/health", (_req, res) => {
  res.json({ status: "ok", pod: os.hostname() });
});

app.get("/status", async (_req, res) => {
  try {
    const { contrato, deployed } = cargarContrato();
    const total = await contrato.totalRegistros();

    const registros = [];
    for (let i = 0; i < total; i++) {
      const r = await contrato.obtenerRegistro(i);
      // Compatibilidad v1 (sin clasificacion) y v2 (con clasificacion PUBLICO/CONFIDENCIAL)
      if (r.length === 4) {
        const [hashDocumento, nombreDocumento, custodio, timestamp] = r;
        registros.push({
          id: i,
          nombreDocumento,
          hashDocumento,
          custodio,
          timestamp: timestamp.toString(),
        });
      } else {
        const [nombreDocumento, hashDocumento, custodio, timestamp, clasificacion] = r;
        registros.push({
          id: i,
          nombreDocumento,
          hashDocumento,
          custodio,
          timestamp: timestamp.toString(),
          clasificacion: Number(clasificacion) === 0 ? "PUBLICO" : "CONFIDENCIAL",
        });
      }
    }

    res.json({
      pod: os.hostname(),
      contrato: deployed.address,
      version: deployed.version,
      totalRegistros: total.toString(),
      registros,
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

app.post("/custodia", async (req, res) => {
  try {
    const { contrato, deployed } = cargarContrato();
    const { nombreDocumento, contenido, clasificacion } = req.body;
    const hashDocumento = ethers.keccak256(ethers.toUtf8Bytes(contenido || nombreDocumento));

    const esV2 = deployed.version.startsWith("2");
    const tx = esV2
      ? await contrato.registrarCustodia(
          hashDocumento,
          nombreDocumento,
          clasificacion === "CONFIDENCIAL" ? 1 : 0
        )
      : await contrato.registrarCustodia(hashDocumento, nombreDocumento);

    await tx.wait();
    res.json({ status: "custodia registrada", pod: os.hostname(), tx: tx.hash });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

app.listen(PORT, "0.0.0.0", () => {
  console.log(`Servidor de estado escuchando en el puerto ${PORT}`);
});

const fs = require("fs");
const path = require("path");
const hre = require("hardhat");

async function main() {
  const CadenaCustodia = await hre.ethers.getContractFactory("CadenaCustodia");
  const contrato = await CadenaCustodia.deploy();
  await contrato.waitForDeployment();

  const address = await contrato.getAddress();
  const version = await contrato.VERSION();

  console.log(`Contrato CadenaCustodia (version ${version}) desplegado en: ${address}`);

  // Datos de demostracion: se simula que la aplicacion de gestion documental
  // ya guardo la cadena de custodia de un par de documentos.
  const esV2 = version.startsWith("2");
  const documentosDemo = esV2
    ? [
        { nombre: "Contrato-Servicio-001.pdf", contenido: "contenido-demo-publico", clasificacion: 0 },
        { nombre: "Informe-Auditoria-Interna.pdf", contenido: "contenido-demo-confidencial", clasificacion: 1 },
      ]
    : [
        { nombre: "Contrato-Servicio-001.pdf", contenido: "contenido-demo-publico" },
        { nombre: "Informe-Auditoria-Interna.pdf", contenido: "contenido-demo-confidencial" },
      ];

  for (const doc of documentosDemo) {
    const hashDocumento = hre.ethers.keccak256(hre.ethers.toUtf8Bytes(doc.contenido));
    const tx = esV2
      ? await contrato.registrarCustodia(hashDocumento, doc.nombre, doc.clasificacion)
      : await contrato.registrarCustodia(hashDocumento, doc.nombre);
    await tx.wait();
    console.log(`Custodia registrada para: ${doc.nombre}`);
  }

  const outputPath = path.join(__dirname, "..", "deployed-contract.json");
  fs.writeFileSync(outputPath, JSON.stringify({ address, version }, null, 2));
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title CadenaCustodia (v1)
/// @notice Deja constancia inmutable en blockchain de que la cadena de custodia
/// de un documento (generada en la aplicacion de gestion documental) fue guardada.
/// Esta version NO distingue entre documentos publicos y confidenciales: todo
/// registro es visible para cualquiera que consulte el contrato.
contract CadenaCustodia {
    string public constant VERSION = "1.0.0";

    struct RegistroCustodia {
        bytes32 hashDocumento;
        string nombreDocumento;
        address custodio;
        uint256 timestamp;
    }

    address public administrador;
    RegistroCustodia[] private registros;

    event CustodiaRegistrada(
        uint256 indexed id,
        bytes32 hashDocumento,
        address indexed custodio,
        uint256 timestamp
    );

    constructor() {
        administrador = msg.sender;
    }

    /// @notice Registra que la cadena de custodia de un documento fue guardada.
    /// @param hashDocumento Hash (p.ej. keccak256/SHA-256) del documento gestionado externamente.
    /// @param nombreDocumento Nombre o identificador legible del documento.
    function registrarCustodia(bytes32 hashDocumento, string memory nombreDocumento)
        public
        returns (uint256 id)
    {
        registros.push(
            RegistroCustodia({
                hashDocumento: hashDocumento,
                nombreDocumento: nombreDocumento,
                custodio: msg.sender,
                timestamp: block.timestamp
            })
        );
        id = registros.length - 1;
        emit CustodiaRegistrada(id, hashDocumento, msg.sender, block.timestamp);
    }

    function totalRegistros() public view returns (uint256) {
        return registros.length;
    }

    function obtenerRegistro(uint256 id)
        public
        view
        returns (
            bytes32 hashDocumento,
            string memory nombreDocumento,
            address custodio,
            uint256 timestamp
        )
    {
        require(id < registros.length, "Registro invalido");
        RegistroCustodia storage r = registros[id];
        return (r.hashDocumento, r.nombreDocumento, r.custodio, r.timestamp);
    }
}

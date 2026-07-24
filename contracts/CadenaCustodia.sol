// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title CadenaCustodia (v2)
/// @notice Deja constancia inmutable en blockchain de que la cadena de custodia
/// de un documento (generada en la aplicacion de gestion documental) fue guardada.
/// A diferencia de la v1, esta version clasifica cada registro como PUBLICO o
/// CONFIDENCIAL: el detalle (nombre y hash) de un documento confidencial solo
/// puede ser consultado por su custodio original o por un auditor autorizado;
/// el resto de consultas solo reciben la constancia de existencia del registro.
contract CadenaCustodia {
    string public constant VERSION = "2.0.0";

    enum Clasificacion {
        PUBLICO,
        CONFIDENCIAL
    }

    struct RegistroCustodia {
        bytes32 hashDocumento;
        string nombreDocumento;
        address custodio;
        uint256 timestamp;
        Clasificacion clasificacion;
    }

    address public administrador;
    RegistroCustodia[] private registros;
    mapping(address => bool) public auditoresAutorizados;

    event CustodiaRegistrada(
        uint256 indexed id,
        bytes32 hashDocumento,
        address indexed custodio,
        uint256 timestamp,
        Clasificacion clasificacion
    );
    event AuditorAutorizado(address indexed auditor);

    modifier soloAdministrador() {
        require(msg.sender == administrador, "Solo el administrador puede ejecutar esta accion");
        _;
    }

    constructor() {
        administrador = msg.sender;
        auditoresAutorizados[msg.sender] = true;
    }

    /// @notice Habilita a una direccion para consultar el detalle de registros confidenciales.
    function autorizarAuditor(address auditor) public soloAdministrador {
        auditoresAutorizados[auditor] = true;
        emit AuditorAutorizado(auditor);
    }

    /// @notice Registra que la cadena de custodia de un documento fue guardada,
    /// indicando si el documento es PUBLICO o CONFIDENCIAL.
    function registrarCustodia(
        bytes32 hashDocumento,
        string memory nombreDocumento,
        Clasificacion clasificacion
    ) public returns (uint256 id) {
        registros.push(
            RegistroCustodia({
                hashDocumento: hashDocumento,
                nombreDocumento: nombreDocumento,
                custodio: msg.sender,
                timestamp: block.timestamp,
                clasificacion: clasificacion
            })
        );
        id = registros.length - 1;
        emit CustodiaRegistrada(id, hashDocumento, msg.sender, block.timestamp, clasificacion);
    }

    function totalRegistros() public view returns (uint256) {
        return registros.length;
    }

    /// @notice Para documentos PUBLICOS devuelve siempre nombre y hash completos.
    /// Para documentos CONFIDENCIALES, solo el custodio original o un auditor
    /// autorizado reciben el detalle; cualquier otra direccion solo recibe la
    /// constancia de que el registro existe, sin el nombre ni el hash reales.
    function obtenerRegistro(uint256 id)
        public
        view
        returns (
            string memory nombreDocumento,
            bytes32 hashDocumento,
            address custodio,
            uint256 timestamp,
            Clasificacion clasificacion
        )
    {
        require(id < registros.length, "Registro invalido");
        RegistroCustodia storage r = registros[id];

        bool puedeVerDetalle = r.clasificacion == Clasificacion.PUBLICO
            || msg.sender == r.custodio
            || auditoresAutorizados[msg.sender];

        if (puedeVerDetalle) {
            return (r.nombreDocumento, r.hashDocumento, r.custodio, r.timestamp, r.clasificacion);
        }

        return ("[confidencial: acceso restringido]", bytes32(0), r.custodio, r.timestamp, r.clasificacion);
    }
}

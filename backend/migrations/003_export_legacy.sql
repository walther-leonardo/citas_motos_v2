-- Ejecutar en PostgreSQL desde DBeaver; exportar resultado como CSV UTF-8 con encabezados.
-- La salida contiene datos personales: guardarla fuera del repositorio o en legacy_import/.
-- Solo lectura: no cambia la base legacy.
SELECT
    id_lg,
    "Usuario", "Fecha", "Hora", "Placa", "Modelo", "Nveh",
    "Nombre", "Documento", "Correo", "Telefono",
    "TipoProblema", "SuptipoProblema", "TipoLlamada",
    "Sede", "Comentarios", "FechaRegistro",
    "Edicion", "FechaModificado", "FechaEliminado", "UsuarioEditor"
FROM public.logcitas
ORDER BY id_lg;

# Diagnóstico de la exportación completa de logcitas (2026-12-06)

Solo se publican conteos y categorías; el CSV completo y los datos de contacto
permanecen en `backend/legacy_import/`, fuera de Git.

## Resultado

- Filas: **83 178**, en cuatro sedes: PAN 15 110; SM 22 225;
  SM_MML 23 525; SUR 22 318.
- 82 633 filas sin observaciones; 545 filas distintas con alguna observación.
- ID máximo: 106 338. No se detectaron IDs duplicados, fechas inválidas,
  sedes desconocidas ni filas CSV desplazadas.
- Observaciones: teléfono vacío o marcador (435), hora no interpretable (46),
  documento sobre 24 caracteres (44), nombre vacío o marcador (23),
  nombre sobre 180 caracteres (1), placa vacía o marcador (4),
  placa sobre 24 caracteres (2). Una fila puede tener más de un problema.
- Las 46 horas no interpretables son exactamente el marcador `vacio`.
- Máximos observados: documento 1185 caracteres, nombre 223, placa 36.
- En esta exportación no se encontraron valores no vacíos en
  FechaEliminado, FechaModificado, Edicion o UsuarioEditor.

## Decisiones para preparar la importación

1. Consulta de `backend/migrations/005_check_missing_legacy_times.sql` verificada:
   las 46 citas tienen `vacio` tanto en logcitas como en calendario.
   Se importan con `scheduled_time = NULL`, conservando la fecha y el texto
   original `vacio`; no ocupan casillas del planner.
2. Preservar campos faltantes como faltantes y conservar los textos largos
   completos en un registro de excepción o en columnas de historial adecuadas.
   No truncar documentos, nombres ni placas.
3. Conservar los IDs de origen en una columna de referencia. Existen al menos
   coincidencias entre IDs legacy y IDs observados en citas de prueba v2
   (30002, 90001, 90002, 90005); el importador debe asignar nuevos IDs
   internos a los casos que colisionen, sin borrar citas v2 ni perder la
   correspondencia con id_lg. Determinar las colisiones exactas contra TiDB
   justo antes de importar.
4. Ejecutar primero la previsualización local del importador. La carga se hace
   en lotes verificables e idempotentes mediante el ID legacy; comparar
   conteos por sede y estado antes de decidir el corte. El historial puede
   haber cambiado desde este diagnóstico.

No se ha escrito ninguna cita legacy en TiDB. La verificación sin conexión del
importador transformó las 83 178 filas, mantuvo las 46 horas nulas y los 44
valores largos de Documento en un campo histórico adicional. Falta ejecutar
la migración del esquema y la previsualización con conexión a TiDB.

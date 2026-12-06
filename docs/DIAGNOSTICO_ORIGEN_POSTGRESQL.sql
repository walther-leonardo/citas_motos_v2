-- Diagnóstico SOLO LECTURA para PostgreSQL (DBeaver).
-- No devuelve nombres, documentos, teléfonos, correos, placas ni comentarios.
-- Ejecutar por bloques y compartir únicamente los resultados agregados.

-- 1) Volumen de tablas relevantes.
SELECT 'logcitas' AS tabla, COUNT(*) AS filas FROM public.logcitas
UNION ALL SELECT 'calendario', COUNT(*) FROM public.calendario
UNION ALL SELECT 'horario', COUNT(*) FROM public.horario
UNION ALL SELECT 'sedes', COUNT(*) FROM public.sedes
ORDER BY tabla;

-- 2) Completitud y estados agregados en logcitas.
SELECT
    COUNT(*) AS total_citas,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Placa"), '') IS NULL) AS placa_vacia,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Nombre"), '') IS NULL) AS nombre_vacio,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Telefono"), '') IS NULL) AS telefono_vacio,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Documento"), '') IS NULL) AS documento_vacio,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Sede"), '') IS NULL) AS sede_vacia,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Fecha"), '') IS NULL) AS fecha_agendada_vacia,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Hora"), '') IS NULL) AS hora_agendada_vacia,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("FechaRegistro"), '') IS NULL) AS fecha_registro_vacia,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("FechaEliminado"), '') IS NOT NULL) AS canceladas_segun_fechaeliminado,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("FechaModificado"), '') IS NOT NULL) AS con_fecha_modificado,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("Edicion"), '') IS NOT NULL) AS con_edicion,
    COUNT(*) FILTER (WHERE NULLIF(BTRIM("UsuarioEditor"), '') IS NOT NULL) AS con_usuario_editor,
    COUNT(*) FILTER (
        WHERE NULLIF(BTRIM("Edicion"), '') IS NOT NULL
          AND NULLIF(BTRIM("UsuarioEditor"), '') IS NOT NULL
          AND BTRIM("Edicion") <> BTRIM("UsuarioEditor")
    ) AS edicion_usuario_editor_distintos
FROM public.logcitas;

-- 3) Integridad del enlace calendario.Idlog -> logcitas.id_lg.
WITH calendario_por_id AS (
    SELECT "Idlog", COUNT(*) AS cantidad
    FROM public.calendario
    WHERE "Idlog" IS NOT NULL
    GROUP BY "Idlog"
),
duplicados AS (
    SELECT COUNT(*) AS ids_con_multiples_filas
    FROM calendario_por_id
    WHERE cantidad > 1
)
SELECT
    (SELECT COUNT(*) FROM public.calendario) AS filas_calendario,
    (SELECT COUNT(*) FROM public.calendario WHERE "Idlog" IS NULL) AS calendario_sin_idlog,
    (SELECT COUNT(*)
       FROM public.calendario c
       LEFT JOIN public.logcitas l ON l.id_lg = c."Idlog"
      WHERE c."Idlog" IS NOT NULL AND l.id_lg IS NULL) AS calendario_con_idlog_huerfano,
    (SELECT ids_con_multiples_filas FROM duplicados) AS ids_log_con_multiples_filas_calendario,
    (SELECT COUNT(*) FROM public.logcitas l
      WHERE NOT EXISTS (
          SELECT 1 FROM public.calendario c WHERE c."Idlog" = l.id_lg
      )) AS citas_sin_fila_calendario
;

-- 4) Diferencias de valores duplicados entre calendario y logcitas.
-- Las diferencias de fecha son textuales; distintos formatos pueden representar el mismo día.
SELECT
    COUNT(*) AS filas_con_enlace_valido,
    COUNT(*) FILTER (
        WHERE NULLIF(BTRIM(c."Sede"), '') IS DISTINCT FROM NULLIF(BTRIM(l."Sede"), '')
    ) AS sede_distinta,
    COUNT(*) FILTER (
        WHERE NULLIF(BTRIM(c."Fecha"), '') IS DISTINCT FROM NULLIF(BTRIM(l."Fecha"), '')
    ) AS fecha_textual_distinta,
    COUNT(*) FILTER (
        WHERE NULLIF(BTRIM(c."Hora"), '') IS DISTINCT FROM NULLIF(BTRIM(l."Hora"), '')
    ) AS hora_distinta,
    COUNT(*) FILTER (
        WHERE NULLIF(BTRIM(c."Placa"), '') IS DISTINCT FROM NULLIF(BTRIM(l."Placa"), '')
    ) AS placa_distinta
FROM public.calendario c
JOIN public.logcitas l ON l.id_lg = c."Idlog";

-- 5) Valores únicos de sedes. Solo devuelve nombres de sedes, no datos de clientes.
SELECT 'sedes' AS origen, BTRIM("Sede") AS valor, COUNT(*) AS frecuencia
FROM public.sedes
WHERE NULLIF(BTRIM("Sede"), '') IS NOT NULL
GROUP BY BTRIM("Sede")
UNION ALL
SELECT 'logcitas', BTRIM("Sede"), COUNT(*)
FROM public.logcitas
WHERE NULLIF(BTRIM("Sede"), '') IS NOT NULL
GROUP BY BTRIM("Sede")
UNION ALL
SELECT 'calendario', BTRIM("Sede"), COUNT(*)
FROM public.calendario
WHERE NULLIF(BTRIM("Sede"), '') IS NOT NULL
GROUP BY BTRIM("Sede")
ORDER BY origen, valor;

-- 6) Calidad agregada de Nveh. No lista valores crudos porque algunos pueden
-- parecer identificadores, placas o modelos.
SELECT
    CASE
        WHEN NULLIF(BTRIM("Nveh"), '') IS NULL THEN 'vacio'
        WHEN BTRIM("Nveh") IN ('.', '..', '-') THEN 'marcador_sin_dato'
        ELSE 'otro_valor'
    END AS categoria,
    COUNT(*) AS filas,
    COUNT(DISTINCT BTRIM("Nveh")) AS valores_distintos
FROM public.logcitas
GROUP BY categoria
ORDER BY categoria;

-- 7) Configuración legacy de horario (agrupada, sin citas ni datos personales).
SELECT BTRIM("Ri") AS inicio, BTRIM("Rf") AS fin,
       BTRIM("Rh") AS etiqueta, BTRIM("Status") AS estado,
       COUNT(*) AS frecuencia
FROM public.horario
GROUP BY BTRIM("Ri"), BTRIM("Rf"), BTRIM("Rh"), BTRIM("Status")
ORDER BY inicio, fin, estado
LIMIT 200;

-- 8) Formatos superficiales de fechas. Esto no valida si cada fecha existe en el calendario.
WITH campos_fecha AS (
    SELECT 'Fecha' AS campo, "Fecha" AS valor FROM public.logcitas
    UNION ALL SELECT 'FechaRegistro', "FechaRegistro" FROM public.logcitas
    UNION ALL SELECT 'FechaModificado', "FechaModificado" FROM public.logcitas
    UNION ALL SELECT 'FechaEliminado', "FechaEliminado" FROM public.logcitas
),
clasificado AS (
    SELECT campo, BTRIM(valor) AS valor,
        CASE
            WHEN NULLIF(BTRIM(valor), '') IS NULL THEN 'vacio'
            WHEN BTRIM(valor) ~ '^\d{4}-\d{2}-\d{2}$' THEN 'yyyy-mm-dd'
            WHEN BTRIM(valor) ~ '^\d{1,2}/\d{1,2}/\d{4}$' THEN 'd/m/yyyy'
            WHEN BTRIM(valor) ~ '^\d{1,2}-\d{1,2}-\d{4}$' THEN 'd-m-yyyy'
            ELSE 'otro_formato'
        END AS formato
    FROM campos_fecha
)
SELECT campo, formato, COUNT(*) AS filas
FROM clasificado
GROUP BY campo, formato
ORDER BY campo, formato;

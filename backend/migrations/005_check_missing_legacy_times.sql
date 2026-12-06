-- Solo lectura en PostgreSQL legacy. No devuelve nombres ni datos de contacto.
-- Investiga las 46 citas cuya Hora en logcitas es el marcador 'vacio'.
-- Ejecutar en DBeaver; compartir el resultado para decidir recuperación.
SELECT
    l.id_lg,
    l."Fecha" AS fecha_logcitas,
    l."Hora" AS hora_logcitas,
    c."Fecha" AS fecha_calendario,
    c."Hora" AS hora_calendario,
    CASE
        WHEN c."Idlog" IS NULL THEN 'sin_calendario'
        WHEN NULLIF(BTRIM(c."Hora"), '') IS NULL
          OR LOWER(BTRIM(c."Hora")) IN ('vacio', '.', '-', 'null')
          THEN 'calendario_sin_hora'
        ELSE 'calendario_con_hora'
    END AS recuperacion
FROM public.logcitas AS l
LEFT JOIN public.calendario AS c ON c."Idlog" = l.id_lg
WHERE LOWER(BTRIM(l."Hora")) = 'vacio'
ORDER BY l.id_lg;

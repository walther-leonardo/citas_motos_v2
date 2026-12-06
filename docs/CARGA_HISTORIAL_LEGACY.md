# Carga controlada del historial de logcitas

El CSV completo contiene datos personales y permanece en
`backend/legacy_import/logcitas.csv` (ignorado por Git).
La lectura offline del archivo exportado el 6 de diciembre de 2026 dio
83 178 filas, incluidas 46 con hora desconocida. Se preservan como historial
con hora NULL; no ocupan cupo en el planner. Las citas nuevas siguen exigiendo
hora desde el API.

## Horarios antiguos de 15 minutos

El importador conserva la hora real de cada cita (por ejemplo, 08:15).
No redondea a 08:00 ni a 08:20: así se evita falsificar el registro.
La configuración de 20 minutos solo determina los tramos disponibles para
citas nuevas. En el planner, una cita antigua de 08:15 se muestra dentro
del tramo 08:00–08:20; al abrirla se ve su hora original. Disponibilidad,
reservas y confirmación cuentan todas las citas del tramo, aunque sus horas
antiguas no coincidan con el inicio del tramo nuevo.

El CSV verificado contiene 47 citas futuras (7–12 de diciembre de 2026)
en San Miguel y Surquillo. Cinco tramos agrupan más de dos citas antiguas:
quedarán visibles con sobrecupo y sin capacidad para reservar nuevas citas.
Las citas existentes fuera del horario configurado o en días cerrados se
conservan y aparecen como no reservables. Revisar estas 47 citas en el
planner tras la carga, especialmente las del 8 de diciembre, si la sede
está marcada como cerrada.


## Preparar el esquema (TiDB de desarrollo)

Antes de reiniciar el backend actualizado, ejecutar una vez
`backend/migrations/006_legacy_history.sql` en el SQL Editor de TiDB.
No modifica citas ni horarios actuales: permite hora NULL en históricos,
amplía nombre/placa, añade ID de origen y un campo para documentos extensos.
Cada ALTER es independiente: si falla una sentencia, detenerse e inspeccionar
el esquema; no volver a ejecutar todo el archivo.

## Previsualización (sin escrituras)

Desde `backend`, con el entorno virtual activo:

```powershell
python migrations/import_legacy.py --csv legacy_import/logcitas.csv --out legacy_import/reporte/preflight_offline.json --offline
```

No requiere TiDB. Después de aplicar 006, consultar también las colisiones
reales con las citas v2 en TiDB, todavía sin escribir:

```powershell
python migrations/import_legacy.py --csv legacy_import/logcitas.csv --out legacy_import/reporte/preflight_tidb.json
```

Compartir solo `preflight_tidb.json`; informa cuántas filas están pendientes,
cuántos IDs legacy coinciden con IDs v2 y el SHA-256 del CSV. Este archivo no
contiene datos de clientes. No compartir `logcitas.csv`.

## Aplicar y conciliar (cuando se apruebe el preflight)

Detener escrituras de la API y respaldar TiDB. Usar el mismo CSV verificado.
El modo `--apply` requiere el SHA-256 emitido en el preflight y el nombre
exacto de la base de destino, para evitar cargar un archivo o base diferente:

```powershell
python migrations/import_legacy.py --csv legacy_import/logcitas.csv --out legacy_import/reporte/carga.json --apply --expected-sha256 <SHA256_DEL_PREFLIGHT> --database citas_motos_v2
```

Las filas ya importadas se detectan por `legacy_id_lg`, de modo que una
reanudación no inserta duplicados. Los IDs históricos libres siguen siendo
el ID visible; únicamente los que ya pertenecen a una cita v2 reciben un
ID nuevo por encima del máximo y mantienen su `legacy_id_lg` original.
No usar a la vez la aplicación para crear citas durante la carga. Al terminar,\nel importador ejecuta `ALTER TABLE appointments AUTO_INCREMENT = 0` para\nlimpiar la caché de IDs automáticos de TiDB antes de reabrir la API.\nSi falla o se interrumpe tras insertar algunos lotes, mantener la API detenida\ny repetir el mismo comando: omitirá los `legacy_id_lg` ya presentes y\nejecutará el ajuste de IDs al finalizar. Si ese ajuste falla otra vez,\nejecutar manualmente `ALTER TABLE appointments AUTO_INCREMENT = 0;` en\nTiDB antes de volver a crear citas. No usar `FORCE`.

Verificaciones en TiDB:

```sql
SELECT COUNT(*) AS historicas,
       COUNT(DISTINCT legacy_id_lg) AS ids_legacy,
       SUM(scheduled_time IS NULL) AS sin_hora,
       SUM(id <> legacy_id_lg) AS ids_remapeados
FROM appointments
WHERE legacy_id_lg IS NOT NULL;

SELECT b.code, COUNT(*) AS historicas
FROM appointments a JOIN branches b ON b.id = a.branch_id
WHERE a.legacy_id_lg IS NOT NULL
GROUP BY b.code ORDER BY b.code;
```

Esperado para el CSV actual: 83 178 históricas; 83 178 IDs legacy únicos;
46 sin hora; PAN 15 110, SM 22 225, SM_MML 23 525, SUR 22 318.
El preflight conectado actual indica cinco IDs remapeados. Las cinco citas\nv2 anteriores siguen conservando su propio ID; su equivalente histórico\nqueda vinculado por `legacy_id_lg`.
Comparar además muestras por fecha/sede y comprobar en búsqueda y Excel.
La importación no crea datos de contacto faltantes: las cadenas vacías
representan ausencia; los documentos largos se guardan completos en
`legacy_document_number_raw`.

Si la fuente PostgreSQL recibe citas nuevas entre la exportación y el corte,
hacer una nueva exportación y repetir el preflight. Nunca mezclar los
conteos de dos archivos distintos.

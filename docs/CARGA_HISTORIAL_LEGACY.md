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

## Simulación de la primera carga y reemplazo posterior

Esta primera carga se hace únicamente en la base **de desarrollo**. Conservar
el CSV original y su SHA-256. Revisar en el planner, búsqueda y exportación:
las horas de 15 minutos no se redondean. No editar, cancelar ni reprogramar
citas importadas durante esta simulación: los cambios generan auditoría o
referencias que impiden su retirada automática. Sí se pueden probar esas
acciones con las citas v2 creadas para pruebas.

El siguiente comando sirve **solo para diagnosticar o retirar el CSV legacy**
si se quisiera conservar las citas v2. Para el corte operativo acordado,
se retirarán también las citas v2 de práctica y sus auditorías; no añadir
`--apply` a este comando como única limpieza.

Cuando llegue la tabla de conversión, detener la API y verificar el respaldo.
Se puede inspeccionar la cohorte del CSV original con:

```powershell
python migrations/remove_legacy_trial.py --csv legacy_import/logcitas.csv --expected-sha256 95816e865cf44387b7cb7357815ad66147f1c154f6f87da9e785676335b4b45d --database citas_motos_v2 --expected-count 83178
```

Comprobar que `filas_a_retirar` sea 83178, y auditorías y dependencias cero.
Después, con la API aún detenida, añadir `--apply` al mismo comando.
El script solo borra filas cuyo `legacy_id_lg` pertenezca al CSV verificado;
se detiene si detecta otras filas históricas, ediciones, auditorías o
reprogramaciones. Las citas v2 (con `legacy_id_lg` nulo) permanecen.
Conciliar `SELECT COUNT(*) FROM appointments WHERE legacy_id_lg IS NOT NULL;`
(debe ser cero) y conservar el reporte de la primera carga. Preparar un CSV
convertido con diagnóstico y SHA nuevos antes de una nueva carga. Si la
administradora aporta una tabla de conversión, no asumir que cada mapeo
mantiene el cupo: validar conflictos por sede, fecha y tramo de 20 minutos.

## Corte operativo tras la práctica del lunes

1. Hasta el corte, las teleoperadoras siguen creando las citas reales en la
   web antigua. La carga del 6 de diciembre es solo una simulación: **no
   reemplaza la fuente del día del corte**. Las citas nuevas hechas en v2
   durante la práctica también son de prueba. Conservar el conteo inicial y
   los reportes de la simulación para poder reconocer toda esta cohorte.
2. Recibir la tabla de conversión y verificar si mapea citas individuales o
   tramos por sede, fecha y hora; no inferir desplazamientos de horarios ni
   sobreescribir citas sin un mapeo explícito. Validar que los cupos en los
   nuevos tramos de 20 minutos no excedan la capacidad.
3. Al decidir el corte, detener las escrituras en **ambas** aplicaciones.
   Exportar una copia nueva y completa de logcitas desde la web antigua:
   debe incluir las citas registradas después del CSV usado en la simulación.
   Guardar el archivo original y su hash antes de transformarlo.
4. Con la API v2 detenida, un respaldo verificado y el nuevo CSV listo,
   retirar **todas** las citas de este entorno de práctica: tanto las
   importadas como las creadas manualmente en v2. Hay que borrar primero
   auditorías vinculadas y respetar la relación de reprogramaciones;
   `remove_legacy_trial.py` por sí solo NO hace esta limpieza completa.
   No ejecutar `DROP TABLE` ni borrar usuarios, horarios, sedes o catálogo.
   Confirmar `COUNT(*) = 0` en `appointments` y `appointment_audit`; generar
   un CSV convertido, comparar conteos, sedes e IDs contra la exportación
   reciente, y ejecutar preflight antes de aplicar la carga definitiva. Las
   citas ya pasadas conservan su hora histórica de 15 minutos; la conversión
   explícita se aplica solo a las citas futuras afectadas por el nuevo
   horario, guardando el valor original en el campo legacy.
5. Revisar las próximas citas por sede en el planner y contrastarlas con la
   web antigua; confirmar disponibilidad y búsqueda. **Solo entonces**
   habilitar el agendamiento real en v2. No borrar tablas de esquema, usuarios,
   horarios o catálogos; la limpieza se limita a la cohorte de prueba.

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
No usar a la vez la aplicación para crear citas durante la carga. Al terminar,
el importador ejecuta `ALTER TABLE appointments AUTO_INCREMENT = 0` para
limpiar la caché de IDs automáticos de TiDB antes de reabrir la API.
Si falla o se interrumpe tras insertar algunos lotes, mantener la API detenida
y repetir el mismo comando: omitirá los `legacy_id_lg` ya presentes y
ejecutará el ajuste de IDs al finalizar. Si ese ajuste falla otra vez,
ejecutar manualmente `ALTER TABLE appointments AUTO_INCREMENT = 0;` en
TiDB antes de volver a crear citas. No usar `FORCE`.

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
El preflight conectado actual indica cinco IDs remapeados. Las cinco citas
v2 anteriores siguen conservando su propio ID; su equivalente histórico
queda vinculado por `legacy_id_lg`.
Comparar además muestras por fecha/sede y comprobar en búsqueda y Excel.
La importación no crea datos de contacto faltantes: las cadenas vacías
representan ausencia; los documentos largos se guardan completos en
`legacy_document_number_raw`.

Si la fuente PostgreSQL recibe citas nuevas entre la exportación y el corte,
hacer una nueva exportación y repetir el preflight. Nunca mezclar los
conteos de dos archivos distintos.

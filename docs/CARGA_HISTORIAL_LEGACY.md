# Recarga completa del historial legacy

Guía principal para repetir las etapas de limpieza y carga después de las pruebas. El estado de cada ejecución y la evidencia están en `AVANCE_CITAS_MOTOS_V2.md`. Los conteos, fechas, IDs y hashes anteriores no son parámetros reutilizables.

## Modalidades y límites

**A. Recarga para corte operativo (recomendada):** retirar todas las citas de prueba de v2, importadas y manuales, sus auditorías y reservas temporales. Preservar superadministrador, usuarios operativos aprobados, horarios, cierres, campañas, opciones del formulario, catálogo, sedes, roles e integraciones. Cargar una exportación nueva y completa de PostgreSQL.

**B. Reinicio amplio:** además de A, retirar o reiniciar únicamente cuentas de prueba, campañas, horarios u opciones que el usuario identifique expresamente. Antes de actuar, listar los IDs/elementos a retirar, los que se conservan y la configuración final, y confirmar esa lista concreta. Mantener siempre el superadministrador original con contraseña/permisos intactos y todos los elementos aprobados. Repetir «limpieza y carga» NO autoriza B por defecto.

Si hay citas reales creadas exclusivamente en v2, **detener la limpieza y resolver su preservación**: el CSV antiguo puede no contenerlas. El ID legacy nulo identifica el origen v2, pero no distingue práctica de operación real. Revisar también ediciones, cancelaciones y reprogramaciones de citas importadas si v2 pudo usarse realmente.

**Respaldos:** el usuario autorizó expresamente este ciclo de pruebas y su repetición al terminar las pruebas con teleoperadoras **sin respaldos del destino**. No crearlos, exigirlos ni volver a solicitar confirmación mientras se mantenga ese alcance. Conservar cada CSV y su hash como insumos. Esta autorización no cubre la eliminación de citas reales exclusivas de v2. La decisión posterior sustituye las antiguas instrucciones de respaldo obligatorio.

**Horas:** preservar las horas originales de TODAS las citas, incluidas las futuras. No convertir ni redondear. Los tramos de 20 minutos se aplican a nuevas reservas: una cita histórica de 08:15 conserva 08:15 y ocupa el tramo 08:00–08:20. Conservar sobrecupos, citas fuera de horario e históricos sin hora; no inventar datos. No migrar usuarios ni contraseñas legacy ni modificar PostgreSQL.

## Herramientas

- `003_export_legacy.sql`: SELECT de `public.logcitas` para DBeaver.
- `preview_legacy.py`: diagnóstico agregado de CSV y excepciones sin datos de contacto.
- `import_legacy.py`: preflight offline/conectado; solo escribe con `--apply`.
- `reset_trial_appointments.py`: previsualización por defecto; con confirmaciones explícitas retira SOLO citas, auditorías y reservas, en una transacción. Preserva toda la configuración y verifica el resultado tras COMMIT. No crea backups ni importa.
- `reconcile_legacy.py`: compara cada una de las 25 columnas importadas, IDs, conteos, sedes y horas contra el mismo CSV, sin escribir en TiDB. Reporta diferencias sin publicar registros.
- `remove_legacy_trial.py` solo retira una cohorte histórica y conserva citas v2: **no sirve para el reset completo A**.
- Los scripts locales fechados de `legacy_import/reporte/` contienen decisiones, IDs, hashes y conteos antiguos: NO usarlos como procedimiento reutilizable ni ejecutarlos para verificar resultados.

CSV, Excel, reportes y cualquier material privado quedan dentro de `backend/legacy_import/`, ignorado por Git. Scripts reutilizables y pruebas se guardan en rutas versionables y deben incluirse en el commit autorizado del procedimiento. No copiar `.env`, contraseñas, tokens o registros de clientes al chat/documentos/Git.

## Secuencia de ejecución futura (no ejecutar durante el cierre actual)

### 1–3. Confirmar alcance, política de respaldo y pausa

1. Releer el avance, revisar Git y archivos, y consultar TiDB en modo lectura. Confirmar el nombre exacto de base, modalidad, qué configuración operativa se conserva y si legacy sigue recibiendo citas o v2 ya tiene actividad real. No deducirlo de una pausa anterior.
2. Registrar que se aplica la omisión de backups autorizada para este ciclo; no crear respaldo del destino. Si aparecen datos reales exclusivos de v2, detenerse y resolverlos antes de seguir.
3. Para el corte, pausar escrituras en **ambas** aplicaciones y sus integraciones. Confirmar que no haya operaciones en curso; mantener esa pausa hasta completar carga y validación. La herramienta no detiene APIs ni sustituye esta pausa.

### 4–5. Exportar con DBeaver y conservar la fuente

En PowerShell, desde el proyecto (usar su entorno existente):

```powershell
Set-Location 'C:\Users\walth\Documents\FlutterProjects\citas_motos_v2\backend'
$ErrorActionPreference = 'Stop'
$pythonExe = (Resolve-Path '..\.venv\Scripts\python.exe').Path
$dbName = 'citas_motos_v2' # Verificar contra el destino real; no asumirlo.
$runTag = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([datetime]::UtcNow, 'SA Pacific Standard Time').ToString('yyyyMMdd_HHmmss')
$runDir = Join-Path 'legacy_import' $runTag
New-Item -ItemType Directory -Path $runDir | Out-Null
$csvPath = Join-Path $runDir 'logcitas.csv'
Join-Path (Get-Location).Path $csvPath
```

En DBeaver, conexión PostgreSQL legacy de Azure:

1. Abrir `backend/migrations/003_export_legacy.sql` en el editor SQL de esa conexión y ejecutar su SELECT, sin editar el origen.
2. En la cuadrícula del resultado, **Exportar datos → CSV**. Exportar todas las filas de la consulta, no solo la página cargada ni una selección.
3. Elegir UTF-8, encabezados, separador coma y entrecomillado CSV estándar. Guardar en la ruta completa que imprimió PowerShell. No cambiar horas, fechas ni marcadores vacíos en Excel.
4. Confirmar fin de la exportación; dejar el archivo original intacto. La fuente debe incluir todo lo registrado hasta la pausa.

```powershell
$csvHash = (Get-FileHash -LiteralPath $csvPath -Algorithm SHA256).Hash.ToLowerInvariant()
$csvHash | Set-Content -LiteralPath (Join-Path $runDir 'source.sha256') -Encoding ascii
```

Un archivo nuevo implica un hash, diagnóstico y autorización de alcance nuevos. No sobrescribir el CSV de una carga en curso.

### 6. Validar antes de borrar (solo lectura)

Ejecutar en la misma terminal, desde `backend`:

```powershell
& $pythonExe migrations/preview_legacy.py --csv $csvPath --out (Join-Path $runDir 'diagnostico')
if ($LASTEXITCODE -ne 0) { throw 'Fallo el diagnostico CSV' }
& $pythonExe migrations/import_legacy.py --csv $csvPath --out (Join-Path $runDir 'preflight_offline.json') --offline
if ($LASTEXITCODE -ne 0) { throw 'Fallo la preparacion offline; no limpiar' }
& $pythonExe migrations/import_legacy.py --csv $csvPath --out (Join-Path $runDir 'preflight_tidb.json') --database $dbName
if ($LASTEXITCODE -ne 0) { throw 'Fallo el preflight conectado; no limpiar' }
& $pythonExe migrations/reset_trial_appointments.py --csv $csvPath --expected-sha256 $csvHash --database $dbName --out (Join-Path $runDir 'reset_preview.json')
if ($LASTEXITCODE -ne 0) { throw 'Fallo la previsualizacion de limpieza' }
```

Revisar `summary.json`, `issues.csv` y los preflight: filas, sedes, fechas, IDs, faltantes y longitud de campos. El diagnóstico descriptivo no autoriza descartar filas; el importador estricto debe aceptar TODAS. Los documentos extensos se preservan completos en `legacy_document_number_raw`. Placa/nombre/teléfono faltantes permanecen ausentes en históricos. Las nuevas citas siguen sus validaciones normales.

Detenerse ante archivo vacío/irregular, encabezados duplicados, IDs inválidos/duplicados, sede/fecha/hora no reconocida, texto incompatible o metadatos de edición/cancelación que el importador actual no soporta. Revisar el mapeo, sin descartar filas ni inventar datos. Si faltan columnas del esquema 006, inspeccionar el esquema real: NO ejecutar automáticamente todas las migraciones ni repetir ALTER ya aplicados.

`reset_preview.json` contiene los conteos a retirar, cantidad de citas origen v2, tablas preservadas y `state_sha256`. Esta huella vincula la aprobación al contenido actual de TODAS las tablas; cualquier cambio obliga a revisar otra previsualización. No es un backup. El preflight anterior a la limpieza puede mostrar ya importadas o colisiones: no equivale a la conciliación de la nueva carga.

### 7–8. Confirmar y limpiar según modalidad

Presentar al usuario la base, CSV/hash, conteos a retirar, citas v2 a clasificar y lista preservada. Confirmar que TODAS las citas actuales son de prueba y que ambas aplicaciones siguen sin escrituras. Si hay alguna real exclusiva de v2, detenerse. Para B, confirmar además la lista exacta de configuración a retirar/conservar.

**A, solo tras esa confirmación:**

```powershell
$reviewedState = (Get-Content -Raw -LiteralPath (Join-Path $runDir 'reset_preview.json') | ConvertFrom-Json).state_sha256
& $pythonExe migrations/reset_trial_appointments.py --csv $csvPath --expected-sha256 $csvHash --database $dbName --out (Join-Path $runDir 'reset_apply.json') --apply --expected-state-sha256 $reviewedState --writers-stopped --all-appointments-are-test
if ($LASTEXITCODE -ne 0) { throw 'Limpieza no confirmada; inspeccionar estado y reporte sin repetirla' }
```

Las opciones de pausa y pruebas son afirmaciones humanas, no comprobaciones automáticas de la naturaleza de las citas. La herramienta valida el destino y archivo, detecta dependencias externas no previstas y rechaza cambios desde el preview. Borra auditorías y reservas, retira enlaces de reprogramación y elimina todas las citas dentro de una transacción, sin DROP ni desactivar restricciones. Esperado tras COMMIT: cero citas, auditorías y reservas; configuración intacta. Conserva identidad/contraseña/permisos del superadministrador.

**B:** usar A para las citas; la limpieza de configuración es un paso adicional específico de la lista aprobada. Inventariar IDs y referencias actuales; preparar SQL o una acción puntual revisable que preserve el superadministrador y las aprobaciones del equipo, use transacción, respete dependencias y compruebe después el resultado. No existe un comando genérico para borrar usuarios/configuración. No reutilizar los IDs ni horarios fechados del ensayo anterior. Si no está definida la lista, ejecutar solo la previsualización y pedir esa decisión; no convertir A en B.

### 9. Importar el MISMO archivo validado

Mantener la pausa. Verificar nuevamente hash, base y destino vacío tras A (o estado conocido si se reanuda una carga). No mezclar archivos ni crear citas mientras carga:

```powershell
if ((Get-FileHash -LiteralPath $csvPath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $csvHash) { throw 'El CSV cambio' }
& $pythonExe migrations/import_legacy.py --csv $csvPath --out (Join-Path $runDir 'carga.json') --apply --expected-sha256 $csvHash --database $dbName
if ($LASTEXITCODE -ne 0) { throw 'Carga interrumpida; mantener pausa e inspeccionar sin repetir reset' }
```

Después de un destino vacío se esperan todos los IDs originales y cero remapeos. El importador carga lotes de 300 filas y, al finalizar, ejecuta `ALTER TABLE appointments AUTO_INCREMENT = 0` para vaciar la caché de asignación de TiDB. No usar FORCE ni asumir que un informe antiguo prueba que terminó el ajuste.

### 10. Conciliar sin escrituras

```powershell
& $pythonExe migrations/reconcile_legacy.py --csv $csvPath --expected-sha256 $csvHash --database $dbName --out (Join-Path $runDir 'conciliacion.json')
if ($LASTEXITCODE -ne 0) { throw 'Hay diferencias: revisar antes de habilitar operacion' }
```

Esperado: `coincide_completamente=true`, filas idénticas = filas del CSV = filas del destino; ningún faltante, duplicado o extra, columnas sin diferencias y sedes coincidentes. Se comparan IDs y TODAS las columnas importadas, incluidas horas originales y textos legacy. Calcular todo desde la exportación de esa ejecución, nunca fijar 83 716 ni otro conteo anterior. Si hubo actividad posterior, explicar las diferencias y decidir su tratamiento; no restaurar conteos automáticamente.

Consultas auxiliares en TiDB/DBeaver (solo lectura):

```sql
SELECT COUNT(*) AS total, COUNT(DISTINCT legacy_id_lg) AS ids_legacy,
       SUM(legacy_id_lg IS NULL) AS creadas_v2,
       SUM(scheduled_time IS NULL) AS sin_hora,
       SUM(legacy_id_lg IS NOT NULL AND id <> legacy_id_lg) AS remapeadas
FROM appointments;
SELECT b.code, COUNT(*) AS citas FROM appointments a
JOIN branches b ON b.id = a.branch_id GROUP BY b.code ORDER BY b.code;
SELECT COUNT(*) AS auditorias FROM appointment_audit;
SELECT COUNT(*) AS reservas FROM slot_holds;
```

### 11–12. HTTP/interfaz y reapertura

En la web v2, el usuario realiza el login de superadministrador (nunca compartir contraseña o token). Verificar:

- Planner por sede y detalle de una cita importada: fecha/hora real coincidente con el CSV, incluidos minutos intermedios. Históricos sin hora siguen en búsqueda/Excel, no ocupan cupos en el planner.
- Buscar una cita existente por placa/documento/teléfono y nombre; abrir detalle e historial sin guardar cambios.
- Exportar Excel con filtros de fecha de creación y de agendamiento independientes, por separado y combinados; contrastar IDs/fechas y conteos con TiDB. Revisar también rangos inválidos. Guardar archivos privados fuera de Git.
- Usuarios, campañas y horarios reflejan lo acordado para A o B; comprobar el acceso del administrador. No cambiar configuración ni crear cuentas/citas para esta verificación sin anunciar su alcance y retirada.
- Tramos con sobrecupo importado: todas las citas visibles con sus horas, cero plazas nuevas y sin posibilidad de reservar en el tramo. No intentar crear una reserva para demostrarlo si eso pudiera modificar datos.
- API publicada: salud y conexión a BD correctas; rutas protegidas rechazan llamadas sin token. La interfaz autenticada debe cargar datos sin errores de HTTP/CORS. Las pruebas de funciones Python no sustituyen esto.

Solo reabrir escrituras de v2 tras conciliación y validación; registrar autorización, hora y resultado. Mantener legacy sin nuevas escrituras después del corte para evitar divergencia. No retirar Azure hasta validar operación y alcance de retirada; no desplegar por el solo hecho de recargar datos.

## Recuperación ante interrupciones

- Leer reportes y consultar estado real antes de reintentar. NO repetir un reset porque figure como último paso del avance.
- Si la limpieza falla antes de COMMIT, verificar que la transacción se revirtió. Si hay pérdida de conexión cerca del COMMIT, el estado es desconocido hasta consultarlo. Si el reporte dice `commit_terminado_verificacion_pendiente_no_repetir_limpieza`, revisar conteos y configuración; no volver a borrar por falta del mensaje final.
- Si la carga quedó parcial: mantener pausa, verificar mismo archivo/hash/base, IDs presentes, filas faltantes y configuración preservada. Usar preflight y conciliación; esperar diferencias por carga parcial. No cambiar CSV ni repetir limpieza.
- Repetir SOLO el comando de importación con el mismo CSV/hash/base. Omite los `legacy_id_lg` presentes; no duplica filas. Esto no verifica ni corrige el contenido de filas ya existentes: conciliar antes/después y detenerse si hay discrepancias o actividad ajena a la carga.
- Si solo falló el ajuste de caché, inspeccionar primero; el mismo importador vuelve a intentarlo. Si persiste, ejecutar expresamente `ALTER TABLE appointments AUTO_INCREMENT = 0;` en el destino verificado antes de reabrir escrituras. No hacerlo durante el cierre actual.
- Si aparecen citas reales exclusivas de v2 o cambios no explicados, detener la limpieza y resolver su preservación con el usuario. No usar borrado forzado ni restaurar conteos antiguos.

## Pruebas del procedimiento sin tocar TiDB

Desde la raíz del repositorio:

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s backend/tests -v
```

Las pruebas usan SQLite en memoria y CSV sintéticos temporales: verifican relaciones, rechazo de previews obsoletos, preservación de configuración, CSV irregular y conciliación de horas. No prueban un reset real en TiDB ni equivalen a validar la interfaz. Los `--help`, diagnóstico offline, preview y conciliación conectados son comprobaciones permitidas antes de cualquier aplicación.

Para la precarga del formulario de horarios, desde `frontend`:

```powershell
flutter test --no-pub test/schedule_admin_screen_test.dart
```

Esta prueba usa un API simulado y no guarda horarios ni se conecta a TiDB. La
corrección local precarga la versión aplicable a la fecha elegida, incluidos
horas, intervalos, cupos y sábado cerrado. Mientras no se publique esa
corrección, la web actual puede mostrar 08:00 en el formulario aunque la lista
de versiones guardadas y TiDB indiquen 07:00: no pulsar Guardar sin comprobarlo.

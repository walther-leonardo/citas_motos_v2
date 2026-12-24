# Avance — Citas Motos v2

## Estado actual

- Última actualización: 2026-12-23 18:28, America/Lima (UTC-05:00).
- Etapa: reset completo, carga del CSV actualizado y conciliación terminados en TiDB.
- Resultado: 83 716 citas importadas; cero auditorías anteriores y cero reservas temporales. No se conservaron citas de prueba fuera del CSV nuevo.
- Siguiente acción: revisar visualmente búsqueda, detalle, planner y exportación en v2 antes de habilitar operación real. Confirmar que las teleoperadoras usarán v2 y que no habrá nuevas escrituras legacy después de esta exportación. No repetir el reset ni importar otra vez sin inspeccionar el estado real.
- Repositorio: `C:\Users\walth\Documents\FlutterProjects\citas_motos_v2`.
- Rama: `feature/v2-foundation`; último commit observado: `f20f523` (`docs: record initial local access verification`), guardado por el usuario. Remoto origin: `https://github.com/walther-leonardo/citas_motos_v2.git`. No se verificó el remoto en red.

## Decisiones y alcance confirmados

- El usuario autorizó eliminar TODAS las citas previas, tanto históricas de práctica como las 12 creadas en v2, junto con auditorías y reservas. Preservar usuarios, sedes, horarios, catálogo y demás configuración.
- El usuario indicó expresamente omitir respaldos porque toda la información del destino era de prueba. No se creó respaldo de las citas eliminadas.
- El usuario confirmó que ambas aplicaciones estaban sin escrituras y eligió conservar TODAS las horas originales del CSV, sin conversión. No desplazar ni eliminar citas por sobrecupo.
- PostgreSQL legacy está en Azure; DBeaver y la exportación del usuario son suficientes. No modificar legacy ni pedir credenciales en chat.
- Para una nueva exportación: abrir `backend/migrations/003_export_legacy.sql` en DBeaver sobre la conexión PostgreSQL legacy, ejecutar su SELECT y exportar todo el resultado como CSV UTF-8, con encabezados y separador coma, dentro de `backend/legacy_import/` (ignorado por Git). No sobrescribir la fuente usada sin registrar su nueva huella y diagnóstico.
- Sin autorización para commit ni push. No cambiar permisos ni sobrescribir cambios ajenos. Mantener este documento como registro único de avance y releerlo al reanudar.

## Operaciones realmente ejecutadas y validación

- Acceso inicial: directorio correcto y archivos existentes leídos; creación, modificación, lectura de vuelta y eliminación comprobadas con un temporal UUID en la raíz, ya eliminado. `.git` permitió lectura; abrir `.git/config` para lectura/escritura fue denegado. No se intentó commit. `mis_notas.txt` se conservó intacto; al reanudar ya no figuraba como cambio pendiente.
- Conciliación previa: 83 190 citas (83 178 históricas y 12 v2), 25 auditorías y tres reservas. La carga histórica anterior coincidía por conteos/IDs con el CSV del 6 de diciembre.
- Surquillo: por instrucción del usuario se corrigieron seis filas de `branch_schedule_days` de la versión futura 90001, vigente desde 2026-12-24: lunes a viernes 07:00–18:00, sábado 07:00–13:00, intervalos de 20 minutos y dos cupos; domingo cerrado intacto. Se conservó la versión histórica 60004. Copia previa solo de esa configuración: `backend/legacy_import/reporte/surquillo_90001_before_restore_20261223.json`; no constituye respaldo de citas ni de TiDB completo. Disponibilidad posterior validada mediante conexión nueva.
- Fuente nueva: `backend/legacy_import/logcitas_actualizado.csv`; 83 716 filas, SHA-256 `3ad519b8c928dd9447f52a6db9913e8878f5c4cd50f9ab4ba1d1fe058b481b40`. Frente al CSV anterior: 546 IDs nuevos, ocho ausentes y cero cambios en columnas importadas entre IDs comunes.
- Reset sin respaldo: transacción borró `appointment_audit` y `slot_holds`, retiró vínculos de reprogramación y borró TODAS las filas de `appointments`. A las 18:23:35 se confirmó, también tras COMMIT, cero filas en las tres tablas. No se ejecutó DROP TABLE ni se desactivaron llaves foráneas.
- Carga: se reutilizó `backend/migrations/import_legacy.py` con `--apply`, hash esperado y base `citas_motos_v2`. Terminó a las 18:27:06; insertó las 83 716 filas desde cero, sin remapear IDs, y reinició la caché de IDs automáticos de TiDB. No se reanudaron ni sobrescribieron las citas anteriores: previamente estaban todas eliminadas.
- Conciliación final (18:27:18): cada fila y cada una de las 25 columnas importadas se compararon contra el CSV; 83 716 coincidencias. Auditorías y reservas: cero. Las otras 12 tablas conservaron sus huellas de contenido antes y después (usuarios, roles, sedes, horarios, cierres, catálogo y configuración/integraciones).
- Por sede: PAN 15 110; SM 22 510; SM_MML 23 525; SUR 22 571. Se conservaron 46 citas sin hora y 44 documentos extensos como historial. También se preservaron los campos incompletos: 438 sin teléfono, 23 sin nombre y cuatro sin placa; no se inventaron datos.
- Planner comprobado contra TiDB mediante sus funciones de lectura (sin transporte HTTP ni autenticación): 15 días por sede, del 2026-12-23 al 2027-01-06. Coincidieron todos los IDs y horas originales esperados: 73 citas SM, 47 SUR y cero PAN/SM_MML; sin duplicados. Los 17 tramos con sobrecupo (11 SM, seis SUR) tienen cero cupos libres y no admiten reservas nuevas. No se modificaron sus horas.
- El CSV incluye 121 citas desde el 23 de diciembre hasta el 11 de enero; 120 están en la ventana actual del planner. La restante queda fuera del horizonte de 14 días, sin perderse de la base. Setenta conservan horas no alineadas al inicio de un tramo de 20 minutos.
- No se consultó ni modificó PostgreSQL legacy. No se ejecutaron despliegues ni cambios de esquema. La pausa de ambas aplicaciones fue confirmada por el usuario; Codex no detuvo ni reactivó servicios locales o remotos.

## Archivos y evidencias locales

- Único archivo versionado modificado en esta sesión: `docs/AVANCE_CITAS_MOTOS_V2.md`. No se modificó código de la aplicación.
- Fuentes, scripts operativos y reportes permanecen en `backend/legacy_import/`, ignorados por Git. No subir ese directorio: contiene exportaciones personales.
- Reportes agregados en `backend/legacy_import/reporte/`: `preflight_actualizado_offline_20261223.json`, `diagnostico_futuras_actualizado_20261223.json`, `reset_and_import_20261223.report.json`, `carga_actualizado_20261223.json` y `planner_after_import_20261223.json`.
- Scripts locales: `reset_and_import_20261223.py` ejecutó reset/carga/conciliación; `verify_planner_after_import_20261223.py` validó el planner. `reset_citas_20261223.py` aportó utilidades; su flujo de respaldo nunca se ejecutó y quedó cancelado por el usuario. No volver a ejecutar el script de reset para comprobar el estado.
- Para guardar manualmente este hito: incluir solo `docs/AVANCE_CITAS_MOTOS_V2.md`; mensaje sugerido `docs: record full appointment reset and validated legacy reload`.

## Fallos y pendientes

- El primer acceso de red a TiDB falló por DNS dentro del entorno restringido; la conexión funcionó con ejecución externa autorizada. No se solicitaron ni mostraron credenciales.
- La solicitud inicial de ejecución externa del respaldo fue rechazada (`rejected by user`); no llegó a ejecutarse. Después, el usuario canceló expresamente los respaldos y autorizó reset y carga sin ellos, que sí se completaron.
- Pendiente revisión visual real en Flutter y comprobación del flujo HTTP autenticado tras esta nueva carga. La validación de funciones Python no reemplaza esa revisión.
- Pendiente confirmar activación operativa de v2 y continuidad de la pausa legacy; no hay confirmaciones pendientes para el reset, la preservación de horas o la omisión de respaldos: ya fueron dadas y ejecutadas.
- Git commit y push siguen sin autorización. No retirar Azure antes de validar la operación definitiva.

## Hitos

- 2026-12-23 17:57: acceso local comprobado y creado este registro; posteriormente el usuario lo guardó en `f20f523`.
- 2026-12-23 18:06: carga de prueba conciliada y horario futuro de Surquillo restaurado y validado.
- 2026-12-23 18:19–18:23: CSV actualizado diagnosticado; usuario confirmó reset completo, pausa de escrituras, conservación de horas y omisión de respaldos. Reset confirmado a cero a las 18:23:35.
- 2026-12-23 18:27–18:28: 83 716 citas recargadas y conciliadas íntegramente; 12 tablas preservadas, planner y bloqueos por sobrecupo comprobados. Sin commit, push o despliegue.

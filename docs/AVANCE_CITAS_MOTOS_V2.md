# Avance — Citas Motos v2

## Estado actual

- Última actualización: 2026-12-23 19:25, America/Lima (UTC-05:00).
- Etapa: planner validado visualmente por el usuario; limpieza adicional de campaña, dos cuentas inactivas y horarios completada y comprobada.
- Resultado: 83 716 citas preservadas; cero auditorías y reservas; cero campañas; solo el superadministrador original; cuatro versiones limpias de horarios (28 días configurados).
- Siguiente acción: actualizar las pantallas de Usuarios, Campañas y Horarios para revisión visual y crear las cuentas/campañas operativas que el usuario defina. Confirmar activación operativa y continuidad de la pausa legacy. No repetir el reset de citas ni limpiar nuevamente la configuración ya validada.
- Repositorio: `C:\Users\walth\Documents\FlutterProjects\citas_motos_v2`.
- Rama: `feature/v2-foundation`; último commit observado: `8038438` (`mejoras`), guardado por el usuario. Git estaba limpio al reanudar. Remoto origin: `https://github.com/walther-leonardo/citas_motos_v2.git`. No se verificó el remoto en red.

## Decisiones y alcance confirmados

- El usuario autorizó eliminar TODAS las citas previas, tanto históricas de práctica como las 12 creadas en v2, junto con auditorías y reservas. Preservar usuarios, sedes, horarios, catálogo y demás configuración.
- El usuario indicó expresamente omitir respaldos porque toda la información del destino era de prueba. No se creó respaldo de las citas eliminadas.
- El usuario confirmó que ambas aplicaciones estaban sin escrituras y eligió conservar TODAS las horas originales del CSV, sin conversión. No desplazar ni eliminar citas por sobrecupo.
- PostgreSQL legacy está en Azure; DBeaver y la exportación del usuario son suficientes. No modificar legacy ni pedir credenciales en chat.
- Para una nueva exportación: abrir `backend/migrations/003_export_legacy.sql` en DBeaver sobre la conexión PostgreSQL legacy, ejecutar su SELECT y exportar todo el resultado como CSV UTF-8, con encabezados y separador coma, dentro de `backend/legacy_import/` (ignorado por Git). No sobrescribir la fuente usada sin registrar su nueva huella y diagnóstico.
- Sin autorización para commit ni push. No cambiar permisos ni sobrescribir cambios ajenos. Mantener este documento como registro único de avance y releerlo al reanudar.
- Alcance posterior confirmado a las 19:22: eliminar la única campaña añadida y las dos cuentas inactivas (IDs 30001 y 30002), conservando al superadministrador (ID 1). Para horarios, el usuario eligió una configuración limpia por sede con el horario acordado, en vez de dejarlos vacíos. Se conservan servicios SAP, integraciones, sedes y las citas recién importadas. Sin respaldos de estos datos de prueba, conforme a la instrucción vigente.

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
- Limpieza adicional confirmada tras COMMIT a las 19:24:42: eliminadas la campaña ID 1 y las cuentas inactivas IDs 30001/30002. Superadministrador ID 1 comparado en todas sus columnas y conservado intacto, sin cambiar contraseña, permisos ni estado. Las nueve versiones previas de horarios (63 días) se sustituyeron por una por cada sede, vigente desde 2026-12-23, sin fecha de fin: lunes a viernes 07:00–18:00, sábado 07:00–13:00, domingo cerrado, 20 minutos y dos cupos. Nuevas versiones con autor NULL por ser mantenimiento SQL; no se simuló una sesión de usuario del API. Sin respaldo, conforme a la instrucción del usuario.
- Se comprobaron las dependencias antes de borrar y las huellas de las once tablas protegidas antes/después y tras COMMIT: citas, auditorías, reservas, sedes, roles, catálogo, cierres, opciones de formulario e integración sin cambios. No se eliminaron servicios ni la integración Call center. Continúan cero cierres puntuales y los campos de origen/campaña opcionales.
- Validación posterior (19:25): planner nuevamente conciliado contra IDs/horas del CSV en las cuatro sedes; 73 citas SM y 47 SUR visibles, sin pérdida ni duplicados; los mismos 17 sobrecupos siguen bloqueados. La función de opciones de agendamiento devuelve campañas vacías y campos opcionales, sin impedir el formulario. No se crearon citas de prueba para verificar esta limpieza. Pendiente revisión visual de las pantallas administrativas; estas comprobaciones directas no prueban transporte HTTP ni autenticación.

## Archivos y evidencias locales

- Único archivo versionado modificado en esta sesión: `docs/AVANCE_CITAS_MOTOS_V2.md`. No se modificó código de la aplicación.
- Fuentes, scripts operativos y reportes permanecen en `backend/legacy_import/`, ignorados por Git. No subir ese directorio: contiene exportaciones personales.
- Reportes agregados en `backend/legacy_import/reporte/`: `preflight_actualizado_offline_20261223.json`, `diagnostico_futuras_actualizado_20261223.json`, `reset_and_import_20261223.report.json`, `carga_actualizado_20261223.json` y `planner_after_import_20261223.json`.
- Scripts locales: `reset_and_import_20261223.py` ejecutó reset/carga/conciliación; `verify_planner_after_import_20261223.py` validó el planner y se reutilizó tras limpiar configuración. `reset_citas_20261223.py` aportó utilidades; su flujo de respaldo nunca se ejecutó y quedó cancelado por el usuario. `reset_configuration_20261223.py` ejecutó la limpieza adicional; evidencia agregada sin credenciales ni registros personales en `reset_configuration_20261223.report.json`. No volver a ejecutar los scripts de reset para comprobar el estado.
- Para guardar manualmente este hito: incluir solo `docs/AVANCE_CITAS_MOTOS_V2.md`; mensaje sugerido `docs: record validated configuration cleanup after migration`.

## Fallos y pendientes

- El primer acceso de red a TiDB falló por DNS dentro del entorno restringido; la conexión funcionó con ejecución externa autorizada. No se solicitaron ni mostraron credenciales.
- La solicitud inicial de ejecución externa del respaldo fue rechazada (`rejected by user`); no llegó a ejecutarse. Después, el usuario canceló expresamente los respaldos y autorizó reset y carga sin ellos, que sí se completaron.
- Planner validado visualmente por el usuario mediante captura de Surquillo y confirmación expresa. No se infiere que búsqueda, exportación o las demás pantallas se hayan validado nuevamente con esta carga.
- Pendiente confirmar activación operativa de v2 y continuidad de la pausa legacy; no hay confirmaciones pendientes para el reset, la preservación de horas o la omisión de respaldos: ya fueron dadas y ejecutadas.
- Git commit y push siguen sin autorización. No retirar Azure antes de validar la operación definitiva.

## Hitos

- 2026-12-23 17:57: acceso local comprobado y creado este registro; posteriormente el usuario lo guardó en `f20f523`.
- 2026-12-23 18:06: carga de prueba conciliada y horario futuro de Surquillo restaurado y validado.
- 2026-12-23 18:19–18:23: CSV actualizado diagnosticado; usuario confirmó reset completo, pausa de escrituras, conservación de horas y omisión de respaldos. Reset confirmado a cero a las 18:23:35.
- 2026-12-23 18:27–18:28: 83 716 citas recargadas y conciliadas íntegramente; 12 tablas preservadas, planner y bloqueos por sobrecupo comprobados. Sin commit, push o despliegue.
- 2026-12-23 19:21–19:23: lectura actual confirmó 83 716 citas, cero citas v2 nuevas, cero auditorías y reservas; una campaña, dos usuarios inactivos y un superadministrador activo, nueve versiones de horarios y cero cierres. El usuario validó el planner y autorizó la limpieza adicional descrita. Preparado script local `backend/legacy_import/reporte/reset_configuration_20261223.py`; todavía no ejecutado en este hito.
- 2026-12-23 19:24–19:25: campaña y dos usuarios inactivos eliminados; horarios reiniciados a una configuración acordada por sede. Preservados íntegramente el superadministrador y las once tablas restantes; planner y formulario comprobados después. Sin commit, push o despliegue.

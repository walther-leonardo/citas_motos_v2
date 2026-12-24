# Avance — Citas Motos v2

## Estado actual

- Última actualización: 2026-12-23 21:00, America/Lima (UTC-05:00).
- Etapas 1 y 2: reset/carga y limpieza de configuración ejecutados previamente; resultados nuevamente verificados en lectura. Procedimiento reutilizable listo para revisión/commit manual.
- TiDB: 83 716 citas idénticas al CSV en las 25 columnas importadas; cero faltantes, diferencias o citas nuevas origen v2. Auditorías y reservas: cero en la última previsualización. Superadministrador original preservado; cero campañas; cuatro versiones limpias de horarios y 28 días configurados.
- Situación operativa CONFIRMADA AHORA por el usuario: legacy recibe citas REALES y v2 sigue en PRUEBAS. La pausa anterior NO está vigente. La exportación actual no incluye lo que legacy registre después de su extracción.
- Próxima acción: completar el piloto con teleoperadoras. Después, comenzar solo con lectura/previsualización siguiendo `CARGA_HISTORIAL_LEGACY.md`, obtener exportación final nueva y confirmar alcance/pausa antes de aplicar. No repetir comandos destructivos por aparecer en este documento.
- Corrección funcional local de Horarios preparada y probada; NO publicada. Pendientes: publicación expresamente autorizada y comprobación visual posterior; confirmar mensaje de rango invertido de Excel.
- Checkout: `C:\Users\walth\Documents\FlutterProjects\citas_motos_v2`; rama `feature/v2-foundation`; HEAD observado `206ec97` (`mejoras`), guardado por el usuario. Git estaba limpio al comenzar este cierre. Remoto origin correcto; sin comprobación remota en red.

## Decisiones vigentes

- Este ciclo de pruebas y su repetición tras probar con teleoperadoras están autorizados SIN backups del destino. No crearlos, exigirlos ni reconfirmar esa decisión dentro de este alcance. Conservar cada CSV fuente y su hash como insumos.
- Si existen citas reales exclusivas de v2, detener la limpieza y resolver su preservación antes de borrar. No asumir que están en PostgreSQL ni que todas las citas sin ID legacy son de prueba.
- Modalidad A recomendada: retirar todas las citas de prueba, auditorías y reservas; preservar superadministrador, usuarios operativos aprobados, horarios, cierres, campañas, opciones, catálogo, sedes, roles e integraciones.
- Modalidad B: reinicio amplio solo con lista concreta aprobada de configuración a retirar y conservar. Repetir «limpieza y carga» no autoriza B por defecto ni permite borrar lo aprobado por el equipo.
- Preservar TODAS las horas originales, incluidas futuras; sin conversión ni redondeo. Tramos de 20 minutos para nuevas reservas. No inventar faltantes, descartar errores silenciosamente ni migrar cuentas/contraseñas legacy.
- PostgreSQL legacy está en Azure. El usuario exporta con DBeaver usando `backend/migrations/003_export_legacy.sql`. No se requiere acceso directo a Azure; no modificar legacy ni pedir credenciales en chat.
- No limpiar/importar/cortar operación durante este cierre. Sin permiso para desplegar, hacer commit o push. No iniciar rediseño visual ni infraestructura nueva.

## Evidencia de las ejecuciones anteriores

- Acceso local probado con un temporal UUID (crear, modificar, leer y eliminar), ya retirado. La apertura de `.git/config` en lectura/escritura fue denegada; lectura Git funcionó. No se intentó commit ni se cambiaron permisos.
- Fuente conservada: `backend/legacy_import/logcitas_actualizado.csv`; SHA-256 `3ad519b8c928dd9447f52a6db9913e8878f5c4cd50f9ab4ba1d1fe058b481b40`. Tiene 83 716 filas; frente al CSV anterior, 546 IDs nuevos y ocho ausentes. Estos valores son evidencia histórica, NO parámetros de una próxima ejecución.
- Reset anterior: 83 190 citas (históricas y 12 v2), 25 auditorías y tres reservas retiradas por completo; cero filas en las tres tablas confirmado tras COMMIT a las 18:23:35. Se respetaron relaciones y restricciones, sin DROP TABLE. No hubo backup por instrucción expresa.
- Carga anterior: importador existente insertó las 83 716 filas desde cero, sin remapeos, y reinició caché de IDs de TiDB. Todas las columnas importadas conciliadas a las 18:27:18. PAN 15 110; SM 22 510; SM_MML 23 525; SUR 22 571. Conservadas 46 sin hora, 44 documentos extensos y otros campos ausentes sin inventarlos.
- Limpieza B anterior: a las 19:24:42 se eliminaron una campaña y dos cuentas inactivas; superadministrador ID 1 intacto en todas sus columnas. Nueve versiones de horarios (63 días) sustituidas por una por sede desde 2026-12-23: lunes a viernes 07:00–18:00, sábado 07:00–13:00, domingo cerrado, 20 minutos y dos cupos. Conservadas las otras once tablas e integración Call center. Esta lista NO se reutiliza automáticamente después del piloto.
- Reportes previos en `backend/legacy_import/reporte/`: `reset_and_import_20261223.report.json`, `carga_actualizado_20261223.json`, `reset_configuration_20261223.report.json`, `planner_after_import_20261223.json`. Inspeccionar también TiDB antes de concluir que una operación terminó.

## Validación del cierre actual (sin escrituras en TiDB)

- CSV diagnosticado y preparado offline; preflight conectado: 83 716 ya importadas, cero pendientes. Nueva conciliación completa: 83 716 filas idénticas y ninguna diferencia de IDs, sedes, horas o columnas importadas. La huella de todo el destino fue idéntica en las dos previsualizaciones de lectura (20:21 y 20:40).
- Web publicada: `https://planner-moto-2027.web.app`; API verificada desde su JavaScript público: `https://citas-motos-api-kik5ds4jia-uw.a.run.app`.
- HTTP real: `/health` y `/health/database` respondieron 200; `/api/v1/auth/me`, `/api/v1/admin/users`, `/api/v1/planner?branch_id=4` y exportación respondieron 401 sin credenciales. CORS correcto para la web. No se emitieron tokens artificiales ni se copiaron secretos.
- Usuario confirmó login de superadministrador y lo realizó manualmente en Chrome. Codex observó la sesión autenticada, planner de Surquillo, detalle de una cita existente y búsqueda con 16 resultados históricos. No se editó ninguna cita ni se registraron datos personales en documentación.
- Usuarios: solo el superadministrador activo. Campañas: vacías y opcionales. Horarios: versión guardada mostraba 07:00–18:00/07:00–13:00, 20 minutos y dos cupos. No se guardó ningún formulario.
- Disponibilidad autenticada consultada desde Nueva cita para Surquillo 24/12: se ofrecían solo tramos con plazas; el tramo 08:00 con cuatro citas importadas no se ofrecía. Se salió sin seleccionar horario, generar hold ni guardar datos. Los 17 sobrecupos ya estaban conciliados en el planner; no se intentó forzar una reserva para probar un rechazo de escritura.
- Excel real descargado desde la interfaz autenticada: filtro `scheduled_from=2026-12-24`, 86 filas; filtro `created_from=2026-12-23`, 38; ambos combinados, 34. Se compararon TODOS sus IDs, fechas de creación/agendamiento y horas originales contra el CSV. Archivos privados quedaron en Descargas; reporte agregado sin registros en `revision_cierre_excel.json`.
- Usuario confirmó manualmente Excel para el rango agendado 24/12–24/12: 31 citas. Aún no confirmó el mensaje del rango invertido; no se presume aprobado. No se agotó la matriz de filtros por sede/estado en este cierre.
- Evidencia agregada local ignorada: `revision_cierre_conciliacion.json`, `revision_cierre_reset_preview_final.json`, `revision_cierre_preflight_conectado.json`, `revision_cierre_offline.json`, directorio `revision_cierre_diagnostico/` y `revision_cierre_excel.json`.

## Código y procedimiento preparados

- `backend/migrations/reset_trial_appointments.py`: preview por defecto; valida base configurada y `SELECT DATABASE()`, CSV/hash, conteos, dependencias y huella del estado revisado. Solo con `--apply`, hash revisado, `--writers-stopped` y `--all-appointments-are-test` limpia citas/auditorías/reservas en transacción. Preserva configuración y verifica tras COMMIT. Reportes privados; no crea backups ni importa. **Su modo apply NO se ejecutó contra TiDB en este cierre.**
- `backend/migrations/reconcile_legacy.py`: comparación completa de las 25 columnas importadas, IDs/conteos/sedes/horas; reporta diferencias sin registros y sin corregirlas automáticamente. Ejecutado en lectura contra TiDB.
- `import_legacy.py`: mantiene su carga por lotes y reanudación; ahora rechaza CSV vacío, filas irregulares y encabezados duplicados y comprueba la base realmente seleccionada cuando se indica destino. No se ejecutó apply tras estos cambios.
- `preview_legacy.py`: diagnóstico ajustado a tamaños históricos del esquema 006 y marcador `vacio`; no descarta filas ni sustituye el preflight estricto.
- `backend/tests/test_trial_reload.py`: ocho pruebas aprobadas con SQLite en memoria y CSV sintéticos; preview sin escrituras, relaciones, rollback de cambio inesperado, rechazo de estado obsoleto/dependencias nuevas, guardas de aplicación y conciliación de horas con fracciones.
- `docs/CARGA_HISTORIAL_LEGACY.md`: guía operativa principal reescrita con A/B, decisión sin backups, DBeaver, comandos PowerShell completos, guardas, recuperación y reapertura. Los ocho bloques PowerShell se analizaron sin ejecutarlos y sin errores de sintaxis. `PREPARACION_MIGRACION_LEGACY.md` remite a ella y elimina requisitos antiguos contradictorios.
- Corrección funcional local en `frontend/lib/screens/schedule_admin_screen.dart`: precarga versión aplicable a la fecha elegida (horas, intervalos, cupos y sábado); valores iniciales acordados para sedes sin versión; selector expandido para evitar desbordamiento. Sin rediseño ni cambio de datos.
- `frontend/lib/api/export_file.dart`, `export_file_web.dart` y `export_file_stub.dart`: exportación condicional mínima para probar widgets fuera del navegador; la implementación de descarga web se conservó. `frontend/test/schedule_admin_screen_test.dart` reemplaza al test contador obsoleto que referenciaba MyApp inexistente. Dos pruebas locales aprobadas: versión vigente frente a futura y sábado cerrado con horas nulas.
- `.gitignore`: excepción para fuentes `frontend/lib/` antes ocultadas por la regla Python `lib/`; los nuevos archivos son visibles para Git y los datos privados siguen ignorados.
- `flutter test --no-pub test/schedule_admin_screen_test.dart`: dos aprobadas. `flutter analyze --no-pub`: sin errores/advertencias, 19 avisos informativos en código previo; salida 1 por esos avisos. No se amplió la tarea para corregirlos.
- Compilación local `flutter build web --no-pub --release --no-web-resources-cdn --dart-define=API_BASE_URL=https://citas-motos-api-kik5ds4jia-uw.a.run.app`: aprobada, sin despliegue. Aviso de fuentes Cupertino no incluidas; no bloqueó la compilación.

## Fallos, límites y siguientes confirmaciones

- Red a TiDB requirió ejecución externa autorizada por restricciones DNS. En este cierre solo se ejecutaron SELECT/metadatos/preflight/conciliación; no hubo nuevo reset, importación, cambio de configuración, backup, corte, commit, push o despliegue.
- El primer widget test en VM no compiló por `dart:html`; el ejecutor Chrome compiló/abrió pero quedó cargando y se canceló. Registro técnico privado: `schedule_widget_test.log`. Se aisló la implementación web de descarga y las dos pruebas VM finalmente pasaron. Un desbordamiento del selector detectado en esas pruebas se corrigió localmente. La corrección NO está desplegada ni validada aún en la web publicada.
- Pendiente: confirmar error de rango invertido; publicar la corrección de Horarios solo con autorización y volver a comprobar su formulario. No guardar ahora 08:00 de la plantilla publicada sobre el horario real 07:00.
- Próxima recarga: confirmar modalidad/lista preservada, si hay citas reales exclusivas de v2, base real y pausa de escritores; obtener CSV final fresco y nuevo hash/diagnóstico antes de borrar. No reconfirmar backups dentro del alcance de pruebas ya autorizado. No retirar Azure mientras siga operando legacy.
- Para commit MANUAL, incluir `.gitignore`; los cuatro scripts de `backend/migrations/` listados arriba; `backend/tests/test_trial_reload.py`; los tres documentos de `docs/` mencionados; los cuatro archivos de `frontend/lib/` mencionados; `frontend/test/schedule_admin_screen_test.dart` y la eliminación de `frontend/test/widget_test.dart`. No incluir `legacy_import/`, Descargas ni `.env`. Mensaje sugerido: `feat: prepare safe trial reload workflow and validate migration closure`.

## Hitos breves

- 2026-12-23 17:57: acceso local y registro inicial comprobados; usuario guardó `f20f523`.
- 18:23–18:28: reset completo y carga de 83 716 citas conciliados; 19:24–19:25: limpieza amplia aprobada, horarios limpios y superadministrador conservado.
- 20:21–21:00: cierre de lectura/HTTP/interfaz/Excel, herramientas reutilizables, ocho pruebas Python y dos Flutter aprobadas, guía y compilación local preparadas. Ninguna operación destructiva repetida.

## Instrucción para reanudar en otro chat

> Retoma C:\Users\walth\Documents\FlutterProjects\citas_motos_v2. Lee docs/AVANCE_CITAS_MOTOS_V2.md y docs/CARGA_HISTORIAL_LEGACY.md, contrasta Git, archivos/reportes y estado real de TiDB. Empieza solo con lectura y previsualización de reset_trial_appointments.py; no repitas los scripts locales fechados ni comandos destructivos por figurar en el avance. Confirma situación operativa y si hay citas reales exclusivas de v2. Para la próxima recarga usa A preservando usuarios/configuración aprobados; B requiere lista concreta adicional. Este ciclo y su repetición están autorizados sin backups del destino, conservando CSV/hash. Presenta destino/alcance/preview antes de aplicar y no despliegues, hagas commit o push sin autorización.

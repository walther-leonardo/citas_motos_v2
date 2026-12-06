# Propuesta de esquema relacional — Citas Motos v2

**Estado:** propuesta confirmada funcionalmente; los tres niveles SAP son obligatorios en citas nuevas. DDL inicial preparado en `backend/migrations/001_initial_schema.sql`; carga del catálogo aprobada en `backend/migrations/002_seed_service_catalog.sql`.  
**Motor objetivo:** TiDB Cloud compatible con MySQL.  
**Uso previsto:** aplicación interna, aproximadamente 20 usuarios y hasta 1,000 operaciones diarias.

## Enfoque

La cita será el registro operativo central. Tendrá sede, fecha y hora directamente, junto con los datos de contacto, vehículo y servicio capturados en esa cita. No se creará una ficha maestra de cliente o motocicleta.

El planner consultará las citas vigentes y la configuración horaria de la sede. En v2 no habrá una segunda fila de calendario que replique sede/fecha/hora/placa: el origen legacy demostró que el duplicado puede quedar huérfano.

## Tablas propuestas

| Tabla | Contenido y propósito | Relaciones principales |
|---|---|---|
| `branches` | Las sedes Panama, San Miguel, SM MML y Surquillo; las cuatro activas | Referenciada por horarios, reservas temporales y citas |
| `roles` | Operador, Supervisor y Superadministrador | Referenciada por usuarios |
| `users` | Usuario, hash de clave, rol, estado, cambio de clave requerido y permiso individual de exportar | FK a roles; usada por citas y auditoría |
| `service_level_1` | Nivel 1 del catálogo SAP | Padre de Nivel 2 |
| `service_level_2` | Nivel 2 del catálogo SAP | FK a Nivel 1; padre de Nivel 3 |
| `service_level_3` | Nivel 3 del catálogo SAP | FK a Nivel 2; seleccionado por una cita nueva |
| `branch_schedule_versions` | Configuración por sede y vigencia | FK a sede; padre de días laborables |
| `branch_schedule_days` | Horario, intervalo y capacidad de cada día de semana dentro de una versión | FK a versión; lunes a viernes se guardan como cinco días con la misma configuración y sábado puede diferir |
| `branch_date_closures` | Cierre excepcional de una sede en una fecha concreta, con motivo opcional | FK a sede |
| `slot_holds` | Retención temporal de un cupo: sede, fecha, hora, vencimiento y usuario | FK a sede y usuario; vence a los 5 minutos |
| `appointments` | Cita, snapshots de contacto/vehículo/servicio, estado, ID y relación de reprogramación | FK a sede, catálogo Nivel 3, usuarios y a sí misma para reprogramación |
| `appointment_audit` | Acciones y cambios de datos realizados en v2 | FK al usuario; cita identificada por ID |
| `api_clients` | Acceso sencillo de solo lectura para herramientas de call center | Guarda hash de credencial, nombre, estado y permisos de consulta |

La pantalla de costos del superadministrador no requiere una tabla en este esquema: es de consulta a la información disponible del proveedor y a sus controles de presupuesto. No se guardan claves de nube en esta base.

## Campos principales de `appointments`

- **Identidad:** `id` BIGINT como PK. Durante la migración se insertará `logcitas.id_lg` como ID de las citas históricas; el contador de nuevos IDs se iniciará por encima del mayor ID importado.
- **Agenda:** `branch_id`, `scheduled_date` DATE y `scheduled_time` TIME.
- **Estado:** `scheduled`, `cancelled` o `rescheduled`. El paso del tiempo no cambia automáticamente el estado, porque el sistema legacy no registra asistencia.
- **Cliente como snapshot de la cita:** placa, nombre y teléfono requeridos para citas nuevas; DNI, correo opcional.
- **Vehículo como snapshot:** modelo y tipo de vehículo opcionales. No completar el tipo histórico a partir de `Nveh`; ese campo es heterogéneo y quedará como texto legacy si se conserva.
- **Servicio como snapshot:** texto seleccionado de Nivel 1, Nivel 2 y Nivel 3. Para citas nuevas se guarda además FK al Nivel 3; los snapshots no cambian si luego se edita o desactiva el catálogo. En registros legacy la FK de catálogo queda nula y se conservan los tres textos originales.
- **Creación:** `created_date` DATE, `created_time` TIME nullable, `created_by_user_id` nullable para registros legacy y `legacy_created_by_name` como texto histórico.
- **Comentarios:** campo opcional; no se usa para sustituir los niveles estructurados de servicio.
- **Cancelación:** fecha/hora, usuario y motivo opcional. Cancelar cambia el estado y conserva la fila.
- **Reprogramación:** `rescheduled_from_appointment_id` en la nueva cita enlaza a la anterior. La anterior queda en estado `rescheduled`. Cada reprogramación produce un ID nuevo.
- **Edición:** `updated_at` y `updated_by_user_id`; los valores anteriores y nuevos de ediciones hechas en v2 se registran en auditoría.

Los metadatos de auditoría se guardarán como fecha/hora con zona UTC; la fecha y hora de atención se interpretan en la zona de operación `America/Lima`. Para las citas legacy, `FechaRegistro` solo tiene precisión de fecha: `created_time` queda nulo, sin inventar una hora.

## Capacidad, cupos y hold de cinco minutos

`branch_schedule_versions` define por sede las fechas de vigencia de una configuración. `branch_schedule_days` define para cada día si abre, la hora inicial/final, el intervalo permitido (15, 20 o 30 minutos) y la capacidad por intervalo (inicialmente 2). Lunes a viernes se administran como una configuración común en la pantalla, sábado por separado y domingo inicia cerrado. Esto permite que el sábado tenga un intervalo o capacidad distinta si el negocio lo requiere. En la primera carga de v2 se configura 20 minutos. Los horarios iniciales de apertura/cierre de cada sede se cargarán cuando el negocio los confirme o administre en la pantalla.

Al elegir una hora, el API crea una fila de `slot_holds` que vence en cinco minutos. Al guardar, en una sola transacción verifica de nuevo la capacidad, confirma la cita y consume el hold. Al cancelar se conserva la cita, pero deja de consumir capacidad. Una reprogramación conserva la cita anterior, crea otra con ID nuevo y mueve la ocupación de forma transaccional.

Para que dos teleoperadoras no ocupen el último cupo simultáneamente, las operaciones de hold/confirmación/cancelación/reprogramación deben usar transacciones breves y bloqueo del contexto de capacidad de la sede. Para este volumen, se puede serializar ese tramo corto por sede; el bloqueo se libera al terminar la operación.

## Índices y llaves foráneas

- FK de cita a sede, usuario y catálogo cuando corresponda.
- FK autorreferencial para enlazar cita reprogramada con su anterior.
- FK de configuración de sede a sede; de días a versión; de cierre a sede.
- FK de Nivel 2 a Nivel 1 y Nivel 3 a Nivel 2.
- Índices de agenda por `(branch_id, scheduled_date, scheduled_time, status)`.
- Índices de búsqueda por placa, DNI y teléfono normalizados, además de nombre.
- Índices por `created_date` y por `scheduled_date` para filtros independientes del API de call center.
- Clave única de usuario. La unicidad de sede se mantiene por su código interno; su nombre visible puede corregirse sin cambiar los snapshots históricos.

No se relacionará una cita legacy con un usuario nuevo por similitud de nombre. Los registros importados no tendrán FK de creador; el texto del usuario viejo se conservará para contexto histórico.

## Contratos que habilita el modelo

- Planner: consultar disponibilidad de 14 días, crear/liberar hold, confirmar cita.
- Operación: buscar por placa, DNI, teléfono o nombre; ver historial; editar, cancelar y reprogramar.
- Call center: consulta paginada de solo lectura con rangos independientes de `created_date` y `scheduled_date`; incluir canceladas y reprogramadas.
- Exportación Excel: filtros independientes, autorizada por rol y permiso individual.
- Administración: usuarios, catálogo SAP, horarios, cupos y cierres excepcionales.

## Catálogo inicial aprobado

El archivo `nivel de servicio completo.xlsx` contiene 140 combinaciones completas y sin duplicados. El primer nivel aparece en este orden: Mecánica, B&P, Otros y PDI. La migración `002_seed_service_catalog.sql` carga los tres niveles, conserva el orden de opciones por padre y permite repetir la carga sin crear duplicados. Incluye los tres servicios especiales de Mecánica.

## Mapeo desde PostgreSQL

| Origen | Destino |
|---|---|
| `logcitas.id_lg` | `appointments.id`, preservado |
| `logcitas.Fecha` + `Hora` | `scheduled_date` + `scheduled_time`, convertidos sin redondeo |
| `logcitas.FechaRegistro` | `created_date`; `created_time` queda nulo porque la fuente solo tiene fecha |
| `logcitas.Sede` | `branches` mediante los cuatro nombres aceptados; conservar el nombre textual legacy |
| Datos de contacto/vehículo | Snapshot de esa cita; sin tabla de cliente |
| Tres textos de servicio legacy | Snapshots de Nivel 1/2/3; sin recodificación al catálogo SAP |
| `logcitas.FechaEliminado` | Si existe, estado y fecha de cancelación. En las 82,994 filas consultadas estaba vacío |
| `calendario.Idlog` | Validación de correspondencia durante importación, no tabla operacional duplicada |
| `horario` legacy | No migrar como regla actual; se sustituye por configuración v2 de 20 minutos |
| `base1`, usuarios legacy y tablas de facturación | No migrar |

La importación debe emitir un reporte de excepciones. La fila calendario huérfana no se convierte en una cita inventada. Las cancelaciones borradas físicamente solo se podrían recuperar desde otro respaldo.

## Decisiones aún por confirmar antes de generar el DDL

1. **Servicio requerido:** confirmado. Para citas nuevas, la interfaz y el API deben exigir Nivel 1, Nivel 2 y Nivel 3 completos. El texto libre de comentarios sigue opcional. La columna FK al catálogo admite NULL solo para preservar registros legacy incompletos; el API no permitirá crear una cita nueva sin los tres niveles.
2. **Horas por sede:** todavía no están mapeadas. Se configurarán en Administración; no inferirlas de `horario`, que es una lista global legacy de 15 minutos.
3. **Excepciones de datos legacy:** no hay cancelaciones ni modificaciones marcadas en el conjunto activo consultado; cualquier recuperación depende de respaldos externos.
4. **Corte de IDs:** antes de importar, consultar `MAX(id_lg)`, importar los IDs históricos y configurar el siguiente ID por encima del máximo antes de permitir escrituras nuevas. No ejecutar importación y generación automática en paralelo.
5. **Versión TiDB:** usar una versión donde las llaves foráneas estén efectivamente aplicadas; la documentación oficial indica disponibilidad general desde v8.5.0. Confirmar la versión exacta del clúster al crearlo.
6. **Carga de IDs:** importar el historial antes de habilitar nuevas citas y fijar el contador AUTO_INCREMENT por encima del mayor `id_lg`; TiDB recomienda evitar inserciones explícitas y generación automática concurrentes en el mismo campo.

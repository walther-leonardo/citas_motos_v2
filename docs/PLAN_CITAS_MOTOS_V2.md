# Plan de actualización — Citas de motos v2

**Estado:** MVP de API y Flutter Web validado por el usuario: login, roles, planner, creación, edición, reprogramación, cancelación, búsqueda, catálogo, horarios, exportación Excel y configuración de origen de llamada/campañas. Conexión directa a TiDB desde Power BI comprobada por el usuario. Pendiente confirmar horarios efectivos de las sedes restantes y migrar el historial legacy, antes del piloto y despliegue.  
**Actualizado:** 2026-12-06

## Objetivo

Modernizar la web interna de citas de motos para hacer más rápida la operación de las teleoperadoras, facilitar el análisis del call center y retirar Azure. Mantener separadas la aplicación web y la API.

## Arquitectura propuesta

- **Frontend:** Flutter Web en Firebase Hosting.
- **API:** Python con FastAPI y SQLAlchemy en Google Cloud Run.
- **Base de datos:** TiDB Cloud Starter compatible con MySQL.
- **Configuración:** secretos y cadenas de conexión fuera del repositorio y en variables de entorno.
- **Web y API:** comunicación HTTPS; la API valida usuario/rol y permite consultas autorizadas del call center.

FastAPI es la opción recomendada para v2 por validación de entradas, modelos claros y documentación OpenAPI automática. SQLAlchemy se conserva como ORM.

## Funcionalidad acordada

### Citas y planner

- Retirar el reporte BI legacy.
- Agendar, buscar, editar, reprogramar y cancelar citas.
- Buscar por placa, DNI, teléfono y nombre; admitir coincidencias parciales por nombre.
- Mostrar primero los resultados más recientes y permitir abrir el historial relacionado.
- Al seleccionar una cita previa, precargar en el formulario sus datos más recientes de contacto y vehículo; la teleoperadora podrá corregirlos. Esto no crea una ficha maestra.
- Campos obligatorios al agendar: placa, nombre y teléfono.
- Campos opcionales: DNI, correo, modelo y tipo de vehículo.
- No crear ni mantener fichas permanentes de clientes o motos en esta primera versión.
- Cada cita tendrá un ID único disponible en el API y Excel. Los IDs históricos de logcitas.id_lg se conservarán en la migración.
- Una edición de datos que no cambie fecha, hora ni sede conserva el ID y registra auditoría de los valores anteriores y nuevos.
- Reprogramar crea una nueva cita con un ID nuevo. La cita anterior queda como Reprogramada y vinculada a la nueva. Esto aplica a reprogramaciones desde el planner y desde Editar, incluso si cambia la sede.
- Registrar quién hizo cada cambio, cuándo y los valores pertinentes.
- Cancelar conserva la cita en el historial y la incluye en reportes. El motivo es opcional.
- En el planner, arrastrar una cita a un espacio libre de otra fecha u hora dentro de la sede actual. Al soltar, confirmar disponibilidad y mostrar el resultado. Si el espacio ya no está libre, revertir y avisar.
- Para cambiar de sede, usar la acción Editar.
- Permitir arrastrar una cita al tachito de basura. Mostrar confirmación; al aceptar, cancelarla y liberar su cupo.

### Selección de fecha y hora

- Permitir agendar hasta 14 días por adelantado.
- Mostrar primero una tira desplazable con los próximos días; los domingos, fechas cerradas y fechas sin disponibilidad no se podrán seleccionar.
- Incluir una opción para abrir el calendario mensual Material de Flutter y elegir otra fecha dentro del horizonte de 14 días.
- Tras elegir fecha, presentar los horarios disponibles en una cuadrícula clara, agrupada por mañana/tarde y con cupos restantes.
- Al seleccionar un horario, reservarlo temporalmente por 5 minutos para evitar que dos teleoperadoras completen simultáneamente el mismo cupo.
- Al enviar el formulario, comprobar otra vez la disponibilidad antes de guardar. Si ya no está disponible, informar y no registrar la cita.

### Horarios y cupos

Pantalla de administración para definir por sede:

- Horario de lunes a viernes, compartido para esos días.
- Horario del sábado, independiente.
- Domingo cerrado.
- Intervalo de citas de 15, 20 o 30 minutos.
- Cantidad de espacios por intervalo.
- Fecha de vigencia para cambios de configuración.
- Cierre de una sede en fechas puntuales por feriado, mantenimiento u otro motivo.

Las citas existentes conservarán su horario aun cuando la configuración cambie. La capacidad actual de referencia es de dos espacios por intervalo de 20 minutos.

### Catálogo de servicios SAP

- Sustituir los tres desplegables legacy por una jerarquía de tres niveles basada en el catálogo vigente de SAP.
- Orden inicial de Nivel 1: Mecánica, B&P, Otros, PDI.
- Filtrar Nivel 2 por Nivel 1 y Nivel 3 por Nivel 2.
- Las citas nuevas guardan los textos de los tres niveles seleccionados.
- Mantener sin cambios los textos de servicio guardados en las citas históricas, aunque ya no existan en el catálogo SAP.
- Los campos legacy TipoProblema, SuptipoProblema y TipoLlamada corresponden a los tres niveles históricos y se conservan como texto en esas citas.
- Las personas autorizadas pueden administrar el catálogo. Los servicios que dejan de usarse se desactivan en vez de borrarse, para mantener el historial.

### Roles y acceso de usuarios

Se usarán tres roles:

- **Operador:** crear, buscar, editar, reprogramar y cancelar citas.
- **Supervisor:** administrar horarios, cupos y catálogo; exportar a Excel si está designado.
- **Superadministrador:** crear/desactivar usuarios, asignar roles y consultar costos en una pantalla de solo lectura.

- No migrar usuarios antiguos. Crear las cuentas una por una para el personal vigente.
- La primera cuenta de Superadministrador será la de Walther.
- El sistema genera una clave temporal al crear o restablecer una cuenta; el administrador la comparte con el usuario, quien debe establecer su propia clave al primer ingreso.
- Guardar contraseñas con hash Argon2; no mediante cifrado reversible. Usar HTTPS.
- La API emite bearer tokens de jornada (8 horas); cambiar o restablecer una clave, o desactivar la cuenta, invalida los tokens previos.
- El primer superadministrador se crea con un comando local de bootstrap, permitido solo cuando no hay usuarios.
- No usar correo ni factores de autenticación para restablecer claves; el administrador las restablece.
- La autenticación del API de consulta para call center será sencilla y de solo lectura.
- En la base nueva se declararán llaves foráneas para relaciones claras. En registros históricos se conservarán como texto los nombres de usuarios y otros datos que no correspondan a cuentas nuevas.
- No colocar credenciales en Flutter ni en el repositorio.

La pantalla de costos solo muestra información. La configuración de facturación se gestiona en las consolas de los proveedores.

### Consulta para análisis de call center

- Exponer una consulta autenticada de solo lectura que entregue la sábana completa de citas, con ID único y cancelaciones incluidas.
- Filtros independientes por rango de fecha de creación y por rango de fecha de agendamiento.
- Usar FechaRegistro como fecha de creación; Fecha y Hora representan la fecha y hora agendadas.
- Incluir registros anteriores que fueron reprogramados y sus citas nuevas vinculadas, cada una con su propio ID.
- Permitir paginación para evitar respuestas excesivamente grandes.
- Mantener los campos necesarios para analizar citas y contrastarlas con resultados del call center.
- La integración específica con cada herramienta de call center se realizará después; por ahora la API expondrá los datos.

### Exportación

- Mantener exportación a Excel.
- Disponible solo para supervisora y usuarios designados.
- Filtros independientes por fecha de creación y fecha de agendamiento.

## Migración de datos

- Migrar todo el historial de citas todavía disponible desde las tablas de citas. No migrar base1 ni crear un padrón de clientes/motos en esta primera versión.
- Conservar los IDs de logcitas.id_lg como IDs de las citas históricas. Las citas nuevas y las creadas por reprogramación recibirán IDs nuevos.
- FechaRegistro representa la fecha de creación de la cita; Fecha y Hora representan cuándo estaba agendada.
- Si FechaEliminado tiene valor, la cita se migra como cancelada y ese valor se usa como fecha de cancelación.
- FechaModificado indica que el registro fue modificado. Edicion identifica al usuario que hizo la última modificación. El sistema antiguo sobrescribía el registro original; no es posible reconstruir los valores previos a la última edición.
- Mantener en las citas históricas el usuario y los datos de contacto/vehículo que ya están guardados allí, sin crear cuentas o fichas maestras.
- Mantener los niveles de servicio históricos como texto; no traducirlos al nuevo catálogo SAP.
- Revisar las tablas calendario, logcitas, horario y sedes para completar el mapeo. Excluir factura, facturaauto y facturamoto.
- Bajar una muestra primero y documentar formatos, duplicados, valores faltantes, relaciones y compatibilidad.
- Reorganizar el modelo de datos si mejora mantenimiento y consistencia; preservar snapshots de cliente, vehículo y servicio en la cita para el contexto histórico.
- Comparar conteos y muestras entre origen y destino antes del cambio definitivo.
- Algunas citas fueron eliminadas físicamente en el sistema anterior. Solo se podrán recuperar desde un respaldo existente.
- Apagar servicios Azure después de validar la migración y completar el cambio a v2.

## Costos y disponibilidad

### Firebase Hosting

Usar el nivel gratuito para servir Flutter Web. Revisar transferencia y tamaño del despliegue antes de producción.

### Cloud Run

Usar la cuota gratuita cuando alcance y configurar alertas de presupuesto. No configurar un spend cap que pause deliberadamente el API. El presupuesto y sus alertas advierten; no garantizan por sí solos una factura máxima.

### TiDB Cloud Starter

El plan MySQL-compatible incluye cuotas gratuitas mensuales de almacenamiento y RUs. El tope de gasto mensual acordado es **US$5**. Al alcanzar el tope, TiDB bloquea nuevas conexiones hasta el siguiente periodo o hasta que se aumente el monto. Se acepta esta pausa como control de gasto. Registrar tarjeta será necesario para activar gasto sobre la cuota gratuita.

La pantalla interna de superadministrador será de consulta. El monto, alertas y detalles de facturación se revisan y ajustan en las consolas de Cloud y TiDB.

## Fases

1. **Diagnóstico y mapeo (completado):** se revisaron DDL, muestras anonimizadas y conteos agregados. Se confirmó el enlace uno a uno de las 82,994 citas con el planner más una fila calendario huérfana; se identificaron cuatro sedes usadas en citas, aunque el catálogo legacy solo enumera dos; se confirmó el horario legacy global de 15 minutos y la necesidad operativa actual de 20. Las cuatro sedes (Panama, San Miguel, SM MML y Surquillo) quedaron confirmadas como activas. El campo `Nveh` es heterogéneo y no se mapeará como tipo de vehículo.
2. **Diseño y base de desarrollo (completados para el esquema inicial):** modelo relacional en `docs/ESQUEMA_BASE_DATOS_V2.md`; DDL y catálogo SAP aplicados en TiDB Starter de desarrollo. Verificados: cuatro sedes, tres roles, 4/17/140 elementos de catálogo y 19 llaves foráneas. Las citas nuevas requerirán los tres niveles SAP. Horarios confirmados para las cuatro sedes: lunes a viernes 07:00–18:00, sábados 07:00–13:00, domingos cerrados; 20 minutos y dos cupos por tramo. Los horarios reales de todas las sedes están acordados; falta confirmar que San Miguel, Surquillo y SM MML ya estén configuradas y comprobadas en TiDB.
3. **API y MVP (en curso):** conexión SQLAlchemy/TLS a TiDB, sedes/catálogo, respuesta 409 sin horario, inicio de sesión y disponibilidad con intervalo de 20 minutos/capacidad dos están verificados localmente. La rama incluye cambio de clave, usuarios/roles, horarios versionados y cierres; además, holds de cinco minutos, creación transaccional con revalidación de cupo, snapshots SAP y auditoría, cancelación que conserva historial, búsqueda paginada, reprogramación que crea un ID nuevo y vincula la cita anterior, y edición que conserva el ID con auditoría. El ciclo hold → creación → cancelación y liberación de cupo, búsqueda, reprogramación y edición se verificaron localmente. También está implementada la consulta de solo lectura `/api/v1/integrations/call-center/appointments`, con filtros independientes, cancelaciones incluidas por defecto, paginación y credenciales bearer de API client administradas por el superadministrador; el usuario validó la respuesta y los registros reprogramados. El usuario también validó edición y cancelación. Administración de usuarios y horarios, y creación/edición/cancelación/reprogramación verificadas por el usuario. Origen de llamada y campañas (opcionales o exigibles por configuración) verificados por el usuario.
4. **Web Flutter (en curso):** login y creación con reducción de cupo validados por el usuario. Implementado planner principal por sede con hoy y los próximos 14 días, fechas en columnas, horas en filas y casillas por cupo; verde con placa para citas, ámbar para holds y blanco para cupos libres. Hover muestra detalles; doble clic libre abre creación con sede/fecha/hora y hold; doble clic ocupado abre detalle y acciones de edición, reprogramación (incluido cambio de sede) y cancelación. Arrastrar dentro de la sede confirma reprogramación; tacho confirma cancelación con motivo opcional. API `/api/v1/planner` obtiene la ventana en una conexión con consultas acotadas; conserva citas pasadas o fuera del horario vigente. Actualización manual y tras operaciones; se revalida el cupo en servidor al guardar. Corregida liberación del hold al cambiar servicio. Analizador Dart sin incidencias y siete comprobaciones aisladas de API aprobadas; operaciones principales verificadas en Chrome/TiDB por el usuario. La pantalla de horarios y cierres por sede conecta con los endpoints de administración, permite vigencia, tramos 15/20/30, capacidad y apertura diferenciada de sábado. Tema visual claro y navegación lateral por rol incorporados; el analizador Dart terminó sin incidencias. La pantalla fue validada por el usuario; falta confirmar la configuración final de las otras tres sedes. Búsqueda e historial implementados en Flutter: placa, DNI, teléfono o nombre, resultados paginados recientes, detalle e historial por placa; desde nueva cita se pueden recuperar los datos de contacto y vehículo de una cita previa para corregirlos antes de guardar. Búsqueda e historial validados por el usuario en Chrome; tarjetas de estado y textos corregidos. Administración de usuarios validada por el usuario: creación, acceso por roles y desactivación. Exportación Excel con filtros independientes validada por el usuario en Chrome/TiDB. Administración del catálogo de servicios en tres niveles validada por el usuario en Chrome/TiDB. Diagnóstico local de lectura del CSV legacy disponible, con reporte de excepciones sin datos personales; pendiente exportación completa del origen y configuración/validación de horarios por sede. Siguiente: obtener la exportación completa del origen, ejecutar diagnóstico y analizar excepciones reales antes de importar el historial y del piloto.
5. **Migración (en preparación de carga):** exportación y diagnóstico completo de 83 178 citas realizados. Las 46 horas con marcador `vacio` no se pueden recuperar de calendario; el esquema y el API admiten hora nula para historial, pero la creación nueva sigue requiriendo hora. El importador offline transformó las 83 178 filas y preserva documentos largos; la migración 006 y la previsualización conectada se ejecutaron. La primera carga de visualización terminó en TiDB de desarrollo y el usuario confirmó 83 178 citas históricas únicas, 46 sin hora y cinco IDs remapeados. Falta comprobar el planner y las sedes, y hacer el corte con una exportación nueva y conversión explícita de citas futuras.
6. **Piloto, corte y operación (pendiente):** validar con teleoperadoras, migrar cambios finales, activar v2 y retirar Azure después de validar; configurar alertas de gasto y documentar respaldos, restauración y soporte.

## Próximos pasos verificables

1. Confirmar que San Miguel, Surquillo y SM MML tienen la configuración acordada de lunes a viernes 07:00–18:00, sábado 07:00–13:00, domingo cerrado, intervalo 20 minutos y capacidad dos; comprobar disponibilidad en el planner para cada sede.
2. Exportación completa y diagnóstico realizados: 83 178 filas; 46 horas desconocidas en logcitas y calendario, 545 filas con observaciones. El importador conserva estos casos como historial sin hora y prepara un reporte sin datos personales. Aplicar la migración 006 en desarrollo y ejecutar previsualización conectada para medir colisiones reales antes de cargar.
3. Ensayar la importación en una base de prueba, preservando IDs y snapshots; comparar conteos y muestras por sede, estado y fecha antes de tocar producción.
4. Preparar el piloto con teleoperadoras, respaldos, alertas de gasto y despliegue HTTPS en Cloud Run/Firebase. Actualizar el origen hasta el corte, verificar operación y retirar Azure solo tras validar la migración.
5. Conectar el tablero Streamlit de Seguimiento callcenter mediante el endpoint paginado de solo lectura. La conexión de Power BI con TiDB ya fue comprobada; definir después la consulta/vista de análisis y frecuencia de actualización.

## Riesgos y decisiones de control

- Migrar de PostgreSQL a MySQL requiere adaptar consultas y revisar tipos de fecha, esquema e índices.
- Las reservas deben validarse y guardarse atómicamente para impedir duplicar cupos si varias teleoperadoras reservan a la vez.
- Si TiDB alcanza el tope acordado de US$5, la base bloqueará nuevas conexiones; definir procedimiento de aviso y ajuste de monto.
- Los servicios en free tiers pueden cambiar límites o condiciones; confirmar cuotas al desplegar.
- Los registros borrados físicamente no forman parte del origen activo; revisar respaldos si se requiere recuperar esos casos.

## Alcance de este documento

Este archivo guarda acuerdos y plan de trabajo. No contiene credenciales, cadenas de conexión, datos reales de clientes ni código de aplicación.
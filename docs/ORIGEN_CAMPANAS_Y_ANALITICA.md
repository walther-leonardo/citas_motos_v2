# Origen de llamadas, campañas y consumo de TiDB

## Activación en la base existente

Con una copia de seguridad reciente y el API detenido, ejecutar **una sola vez**
`backend/migrations/004_call_attribution.sql` sobre la base v2. Después actualizar el
backend y Flutter desde `feature/v2-foundation` y reiniciar ambos. La migración agrega
columnas que aceptan NULL: el historial anterior conserva sus citas y queda sin origen
ni campaña hasta que alguien edite esos campos.

En **Origen y campañas**, la administradora agrega campañas, puede renombrarlas o
retirarlas del formulario, y decide si los dos campos son obligatorios para nuevas citas.
Retirar una campaña la deja inactiva; el nombre registrado en cada cita permanece como
fotografía histórica. Al reprogramar, la cita nueva conserva el origen y la campaña.

## Revisión del consumo

En TiDB Cloud: elegir la instancia **Starter** y abrir **Overview → Usage this month**.
Revisar RUs consumidas, almacenamiento y el límite de gasto configurado. Hacer una
revisión semanal al comienzo y tras cargas/importaciones masivas. El consumo facturable
se consulta allí; `COUNT(*)` o `information_schema` no sustituyen esa medición.

## Power BI

Usar **Obtener datos → Base de datos MySQL** en Power BI Desktop, instalar Oracle
MySQL Connector/NET si lo solicita, e introducir host, puerto y base que muestra
**Connect** en TiDB Cloud. Configurar TLS y crear credenciales de solo lectura para
reportes; usar modo Importar y programar actualizaciones moderadas para controlar RUs.
Para publicar y actualizar en Power BI Service, validar la configuración requerida del
gateway y la compatibilidad del controlador en ese entorno antes de depender de
actualizaciones automáticas. Probar inicialmente una consulta limitada, por ejemplo
una vista de citas con fechas, sede, estado, origen y campaña.

## Streamlit / Seguimiento callcenter

Preferir el endpoint de lectura ya existente:
`GET /api/v1/integrations/call-center/appointments`. Requiere un token de cliente
de integración en `Authorization: Bearer <token>`. Incluye `call_direction` y
`campaign_snapshot`; el valor puede ser nulo en citas previas. Permite filtros
independientes `created_from`, `created_to`, `scheduled_from`,
`scheduled_to`, `branch_id`, `status`, y paginación `limit`/`offset`
con `has_more`. Guardar el token en secretos del entorno de Streamlit y respetar la
paginación. Evitar consultas de toda la base en cada recarga del tablero.

Para análisis: `inbound` significa entrante, `outbound` saliente; `NULL` significa
sin clasificar. No atribuir automáticamente los registros históricos a entrantes.

## Prueba funcional breve

1. Con ambos interruptores apagados, agendar sin origen ni campaña.
2. Crear una campaña, agendar con entrante y esa campaña; comprobar búsqueda,
   detalles de planner, exportación Excel y endpoint de integración.
3. Encender los interruptores y comprobar que el formulario impide omitirlos,
   y que el API también rechaza la solicitud incompleta.
4. Reprogramar la cita; comprobar que conserva ambos datos.
5. Retirar la campaña y comprobar que desaparece del formulario, pero permanece
   en el historial y exportaciones.

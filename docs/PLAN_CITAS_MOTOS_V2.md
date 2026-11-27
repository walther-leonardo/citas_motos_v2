# Plan de actualización — Citas de motos v2

**Estado:** planificación funcional y técnica; no se ha iniciado la implementación.  
**Actualizado:** 2026-11-27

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
- Mostrar historial por cliente con fecha y hora, sede, estado, clasificación del servicio, agente y comentarios.
- Cada cita tendrá un ID único, estable y disponible para el API y el Excel.
- Cancelar cambia el estado y conserva la cita.
- Registrar quién editó o reprogramó, cuándo y los valores anteriores.
- En el planner, permitir arrastrar una cita a un espacio libre de otra fecha u hora dentro de la sede actual. Guardar al soltar y mostrar el resultado. Si el espacio ya no está libre, revertir y avisar.
- Para cambiar de sede, usar la acción **Editar**.

### Horarios y cupos

Pantalla de administración para definir por sede:

- Horario de lunes a viernes.
- Horario del sábado.
- Domingo cerrado.
- Intervalo de citas de 15, 20 o 30 minutos.
- Cantidad de espacios por intervalo.
- Fecha de vigencia para cambios de configuración.

Las citas existentes conservarán su horario aun cuando la configuración cambie. La capacidad actual de referencia es de dos espacios por intervalo de 20 minutos; debe contrastarse con la operación antes de migrar.

### Catálogo de servicios SAP

- Sustituir los tres desplegables legacy por una jerarquía de tres niveles basada en el catálogo vigente de SAP.
- Orden inicial de Nivel 1: Mecánica, B&P, Otros, PDI.
- Filtrar Nivel 2 por Nivel 1 y Nivel 3 por Nivel 2.
- Guardar en cada cita el texto de los tres niveles como snapshot, para que cambios futuros del catálogo no alteren el historial.
- Administradores autorizados mantienen el catálogo desde la web.

### Roles

- **Teleoperadora:** crear, buscar, editar, reprogramar y cancelar citas.
- **Supervisora y usuarios designados:** administrar horarios, cupos y catálogo; exportar a Excel.
- **Superadministrador:** gestionar altas/bajas de usuarios y asignar roles; consultar costos en una pantalla de solo lectura.

La pantalla de costos solo muestra información. La configuración de facturación se gestiona en las consolas de los proveedores.

### Consulta para análisis de call center

- Exponer una consulta autenticada de solo lectura que entregue la sábana completa de citas, con ID único y cancelaciones incluidas.
- Filtros independientes por rango de fecha de creación y por rango de fecha de agendamiento.
- Permitir paginación para evitar respuestas excesivamente grandes.
- Mantener los campos necesarios para analizar citas y contrastarlas con resultados del call center.
- La integración específica con cada herramienta de call center se realizará después; por ahora la API expondrá los datos.

### Exportación

- Mantener exportación a Excel.
- Disponible solo para supervisora y usuarios designados.
- Filtros independientes por fecha de creación y fecha de agendamiento.

### Acceso

- Cuentas individuales para el personal y roles sencillos.
- Contraseñas almacenadas mediante hash seguro; transporte HTTPS.
- Autenticación simple del API para los lectores del call center, con permiso de solo lectura.
- No colocar credenciales en Flutter ni en el repositorio.

## Migración de datos

- Migrar todo el historial de citas y la base de clientes/motos que siga disponible en la base actual.
- Bajar una muestra primero y documentar mapeo, formatos, duplicados, valores faltantes y compatibilidad.
- Reorganizar el modelo de datos si mejora mantenimiento y consistencia; mantener snapshots de datos de cliente y servicio en la cita para preservar el contexto histórico.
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

1. **Diagnóstico y muestra:** revisar muestra real de la base y completar el mapeo de datos y reglas de cupo.
2. **Diseño:** cerrar modelo MySQL, contratos API, roles, catálogo y configuración de calendario.
3. **MVP:** API, login, catálogo, disponibilidad, reserva atómica, agenda, búsqueda, planner y administración.
4. **Migración:** importar historial y clientes/motos; revisar conteos, IDs, estados y datos no migrados.
5. **Piloto y corte:** validar con teleoperadoras, migrar cambios finales, activar v2 y luego retirar Azure.
6. **Operación:** configurar alertas, revisar costos y documentar respaldos, restauración y soporte.

## Riesgos y decisiones de control

- Migrar de PostgreSQL a MySQL requiere adaptar consultas y revisar tipos de fecha, esquema e índices.
- Las reservas deben validarse y guardarse atómicamente para impedir duplicar cupos si varias teleoperadoras reservan a la vez.
- Si TiDB alcanza el tope acordado de US$5, la base bloqueará nuevas conexiones; definir procedimiento de aviso y ajuste de monto.
- Los servicios en free tiers pueden cambiar límites o condiciones; confirmar cuotas al desplegar.
- Los registros borrados físicamente no forman parte del origen activo; revisar respaldos si se requiere recuperar esos casos.

## Alcance de este documento

Este archivo guarda acuerdos y plan de trabajo. No contiene credenciales, cadenas de conexión, datos reales de clientes ni código de aplicación.

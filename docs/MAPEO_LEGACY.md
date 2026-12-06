# Mapeo preliminar del esquema legacy

**Propósito:** documentar de dónde sale cada dato de v2 y qué debe preservarse durante la migración.  
**Fuentes:** DDL PostgreSQL y muestras anonimizadas pequeñas. Los hallazgos basados solo en muestras se marcan como preliminares.

## Relación de las tablas

| Tabla legacy | Uso observado | Decisión para v2 |
|---|---|---|
| `logcitas` | Registro principal de la cita y datos históricos de contacto, vehículo, servicio y gestión | Migrar todos los registros disponibles como citas |
| `calendario` | Filas del planner con sede, fecha, hora, placa y `Idlog` | Usar para contrastar/validar la agenda histórica y recuperar citas faltantes si existe evidencia; no mantener una segunda copia de cada cita en v2 |
| `horario` | Intervalos de inicio/fin y estado, originalmente de 15 minutos | No migrar como configuración vigente; crear configuración inicial v2 por sede con 20 minutos y dos cupos, editable por administración |
| `sedes` | Catálogo de nombres de sede | Migrar sedes reconocidas como entidades relacionadas; resolver equivalencias de nombres antes de importar |
| `usuarios` | Cuentas legacy con categoría y contraseña antigua | No migrar cuentas ni claves; crear usuarios vigentes individualmente |
| `base1` | Intento de repositorio de clientes/motos que no se actualizó regularmente | Excluir; no crear padrón maestro de clientes ni motos |
| `factura`, `facturaauto`, `facturamoto` | Tablas ajenas al uso acordado para citas | Excluir |

## Mapeo de `logcitas`

| Campo legacy | Significado para v2 | Destino/transformación | Confianza |
|---|---|---|---|
| `id_lg` | ID histórico de la cita | Preservar como ID de la cita migrada; iniciar la generación de IDs nuevos por encima del máximo importado | Confirmado |
| `Usuario` | Usuario que creó la cita en el sistema anterior | Guardar como texto histórico (`created_by_legacy`); no asociar a la tabla de usuarios nuevos | Alto |
| `Fecha` | Fecha agendada | Convertir a tipo DATE sin cambiar el día | Confirmado; hay formatos de texto mixtos en la muestra |
| `Hora` | Hora agendada | Convertir a tipo TIME sin redondearla | Confirmado |
| `Placa` | Placa del vehículo | Guardar como snapshot en la cita, normalizando espacios externos; conservar el valor original en staging para auditoría | Alto |
| `Modelo` | Modelo del vehículo | Guardar como snapshot textual opcional | Alto |
| `Nveh` | Campo heterogéneo: la muestra agregada contiene marcadores vacíos y valores que parecen pertenecer a modelo o placa | Preservar solo como `legacy_nveh` de texto; no convertir en tipo de vehículo. En citas históricas, `vehicle_type` queda sin valor si no hay otra fuente confiable | Confirmado que no es confiable como tipo
| `Nombre` | Nombre/contacto asociado a la cita | Guardar como snapshot; no crear ficha maestra | Confirmado |
| `Documento` | Documento/DNI de contacto | Guardar como snapshot opcional; no asumir validez solo por formato | Alto |
| `Correo` | Correo asociado | Guardar como snapshot opcional, preservando histórico | Alto |
| `Telefono` | Teléfono asociado | Guardar como snapshot opcional; permitir formatos históricos | Confirmado |
| `TipoProblema` | Nivel 1 histórico del servicio | Copiar el texto exactamente en el nivel 1 histórico | Confirmado por acuerdo |
| `SuptipoProblema` | Nivel 2 histórico del servicio | Copiar el texto exactamente en el nivel 2 histórico | Confirmado por acuerdo |
| `TipoLlamada` | Nivel 3 histórico del servicio | Copiar el texto exactamente en el nivel 3 histórico | Confirmado por acuerdo |
| `Sede` | Sede de la cita | Relacionar con sede v2 tras resolver alias; conservar también el texto original | Confirmado; alias pendientes |
| `Comentarios` | Motivo/notas de la cita | Guardar como texto opcional; no imponer su contenido como categoría | Alto |
| `FechaRegistro` | Fecha de creación de la cita | Convertir a tipo DATE; fecha de creación confirmada por el usuario y el perfil agregado indica formato d-m-yyyy en las 82,994 filas | Confirmado
| `Edicion` | Campo legacy relacionado con edición | Conservar el valor bruto en staging hasta comparar con `UsuarioEditor` | Pendiente: coexiste otro campo con nombre similar |
| `FechaModificado` | Señala que el registro fue modificado; el registro original se sobrescribía | Conservar si tiene valor; no prometer historial de valores anteriores | Semántica confirmada; las 82,994 filas consultadas lo tienen vacío
| `FechaEliminado` | Si tiene valor, la cita fue cancelada; indica cuándo | Mapear estado a Cancelada y conservar fecha de cancelación cuando exista | Semántica confirmada; las 82,994 filas consultadas lo tienen vacío
| `UsuarioEditor` | Campo adicional de editor en el DDL | Conservar texto bruto hasta revisar uso y relación con `Edicion` | Pendiente |

### Regla de conservación histórica

El registro migrado debe preservar los valores de contacto, vehículo, sede y servicio que quedaron guardados en la cita. El catálogo SAP solo controla las citas nuevas. No se redondean ni recalculan las horas históricas para ajustarlas a tramos de 20 minutos.

La migración debe conservar en una tabla/archivo de staging el ID y los valores originales, junto con el resultado de conversión. Las filas que no se puedan convertir se reportan para revisión; no se descartan silenciosamente.

## Mapeo de `calendario`

| Campo legacy | Uso | Regla preliminar |
|---|---|---|
| `id_cal` | ID propio de la fila de planner | No es el ID de cita; puede conservarse solo en staging si se requiere trazabilidad |
| `Sede` | Sede del planner | Comparar con `logcitas.Sede`; no sobreescribir la sede de la cita sin resolver discrepancias |
| `Fecha` | Fecha del planner | Comparar con `logcitas.Fecha` tras normalizar formatos |
| `Hora` | Hora del planner | Comparar con `logcitas.Hora` sin ajuste de intervalo |
| `Placa` | Copia de la placa en planner | Usar solo como control de consistencia |
| `Idlog` | Enlace conceptual a `logcitas.id_lg` | Candidato a FK histórica; declarar FK en v2 solo después de medir nulos, huérfanos y duplicados |

**Diseño recomendado:** v2 tendrá una sola cita con fecha, hora y sede, y el planner se construirá consultando las citas activas junto a la configuración de horarios/capacidad. Así se evita el desfase que hoy puede producir mantener la cita y su ocupación en tablas separadas.

## Elementos que faltan para cerrar el mapeo

1. Conteos de tablas y estado de integridad de `calendario.Idlog`.
2. Lista agregada de nombres de sedes y variantes históricas.
3. Las cuatro sedes históricas —Panama, San Miguel, SM MML y Surquillo— quedan habilitadas para nuevas citas.
4. Cuantificar filas irregulares y placeholders en campos además de `Nveh`, usando un respaldo/exportación completa.
5. Mantener `Edicion` y `UsuarioEditor` en staging si se recuperaran datos de otro respaldo; en el conjunto consultado ambos están vacíos.

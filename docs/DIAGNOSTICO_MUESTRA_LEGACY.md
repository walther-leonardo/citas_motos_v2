# Diagnóstico inicial de la muestra legacy

**Estado:** observaciones preliminares; no equivalen a una auditoría completa de la base productiva.  
**Fuente:** DDL y archivos pequeños con datos alterados compartidos el 27-11-2026.

## Tablas relevantes

- `logcitas` contiene los datos principales de cada cita, incluyendo campos de contacto/vehículo, tres niveles de servicio, sede, comentarios, usuario, creación, modificación y cancelación.
- `calendario` contiene sede, fecha, hora, placa e `Idlog`, que apunta conceptualmente a `logcitas.id_lg`. El DDL actual no declara esa llave foránea.
- `horario` contiene inicio, fin, etiqueta del intervalo y estado, pero no identifica sede ni día de semana. Su significado operativo debe contrastarse con el comportamiento real del sistema.
- `sedes` es un catálogo de nombres. `usuarios` queda fuera de la migración según el acuerdo.
- `base1`, `factura`, `facturaauto` y `facturamoto` quedan fuera del alcance inicial.

## Observaciones de calidad y formato

- Las fechas y horas se guardan como texto en las tablas legacy. En la muestra de citas aparecen fechas con formatos distintos (por ejemplo, día/mes/año con separadores distintos); la migración tendrá que normalizarlas y registrar filas que no se puedan interpretar.
- Hay datos incompletos o marcadores como punto, guion o texto de “vacío”. No se deben convertir automáticamente todos en el mismo valor sin acordar reglas.
- La muestra de CSV incluye filas irregulares que parecen comentarios o continuaciones de texto, no citas completas. El importador tendrá que detectar y reportar estas filas en vez de asumir que cada línea es una cita.
- La muestra de `horario` contiene tramos de 15 minutos. Esto no coincide con la configuración operativa que se había descrito como 20 minutos y dos espacios por tramo. Puede ser una prueba, una configuración distinta o una muestra de otro momento; falta confirmarlo.
- El vínculo por `Idlog` es una base útil para migrar la relación entre cita y planner, pero hay que medir cuántas citas tienen cero, uno o varios registros relacionados y cuántos calendarios apuntan a un ID inexistente.
- El esquema legacy usa claves primarias, pero no llaves foráneas declaradas entre estas tablas. En v2 se implementarán las relaciones acordadas y se preservará el ID legacy de cada cita migrada.

## Decisiones de diseño que se mantienen

- La cita será el registro histórico completo: conservará una copia de datos de contacto, vehículo, sede y textos de servicio usados en ese momento.
- Las nuevas configuraciones de sede, horario, intervalo, capacidad y catálogo se modelarán por separado de las citas históricas.
- Los textos de los tres niveles del servicio legacy permanecerán intactos; el catálogo nuevo se aplicará a citas creadas en v2.
- Los resultados del proceso de migración deberán incluir conteos y un archivo de errores/revisión manual, además de las filas migradas.

## Próximas comprobaciones

1. Confirmar si el horario vigente es de 20 minutos con dos cupos, y explicar por qué la muestra de `horario` tiene 15 minutos.
2. Obtener conteos agregados por tabla/estado y métricas de integridad de `calendario.Idlog` desde la base origen, sin exponer datos personales.
3. Revisar si el formato de fechas de la muestra representa todo el histórico o si existen más variantes.
4. Completar el modelo MySQL/TiDB y el contrato de endpoints antes de conectar la pantalla Flutter a datos reales.

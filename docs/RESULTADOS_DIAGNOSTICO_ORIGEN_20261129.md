# Resultados agregados del diagnóstico PostgreSQL

**Fecha de revisión:** 2026-11-29  
**Fuente:** consultas de solo lectura ejecutadas en la base origen; resultados agregados compartidos por el usuario. No se copiaron datos personales a este documento.

## Volumen

| Tabla | Filas |
|---|---:|
| `logcitas` | 82,994 |
| `calendario` | 82,995 |
| `horario` | 44 |
| `sedes` | 2 |

La muestra de 10–35 filas compartida anteriormente no era representativa del volumen completo, pero los conteos agregados ya permiten cerrar varias validaciones estructurales.

## Completitud, estados y fechas

- La consulta no encontró campos vacíos en placa, nombre, teléfono, documento, sede, fecha/hora agendada ni fecha de registro.
- Este resultado mide solo vacío/nulo. No significa que todos los valores sean válidos: `Nveh` demuestra que puede haber marcadores como punto o guion.
- Las 82,994 citas tienen `Fecha` y `FechaRegistro` con forma `d-m-yyyy`; no se detectaron otros formatos superficiales en esas dos columnas.
- `FechaEliminado`, `FechaModificado`, `Edicion` y `UsuarioEditor` están vacíos en las 82,994 filas consultadas.
- Por tanto, el conjunto activo no contiene citas marcadas como canceladas ni datos de última modificación. Esto no prueba que nunca hubiera cancelaciones. La revisión del API legacy encontró eliminación física al cancelar; esas citas no se pueden recuperar desde estas tablas activas salvo que exista un respaldo distinto.

## Relación calendario–citas

- Hay 82,995 filas en `calendario` y 82,994 citas en `logcitas`.
- No hay `Idlog` nulo ni IDs duplicados en calendario.
- Las 82,994 citas tienen exactamente una fila enlazada por `Idlog`.
- Una fila de calendario apunta a un ID que no existe en `logcitas`.
- Las 82,994 filas enlazadas coinciden en sede, fecha, hora y placa según los valores comparados.

**Conclusión:** `calendario.Idlog` es una relación uno a uno para las citas presentes en el conjunto consultado, con un registro huérfano en calendario. En v2 conviene guardar fecha/hora/sede en la cita y construir el planner desde la cita y la configuración de capacidad, sin duplicar cada cita en una tabla calendario. La FK histórica deberá aplicarse a las citas importadas válidas; el huérfano se conserva en el reporte de excepciones, no como cita inventada.

El único exceso de calendario coincide numéricamente con San Miguel (+1 frente a logcitas). Esto sugiere que el huérfano pertenece a esa sede, pero no se consultó el registro individual y no se afirma como hecho.

## Sedes y horario

Los valores encontrados en `logcitas` y `calendario` son:

| Sede legacy | Citas / filas calendario |
|---|---:|
| Panama | 15,110 |
| San Miguel | 22,136 / 22,137 |
| SM MML | 23,525 |
| Surquillo | 22,223 |

La tabla catálogo `sedes` contiene solo San Miguel y Surquillo. El catálogo legacy está incompleto respecto a las citas históricas; no debe ser la única fuente para construir las sedes de v2. Migrar los cuatro nombres históricos, conservar el texto original y las cuatro sedes —Panama, San Miguel, SM MML y Surquillo— quedan confirmadas para nuevas citas.

`horario` tiene 44 intervalos únicos de 15 minutos, desde 07:00 hasta 18:00, todos con estado `ok`. El esquema no relaciona esos intervalos a una sede o día. Para v2, iniciar con intervalo de 20 minutos por sede según el acuerdo del negocio y configurar L–V, sábado y cierres por separado.

## Campo `Nveh`

La distribución agregada muestra 51,273 puntos, 3,440 dobles puntos y 187 vacíos, es decir, 54,900 filas (aprox. 66.2%) sin un tipo de vehículo utilizable. Entre los demás valores aparecen entradas que parecen pertenecer a más de un concepto. Por esto:

- No mapear `Nveh` al campo nuevo de tipo de vehículo.
- Conservar su valor bruto solo como `legacy_nveh` si es útil para auditoría/migración.
- Dejar el tipo de vehículo histórico vacío si ninguna otra fuente lo confirma.
- Para citas nuevas, capturar modelo y tipo de vehículo en campos separados.

## Consecuencias para el modelo y la migración

1. Preservar los 82,994 IDs `id_lg` y elevar la secuencia/contador de IDs nuevos por encima del máximo importado.
2. Convertir fechas de `Fecha` y `FechaRegistro` desde `d-m-yyyy` a DATE; convertir `Hora` a TIME. Conservar valores originales en staging.
3. Copiar sede, contacto, vehículo y los tres textos de servicio como snapshots históricos, sin crear ficha maestra ni reinterpretar servicios.
4. Mantener la fila de calendario huérfana en el informe de excepciones; no crear una cita ficticia para satisfacer una FK.
5. Las cancelaciones y modificaciones históricas no están presentes en estas columnas del conjunto activo. Cualquier historia adicional dependerá de respaldos externos.
6. La tabla `sedes` legacy requiere reconciliación; incorporar los cuatro nombres utilizados en citas, con su etiqueta original, y marcar las cuatro como activas para nuevas citas.

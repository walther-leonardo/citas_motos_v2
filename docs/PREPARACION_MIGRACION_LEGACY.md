# Preparación del historial legacy

El catálogo, usuarios y reportes nuevos ya funcionan en v2. Antes de importar el historial de `logcitas`, revisar una exportación completa en local. **Esta etapa solo lee archivos y genera observaciones; no escribe en TiDB.**

## Horarios operativos confirmados

Las sedes Panama, San Miguel, SM MML y Surquillo comparten esta configuración:

| Días | Abre | Cierra | Intervalo | Cupos |
|---|---:|---:|---:|---:|
| Lunes a viernes | 07:00 | 18:00 | 20 min | 2 |
| Sábado | 07:00 | 13:00 | 20 min | 2 |
| Domingo | Cerrado | | | |

No hay cierres extraordinarios conocidos. Configurar la vigencia y cada sede desde la pantalla **Horarios**. La última hora de inicio es 17:40 entre semana y 12:40 los sábados. La capacidad de 2 proviene de la regla operativa acordada anteriormente.

## Exportación y diagnóstico local

1. En DBeaver, conectado a PostgreSQL legacy, ejecutar `backend/migrations/003_export_legacy.sql`. La consulta solo lee `public.logcitas`.
2. Exportar el resultado como CSV UTF-8, **con fila de encabezados**, separador coma (o punto y coma si se indica `--delimiter ';'`). Guardar en `backend/legacy_import/logcitas.csv`. Ese directorio está ignorado por Git.
3. Desde `backend`, ejecutar:

```powershell
python migrations/preview_legacy.py --csv legacy_import/logcitas.csv --out legacy_import/reporte
```

4. Revisar `legacy_import/reporte/summary.json` y `issues.csv`. Este último contiene número de fila, ID, campo y tipo de problema, sin incluir datos de contacto, placa ni comentarios. No compartir ni subir a GitHub el CSV original, porque contiene datos personales.

El diagnóstico cuenta filas sin observaciones, IDs duplicados, fechas y horas ilegibles, sedes no reconocidas, datos mínimos ausentes y textos que superan las columnas de TiDB. Reconoce fechas ISO, `d-m-aaaa` y `d/m/aaaa`, pero no adivina formatos ambiguos. El conteo anterior fue **82,994 citas**; puede crecer si el sistema legacy sigue en uso.

**Pendiente antes de escribir en TiDB:** revisar las excepciones reales, decidir cómo conservar filas incompletas y cancelaciones con fecha sin hora, tomar respaldo de la base destino y confirmar un método de importación repetible que no altere las citas v2. La fila huérfana de `calendario` no debe convertirse en una cita inventada.

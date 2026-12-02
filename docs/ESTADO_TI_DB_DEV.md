# Estado del ambiente TiDB de desarrollo

**Actualizado:** 2026-12-02  
**Instancia:** `citas-motos-dev`  
**Plan y compatibilidad:** TiDB Cloud Starter, MySQL Compatible  
**Versión confirmada:** `8.0.11-TiDB-v8.5.3-serverless`  
**Proyecto:** `citas-motos-v2`  
**Proveedor/región:** AWS, Oregon (`us-west-2`)  
**Límite mensual configurado:** US$5

## Red y acceso

El endpoint público está habilitado. La regla `Allow_all_public_connections` permite conexiones desde cualquier IP. Se acepta esta configuración para evitar administrar IPs individuales de las teleoperadoras, que pueden conectarse desde distintas redes.

Las conexiones públicas deben usar TLS. La aplicación Flutter no se conectará directamente a TiDB: solo la API tendrá acceso a la base. Las credenciales no se guardan en este repositorio ni en el frontend.

## Estado

- Instancia creada y visible en TiDB Cloud.
- Versión 8.5.3 serverless confirmada desde SQL Editor; cumple el mínimo de versión previsto para las llaves foráneas.
- Regla de red amplia confirmada por el propietario.
- El esquema inicial `001_initial_schema.sql` se ejecutó en la instancia de desarrollo.
- La carga `002_seed_service_catalog.sql` terminó correctamente; TiDB reportó 140 filas afectadas en la inserción de Nivel 3.
- Conteos verificados: 3 roles, 4 sedes, 4 registros en Nivel 1, 17 en Nivel 2, 140 en Nivel 3 y 19 llaves foráneas.
- Aún no se ha importado historial.
- La API se conectó desde el equipo local con TLS; `/health/database` devolvió `connected`.
- La rama contiene endpoints de solo lectura para las sedes y el catálogo SAP; falta sincronizarlos y verificarlos desde el equipo local.
- No se han registrado credenciales, contraseñas, cadenas de conexión ni certificado en el repositorio.

## Siguientes pasos

1. Sincronizar la rama y verificar `/api/v1/branches` y las rutas del catálogo en `/docs`.
2. Implementar los endpoints de disponibilidad y gestión de citas.
3. Mantener esta instancia como desarrollo; hacer la migración histórica cuando el proceso de importación esté listo.

La regla pública amplia facilita el acceso desde IPs cambiantes, pero hace que el endpoint sea alcanzable desde Internet. El control de acceso de base sigue dependiendo de credenciales y TLS; por ello, las credenciales deben permanecer únicamente en el backend y en un almacén local/de despliegue apropiado.

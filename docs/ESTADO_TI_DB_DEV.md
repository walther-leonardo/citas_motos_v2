# Estado del ambiente TiDB de desarrollo

**Actualizado:** 2026-12-01  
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
- El esquema inicial `001_initial_schema.sql` se ejecutó en la instancia de desarrollo; las tablas aparecen en el esquema `citas_motos_v2`.
- Catálogo de 140 rutas y validación de llaves foráneas pendientes de verificación.
- Aún no se ha importado historial.
- No se han registrado credenciales, contraseñas, cadenas de conexión ni certificado en el repositorio.

## Siguientes pasos

1. Ejecutar `backend/migrations/002_seed_service_catalog.sql`.
2. Verificar niveles, sedes y llaves foráneas en TiDB.
3. Confirmar la conexión TLS desde un cliente local o la API.
4. Configurar la API para conectarse usando secretos fuera del repositorio.
5. Mantener esta instancia como desarrollo; hacer la migración histórica cuando el proceso de importación esté listo.

La regla pública amplia facilita el acceso desde IPs cambiantes, pero hace que el endpoint sea alcanzable desde Internet. El control de acceso de base sigue dependiendo de credenciales y TLS; por ello, las credenciales deben permanecer únicamente en el backend y en un almacén local/de despliegue apropiado.

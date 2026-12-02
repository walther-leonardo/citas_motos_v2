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
- Los endpoints de sedes y catálogo SAP se sincronizaron y verificaron localmente en Swagger; las cuatro sedes y los niveles SAP responden correctamente.
- `GET /api/v1/availability` se sincronizó y respondió HTTP 409 para una sede sin horario configurado, resultado esperado.
- El login `POST /api/v1/auth/token` respondió HTTP 200 localmente.
- La rama incluye autenticación, roles, cambio de clave y administración de usuarios.
- También incluye horarios versionados por sede (L-V igual, sábado independiente, domingo cerrado), intervalos, cupos y cierres puntuales. Estas rutas administrativas todavía no se han sincronizado ni validado localmente.
- No se han registrado credenciales, contraseñas, cadenas de conexión ni certificado en el repositorio.

## Siguientes pasos

1. Sincronizar la rama e instalar dependencias. Mantener `JWT_SECRET_KEY` en `backend/.env`; no compartirlo.
2. En Swagger, iniciar sesión y pulsar **Authorize**. Verificar lectura/escritura de horarios por sede y cierres puntuales con datos aprobados por el negocio.
3. Consultar disponibilidad para las fechas configuradas. Después, implementar reservas transaccionales y gestión de citas. Mantener esta instancia como desarrollo; migrar el historial cuando el importador esté listo.

La regla pública amplia facilita el acceso desde IPs cambiantes, pero hace que el endpoint sea alcanzable desde Internet. El control de acceso de base sigue dependiendo de credenciales y TLS; por ello, las credenciales deben permanecer únicamente en el backend y en un almacén local/de despliegue apropiado.

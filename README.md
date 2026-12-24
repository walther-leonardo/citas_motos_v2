# Citas Motos v2

Nueva aplicación interna para agendamiento de citas de motos.

## Estructura

- `frontend/`: aplicación web Flutter, desplegable de forma independiente en Firebase Hosting.
- `backend/`: API Python con FastAPI, desplegable de forma independiente en Google Cloud Run.
- `docs/PLAN_CITAS_MOTOS_V2.md`: decisiones y alcance acordados.
- `docs/ESTADO_TI_DB_DEV.md`: estado y pasos de configuración de TiDB.

Aunque viven en un solo repositorio, frontend y API tienen dependencias, configuración y despliegues separados. Esto mantiene el trabajo coordinado y evita duplicar documentación.

## Estado actual

El esquema y el catálogo SAP están creados y verificados en TiDB de desarrollo. La API ya se conectó a TiDB por TLS desde el equipo local. Los endpoints de sedes y catálogo se verificaron localmente; la disponibilidad se sincronizó y devolvió el 409 esperado porque aún no hay horarios. La rama ahora incluye autenticación, roles y administración básica de usuarios; estos cambios están pendientes de instalación y verificación local. La administración de horarios, agenda, búsqueda, migración y despliegue siguen pendientes.

No incluir secretos, contraseñas ni datos reales en este repositorio.

## API local

Requiere una versión de Python compatible con las dependencias de `backend/requirements.txt`.

Desde la raíz del repositorio, crea el entorno virtual:

```powershell
py -m venv .venv
./.venv/Scripts/Activate.ps1
python -m pip install --upgrade pip
python -m pip install -r backend/requirements.txt
Copy-Item backend/.env.example backend/.env
```

Edita `backend/.env` con el host, usuario y contraseña que muestra TiDB Cloud en 'Connect'. Descarga el certificado CA desde esa pantalla y coloca su ruta local en `TIDB_CA_PATH`. Genera una clave local con `python -c "import secrets; print(secrets.token_urlsafe(48))"` y copia el resultado en `JWT_SECRET_KEY`. No compartas ni subas `backend/.env`; está excluido por Git.

Crea la primera cuenta de superadministrador una sola vez, antes de iniciar la API. El comando solicita usuario, nombre y una clave personal; solo funciona si `app_users` está vacía:

```powershell
Set-Location backend
python -m app.bootstrap_admin
```

Luego inicia la API:

```powershell
uvicorn app.main:app --reload
```

### Endpoints disponibles en la rama

- `GET /health` y `GET /health/database`: verifican la API y su conexión TLS a TiDB.
- `POST /api/v1/auth/token`: inicia sesión con JSON `{"username":"...","password":"..."}` y devuelve un bearer token.
- `GET /api/v1/auth/me`: devuelve el usuario autenticado y su rol.
- `POST /api/v1/auth/change-password`: cambia la clave y entrega un token nuevo.
- `GET /api/v1/admin/users`, `POST /api/v1/admin/users`, `PATCH /api/v1/admin/users/{id}/access`, `POST /api/v1/admin/users/{id}/temporary-password` y `PATCH /api/v1/admin/users/{id}/active`: administración de usuarios exclusiva del superadministrador. Las claves temporales se generan y se muestran una sola vez; al primer ingreso se deben cambiar.
- `GET /api/v1/branches` y rutas `/api/v1/catalog/...`: consultan sedes y catálogo.
- `GET /api/v1/availability?branch_id={id}&date=YYYY-MM-DD`: consulta cupos hoy o en los próximos 14 días. Requiere horario configurado y devuelve `409` si aún no existe.
- `POST /api/v1/appointments/holds` y `DELETE /api/v1/appointments/holds/{hold_id}`: apartan un cupo durante 5 minutos y permiten liberarlo.
- `POST /api/v1/appointments`: guarda la cita usando el hold vigente, verifica cupo y relación de los tres niveles SAP dentro de una transacción, y registra auditoría.
- `POST /api/v1/appointments/{id}/cancel`: cancela sin borrar historial y libera el cupo.
- `GET /api/v1/admin/branches/{id}/schedules` y `PUT /api/v1/admin/branches/{id}/schedule`: consultan y guardan horarios por vigencia. Lunes a viernes comparten horario, sábado se configura aparte y domingo queda cerrado.
- `GET/POST /api/v1/admin/branches/{id}/closures` y `DELETE /api/v1/admin/branches/{id}/closures/{closure_id}`: administran cierres puntuales. Estas rutas requieren rol supervisor o superadmin.

Las rutas de sedes, catálogo, disponibilidad y administración requieren autenticación. En `/docs`, inicia sesión en `POST /api/v1/auth/token`, copia `access_token`, pulsa **Authorize** e ingresa el token. Las claves se guardan con hash Argon2; los tokens duran 8 horas y se invalidan al cambiar/restablecer la clave o desactivar la cuenta.

`http://127.0.0.1:8000/docs` muestra la documentación interactiva de la API.
## Flutter

Desde la carpeta `frontend`, ejecutar `flutter pub get` y `flutter run -d chrome`. Flutter 3.47.0 está instalado localmente; la versión objetivo del proyecto aún debe fijarse.
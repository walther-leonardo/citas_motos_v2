# Citas Motos v2

Nueva aplicación interna para agendamiento de citas de motos.

## Estructura

- `frontend/`: aplicación web Flutter, desplegable de forma independiente en Firebase Hosting.
- `backend/`: API Python con FastAPI, desplegable de forma independiente en Google Cloud Run.
- `docs/PLAN_CITAS_MOTOS_V2.md`: decisiones y alcance acordados.
- `docs/ESTADO_TI_DB_DEV.md`: estado y pasos de configuración de TiDB.

Aunque viven en un solo repositorio, frontend y API tienen dependencias, configuración y despliegues separados. Esto mantiene el trabajo coordinado y evita duplicar documentación.

## Estado actual

El esquema y el catálogo SAP están creados y verificados en TiDB de desarrollo. La API ya se conectó a TiDB por TLS desde el equipo local. Los endpoints de sedes y catálogo están sincronizados y verificados localmente. La rama incluye además disponibilidad por sede y fecha según horarios configurados; este endpoint está pendiente de sincronización y validación local. Autenticación, administración de horarios, agenda, búsqueda, migración y despliegue siguen pendientes.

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

Edita `backend/.env` con el host, usuario y contraseña que muestra TiDB Cloud en 'Connect'. Descarga el certificado CA desde esa pantalla y coloca su ruta local en `TIDB_CA_PATH`. No compartas ni subas `backend/.env`; está excluido por Git.

Luego inicia la API:

```powershell
Set-Location backend
uvicorn app.main:app --reload
```

### Endpoints disponibles en la rama

- `GET /health`: comprueba que la API está activa.
- `GET /health/database`: comprueba la conexión TLS a TiDB.
- `GET /api/v1/branches`: lista sedes activas.
- `GET /api/v1/catalog/levels/1`: lista Nivel 1.
- `GET /api/v1/catalog/levels/2?level_1_id={id}`: lista Nivel 2 de un Nivel 1.
- `GET /api/v1/catalog/levels/3?level_2_id={id}`: lista Nivel 3 de un Nivel 2.
- `GET /api/v1/availability?branch_id={id}&date=YYYY-MM-DD`: consulta cupos para una fecha entre hoy y los próximos 14 días, usando el horario y capacidad configurados para esa sede. Devuelve error `409` si aún no existe configuración horaria; no se presuponen horarios.

`http://127.0.0.1:8000/docs` muestra la documentación interactiva de la API.

## Flutter

Desde la carpeta `frontend`, ejecutar `flutter pub get` y `flutter run -d chrome`. Flutter 3.47.0 está instalado localmente; la versión objetivo del proyecto aún debe fijarse.
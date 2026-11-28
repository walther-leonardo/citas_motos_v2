# Citas Motos v2

Nueva aplicación interna para agendamiento de citas de motos.

## Estructura

- `frontend/`: aplicación web Flutter, desplegable de forma independiente en Firebase Hosting.
- `backend/`: API Python con FastAPI, desplegable de forma independiente en Google Cloud Run.
- `docs/PLAN_CITAS_MOTOS_V2.md`: decisiones y alcance acordados.

Aunque viven en un solo repositorio, frontend y API tienen dependencias, configuración y despliegues separados. Esto mantiene el trabajo coordinado y evita duplicar documentación.

## Estado actual

La rama `feature/v2-foundation` contiene el esqueleto inicial. La conexión con la base de datos, autenticación, agenda, migración y despliegue se incorporarán luego de validar el modelo y los contratos de API.

No incluir secretos, contraseñas ni datos reales en este repositorio.

## API local

Requiere Python 3.15 o compatible con las dependencias declaradas.

```powershell
cd backend
py -3.15 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
uvicorn app.main:app --reload
```

La verificación inicial de disponibilidad queda en `http://127.0.0.1:8000/health`. La documentación interactiva de la API está en `http://127.0.0.1:8000/docs`.

## Flutter

Desde la carpeta `frontend`, ejecutar `flutter pub get` y `flutter run -d chrome`. La instalación local de Flutter todavía debe verificarse antes de fijar la versión objetivo del proyecto.

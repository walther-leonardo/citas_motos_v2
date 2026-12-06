# Despliegue piloto: Cloud Run y Firebase Hosting

La carga histórica se ejecuta localmente contra TiDB y se concilia antes de
publicar. No colocar el CSV legacy, la contraseña de TiDB, la clave JWT ni el
archivo `.env` en GitHub o en Flutter Web.

## 1. Preparar proyecto de Google

Usar un proyecto Firebase vinculado a Google Cloud con facturación habilitada.
Proyecto creado: `planner-moto-2027` (número `542448839745`). Configurar alertas de presupuesto; una alerta no
bloquea gastos. `tidb-password` y `jwt-secret` ya fueron creados por el usuario en Secret Manager.
Dar a la identidad del servicio Cloud Run acceso de lectura a ambos secretos.
Activar Cloud Run, Cloud Build, Artifact Registry y Secret Manager.

Google Cloud CLI y Firebase CLI están instaladas y autenticadas en el
terminal del usuario. Confirmar en esa terminal `gcloud --version` y
`firebase --version` antes de desplegar.

### Identidad de la API y secretos

Crear una cuenta de servicio dedicada y conceder acceso de lectura a cada
secreto, sin copiar su contenido en comandos:

```powershell
gcloud iam service-accounts create citas-motos-api --display-name="Citas Motos API" --project=planner-moto-2027
gcloud secrets add-iam-policy-binding tidb-password --member="serviceAccount:citas-motos-api@planner-moto-2027.iam.gserviceaccount.com" --role="roles/secretmanager.secretAccessor" --project=planner-moto-2027
gcloud secrets add-iam-policy-binding jwt-secret --member="serviceAccount:citas-motos-api@planner-moto-2027.iam.gserviceaccount.com" --role="roles/secretmanager.secretAccessor" --project=planner-moto-2027
```

## 2. API en Cloud Run

`backend/Dockerfile` ejecuta FastAPI en `0.0.0.0:$PORT` con Python 3.12.
`backend/.gcloudignore` excluye `.env`, CSV históricos y certificados
locales **del archivo fuente enviado a Cloud Build**; `.dockerignore`
los excluye además del contexto de la imagen. Antes de enviar, comprobar
`gcloud meta list-files-for-upload` desde `backend` y confirmar
que no aparezcan `.env` ni `legacy_import`.

Configurar en Cloud Run (consola o CLI):

- Servicio: `citas-motos-api`; región a elegir cerca de TiDB y usuarios.
- Acceso HTTP público: el navegador requiere llegar al API; los endpoints
  operativos siguen usando autenticación propia. Restricción CORS:
  `FRONTEND_ORIGINS=https://ID_PROYECTO.web.app,https://ID_PROYECTO.firebaseapp.com`.
- Variables de entorno: `TIDB_HOST`, `TIDB_PORT=4000`, `TIDB_USER`,
  `TIDB_DATABASE=citas_motos_v2`,
  `TIDB_CA_PATH=/etc/ssl/certs/ca-certificates.crt`.
- Secretos como variables: `TIDB_PASSWORD` desde `tidb-password` y
  `JWT_SECRET_KEY` desde `jwt-secret`.
- Iniciar con cero instancias mínimas y dos máximas. Ajustar después de
  observar latencia y conexiones a TiDB.

Desde `backend`, una vez configuradas identidad, secretos y proyecto:

```powershell
gcloud config set project planner-moto-2027
gcloud meta list-files-for-upload
gcloud run deploy citas-motos-api --source . --project=planner-moto-2027 --region=us-west1 --allow-unauthenticated --service-account=citas-motos-api@planner-moto-2027.iam.gserviceaccount.com --min-instances=0 --max-instances=2 --set-env-vars="TIDB_HOST=HOST_DE_ENV,TIDB_PORT=4000,TIDB_USER=USUARIO_DE_ENV,TIDB_DATABASE=citas_motos_v2,TIDB_CA_PATH=/etc/ssl/certs/ca-certificates.crt,FRONTEND_ORIGINS=https://planner-moto-2027.web.app" --set-secrets="TIDB_PASSWORD=tidb-password:latest,JWT_SECRET_KEY=jwt-secret:latest"
```

Sustituir únicamente `HOST_DE_ENV` y `USUARIO_DE_ENV` con los valores
`TIDB_HOST` y `TIDB_USER` de `backend/.env`. No copiar la contraseña ni
la clave JWT en el terminal: Cloud Run las obtiene de Secret Manager.
Confirmar facturación del proyecto antes del despliegue. Si se usa CLI para crear
secretos, introducir sus valores por un método que no los imprima en el
historial de PowerShell. Si `/health` funciona pero `/health/database` no, comprobar certificado,
secreto, nombre de base y reglas de firewall del Public Endpoint en TiDB.
Cloud Run necesita salida de red hacia TiDB; si el firewall solo autoriza
la IP de la laptop, esa regla no alcanza al contenedor. No subir el
certificado descargado de la laptop: el contenedor usa el almacén CA del
sistema para TLS verificado. Validar `/health` y `/health/database` en la URL
HTTPS de Cloud Run antes de compilar el frontend. No poner `127.0.0.1`
como URL del API en el build público.

## 3. Flutter Web en Firebase Hosting

`frontend/firebase.json` publica `build/web` y enruta rutas internas a
`index.html`. Desde `frontend`, con Firebase CLI autenticada y el proyecto
seleccionado:

```powershell
flutter build web --release --dart-define=API_BASE_URL=https://URL_API_CLOUD_RUN
firebase deploy --only hosting --project ID_PROYECTO
```

La URL del API es pública porque forma parte del JavaScript servido al
navegador; nunca incrustar claves en `--dart-define`. Validar login,
planner, búsqueda y exportación en `https://ID_PROYECTO.web.app`. Para
habilitar otro dominio, añadir su origen HTTPS exacto a
`FRONTEND_ORIGINS` y crear nueva revisión de Cloud Run.

## 4. Corte operativo

No hacer la limpieza definitiva de citas durante la presentación. Tras
exportar nuevamente el origen y validar la conversión de citas futuras,
detener escrituras en ambas webs y seguir
`docs/CARGA_HISTORIAL_LEGACY.md`: limpiar las citas de práctica y
auditoría, cargar el CSV final, conciliar conteos y citas próximas, y solo
entonces habilitar v2 para agendar.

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

## 2. API en Cloud Run (PowerShell)

Ya comprobaste `gcloud meta list-files-for-upload`: no aparecen `.env` ni
`legacy_import/`. La carpeta `migrations/` sí puede aparecer en la lista,
pero el Dockerfile solo copia `app/` y `requirements.txt` a la imagen final.

### A. Dar acceso a los secretos

Si todavía no ejecutaste los tres comandos de la sección anterior, ejecútalos
ahora. Si la cuenta de servicio ya fue creada, no repitas el comando
`gcloud iam service-accounts create`; los dos comandos
`gcloud secrets add-iam-policy-binding` sí se pueden volver a ejecutar.

### B. Tomar dos valores de tu archivo local

En `backend/.env`, busca solo estas líneas:

- `TIDB_HOST=...`: copia el texto después del signo `=`.
- `TIDB_USER=...`: copia el texto después del signo `=`.

No copies `TIDB_PASSWORD` ni `JWT_SECRET_KEY` en la terminal: los
leerá Cloud Run de Secret Manager. La ruta Windows de `TIDB_CA_PATH`
tampoco se utiliza en Cloud Run; el contenedor usa su certificado CA
del sistema operativo.

Desde `backend`, asigna los dos valores en la misma terminal. Ejemplo
ilustrativo, **reemplaza ambos textos**:

```powershell
$tidbHost = 'HOST_DE_TU_ENV'
$tidbUser = 'USUARIO_DE_TU_ENV'
```

### C. Desplegar

Copia el bloque completo en la misma terminal de PowerShell:

```powershell
$deployArgs = @(
  'run', 'deploy', 'citas-motos-api',
  '--source=.',
  '--project=planner-moto-2027',
  '--region=us-west1',
  '--allow-unauthenticated',
  '--service-account=citas-motos-api@planner-moto-2027.iam.gserviceaccount.com',
  '--min-instances=0',
  '--max-instances=2',
  "--set-env-vars=TIDB_HOST=$tidbHost,TIDB_PORT=4000,TIDB_USER=$tidbUser,TIDB_DATABASE=citas_motos_v2,TIDB_CA_PATH=/etc/ssl/certs/ca-certificates.crt,FRONTEND_ORIGINS=https://planner-moto-2027.web.app",
  '--set-secrets=TIDB_PASSWORD=tidb-password:latest,JWT_SECRET_KEY=jwt-secret:latest'
)
gcloud @deployArgs
```

Se elige `us-west1` para la primera prueba. Si Google solicita habilitar
APIs o crear un repositorio de imágenes para la compilación, sigue las
indicaciones del proyecto `planner-moto-2027`. Al finalizar, Cloud Run
mostrará una URL `https://...` para la API. No compartas los valores de
`.env`; puedes compartir la URL y los mensajes del despliegue ocultando
cualquier dato sensible.

`--allow-unauthenticated` permite que el navegador llegue al API; el
inicio de sesión de la aplicación sigue siendo necesario para las rutas
operativas. Cloud Run obtiene `TIDB_PASSWORD` y `JWT_SECRET_KEY` desde
Secret Manager mediante la cuenta de servicio dedicada.

### D. Comprobar la API

En PowerShell, desde cualquier carpeta:

```powershell
$apiUrl = (gcloud run services describe citas-motos-api --project=planner-moto-2027 --region=us-west1 --format='value(status.url)').Trim()
$apiUrl
Invoke-RestMethod "$apiUrl/health"
Invoke-RestMethod "$apiUrl/health/database"
```

Las dos respuestas deben indicar `status: ok`; la segunda también
`database: connected`. Si `/health` funciona y `/health/database`
devuelve 503, revisar el nombre de base, conexión TLS, secretos y reglas de
firewall del Public Endpoint de TiDB. La IP de tu laptop no es la IP de Cloud
Run. No publicar la web todavía si la segunda prueba falla.

## 3. Flutter Web en Firebase Hosting

`frontend/firebase.json` publica `build/web` y enruta rutas internas a
`index.html`. Desde `frontend`, en la **misma terminal** donde se definió `$apiUrl`,
con Firebase CLI autenticada y Hosting activado en el proyecto:

```powershell
flutter build web --release --dart-define="API_BASE_URL=$apiUrl"
firebase deploy --only hosting --project planner-moto-2027
```

La URL del API es pública porque forma parte del JavaScript servido al
navegador; nunca incrustar claves en `--dart-define`. Validar login,
planner, búsqueda y exportación en `https://planner-moto-2027.web.app`. Para
habilitar otro dominio, añadir su origen HTTPS exacto a
`FRONTEND_ORIGINS` y crear nueva revisión de Cloud Run.

## 4. Corte operativo

No hacer la limpieza definitiva de citas durante la presentación. Tras
exportar nuevamente el origen y validar la conversión de citas futuras,
detener escrituras en ambas webs y seguir
`docs/CARGA_HISTORIAL_LEGACY.md`: limpiar las citas de práctica y
auditoría, cargar el CSV final, conciliar conteos y citas próximas, y solo
entonces habilitar v2 para agendar.

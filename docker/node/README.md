# Plantilla de Docker para micros en Node

Dockerfile común para los micros de bUkS hechos con Node, Express y Mongoose (G5).

La imagen la construye y la sube a GHCR el workflow de CI del repositorio [`fis-library/ci`](https://github.com/fis-library/ci). Este repositorio solo da la plantilla del dockerfile.

Probada con el código de [`g5-library`](https://github.com/fis-library/g5-library): sale `healthy` una vez movidas sus rutas bajo `/api/v1/library/` (ver [Endpoint `/health`](#endpoint-health)).

## Qué incluye

| Fichero               | Qué hace                                                                                                     |
| --------------------- | ------------------------------------------------------------------------------------------------------------ |
| `Dockerfile`          | Imagen `node:22-alpine` con el usuario sin privilegios `node` y un `HEALTHCHECK` contra `/api/v1/<micro>/health` |
| `.dockerignore`       | Deja fuera de la imagen el `.env`, `.git`, `node_modules`, los tests y los ficheros que no hacen falta      |
| `.env.example`        | Todas las variables de entorno del micro, con valores de ejemplo `CAMBIAME`                                  |
| `docker-compose.yaml` | Solo para desarrollo local: el micro y su Mongo (el compose global vive en el repo `app`)                    |

No hay entrypoint: a diferencia de Django, no hay migraciones que aplicar al arrancar.

## Cómo usarla

1. Copia los cuatro ficheros en la **raíz** del repositorio del micro. La CI busca el `Dockerfile` ahí.
2. En el `Dockerfile`, cambia `ARG MICRO=CAMBIAME` por el nombre del micro en sus rutas (`/api/v1/<micro>/...`). Por ejemplo, `library`.
3. En el `.env.example`, cambia solo `CAMBIAME_nombre_del_micro` (en `MONGODB_DB_NAME`) y añade las variables propias del micro. El resto de `CAMBIAME` se quedan: son los huecos que cada persona rellena en su `.env`.
4. Añade `.env` al `.gitignore`.
5. Comprueba que el micro cumple los [requisitos](#requisitos-del-micro).
6. [Pruébalo](#cómo-probarlo).

## Requisitos del micro

### Arranque con `node src/server.js`

El `Dockerfile` arranca el micro con `node src/server.js` (convenciones, punto 7). Si el punto de entrada es otro, cambia la última línea.

### Endpoint `/health`

Es **obligatorio**. Sin él, el contenedor sale `unhealthy` y el despliegue se da por fallido.

- Ruta: `GET /api/v1/<micro>/health` → `200 {"status": "ok"}` (convenciones, punto 2).
- Lo único que debe hacer es devolver un 200, no debe tocar ninguna otra parte de la infraestructura (p. ej., la base de datos o el broker).
- No debe pasar por el middleware de autenticación.

Todas las rutas del micro van bajo su prefijo, también el health. El gateway solo enruta `/api/v1/<micro>/`, así que una ruta como `/api/v1/health` no llega a ningún micro.

```js
// Todas las rutas del micro, health incluido, bajo /api/v1/<micro>
app.use('/api/v1/<micro>', router);

// Dentro del router, antes de la autenticación:
router.get('/health', (req, res) => res.json({ status: 'ok' }));
```

### Parada ordenada

Con la forma exec del `CMD`, `node` es el proceso principal del contenedor y recibe directamente la señal `SIGTERM` de `docker stop`. Pero Node, como proceso principal, **no se para solo con esa señal**: si el micro no la trata, Docker espera 10 s y lo mata.

```js
// src/server.js
const server = app.listen(config.port);

for (const signal of ['SIGINT', 'SIGTERM']) {
  process.once(signal, () => {
    server.close(() => db.close().finally(() => process.exit(0)));
  });
}
```

### Configuración por variables de entorno

Toda la información de configuración se pasa por variables de entorno. Así la misma imagen sirve en local, en la CI y en producción.

#### De dónde salen

| Entorno    | De dónde salen las variables                                                                                                                      |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Local      | El `.env.example` se copia como `.env` y se rellena. El `docker-compose.yaml` lo carga con `env_file`. **NUNCA SE SUBE AL REPOSITORIO EL `.env`** |
| CI         | Las define el workflow de [`fis-library/ci`](https://github.com/fis-library/ci) con valores de prueba                                             |
| Producción | El despliegue las inyecta a partir de los GitHub Secrets de la organización                                                                       |

Para empezar en local:

```powershell
Copy-Item .env.example .env
# y cambia los CAMBIAME del .env
```

#### Qué variables hay

Son las mismas que en la [plantilla de Django](../django/README.md#qué-variables-hay), sin las propias de Django y con `PORT`:

| Variable                                                   | Obligatoria         | Quién da el valor                                                                                                                                        | Para qué                                                                                                              |
| ---------------------------------------------------------- | ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `ENV`                                                      | No                  | El micro                                                                                                                                                 | `local`, `ci` o `prod`                                                                                                |
| `LOG_LEVEL`                                                | No                  | El micro                                                                                                                                                 | Nivel de los logs (`INFO` por defecto)                                                                                |
| `PORT`                                                     | No                  | El micro                                                                                                                                                 | Puerto en el que escucha. Siempre `8000` (convenciones, punto 2): el `Dockerfile` ya lo define                         |
| `MONGODB_URI`                                              | **Sí**              | Local: tú, con el usuario y la contraseña de `MONGO_INITDB_*` ([ver abajo](#la-mongodb_uri-en-local)). Producción: **pedir al bloque 2 (MongoDB Atlas)** | URI completa de Mongo, con usuario y contraseña                                                                       |
| `MONGODB_DB_NAME`                                          | **Sí**              | El micro                                                                                                                                                 | Nombre de la base del micro: `buks_<micro>`                                                                           |
| `MONGO_INITDB_ROOT_USERNAME`, `MONGO_INITDB_ROOT_PASSWORD` | Solo local          | Tú                                                                                                                                                       | Usuario y contraseña con los que se crea el Mongo del `docker-compose.yaml`. Deben coincidir con los de `MONGODB_URI` |
| `JWT_PUBLIC_KEY`                                           | Solo producción     | G1 (Auth): variable de la organización. En local se deja vacía                                                                                           | Clave pública para comprobar la firma de los JWT. No es secreta: solo comprueba firmas, no las crea                   |
| `JWT_JWKS_URL`                                             | Solo local          | El micro, según cómo se arranque ([guía](https://github.com/fis-library/docs/blob/main/infrastructure/jwt-guide.md))                                     | URL de Auth con la clave pública. Se usa si `JWT_PUBLIC_KEY` está vacía                                               |
| `BROKER_URL`                                               | Cuando haya broker  | **Pedir al bloque 3 (broker)**                                                                                                                           | URL del broker de mensajería                                                                                          |
| `SPACE_URL`, `SPACE_API_KEY`                               | Cuando haya pricing | **Pedir al bloque 5 (pricing)**                                                                                                                          | URL de SPACE y su API key, común a todos los micros                                                                   |
| `<MICRO>_...`                                              | Según el micro      | El micro                                                                                                                                                 | Variables propias, con el prefijo del micro. Por ejemplo, `LIBRARY_MONGODB_TIMEOUT_MS`                                 |

`NODE_ENV=production` lo define el `Dockerfile`; no hace falta ponerlo en el `.env`.

#### La `MONGODB_URI` en local

En local no se pide a nadie: se monta con el usuario y la contraseña que hayas puesto en `MONGO_INITDB_ROOT_USERNAME` y `MONGO_INITDB_ROOT_PASSWORD`.

```
MONGODB_URI=mongodb://<usuario>:<contraseña>@db:27017/?authSource=admin
```

| Parte                    | Qué es                                                                                                                       |
| ------------------------ | ---------------------------------------------------------------------------------------------------------------------------- |
| `<usuario>:<contraseña>` | Los mismos que en `MONGO_INITDB_ROOT_USERNAME` y `MONGO_INITDB_ROOT_PASSWORD`. Si no coinciden, sale `Authentication failed` |
| `db:27017`               | El servicio de Mongo del `docker-compose.yaml` y su puerto                                                                   |
| `?authSource=admin`      | El usuario root se crea en la base `admin`, así que hay que autenticarse contra ella                                         |

Si la contraseña lleva caracteres especiales (`@`, `:`, `/`, `%`…), hay que codificarlos en la URI (por ejemplo, `@` se escribe `%40`). Lo más fácil es usar en local una contraseña solo con letras y números.

#### Cómo leerlas en el código

```js
// src/config/index.js
module.exports = {
  port: Number(process.env.PORT) || 8000,
  mongoUri: process.env.MONGODB_URI,
  mongoDbName: process.env.MONGODB_DB_NAME,
};
```

```js
// src/db.js
mongoose.connect(config.mongoUri, { dbName: config.mongoDbName });
```

Si el micro carga el `.env` desde el código (por ejemplo, con `process.loadEnvFile()`), tiene que tolerar que no exista: dentro de la imagen no hay `.env`, las variables llegan del entorno.

### Dependencias

- Usa **`package-lock.json`** y súbelo al repo: la imagen instala con `npm ci`, que falla si no existe y garantiza que se instalan exactamente las mismas versiones.
- Lo que solo hace falta para desarrollar o probar (jest, supertest, eslint…) va en **`devDependencies`**: la imagen no lo instala.

## Cómo probarlo

Desde la raíz del micro:

```powershell
# Construir la imagen
docker build -t <micro> .

# El .env NO debe estar dentro y el usuario debe ser "node"
docker run --rm --entrypoint ls <micro> -a /app
docker run --rm --entrypoint whoami <micro>

# Levantar el micro con su Mongo local (necesita el .env)
docker compose up --build

# En otra terminal: a los pocos segundos, "app" debe salir (healthy)
docker compose ps
docker inspect --format "{{json .State.Health}}" $(docker compose ps -q app)

# Parar (con -v se borran también los datos de Mongo). Debe tardar 1-2 s, no 10
docker compose down
```

### Con el gateway y el resto de micros

El `docker-compose.yaml` del micro sirve para trabajar en ese micro solo. Para probarlo detrás del [gateway](https://github.com/fis-library/gateway) y con los demás micros, se usa el compose global del repo [`app`](https://github.com/fis-library/app) (en preparación). Ahí cada servicio se llama como el micro (`library`…), que es el nombre con el que lo busca el gateway.

## Problemas frecuentes

| Síntoma                                                      | Causa                                                                                                       | Solución                                                                |
| ------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| `npm ci` falla en el build                                   | No hay `package-lock.json`, o no cuadra con el `package.json`                                               | `npm install` en local y subir el `package-lock.json`                   |
| `Cannot find module '...'` al arrancar                       | Una dependencia que se usa en el código está en `devDependencies`                                           | Moverla a `dependencies`                                                |
| Sale `unhealthy` y el health da 404                          | El micro no tiene el endpoint, o no está bajo `/api/v1/<micro>/`                                            | Ver [Endpoint `/health`](#endpoint-health)                              |
| `docker stop` tarda 10 s                                     | El micro no trata `SIGTERM`                                                                                 | Ver [Parada ordenada](#parada-ordenada)                                 |
| `Authentication failed` contra el Mongo local                | Se cambió el usuario o la contraseña después de crear el contenedor de Mongo, que los guarda la primera vez | `docker compose down -v` (borra los datos locales) y volver a levantar  |
| El micro no conecta con Mongo dentro de Docker               | `MONGODB_URI` apunta a `localhost`, que dentro del contenedor es el propio contenedor                        | Usar `db` como host en local (ver [arriba](#la-mongodb_uri-en-local))    |

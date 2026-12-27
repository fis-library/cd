# Plantilla de Docker para micros en Django

Dockerfile común para los micros de bUkS hechos con Django y django-mongodb-backend (G1, G2, G3 y G4).

La imagen la construye y la sube a GHCR el workflow de CI del repositorio [`fis-library/ci`](https://github.com/fis-library/ci). Este repositorio solo da la plantilla del dockerfile.

**Implementación de referencia:** [`g2-buddy-reads`](https://github.com/fis-library/g2-buddy-reads), que ya la usa y sale `healthy`.

## Qué incluye

| Fichero                | Qué hace                                                                                                    |
| ---------------------- | ----------------------------------------------------------------------------------------------------------- |
| `Dockerfile`           | Imagen `python:3.12-slim` con un usuario sin privilegios y un `HEALTHCHECK` contra `/api/v1/<micro>/health` |
| `docker-entrypoint.sh` | Aplica las migraciones y arranca gunicorn en el puerto 8000                                                 |
| `.dockerignore`        | Deja fuera de la imagen el `.env`, `.git`, los tests y los ficheros que no hacen falta                      |
| `.env.example`         | Todas las variables de entorno del micro, con valores de ejemplo `CAMBIAME`                                 |
| `docker-compose.yaml`  | Solo para desarrollo local: el micro y su Mongo (el compose global vive en el repo `app`)                   |

## Cómo usarla

1. Copia los cinco ficheros en la **raíz** del repositorio del micro. La CI busca el `Dockerfile` ahí.
2. Busca `CAMBIAME` en el `Dockerfile` y en el `docker-entrypoint.sh` y cámbialo:

   | Fichero                                   | Qué poner                                                | Ejemplo       |
   | ----------------------------------------- | -------------------------------------------------------- | ------------- |
   | `Dockerfile`, `ARG MICRO`                 | El nombre del micro en sus rutas (`/api/v1/<micro>/...`) | `buddy-reads` |
   | `docker-entrypoint.sh`, línea de gunicorn | El paquete del proyecto Django, donde está `wsgi.py`     | `buddy_reads` |

3. En el `.env.example`, cambia solo `CAMBIAME_nombre_del_micro` (en `DJANGO_ALLOWED_HOSTS` y `MONGODB_DB_NAME`) y añade las variables propias del micro. El resto de `CAMBIAME` se quedan: son los huecos que cada persona rellena en su `.env`.
4. Añade `.env` al `.gitignore` y crea un `.gitattributes` en la raíz con esta línea, para que git no guarde el `.sh` con finales de línea de Windows:

   ```
   * text=auto eol=lf
   ```

5. Comprueba que el micro cumple los [requisitos](#requisitos-del-micro).
6. [Pruébalo](#cómo-probarlo).

## Requisitos del micro

### Endpoint `/health`

Es **obligatorio**. Sin él, el contenedor sale `unhealthy` y el despliegue se da por fallido.

- Ruta: `GET /api/v1/<micro>/health` → `200 {"status": "ok"}` (convenciones, punto 2).
- Lo único que debe hacer es devolver un 200, no debe tocar ninguna otra parte de la infraestructura (p. ej., la base de datos o el broker).
- Debe ser una vista de Django normal, no de DRF. Así no se aplica autenticación por defecto.

Ejemplo (`<proyecto>/health.py`):

```python
from django.http import JsonResponse
from django.views.decorators.http import require_GET


@require_GET
def health(request):
    return JsonResponse({"status": "ok"})
```

No olvidéis añadir la ruta en `urls.py` del micro, bajo el prefijo `/api/v1/<micro>/health`.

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

| Variable                                                   | Obligatoria         | Quién da el valor                                                                                                                                        | Para qué                                                                                                                                                                                                      |
| ---------------------------------------------------------- | ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ENV`                                                      | No                  | El micro                                                                                                                                                 | `local`, `ci` o `prod`                                                                                                                                                                                        |
| `LOG_LEVEL`                                                | No                  | El micro                                                                                                                                                 | Nivel de los logs (`INFO` por defecto)                                                                                                                                                                        |
| `DJANGO_SECRET_KEY`                                        | **Sí**              | El micro (una distinta en cada entorno)                                                                                                                  | Clave secreta de Django. [Cómo generarla](#cómo-generar-django_secret_key)                                                                                                                                    |
| `DJANGO_DEBUG`                                             | No                  | El micro                                                                                                                                                 | Si es `1`, se activa el modo debug (modo con ayudas pensado para desarrollar)                                                                                                                                 |
| `DJANGO_ALLOWED_HOSTS`                                     | **Sí**              | El micro                                                                                                                                                 | Hosts permitidos, separados por comas. Tiene que incluir `127.0.0.1` (healthcheck) y el host con el que se llama al gateway, que lo reenvía tal cual: `localhost` en local y el dominio público en producción |
| `MONGODB_URI`                                              | **Sí**              | Local: tú, con el usuario y la contraseña de `MONGO_INITDB_*` ([ver abajo](#la-mongodb_uri-en-local)). Producción: **pedir al bloque 2 (MongoDB Atlas)** | URI completa de Mongo, con usuario y contraseña                                                                                                                                                               |
| `MONGODB_DB_NAME`                                          | **Sí**              | El micro                                                                                                                                                 | Nombre de la base del micro: `buks_<micro>`                                                                                                                                                                   |
| `MONGO_INITDB_ROOT_USERNAME`, `MONGO_INITDB_ROOT_PASSWORD` | Solo local          | Tú                                                                                                                                                       | Usuario y contraseña con los que se crea el Mongo del `docker-compose.yaml`. Deben coincidir con los de `MONGODB_URI`                                                                                         |
| `JWT_PUBLIC_KEY`                                           | Solo producción     | G1 (Auth): variable de la organización. En local se deja vacía                                                                                           | Clave pública para comprobar la firma de los JWT. No es secreta: solo comprueba firmas, no las crea                                                                                                           |
| `JWT_JWKS_URL`                                             | Solo local          | El micro, según cómo se arranque ([guía](https://github.com/fis-library/docs/blob/main/infrastructure/jwt-guide.md))                                     | URL de Auth con la clave pública. Se usa si `JWT_PUBLIC_KEY` está vacía                                                                                                                                       |
| `BROKER_URL`                                               | Cuando haya broker  | **Pedir al bloque 3 (broker)**                                                                                                                           | URL del broker de mensajería                                                                                                                                                                                  |
| `SPACE_URL`, `SPACE_API_KEY`                               | Cuando haya pricing | **Pedir al bloque 5 (pricing)**                                                                                                                          | URL de SPACE y su API key, común a todos los micros                                                                                                                                                           |
| `<MICRO>_...`                                              | Según el micro      | El micro                                                                                                                                                 | Variables propias, con el prefijo del micro. Por ejemplo, la URL de otro micro al que se llama                                                                                                                |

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

#### Cómo leerlas en `settings.py`

```python
import os

SECRET_KEY = os.environ["DJANGO_SECRET_KEY"]

DEBUG = os.environ.get("DJANGO_DEBUG", "0") == "1"

ALLOWED_HOSTS = [
    host.strip()
    for host in os.environ.get("DJANGO_ALLOWED_HOSTS", "").split(",")
    if host.strip()
]

DATABASES = {
    "default": {
        "ENGINE": "django_mongodb_backend",
        "HOST": os.environ["MONGODB_URI"],
        "NAME": os.environ["MONGODB_DB_NAME"],
    }
}
```

`os.environ["..."]` hace que, si falta una variable obligatoria, el contenedor falle al arrancar con un error claro (`KeyError`) en lugar de fallar más tarde con errores raros.

#### Cómo generar `DJANGO_SECRET_KEY`

```
python -c "import secrets; print(secrets.token_urlsafe(50))"
```

No uséis `get_random_secret_key()` de Django: mete caracteres como `$` y `#`, que en un `.env` Compose interpreta como variables o comentarios y la clave se rompe sin avisar.

### Dependencias

- `gunicorn` tiene que estar en `requirements.txt`.
- **Fija las versiones** (`django==6.1.4`, no `django`). Si no, cada build puede instalar una versión distinta. Para ver qué versiones se han instalado en la imagen, ejecuta:

  ```
  docker run --rm --entrypoint pip <imagen> freeze
  ```

### Migraciones de django-mongodb-backend

Si `settings.py` tiene `MIGRATION_MODULES` apuntando a `mongo_migrations` (como en la plantilla del proyecto de django-mongodb-backend), hay que **generar esas migraciones una vez y subirlas al repo**. Si no, el contenedor se para al arrancar con `ModuleNotFoundError: No module named 'mongo_migrations'`.

```powershell
# 1. Crear el paquete vacío, junto a manage.py
New-Item -ItemType Directory mongo_migrations
New-Item mongo_migrations\__init__.py

# 2. Generarlas con la imagen del micro (en bash: -v "$(pwd):/app")
docker compose run --rm --no-deps -u root -v "${PWD}:/app" --entrypoint python app manage.py makemigrations admin auth contenttypes
```

## Cómo probarlo

Desde la raíz del micro:

```powershell
# Construir la imagen
docker build -t <micro> .

# El .env NO debe estar dentro y el usuario debe ser "app"
docker run --rm --entrypoint ls <micro> -a /app
docker run --rm --entrypoint whoami <micro>

# Levantar el micro con su Mongo local (necesita el .env)
docker compose up --build

# En otra terminal: después de ~40 s, "app" debe salir (healthy)
docker compose ps
docker inspect --format "{{json .State.Health}}" $(docker compose ps -q app)

# Parar (con -v se borran también los datos de Mongo)
docker compose down
```

### Con el gateway y el resto de micros

El `docker-compose.yaml` del micro sirve para trabajar en ese micro solo. Para probarlo detrás del [gateway](https://github.com/fis-library/gateway) y con los demás micros, se usa el compose global del repo [`app`](https://github.com/fis-library/app) (en preparación). Ahí cada servicio se llama como el micro (`buddy-reads`, `catalogue`…), que es el nombre con el que lo busca el gateway.

## Problemas frecuentes

| Síntoma                                                   | Causa                                                                                                       | Solución                                                                            |
| --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| `exec ./docker-entrypoint.sh: no such file or directory`  | El `.sh` tiene finales de línea de Windows (CRLF)                                                           | Añadir el `.gitattributes` del paso 4 y volver a hacer checkout del fichero         |
| `KeyError: 'DJANGO_SECRET_KEY'` (u otra variable)         | Falta en el `.env`                                                                                          | Copiar el `.env.example` y rellenarlo                                               |
| `ModuleNotFoundError: No module named 'mongo_migrations'` | No se han generado las migraciones                                                                          | Ver [Migraciones de django-mongodb-backend](#migraciones-de-django-mongodb-backend) |
| Sale `unhealthy` y en los logs hay 404 en `/health`       | El micro no tiene el endpoint, o no está bajo `/api/v1/<micro>/`                                            | Ver [Endpoint `/health`](#endpoint-health)                                          |
| `Authentication failed` contra el Mongo local             | Se cambió el usuario o la contraseña después de crear el contenedor de Mongo, que los guarda la primera vez | `docker compose down -v` (borra los datos locales) y volver a levantar              |
| 400 Bad Request en todas las peticiones                   | El `Host` no está en `DJANGO_ALLOWED_HOSTS`                                                                 | Añadirlo                                                                            |

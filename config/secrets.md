# Variables y secretos de producción

Qué variables de entorno necesita cada micro en producción, cuáles son secretas y cómo se llaman en GitHub.

Este documento solo lleva **nombres**. Los valores nunca se escriben en un repo, en un issue ni en un chat.

Para las variables en local, ver el README de cada plantilla: [Django](../docker/django/README.md#qué-variables-hay) y [Node](../docker/node/README.md#qué-variables-hay).

## Cómo llegan a producción

```
GitHub Secrets y Variables ──► workflow de despliegue ──► Secrets de Kubernetes ──► variables de entorno del micro
     (organización)                                         (uno por micro)
```

- Los valores viven en los **Secrets** (si son secretos) o las **Variables** (si no lo son) de la organización `fis-library` en GitHub.
- El workflow de despliegue, en el repo `app`, los lee y se los pasa a cada micro en Kubernetes. Cómo lo hace es cosa del despliegue (pendiente).
- El micro solo ve variables de entorno con los nombres de siempre (`MONGODB_URI`, `DJANGO_SECRET_KEY`…): no sabe de dónde vienen.

## Reglas

1. **Nunca** un valor secreto en un repo, en un issue, en un log ni en un chat.
2. **Quien tiene el valor lo mete en GitHub.** Todos los integrantes de la organización tienen permisos de owner.
3. **Cada secreto, solo para el repo que despliega.** Al crearlo: _Repository access_ → _Selected repositories_ → el repo `app`, que es desde donde se despliega.
4. **Lo que no es secreto va en Variables, no en Secrets.** Así se puede leer y revisar.
5. **Un secreto por micro**, con su prefijo (ver [Nombres](#nombres)), salvo los que son comunes a todos.

## Nombres

En GitHub, todos los secretos de la organización comparten espacio: no puede haber ocho `MONGODB_URI`. Por eso el nombre en GitHub lleva el **prefijo del micro**, y el despliegue se lo pasa al micro **sin prefijo**:

| En GitHub                     | En el micro         |
| ----------------------------- | ------------------- |
| `BUDDY_READS_MONGODB_URI`     | `MONGODB_URI`       |
| `CATALOGUE_DJANGO_SECRET_KEY` | `DJANGO_SECRET_KEY` |

El prefijo es el nombre del micro en mayúsculas y con `_` en lugar de `-`:

| Micro             | Prefijo            |
| ----------------- | ------------------ |
| `authentication`  | `AUTH_`            |
| `catalogue`       | `CATALOGUE_`       |
| `buddy-reads`     | `BUDDY_READS_`     |
| `stats-progress`  | `STATS_PROGRESS_`  |
| `notifications`   | `NOTIFICATIONS_`   |
| `reviews`         | `REVIEWS_`         |
| `recommendations` | `RECOMMENDATIONS_` |
| `library`         | `LIBRARY_`         |

Las variables propias de un micro ya llevan su prefijo (`AUTH_STRIPE_SECRET_KEY`), así que en GitHub se llaman igual que en el micro.

## Variables de cada micro

| Variable en el micro   | Secreta                      | Dónde va en GitHub                                      | Quién da el valor                  |
| ---------------------- | ---------------------------- | ------------------------------------------------------- | ---------------------------------- |
| `MONGODB_URI`          | **Sí** (lleva la contraseña) | Secret `<PREFIJO>MONGODB_URI`                           | Bloque 2 (MongoDB Atlas)           |
| `DJANGO_SECRET_KEY`    | **Sí**                       | Secret `<PREFIJO>DJANGO_SECRET_KEY`                     | El micro (solo Django)             |
| `MONGODB_DB_NAME`      | No                           | Fijo en la configuración del despliegue: `buks_<micro>` | El micro                           |
| `DJANGO_ALLOWED_HOSTS` | No                           | Fijo en la configuración del despliegue                 | El despliegue (el dominio público) |
| `DJANGO_DEBUG`         | No                           | Fijo en la configuración del despliegue: `0`            | —                                  |
| `ENV`, `LOG_LEVEL`     | No                           | Fijo en la configuración del despliegue: `prod`, `INFO` | —                                  |
| `PORT`                 | No                           | No hace falta: la imagen ya usa el 8000                 | —                                  |
| `<PREFIJO>...` propias | Según la variable            | Secret o Variable con el mismo nombre                   | El micro                           |
| `AUTH_JWT_PRIVATE_KEY` | **Sí** (firma los JWT)       | Secret `AUTH_JWT_PRIVATE_KEY`, solo para Auth           | G1 (Auth)                          |

Las claves de Django se generan con:

```
python -c "import secrets; print(secrets.token_urlsafe(50))"
```

## Variables comunes a todos los micros

| Variable         | Secreta                              | Dónde va en GitHub        | Quién da el valor                                                                            |
| ---------------- | ------------------------------------ | ------------------------- | -------------------------------------------------------------------------------------------- |
| `JWT_PUBLIC_KEY` | No: solo sirve para comprobar firmas | Variable `JWT_PUBLIC_KEY` | G1 (Auth)                                                                                    |
| `SPACE_URL`      | No                                   | Variable `SPACE_URL`      | Bloque 5 (pricing)                                                                           |
| `SPACE_API_KEY`  | **Sí**                               | Secret `SPACE_API_KEY`    | Bloque 5 (pricing)                                                                           |
| `BROKER_URL`     | **Sí** (lleva usuario y contraseña)  | Secret `BROKER_URL`       | Bloque 3 (broker). Si da un usuario distinto a cada micro, pasa a ser `<PREFIJO>BROKER_URL` |

### Las claves del JWT

`AUTH_JWT_PRIVATE_KEY` y `JWT_PUBLIC_KEY` son pareja: se crean juntas y, si se cambia una, se cambia la otra. Las crea G1 una sola vez, **en una carpeta fuera de cualquier repo**. En Windows, con Git Bash, que ya trae `openssl`:

```bash
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out jwt-private.pem
openssl pkey -in jwt-private.pem -pubout -out jwt-public.pem
```

1. Crea el **secret** `AUTH_JWT_PRIVATE_KEY` con todo el contenido de `jwt-private.pem`, incluidas las líneas `BEGIN` y `END`.
2. Crea la **variable** `JWT_PUBLIC_KEY` con todo el contenido de `jwt-public.pem`.
3. Borra `jwt-private.pem`. GitHub no deja volver a ver un secret: si se pierde, se crea otra pareja.

Al cambiar la pareja hay que volver a desplegar Auth y todos los micros a la vez, y los tokens ya emitidos dejan de valer.

## Secretos del propio despliegue

Los necesita el workflow de despliegue, no los micros. Dependen del clúster de Kubernetes que se elija y los define la tarea de despliegue:

| Secret                          | Para                            | Estado                         |
| ------------------------------- | ------------------------------- | ------------------------------ |
| Acceso al clúster de Kubernetes | Que el workflow pueda desplegar | Pendiente de elegir el clúster |

Las imágenes de `ghcr.io/fis-library` son públicas, así que el clúster las descarga sin token.

## Cómo crear un secreto

1. En GitHub: organización `fis-library` → _Settings_ → _Secrets and variables_ → _Actions_.
2. _New organization secret_ (o _New organization variable_ si no es secreto).
3. Nombre exacto de este documento y el valor.
4. _Repository access_ → _Selected repositories_ → `app`.

Para crearlos hay que ser owner de la organización (todos lo somos).

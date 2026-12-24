# cd

Plantillas de Docker y despliegue continuo de bUkS (bloque común 1).

## Qué hay

| Carpeta                          | Qué es                                                                  | Estado         |
| -------------------------------- | ----------------------------------------------------------------------- | -------------- |
| [`docker/django`](docker/django) | Plantilla de Docker para los micros en Django (G1, G2, G3 y G4)          | Lista          |
| [`docker/node`](docker/node)     | Plantilla de Docker para los micros en Node (G5)                        | Lista          |
| [`config`](config)               | Variables de entorno y secretos de producción: qué hay y cómo se llaman | Lista          |

Cada plantilla tiene su README con los pasos para adoptarla, los requisitos que tiene que cumplir el micro y cómo probarla.

## Cómo encaja con los demás repos

Este repo solo da plantillas y documentación. Cada micro copia la plantilla en su propio repo y la adapta:

```
plantilla (cd) ──► Dockerfile en el repo del micro ──► CI (ci) construye la imagen y la sube a GHCR ──► despliegue
```

| Repo                                                      | Relación con este repo                                                                                   |
| --------------------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| [`fis-library/ci`](https://github.com/fis-library/ci)           | Sus workflows construyen la imagen a partir del `Dockerfile` de la raíz del micro                        |
| [`fis-library/gateway`](https://github.com/fis-library/gateway) | Reenvía `/api/v1/<micro>/` a cada micro por su nombre, en el puerto 8000: las plantillas siguen esa regla |
| [`fis-library/app`](https://github.com/fis-library/app)         | Integra todos los repos de la aplicación                                                                 |

La CI y el gateway tienen sus propios responsables y su propia documentación. Si algo de este repo no cuadra con lo que dicen sus README, manda lo que digan ellos: avisad para corregirlo aquí.

## Lo que asumen las plantillas

Salen de las [convenciones comunes](https://github.com/fis-library/docs/blob/main/infrastructure/conventions.md) del equipo:

- Cada micro escucha en el puerto **8000**.
- Todas sus rutas van bajo **`/api/v1/<micro>/`**, incluido el health: `GET /api/v1/<micro>/health` → `200 {"status": "ok"}`.
- Toda la configuración entra por **variables de entorno**. Nunca hay un `.env` en el repo ni en la imagen.
- El `Dockerfile` está en la **raíz** del repo del micro.

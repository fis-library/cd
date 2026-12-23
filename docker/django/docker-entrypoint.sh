#!/bin/sh
# Plantilla de entrypoint para los micros en Django (bUkS).
# CAMBIAME: en la línea de gunicorn, poner el paquete del proyecto Django (donde está wsgi.py).

# Si algo falla (por ejemplo, migrate), el contenedor se para
set -e

python manage.py migrate --noinput

exec gunicorn CAMBIAME.wsgi:application \
     --bind 0.0.0.0:8000 --workers 2 --access-logfile -

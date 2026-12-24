# Plantilla de Dockerfile para los micros en Node (bUkS).
# Copiar en la raíz del repo del micro y cambiar los valores CAMBIAME.

FROM node:22-alpine

# CAMBIAME: nombre del micro tal como aparece en sus rutas (/api/v1/<micro>/...)
ARG MICRO=CAMBIAME
ENV NODE_ENV=production \
    PORT=8000 \
    MICRO=${MICRO}

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY . .

# Usuario sin privilegios que ya trae la imagen
USER node
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=20s --retries=3 \
  CMD wget -q -O /dev/null "http://127.0.0.1:${PORT}/api/v1/${MICRO}/health" || exit 1

CMD ["node", "src/server.js"]

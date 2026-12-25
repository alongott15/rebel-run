# syntax=docker/dockerfile:1.7
# ---------- 1. Build the PWA ----------
FROM node:26-alpine AS frontend
WORKDIR /src/frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY frontend/ ./
RUN npm run build

# ---------- 2. Runtime: Flask API + static PWA ----------
FROM python:3.13-slim AS runtime
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    REBELRUN_ENV=production \
    FRONTEND_DIST=/app/frontend/dist \
    DATABASE_URL=sqlite:////data/rebelrun.db \
    HOME=/tmp

WORKDIR /app/backend
COPY backend/requirements.txt ./
RUN pip install -r requirements.txt \
 && groupadd --system --gid 10001 rebelrun \
 && useradd --system --uid 10001 --gid rebelrun --no-create-home --shell /usr/sbin/nologin rebelrun \
 && mkdir -p /data && chown rebelrun:rebelrun /data

COPY backend/rebelrun ./rebelrun
COPY backend/migrations ./migrations
COPY backend/wsgi.py ./
COPY --from=frontend /src/frontend/dist /app/frontend/dist

USER rebelrun
EXPOSE 8000
VOLUME ["/data"]
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s \
  CMD python -c "import os,urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:%s/api/health' % os.environ.get('PORT', '8000'), timeout=4).status == 200 else 1)"

# Apply migrations, then serve. One worker + threads keeps in-memory rate limits accurate.
# PORT is set by hosts such as Render; Docker Compose uses the default 8000.
CMD ["sh", "-c", "flask --app wsgi db upgrade && exec gunicorn --workers 1 --threads 8 --bind 0.0.0.0:${PORT:-8000} --no-control-socket --access-logfile - --timeout 60 wsgi:app"]

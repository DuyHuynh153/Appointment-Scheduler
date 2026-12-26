FROM python:3.12-slim

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Set by .github/workflows/release.yml; read by Settings.version and shown
# by /health. Declared after pip install so a new version keeps the cache.
ARG APP_VERSION=0.0.0-dev
ENV VERSION=${APP_VERSION}

COPY app ./app
COPY alembic.ini .
COPY migrations ./migrations
COPY scripts ./scripts

# Run migrations then start the server. Using `sh -c` so both commands
# share the same shell and the migration failure aborts startup cleanly.
CMD ["sh", "-c", "alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port 8000"]

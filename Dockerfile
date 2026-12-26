FROM python:3.13.18-slim AS base
WORKDIR /srv
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app app

# Building this stage runs the tests; a failing test stops the build.
FROM base AS test
COPY requirements-dev.txt .
RUN pip install --no-cache-dir -r requirements-dev.txt
COPY tests tests
RUN python -m pytest -q -p no:cacheprovider

FROM base AS release
# The running app never installs packages, so pip is removed.
RUN pip uninstall -y pip && useradd --no-create-home --uid 10001 app
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION
USER app
EXPOSE 8000
HEALTHCHECK --interval=2s --timeout=2s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=1)"]
# One worker, because this demo keeps its tasks in memory.
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "1", "--threads", "4", "--worker-tmp", "/dev/shm", "--no-control-socket", "app.main:create_app()"]

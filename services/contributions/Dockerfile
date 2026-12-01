# syntax=docker/dockerfile:1

# ---- Stage 1: builder -------------------------------------------------------
# Install dependencies into a virtualenv. Anything only needed to *build*
# stays in this stage and never reaches the final image.
FROM python:3.12-slim AS builder
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
# Copy requirements first: this layer is cached until requirements.txt
# changes, so editing code doesn't re-download every package.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# ---- Stage 2: runtime -------------------------------------------------------
FROM python:3.12-slim AS runtime
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    SERVICE_NAME=contributions
# Run as an unprivileged user: if the app is compromised, the attacker is not root.
RUN groupadd --system app && useradd --system --gid app --no-create-home app
WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY app ./app
USER app
EXPOSE 8000
# Used by `docker run` and docker-compose. ECS ignores this line; there the
# health check goes in the task definition (we do that in phase 2).
HEALTHCHECK --interval=15s --timeout=3s --start-period=20s --retries=3 \
  CMD ["python", "-c", "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2).status == 200 else 1)"]
# Exec form (JSON array) makes uvicorn PID 1, so it receives SIGTERM directly
# and shuts down gracefully when ECS stops the task.
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

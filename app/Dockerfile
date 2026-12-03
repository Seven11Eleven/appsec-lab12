# ---------- stage 1: сборка (pip и кэши остаются здесь) ----------
FROM python:3.12-slim AS build
ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
COPY requirements.txt .
RUN pip install --prefix=/install -r requirements.txt

# ---------- stage 2: минимальный runtime ----------
FROM python:3.12-slim
# убираем setuid/setgid-биты и apt/dpkg, заводим непривилегированного пользователя
RUN find / -xdev -perm /6000 -type f -exec chmod a-s {} + 2>/dev/null || true \
 && rm -rf /var/lib/apt/lists/* /usr/bin/apt* /usr/bin/dpkg* \
 && useradd --system --uid 10001 --no-create-home --shell /usr/sbin/nologin myapp
COPY --from=build /install /usr/local
WORKDIR /application
COPY --chown=root:root app.py .
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
USER 10001:10001
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=3s CMD python -c "import urllib.request as u; u.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"
CMD ["gunicorn", "-b", "0.0.0.0:8000", "-w", "2", "--timeout", "15", "--limit-request-line", "2048", "app:app"]

#!/bin/sh
# Генерация секретов и самоподписанного TLS-сертификата (для лабы). В проде — Let's Encrypt / Vault.
set -e
cd "$(dirname "$0")/.."
mkdir -p secrets certs
for f in api_token db_password app_db_password grafana_password; do
  [ -f secrets/$f.txt ] || head -c 32 /dev/urandom | base64 | tr -d '/+=\n' > secrets/$f.txt
done
[ -f certs/server.key ] || openssl req -x509 -newkey rsa:3072 -nodes -days 365 \
  -keyout certs/server.key -out certs/server.crt -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"
chmod 644 certs/server.crt certs/server.key secrets/*.txt   # читаются uid внутри контейнеров
command -v chcon >/dev/null 2>&1 && chcon -R -t container_file_t secrets certs 2>/dev/null || true
echo "OK. API token: $(cat secrets/api_token.txt)"

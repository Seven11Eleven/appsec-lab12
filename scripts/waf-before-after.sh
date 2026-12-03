#!/bin/sh
# Снимает доказательства "до/после": WAF выключен -> атаки проходят; WAF включён -> 403.
# Результаты кладутся в evidence/ (вставить в отчёт).
set -e
cd "$(dirname "$0")/.."
mkdir -p evidence
wait_up() { for i in $(seq 1 30); do
  [ "$(curl -sk -o /dev/null -w '%{http_code}' https://localhost/healthz)" = 200 ] && return 0; sleep 2; done
  echo "сервис не поднялся"; exit 1; }

echo "### WAF ВЫКЛЮЧЕН (MODSEC_RULE_ENGINE=Off)"
WAF_MODE=Off docker compose up -d waf >/dev/null; wait_up
python3 scripts/test_waf.py --expect pass | tee evidence/waf-off.txt || true

echo; echo "### WAF ВКЛЮЧЁН (MODSEC_RULE_ENGINE=On)"
WAF_MODE=On docker compose up -d waf >/dev/null; wait_up
python3 scripts/test_waf.py --expect block | tee evidence/waf-on.txt

echo; echo "### Последние события WAF (лог)"
docker compose logs --no-log-prefix waf 2>&1 | grep -E 'Access denied|ModSecurity: Warning' | tail -n 8 | tee evidence/waf-log-sample.txt || true

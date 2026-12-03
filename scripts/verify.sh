#!/bin/sh
# Проверки после деплоя — вывод вставляйте в отчёт как доказательства.
T=$(cat secrets/api_token.txt)
H="Authorization: Bearer $T"; J='Content-Type: application/json'
echo "== 1. без токена -> 401";            curl -sk -o /dev/null -w "%{http_code}\n" https://localhost/notes
echo "== 2. с токеном -> 200";             curl -sk -o /dev/null -w "%{http_code}\n" -H "$H" https://localhost/notes
echo "== 3. POST заметки -> 201";          curl -sk -w "\n" -H "$H" -H "$J" -d '{"text":"hello"}' https://localhost/notes
echo "== 4. SQLi-строка режется WAF -> 403 (в lab11 хранилась как текст)"; curl -sk -w "\n" -H "$H" -H "$J" -d "{\"text\":\"'; DROP TABLE notes;--\"}" https://localhost/notes
echo "== 5. невалидный ввод -> 400";       curl -sk -o /dev/null -w "%{http_code}\n" -H "$H" -H "$J" -d '{"text":123}' https://localhost/notes
echo "== 6. DELETE запрещён -> 403";       curl -sk -o /dev/null -w "%{http_code}\n" -X DELETE -H "$H" https://localhost/notes
echo "== 7. rate limit (в хвосте будут 503)"; for i in $(seq 1 60); do curl -sk -o /dev/null -w "%{http_code} " https://localhost/healthz; done; echo
echo "== 8. наружу торчит только proxy";   docker ps --format '{{.Names}}\t{{.Ports}}'
echo "== 9. процесс не root";              docker compose exec app id
echo "== 10. ФС read-only";                docker compose exec app sh -c 'touch /application/x' 2>&1 | tail -1
echo "== 11. из backend нет интернета";    docker compose exec app python -c "import urllib.request as u; u.urlopen('http://1.1.1.1', timeout=3)" 2>&1 | tail -1
echo "== 12. capabilities / no-new-privs"; docker inspect lab12-app-1 --format '{{.HostConfig.CapDrop}} {{.HostConfig.SecurityOpt}}'
echo "== 13. заголовки";                   curl -skI https://localhost/healthz | grep -iE 'strict|x-content|x-frame|server'

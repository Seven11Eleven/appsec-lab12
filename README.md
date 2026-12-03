# Lab #12 — Protect runtime

**Цель:** мониторить сервис и защитить входящий трафик. За основу взят стенд из lab11
(nginx → Flask API заметок → PostgreSQL, сегментация сетей, hardening контейнеров).

## Соответствие заданию

| Задание | Реализация |
|---|---|
| 1. Собрать логи/метрики (ОС и приложения) | **Метрики:** Prometheus + `node-exporter` (ОС: CPU, RAM, диск, сеть) + `nginx-exporter` (запросы, соединения). **Логи:** Grafana Alloy собирает логи всех контейнеров (proxy, waf, app, db) → Loki |
| 2. Визуализация | Grafana, дашборд «Lab12 — Runtime protection» (создаётся автоматически) |
| 3. WAF перед сервисом | ModSecurity v3 + OWASP Core Rule Set (`owasp/modsecurity-crs`) между edge-nginx и приложением |
| 4. Тест XSS/SQLi через WAF | `scripts/test_waf.py` + `scripts/waf-before-after.sh` (сравнение «WAF выкл / вкл») |

## Архитектура

```
Internet ──443──▶ [ proxy: nginx — TLS, rate limit ]   сети: edge, backend, monitoring
                          │
                          ▼  сеть backend (internal)
                    [ waf: ModSecurity + CRS ] ──▶ [ app: gunicorn ] ──▶ [ db: PostgreSQL ]

сеть monitoring (internal, 172.28.50.0/24):
  node-exporter ─┐
  nginx-exporter ┼─▶ Prometheus ─┐
  proxy/waf/app ─▶ Alloy ─▶ Loki ┴─▶ Grafana ──▶ http://localhost:3000 (только localhost)
```

Трафик ходит так: клиент → nginx (TLS, лимиты) → **WAF** (разбирает запрос по CRS, блокирует атаки) → приложение.
Даже если у запроса нет токена, WAF отработает раньше приложения — атака отсекается на входе.

## Что нового по сравнению с lab11

- Новый сервис `waf`; nginx теперь проксирует на него, а не на приложение.
- Новая сеть `monitoring` (internal) — телеметрия отделена от рабочего трафика.
- nginx пишет JSON-логи и отдаёт `stub_status` (порт 8081 не публикуется, доступ только из подсети monitoring).
- Grafana доступна только на `127.0.0.1:3000`, пароль админа — через Docker secret.
- Версии образов зафиксированы.

## Запуск

```bash
./scripts/gen-secrets.sh           # токен, пароли БД, пароль Grafana, TLS-сертификат
docker compose up -d --build
docker compose ps                  # все сервисы Up
./scripts/verify.sh                # проверки из lab11 (шаг 4 теперь даёт 403 от WAF)
```

Grafana: http://localhost:3000, логин `admin`, пароль — `cat secrets/grafana_password.txt`.

## Тест WAF (доказательства для отчёта)

```bash
./scripts/waf-before-after.sh      # само переключит режим WAF и сохранит вывод в evidence/
# или руками:
python3 scripts/test_waf.py                  # WAF включён: атаки -> 403
WAF_MODE=Off docker compose up -d waf && python3 scripts/test_waf.py --expect pass
WAF_MODE=DetectionOnly docker compose up -d waf   # только логирует, не блокирует
```

Проверяются: XSS (в теле и в query), SQLi (в теле и в query), сканер (User-Agent sqlmap),
path traversal, Log4Shell (`${jndi:ldap://...}`), обычная заметка (не должна блокироваться)
и один «ложноположительный» кейс (легитимный текст про SQL).

После прогона откройте дашборд: видно всплеск блокировок, сработавшие правила CRS и записи в логах.
Скриншоты дашборда и `evidence/*.txt` — в отчёт.

## Угрозы и меры

| Угроза | Мера |
|---|---|
| XSS / SQLi / path traversal в запросах | WAF (OWASP CRS, режим блокировки) на входе |
| Эксплуатация уязвимости до выхода патча | WAF как «виртуальный патч» (выигрыш времени) |
| Log4Shell и подобные | WAF режет `${jndi:...}`; egress закрыт (сети backend/monitoring internal) |
| Незамеченная атака | метрики + логи + дашборд; видно рост 4xx/403/401 |
| Утечка телеметрии | monitoring — internal-сеть, Grafana только на localhost, секрет через Docker secret |
| Последняя линия защиты | приложение всё равно валидирует ввод и использует параметризованные SQL (lab11) |

## Ограничения (честно)

- Alloy читает логи через `docker.sock`. Доступ к сокету по сути root-доступ к хосту, `:ro` это не меняет.
  В проде: Loki Docker logging driver, либо socket-proxy, либо сбор логов агентом на хосте.
- Контейнер `waf` не `read_only`: его entrypoint генерирует конфиги из шаблонов при старте.
- Paranoia level = 1: меньше ложных срабатываний, но и меньше пойманных атак. Повышать надо вместе с тюнингом исключений.
- Самоподписанный сертификат, поэтому в тестах `curl -k`.
- Alerting (оповещения по порогам) не настроен — в проде следующий шаг.

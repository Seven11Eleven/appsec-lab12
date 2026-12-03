"""Минимальный сервис заметок: токен-аутентификация, валидация ввода, БД с отдельным пользователем."""
import hmac
import logging
import os

import psycopg
from flask import Flask, jsonify, request

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 4 * 1024  # ограничение размера тела запроса
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")


def read_secret(name: str) -> str:
    # секреты берём из файлов (/run/secrets), а не из переменных окружения
    with open(f"/run/secrets/{name}", encoding="utf-8") as f:
        return f.read().strip()


API_TOKEN = read_secret("api_token")
DB_DSN = (
    f"host={os.environ.get('DB_HOST', 'db')} dbname=notes user=app_user "
    f"password={read_secret('app_db_password')} connect_timeout=3"
)


def authorized() -> bool:
    header = request.headers.get("Authorization", "")
    scheme, _, token = header.partition(" ")
    return scheme == "Bearer" and hmac.compare_digest(token, API_TOKEN)


@app.before_request
def require_auth():
    if request.path != "/healthz" and not authorized():
        app.logger.warning("auth failed from %s", request.headers.get("X-Real-IP", "?"))
        return jsonify(error="unauthorized"), 401


@app.after_request
def security_headers(resp):
    resp.headers["Cache-Control"] = "no-store"
    resp.headers["X-Content-Type-Options"] = "nosniff"
    return resp


@app.get("/healthz")
def healthz():
    return jsonify(status="ok")


@app.get("/notes")
def list_notes():
    with psycopg.connect(DB_DSN) as conn:
        rows = conn.execute("SELECT id, text FROM notes ORDER BY id DESC LIMIT 50").fetchall()
    return jsonify([{"id": r[0], "text": r[1]} for r in rows])


@app.post("/notes")
def add_note():
    data = request.get_json(silent=True) or {}
    text = data.get("text")
    if not isinstance(text, str) or not (1 <= len(text) <= 500):
        return jsonify(error="text must be a string of 1..500 chars"), 400
    with psycopg.connect(DB_DSN) as conn:  # параметризованный запрос -> нет SQL-инъекций
        row = conn.execute("INSERT INTO notes(text) VALUES (%s) RETURNING id", (text,)).fetchone()
    return jsonify(id=row[0]), 201

#!/bin/sh
# Отдельная учётка приложения с минимальными правами (least privilege): только SELECT/INSERT.
set -e
APP_PW="$(cat /run/secrets/app_db_password)"
psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d notes <<SQL
CREATE TABLE notes (id SERIAL PRIMARY KEY, text VARCHAR(500) NOT NULL);
CREATE ROLE app_user LOGIN PASSWORD '${APP_PW}';
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO app_user;
GRANT SELECT, INSERT ON notes TO app_user;
GRANT USAGE ON SEQUENCE notes_id_seq TO app_user;
SQL

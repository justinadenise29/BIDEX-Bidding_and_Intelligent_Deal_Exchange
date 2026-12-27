# BIDEX: Bidding and Intelligent Deal Exchange (Java 11 + MySQL)

## Deploy with Docker (server or laptop)
1. `cp .env.example .env` and set both passwords and `SECRET_KEY`.
2. `docker compose up -d --build`
3. Check `curl http://127.0.0.1:8080/health`, then open http://127.0.0.1:8080/app/
4. Test the whole flow: `bash test/smoke.sh`

**Before going public:** put an HTTPS reverse proxy (Caddy, Nginx or your host's) in front of port 8080. Without it, passwords travel unencrypted. Take database backups.

The SQL files run only when the database volume is empty. To start over, which deletes all data: `docker compose down -v`.

## Run without Docker (Mac or Linux)
1. Install a JDK 11 and MySQL 8.0.16 or newer, and start MySQL.
2. `bash setup.sh` once. It erases any existing `bidex` database after asking.
3. `bash run.sh`, then open http://127.0.0.1:8080/app/

## Settings
`DB_URL`, `DB_USER`, `DB_PASSWORD`, `SECRET_KEY`, `HOST`, `PORT`. These override `config.properties`.

## Folders
| Path | Contents |
|---|---|
| `src/bidex/` | Java 11 backend |
| `web/` | Frontend |
| `database/` | Schema, views, triggers, stored procedure |
| `test/`, `.github/` | Smoke test and CI |

See `DBMS.md` for the database design and `CHANGES.md` for what changed.

Update Check

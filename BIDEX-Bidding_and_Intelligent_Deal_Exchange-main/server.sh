#!/bin/bash
# Creates (first time only) and starts a private MySQL server for BIDEX, then hosts the site.
# Any other MySQL on this machine, normally on port 3306, is left alone.
#   bash server.sh         start the database and the website
#   bash server.sh stop    stop this database server (stop the website with Ctrl+C)
set -e
cd "$(dirname "$0")"
DBPORT=${DB_PORT:-3307}                             # database port
DATA=${DB_DATA:-$HOME/bidex-mysql}                  # database files, kept outside the project
SOCK=/tmp/bidex-mysql-$DBPORT.sock
BIN=/opt/homebrew/opt/mysql@8.4/bin                 # Homebrew MySQL 8.4
[ -x "$BIN/mysqld" ] || { echo "Install it first: brew install mysql@8.4"; exit 1; }

if [ "$1" = "stop" ]; then
  echo "Enter the root password of the BIDEX database (empty unless you set one):"
  exec "$BIN/mysqladmin" --no-defaults -S "$SOCK" -u root -p shutdown
fi

# 1. Create the server's data folder once.
[ -d "$DATA/mysql" ] || "$BIN/mysqld" --no-defaults --initialize-insecure --datadir="$DATA"

# 2. Start it in the background, reachable from this machine only.
if ! "$BIN/mysqladmin" --no-defaults -S "$SOCK" ping >/dev/null 2>&1; then
  "$BIN/mysqld" --no-defaults --datadir="$DATA" --port="$DBPORT" --bind-address=127.0.0.1 \
    --mysqlx=OFF --socket="$SOCK" --log-error="$DATA/server.log" >/dev/null 2>&1 &
  for _ in $(seq 60); do
    "$BIN/mysqladmin" --no-defaults -S "$SOCK" ping >/dev/null 2>&1 && break
    sleep 1
  done
  "$BIN/mysqladmin" --no-defaults -S "$SOCK" ping >/dev/null 2>&1 || { echo "MySQL did not start. See $DATA/server.log"; exit 1; }
fi

# 3. Load the schema once. setup.sh erases the database, so it is skipped when already configured.
if ! grep -q ":$DBPORT/" config.properties 2>/dev/null; then
  echo "First run: type yes, then press Enter at the password prompt (a new server has no root password)."
  MYSQL_TCP_PORT=$DBPORT bash setup.sh
  sed -i.bak "s/:3306\//:$DBPORT\//" config.properties && rm config.properties.bak
fi

# 4. Host the site. Use HOST=0.0.0.0 to let other devices on your network open it.
echo "Open http://127.0.0.1:${PORT:-8080}/app/"
exec bash run.sh

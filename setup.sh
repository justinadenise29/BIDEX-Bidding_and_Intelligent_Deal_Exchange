#!/bin/bash
# One-time setup on macOS or Linux: database, app account, config, JDBC driver, build.
set -e                                                  # stop at the first error
cd "$(dirname "$0")"                                    # run from this folder
command -v java >/dev/null || { echo "Install a JDK 11 first."; exit 1; }
MYSQL=$(command -v mysql || echo /usr/local/mysql/bin/mysql)   # default macOS installer path
[ -x "$MYSQL" ] || { echo "Install MySQL 8 first."; exit 1; }
read -r -p "This erases any existing 'bidex' database. Type yes to continue: " OK
[ "$OK" = "yes" ] || exit 1
mkdir -p lib
JAR=lib/mysql-connector-j-8.4.0.jar                     # MySQL's JDBC driver
[ -f "$JAR" ] || curl -fL -o "$JAR" https://repo1.maven.org/maven2/com/mysql/mysql-connector-j/8.4.0/mysql-connector-j-8.4.0.jar
PASS="Aa9!$(openssl rand -hex 16)"                      # random password for the app account
SECRET=$(openssl rand -hex 32)                          # random token signing key
echo "Enter the MySQL root password:"
{ echo "DROP DATABASE IF EXISTS bidex;"               # fresh local install
  cat database/01_schema.sql database/02_logic.sql      # tables, then views/triggers/procedure
  echo "CREATE USER IF NOT EXISTS 'bidex_app'@'localhost' IDENTIFIED BY '$PASS';"
  echo "ALTER USER 'bidex_app'@'localhost' IDENTIFIED BY '$PASS';"
  echo "GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON bidex.* TO 'bidex_app'@'localhost';"
} | "$MYSQL" -h 127.0.0.1 -u root -p                    # one password prompt for everything
umask 077                                               # config readable only by you
cat > config.properties <<CONF
db.url=jdbc:mysql://127.0.0.1:3306/bidex?useSSL=false&allowPublicKeyRetrieval=true
db.user=bidex_app
db.password=$PASS
secret=$SECRET
port=8080
CONF
java Build.java                                         # compile
echo "Setup complete. Run ./run.sh"

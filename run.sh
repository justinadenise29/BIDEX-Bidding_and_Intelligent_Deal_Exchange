#!/bin/bash
# Starts the website and API together.
cd "$(dirname "$0")"
exec java -cp "out:lib/mysql-connector-j-8.4.0.jar" bidex.Main

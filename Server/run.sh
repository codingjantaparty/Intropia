#!/bin/sh
cd /data/workspace/intropia-server
if [ -f .env ]; then
  set -a
  . ./.env
  set +a
fi
while true; do
  node server.js >> server.log 2>&1
  sleep 2
done

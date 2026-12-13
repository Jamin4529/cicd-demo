#!/bin/sh
set -e
STABLE_W="${1:-100}"
CANARY_W="${2:-0}"
START_MS=$(date +%s%3N 2>/dev/null || echo 0)

if [ "$CANARY_W" -eq 0 ] 2>/dev/null; then
  CANARY_LINE="  server 127.0.0.1:30082 down;"
else
  CANARY_LINE="  server 127.0.0.1:30082 weight=${CANARY_W};"
fi

printf 'upstream app_backend {\n  server 127.0.0.1:30080 weight=%s;\n%s\n}\n' \
  "$STABLE_W" "$CANARY_LINE" | docker exec -i nginx sh -c 'cat > /etc/nginx/conf.d/app-upstream.conf'

docker exec nginx nginx -t
docker exec nginx nginx -s reload
END_MS=$(date +%s%3N 2>/dev/null || echo 0)
if [ "$START_MS" -gt 0 ] && [ "$END_MS" -gt 0 ]; then
  echo "Canary switched: stable=${STABLE_W}, canary=${CANARY_W} (cost $((END_MS - START_MS)) ms)"
else
  echo "Canary switched: stable=${STABLE_W}, canary=${CANARY_W}"
fi

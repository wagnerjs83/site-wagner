#!/usr/bin/env bash
# Baixa a base gratuita de geolocalização DB-IP "City Lite" (país, estado e cidade).
# Licença CC BY 4.0 — https://db-ip.com
# Roda uma vez por mês pelo cron (instalado em /usr/local/bin/estatisticas-geoip.sh).
set -euo pipefail

DEST_DIR=/var/lib/estatisticas-geoip
DEST="$DEST_DIR/dbip-city-lite.mmdb"
mkdir -p "$DEST_DIR"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# A base do mês corrente às vezes só sai nos primeiros dias: tenta o mês anterior também
for mes in "$(date +%Y-%m)" "$(date -d '-1 month' +%Y-%m)"; do
  url="https://download.db-ip.com/free/dbip-city-lite-${mes}.mmdb.gz"
  if curl -fsSL --retry 3 "$url" -o "$tmp"; then
    gunzip -c "$tmp" > "$DEST.novo"
    mv -f "$DEST.novo" "$DEST"
    echo "GeoIP atualizado: $mes"
    exit 0
  fi
done

echo "Não foi possível baixar a base GeoIP (a anterior foi mantida)." >&2
exit 1

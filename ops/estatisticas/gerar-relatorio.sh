#!/usr/bin/env bash
# Gera o painel de estatísticas a partir do log do nginx.
# Roda pelo cron a cada 10 minutos (instalado em /usr/local/bin/estatisticas-gerar.sh).
#
# O GoAccess guarda o histórico em arquivos (--persist / --restore) e lê o log
# de forma incremental: cada execução só processa as linhas novas, então o
# histórico continua mesmo depois que o logrotate gira o access.log.
set -euo pipefail

LOG="${LOG:-/var/log/nginx/site-wagner.access.log}"
CONF=/etc/estatisticas/goaccess.conf
DADOS=/var/lib/estatisticas
SAIDA_DIR=/var/www/estatisticas

# Base DB-IP: usa a que o servidor já mantém (dbip-update.service) ou a deste kit
GEOIP=""
for g in /var/lib/dbip/dbip-city-lite.mmdb /var/lib/estatisticas-geoip/dbip-city-lite.mmdb; do
  [ -s "$g" ] && { GEOIP="$g"; break; }
done

export LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8

# Inclui o log girado mais recente (access.log.1) para não perder as linhas
# escritas entre a última execução e a rotação. Linhas já lidas são puladas.
arquivos=("$LOG")
[ -f "$LOG.1" ] && arquivos=("$LOG.1" "$LOG")

geo=()
[ -n "$GEOIP" ] && geo=(--geoip-database="$GEOIP")

# Gera num arquivo temporário e troca no fim, para o painel nunca ficar pela metade
tmp="$SAIDA_DIR/.novo.html"
goaccess "${arquivos[@]}" \
  -p "$CONF" \
  ${geo[@]+"${geo[@]}"} \
  --db-path="$DADOS" --persist --restore \
  --no-progress \
  -o "$tmp"

chmod 644 "$tmp"
mv -f "$tmp" "$SAIDA_DIR/index.html"

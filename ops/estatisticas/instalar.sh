#!/usr/bin/env bash
# Instala o painel de estatísticas (GoAccess) no servidor do site.
# Uso, a partir desta pasta, no servidor (Debian/Ubuntu):
#   sudo bash instalar.sh [usuario-do-painel]
# Pode ser executado de novo sem problema: só atualiza o que já existe.
set -euo pipefail

USUARIO="${1:-admin}"
LOG="${LOG:-/var/log/nginx/access.log}"
AQUI="$(cd "$(dirname "$0")" && pwd)"
HTPASSWD=/etc/nginx/.htpasswd-admin

[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo." >&2; exit 1; }
command -v apt-get >/dev/null || { echo "Este instalador é para Debian/Ubuntu." >&2; exit 1; }

echo "==> Instalando pacotes"
apt-get update -qq
apt-get install -y -qq goaccess apache2-utils curl gnupg locales >/dev/null

# A geolocalização precisa do GoAccess compilado com suporte a MaxMind (mmdb).
# Se o pacote da distribuição não tiver, usa o repositório oficial do GoAccess.
if ! goaccess -V 2>&1 | grep -qi 'geoip=mmdb'; then
  echo "==> Pacote da distribuição sem GeoIP: usando o repositório oficial do GoAccess"
  . /etc/os-release
  curl -fsSL https://deb.goaccess.io/gnugpg.key | gpg --dearmor --yes -o /usr/share/keyrings/goaccess.gpg
  echo "deb [signed-by=/usr/share/keyrings/goaccess.gpg arch=$(dpkg --print-architecture)] https://deb.goaccess.io/ ${VERSION_CODENAME} main" \
    > /etc/apt/sources.list.d/goaccess.list
  apt-get update -qq
  apt-get install -y -qq goaccess >/dev/null
fi

echo "==> Habilitando o idioma pt_BR para o relatório"
if [ -f /etc/locale.gen ]; then
  sed -i 's/^# *\(pt_BR.UTF-8 UTF-8\)/\1/' /etc/locale.gen
fi
locale-gen pt_BR.UTF-8 >/dev/null 2>&1 || true

echo "==> Copiando arquivos"
install -d -m 755 /etc/estatisticas /var/lib/estatisticas /var/www/estatisticas
install -m 644 "$AQUI/goaccess.conf"       /etc/estatisticas/goaccess.conf
install -m 755 "$AQUI/gerar-relatorio.sh"  /usr/local/bin/estatisticas-gerar.sh
install -m 755 "$AQUI/atualizar-geoip.sh"  /usr/local/bin/estatisticas-geoip.sh

echo "==> Baixando a base de geolocalização"
/usr/local/bin/estatisticas-geoip.sh || echo "   (seguindo sem cidade/país por enquanto)"

if [ ! -s "$HTPASSWD" ]; then
  echo "==> Defina a senha do usuário '$USUARIO' do painel /admin"
  htpasswd -c "$HTPASSWD" "$USUARIO"
else
  echo "==> $HTPASSWD já existe (para trocar a senha: sudo htpasswd $HTPASSWD $USUARIO)"
fi
chown root:www-data "$HTPASSWD"
chmod 640 "$HTPASSWD"

# Importa o histórico dos logs já girados (access.log.2.gz, .3.gz...), do mais antigo
# ao mais recente. Só na primeira instalação; access.log.1 e access.log ficam para o cron.
if [ -z "$(ls -A /var/lib/estatisticas)" ]; then
  antigos=$(ls "$LOG".[0-9]* 2>/dev/null | grep -Ev "\.1$" | sort -t. -k3,3nr || true)
  if [ -n "$antigos" ]; then
    echo "==> Importando o histórico dos logs antigos"
    geo=()
    [ -s /var/lib/estatisticas-geoip/dbip-city-lite.mmdb ] && \
      geo=(--geoip-database=/var/lib/estatisticas-geoip/dbip-city-lite.mmdb)
    # shellcheck disable=SC2086
    zcat -f $antigos | goaccess - -p /etc/estatisticas/goaccess.conf ${geo[@]+"${geo[@]}"} \
      --db-path=/var/lib/estatisticas --persist --no-progress -o /tmp/estatisticas-import.html
    rm -f /tmp/estatisticas-import.html
  fi
fi

echo "==> Gerando o primeiro relatório"
LOG="$LOG" /usr/local/bin/estatisticas-gerar.sh

echo "==> Agendando no cron"
cat > /etc/cron.d/estatisticas <<'CRON'
# Painel /admin: relatório a cada 10 minutos, base GeoIP no dia 5 de cada mês
SHELL=/bin/bash
*/10 * * * * root /usr/local/bin/estatisticas-gerar.sh 2>&1 | logger -t estatisticas
15 4 5 * *   root /usr/local/bin/estatisticas-geoip.sh  2>&1 | logger -t estatisticas
CRON
chmod 644 /etc/cron.d/estatisticas

cat <<FIM

Pronto. Falta só o nginx:
  1. Cole o conteúdo de $AQUI/nginx-admin.conf dentro do bloco "server" HTTPS do site.
  2. sudo nginx -t && sudo systemctl reload nginx
  3. Abra https://wagnersilva1.duckdns.org/admin/ e entre com o usuário '$USUARIO'.
FIM

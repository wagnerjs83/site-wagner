#!/usr/bin/env bash
# Instala o painel de estatísticas (GoAccess) no servidor do site.
# Uso, a partir desta pasta, no servidor (Debian/Ubuntu):
#   sudo bash instalar.sh [usuario-do-painel]
# Pode ser executado de novo sem problema: só atualiza o que já existe.
set -euo pipefail

USUARIO="${1:-admin}"
LOG="${LOG:-/var/log/nginx/site-wagner.access.log}"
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

GEOIP_PROPRIO=0
if [ -s /var/lib/dbip/dbip-city-lite.mmdb ]; then
  echo "==> Usando a base de geolocalização já mantida pelo servidor (/var/lib/dbip)"
else
  echo "==> Baixando a base de geolocalização"
  GEOIP_PROPRIO=1
  /usr/local/bin/estatisticas-geoip.sh || echo "   (seguindo sem cidade/país por enquanto)"
fi

if [ -s "$HTPASSWD" ]; then
  echo "==> $HTPASSWD já existe (para trocar a senha: sudo htpasswd $HTPASSWD $USUARIO)"
elif [ -t 0 ]; then
  echo "==> Defina a senha do usuário '$USUARIO' do painel /admin"
  htpasswd -c "$HTPASSWD" "$USUARIO"
else
  echo "==> ATENÇÃO: senha ainda não criada. Rode no servidor:"
  echo "      sudo htpasswd -c $HTPASSWD $USUARIO"
  echo "    Até lá o /admin responde com erro (fica fechado)."
fi
if [ -s "$HTPASSWD" ]; then
  chown root:www-data "$HTPASSWD"
  chmod 640 "$HTPASSWD"
fi

# Importa o histórico dos logs já girados (access.log.2.gz, .3.gz...), do mais antigo
# ao mais recente. Só na primeira instalação; access.log.1 e access.log ficam para o cron.
if [ -z "$(ls -A /var/lib/estatisticas)" ]; then
  antigos=$(ls "$LOG".[0-9]* 2>/dev/null | grep -Ev "\.1$" | sort -t. -k3,3nr || true)
  if [ -n "$antigos" ]; then
    echo "==> Importando o histórico dos logs antigos"
    geo=()
    for g in /var/lib/dbip/dbip-city-lite.mmdb /var/lib/estatisticas-geoip/dbip-city-lite.mmdb; do
      [ -s "$g" ] && { geo=(--geoip-database="$g"); break; }
    done
    # shellcheck disable=SC2086
    zcat -f $antigos | goaccess - -p /etc/estatisticas/goaccess.conf ${geo[@]+"${geo[@]}"} \
      --db-path=/var/lib/estatisticas --persist --no-progress -o /tmp/estatisticas-import.html
    rm -f /tmp/estatisticas-import.html
  fi
fi

if [ -s "$LOG" ]; then
  echo "==> Gerando o primeiro relatório"
  LOG="$LOG" /usr/local/bin/estatisticas-gerar.sh
else
  echo "==> $LOG ainda vazio: o primeiro relatório sai no próximo ciclo do cron"
fi

echo "==> Agendando no cron"
{
  echo "# Painel /admin: relatório a cada 10 minutos"
  echo "SHELL=/bin/bash"
  echo "*/10 * * * * root LOG=$LOG /usr/local/bin/estatisticas-gerar.sh 2>&1 | logger -t estatisticas"
  if [ "$GEOIP_PROPRIO" = 1 ]; then
    echo "15 4 5 * *   root /usr/local/bin/estatisticas-geoip.sh 2>&1 | logger -t estatisticas"
  fi
} > /etc/cron.d/estatisticas
chmod 644 /etc/cron.d/estatisticas

cat <<FIM

Pronto. Falta só o nginx:
  1. Cole o conteúdo de $AQUI/nginx-admin.conf dentro do bloco "server" HTTPS do site.
  2. sudo nginx -t && sudo systemctl reload nginx
  3. Abra https://wagnersilva1.duckdns.org/admin/ e entre com o usuário '$USUARIO'.
FIM

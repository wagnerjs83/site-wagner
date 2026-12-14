# Painel de estatísticas (/admin)

Estatísticas de acesso do site geradas pelo [GoAccess](https://goaccess.io) a partir do
`access.log` do nginx. Sem banco de dados e sem script de rastreamento nas páginas.

O painel mostra: visitantes únicos por dia, páginas e artigos mais acessados, país e cidade
do visitante, origem (Google, LinkedIn, acesso direto), navegadores, sistemas operacionais,
erros 404 e horários de pico. Robôs de busca são ignorados.

## Instalação no servidor (Debian/Ubuntu)

```bash
cd /caminho/do/site/ops/estatisticas
sudo bash instalar.sh admin        # "admin" = usuário do painel; pede a senha
```

Depois cole `nginx-admin.conf` dentro do bloco `server` HTTPS do site e recarregue:

```bash
sudo nginx -t && sudo systemctl reload nginx
```

Acesse `https://wagnersilva1.duckdns.org/admin/`.

## Instalação atual (finapp-oci)

- Bloco do `/admin` em `/etc/nginx/snippets/site-wagner-admin.conf`, incluído no `server` 443 de
  `/etc/nginx/sites-available/site-wagner` (backup em `/root/site-wagner.bak-20261214`).
- Log exclusivo do site: `/var/log/nginx/site-wagner.access.log` (o `access.log` geral continua igual).
- Geolocalização: reaproveita `/var/lib/dbip/dbip-city-lite.mmdb`, já atualizada pelo `dbip-update.service`.

## Como funciona

| Arquivo | Vai para | Função |
|---|---|---|
| `goaccess.conf` | `/etc/estatisticas/` | formato do log, filtros, título |
| `gerar-relatorio.sh` | `/usr/local/bin/estatisticas-gerar.sh` | cron a cada 10 min gera `/var/www/estatisticas/index.html` |
| `atualizar-geoip.sh` | `/usr/local/bin/estatisticas-geoip.sh` | cron mensal baixa a base DB-IP City Lite |
| `nginx-admin.conf` | bloco `server` do nginx | serve `/admin/` com senha (`auth_basic`) |

- O histórico fica em `/var/lib/estatisticas` (arquivos do próprio GoAccess) e sobrevive à rotação do log.
- Acessos ao `/admin` não são registrados no log, então não contam nas estatísticas.
- `/admin` não aparece no menu, no sitemap nem no `robots.txt` (que é público e entregaria o caminho).
  Quem protege é a senha; o cabeçalho `noindex` só evita buscadores.

## Manutenção

- Trocar a senha: `sudo htpasswd /etc/nginx/.htpasswd-admin admin`
- Gerar o relatório na hora: `sudo /usr/local/bin/estatisticas-gerar.sh`
- Ver erros do cron: `journalctl -t estatisticas`
- Log do site em outro caminho: edite `LOG=` no topo de `/usr/local/bin/estatisticas-gerar.sh`
- Zerar o histórico: `sudo rm -rf /var/lib/estatisticas/*`

Geolocalização: base gratuita [DB-IP](https://db-ip.com) (CC BY 4.0).

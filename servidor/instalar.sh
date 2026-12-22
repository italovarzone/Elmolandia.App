#!/usr/bin/env bash
# Coloca no ar (ou de volta no ar) o servidor da Elmolândia numa VPS Linux: API, multijogador e site.
#
#   sudo bash instalar.sh                 instala ou conserta
#   sudo bash instalar.sh --loja          liga a Loja de elmoneys (pede as credenciais da LivePix)
#   sudo bash instalar.sh --diagnostico   só olha e conta o que achou, sem mudar nada
#
# Pode rodar quantas vezes quiser. Um .env que já existe é mantido, os outros sites do servidor não são
# alterados, e nenhuma senha aparece na tela nem vai para o repositório.
set -uo pipefail

DOMINIO="${DOMINIO:-elmoslendario.retrovers.com.br}"
PASTA="${PASTA:-/opt/elmos-lendarios}"
REGISTRO="ghcr.io"
IMAGEM="ghcr.io/italovarzone/elmos-lendarios"
SO_OLHAR=0; LOJA=0
[ "${1:-}" = "--loja" ] && LOJA=1
[ "${1:-}" = "--diagnostico" ] && SO_OLHAR=1

if [ -t 1 ]; then V=$'\e[32m'; A=$'\e[33m'; R=$'\e[31m'; N=$'\e[1m'; F=$'\e[0m'; else V='' A='' R='' N='' F=''; fi
etapa() { printf '\n%s== %s%s\n' "$N" "$*" "$F"; }
ok()    { printf '%s  ok%s  %s\n' "$V" "$F" "$*"; }
aviso() { printf '%s   !%s  %s\n' "$A" "$F" "$*"; }
erro()  { printf '%s   x%s  %s\n' "$R" "$F" "$*"; }
parar() { erro "$1"; shift; for l in "$@"; do printf '      %s\n' "$l"; done; exit 1; }
tem()   { command -v "$1" >/dev/null 2>&1; }

# as perguntas leem do terminal, mesmo se o script vier por um pipe
perguntar() { # variável, texto, [secreto]
  local resp=''
  { : </dev/tty; } 2>/dev/null || parar "Preciso de um terminal para perguntar: $2" "Baixe o arquivo e rode: sudo bash instalar.sh"
  if [ "${3:-}" = secreto ]; then
    read -rsp "      $2: " resp </dev/tty; echo >/dev/tty
  else
    read -rp "      $2: " resp </dev/tty
  fi
  printf -v "$1" '%s' "$resp"
}
confirmar() { local r; perguntar r "$1 [s/N]"; [[ "$r" =~ ^[sSyY] ]]; }
# o endereço do banco tem senha: nunca sai num log
sem_senha() { sed -E 's#(mongodb(\+srv)?://)[^@[:space:]]*@#\1***@#g'; }
ler_env() { [ -f "$PASTA/.env" ] && sed -n "s/^$1=//p" "$PASTA/.env" | tail -1 | tr -d '\r' | sed -E "s/^[\"'](.*)[\"']\$/\1/"; }
COPIA=''
gravar_env() { # chave valor (troca ou acrescenta, sem passar o valor por outro programa)
  local tmp linha achou=0
  if [ -f "$PASTA/.env" ] && [ -z "$COPIA" ]; then # guarda o original antes da primeira mudança
    COPIA="$PASTA/.env.copia-$(date +%Y%m%d-%H%M%S)"
    cp -p "$PASTA/.env" "$COPIA" && chmod 600 "$COPIA" && ok "Cópia do .env original em $COPIA"
  fi
  tmp="$(mktemp "$PASTA/.env.XXXXXX")" || return 1
  if [ -f "$PASTA/.env" ]; then
    while IFS= read -r linha || [ -n "$linha" ]; do
      if [[ "$linha" == "$1="* ]]; then
        [ $achou = 0 ] && printf '%s=%s\n' "$1" "$2"
        achou=1
      else printf '%s\n' "$linha"; fi
    done <"$PASTA/.env" >"$tmp"
  fi
  [ $achou = 0 ] && printf '%s=%s\n' "$1" "$2" >>"$tmp"
  chmod 600 "$tmp" && mv "$tmp" "$PASTA/.env"
}
compor() { (cd "$PASTA" && docker compose -f docker-compose.yml "$@"); }
ocupada() { # porta em uso?
  if tem ss; then [ -n "$(ss -Hltn "sport = :$1" 2>/dev/null)" ]
  else (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; fi
}
dono_porta() { tem ss && ss -Hltnp "sport = :$1" 2>/dev/null | grep -oE '\(\("[^"]+' | head -1 | cut -c4-; }
codigo() { curl -s -o /dev/null -m 12 -w '%{http_code}' "$@" 2>/dev/null; }
saude() { [[ "$(curl -fsS -m 12 "$1/api/health" 2>/dev/null)" == *'"ok":true'* ]]; }
# sem conta, o multijogador responde 401: prova que o pedido de WebSocket chegou até o jogo
soquete() {
  [ "$(codigo --http1.1 -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
    -H 'Sec-WebSocket-Key: ZWxtb2xhbmRpYS10ZXN0ZQ==' -H 'Sec-WebSocket-Protocol: elmos, teste' "$1/ws")" = 401 ]
}

printf '%sElmolândia: servidor%s  (%s)\n' "$N" "$F" "$DOMINIO"

# ---------- máquina ----------
etapa "Conferindo a máquina"
[ "$(uname -s)" = Linux ] || parar "Este script é para servidores Linux."
if [ "$(id -u)" != 0 ]; then
  if tem sudo; then parar "Rode como administrador:" "sudo bash $0 $*"; fi
  parar "Este console não tem acesso de administrador (root)." \
    "O jogo precisa de uma VPS ou Cloud Server: hospedagem de sites comum da KingHost não roda Docker." \
    "Se você tem uma VPS, entre nela por SSH e rode este script lá."
fi
tem curl || { [ $SO_OLHAR = 1 ] && parar "Falta o curl."; tem apt-get && apt-get update -qq && apt-get install -y -qq curl >/dev/null; }
tem curl || parar "Instale o curl e rode de novo."
[ -r /etc/os-release ] && ok "$(. /etc/os-release; echo "$PRETTY_NAME")"
LIVRE=$(df -Pm /var 2>/dev/null | awk 'NR==2{print $4}')
if [ "${LIVRE:-9999}" -lt 1200 ]; then aviso "Pouco espaço livre: ${LIVRE} MB (o ideal são 1200)."; else ok "Espaço livre: ${LIVRE} MB"; fi

if ! tem docker; then
  [ $SO_OLHAR = 1 ] && parar "Docker não está instalado (a instalação normal cuida disso)."
  aviso "Docker não está instalado."
  confirmar "Instalar o Docker agora (script oficial, get.docker.com)?" || parar "Sem Docker não dá para continuar."
  curl -fsSL https://get.docker.com -o /tmp/get-docker.sh && sh /tmp/get-docker.sh || parar "A instalação do Docker falhou. Veja a mensagem acima."
fi
if ! docker info >/dev/null 2>&1; then
  [ $SO_OLHAR = 0 ] && tem systemctl && systemctl enable --now docker >/dev/null 2>&1
  sleep 2
  docker info >/dev/null 2>&1 || parar "O Docker está instalado, mas não responde." "Veja o motivo com: journalctl -u docker -n 50"
fi
docker compose version >/dev/null 2>&1 || parar "Falta o plugin do Docker Compose." "Ubuntu ou Debian: apt-get install -y docker-compose-plugin   (ou docker-compose-v2)"
ok "Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null)"

# ---------- o que já existe ----------
etapa "Procurando a instalação ($PASTA)"
if [ -f "$PASTA/.env" ]; then ok ".env encontrado: vou manter"; else aviso "Não há .env"; fi
if [ -f "$PASTA/docker-compose.yml" ]; then ok "docker-compose.yml encontrado"; else aviso "Não há docker-compose.yml"; fi
PREFIXO="$(ler_env CONTAINER_PREFIX)"; PREFIXO="${PREFIXO:-elmos}"
docker ps -a --filter "name=^/${PREFIXO}_" --format '      {{.Names}}: {{.Status}}'
PORTA="$(ler_env WEB_PORT)"; PORTA="${PORTA:-8080}"

if [ $SO_OLHAR = 1 ]; then
  etapa "Diagnóstico"
  for v in MONGODB_URI MONGODB_DB TRUST_PROXY WEB_PORT LIVEPIX_CLIENT_ID LIVEPIX_CLIENT_SECRET; do
    if [ -n "$(ler_env $v)" ]; then ok "$v preenchido"; else aviso "$v vazio"; fi
  done
  if saude "http://127.0.0.1:$PORTA"; then ok "Jogo responde na porta $PORTA"; else erro "Jogo não responde na porta $PORTA"; fi
  for p in 80 443; do
    if ocupada $p; then ok "Porta $p: $(dono_porta $p)"; else aviso "Porta $p: ninguém escuta"; fi
  done
  echo "      $DOMINIO aponta para: $(getent ahostsv4 "$DOMINIO" | awk '{print $1}' | sort -u | tr '\n' ' ')"
  echo "      IP deste servidor:    $(curl -4fsS -m 8 https://api.ipify.org 2>/dev/null || echo '?')"
  if saude "https://$DOMINIO"; then ok "https://$DOMINIO/api/health"; else erro "https://$DOMINIO/api/health não responde"; fi
  if soquete "https://$DOMINIO"; then ok "Multijogador (wss) responde"; else erro "Multijogador (wss) não responde"; fi
  if docker inspect "${PREFIXO}_api" >/dev/null 2>&1; then
    echo "      Últimas linhas da API:"; docker logs --tail 15 "${PREFIXO}_api" 2>&1 | sem_senha | sed 's/^/        /'
  fi
  exit 0
fi

# ---------- loja de elmoneys ----------
if [ $LOJA = 1 ]; then
  etapa "Loja de elmoneys (LivePix)"
  [ -f "$PASTA/.env" ] && [ -f "$PASTA/docker-compose.yml" ] || parar "O jogo ainda não está instalado aqui." "Rode antes: sudo bash instalar.sh"
  TROCAR=1
  if [ -n "$(ler_env LIVEPIX_CLIENT_ID)" ] && [ -n "$(ler_env LIVEPIX_CLIENT_SECRET)" ]; then
    ok "As credenciais já estão no .env"
    confirmar "Trocar por outras?" || TROCAR=0
  fi
  if [ $TROCAR = 1 ]; then
    echo "      Preciso das credenciais da sua conta LivePix, que é quem recebe os pagamentos."
    echo "      Onde achar: no painel da LivePix, na área de API/aplicações, crie uma aplicação e copie os dois códigos."
    echo "      Ela precisa das permissões payments:read e payments:write. O que você colar aqui não aparece na tela."
    perguntar LP_ID "Client ID" secreto; perguntar LP_CHAVE "Client Secret" secreto
    LP_ID="$(printf '%s' "$LP_ID" | tr -d '[:space:]')"; LP_CHAVE="$(printf '%s' "$LP_CHAVE" | tr -d '[:space:]')"
    [[ "$LP_ID" =~ ^[A-Za-z0-9._~-]+$ && "$LP_CHAVE" =~ ^[A-Za-z0-9._~+/=-]+$ ]] || parar "Um dos códigos está vazio ou tem caracteres estranhos. Não mudei nada."
    { gravar_env LIVEPIX_CLIENT_ID "$LP_ID" && gravar_env LIVEPIX_CLIENT_SECRET "$LP_CHAVE"; } || parar "Não consegui gravar o .env."
    unset LP_ID LP_CHAVE
  fi
  if [ -z "$(ler_env SUPPORT_EMAIL)" ]; then
    perguntar CONTATO "E-mail de contato mostrado na Loja (Enter para deixar sem)"
    [ -n "$CONTATO" ] && gravar_env SUPPORT_EMAIL "$CONTATO"
  fi
  religar() { # recria só a API, para ela ler o .env novo
    compor up -d --no-deps --force-recreate api 2>&1 | sem_senha | tail -2
    for _ in $(seq 1 30); do
      [ "$(docker inspect -f '{{.State.Health.Status}}' "${PREFIXO}_api" 2>/dev/null)" = healthy ] && return 0
      sleep 2
    done
    return 1
  }
  # a venda só liga depois de a LivePix aceitar uma cobrança de teste (é só um link: ninguém paga nada)
  gravar_env LIVEPIX_SHOP_ENABLED 0
  religar || parar "A API não voltou." "Veja: docker logs --tail 40 ${PREFIXO}_api"
  if ! docker exec "${PREFIXO}_api" node server/livepix-probe.mjs criar 2>&1 | grep -q '^referencia: .'; then
    parar "A LivePix não aceitou estas credenciais. A Loja fica desligada e o jogo segue no ar." \
      "Confira os dois códigos e as permissões payments:read e payments:write, e rode de novo."
  fi
  ok "A LivePix aceitou as credenciais"
  gravar_env LIVEPIX_SHOP_ENABLED 1
  religar || parar "A API não voltou." "Veja: docker logs --tail 40 ${PREFIXO}_api"
  ok "Loja ligada. Abra o jogo de novo: o botão da Loja aparece no canto."
  echo "      Antes de divulgar, compre o pacote de R$ 5 e veja se os elmoneys caem na conta."
  exit 0
fi

# ---------- configuração ----------
etapa "Configuração"
mkdir -p "$PASTA" && chmod 750 "$PASTA" || parar "Não consegui criar $PASTA."
URI="$(ler_env MONGODB_URI)"
if [ -z "$URI" ] || [[ "$URI" == *USUARIO:SENHA* ]]; then
  echo "      Preciso do endereço do banco (MongoDB). É o mesmo de antes: assim contas e personagens continuam."
  echo "      Onde achar: cloud.mongodb.com > seu cluster > Connect > Drivers. Troque <password> pela senha."
  echo "      O que você colar aqui não aparece na tela."
  for _ in 1 2 3; do
    perguntar URI "Endereço (mongodb+srv://...)" secreto
    URI="$(printf '%s' "$URI" | tr -d '[:space:]')"
    if [[ "$URI" == *"<"* || "$URI" == *">"* ]]; then erro "Ainda há < > no endereço: troque <password> pela senha."; URI=''; continue; fi
    [[ "$URI" =~ ^mongodb(\+srv)?://[^/@]+@.+ ]] && break
    erro "Isso não parece um endereço do MongoDB com usuário e senha."; URI=''
  done
  [ -n "$URI" ] || parar "Sem o endereço do banco não dá para continuar."
  gravar_env MONGODB_URI "$URI" || parar "Não consegui gravar o .env."
fi
unset URI
[ -n "$(ler_env MONGODB_DB)" ] || gravar_env MONGODB_DB elmos_lendarios
[ -n "$(ler_env TRUST_PROXY)" ] || gravar_env TRUST_PROXY 2
chmod 600 "$PASTA/.env"
ok ".env pronto"

# porta livre para o site: a de sempre, se já for nossa ou estiver livre
NOSSA=0; [[ "$(docker port "${PREFIXO}_web" 80 2>/dev/null)" == *":$PORTA" ]] && NOSSA=1
if [ $NOSSA = 0 ] && ocupada "$PORTA"; then
  aviso "A porta $PORTA já é usada por outro programa ($(dono_porta "$PORTA"))."
  for p in $(seq 8090 8140); do ocupada "$p" || { PORTA=$p; break; }; done
  ok "Vou usar a porta $PORTA"
fi
[ "$(ler_env WEB_PORT)" = "$PORTA" ] || gravar_env WEB_PORT "$PORTA"

if [ ! -f "$PASTA/docker-compose.yml" ]; then
  cat >"$PASTA/docker-compose.yml" <<COMPOSE
# Criado por servidor/instalar.sh (Elmolandia.App). O deploy do jogo pode substituir por um igual.
services:
  api:
    image: $IMAGEM-api:\${IMAGE_TAG:-latest}
    container_name: \${CONTAINER_PREFIX:-elmos}_api
    restart: unless-stopped
    env_file: .env
    environment:
      NODE_ENV: production
      PORT: "3001"
    expose: ["3001"]
    networks: [elmos_network]
    logging: { driver: json-file, options: { max-size: "10m", max-file: "3" } }

  web:
    image: $IMAGEM-web:\${IMAGE_TAG:-latest}
    container_name: \${CONTAINER_PREFIX:-elmos}_web
    restart: unless-stopped
    depends_on:
      api: { condition: service_healthy }
    # só na própria máquina: quem atende a internet (com HTTPS) é o nginx do servidor
    ports: ["127.0.0.1:\${WEB_PORT:-8080}:80"]
    networks: [elmos_network]
    logging: { driver: json-file, options: { max-size: "10m", max-file: "3" } }

networks:
  elmos_network:
    name: \${CONTAINER_PREFIX:-elmos}_network
    driver: bridge
COMPOSE
  ok "docker-compose.yml criado"
fi
compor config -q 2>/tmp/elmo-compose.log || parar "O docker-compose.yml tem um erro:" "$(sem_senha </tmp/elmo-compose.log)"

# ---------- programa ----------
etapa "Baixando o jogo"
baixar() { compor pull 2>&1 | sem_senha | tee /tmp/elmo-pull.log | tail -3; [ "${PIPESTATUS[0]}" = 0 ]; }
if ! baixar; then
  if grep -qiE 'denied|unauthorized|authentication|forbidden' /tmp/elmo-pull.log; then
    echo
    echo "      O programa do servidor fica guardado no GitHub, em área privada. Preciso de uma chave de leitura:"
    echo "      1. Abra https://github.com/settings/tokens/new?scopes=read:packages&description=Elmolandia"
    echo "      2. Clique em \"Generate token\" e copie o texto que começa com ghp_"
    for _ in 1 2 3; do
      perguntar USUARIO "Seu usuário do GitHub"
      perguntar CHAVE "Chave (não aparece na tela)" secreto
      if printf '%s' "$CHAVE" | docker login "$REGISTRO" -u "$USUARIO" --password-stdin >/tmp/elmo-login.log 2>&1; then ok "GitHub aceitou a chave"; break; fi
      erro "GitHub recusou o usuário ou a chave."
    done
    unset CHAVE
    baixar || aviso "Ainda não consegui baixar."
  fi
fi
for i in $(compor config --images 2>/dev/null); do
  docker image inspect "$i" >/dev/null 2>&1 || parar "Falta a imagem $i." "$(tail -3 /tmp/elmo-pull.log)" "Confira se a chave tem a permissão read:packages e se o usuário tem acesso ao repositório."
done
ok "Programa do servidor pronto"

# ---------- ligar ----------
etapa "Ligando o servidor"
# containers com o nosso nome criados de outra pasta impediriam o novo de subir
for c in api web; do
  D="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "${PREFIXO}_$c" 2>/dev/null)" || continue
  [ "$D" = "$PASTA" ] && continue
  aviso "Já existe um container ${PREFIXO}_$c criado em outro lugar (${D:-à mão})."
  confirmar "Trocar por este? Os dados ficam no banco, nada se perde" || parar "Parei sem mexer nele."
  docker rm -f "${PREFIXO}_$c" >/dev/null
done
# a API só sai saudável se o banco responder; o site espera por ela
compor up -d --remove-orphans api 2>&1 | sem_senha | tail -4
ESTADO=''
for _ in $(seq 1 45); do
  ESTADO="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "${PREFIXO}_api" 2>/dev/null)"
  [ "$ESTADO" = healthy ] && break
  [ "$(docker inspect -f '{{.RestartCount}}' "${PREFIXO}_api" 2>/dev/null || echo 0)" -ge 3 ] && break
  sleep 2
done
if [ "$ESTADO" != healthy ]; then
  LOG="$(docker logs --tail 40 "${PREFIXO}_api" 2>&1 | sem_senha)"
  erro "A API não ficou de pé. Últimas linhas:"
  printf '%s\n' "$LOG" | tail -15 | sed 's/^/        /'
  case "$LOG" in
    *"bad auth"*|*"Authentication failed"*) parar "Usuário ou senha do banco errados." "Corrija a linha MONGODB_URI em $PASTA/.env e rode de novo." ;;
    *ENOTFOUND*|*querySrv*) parar "O endereço do banco não existe (cluster apagado ou digitado errado)." "Confira em cloud.mongodb.com e corrija MONGODB_URI em $PASTA/.env." ;;
    *ServerSelection*|*"timed out"*|*ETIMEDOUT*|*"SSL alert"*|*"tlsv1 alert"*)
      parar "O banco não aceitou a conexão deste servidor." "No MongoDB Atlas: Network Access > Add IP Address > $(curl -4fsS -m 8 https://api.ipify.org 2>/dev/null || echo 'o IP deste servidor')" "Se o cluster aparecer como pausado, clique em Resume. Depois rode de novo." ;;
  esac
  parar "Me mande as linhas acima que eu descubro o motivo."
fi
ok "API ligada ao banco"
compor up -d --remove-orphans 2>&1 | sem_senha | tail -3
for _ in $(seq 1 15); do saude "http://127.0.0.1:$PORTA" && break; sleep 1; done
saude "http://127.0.0.1:$PORTA" || parar "O site não respondeu na porta $PORTA." "Veja: docker logs ${PREFIXO}_web"
soquete "http://127.0.0.1:$PORTA" || parar "A API responde, mas o multijogador (/ws) não." "Veja: docker logs ${PREFIXO}_web"
ok "Jogo e multijogador respondem dentro do servidor (porta $PORTA)"

# ---------- internet ----------
etapa "Endereço na internet: https://$DOMINIO"
if saude "https://$DOMINIO" && soquete "https://$DOMINIO"; then
  ok "Já está no ar com HTTPS"
else
  MEU_IP="$(curl -4fsS -m 8 https://api.ipify.org 2>/dev/null || true)"
  APONTA="$(getent ahostsv4 "$DOMINIO" | awk '{print $1}' | sort -u | tr '\n' ' ')"
  if [ -z "$APONTA" ]; then
    parar "O endereço $DOMINIO não existe no DNS." "No painel do domínio, crie um registro tipo A: nome elmoslendario, valor ${MEU_IP:-o IP deste servidor}" "Espere alguns minutos e rode de novo."
  elif [ -n "$MEU_IP" ] && [[ " $APONTA" != *" $MEU_IP "* ]]; then
    aviso "$DOMINIO aponta para $APONTA e este servidor é $MEU_IP."
    aviso "Se você não usa Cloudflare ou outro intermediário, corrija o registro A do domínio para $MEU_IP."
  else ok "O domínio aponta para este servidor"; fi

  DONO="$(dono_porta 443)"; [ -n "$DONO" ] || DONO="$(dono_porta 80)"
  case "$DONO" in
    ''|nginx) : ;;
    *) parar "Quem atende a internet neste servidor é \"$DONO\", e eu só sei configurar o nginx sem risco para os outros sites." \
        "O jogo já está rodando. Falta criar nele um site com:" \
        "  domínio:  $DOMINIO (com HTTPS)" \
        "  destino:  http://127.0.0.1:$PORTA  (se o proxy roda em Docker: rede ${PREFIXO}_network, http://${PREFIXO}_web:80)" \
        "  WebSocket: ligado (cabeçalhos Upgrade e Connection)" \
        "Containers nas portas 80 e 443:" "$(docker ps --format '{{.Names}} ({{.Image}}) {{.Ports}}' | grep -E ':(80|443)->' || echo 'nenhum')" ;;
  esac
  if ! tem nginx; then
    confirmar "Instalar o nginx para atender o domínio?" || parar "Sem ele o domínio não chega ao jogo."
    if tem apt-get; then apt-get update -qq && apt-get install -y -qq nginx >/dev/null
    elif tem dnf; then dnf install -y -q nginx; fi
    tem nginx || parar "Não consegui instalar o nginx."
    systemctl enable --now nginx >/dev/null 2>&1
  fi
  nginx -t >/tmp/elmo-nginx.log 2>&1 || parar "O nginx deste servidor já estava com um erro de configuração. Não mexi nele:" "$(tail -3 /tmp/elmo-nginx.log)"

  # arquivo de site que já cita o domínio (o nosso, de uma vez anterior, também conta)
  SITE="$(nginx -T 2>/dev/null | awk -v d="$DOMINIO" '/^# configuration file /{f=$4; sub(/:$/,"",f)} /^[[:space:]]*server_name[[:space:]]/{for(i=2;i<=NF;i++){x=$i; sub(/;$/,"",x); if(x==d){print f; exit}}}')"
  if [ -z "$SITE" ]; then
    if [ -d /etc/nginx/sites-enabled ] && [[ "$(nginx -T 2>/dev/null)" == *sites-enabled/* ]]; then
      SITE=/etc/nginx/sites-available/elmolandia; ATALHO=/etc/nginx/sites-enabled/elmolandia
    else SITE=/etc/nginx/conf.d/elmolandia.conf; ATALHO=''; fi
    [ -e "$SITE" ] && parar "O arquivo $SITE já existe, mas não está em uso para $DOMINIO." "Olhe o que há nele antes de eu substituir."
    IPV6=''; [ -f /proc/net/if_inet6 ] && IPV6='  listen [::]:80;'
    cat >"$SITE" <<NGINX
# Elmolândia (criado por servidor/instalar.sh). O certbot acrescenta o HTTPS aqui.
server {
  listen 80;
$IPV6
  server_name $DOMINIO;

  location / {
    proxy_pass http://127.0.0.1:$PORTA;
    proxy_http_version 1.1;
    proxy_set_header Host \$host;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto \$scheme;
  }

  # multijogador: a conexão fica aberta durante a partida
  location = /ws {
    proxy_pass http://127.0.0.1:$PORTA;
    proxy_http_version 1.1;
    proxy_set_header Upgrade \$http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host \$host;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_read_timeout 1h;
    proxy_send_timeout 1h;
  }
}
NGINX
    [ -n "$ATALHO" ] && ln -s "$SITE" "$ATALHO"
    if ! nginx -t >/tmp/elmo-nginx.log 2>&1; then
      rm -f "$SITE"; [ -n "$ATALHO" ] && rm -f "$ATALHO"
      parar "O nginx recusou a configuração nova, então desfiz:" "$(tail -3 /tmp/elmo-nginx.log)"
    fi
    nginx -s reload || systemctl reload nginx
    ok "Site criado em $SITE"
  else
    ok "O nginx já tem este domínio em $SITE"
    if ! grep -qE "proxy_pass[[:space:]]+http://(127\.0\.0\.1|localhost):${PORTA}[/;]" "$SITE"; then
      parar "Só que ele não aponta para a porta $PORTA, e não mudo um arquivo que não fui eu que fiz." \
        "Em $SITE, deixe os proxy_pass de $DOMINIO como http://127.0.0.1:$PORTA" "Depois: nginx -t && nginx -s reload, e rode este script de novo."
    fi
  fi

  if ! saude "https://$DOMINIO"; then
    if ! tem certbot; then
      confirmar "Instalar o certbot (certificado HTTPS grátis da Let's Encrypt)?" || parar "Sem HTTPS o aplicativo não conecta."
      if tem apt-get; then apt-get update -qq && apt-get install -y -qq certbot python3-certbot-nginx >/dev/null
      elif tem dnf; then dnf install -y -q certbot python3-certbot-nginx; fi
      tem certbot || parar "Não consegui instalar o certbot."
    fi
    echo "      Pedindo o certificado (a Let's Encrypt só avisa sobre vencimento se você der um e-mail)."
    perguntar EMAIL "E-mail para os avisos (Enter para não informar)"
    if [ -n "$EMAIL" ]; then QUEM=(-m "$EMAIL"); else QUEM=(--register-unsafely-without-email); fi
    certbot --nginx -d "$DOMINIO" --non-interactive --agree-tos --redirect "${QUEM[@]}" 2>&1 | tail -8 | sed 's/^/        /'
    [ "${PIPESTATUS[0]}" = 0 ] || parar "Não saiu o certificado." "O mais comum: o domínio ainda não aponta para este servidor, ou a porta 80 está fechada no firewall da KingHost."
  fi
  sleep 2
  saude "https://$DOMINIO" || parar "https://$DOMINIO ainda não responde." "Confira se as portas 80 e 443 estão liberadas no firewall (painel da KingHost e, se usar, ufw)."
  soquete "https://$DOMINIO" || parar "O site abre, mas o multijogador (/ws) não passa pelo nginx." \
    "Em $SITE, dentro do bloco do domínio, falta:" "  location = /ws { proxy_pass http://127.0.0.1:$PORTA; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \"upgrade\"; proxy_set_header Host \$host; proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for; proxy_read_timeout 1h; }"
  ok "No ar com HTTPS"
fi

etapa "Pronto"
ok "Versão do servidor: $(curl -fsS -m 8 "https://$DOMINIO/api/version" 2>/dev/null | sed -E 's/.*"version":"([^"]+)".*/\1/')"
ok "Abra o aplicativo e entre com sua conta."
echo "      O servidor volta sozinho se a máquina reiniciar."
echo "      Conferir depois:  sudo bash instalar.sh --diagnostico"

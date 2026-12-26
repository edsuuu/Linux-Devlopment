#!/usr/bin/env bash
# shellcheck disable=SC2016 # quem expande as variáveis é o container
# Roda de verdade os comandos dos guias que dá para rodar sem domínio público.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
work="$(mktemp -d)"

ok() { echo "OK    $*"; }

# Imprime o bloco de comando da página que contém o texto pedido.
block() {
    python3 - "$root/site/$1.html" "$2" << 'PY'
import html, re, sys

page = open(sys.argv[1], encoding='utf-8').read()
blocks = [html.unescape(code) for code in re.findall(r'<pre><code>(.*?)</code></pre>', page, re.S)]
found = [code for code in blocks if sys.argv[2] in code]
if len(found) != 1:
    sys.exit(f'{len(found)} blocos com {sys.argv[2]!r} em {sys.argv[1]}')
print(found[0])
PY
}

check_nginx() {
    local image="$1" setup="$2"

    docker run -d --name web "$image" sleep infinity > /dev/null
    docker exec web bash -c "$setup" > /dev/null 2>&1
    docker cp "$work/certs" web:/etc/letsencrypt > /dev/null
    docker exec web nginx -v

    for conf in deploy-http deploy-https nginx nginx-http2; do
        docker cp "$work/$conf.conf" web:/etc/nginx/conf.d/guide.conf > /dev/null
        docker exec web nginx -t 2>&1 | tee "$work/check.txt"
        ok "$conf aceito por $image"
    done

    docker rm -f web > /dev/null
}

live="$work/certs/live/seudominio.com.br"
mkdir -p "$live"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=seudominio.com.br \
    -keyout "$live/privkey.pem" -out "$live/fullchain.pem" 2> /dev/null

python3 - "$root/site/deploy.html" "$work" << 'PY'
import html, re, sys

page = open(sys.argv[1], encoding='utf-8').read()
servers = [html.unescape(code) for code in re.findall(r'<pre><code>(server \{.*?)</code></pre>', page, re.S)]
for name, code in zip(('deploy-http', 'deploy-https'), servers, strict=True):
    open(f'{sys.argv[2]}/{name}.conf', 'w', encoding='utf-8').write(code)
PY
block nginx 'proxy_pass' > "$work/nginx.conf"
cp "$work/nginx.conf" "$work/nginx-http2.conf"

ubuntu='apt-get update && apt-get install -y nginx'
check_default_site() {
    docker run -d --name web ubuntu:24.04 sleep infinity > /dev/null
    docker exec web bash -c "$ubuntu" > /dev/null 2>&1
    docker cp "$work/certs" web:/etc/letsencrypt > /dev/null
    docker cp "$work/nginx.conf" web:/etc/nginx/sites-available/seudominio > /dev/null

    block nginx 'ln -sfn' | sed 's/sudo //; /systemctl/d' > "$work/enable.sh"
    docker exec -i web bash -e < "$work/enable.sh" > "$work/check.txt" 2>&1 || true
    grep 'duplicate default server' "$work/check.txt"
    ok "com o site de exemplo o Nginx recusa, como a página diz"

    block nginx 'sites-enabled/default' | sed 's/sudo //' | docker exec -i web bash -e
    docker exec -i web bash -e < "$work/enable.sh"
    ok "sem o site de exemplo os comandos da página passam"
    docker rm -f web > /dev/null
}

check_default_site
check_nginx ubuntu:24.04 "$ubuntu && rm /etc/nginx/sites-enabled/default"

python3 - "$work/nginx-http2.conf" "$(block nginx 'http2 on;')" << 'PY'
import sys

path, new = sys.argv[1:]
old = '  listen 443 ssl http2;\n  listen [::]:443 ssl http2;\n'
code = open(path, encoding='utf-8').read()
assert code.count(old) == 1
open(path, 'w', encoding='utf-8').write(code.replace(old, new + '\n'))
PY
check_nginx nginx:stable 'rm /etc/nginx/conf.d/default.conf'
if grep -q 'deprecated' "$work/check.txt"; then exit 1; fi
ok "http2 on; não dá aviso no Nginx novo"

compose() { docker compose -f "$root/docs/docker-compose.yml" "$@"; }

if compose up -d > "$work/compose.txt" 2>&1; then
    echo "PENDENTE  o MinIO voltou a subir: atualize o aviso da página"
else
    tail -n 2 "$work/compose.txt"
    ok "sem os nomes dos serviços o compose para com erro, como a página diz"
fi

eval "$(block docker 'up -d mysql mailpit' | sed "s|&& curl .* && sudo docker|\&\& cp '$root/docs/docker-compose.yml' . \&\& docker|")"
until docker exec mysql_container sh -c 'mysqladmin -h127.0.0.1 -uroot -p"$MYSQL_ROOT_PASSWORD" ping' > /dev/null 2>&1; do sleep 2; done
curl -fsS -o /dev/null --retry 5 --retry-connrefused http://localhost:8025
ok "MySQL e Mailpit no ar"

cd "$work"
docker exec mysql_container mysql -uroot -proot -e "$(block docker 'create database' | sed 's/nome;/nomeDoBanco;/')" 2> /dev/null
printf "create table item (name varchar(20));\ninsert into item values ('ação');\n" > dump.sql
{ block docker 'exec mysql '; block docker 'exec mysqldump'; } > dumps.sh
sed 's/ --default-character-set=utf8mb4//' dumps.sh > no-charset.sh
cp dump.sql source.sql
bash -e no-charset.sh
grep -a 'INSERT INTO' dump.sql
docker exec mysql_container mysql -uroot -proot -e 'drop table nomeDoBanco.item'
cp source.sql dump.sql
bash -e dumps.sh
grep 'ação' dump.sql
if grep -q $'\r' dump.sql; then exit 1; fi
bash -e dumps.sh
grep -q 'ação' dump.sql
ok "importar e exportar no MySQL, duas vezes, sem quebra de linha de terminal"

docker run -d --name postgres_container -e POSTGRES_PASSWORD=root -e POSTGRES_DB=nomeDoBanco postgres:17 > /dev/null
until docker exec postgres_container psql -h 127.0.0.1 -U postgres -d nomeDoBanco -c 'select 1' > /dev/null 2>&1; do sleep 2; done
printf "create table item (name text);\ninsert into item values ('ação');\n" > dump.sql
{ block docker 'psql -U postgres -d'; block docker 'pg_dump'; } > dumps.sh
bash -e dumps.sh > /dev/null
grep -q "ação" dump.sql
if grep -q $'\r' dump.sql; then exit 1; fi
ok "importar e exportar no Postgres"

docker run -d --name shell ubuntu:24.04 sleep infinity > /dev/null
docker exec shell bash -c 'apt-get update && apt-get install -y zsh git curl' > /dev/null 2>&1
docker exec shell bash -c 'echo "retry = 5" > ~/.curlrc'
block zsh 'ohmyzsh/master' | docker exec -i shell bash > /dev/null
block zsh 'zsh-users/zsh-autosuggestions' | docker exec -i shell zsh
block zsh "s/^plugins=" | sed '/exec zsh/d' | docker exec -i shell bash -e
test "$(docker exec shell zsh -ic 'echo $ZSH_THEME ${plugins[@]}' 2> /dev/null)" = 'duellj git zsh-autosuggestions zsh-syntax-highlighting'
block zsh 'spaceship-prompt.git' | sed '/exec zsh/d' | docker exec -i shell bash -e
test "$(docker exec shell zsh -ic 'echo $ZSH_THEME' 2> /dev/null)" = 'spaceship'
ok "guia do ZSH: Oh My Zsh, plugins, duellj e Spaceship"

rm -rf "$work"

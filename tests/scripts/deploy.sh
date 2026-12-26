#!/usr/bin/env bash
# Roda dentro do container, numa sessão de login: "clean" como dev, "existing" como root.
# Uso: deploy.sh clean|existing <versão do Node: 24|26> <pasta das transcrições>
# As aspas simples são de propósito: quem expande é o shell de cada conferência.
# shellcheck disable=SC2016
set -uo pipefail

SCENARIO="$1"
NODE_VERSION="$2"
OUTPUT_DIR="$3"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$(cd "$HERE/../../scripts/deploy" && pwd)"
SETUP="$SCRIPTS/setup.sh"
PROJECTS="/var/www/projects"
TRANSCRIPT=""
FAILURES=0

NODE_STEPS=('› Node 24=>\r')
if [ "$NODE_VERSION" = "26" ]; then
    NODE_STEPS=('› Node 24=>\x1b[A' '› Node 26=>\r')
fi
FULL_STEPS=('› Instalacao completa=>\r' "${NODE_STEPS[@]}")
REPEAT_STEPS=('› Instalacao completa=>\r' '› Manter a versao atual=>\r')
PROJECT_STEPS=('› Instalacao completa=>\x1b[B' '› Apenas o projeto=>\r')

check() {
    local name="$1"
    shift
    if "$@" > /dev/null 2>&1; then
        echo "OK     $name"
    else
        echo "FALHA  $name"
        FAILURES=$((FAILURES + 1))
    fi
}

as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    else
        sudo "$@"
    fi
}

# Uso: run_setup <código esperado> <transcrição> <projeto> <repositório> <branch> <domínio> <passos dos menus...>
run_setup() {
    local expected_code="$1"
    TRANSCRIPT="$OUTPUT_DIR/$2.log"
    local answers=(
        "Nome do projeto: =>$3\r"
        "URL SSH do repositorio: =>$4\r"
        "Branch [main]: =>$5\r"
        "nao configurar o nginx): =>$6\r"
    )
    shift 6
    python3 "$HERE/drive.py" "$TRANSCRIPT" "$SETUP" "$@" "${answers[@]}"
    local code=$?
    check "script sai com $expected_code (saiu com $code)" test "$code" -eq "$expected_code"
}

check_clean_transcript() {
    grep -nE '\[ERRO\]|: not found|command not found' "$TRANSCRIPT"
    check "transcrição sem erro" test $? -eq 1
}

check_machine() {
    check "PHP" php -v
    check "Composer" composer --version --no-interaction
    check "Node $NODE_VERSION" bash -c "node -v | grep -q '^v$NODE_VERSION\.'"
    check "git, que o script de deploy usa" git --version
    check "pnpm habilitado" bash -c 'command -v pnpm'
    check "php-fpm no ar" bash -c 'systemctl is-active "php*-fpm.service"'
    check "config do Nginx válida" as_root nginx -t
}

check_project() {
    check "estrutura de $1" test -d "$PROJECTS/$1/shared/storage/framework/views"
    check "script de deploy de $1" test -x "$HOME/scripts/deploy-$1.sh"
}

# Laravel novo num repositório local. O banco fica em shared/storage, como o aviso do script de deploy manda.
create_repository() {
    {
        composer create-project laravel/laravel "$HOME/demo.git" --no-interaction --prefer-dist \
            && cd "$HOME/demo.git" \
            && echo "DB_DATABASE=$PROJECTS/demo/shared/storage/app/database.sqlite" >> .env.example \
            && npm install \
            && git init --initial-branch main \
            && git config user.name ci \
            && git config user.email ci@example.test \
            && git add --all \
            && git commit --quiet --message exemplo
    } > "$OUTPUT_DIR/repository.log" 2>&1
    check "repositório de exemplo com lockfile" git -C "$HOME/demo.git" cat-file -e main:package-lock.json
    cd "$HOME" || exit 1
}

# O umask é o de um servidor comum: com ele o php-fpm só escreve se o script de deploy cuidar disso.
# Uso: deploy <código esperado> <nome do log>
deploy() {
    umask 022
    "$HOME/scripts/deploy-demo.sh" > "$OUTPUT_DIR/$2.log" 2>&1
    local code=$?
    check "$2 sai com $1 (saiu com $code)" test "$code" -eq "$1"
    if [ "$code" -ne "$1" ]; then
        tail -n 30 "$OUTPUT_DIR/$2.log"
    fi
}

check_site() {
    local status
    status="$(curl -sS -o "$OUTPUT_DIR/site.html" -w '%{http_code}' -H 'Host: demo.test' http://127.0.0.1/)"
    check "site responde 200 (respondeu $status)" test "$status" = 200
}

check_storage() {
    local files blocked=0 file
    mapfile -t files < <(as_root find "$PROJECTS/demo/shared/storage" -type f)
    for file in "${files[@]}"; do
        if ! as_root runuser -u www-data -- test -w "$file"; then
            echo "sem escrita para www-data: $(as_root stat -c '%A %U:%G %n' "$file")"
            blocked=$((blocked + 1))
        fi
    done
    check "www-data escreve em todos os ${#files[@]} arquivos de shared/storage" \
        test "${#files[@]}" -gt 0 -a "$blocked" -eq 0
}

current_release() {
    readlink "$PROJECTS/demo/current"
}

list_releases() {
    ls "$PROJECTS/demo/releases"
}

# Tudo que o setup.sh pode criar fora do apt.
list_created() {
    as_root find /var/www /etc/nginx/sites-available /etc/nginx/sites-enabled "$HOME/scripts" -maxdepth 3
}

if [ "$SCENARIO" = "existing" ]; then
    echo "== servidor só com root, sem sudo, e com Apache no ar"
    export DEBIAN_FRONTEND=noninteractive
    { apt-get install -y -qq apache2 nodejs npm && SUDO_FORCE_REMOVE=yes apt-get purge -y -qq sudo; } > /dev/null 2>&1
    check "Apache no ar antes" systemctl is-active apache2
    check "Node 18 do Ubuntu antes" bash -c '/usr/bin/node -v | grep "^v18\." && test -x /usr/bin/npm'
    check "sudo não existe" bash -c '! command -v sudo'
    echo '# do dono' >> /etc/apache2/apache2.conf
    find /etc/apache2 -type f -exec sha256sum {} + > /tmp/apache-before

    run_setup 0 existing demo "$HOME/demo.git" '' demo.test "${FULL_STEPS[@]}"
    check_clean_transcript
    check_machine
    check_project demo
    check "Apache continua instalado" dpkg -s apache2
    check "Apache continua no ar" systemctl is-active apache2
    check "config do Apache não mudou" sha256sum --check --status /tmp/apache-before
    check "o script explica por que não mantém o Node 18" grep -q 'o Node 18\..* e anterior ao 22' "$TRANSCRIPT"
    check "não oferece manter o Node 18" bash -c '! grep "Manter a versao atual" "$1"' _ "$TRANSCRIPT"
    check "o script avisa do Apache" grep -q 'Apache ja estava nesta maquina' "$TRANSCRIPT"

    echo "== de novo, com tudo já instalado"
    run_setup 1 existing-repeat demo "$HOME/demo.git" '' demo.test "${REPEAT_STEPS[@]}"
    check "diz que o projeto já existe" grep -q "projeto 'demo' ja existe" "$TRANSCRIPT"
    check "Apache continua no ar" systemctl is-active apache2

    echo "== seguindo o aviso: Nginx no lugar do Apache, e deploy sem sudo"
    systemctl disable --now apache2 > /dev/null 2>&1
    systemctl restart nginx
    create_repository
    deploy 0 deploy-1
    check_site
    check_storage

    echo "== $FAILURES falha(s)"
    exit $((FAILURES > 0))
fi

echo "== instalação completa, Node $NODE_VERSION"
run_setup 0 full demo "$HOME/demo.git" '' demo.test "${FULL_STEPS[@]}"
check_clean_transcript
check_machine
check "Nginx no ar" systemctl is-active nginx
check_project demo
check "site de demo habilitado" test -e /etc/nginx/sites-enabled/demo

echo "== quatro deploys seguidos"
create_repository
deploy 0 deploy-1
FIRST_RELEASE="$(current_release)"
check_site
deploy 0 deploy-2
check "current mudou de release" test "$(current_release)" != "$FIRST_RELEASE"
check "current aponta para a mais nova" test "$(current_release)" = "$PROJECTS/demo/releases/$(list_releases | tail -n 1)"
check_site
deploy 0 deploy-3
deploy 0 deploy-4
check "sobram 3 releases" test "$(list_releases | wc -l)" -eq 3
check_site

echo "== deploy com migration quebrada"
CURRENT_BEFORE="$(current_release)"
RELEASES_BEFORE="$(list_releases)"
echo '<?php throw new RuntimeException("migration quebrada");' > "$HOME/demo.git/database/migrations/9999_01_01_000000_broken.php"
git -C "$HOME/demo.git" add --all
git -C "$HOME/demo.git" commit --quiet --message quebra
deploy 1 deploy-broken
check "falhou na migration" grep -q 'migration quebrada' "$OUTPUT_DIR/deploy-broken.log"
check "current não mudou" test "$(current_release)" = "$CURRENT_BEFORE"
check "a pasta da release que falhou sumiu e as boas ficaram" test "$(list_releases)" = "$RELEASES_BEFORE"
check_site
check "o erro foi para o laravel.log" test -s "$PROJECTS/demo/shared/storage/logs/laravel.log"
check_storage

echo "== deploy volta a funcionar depois do conserto"
git -C "$HOME/demo.git" revert --no-edit HEAD > /dev/null
deploy 0 deploy-fixed
check "sobram 3 releases" test "$(list_releases | wc -l)" -eq 3
check_site

echo "== instalação completa de novo, com o mesmo nome"
FILES_BEFORE="$(sha256sum /etc/nginx/sites-available/demo "$HOME/scripts/deploy-demo.sh")"
run_setup 1 repeat demo "$HOME/demo.git" '' demo.test "${REPEAT_STEPS[@]}"
check "diz que o projeto já existe" grep -q "projeto 'demo' ja existe" "$TRANSCRIPT"
check "manter a versão não mexe no Node" bash -c '! grep "instalando Node" "$1"' _ "$TRANSCRIPT"
check "config do Nginx e script de deploy não mudaram" \
    test "$FILES_BEFORE" = "$(sha256sum /etc/nginx/sites-available/demo "$HOME/scripts/deploy-demo.sh")"
check_machine
check_site

# Copiado para uma pasta sem o template, como em "bash <(curl ...)": ele é baixado.
echo "== apenas o projeto, dois domínios, template baixado"
mkdir "$HOME/alone" "$HOME/temporary"
cp "$SETUP" "$HOME/alone/setup.sh"
SETUP="$HOME/alone/setup.sh" TMPDIR="$HOME/temporary" BASE_URL="file://$SCRIPTS" \
    run_setup 0 project-only demo2 git@github.com:exemplo/demo2.git 'fix/#12' 'demo2.test www.demo2.test' "${PROJECT_STEPS[@]}"
check_clean_transcript
check_project demo2
check "template baixado" grep -q 'baixando deploy.template.sh' "$TRANSCRIPT"
check "nenhum temporário sobra" test -z "$(ls -A "$HOME/temporary")"
check "site de demo2 habilitado" test -e /etc/nginx/sites-enabled/demo2
check "branch no script de deploy" grep -qxF 'BRANCH="fix/#12"' "$HOME/scripts/deploy-demo2.sh"

echo "== respostas inválidas não criam nada"
CREATED_BEFORE="$(list_created)"
run_setup 1 invalid-project '../x' "$HOME/demo.git" '' '' "${PROJECT_STEPS[@]}"
check "erro claro" grep -q 'nome de projeto invalido' "$TRANSCRIPT"
run_setup 1 invalid-repository demo5 'git@host:a|b.git' '' '' "${PROJECT_STEPS[@]}"
check "erro claro" grep -q 'URL de repositorio invalida' "$TRANSCRIPT"
run_setup 1 invalid-branch demo5 "$HOME/demo.git" 'a&b' '' "${PROJECT_STEPS[@]}"
check "erro claro" grep -q 'nome de branch invalido' "$TRANSCRIPT"
run_setup 1 invalid-domain demo5 "$HOME/demo.git" '' 'http://demo.test/' "${PROJECT_STEPS[@]}"
check "erro claro" grep -q 'dominio invalido' "$TRANSCRIPT"
check "nenhum arquivo ou pasta novos" test "$CREATED_BEFORE" = "$(list_created)"
check "nada em /var/www/x" test ! -e /var/www/x

echo "== nome igual ao de um site do Nginx feito à mão"
echo 'server { listen 8081; root /var/www/html; }' | as_root tee /etc/nginx/sites-available/loja > /dev/null
as_root ln -s /nao-existe /etc/nginx/sites-enabled/loja2
SITE_BEFORE="$(sha256sum /etc/nginx/sites-available/loja)"
CREATED_BEFORE="$(list_created)"
run_setup 1 site-available loja "$HOME/demo.git" '' loja.test "${PROJECT_STEPS[@]}"
check "diz qual é o arquivo" grep -q 'ja tem um site em /etc/nginx/sites-available/loja' "$TRANSCRIPT"
run_setup 1 site-enabled loja2 "$HOME/demo.git" '' loja2.test "${PROJECT_STEPS[@]}"
check "diz qual é o arquivo" grep -q 'ja tem um site em /etc/nginx/sites-enabled/loja2' "$TRANSCRIPT"
check "nenhum arquivo ou pasta novos" test "$CREATED_BEFORE" = "$(list_created)"
as_root rm /etc/nginx/sites-enabled/loja2
run_setup 0 site-no-domain loja "$HOME/demo.git" '' '' "${PROJECT_STEPS[@]}"
check_project loja
check "o site feito à mão não mudou" test "$SITE_BEFORE" = "$(sha256sum /etc/nginx/sites-available/loja)"
check "o site feito à mão não foi habilitado" test ! -e /etc/nginx/sites-enabled/loja

# Nome maior que o server_names_hash_bucket_size padrão: o nginx -t recusa.
echo "== config que o Nginx recusa"
run_setup 0 rejected-config demo3 "$HOME/demo.git" '' "$(printf 'a%.0s' {1..70}).test" "${PROJECT_STEPS[@]}"
check "o script mostra o erro do Nginx" grep -q 'server_names_hash' "$TRANSCRIPT"
check "site de demo3 fica desabilitado" test ! -L /etc/nginx/sites-enabled/demo3
check "o arquivo fica para revisão" test -f /etc/nginx/sites-available/demo3
check "config do Nginx continua válida" as_root nginx -t
check_project demo3

echo "== Nginx sem sites-available"
as_root mv /etc/nginx/sites-available /etc/nginx/sites-elsewhere
run_setup 0 no-sites-available demo4 "$HOME/demo.git" '' demo4.test "${PROJECT_STEPS[@]}"
check "o script avisa" grep -q 'nao usa sites-available' "$TRANSCRIPT"
check_project demo4
as_root mv /etc/nginx/sites-elsewhere /etc/nginx/sites-available

echo "== $FAILURES falha(s)"
exit $((FAILURES > 0))

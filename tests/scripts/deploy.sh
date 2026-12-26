#!/usr/bin/env bash
# Roda dentro do container, como o usuário dev, numa sessão de login.
# Uso: deploy.sh <versão do Node: 24|26> <pasta das transcrições>
set -uo pipefail

NODE_VERSION="$1"
OUTPUT_DIR="$2"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETUP="$HERE/../../scripts/deploy/setup.sh"
FAILURES=0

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

run_setup() {
    local transcript="$OUTPUT_DIR/$1.log"
    shift
    python3 "$HERE/drive.py" "$transcript" "$SETUP" "$@"
    local code=$?
    check "script sai com 0 (saiu com $code)" test "$code" -eq 0
    grep -nE '\[ERRO\]|: not found|command not found' "$transcript"
    check "transcrição sem erro" test $? -eq 1
}

check_project() {
    check "estrutura de $1" test -d "/var/www/projects/$1/shared/storage/framework/views"
    check "script de deploy de $1" test -x "$HOME/scripts/deploy-$1.sh"
    check "site de $1 habilitado" test -e "/etc/nginx/sites-enabled/$1"
}

NODE_STEPS=('› Node 24=>\r')
if [ "$NODE_VERSION" = "26" ]; then
    NODE_STEPS=('› Node 24=>\x1b[A' '› Node 26=>\r')
fi

# Defeito S10 do plano: o setup.sh usa ssh-keygen sem instalar. Sem isto nada depois dele é exercitado.
# Sai daqui quando o script for corrigido.
check "cliente SSH já na máquina" command -v ssh-keygen
sudo apt-get install -y -qq openssh-client > /dev/null 2>&1

echo "== instalação completa, Node $NODE_VERSION"
run_setup full \
    '› Instalacao completa=>\r' \
    "${NODE_STEPS[@]}" \
    'Nome do projeto: =>demo\r' \
    'URL SSH do repositorio: =>/home/dev/demo.git\r' \
    'Branch [main]: =>\r' \
    'nao configurar o nginx): =>demo.test\r'
check "PHP" php -v
check "Composer" composer --version
check "Node $NODE_VERSION" bash -c "node -v | grep -q '^v$NODE_VERSION\.'"
check "git, que o script de deploy usa" git --version
check "pnpm habilitado" bash -c 'command -v pnpm'
check "php-fpm no ar" bash -c 'systemctl is-active "php*-fpm.service"'
check "Nginx no ar" systemctl is-active nginx
check "config do Nginx válida" sudo nginx -t
check_project demo

echo "== apenas o projeto"
run_setup project-only \
    '› Instalacao completa=>\x1b[B' \
    '› Apenas o projeto=>\r' \
    'Nome do projeto: =>demo2\r' \
    'URL SSH do repositorio: =>/home/dev/demo2.git\r' \
    'Branch [main]: =>\r' \
    'nao configurar o nginx): =>demo2.test\r'
check_project demo2

echo "== $FAILURES falha(s)"
exit $((FAILURES > 0))

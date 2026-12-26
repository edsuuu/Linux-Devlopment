#!/usr/bin/env bash
# Roda dentro do container, como o usuário dev, numa sessão de login.
# Uso: dev.sh full|no-zsh <pasta das transcrições>
# As aspas simples são de propósito: quem expande é o shell de cada conferência, e "~" é só rótulo.
# shellcheck disable=SC2016,SC2088
set -uo pipefail

SCENARIO="$1"
OUTPUT_DIR="$2"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETUP="$HERE/../../scripts/dev-machine-setup/setup.sh"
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
    grep -nE '\[ERROR\]|Falha|Atenção manual|: not found|command not found' "$transcript"
    check "transcrição sem erro" test $? -eq 1
}

check_docker() {
    # O script esconde o motivo quando um container não sobe; aqui ele aparece.
    sudo docker compose -f ~/database/docker-compose.yml up -d 2>&1 | grep -i error
    check "os três containers no ar" bash -c \
        'test "$(sudo docker compose -f ~/database/docker-compose.yml ps --services --status running | wc -l)" -eq 3'
}

check_machine() {
    check "PHP 8.4" bash -c 'php -v | grep -q "^PHP 8\.4"'
    check "Composer" composer --version
    check "Laravel Installer no terminal" zsh -ic 'laravel --version'
    check "Node 24 no terminal" zsh -ic 'node -v | grep -q "^v24\."'
    check "Nginx" sudo nginx -v
    check "ZSH é o shell padrão" bash -c 'getent passwd dev | grep -q "/zsh$"'
    check "~/projects resolve" test -e "$HOME/projects"
    check "~/configs resolve" test -e "$HOME/configs"
    check_docker
}

fingerprint() {
    sha256sum ~/.zshrc ~/.bashrc ~/.ssh/config ~/.ssh/id_ed25519.pub /etc/apt/sources.list.d/*
}

if [ "$SCENARIO" = "no-zsh" ]; then
    echo "== ZSH não, sem servidor web, sem PHP"
    run_setup no-zsh \
        '› Sim=>\x1b[B' '› Não=>\r' \
        '› Nginx=>\x1b[B' '› Apache=>\x1b[B' '› Nenhum=>\r' \
        '› PHP 8.5=>\x1b[B' '› PHP 8.4=>\x1b[B' '› PHP 8.3=>\x1b[B' '› Pular=>\r' \
        '› Node 25=>\x1b[B' '› Node 24=>\r' \
        'E-mail: =>\r'
    check "ZSH não foi instalado" bash -c '! command -v zsh'
    check_docker
    echo "== $FAILURES falha(s)"
    exit $((FAILURES > 0))
fi

echo "== primeira execução"
run_setup full-1 \
    '› Sim=>\r' \
    '› Nginx=>\r' \
    '› PHP 8.5=>\x1b[B' '› PHP 8.4=>\r' \
    '› Node 25=>\x1b[B' '› Node 24=>\r' \
    'E-mail: =>ci@example.test\r' \
    'Entrando no ZSH=>exit 0\r'
check_machine
BEFORE="$(fingerprint)"

echo "== segunda execução"
PHP_STEPS=('› PHP 8.5=>\x1b[B' '› PHP 8.4=>\r')
if command -v php > /dev/null; then
    PHP_STEPS=('› Manter versão atual=>\r')
fi
run_setup full-2 \
    '› Sim=>\r' \
    '› Nginx=>\r' \
    "${PHP_STEPS[@]}" \
    '› Node 25=>\x1b[B' '› Node 24=>\r' \
    'Entrando no ZSH=>exit 0\r'
check_machine
check "segunda execução não muda os arquivos de configuração" test "$BEFORE" = "$(fingerprint)"

echo "== $FAILURES falha(s)"
exit $((FAILURES > 0))

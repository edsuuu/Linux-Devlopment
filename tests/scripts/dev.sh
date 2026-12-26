#!/usr/bin/env bash
# Roda dentro do container, como o usuário dev, numa sessão de login.
# Uso: dev.sh full|no-zsh|zsh-retry <pasta das transcrições>
# As aspas simples são de propósito: quem expande é o shell de cada conferência, e "~" é só rótulo.
# shellcheck disable=SC2016,SC2088
set -uo pipefail

SCENARIO="$1"
OUTPUT_DIR="$2"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SETUP="$ROOT/scripts/dev-machine-setup/setup.sh"
TRANSCRIPT=""
FAILURES=0

export COMPOSE_URL="file://$ROOT/docs/docker-compose.yml"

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
    local expected_code="$1"
    TRANSCRIPT="$OUTPUT_DIR/$2.log"
    shift 2
    python3 "$HERE/drive.py" "$TRANSCRIPT" "$SETUP" "$@"
    local code=$?
    check "script sai com $expected_code (saiu com $code)" test "$code" -eq "$expected_code"
}

check_clean_transcript() {
    grep -nE '\[ERROR\]|Falha:|Atenção manual|: not found|command not found' "$TRANSCRIPT"
    check "transcrição sem erro" test $? -eq 1
}

check_docker() {
    local running
    running="$(sudo docker compose -f ~/database/docker-compose.yml ps --services --status running)"
    check "MySQL no ar" grep -qx mysql <<< "$running"
    check "Mailpit no ar" grep -qx mailpit <<< "$running"

    if grep -qx minio <<< "$running"; then
        echo "OK     MinIO no ar"
        return
    fi
    # Defeito C2: a imagem saiu do Docker Hub e a troca é escolha do dono.
    echo "PENDENTE  MinIO fora do ar"
    sudo docker compose -f ~/database/docker-compose.yml up -d minio 2>&1 | tail -n 1
    check "o script avisa que só o MinIO não subiu" grep -q 'estes containers não subiram: minio$' "$TRANSCRIPT"
}

check_machine() {
    check "PHP 8.4" bash -c 'php -v | grep "^PHP 8\.4"'
    check "Composer" composer --version
    check "Laravel Installer no terminal" zsh -ic 'laravel --version'
    check "Node $1 no terminal" zsh -ic "node -v | grep '^v$1\.'"
    check "Nginx" sudo nginx -v
    check "Apache não veio junto com o PHP" bash -c '! dpkg -s apache2'
    check "ZSH é o shell padrão" bash -c 'getent passwd dev | grep "/zsh$"'
    check "~/projects é link que resolve" test -L "$HOME/projects" -a -e "$HOME/projects"
    check "~/configs é link que resolve" test -L "$HOME/configs" -a -e "$HOME/configs"
    check_docker
}

check_notices() {
    check "avisos sobre o tema: $1" test "$(grep -c 'O tema do ~/.zshrc ficou como estava' "$TRANSCRIPT")" -eq "$1"
    check "avisos sobre os plugins: $2" test "$(grep -c 'Os plugins do ~/.zshrc ficaram como estavam' "$TRANSCRIPT")" -eq "$2"
}

fingerprint() {
    sha256sum ~/.zshrc ~/.bashrc ~/.ssh/config ~/.ssh/id_ed25519.pub /etc/apt/sources.list.d/*
}

if [ "$SCENARIO" = "no-zsh" ]; then
    MENU_STEPS=(
        '› Sim=>\x1b[B' '› Não=>\r'
        '› Nginx=>\x1b[B' '› Apache=>\x1b[B' '› Nenhum=>\r'
        '› PHP 8.5=>\x1b[B' '› PHP 8.4=>\x1b[B' '› PHP 8.3=>\x1b[B' '› Pular=>\r'
        '› Node 26=>\r'
    )

    echo "== ZSH não, sem servidor web, sem PHP"
    run_setup 0 no-zsh "${MENU_STEPS[@]}" 'E-mail: =>\r'
    check_clean_transcript
    check "ZSH não foi instalado" bash -c '! command -v zsh'
    check "Node 26 no terminal" bash -ic 'node -v | grep "^v26\."'
    check_docker

    MENU_STEPS[-1]='› Manter versão atual (26)=>\r'
    echo "== um passo que falha não vira sucesso"
    rm ~/database/docker-compose.yml
    COMPOSE_URL="file:///nao-existe.yml" run_setup 1 broken "${MENU_STEPS[@]}" 'E-mail: =>\r'
    check "o módulo é retentado" grep -q 'Retentando: docker' "$TRANSCRIPT"
    check "o módulo aparece como falho no final" grep -q 'Atenção manual necessária: docker$' "$TRANSCRIPT"
    check "sem sucesso falso" bash -c '! grep -E "Docker pronto|Containers no ar" "$1"' _ "$TRANSCRIPT"

    echo "== sem terminal"
    check "sai com erro claro" bash -c \
        '! setsid --wait bash "$1" < /dev/null > /tmp/no-tty.log 2>&1 && grep "precisa de um terminal" /tmp/no-tty.log' _ "$SETUP"

    # Por último: o apt interrompido pode terminar em segundo plano.
    echo "== Ctrl+C no meio de um passo"
    run_setup 130 interrupted "${MENU_STEPS[@]}" 'Instalando pacotes básicos...=>\x03'
    check "não segue para o próximo módulo" bash -c '! grep "Configurando NVM" "$1"' _ "$TRANSCRIPT"

    echo "== $FAILURES falha(s)"
    exit $((FAILURES > 0))
fi

if [ "$SCENARIO" = "zsh-retry" ]; then
    # O primeiro download do Oh My Zsh falha, como num 503 do GitHub.
    sudo tee /usr/local/bin/curl > /dev/null << 'EOF'
#!/bin/bash
if [[ "$*" == *ohmyzsh* ]] && mkdir /tmp/ohmyzsh-falhou 2> /dev/null; then
    echo 'curl: (22) The requested URL returned error: 503' >&2
    exit 22
fi
exec /usr/bin/curl "$@"
EOF
    sudo chmod +x /usr/local/bin/curl

    echo "== ZSH só instala na segunda tentativa"
    run_setup 0 zsh-retry \
        '› Sim=>\r' \
        '› Nginx=>\x1b[B' '› Apache=>\x1b[B' '› Nenhum=>\r' \
        '› PHP 8.5=>\x1b[B' '› PHP 8.4=>\r' \
        '› Node 26=>\x1b[B' '› Node 24=>\r' \
        'E-mail: =>\r' \
        'Entrando no ZSH=>exit 0\r'
    check "o ZSH passa na segunda tentativa" grep -q "Módulo 'zsh' concluído na segunda tentativa" "$TRANSCRIPT"
    check "Node 24 no terminal" zsh -ic 'node -v | grep "^v24\."'
    check "Laravel Installer no terminal" zsh -ic 'laravel --version'
    for rc in ~/.zshrc ~/.bashrc; do
        check "NVM e Composer uma vez só em $rc" test \
            "$(grep -c 'export NVM_DIR' "$rc") $(grep -c 'composer/vendor/bin' "$rc")" = '1 1'
    done

    echo "== $FAILURES falha(s)"
    exit $((FAILURES > 0))
fi

echo "== primeira execução"
run_setup 0 full-1 \
    '› Sim=>\r' \
    '› Nginx=>\r' \
    '› PHP 8.5=>\x1b[B' '› PHP 8.4=>\r' \
    '› Node 26=>\x1b[B' '› Node 24=>\r' \
    'E-mail: =>ci@example.test\r' \
    'Entrando no ZSH=>exit 0\r'
check_clean_transcript
check_machine 24
check "tema e plugins do script no .zshrc" test 2 -eq \
    "$(grep -cxE 'ZSH_THEME="duellj"|plugins=\(git zsh-autosuggestions zsh-syntax-highlighting\)' ~/.zshrc)"
check_notices 0 0

# Estado que a segunda execução tem que respeitar (.zshrc personalizado, que é um link, e dono dos projetos) e consertar (link antigo).
sed -i -e 's/^ZSH_THEME=.*/ZSH_THEME="agnoster"/' -e 's/^plugins=.*/plugins=(\n  git\n  docker\n)/' ~/.zshrc
mv ~/.zshrc ~/zshrc-pessoal
ln -s ~/zshrc-pessoal ~/.zshrc
BEFORE="$(fingerprint)"
sudo install -d -g www-data /var/www/projects/demo
ln -sfn /etc/nginx/sites-available ~/configs
# Versão anterior ao mínimo do script: não pode ser mantida.
zsh -ic 'nvm install 20 && nvm alias default 20' > /dev/null 2>&1

REPEAT_STEPS=(
    '› Sim=>\r'
    '› Nginx=>\r'
    '› Manter versão atual (8.4)=>\r'
    '› Manter versão atual (24)=>\r'
)

echo "== segunda execução, com o Node 20 como padrão"
run_setup 0 full-2 "${REPEAT_STEPS[@]:0:3}" \
    '› Node 26=>\x1b[B' '› Node 24=>\r' \
    'Entrando no ZSH=>exit 0\r'
check_clean_transcript
check "o script explica por que não mantém o Node 20" grep -q 'O Node.js 20\..* é anterior ao 22' "$TRANSCRIPT"
check "não oferece manter o Node 20" bash -c '! grep "Manter versão atual (20)" "$1"' _ "$TRANSCRIPT"
check_machine 24
check "segunda execução não muda os arquivos de configuração" test "$BEFORE" = "$(fingerprint)"
check "tema da pessoa continua" grep -qxF 'ZSH_THEME="agnoster"' ~/.zshrc
check "o .zshrc continua sendo um link" test -L ~/.zshrc
check "o .zshrc não tem erro de sintaxe" zsh -n ~/.zshrc
check_notices 1 1
check "segunda execução não muda o dono dos projetos" test "$(stat -c %G /var/www/projects/demo)" = www-data

# O módulo do ZSH já terminou quando o do Node começa: o Ctrl+C poupa o resto da execução.
echo "== só o tema é da pessoa"
printf '%s\n' 'ZSH_THEME="agnoster"' 'plugins=(git)' > ~/.zshrc
run_setup 130 only-theme "${REPEAT_STEPS[@]}" 'Configurando NVM=>\x03'
check "tema da pessoa continua" grep -qxF 'ZSH_THEME="agnoster"' ~/.zshrc
check "plugins do script entram" grep -qxF 'plugins=(git zsh-autosuggestions zsh-syntax-highlighting)' ~/.zshrc
check_notices 1 0

# O PHP de mentira só responde à pergunta da versão: o Ctrl+C vem antes do módulo do PHP.
echo "== só os plugins são da pessoa, com PHP anterior ao mínimo"
printf '#!/bin/sh\necho 8.2\n' | sudo tee /usr/local/bin/php > /dev/null
sudo chmod +x /usr/local/bin/php
printf '%s\n' 'ZSH_THEME="robbyrussell"' 'plugins=(git docker)' > ~/.zshrc
run_setup 130 only-plugins "${REPEAT_STEPS[@]:0:2}" '› PHP 8.5=>\r' "${REPEAT_STEPS[3]}" 'Configurando NVM=>\x03'
sudo rm /usr/local/bin/php
check "o script explica por que não mantém o PHP 8.2" grep -q 'O PHP 8.2 .* é anterior ao 8.3' "$TRANSCRIPT"
check "não oferece manter o PHP 8.2" bash -c '! grep "Manter versão atual (8.2)" "$1"' _ "$TRANSCRIPT"
check "tema do script entra" grep -qxF 'ZSH_THEME="duellj"' ~/.zshrc
check "plugins da pessoa continuam" grep -qxF 'plugins=(git docker)' ~/.zshrc
check_notices 0 1

echo "== $FAILURES falha(s)"
exit $((FAILURES > 0))

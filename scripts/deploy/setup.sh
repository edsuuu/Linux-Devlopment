#!/usr/bin/env bash
set -euo pipefail

# No Debian o nginx mora em /usr/sbin, fora do PATH de usuario comum.
export PATH="$PATH:/usr/sbin:/sbin"

BASE="/var/www/projects"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_USER="$(id -un)"

SUDO="sudo"
if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
fi

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

log_info() { echo -e "${CYAN}[INFO]${RESET} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
log_error() { echo -e "${RED}[ERRO]${RESET} $*" >&2; }

spin() {
    local MSG="$1"
    shift
    local LOG
    LOG="$(mktemp)"
    "$@" > "$LOG" 2>&1 &
    local PID=$!
    local FRAMES="|/-\\" I=0
    while kill -0 "$PID" 2> /dev/null; do
        printf "\r${CYAN}[....]${RESET} %s %s" "$MSG" "${FRAMES:$((I++ % 4)):1}"
        sleep 0.2
    done
    if wait "$PID"; then
        printf "\r${GREEN}[ OK ]${RESET} %s  \n" "$MSG"
        rm -f "$LOG"
    else
        printf "\r${RED}[ERRO]${RESET} %s\n" "$MSG"
        cat "$LOG" >&2
        rm -f "$LOG"
        return 1
    fi
}

select_arrow() {
    local SELECTED="$1"
    local TITLE="$2"
    shift 2
    local OPTIONS=("$@")
    local COUNT="${#OPTIONS[@]}"

    tput civis 2> /dev/null || true

    _draw() {
        echo -e "\n${BOLD}${TITLE}${RESET}"
        for I in "${!OPTIONS[@]}"; do
            if [ "$I" -eq "$SELECTED" ]; then
                echo -e "  ${CYAN}${BOLD}› ${OPTIONS[$I]}${RESET}"
            else
                echo -e "    ${OPTIONS[$I]}"
            fi
        done
    }

    _draw

    while true; do
        local K1="" K2="" K3=""
        IFS= read -rsn1 K1 < /dev/tty
        if [ "$K1" = $'\x1b' ]; then
            IFS= read -rsn1 -t 0.1 K2 < /dev/tty || true
            IFS= read -rsn1 -t 0.1 K3 < /dev/tty || true
            case "${K2}${K3}" in
                '[A') if [ "$SELECTED" -gt 0 ]; then SELECTED=$((SELECTED - 1)); fi ;;
                '[B') if [ "$SELECTED" -lt $((COUNT - 1)) ]; then SELECTED=$((SELECTED + 1)); fi ;;
            esac
        elif [ -z "$K1" ]; then
            break
        fi
        for ((L = 0; L < COUNT + 2; L++)); do printf '\033[A\033[2K'; done
        _draw
    done

    tput cnorm 2> /dev/null || true
    echo ""
    ARROW_REPLY="$SELECTED"
}

# Sem perguntas do debconf, do needrestart nem do dpkg: elas ficariam escondidas
# atras do spinner. Arquivo de configuracao alterado a mao e mantido.
apt_get() {
    $SUDO env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"
}

apache_packages() {
    dpkg-query -W -f='${binary:Package} ${db:Status-Status}\n' 'apache2*' 'libapache2-mod-php*' 2> /dev/null \
        | awk '$2 == "installed" { print $1 }' || true
}

install_composer() {
    local INSTALLER EXPECTED_HASH
    INSTALLER="$(mktemp)"
    EXPECTED_HASH="$(curl -fsSL https://composer.github.io/installer.sig)"
    curl -fsSL https://getcomposer.org/installer -o "$INSTALLER"

    if ! echo "$EXPECTED_HASH  $INSTALLER" | sha384sum --check --status; then
        echo "o hash do instalador do Composer nao confere — nada foi executado"
        rm -f "$INSTALLER"
        return 1
    fi

    $SUDO php "$INSTALLER" --install-dir=/usr/local/bin --filename=composer
    rm -f "$INSTALLER"
}

add_node_repo() {
    curl -fsSL "https://deb.nodesource.com/setup_$NODE_VERSION.x" \
        | $SUDO env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a bash -
}

select_arrow 0 "O que voce quer fazer?" \
    "Instalacao completa  (servidor + projeto)" \
    "Apenas o projeto  (servidor ja provisionado)"
MODE="$ARROW_REPLY"

if [ "$MODE" -eq 0 ]; then
    NODE_OPTIONS=("Node 26  (LTS ate 04/2029)" "Node 24  (LTS ate 04/2028)" "Node 22  (LTS ate 04/2027)")
    NODE_VERSIONS=("26" "24" "22")
    NODE_SELECTED=1
    if [ -x /usr/bin/npm ] && NODE_CURRENT="$(/usr/bin/node -v)"; then
        # O minimo e a versao mais antiga do menu: manter nao pode deixar menos do que o script instalaria.
        NODE_MINIMUM="${NODE_VERSIONS[-1]}"
        if printf '%s\n' "$NODE_MINIMUM" "${NODE_CURRENT#v}" | sort -VC; then
            NODE_OPTIONS=("Manter a versao atual  ($NODE_CURRENT)" "${NODE_OPTIONS[@]}")
            NODE_VERSIONS=("" "${NODE_VERSIONS[@]}")
            NODE_SELECTED=0
        else
            log_warn "o Node ${NODE_CURRENT#v} deste servidor e anterior ao $NODE_MINIMUM, o minimo deste script — escolha uma das versoes do menu"
        fi
    fi
    select_arrow "$NODE_SELECTED" "Qual versao do Node.js?" "${NODE_OPTIONS[@]}"
    NODE_VERSION="${NODE_VERSIONS[$ARROW_REPLY]}"

    # A senha do sudo e pedida aqui: dentro do spinner o pedido fica escondido.
    $SUDO true

    spin "preparando apt" apt_get update -qq
    spin "instalando dependencias base" apt_get install -y -qq curl ca-certificates gnupg git openssh-client

    APACHE_BEFORE="$(apache_packages)"
    spin "instalando PHP + extensoes (versao disponivel no apt)" \
        apt_get install -y -qq php-{cli,fpm,mbstring,xml,curl,mysql,sqlite3,zip,gd,bcmath,intl}
    mapfile -t APACHE_PKGS < <(apache_packages)

    if [ -n "$APACHE_BEFORE" ]; then
        log_warn "o Apache ja estava nesta maquina e nao foi tocado — ele e o nginx usam a porta 80, e so um dos dois sobe a cada boot"
        log_warn "para ficar so com o nginx: $SUDO systemctl disable --now apache2 && $SUDO systemctl restart nginx"
    elif [ "${#APACHE_PKGS[@]}" -gt 0 ]; then
        $SUDO systemctl disable --now apache2 2> /dev/null || true
        spin "removendo apache2 (o deploy usa nginx)" apt_get purge -y -qq "${APACHE_PKGS[@]}"
        spin "limpando dependencias orfas" apt_get autoremove -y -qq
    fi

    if command -v composer > /dev/null; then
        log_info "Composer ja instalado: $(composer --version --no-interaction) — pulando"
    else
        spin "instalando Composer" install_composer
    fi

    if [ -n "$NODE_VERSION" ]; then
        spin "adicionando repositorio do Node $NODE_VERSION (nodesource)" add_node_repo
        spin "instalando Node" apt_get install -y -qq nodejs
    fi

    if command -v nginx > /dev/null; then
        log_info "nginx ja instalado: $(nginx -v 2>&1) — pulando"
    else
        spin "instalando nginx" apt_get install -y -qq nginx
        $SUDO systemctl enable --now nginx 2> /dev/null || true
    fi

    # O Node deixou de trazer o corepack a partir do 25.
    if ! command -v corepack > /dev/null; then
        spin "instalando corepack" $SUDO npm install -g corepack
    fi
    log_info "habilitando pnpm via corepack"
    $SUDO corepack enable
    log_info "fixe a versao no projeto: \"packageManager\": \"pnpm@10.12.1\" no package.json (sem isso o corepack baixa o pnpm mais novo, que pode exigir Node mais novo)"
fi

read -rp "Nome do projeto: " PROJECT
read -rp "URL SSH do repositorio: " REPOSITORY
read -rp "Branch [main]: " BRANCH
BRANCH="${BRANCH:-main}"
read -rp "Dominio do site (vazio = nao configurar o nginx): " DOMAIN

if [ -z "$PROJECT" ] || [ -z "$REPOSITORY" ]; then
    log_error "nome do projeto e URL do repositorio sao obrigatorios"
    exit 1
fi

# Os valores entram em caminho, na config do nginx e no script de deploy gerado.
PROJECT_PATTERN='^[A-Za-z0-9][A-Za-z0-9._-]*$'
REPOSITORY_PATTERN='^[A-Za-z0-9/][A-Za-z0-9._~:/@%+=-]*$'
BRANCH_PATTERN='^[[:alnum:]_][[:alnum:]._/@#+=-]*$'
DOMAIN_PATTERN='^[A-Za-z0-9.*_-]+( +[A-Za-z0-9.*_-]+)*$'

if ! [[ "$PROJECT" =~ $PROJECT_PATTERN ]]; then
    log_error "nome de projeto invalido: '$PROJECT' — use letras, numeros, ponto, hifen e sublinhado, comecando por letra ou numero"
    exit 1
fi

if ! [[ "$REPOSITORY" =~ $REPOSITORY_PATTERN ]]; then
    log_error "URL de repositorio invalida: '$REPOSITORY' — exemplo: git@github.com:usuario/projeto.git"
    exit 1
fi

if ! [[ "$BRANCH" =~ $BRANCH_PATTERN ]]; then
    log_error "nome de branch invalido: '$BRANCH'"
    exit 1
fi

if [ -n "$DOMAIN" ] && ! [[ "$DOMAIN" =~ $DOMAIN_PATTERN ]]; then
    log_error "dominio invalido: '$DOMAIN' — so o nome, sem http:// nem barra; mais de um, separe por espaco"
    exit 1
fi

if command -v php > /dev/null; then
    PHP_BINARY="$(php -r 'echo PHP_BINARY;')"
else
    PHP_BINARY="$(compgen -c | grep -E '^php[0-9]+\.[0-9]+$' | sort -Vu | tail -n 1 || true)"
fi

if [ -z "$PHP_BINARY" ] || ! command -v "$PHP_BINARY" > /dev/null; then
    log_error "PHP nao encontrado — rode a instalacao completa ou instale o PHP antes"
    exit 1
fi

log_info "usando $PHP_BINARY ($("$PHP_BINARY" -r 'echo PHP_VERSION;'))"

PROJECT_DIR="$BASE/$PROJECT"

if [ -d "$PROJECT_DIR" ]; then
    log_error "projeto '$PROJECT' ja existe em $PROJECT_DIR — escolha outro nome"
    exit 1
fi

if [ -n "$DOMAIN" ]; then
    for SITE in "/etc/nginx/sites-available/$PROJECT" "/etc/nginx/sites-enabled/$PROJECT"; do
        if [ -e "$SITE" ] || [ -L "$SITE" ]; then
            log_error "o nginx ja tem um site em $SITE — escolha outro nome, ou deixe o dominio vazio para nao mexer no nginx"
            exit 1
        fi
    done
fi

log_info "criando estrutura em $PROJECT_DIR"
$SUDO mkdir -p "$PROJECT_DIR"/{releases,shared/storage}
$SUDO mkdir -p "$PROJECT_DIR"/shared/storage/{app/public,framework/{cache/data,sessions,testing,views},logs}

$SUDO chown -R "$DEPLOY_USER":www-data "$PROJECT_DIR"
$SUDO chmod -R 2775 "$PROJECT_DIR/shared/storage"
$SUDO usermod -aG www-data "$DEPLOY_USER"

if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
    ssh-keygen -t ed25519 -C "deploy-$PROJECT" -f "$HOME/.ssh/id_ed25519" -N ""
    log_info "deploy key criada — cadastre a chave publica abaixo no GitHub (Settings > Deploy keys):"
    cat "$HOME/.ssh/id_ed25519.pub"
fi

if [ -n "$DOMAIN" ]; then
    if ! command -v nginx > /dev/null; then
        log_warn "nginx nao esta instalado — pulando a configuracao do site"
    elif [ ! -d /etc/nginx/sites-available ] || [ ! -d /etc/nginx/sites-enabled ]; then
        log_warn "este nginx nao usa sites-available e sites-enabled — pulando a configuracao do site, crie a sua em /etc/nginx/conf.d"
    else
        PHP_SHORT="$("$PHP_BINARY" -r 'echo PHP_MAJOR_VERSION . "." . PHP_MINOR_VERSION;')"
        NGINX_CONF="/etc/nginx/sites-available/$PROJECT"
        FPM_SOCKET="/run/php/php$PHP_SHORT-fpm.sock"

        if [ ! -S "$FPM_SOCKET" ]; then
            FPM_ATIVO="$(compgen -G '/run/php/php*-fpm.sock' | head -n 1 || true)"
            if [ -n "$FPM_ATIVO" ]; then
                log_warn "o CLI e $PHP_SHORT mas o php-fpm no ar e $(basename "$FPM_ATIVO" | sed 's/^php//; s/-fpm.sock$//') — usando $FPM_ATIVO no nginx"
                FPM_SOCKET="$FPM_ATIVO"
            else
                log_warn "nenhum socket php-fpm em /run/php — o site vai dar 502 ate voce subir o php-fpm e revisar o fastcgi_pass em $NGINX_CONF"
            fi
        fi

        $SUDO tee "$NGINX_CONF" > /dev/null << EOF
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN;

    root $PROJECT_DIR/current/public;
    index index.php;
    charset utf-8;

    add_header X-Frame-Options "SAMEORIGIN";
    add_header X-Content-Type-Options "nosniff";

    client_max_body_size 32m;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location = /favicon.ico { access_log off; log_not_found off; }
    location = /robots.txt  { access_log off; log_not_found off; }

    error_page 404 /index.php;

    location ~ \.php\$ {
        fastcgi_pass unix:$FPM_SOCKET;
        fastcgi_split_path_info ^(.+\.php)(/.+)\$;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME \$realpath_root\$fastcgi_script_name;
        fastcgi_param DOCUMENT_ROOT \$realpath_root;
    }

    location ~ /\.(?!well-known).* {
        deny all;
    }
}
EOF

        $SUDO ln -sfn "$NGINX_CONF" "/etc/nginx/sites-enabled/$PROJECT"

        if NGINX_CHECK="$($SUDO nginx -t 2>&1)"; then
            if $SUDO systemctl reload nginx 2> /dev/null; then
                log_info "nginx servindo $DOMAIN a partir de $PROJECT_DIR/current/public"
            else
                log_warn "config do site pronta, mas o nginx nao esta no ar — libere a porta 80 e rode: $SUDO systemctl restart nginx"
            fi
        else
            $SUDO rm -f "/etc/nginx/sites-enabled/$PROJECT"
            log_error "config do nginx invalida — o site $PROJECT ficou desabilitado:"
            echo "$NGINX_CHECK" >&2
            log_warn "revise $NGINX_CONF, refaca o link em /etc/nginx/sites-enabled e rode: $SUDO nginx -t"
        fi
    fi
fi

TEMPLATE="$SCRIPT_DIR/deploy.template.sh"
if [ ! -f "$TEMPLATE" ]; then
    BASE_URL="${BASE_URL:-https://raw.githubusercontent.com/edsuuu/Linux-Devlopment/refs/heads/main/scripts/deploy}"
    TEMPLATE="$(mktemp)"
    trap 'rm -f "$TEMPLATE"' EXIT
    log_info "baixando deploy.template.sh"
    curl -fsSL "$BASE_URL/deploy.template.sh" -o "$TEMPLATE"
fi

DEPLOY_DIR="$PWD/scripts"
mkdir -p "$DEPLOY_DIR"
DEPLOY_SCRIPT="$DEPLOY_DIR/deploy-$PROJECT.sh"
sed -e "s|{{PROJECT}}|$PROJECT|g" \
    -e "s|{{REPOSITORY}}|$REPOSITORY|g" \
    -e "s|{{BRANCH}}|$BRANCH|g" \
    -e "s|{{PHP_BINARY}}|$PHP_BINARY|g" \
    "$TEMPLATE" > "$DEPLOY_SCRIPT"
chmod +x "$DEPLOY_SCRIPT"

log_info "gerado $DEPLOY_SCRIPT — rode-o a cada release"

#!/usr/bin/env bash
# shellcheck disable=SC2317,SC2329 # as funções são chamadas pelo nome (run_silent, run_module)

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

log_info()    { echo -e "${CYAN}[INFO]${RESET}    $*"; }
log_success() { echo -e "${GREEN}[SUCCESS]${RESET} $*"; }
log_warning() { echo -e "${YELLOW}[WARNING]${RESET} $*"; }
log_error()   { echo -e "${RED}[ERROR]${RESET}   $*" >&2; }

if ! { : >/dev/tty; } 2>/dev/null; then
    log_error "Este script faz perguntas e precisa de um terminal. Rode direto num terminal."
    exit 1
fi

# O PATH de usuário comum no Debian não tem /usr/sbin, onde fica o nginx.
PATH="$PATH:/usr/sbin"
USER="${USER:-$(id -un)}"

BACKGROUND_PIDS=()

# Um apt em andamento roda como root e não recebe o sinal: ele termina sozinho,
# o que é melhor do que deixar o dpkg pela metade.
cleanup() {
    tput cnorm 2>/dev/null || echo -ne "\033[?25h" >/dev/tty

    for pid in "${BACKGROUND_PIDS[@]}"; do
        kill -TERM "$pid" 2>/dev/null || true
    done
    printf "\r\033[2K" >/dev/tty
}

set_traps() {
    trap cleanup EXIT
    trap 'exit 130' INT TERM
}

set_traps

run_silent() {
    local msg="$1"; shift
    local log_file; log_file="$(mktemp)"

    "$@" >"$log_file" 2>&1 &
    local pid=$!
    BACKGROUND_PIDS+=("$pid")

    (
        local spinchars=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
        local i=0
        while true; do
            printf "\033[2K\r${CYAN}  %s${RESET}  %s" \
                "${spinchars[$((i % 10))]}" "$msg" >/dev/tty
            i=$(( i + 1 ))
            sleep 0.1
        done
    ) &
    local spinner_pid=$!
    BACKGROUND_PIDS+=("$spinner_pid")

    local exit_code=0
    wait "$pid" || exit_code=$?

    kill "$spinner_pid" 2>/dev/null || true
    wait "$spinner_pid" 2>/dev/null || true
    BACKGROUND_PIDS=()
    printf "\033[2K\r" >/dev/tty

    if [[ $exit_code -eq 0 ]]; then
        log_success "$msg"
        rm -f "$log_file"
    else
        log_error "Falha: $msg"
        cat "$log_file"
        rm -f "$log_file"
        return 1
    fi
}

# Não chame dentro de "if", "&&" ou "||": o bash desligaria o set -e do módulo.
run_isolated() {
    (
        # shellcheck disable=SC2030 # lista própria: o módulo só encerra os processos dele
        BACKGROUND_PIDS=()
        set_traps
        set -e
        "$1"
    )
}

select_arrow() {
    local title="$1"; shift
    local options=("$@")
    local selected=0
    local num="${#options[@]}"

    tput civis 2>/dev/null || true

    _draw() {
        echo -e "\n${BOLD}${title}${RESET}"
        for i in "${!options[@]}"; do
            if [[ $i -eq $selected ]]; then
                echo -e "  ${CYAN}${BOLD}› ${options[$i]}${RESET}"
            else
                echo -e "    ${options[$i]}"
            fi
        done
    }

    _draw

    while true; do
        local k1 k2 k3
        IFS= read -rsn1 k1 </dev/tty
        if [[ "$k1" == $'\x1b' ]]; then
            IFS= read -rsn1 -t 0.1 k2 </dev/tty || true
            IFS= read -rsn1 -t 0.1 k3 </dev/tty || true
            case "${k2}${k3}" in
                '[A') if [[ $selected -gt 0 ]]; then selected=$((selected - 1)); fi ;;
                '[B') if [[ $selected -lt $((num - 1)) ]]; then selected=$((selected + 1)); fi ;;
            esac
        elif [[ "$k1" == '' || "$k1" == $'\n' ]]; then
            break
        fi
        for (( l=0; l < num + 2; l++ )); do printf '\033[A\033[2K'; done
        _draw
    done

    tput cnorm 2>/dev/null || true
    echo ""
    ARROW_REPLY=$selected
}

detect_environment() {
    log_info "Detectando ambiente e distribuição..."

    if [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091 # arquivo da máquina onde o script roda
        . /etc/os-release
        OS_ID=$ID
        OS_CODENAME=${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}
    else
        OS_ID=$(uname -s | tr '[:upper:]' '[:lower:]')
        OS_CODENAME=""
    fi

    if grep -qEi "(microsoft|wsl)" /proc/version 2>/dev/null; then
        IS_WSL=true; log_info "Ambiente WSL detectado."
    else
        IS_WSL=false; log_info "Ambiente Linux nativo detectado."
    fi

    if command -v apt-get &>/dev/null; then
        PKG_MANAGER="apt-get"
    elif command -v dnf &>/dev/null; then
        PKG_MANAGER="dnf"
    elif command -v pacman &>/dev/null; then
        PKG_MANAGER="pacman"
    elif command -v zypper &>/dev/null; then
        PKG_MANAGER="zypper"
    else
        log_error "Gerenciador de pacotes não suportado automaticamente."
        exit 1
    fi

    log_info "Distro: ${OS_ID} (${OS_CODENAME}), Gerenciador: ${PKG_MANAGER}"

    export IS_WSL OS_ID OS_CODENAME PKG_MANAGER
}

# Sem perguntas do debconf, do needrestart nem do dpkg: elas ficariam escondidas
# atrás do spinner. Arquivo de configuração alterado à mão é mantido.
apt_get() {
    sudo env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"
}

# A lista sai se o update falhar, para um repositório ruim não travar os próximos passos.
add_apt_repo() {
    local list="/etc/apt/sources.list.d/$1.list"

    echo "$2" | sudo tee "$list" >/dev/null
    apt_get update -y && return 0

    sudo rm -f "$list"
    return 1
}

pkg_install() {
    local msg="$1"; shift
    case "$PKG_MANAGER" in
        apt-get)
            run_silent "$msg" apt_get install -y "$@"
            ;;
        dnf)
            run_silent "$msg" sudo dnf install -y "$@"
            ;;
        pacman)
            run_silent "$msg" sudo pacman -S --noconfirm "$@"
            ;;
        zypper)
            run_silent "$msg" sudo zypper install -y "$@"
            ;;
    esac
}

install_packages() {
    log_info "Instalando pacotes básicos..."

    case "$PKG_MANAGER" in
        apt-get)
            run_silent "Atualizando lista de pacotes" apt_get update -y
            run_silent "Atualizando pacotes instalados" apt_get upgrade -y
            ;;
        dnf)
            run_silent "Atualizando pacotes" sudo dnf upgrade -y
            ;;
    esac

    local packages=(
        curl wget git unzip zip build-essential
        htop tree jq net-tools openssh-client gnupg
    )

    if [[ "$PKG_MANAGER" == "apt-get" && "$OS_ID" == "ubuntu" ]]; then
        packages+=(software-properties-common apt-transport-https ca-certificates lsb-release)
    elif [[ "$PKG_MANAGER" == "apt-get" && "$OS_ID" == "debian" ]]; then
        packages+=(apt-transport-https ca-certificates lsb-release)
    fi

    local to_install=()
    local already=()

    is_installed() {
        case "$PKG_MANAGER" in
            apt-get) dpkg -s "$1" &>/dev/null ;;
            dnf) rpm -q "$1" &>/dev/null ;;
            pacman) pacman -Qs "^$1$" &>/dev/null ;;
            *) command -v "$1" &>/dev/null ;;
        esac
    }

    for pkg in "${packages[@]}"; do
        if ! is_installed "$pkg"; then
            to_install+=("$pkg")
        else
            already+=("$pkg")
        fi
    done

    [[ ${#already[@]} -gt 0 ]] && log_warning "Já instalados: ${already[*]}"

    if [[ ${#to_install[@]} -gt 0 ]]; then
        pkg_install "Instalando ${#to_install[@]} pacotes" "${to_install[@]}"
    else
        log_success "Todos os pacotes básicos já estão instalados."
    fi
}

install_zsh() {
    log_info "Configurando ZSH + Oh My Zsh..."

    if ! command -v zsh &>/dev/null; then
        pkg_install "Instalando ZSH" zsh
    else
        log_warning "ZSH já instalado: $(zsh --version)"
    fi

    local zsh_path
    zsh_path="$(command -v zsh)"
    local current_shell
    current_shell="$(getent passwd "$USER" | cut -d: -f7)"

    if [[ "$current_shell" != "$zsh_path" ]]; then
        run_silent "Definindo ZSH como shell padrão" sudo chsh -s "$zsh_path" "$USER"
    else
        log_warning "ZSH já é o shell padrão."
    fi

    if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
        install_oh_my_zsh() {
            local installer
            installer="$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
            RUNZSH=no CHSH=no sh -c "$installer"
        }
        run_silent "Instalando Oh My Zsh" install_oh_my_zsh
    else
        log_warning "Oh My Zsh já instalado."
    fi

    local custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

    if [[ ! -d "${custom}/plugins/zsh-autosuggestions" ]]; then
        run_silent "Instalando zsh-autosuggestions" \
            git clone --depth=1 https://github.com/zsh-users/zsh-autosuggestions \
            "${custom}/plugins/zsh-autosuggestions"
    fi

    if [[ ! -d "${custom}/plugins/zsh-syntax-highlighting" ]]; then
        run_silent "Instalando zsh-syntax-highlighting" \
            git clone --depth=1 https://github.com/zsh-users/zsh-syntax-highlighting \
            "${custom}/plugins/zsh-syntax-highlighting"
    fi

    if [[ -f "$HOME/.zshrc" ]]; then
        # Só os valores que o Oh My Zsh grava ao instalar: tema e plugins que a pessoa escolheu ficam.
        local plugins='plugins=(git zsh-autosuggestions zsh-syntax-highlighting)'
        sed -i --follow-symlinks \
            -e 's/^ZSH_THEME="robbyrussell"$/ZSH_THEME="duellj"/' \
            -e "s/^plugins=(git)\$/$plugins/" "$HOME/.zshrc"

        if ! grep -qxF 'ZSH_THEME="duellj"' "$HOME/.zshrc"; then
            log_warning "O tema do ~/.zshrc ficou como estava."
        fi
        if ! grep -qxF "$plugins" "$HOME/.zshrc"; then
            log_warning "Os plugins do ~/.zshrc ficaram como estavam. Para ligar os dois, ponha zsh-autosuggestions e zsh-syntax-highlighting no fim da sua lista plugins=(...), nessa ordem."
        fi
    fi

    log_success "ZSH + Oh My Zsh configurados."
}

install_node() {
    local version="${NODE_VERSION:-24}"
    log_info "Configurando NVM + Node.js ${version}..."

    local nvm_dir="${NVM_DIR:-$HOME/.nvm}"

    install_nvm() {
        curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.42.0/install.sh | bash
    }

    if [[ ! -s "$nvm_dir/nvm.sh" ]]; then
        run_silent "Instalando NVM" install_nvm
    else
        log_warning "NVM já instalado em: $nvm_dir"
    fi

    # shellcheck disable=SC2016 # quem expande é o shell da pessoa, ao ler o arquivo
    local nvm_snippet='
        export NVM_DIR="$HOME/.nvm"
        [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
        [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"'

    for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
        [[ -f "$rc" ]] && ! grep -q 'NVM_DIR' "$rc" && echo "$nvm_snippet" >> "$rc"
    done

    export NVM_DIR="$nvm_dir"

    # O nvm.sh não foi feito para rodar com set -eu, por isso o subshell.
    nvm_run() (
        set +euo pipefail
        # shellcheck disable=SC1091 # só existe depois da instalação do NVM
        source "$NVM_DIR/nvm.sh" --no-use
        nvm "$@"
    )

    if nvm_run ls "$version" &>/dev/null; then
        log_info "Node.js ${version} já está instalado."
    else
        run_silent "Instalando Node.js ${version}" nvm_run install "$version"
    fi
    run_silent "Definindo Node.js ${version} como padrão" nvm_run alias default "$version"

    log_success "NVM + Node.js ${version} prontos."
}

install_php() {
    if [[ "$PHP_VERSION" == "skip" ]]; then
        log_info "Instalação do PHP pulada pelo usuário."
        return 0
    fi

    local version="$PHP_VERSION"
    if [[ "$version" == "keep" ]]; then
        version="$CURRENT_PHP_VERSION"
        log_info "Mantendo versão atual do PHP: $version"
    else
        log_info "Configurando PHP ${version}..."

        setup_repo() {
            if [[ "$OS_ID" == "ubuntu" ]]; then
                log_info "Configurando PPA Ondrej para Ubuntu..."
                apt_get update >/dev/null
                apt_get install -y ca-certificates curl gnupg >/dev/null

                local keyring="/usr/share/keyrings/ondrej-php.gpg"
                sudo rm -f "$keyring"
                sudo curl -fsSL "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0xB8DC7E53946656EFBCE4C1DD71DAEAAB4AD4CAB6" \
                    | sudo gpg --batch --yes --dearmor -o "$keyring" 2>/dev/null || \
                    sudo gpg --batch --no-default-keyring --keyring "$keyring" --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys B8DC7E53946656EFBCE4C1DD71DAEAAB4AD4CAB6

                add_apt_repo php "deb [signed-by=${keyring}] https://ppa.launchpadcontent.net/ondrej/php/ubuntu ${OS_CODENAME} main"
            elif [[ "$OS_ID" == "debian" ]]; then
                log_info "Configurando Repositório Sury para Debian..."
                apt_get update >/dev/null
                apt_get install -y lsb-release ca-certificates apt-transport-https curl >/dev/null

                local keyring_deb; keyring_deb="$(mktemp --suffix=.deb)"
                curl -fsSLo "$keyring_deb" https://packages.sury.org/debsuryorg-archive-keyring.deb
                sudo dpkg -i "$keyring_deb"
                rm -f "$keyring_deb"

                add_apt_repo php "deb [signed-by=/usr/share/keyrings/debsuryorg-archive-keyring.gpg] https://packages.sury.org/php/ ${OS_CODENAME} main"
            else
                log_warning "Distribuição não suportada automaticamente para repositório PHP customizado: $OS_ID. Tentando pacotes padrão."
            fi
        }
        run_silent "Configurando repositório PHP" setup_repo
    fi

    local php_packages=(
        "php${version}" "php${version}-cli" "php${version}-fpm"
        "php${version}-common" "php${version}-mysql" "php${version}-pgsql"
        "php${version}-sqlite3" "php${version}-curl" "php${version}-mbstring"
        "php${version}-xml" "php${version}-bcmath" "php${version}-zip"
        "php${version}-gd" "php${version}-intl"
        "php${version}-readline" "php${version}-tokenizer" "php${version}-fileinfo"
    )

    pkg_install "Garantindo pacotes PHP ${version} e extensões" "${php_packages[@]}"

    log_info "Definindo PHP ${version} como padrão do sistema..."
    local binaries=("php" "php-fpm" "phar" "phar.phar" "php-cgi" "php-dbg" "php_dbg")
    for bin in "${binaries[@]}"; do
        if [[ -f "/usr/bin/${bin}${version}" ]]; then
            sudo update-alternatives --set "$bin" "/usr/bin/${bin}${version}" &>/dev/null || true
        fi
    done

    install_composer() {
        local installer expected_hash
        installer="$(mktemp)"
        expected_hash="$(curl -fsSL https://composer.github.io/installer.sig)"
        curl -fsSL https://getcomposer.org/installer -o "$installer"

        if ! echo "$expected_hash  $installer" | sha384sum --check --status; then
            echo "O hash do instalador do Composer não confere. Nada foi executado."
            rm -f "$installer"
            return 1
        fi

        sudo php "$installer" --install-dir=/usr/local/bin --filename=composer
        rm -f "$installer"
    }

    if ! command -v composer &>/dev/null; then
        run_silent "Instalando Composer" install_composer
    fi

    if ! command -v laravel &>/dev/null; then
        export PATH="/usr/local/bin:$PATH"

        run_silent "Instalando Laravel Installer" \
            composer global require laravel/installer --no-interaction

        local composer_bin; composer_bin=$(composer global config bin-dir --absolute 2>/dev/null || echo "$HOME/.composer/vendor/bin")
        local path_snippet="export PATH=\"\$PATH:${composer_bin}\""
        for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
            [[ -f "$rc" ]] && ! grep -q "composer/vendor/bin" "$rc" && echo "$path_snippet" >> "$rc"
        done

        export PATH="$PATH:${composer_bin}"
    fi

    log_success "PHP ${version}, Composer e Laravel Installer prontos"
}

setup_folders() {
    log_info "Configurando estrutura de pastas..."

    local projects_dir="/var/www/projects"

    if [[ ! -d "$projects_dir" ]]; then
        sudo mkdir -p "$projects_dir"
        log_success "Pasta criada: $projects_dir"
    else
        log_warning "Pasta já existe: $projects_dir"
    fi
    sudo chown "$USER":"$(id -gn)" "$projects_dir"

    local symlink="$HOME/projects"

    if [[ -L "$symlink" ]]; then
        log_warning "Symlink já existe: $symlink -> $(readlink "$symlink")"
    elif [[ -d "$symlink" ]]; then
        log_warning "Pasta real em $symlink. Não será sobrescrita."
    else
        ln -s "$projects_dir" "$symlink"
        log_success "Symlink criado: $symlink -> $projects_dir"
    fi

    local target_config_dir=""
    case "${WEB_SERVER:-none}" in
        nginx)
            target_config_dir="/etc/nginx/conf.d"
            if [[ -d /etc/nginx/sites-available ]]; then
                target_config_dir="/etc/nginx/sites-available"
            fi
            ;;
        apache) target_config_dir="/etc/apache2/sites-available" ;;
        *)      log_info "Nenhum servidor web selecionado. Pulando symlink de configs." ; return 0 ;;
    esac

    local configs_symlink="$HOME/configs"
    if [[ ! -e "$configs_symlink" && "$(readlink "$configs_symlink")" == "/etc/nginx/sites-available" ]]; then
        rm "$configs_symlink"
        log_info "Link quebrado de uma execução antiga removido: $configs_symlink"
    fi

    if [[ -L "$configs_symlink" ]]; then
        log_warning "Symlink de configs já existe: $configs_symlink -> $(readlink "$configs_symlink")"
    elif [[ -d "$configs_symlink" ]]; then
        log_warning "Pasta real em $configs_symlink. Não será sobrescrita."
    else
        ln -s "$target_config_dir" "$configs_symlink"
        log_success "Symlink de configs criado: $configs_symlink -> $target_config_dir"
    fi
}

install_web_server() {
    case "${WEB_SERVER:-nginx}" in
        nginx)  _install_nginx  ;;
        apache) _install_apache ;;
        *)      log_warning "Servidor web desconhecido. Pulando." ;;
    esac
}

_install_nginx() {
    log_info "Configurando Nginx..."

    if command -v nginx &>/dev/null; then
        log_warning "Nginx já instalado: $(nginx -v 2>&1)"
        return 0
    fi

    if [[ "$PKG_MANAGER" == "apt-get" ]]; then
        add_nginx_repo() {
            local keyring="/usr/share/keyrings/nginx-archive-keyring.gpg"

            curl -fsSL https://nginx.org/keys/nginx_signing.key | sudo gpg --batch --yes --dearmor -o "$keyring"
            add_apt_repo nginx "deb [signed-by=${keyring} arch=$(dpkg --print-architecture)] https://nginx.org/packages/${OS_ID} ${OS_CODENAME} nginx"
        }

        if [[ ! -f /etc/apt/sources.list.d/nginx.list ]]; then
            run_silent "Adicionando repositório oficial do Nginx" add_nginx_repo
        fi
    fi

    pkg_install "Instalando Nginx" nginx
    sudo systemctl enable nginx 2>/dev/null || log_warning "O Nginx não foi habilitado para subir com o sistema."
    log_success "Nginx instalado: $(nginx -v 2>&1)"
}

_install_apache() {
    log_info "Configurando Apache..."

    if command -v apache2 &>/dev/null; then
        log_warning "Apache já instalado: $(apache2 -v 2>&1 | head -1)"
        return 0
    fi

    pkg_install "Instalando Apache" apache2
    sudo systemctl enable apache2 2>/dev/null || log_warning "O Apache não foi habilitado para subir com o sistema."
    log_success "Apache instalado."
}

install_docker() {
    log_info "Configurando Docker + Docker Compose..."

    if ! command -v docker &>/dev/null; then
        if [[ "$PKG_MANAGER" == "apt-get" ]]; then
            add_docker_repo() {
                sudo install -m 0755 -d /etc/apt/keyrings
                sudo curl -fsSL "https://download.docker.com/linux/${OS_ID}/gpg" -o /etc/apt/keyrings/docker.asc
                sudo chmod a+r /etc/apt/keyrings/docker.asc
                add_apt_repo docker "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/${OS_ID} ${OS_CODENAME} stable"
            }

            pkg_install "Instalando dependências do Docker" ca-certificates curl
            run_silent "Adicionando repositório do Docker" add_docker_repo
            pkg_install "Instalando Docker Engine + Compose plugin" \
                docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
        else
            pkg_install "Instalando Docker" docker docker-compose
        fi

        sudo usermod -aG docker "$USER"
        log_success "Docker instalado: $(docker --version)"
    else
        log_warning "Docker já instalado: $(docker --version)"
    fi

    start_docker() {
        if sudo service docker start 2>/dev/null; then return 0; fi
        if sudo /etc/init.d/docker start 2>/dev/null; then return 0; fi
        if sudo systemctl start docker 2>/dev/null; then return 0; fi
        return 1
    }

    if docker info &>/dev/null; then
        log_warning "Docker já está rodando."
    else
        run_silent "Iniciando Docker" start_docker || {
            log_error "Não foi possível iniciar Docker. Pulando containers."
            return 1
        }
    fi

    local db_dir="$HOME/database"
    mkdir -p "$db_dir"

    local compose_url="${COMPOSE_URL:-https://raw.githubusercontent.com/edsuuu/Linux-Devlopment/refs/heads/main/docs/docker-compose.yml}"
    local compose_dest="$db_dir/docker-compose.yml"

    if [[ ! -f "$compose_dest" ]]; then
        run_silent "Baixando docker-compose.yml" \
            curl -fsSL "$compose_url" -o "$compose_dest"
    else
        log_warning "$compose_dest já existe."
    fi

    log_info "Subindo containers..."
    local services output
    local not_started=()
    services="$(sudo docker compose -f "$compose_dest" config --services)"

    for service in $services; do
        if output="$(sudo docker compose -f "$compose_dest" up -d "$service" 2>&1)"; then
            log_success "Container iniciado: ${service}"
        else
            log_warning "Falha ao subir '${service}'. Verifique: sudo docker compose -f ~/database/docker-compose.yml up -d ${service}"
            tail -n 1 <<< "$output"
            not_started+=("$service")
        fi
    done

    if [[ ${#not_started[@]} -gt 0 ]]; then
        log_warning "Docker instalado, mas estes containers não subiram: ${not_started[*]}"
    else
        log_success "Docker pronto. Containers em ~/database/"
    fi
}

setup_ssh() {
    local key_file="$HOME/.ssh/id_ed25519"

    log_info "Configurando chave SSH para GitHub..."

    mkdir -p "$HOME/.ssh"
    chmod 700 "$HOME/.ssh"

    if [[ -f "$key_file" ]]; then
        log_warning "Chave SSH já existe: $key_file"
    else
        echo -e "\n${CYAN}Digite seu e-mail do GitHub para gerar a chave SSH:${RESET}"
        read -rp "E-mail: " SSH_EMAIL </dev/tty

        if [[ -z "$SSH_EMAIL" ]]; then
            log_warning "E-mail não informado. Pulando configuração SSH."
            return 0
        fi

        ssh-keygen -q -t ed25519 -C "$SSH_EMAIL" -N "" -f "$key_file"
        log_success "Chave SSH gerada."
    fi

    local ssh_config="$HOME/.ssh/config"
    if ! grep -q "github.com" "$ssh_config" 2>/dev/null; then
        cat >> "$ssh_config" <<EOF

Host github
  User git
  HostName github.com
  IdentityFile ~/.ssh/id_ed25519
EOF
        chmod 600 "$ssh_config"
    fi

    echo -e "\n${BOLD}${YELLOW}Chave pública SSH (adicione no GitHub → Settings → SSH Keys):${RESET}"
    echo -e "${CYAN}────────────────────────────────────────${RESET}"
    cat "${key_file}.pub"
    echo -e "${CYAN}────────────────────────────────────────${RESET}\n"
}

echo -e "${CYAN}${BOLD}"
cat << "EOF"
    ____               __  __           _     _                _____      _
   |  _ \  _____   __/  \/  | __ _  ___| |__ (_)_ __   ___    / ____| ___| |_ _   _ _ __
   | | | |/ _ \ \ / /| \  / |/ _` |/ __| '_ \| | '_ \ / _ \   \___ \ / _ \ __| | | | '_ \
   | |_| |  __/\ V / | |\/| | (_| | (__| | | | | | | |  __/    ___) |  __/ |_| |_| | |_) |
   |____/ \___| \_/  |_|  |_|\__,_|\___|_| |_|_|_| |_|\___|   |____/ \___|\__|\__,_| .__/
                                                                                   |_|
EOF
echo -e "${RESET}"

detect_environment

echo -e "${BOLD}${YELLOW}Insira sua senha sudo (pedida apenas uma vez):${RESET}"
sudo -v

( while kill -0 "$$" 2>/dev/null; do sudo -n -v 2>/dev/null; sleep 30; done ) &
SUDO_KEEPALIVE_PID=$!
# shellcheck disable=SC2031 # a lista do script principal é outra, ver run_isolated
BACKGROUND_PIDS+=("$SUDO_KEEPALIVE_PID")

if [[ "$OS_ID" == "ubuntu" ]]; then
    OS_VERSION_MAJOR=$(echo "$VERSION_ID" | cut -d. -f1)
    if [[ "$OS_VERSION_MAJOR" -lt 22 ]]; then
        echo -e "\n${BOLD}${YELLOW}![AVISO]${RESET} Você está no Ubuntu ${VERSION_ID}."
        echo -e "${YELLOW}Versões abaixo do 22.04 podem ter instabilidades com PHP 8.4+.${RESET}"
        echo -e "${YELLOW}Recomendamos PHP 8.3 ou upgrade da distro para melhor performance.${RESET}\n"
    fi
fi

select_arrow "Instalar ZSH + Oh My Zsh?" \
    "Sim  (recomendado)" \
    "Não"
INSTALL_ZSH=false
if [[ $ARROW_REPLY -eq 0 ]]; then INSTALL_ZSH=true; fi
export INSTALL_ZSH

select_arrow "Qual servidor web você deseja instalar?" \
    "Nginx  (recomendado)" "Apache" "Nenhum"

case $ARROW_REPLY in
    0) WEB_SERVER="nginx" ;;
    1) WEB_SERVER="apache" ;;
    2) WEB_SERVER="none" ;;
esac
export WEB_SERVER

CURRENT_PHP_VERSION=""
if command -v php &>/dev/null; then
    CURRENT_PHP_VERSION="$(php -r 'echo PHP_MAJOR_VERSION . "." . PHP_MINOR_VERSION;')"
    log_info "PHP $CURRENT_PHP_VERSION detectado no sistema."
fi

PHP_OPTIONS=()
[[ -n "$CURRENT_PHP_VERSION" ]] && PHP_OPTIONS+=("Manter versão atual ($CURRENT_PHP_VERSION)")
PHP_OPTIONS+=("PHP 8.5 (suporte até 12/2029)" "PHP 8.4 (suporte até 12/2028)" "PHP 8.3 (recomendado, suporte até 12/2027)" "Pular instalação do PHP")

select_arrow "Qual versão do PHP instalar?" "${PHP_OPTIONS[@]}"

if [[ -n "$CURRENT_PHP_VERSION" ]]; then
    case $ARROW_REPLY in
        0) PHP_VERSION="keep" ;;
        1) PHP_VERSION="8.5" ;;
        2) PHP_VERSION="8.4" ;;
        3) PHP_VERSION="8.3" ;;
        4) PHP_VERSION="skip" ;;
    esac
else
    case $ARROW_REPLY in
        0) PHP_VERSION="8.5" ;;
        1) PHP_VERSION="8.4" ;;
        2) PHP_VERSION="8.3" ;;
        3) PHP_VERSION="skip" ;;
    esac
fi
export PHP_VERSION

select_arrow "Qual versão do Node.js instalar?" \
    "Node 25  (sem suporte desde 06/2026)" \
    "Node 24  (LTS até 04/2028 - recomendado)" \
    "Node 23  (sem suporte desde 06/2025)" \
    "Node 22  (LTS até 04/2027)" \
    "Node 20  (sem suporte desde 04/2026)"

case $ARROW_REPLY in
    0) NODE_VERSION="25" ;;
    1) NODE_VERSION="24" ;;
    2) NODE_VERSION="23" ;;
    3) NODE_VERSION="22" ;;
    4) NODE_VERSION="20" ;;
esac
export NODE_VERSION

FAILED_MODULES=()

run_module() {
    local name="$1" fn="$2"
    set +e
    run_isolated "$fn"
    local code=$?
    set -e
    if [[ $code -ne 0 ]]; then
        log_warning "Módulo '${name}' falhou (código ${code}). Será retentado no final."
        FAILED_MODULES+=("${name}:${fn}")
    fi
}

run_module "packages" "install_packages"
[[ "$INSTALL_ZSH" == "true" ]] && run_module "zsh" "install_zsh"
run_module "node"     "install_node"
run_module "php"      "install_php"
run_module "folders"  "setup_folders"
[[ "$WEB_SERVER" != "none" ]] && run_module "nginx" "install_web_server"
run_module "docker" "install_docker"
run_module "ssh"    "setup_ssh"

STILL_FAILED=()

if [[ ${#FAILED_MODULES[@]} -gt 0 ]]; then
    echo -e "\n${BOLD}${YELLOW}Retentando módulos com falha...${RESET}"
    for entry in "${FAILED_MODULES[@]}"; do
        mod_name="${entry%%:*}"; mod_fn="${entry##*:}"
        log_info "Retentando: ${mod_name}..."
        set +e; run_isolated "$mod_fn"; retry_code=$?; set -e
        if [[ $retry_code -ne 0 ]]; then
            STILL_FAILED+=("$mod_name")
            log_error "Módulo '${mod_name}' falhou novamente."
        else
            log_success "Módulo '${mod_name}' concluído na segunda tentativa."
        fi
    done
fi

kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true

if [[ ${#STILL_FAILED[@]} -gt 0 ]]; then
    echo -e "\n${RED}Atenção manual necessária: ${STILL_FAILED[*]}${RESET}"
else
    echo -e "${GREEN}${BOLD}"
    cat << "EOF"
    _____ ______ _______ _    _ _____     _____ ____  __  __ _____  _      ______ _______ ______
   / ____|  ____|__   __| |  | |  __ \   / ____/ __ \|  \/  |  __ \| |    |  ____|__   __|  ____|
  | (___ | |__     | |  | |  | | |__) | | |   | |  | | \  / | |__) | |    | |__     | |  | |__
   \___ \|  __|    | |  | |  | |  ___/  | |   | |  | | |\/| |  ___/| |    |  __|    | |  |  __|
   ____) | |____   | |  | |__| | |      | |___| |__| | |  | | |    | |____| |____   | |  | |____
  |_____/|______|  |_|   \____/|_|       \_____\____/|_|  |_|_|    |______|______|  |_|  |______|

EOF
    echo -e "${RESET}"
fi

echo -e ""
echo -e "  • Projetos: ${BOLD}/var/www/projects${RESET}  →  ~/projects"
if [[ " ${STILL_FAILED[*]} " != *" docker "* ]]; then
    RUNNING_SERVICES="$(sudo docker compose -f "$HOME/database/docker-compose.yml" ps --services --status running)" || RUNNING_SERVICES=""
    echo -e "  • Docker:   ${BOLD}~/database/docker-compose.yml${RESET}"
    echo -e "  • Containers no ar: ${RUNNING_SERVICES//$'\n'/ · }"
fi
echo -e ""

if ! command -v zsh &>/dev/null; then
    echo -e "${YELLOW}Abra um novo terminal para usar o que foi instalado.${RESET}\n"
    exit $(( ${#STILL_FAILED[@]} > 0 ))
fi

echo -e "${YELLOW}Entrando no ZSH...${RESET}\n"

exec zsh

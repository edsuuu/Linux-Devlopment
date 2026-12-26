# Plano: página nova e revisão dos scripts

Branch `work/redesign`. Nada vai para a `main`, nada de PR, nada de deploy.

## Objetivo

1. Refazer o visual da página (GitHub Pages) com tema claro e escuro: segue o sistema, tem botão que lembra a escolha, botão de copiar em cada comando.
2. Revisar a fundo os três scripts (`scripts/dev-machine-setup/setup.sh`, `scripts/deploy/setup.sh`, `scripts/deploy/deploy.template.sh`), corrigir o que está errado ou perigoso e provar no GitHub Actions, em Ubuntu, rodando duas vezes seguidas.

## O que existe hoje

- Pages: build legado (Jekyll), branch `main`, pasta `/` (conferido com `gh api repos/edsuuu/Linux-Devlopment/pages`).
- Endereços no ar que não podem quebrar (todos responderam 200 em 25/12/2026):
  `/`, `/site/deploy.html`, `/site/docker.html`, `/site/nginx.html`, `/site/ssh.html`, `/site/ssl.html`, `/site/zsh.html`,
  `/docs/ssh.html`, `/docs/docker.html`, `/docs/zsh.html`, `/docs/nginx-HTTPS.html`, `/docs/certificado_ssl.html` (o Jekyll gera a partir dos `.md`),
  `/docs/docker-compose.yml` (o script baixa este arquivo da `main`).
- Não existe âncora (`#...`) em nenhuma página hoje. As novas são só acréscimo.
- Não há testes, workflow, `.gitignore` nem `docs/decisoes.md`.
- `shellcheck` não está instalado no Mac: roda só no Actions.

## Defeitos achados

Achados por leitura. Os marcados com (CI) ainda precisam ser confirmados rodando; a etapa 1 existe para isso.

### `scripts/dev-machine-setup/setup.sh`

| # | Linha | Defeito | Gravidade |
|---|---|---|---|
| D1 | 153-157, 372-373 | `pkg_install "..." bash -c "DEBIAN_FRONTEND=... apt-get install ..."` vira `sudo apt-get install -y bash -c "<texto>"`. O `-c` do apt-get é "arquivo de configuração", então o comando falha. O PHP nunca instala, e Composer e Laravel Installer (linhas 383-401) nunca são alcançados. **Confirmado no CI.** | alta |
| D2 | 721-731 | `run_module` desliga o `set -e` e as funções quase sempre terminam em `log_success`. Um passo que falha no meio não marca o módulo como falho: imprime sucesso falso e a retentativa do final quase nunca dispara. **Confirmado no CI** (container que não subiu e `nginx: command not found`, os dois com `[SUCCESS]`). Com módulo falho, o script ainda sai com 0. | alta |
| D3 | 177, 157, 479, 495, 526 | `apt-get upgrade/install` com a saída escondida pelo spinner e sem modo não interativo. Uma pergunta do dpkg ou do needrestart (Ubuntu 22.04) trava o script sem mostrar nada. | alta |
| D4 | 780 | `exec zsh` sempre, mesmo quando a pessoa escolheu "Não" para o ZSH. Sem zsh instalado o script termina com `exec: zsh: not found`. **Confirmado no CI**: código 127 no Ubuntu 24.04 e no Debian 12, código 0 no Ubuntu 22.04. | média |
| D5 | 33 | O trap de INT/TERM não sai do script. Ctrl+C só derruba o passo atual; o script segue para o próximo módulo e ainda retenta no final. | média |
| D6 | 431-446, 469-476 | `~/configs` aponta para `/etc/nginx/sites-available`, mas o Nginx do repositório oficial (nginx.org), que o próprio script instala, usa `/etc/nginx/conf.d` e não cria `sites-available`. O link nasce quebrado. **Confirmado no CI.** | média |
| D7 | 471-472 | `gpg --dearmor -o` sem `--yes`. Se a primeira execução parou depois de criar a chave e antes de criar a lista, a segunda fica esperando "Overwrite? (y/N)" atrás do spinner. | média |
| D8 | 413, 417 | `chown -R` em `/var/www/projects` a cada execução. Rodar de novo troca o grupo de tudo que já está lá (por exemplo `storage` com grupo `www-data`). | média |
| D9 | 281 | NVM instalado a partir de `HEAD` (branch em movimento). A documentação oficial manda fixar a tag; a atual é `v0.42.0` (conferido em `gh api repos/nvm-sh/nvm/releases/latest`). | média |
| D10 | 385 | Instalador do Composer baixado e executado como root sem conferir o hash, que a documentação oficial pede (`https://composer.github.io/installer.sig`). | média |
| D11 | 474 | Repositório do Nginx em `http://`. A documentação oficial usa `https://nginx.org/packages/...`. | baixa |
| D12 | 703-716, 681 | Rótulos velhos. Pela agenda oficial do Node: 23 e 25 e 20 já passaram do fim de vida, 24 está em manutenção, 26 é o LTS ativo. PHP 8.5 não é mais experimental. As opções ficam; só o rótulo é corrigido. | baixa |
| D13 | 236, 239, 413, 533 | Usa `$USER`, que pode não existir (container, cron). Com `set -u` o script aborta. | baixa |
| D14 | 20, 30, 47, 61, 97 | Escreve e lê em `/dev/tty` sem checar. Sem terminal o script morre sem dizer o motivo. | baixa |
| D15 | 558 | A URL do `docker-compose.yml` é fixa na `main`: não dá para testar o arquivo da branch. | baixa |
| D16 | 776 | A mensagem final cita sempre "MySQL · MinIO · Mailpit", mesmo se o Docker falhou. | baixa |
| D17 | 460, 484 | Achado no CI, só no Debian: o `PATH` do usuário comum não tem `/usr/sbin`, então `command -v nginx` e `nginx -v` falham. A mensagem sai `[SUCCESS] Nginx instalado: ... nginx: command not found` e a segunda execução tenta instalar de novo. | baixa |

### `docs/docker-compose.yml`

| # | Linha | Defeito |
|---|---|---|
| C1 | 37 | Volume `postgres_data` sem serviço. O Postgres saiu do arquivo no commit `f64f817`, o mesmo que criou a página dizendo que ele vem junto. |
| C2 | 14 | Achado no CI: a imagem `minio/minio` não existe mais no Docker Hub (`pull access denied ... repository does not exist`). O MinIO não sobe em nenhuma das três distros. Trocar de imagem é escolha do dono. |

### `scripts/deploy/setup.sh`

| # | Linha | Defeito | Gravidade |
|---|---|---|---|
| S1 | 141 | `corepack enable` direto. O Node 25 e os seguintes não trazem mais o corepack; com "Node 26" (primeira opção do menu) o script aborta aqui, depois de instalar tudo e antes de criar o projeto. **Confirmado no CI.** | alta |
| S2 | 116-121 | Remove com `purge` qualquer Apache instalado, inclusive um que já estava no servidor antes do script, apagando `/etc/apache2`. A página promete remover só o que veio como dependência do PHP. | alta |
| S3 | 244-251 | Se `nginx -t` falha, o link em `sites-enabled` fica. A config quebrada impede o próximo reload e o Nginx não sobe no próximo boot. | alta |
| S4 | 3, 110-131 | `export DEBIAN_FRONTEND=noninteractive` não atravessa o `sudo` (o sudoers do Ubuntu limpa o ambiente). Só vale quando o script roda como root. | média |
| S5 | 145-154, 268-272 | Nome do projeto, repositório, branch e domínio entram sem validação em caminho, `chown -R`, config do Nginx e `sed`. Um `/`, espaço, `&` ou `|` digitado errado gera pasta fora do lugar ou script de deploy corrompido. | média |
| S6 | 126 | Mesmo caso do D10 (Composer sem conferir hash). | média |
| S7 | 193, 206 | Supõe que `/etc/nginx/sites-available` existe. Com Nginx do nginx.org o `tee` falha, o script aborta com a estrutura já criada, e a nova tentativa para em "projeto já existe". | baixa |
| S8 | 98-108 | Rótulo velho: Node 20 já passou do fim de vida, 24 não é mais o "LTS atual". | baixa |
| S9 | 260 | Arquivo temporário do template nunca é apagado. | baixa |
| S10 | 111, 185 | Achado no CI: usa `ssh-keygen` sem instalar o cliente SSH, e o script de deploy usa `git` sem ninguém instalar. Em máquina mínima o setup aborta na linha 185 com a estrutura do projeto já criada, e a nova tentativa para em "ja existe". | média |

### `scripts/deploy/deploy.template.sh`

| # | Linha | Defeito | Gravidade |
|---|---|---|---|
| T1 | 33-70 | Deploy que falha no meio deixa a pasta da release em `releases/`. Ela conta como "mais nova" na limpeza (linhas 95-99) e empurra para fora uma release boa, que seria o caminho de volta. | alta |
| T2 | 66-67, 79, 85 | `sudo` fixo. O `setup.sh` trata o caso root sem sudo (linhas 9-12), o deploy não: num servidor só com root ele quebra. | média |
| T3 | 43-70 | Sem `umask 002`. Arquivo criado pelo usuário do deploy em `shared/storage` (por exemplo `laravel.log` num erro de migration) nasce sem escrita para o grupo, e o php-fpm depois não consegue escrever. (CI) | média |

### Página (`index.html`, `site/*.html`, `site/assets/*`)

| # | Onde | Defeito |
|---|---|---|
| P1 | `site/assets/app.js` 15-39, `style.css` 16-18 | Tailwind carregado em tempo de execução de `cdn.tailwindcss.com` (uso que o próprio Tailwind desaconselha fora de teste). A página fica invisível até o script de fora chegar (até 2 s) e sem JS não tem estilo nenhum. |
| P2 | `style.css` 1-10 | Só tema claro. |
| P3 | `index.html` 17, `app.js` 58, links do menu | Alvos de toque menores que 44 px (botão do menu com 34 px, "copiar" sem área). |
| P4 | `app.js` 76-86 | Menu do celular não fecha com Esc, não tem `aria-expanded` e os links ficam focáveis com o menu escondido. |
| P5 | `app.js` 60-69 | O retorno do "copiar" não é anunciado para leitor de tela. |
| P6 | `style.css` 31-34, tabelas com `min-w-[520px]` | Comando quebrado no meio da palavra (`word-break: break-all`); tabela com rolagem lateral em 320 px. |
| P7 | `app.js` 49-53 | Bolinhas de janela de Mac no bloco de código: cara de modelo pronto. |
| P8 | `index.html` 82 | Diz "padrão 24"; o menu abre com o cursor na primeira opção (Node 25). |
| P9 | `index.html` 85, `site/docker.html` 32, 40-53 | Diz que o Postgres vem no compose e ensina comandos para `postgres_container`, que não existe (C1). |
| P10 | `site/docker.html` 47-52 | `docker exec -t ... pg_dump/mysqldump > dump.sql` grava o dump com quebra de linha de terminal; `mysql -p` com `-i` pede senha sem terminal. |
| P11 | `site/docker.html` 56-58 | "Limpeza geral" apaga todos os volumes (dados) sem nenhum aviso. |
| P12 | `site/nginx.html` 44-46, 51, 53-56 | `ssl_protocols TLSv1 TLSv1.1` (aposentados pela RFC 8996) e sem TLSv1.3; cifra `3DES`; HSTS sem `always`; OCSP stapling, que a Let's Encrypt desligou em 2025. O mesmo stapling está em `site/deploy.html` 141, 146-147. |
| P13 | `site/nginx.html` 27-28, `site/deploy.html` 135-136 | `listen 443 ssl http2` é forma antiga a partir do Nginx 1.25.1 (a atual é `http2 on;`). Funciona, com aviso. Falta a nota. |
| P14 | `site/ssl.html` 19-25 | Emissão `--standalone` sem ganchos: a renovação automática falha com o Nginx no ar (porta 80 ocupada) e o certificado vence. "Renovar quando expirar" também está errado: a renovação é automática. |
| P15 | `site/zsh.html` 20, 25-36 | URL antiga `raw.github.com`; instala o Spaceship e ativa o `duellj`; `ln -s` falha na segunda vez. |
| P16 | `site/deploy.html` 38, 43 | "corepack (vem com o Node)" é falso do 25 em diante (S1); "rodar de novo não quebra nada" é falso para o mesmo nome de projeto (o script para com erro, por escolha). |
| P17 | `README.md` 10, 16, 24, `index.html` 65, 70, `site/deploy.html` | `curl -s` sem `-f`: num 404 o bash executa a página de erro. Trocar por `curl -fsSL`. |
| P18 | `docs/*.md` | Cópias velhas das páginas, com comando errado (`docker.md` 43, 53, 59: `mysql -U`, `mysql_dump`, `-d`). Publicadas em `/docs/*.html` e apontadas por "passo a passo no .md". |

### Repositório

- `.idea/` versionada (5 arquivos) e `settings.json` na raiz (pedaço de configuração do VS Code, JSON inválido, publicado em `/settings.json`).
- 36 commits antigos têm um e-mail pessoal no campo de autor (`git log --all --format='%ae'`). Não dá para tirar sem reescrever o histórico, o que este trabalho não faz. Vai para pendências.
- Nenhuma chave, token ou senha real no histórico. As senhas que aparecem são padrão de container de desenvolvimento (`root`, `minioadmin`).

## Decisões

Resumo; o registro fica em `docs/decisoes.md`.

1. **Onde provar os scripts.** Container Ubuntu limpo com systemd, dentro do runner. O runner puro já vem com PHP, Composer, Nginx, Apache, Docker e NVM, então quase todo passo cairia em "já instalado" e a prova não valeria.
2. **Como responder os menus no CI.** Um driver de pseudo-terminal em Python (só biblioteca padrão) que espera o texto e manda a tecla. Os scripts não ganham modo novo. Protótipo rodado no Mac contra um script de brinquedo (não os scripts do projeto): saiu `RESULT sel=2 mail=...`, `exit=0`.
3. **Jekyll fica.** `.nojekyll` derrubaria os endereços `/docs/*.html`. Entra um `_config.yml` só com `exclude`.
4. **CSS escrito à mão, sem Tailwind.** Regra do projeto: sem build.
5. **Tema com `color-scheme` + `light-dark()`.** Cada cor declarada uma vez.
6. **Menu do celular com o atributo `popover`.** Esc e clique fora vêm do navegador, sem JS.
7. **`docs/*.md` viram ponteiro para a página.** Uma fonte só.

## Desenho das telas

Ideia: caderno de bancada. A página é um roteiro numerado; o comando é o objeto principal, grande e sempre em bloco escuro de terminal, nos dois temas.

### Design system (`site/assets/style.css`)

Cores, declaradas uma vez com `light-dark(claro, escuro)`:

| Token | Claro | Escuro | Uso |
|---|---|---|---|
| `--bg` | `#FAF8F5` | `#151210` | fundo |
| `--surface` | `#FFFFFF` | `#1D1916` | cartão, menu |
| `--raise` | `#F1EDE7` | `#27211D` | código em linha, cabeçalho de tabela |
| `--line` | `#DDD5CA` | `#3A322C` | bordas |
| `--text` | `#3A3129` | `#D9D0C5` | texto |
| `--dim` | `#6B5E53` | `#A3978A` | texto de apoio |
| `--bright` | `#1F1812` | `#F6F0E8` | títulos |
| `--accent` | `#B8350C` | `#FF8A5B` | link, número do passo, foco |
| `--code-bg` | `#1F1A16` | `#221D19` | bloco de comando |
| `--code-text` | `#F1EAE0` | `#F1EAE0` | texto do bloco |

Os valores são ponto de partida: quem manda é o teste de contraste AA (axe) nos dois temas. Ajuste o tom, não o teste.

- `:root { color-scheme: light dark }`; `[data-theme="light"] { color-scheme: light }`; `[data-theme="dark"] { color-scheme: dark }`.
- Tipografia: JetBrains Mono (400, 500, 700) em título, rótulo e código; corpo na pilha do sistema (`system-ui, sans-serif`). Sai Inter e Space Grotesk: uma fonte de fora em vez de três. Corpo 17 px no celular e 18 px a partir de 768 px, linha 1,6. Código 15 px e 16 px. Nada abaixo de 14 px.
- Espaço em múltiplos de 4 px. Raio 6 px. Sem sombra decorativa.
- Foco: `outline: 2px solid var(--accent); outline-offset: 2px` em tudo que recebe foco.
- Movimento: só transição de cor (150 ms). `prefers-reduced-motion: reduce` zera.

Componentes:

- **Barra do topo** (até 1023 px): 56 px, fixa. Botão do menu (44×44), nome do site, botão de tema (44×44).
- **Menu**: `<nav id="nav" popover>` com os grupos Setup e Guias e o link do GitHub. No celular abre por `<button popovertarget="nav">`. De 1024 px em diante o CSS mostra o mesmo elemento como coluna fixa de 280 px, com o botão de tema no rodapé dela. Link 44 px de altura; página atual com `aria-current="page"` e barra de destaque.
- **Cabeçalho da página**: `h1`, uma frase, link "ver o script" quando houver.
- **Passo**: cada `h2` tem `id` fixo e número (`01`, `02`...) por contador CSS, em mono, cor de destaque.
- **Bloco de comando** (`.cb`, mesma marcação de hoje): faixa com o rótulo (`data-label`) à esquerda e botão "Copiar" à direita (44 px de altura). Rola por dentro quando o comando é longo; nunca quebra no meio da palavra e nunca faz a página rolar de lado. Sem bolinhas.
- **Lista de itens** (no lugar das tabelas): `<dl>` em duas colunas a partir de 640 px, empilhada abaixo.
- **Aviso** em três tons: nota, atenção, perigo (perigo para comando que apaga dado).
- **Cartões de opção** (os dois modos do deploy), **árvore de pastas**, **rodapé** com anterior e próximo.
- **Nesta página**: índice dos `h2`, montado pelo JS, fixo à direita de 1280 px em diante.

Grade:

- até 1023 px: uma coluna, margem de 16 px (20 px a partir de 375 px).
- 1024 a 1279 px: menu 280 px + conteúdo.
- 1280 px em diante: menu 280 px + conteúdo + índice 240 px. Conjunto com no máximo 1600 px, centralizado.
- Texto corrido com no máximo 75 caracteres por linha; bloco de comando, lista e árvore ocupam a largura toda da coluna. É isso que evita a coluna estreita perdida na tela.

JS (`site/assets/app.js`, carregado no `<head>` como hoje, sem dependência):

1. Primeira linha: lê `localStorage.theme` e grava em `document.documentElement.dataset.theme`, antes da primeira pintura.
2. Botão de tema: alterna claro e escuro a partir do tema em uso, grava em `localStorage.theme`, atualiza `aria-pressed` e o rótulo.
3. Botão de copiar em cada `.cb`: copia o `textContent` do `code`, mostra "Copiado" por 2 s e anuncia numa região `aria-live="polite"`.
4. Índice "Nesta página" a partir dos `h2[id]`.

Sem JS: a página segue o tema do sistema e fica inteira legível; somem o botão de tema, os de copiar e o índice.

### Telas

Sete páginas, mesmos endereços e mesmos títulos: `index.html` (Configurar máquina local), `site/deploy.html`, `site/zsh.html`, `site/ssh.html`, `site/docker.html`, `site/nginx.html`, `site/ssl.html`. Todas com a mesma casca; muda o miolo. Todo o conteúdo técnico de hoje fica, com as correções P8 a P17.

## Etapas

Cada etapa termina com commits pequenos (uma linha, `tipo: descrição`, em português) e, quando há workflow, com o run verde citado em `docs/decisoes.md` (número do run e resultado). Antes de cada push: `git remote -v` e `git branch --show-current`. Só a branch `work/redesign`, sem force.

### Etapa 1: bancada de teste dos scripts no Actions (o maior risco)

Risco: os scripts são interativos (menus por seta lendo `/dev/tty`, `sudo`, `exec zsh`), instalam serviços e precisam de máquina limpa com systemd. Se isso não rodar no Actions, nada do resto se prova.

Arquivos novos:

- `.github/workflows/scripts.yml`: dispara em `push` (com `paths` em `scripts/**`, `docs/docker-compose.yml`, `tests/scripts/**` e o próprio arquivo) e `workflow_dispatch`. Jobs:
  - `shellcheck`: `shellcheck -x` nos três scripts (o `shellcheck` já vem no runner Ubuntu).
  - `dev-setup`: matriz `ubuntu:24.04` e `ubuntu:22.04` (obrigatórios) e `debian:12` (com `continue-on-error`), `fail-fast: false`.
  - `deploy`: `ubuntu:24.04`, matriz de Node 24 e 26.
- `tests/scripts/Dockerfile`: imagem base da matriz + `systemd`, `sudo`, `curl`, `python3`, usuário comum `dev` com sudo sem senha. Sobe com `docker run -d --privileged --cgroupns=host` e systemd como processo 1; `/var/lib/docker` em volume, para o Docker de dentro funcionar.
- `tests/scripts/drive.py`: driver de pseudo-terminal, só biblioteca padrão (`pty`, `os`, `re`). Recebe o script e pares `texto esperado=>teclas`, espera cada texto, manda as teclas, grava a transcrição e devolve o código de saída. Tempo limite por espera. Base já provada:

  ```python
  pid, fd = pty.fork()
  if pid == 0:
      os.execvp('bash', ['bash', script])
  # laço: os.read(fd) até casar o texto esperado, depois os.write(fd, teclas)
  ```

- `tests/scripts/dev.sh` e `tests/scripts/deploy.sh`: rodam dentro do container, chamam o driver e fazem as conferências (lista nas etapas 2 e 3).

Comportamento: nesta etapa os scripts do projeto não mudam. O resultado esperado é vermelho nos pontos D1, D4, S1 e no que mais aparecer.

Fallback, se o Docker não subir dentro do container: o módulo Docker do script de máquina local passa a ser conferido num job à parte, direto no runner. Registrar em `docs/decisoes.md`.

Prova: run no Actions onde (a) o container sobe com systemd, (b) o driver atravessa todos os menus dos dois scripts, (c) a transcrição e o relatório do shellcheck ficam como artefato. A lista de falhas reais, com a linha da transcrição, entra em `docs/decisoes.md` e ajusta as etapas 2 e 3.

### Etapa 2: corrigir o script de máquina local

Arquivos: `scripts/dev-machine-setup/setup.sh`, `docs/docker-compose.yml`, `tests/scripts/dev.sh`.

Comportamento que fica igual: mesmas perguntas, mesma ordem dos módulos (pacotes, zsh, node, php, pastas, servidor web, docker, ssh), mesmos programas, mesmo tema `duellj`, mesmas pastas.

Correções:

- D1: instalar os pacotes PHP com `sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y ...`, sem passar pelo `pkg_install` com `bash -c`.
- D2: falha de qualquer passo marca o módulo como falho e entra na retentativa; nunca sucesso falso. Caminho sugerido: rodar cada módulo em subshell com `set -e` e trocar `wait "$pid"; exit_code=$?` por uma forma que não aborte antes de matar o spinner e mostrar o log. Conferir que nenhum módulo depende de variável criada por outro.
- D3: todo `apt-get` com `sudo env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a`.
- D4: no fim, `exec zsh` só se o zsh existe; senão, mensagem e saída 0.
- D5: `trap cleanup EXIT` e `trap 'exit 130' INT TERM`.
- D6: `~/configs` aponta para `sites-available` se a pasta existe, senão para `/etc/nginx/conf.d`.
- D7: `gpg --batch --yes --dearmor`.
- D8: `chown -R` só quando a pasta acabou de ser criada; se já existia, só a pasta, sem `-R`.
- D9: NVM pela tag fixa (conferir a última em `gh api repos/nvm-sh/nvm/releases/latest`).
- D10: instalador do Composer com conferência de hash, como na documentação oficial (getcomposer.org, "How do I install Composer programmatically?").
- D11: `https://nginx.org/packages/...`.
- D12: só os rótulos, conferidos em `https://raw.githubusercontent.com/nodejs/Release/main/schedule.json` e `https://www.php.net/supported-versions.php`.
- D13: `USER="${USER:-$(id -un)}"` no topo.
- D14: no início, se não há `/dev/tty`, erro claro e saída.
- D15: `COMPOSE_URL="${COMPOSE_URL:-<url de hoje>}"`, no mesmo molde do `BASE_URL` que já existe no deploy. O teste aponta para o arquivo da branch.
- D16: a linha dos containers só aparece se o módulo Docker passou.
- D17: procurar o Nginx também em `/usr/sbin` (por exemplo `PATH="$PATH:/usr/sbin"` no topo).
- C2: não há troca óbvia de imagem. Enquanto o dono não decide, o script avisa que o MinIO não subiu sem marcar sucesso falso; o teste confere MySQL e Mailpit e trata o MinIO à parte. Registrar em `docs/pendencias.md`.
- C1: tirar o volume órfão `postgres_data`. O Postgres não volta por conta própria (pendência).
- Avisos do shellcheck: corrigir. Onde for intencional, `# shellcheck disable=SCxxxx` com o motivo na linha.

Prova (`tests/scripts/dev.sh`, job `dev-setup`): duas execuções seguidas com as respostas ZSH sim, Nginx, PHP 8.4, Node 24, e-mail `ci@example.test`; na segunda, "Manter versão atual" no PHP. Depois de cada uma:

- `php -v` mostra 8.4; `composer --version`; `laravel --version`; `node -v` mostra 24 pelo NVM; `nginx -v`; `zsh` é o shell do usuário;
- `docker compose -f ~/database/docker-compose.yml ps` mostra os três serviços no ar;
- `~/projects` e `~/configs` são links que resolvem (`test -e`);
- a transcrição não tem `[ERROR]`, `Falha:` nem "Atenção manual".

Entre a primeira e a segunda: `~/.zshrc`, `~/.bashrc`, `~/.ssh/config`, `~/.ssh/id_ed25519.pub` e a lista de `/etc/apt/sources.list.d/` com o mesmo `sha256sum`.

Uma terceira execução curta com ZSH "Não" numa máquina sem zsh prova o D4 (saída 0).

Toda mudança de comportamento (D2, D4, D5, D6, D8) vai listada em `docs/pendencias.md`, seção "Comportamento que mudou".

### Etapa 3: corrigir o provisionamento e o deploy do servidor

Arquivos: `scripts/deploy/setup.sh`, `scripts/deploy/deploy.template.sh`, `tests/scripts/deploy.sh`.

Fica igual: os dois modos, as perguntas, PHP do apt, Node do nodesource, Nginx do apt, pnpm por corepack, estrutura `releases/shared/current`, 3 releases guardadas, `.env` copiado e não ligado, e a recusa em reusar um nome de projeto que já existe.

Correções:

- S1: se `corepack` não existe depois de instalar o Node, `npm install -g corepack` antes do `corepack enable` (conferir na documentação do pnpm, seção "Using Corepack").
- S2: guardar se havia Apache antes de instalar o PHP. Só remove se não havia. Se havia, avisa e não toca.
- S3: se `nginx -t` falha, remover o link de `sites-enabled` (o arquivo em `sites-available` fica para revisão), avisar e seguir.
- S4: `apt-get` com `$SUDO env DEBIAN_FRONTEND=noninteractive`.
- S5: validar antes de criar qualquer coisa. Projeto `^[A-Za-z0-9][A-Za-z0-9._-]*$`; repositório, branch e domínio só com os caracteres que cada um aceita. Erro claro, saída 1.
- S6: Composer com hash, igual ao D10.
- S7: se `/etc/nginx/sites-available` não existe, avisar e pular a config do site.
- S8: rótulos do menu de Node.
- S9: apagar o temporário do template.
- S10: `git` e `openssh-client` entram nas dependências base. Depois disso, tirar do `tests/scripts/deploy.sh` a instalação do `openssh-client`.
- T1: `trap` que apaga a pasta da release se o deploy falhar antes da troca do `current`.
- T2: mesma detecção de `SUDO` do `setup.sh`.
- T3: `umask 002` no início.
- Avisos do shellcheck, como na etapa 2.

Prova (`tests/scripts/deploy.sh`, job `deploy`, com Node 24 e 26):

1. `setup.sh` em instalação completa, projeto `demo`, domínio `demo.test`, repositório apontando para um repositório git local criado no próprio teste com `composer create-project laravel/laravel` e `npm install` (para existir lockfile). Saída 0.
2. `scripts/deploy-demo.sh` duas vezes: `current` muda de release; `curl -fsS -H 'Host: demo.test' http://127.0.0.1/` responde 200 pelo Nginx e pelo php-fpm.
3. Quatro deploys: sobram 3 pastas em `releases/`.
4. Deploy com uma migration quebrada: sai com erro, `current` não muda, a pasta da release que falhou some (T1), e o site segue respondendo 200.
5. `sudo -u www-data test -w` em cada arquivo de `shared/storage` (T3).
6. `setup.sh` de novo com o mesmo nome: saída 1 com "já existe", e o `sha256sum` da config do Nginx e do script de deploy não muda.
7. `setup.sh` em "apenas o projeto" com `demo2`: saída 0.
8. Nome de projeto `../x`: saída 1, e nenhuma pasta nova fora de `/var/www/projects`.
9. Com Apache instalado antes: continua instalado depois (S2).

Mudanças de comportamento (S2, S3, S5, T1, T3) em `docs/pendencias.md`.

### Etapa 4: página nova

Arquivos: `index.html`, `site/*.html` (6), `site/assets/style.css`, `site/assets/app.js`, `docs/*.md` (5), `README.md`, `_config.yml` (novo), `.github/workflows/site.yml` (novo), `tests/site/` (novo: `package.json`, `playwright.config.js`, `site.spec.js`).

Comportamento:

- Aplicar o design system e a grade da seção "Desenho das telas". Sem Tailwind, sem build, sem dependência no site. Classes e nomes em inglês, texto em português.
- Mesmos endereços e mesmos nomes de arquivo. `h2` ganham `id` fixo em kebab-case.
- Conteúdo: tudo que está hoje, mais as correções P8 a P17 e o que as etapas 2 e 3 mudaram nos scripts (rótulos de versão, corepack, o que é e o que não é repetível). Cada comando corrigido é conferido na documentação oficial (Docker, Nginx, Certbot, Let's Encrypt, Oh My Zsh, Node, PHP) e a fonte vai em `docs/decisoes.md`.
- `site/docker.html` recebe de volta os comandos soltos que só existem em `docs/docker.md` (parar, remover containers, imagens, volumes), com aviso de perigo no que apaga dado. Os comandos de Postgres ficam, com a nota de que o compose atual não traz o serviço.
- `docs/*.md`: cada um vira título + uma linha com o link para a página correspondente. O endereço `/docs/*.html` continua existindo. Antes de encolher, conferir linha a linha que a página tem tudo que o `.md` tinha.
- `_config.yml` só com `exclude`: `tests`, `scripts`, `docs/plano.md`, `docs/decisoes.md`, `docs/pendencias.md`, `README.md`. Conferir que `docs/docker-compose.yml` continua publicado.
- `README.md`: `curl -fsSL`.

Prova (`.github/workflows/site.yml`, dispara em `push` com `paths` do site e em `workflow_dispatch`):

- Job `pages`: `actions/jekyll-build-pages` (só o build, sem publicar) e conferência de que em `_site` existem todos os endereços da lista de "O que existe hoje" e não existem `docs/plano.html`, `docs/decisoes.html`, `tests/`.
- Job `screens`: `python3 -m http.server` na raiz e Playwright em Chromium, Firefox e WebKit. Para cada uma das 7 páginas, nas larguras 320, 375, 768, 1024, 1440 e 1920 px, nos temas claro e escuro: `scrollWidth <= clientWidth` (sem rolagem lateral) e foto da página inteira guardada como artefato.
- Uma vez por navegador:
  - sem escolha gravada, o tema segue `prefers-color-scheme` (emulado claro e escuro);
  - clicar no botão troca o tema, e a escolha continua depois de recarregar e em outra página;
  - cada botão "Copiar" manda para a área de transferência exatamente o texto do bloco (`navigator.clipboard.writeText` trocado por um registrador no teste);
  - todo botão e todo link do menu tem pelo menos 44×44 px;
  - Tab chega ao menu, ao botão de tema e aos botões de copiar, com contorno visível; no celular o menu abre e fecha com Esc;
  - com `reducedMotion: 'reduce'` não há transição;
  - axe (`@axe-core/playwright`, só no teste) sem violação séria ou crítica, nos dois temas;
  - todo link interno responde 200 e toda âncora apontada existe;
  - com JS desligado, o `h1` e os blocos de comando continuam visíveis.

Esperar com `gh run watch <id> -R edsuuu/Linux-Devlopment -i 30`, baixar com `gh run download` para uma pasta criada com `mktemp -d /private/tmp/Linux-Devlopment-XXXXXX`, olhar as fotos com a ferramenta de leitura e apagar a pasta pelo caminho por extenso. Nenhum navegador no Mac.

### Etapa 5: fechamento

Arquivos: `README.md`, `docs/pendencias.md`, `docs/decisoes.md`, `.gitignore` (novo), `.idea/` (sai do versionamento).

- Revisão das telas: olhar as fotos das 7 páginas em 320, 768, 1440 e 1920 px, nos dois temas e nos três navegadores. Procurar texto miúdo, coluna perdida, bloco cortado, contraste fraco, cara de modelo. Corrigir e rodar de novo.
- `README.md`: o que o repositório é, os três comandos (`curl -fsSL`), link da página, como rodar os testes (os dois workflows).
- `.gitignore` com `.idea/` e `node_modules/`; `git rm -r --cached .idea`.
- `docs/pendencias.md` completo: comportamento que mudou (etapas 2 e 3) e o que ficou para o dono decidir:
  - Postgres voltar ou não ao compose;
  - portas do compose abertas em todas as interfaces com senha padrão (sugestão: `127.0.0.1:3306:3306`);
  - `mysql:8.0` fora de suporte desde abril de 2026 e `minio/minio` fora do Docker Hub (C2, provado no CI): qual imagem ou programa entra no lugar;
  - opções de Node com fim de vida ainda no menu e menus diferentes entre os dois scripts;
  - `dnf`, `pacman` e `zypper` são detectados mas o script só funciona com `apt`;
  - Nginx do nginx.org roda como usuário `nginx`, e o socket do php-fpm é do `www-data`;
  - `settings.json` na raiz (sugestão: apagar);
  - e-mail pessoal no autor de 36 commits antigos;
  - deploy interrompido no `setup.sh` não pode ser retomado com o mesmo nome;
  - o ramo pnpm do deploy não apaga `node_modules`, o ramo npm apaga;
  - fontes ainda vêm do Google Fonts (sugestão: hospedar junto).
- Varredura final no diff da branch (`git diff main...work/redesign`): nenhum caminho da pasta pessoal do Mac, e-mail, nome completo, chave ou token.

Prova: os dois workflows verdes no último commit da branch, com o número de cada run em `docs/decisoes.md`; `git status` limpo; `git log main..work/redesign --format='%an %ae %s'` só com a identidade do projeto e mensagens de uma linha.

## O que não foi testado neste plano

Nada foi executado além de: leitura do repositório, `gh api .../pages`, `curl` nos endereços publicados, consulta à agenda do Node, às versões do PHP e à última tag do NVM, e o protótipo do driver de pseudo-terminal contra um script de brinquedo. Os defeitos marcados com (CI) e todas as correções estão por provar.

# Decisões

Uma entrada por decisão cara de desfazer: opções, escolha, motivo. O plano está em `docs/plano.md`.

## 1. Onde provar os scripts

- Opções: (a) direto no runner do Actions; (b) container Ubuntu limpo com systemd dentro do runner; (c) container simples, sem systemd.
- Escolha: (b).
- Motivo: o runner já traz PHP, Composer, Nginx, Apache, Docker e NVM, então (a) testaria quase só o caminho "já instalado". (c) não tem `systemctl`, e o deploy depende de recarregar Nginx e php-fpm.
- Se o Docker não subir dentro do container, o módulo Docker é conferido num job à parte, direto no runner.

## 2. Como responder os menus no CI

- Opções: (a) variáveis de ambiente que pulam as perguntas; (b) `script` com as teclas enfileiradas; (c) driver de pseudo-terminal que espera o texto e manda a tecla.
- Escolha: (c), em Python, só biblioteca padrão.
- Motivo: (a) cria um modo novo nos scripts só para o teste. Em (b) um processo filho (apt, instalador) pode engolir as teclas da fila. (c) testa o script como a pessoa usa.
- Protótipo: rodado no Mac contra um script de brinquedo com menu por seta, um filho lendo a entrada e uma pergunta em `/dev/tty`. Resultado: `RESULT sel=2 mail=dev@example.test`, `exit=0`. Os scripts do projeto não foram executados no Mac.

## 3. Jekyll continua ligado

- Opções: (a) `.nojekyll`; (b) manter o build legado e excluir arquivos por `_config.yml`.
- Escolha: (b).
- Motivo: `/docs/ssh.html`, `/docs/docker.html` e os outros existem hoje porque o Jekyll converte os `.md`. Com (a) todos viram 404.

## 4. CSS à mão, sem Tailwind

- Opções: (a) manter o Tailwind pelo CDN; (b) Tailwind com build; (c) CSS próprio com variáveis.
- Escolha: (c).
- Motivo: (a) deixa a página invisível até um script de fora carregar. (b) quebra a regra de não ter build. São sete páginas com a mesma casca; um arquivo de CSS resolve.

## 5. Tema com `color-scheme` e `light-dark()`

- Opções: (a) dois blocos de variáveis (media query + atributo); (b) `light-dark()`.
- Escolha: (b).
- Motivo: cada cor é declarada uma vez e a troca manual é só mudar `color-scheme` pelo atributo `data-theme`. Custo: navegador anterior a 2024 não entende.

## 6. Menu do celular com `popover`

- Opções: (a) gaveta com JS, como hoje; (b) `<dialog>`; (c) atributo `popover`.
- Escolha: (c).
- Motivo: Esc e clique fora vêm do navegador, sem JS. No desktop o CSS mostra o mesmo elemento como coluna fixa.

## 7. `docs/*.md` viram ponteiro

- Opções: (a) corrigir os `.md` e manter duas cópias; (b) reduzir cada `.md` a um link para a página.
- Escolha: (b).
- Motivo: as cópias já divergiram e os `.md` têm comando errado. O endereço `/docs/*.html` continua existindo.

## 8. Regras que ficam como estão

- O `setup.sh` do deploy recusa nome de projeto que já existe. É escolha do dono; o texto da página é que passa a dizer isso.
- Versões oferecidas nos menus, programas instalados e ordem dos módulos não mudam. Só rótulo errado é corrigido.

## 9. Bancada de teste dos scripts: resultado da etapa 1

Run de referência: [51868845258](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51868845258), commit `558cd56`. O primeiro foi o 51868407563. Os dois vermelhos, como esperado: os scripts ainda não foram corrigidos.

- O container sobe com systemd como processo 1 nas três distros. O Docker de dentro funciona com `--privileged --cgroupns=host` e MySQL e Mailpit sobem, então o job à parte no runner não foi preciso.
- `/var/lib/containerd` também é volume, porque o Docker atual guarda as imagens lá.
- O roteiro com ZSH "Não" roda em container próprio (`no-zsh`), já que precisa de máquina sem zsh.
- O driver espera a opção marcada (`› Node 24`) antes do Enter. Se o menu mudar, o teste para em vez de escolher outra coisa.
- Transcrições, conferências (`checks.txt`) e relatório do shellcheck ficam como artefato do run.

Falhas reais (linha da transcrição entre parênteses):

| Defeito | Onde apareceu | Evidência |
|---|---|---|
| D1, confirmado | `full`, nas três distros, nas duas execuções | `full-1.log` do Ubuntu 24.04 (74-75): `W: Unable to read DEBIAN_FRONTEND=noninteractive apt-get install -y php8.4 ... File name too long`. Falha de novo na retentativa (115-119). Sem PHP, Composer e Laravel. |
| D4, confirmado | `no-zsh`, nas três distros | `no-zsh.log` do Ubuntu 24.04 (128): `setup.sh: line 780: exec: zsh: not found`. Código 127 no Ubuntu 24.04 e no Debian 12; código 0 no Ubuntu 22.04. |
| S1, confirmado | `deploy`, Node 26 | `full.log` (29): `sudo: corepack: command not found`. Sai com 1 antes de perguntar o nome do projeto. Com Node 24 passa inteiro. |
| D2, confirmado | `full` e `no-zsh` | O MinIO não sobe (96) e o módulo termina em `[SUCCESS] Docker pronto`. O script sai com 0 mesmo com "Atenção manual necessária: php". |
| D6, confirmado | `full`, nas três distros | `~/configs` aponta para `/etc/nginx/sites-available`, que não existe. |
| C2, novo | todos os jobs `dev-setup` | `pull access denied for minio/minio, repository does not exist or may require 'docker login'`. O registro do quay.io também recusa o acesso anônimo a `minio/minio`. |
| D17, novo | `full`, Debian 12 | `full-1.log` (84): `[SUCCESS] Nginx instalado: ... line 484: nginx: command not found`. |
| S10, novo | `deploy`, os dois Nodes, run 51868407563 | `full.log` do Node 24 (última linha): `setup.sh: line 185: ssh-keygen: command not found`, código 127. `git` também não está na máquina depois do setup. |

Para exercitar o que vem depois da linha 185, o `deploy.sh` do teste instala o `openssh-client` antes e registra a falta como falha.

O shellcheck não achou nenhum erro, só dois avisos: SC2088 na linha 565 e SC2024 na 575 do script de máquina local. O resto é nível `info`; o SC2317 (código inalcançável) é falso, as funções são chamadas pelo nome.

O que o CI não mostrou: nenhum travamento por pergunta escondida do apt (D3) nestas imagens. O D3 continua valendo para máquina com pacote alterado à mão ou com needrestart, que as imagens não trazem. A segunda execução não mudou `.zshrc`, `.bashrc`, `.ssh/config`, a chave nem a lista de repositórios.

## 10. Script de máquina local: resultado da etapa 2

Run de referência: [51870635742](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51870635742), commit `0cddf49`.

- `ubuntu:24.04`, `ubuntu:22.04` e `debian:12` verdes nos dois roteiros (`full`, com duas execuções seguidas, e `no-zsh`). O shellcheck do script está limpo.
- Ainda vermelho no mesmo run: os jobs do script de servidor (`deploy` e shellcheck de `scripts/deploy`), que são da etapa 3.
- **MinIO continua fora do ar** (C2). O teste não o conta como falha: imprime `PENDENTE` com o erro do Docker e confere que o script avisou que só ele não subiu. Se a imagem voltar ou for trocada, a mesma conferência passa a mostrar `OK`.
- O shellcheck virou uma matriz por pasta, para cada script ter o próprio resultado.

Escolhas:

- Cada módulo roda num subshell com `set -e` (`run_isolated`). Alternativa: `|| return 1` em cada linha, que alguém esquece na próxima mudança.
- Container que não sobe é aviso com o nome e o motivo, não falha do módulo. Se fosse falha, todo mundo veria "Atenção manual necessária: docker" por causa do MinIO, mesmo com o resto certo.
- O repositório novo do apt passa por uma função só (`add_apt_repo`), que tira a lista se o `apt-get update` falhar.
- `nvm` fixo em `v0.42.0`. Para atualizar, trocar a versão em `install_nvm`.

Além do fluxo normal, o CI prova: download que falha vira módulo falho com código 1; Ctrl+C sai com 130 sem seguir para o próximo módulo; sem terminal o script sai com erro claro; link antigo de `~/configs` é refeito; o grupo de um projeto que já existia não muda.

Não provado: arquivo de configuração alterado à mão durante um `apt-get upgrade` (D3), hash errado do Composer (D10, só o caminho certo rodou), WSL e outras respostas dos menus (Apache, PHP 8.5 e 8.3, outros Nodes).

Fontes: `Release/schedule.json` do projeto nodejs, `php.net/supported-versions.php`, página "How do I install Composer programmatically?" do getcomposer.org, `nginx.org/en/linux_packages.html` e a última versão publicada em `nvm-sh/nvm`.

## 11. Scripts de servidor: resultado da etapa 3

Run de referência: [51871776306](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51871776306), commit `41017fe`. Todos os jobs verdes. O MinIO segue fora do ar e aparece como `PENDENTE` nos jobs `dev-setup` (C2).

Roteiros do job `deploy`, em Ubuntu 24.04:

- `clean`, Node 24 e Node 26, com usuário comum: instalação completa, quatro deploys de um Laravel novo, deploy com migration quebrada, conserto, instalação completa de novo com o mesmo nome, só o projeto, respostas inválidas, config que o Nginx recusa e Nginx sem `sites-available`.
- `existing`, Node 24, só root e sem `sudo`, com Apache no ar: instalação completa duas vezes e um deploy depois de trocar o Apache pelo Nginx, como o aviso manda.

Escolhas:

- Os testes de deploy rodam com `umask 022`, o de um servidor comum. O Laravel de exemplo guarda sessão e banco sqlite em `shared/storage`, então a resposta 200 também prova que o php-fpm escreve lá.
- O aviso "para testar sem MySQL" do deploy passou a pedir também o `DB_DATABASE` em `shared/storage`. Dentro da release o banco some na limpeza e o php-fpm não escreve nele.
- A pasta da release é criada com `mkdir` antes do `trap`. Se já existir, o deploy para sem apagar a que está lá.
- Corepack por `npm install -g corepack` só quando o comando não existe. O README do projeto diz que ele vem com o Node "up to (but not including) 25.0.0".

Defeitos achados nesta etapa, por leitura, e corrigidos:

- S11: no Debian, `/usr/sbin` não está no PATH do usuário e o script diria que o Nginx não está instalado (é o D17 deste script). O CI do servidor só roda em Ubuntu.
- S12: a senha do `sudo` era pedida dentro do spinner, que escreve por cima do pedido. Agora é pedida antes.
- S13: download do nodesource que falhava virava sucesso, e o Node instalado seria o da distro.

Não provado: Debian no servidor, `sudo` com senha, hash errado do Composer, deploy com `pnpm-lock.yaml`, clone por SSH e Apache vindo como dependência do PHP (não acontece no Ubuntu 24.04).

Fontes: `Release/schedule.json` do projeto nodejs, README do `nodejs/corepack`, documentação do pnpm 10 (seção "Using Corepack") e página "How do I install Composer programmatically?" do getcomposer.org.

## 12. Página nova: resultado da etapa 4

Run de referência: [51875655477](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51875655477). Todos os jobs verdes: `pages`, `guides` e `screens` nos três navegadores, com 158 testes em cada um e 84 fotos por navegador (7 páginas, 6 larguras, 2 temas).

Desenho (muda o que o plano sugeria como ponto de partida):

- A cor do terminal do Ubuntu manda na página: a cabeça de cada página e todo bloco de comando são berinjela, nos dois temas, e o laranja é a cor de ação. O bege com ferrugem do plano é o visual de muita página pronta.
- O colchete laranja à esquerda de cada comando é o do prompt do tema duellj, o que o script instala.
- Ubuntu Sans e Ubuntu Sans Mono no lugar da JetBrains Mono, hospedadas em `site/assets/fonts` (47 KB as duas, só letras latinas e traços de árvore). Nada mais vem de fora do site. A licença (UFL 1.0) pede que a versão reduzida leve "derivative" no nome, por isso o nome comprido no CSS.
- Número no `h2` só em ZSH e SSL, que são uma sequência. Nas outras páginas o número não diria nada.
- O botão de tema tem texto fixo ("Tema escuro") e muda só o `aria-pressed`. Trocar os dois faria o leitor de tela anunciar o contrário.
- A página de um guia não aponta mais para o `.md`, que agora aponta para ela.
- `tests/site/guides.sh` não estava no plano: tira os comandos do HTML e roda, para a prova ser do que está publicado.

Comandos corrigidos e a fonte de cada um:

| Onde | O que mudou | Fonte |
|---|---|---|
| Início, deploy, README | `curl -fsSL` no lugar de `curl -s`: num 404 o bash não executa a página de erro | manual do curl, opção `--fail` |
| Início, deploy | Versões de Node e PHP com a data de fim de suporte | `Release/schedule.json` do projeto nodejs; `php.net/supported-versions.php` |
| Deploy | O corepack não vem mais com o Node 26 | README do `nodejs/corepack`: "up to (but not including) 25.0.0" |
| Nginx, deploy | Só TLS 1.2 e 1.3 | RFC 8996; `nginx.org/en/docs/http/ngx_http_ssl_module.html#ssl_protocols` |
| Nginx | Cifras da lista intermediária 6.0, sem 3DES, com `ssl_prefer_server_ciphers off` | `ssl-config.mozilla.org/guidelines/latest.json` |
| Nginx | Sem `ssl_dhparam`: a lista nova não tem cifra DHE | `ngx_http_ssl_module.html#ssl_dhparam` |
| Nginx, deploy | Sem OCSP stapling, `resolver` e `ssl_trusted_certificate`, que só serviam a ele | letsencrypt.org, "OCSP Service Has Reached End of Life" (06/08/2025) |
| Nginx | HSTS com `always` | `nginx.org/en/docs/http/ngx_http_headers_module.html#add_header` |
| Nginx | Nota do `http2 on;`, de 1.25.1 em diante. O `listen ... http2` fica porque o Nginx do Ubuntu 24.04 é o 1.24 | `ngx_http_v2_module.html#http2` e `ngx_http_core_module.html#listen` |
| Nginx | Remover o site de exemplo e ativar com link, `nginx -t` e reload. Sem isso o Nginx recusa dois `default_server` | provado em `tests/site/guides.sh` |
| SSL | Emissão com `--pre-hook` e `--post-hook`, ganchos para certificado antigo, `renew --dry-run` | documentação do Certbot, "Renewing certificates" e "Setting up automated renewal" |
| SSL | Certbot pelo snap com o link em `/usr/local/bin` | `certbot.eff.org/instructions` (Nginx, snap) |
| ZSH | Endereço `raw.githubusercontent.com` | README do `ohmyzsh/ohmyzsh` |
| ZSH | Spaceship separado, com `ZSH_THEME="spaceship"` e `ln -sf` | README do `spaceship-prompt/spaceship-prompt` |
| ZSH | Syntax highlighting por último | `INSTALL.md` do `zsh-users/zsh-syntax-highlighting` |
| Docker | Dump do MySQL sem `-t` e com a senha do container | página da imagem `mysql` no Docker Hub, "Creating database dumps" |
| Docker | Importar com `--default-character-set=utf8mb4`. Sem isso, um dump sem `SET NAMES` entra com os acentos estragados (`aÃ§Ã£o`) | provado em `tests/site/guides.sh`, com e sem a opção |
| Docker | Importar e exportar em blocos separados. Juntos, um só "Copiar" sobrescrevia o `dump.sql` | decisão desta etapa |
| Docker | `up -d mysql mailpit`: com o MinIO na lista o comando para | provado em `tests/site/guides.sh` |
| Docker | Grupo `docker` só vale na próxima sessão | docs.docker.com, "Linux post-installation steps" |
| SSH | Pergunta do e-mail ligada por `&&`, para o `read` não engolir a linha colada em seguida; `ssh-copy-id` e `User`, que faltavam para entrar no servidor | manuais do OpenSSH (`ssh-copy-id`, `ssh_config`) |

A instalação do Docker continua gravando `docker.list`, igual ao script. A documentação atual usa `docker.sources`; os dois formatos valem, e ter um de cada na mesma máquina duplica o repositório.

Do `.md` antigo do Nginx não vieram: `text/js` e `application/x-javascript` (nomes antigos de tipo) e o `include` comentado de um arquivo que não existe no repositório.

Defeitos que os testes acharam na página nova, já corrigidos: o espaço à direita do bloco mudava com o `tabindex` e realimentava o `ResizeObserver` (só o WebKit acusou), e copiar dois blocos seguidos apagava o aviso do segundo para o leitor de tela.

Não provado: emissão e renovação de certificado (precisam de domínio público), o guia de SSH, os comandos de apagar tudo do Docker, as linhas de PowerShell e o Pages de verdade, que só publica da `main`.

## 13. Fechamento: resultado da etapa 5

Runs de referência, todos os jobs verdes:

- `site.yml`: [51878819473](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51878819473), no commit `3c43aac`, o último que mexe na página ou nos testes dela.
- `scripts.yml`: [51877237682](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51877237682), no commit `21b824c`. Depois dele nada mudou em `scripts/` nem no compose; em `tests/scripts/` só entrou a nova tentativa do curl, explicada abaixo.

Um commit não consegue citar o número do próprio run, que só existe depois do push. Os do último commit saem com `gh run list -R edsuuu/Linux-Devlopment -b work/redesign`. O `scripts.yml` só dispara sozinho quando os scripts mudam; para os outros commits ele roda com `gh workflow run scripts.yml --ref work/redesign`.

Fotos olhadas: as 7 páginas em 320, 768, 1440 e 1920 px, nos dois temas, no Chromium, no Firefox e no WebKit. O que apareceu e foi corrigido:

| Defeito | Correção |
|---|---|
| O comando de instalação aparecia cortado em toda largura; em 320 px só dava para ler o começo | Comando de uma linha quebra e aparece inteiro. Bloco de várias linhas continua com rolagem, porque a quebra confundiria onde cada linha termina |
| A quebra deixava um `-` sozinho no fim da linha, ou um `)` sozinho na última | `line-break: anywhere`, como o terminal faz, e `text-wrap: balance`. Hoje só abaixo de 768 px (seção 14) |
| Itens de duas linhas do índice lateral grudavam no vizinho | Mais espaço entre os itens |
| `nginx -t`, `npm ci` e `php -v` partiam no meio da frase no computador | Não quebram de 768 px para cima |
| Caminho comprido partia no meio de um nome em 320 px | Ponto de quebra depois da barra. O texto copiado não muda |

O teste "comando de uma linha aparece inteiro em 320 px" cobre o primeiro item em cada página.

No run 51878166422 o job `guides` falhou por um erro 503 passageiro do GitHub ao baixar o instalador do Oh My Zsh, e o run foi cancelado. O teste do guia agora tenta de novo; o comando da página não mudou.

No run 51879457753, 11 dos 12 jobs passaram e `dev-setup (ubuntu:24.04, no-zsh)` falhou pelo mesmo motivo: 503 ao baixar o instalador do NVM. O script tentou de novo sozinho e terminou certo, mas o teste reprova qualquer erro na transcrição. A máquina de teste agora tem `retry = 5` no `.curlrc`. Os scripts não mudaram, então quem os roda conta só com a nova tentativa que eles já fazem no fim.

Fontes das pendências novas: aviso de fim de suporte e notas da versão 8.0 em mysql.com; `Release/schedule.json` do nodejs; API do Docker Hub, que responde 404 para `minio/minio`; repositório `minio/minio` no GitHub, arquivado.

A lista do que não foi testado está em [pendencias.md](pendencias.md).

## 14. Correções da revisão

Runs de referência, todos os jobs verdes: `scripts.yml` [51880679219](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51880679219) e `site.yml` [51881044547](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51881044547).

| Defeito | Correção | Prova |
|---|---|---|
| Toda execução com ZSH reescrevia tema e plugins no `~/.zshrc`; com `plugins` em várias linhas, o arquivo ficava com erro de sintaxe | O `sed` só troca os valores que o Oh My Zsh grava ao instalar, e o script avisa quando não mexeu. `--follow-symlinks`, porque o `sed -i` trocaria por arquivo comum um `.zshrc` que é link | `dev.sh full` nas três distros: a segunda execução encontra outro tema, plugins em várias linhas e o `.zshrc` como link; o hash não muda e `zsh -n` passa |
| O setup do servidor sobrescrevia um site do Nginx com o nome do projeto | Com domínio informado, para com código 1 antes de criar qualquer pasta | `deploy.sh clean`: arquivo em `sites-available`, link quebrado em `sites-enabled`, e o mesmo nome sem domínio |
| Falha no Debian 12 não reprovava o workflow | Sem `continue-on-error` | os dois jobs de Debian passam |
| Comando partia no meio da palavra em tela larga | De 768 px para cima, quebra só depois de espaço ou de barra | `site.spec.js`, de 768 a 1920 px de 32 em 32, nos três navegadores |

A quebra normal do CSS não bastou na última linha: o Chromium partia `curl -` / `fsSL` e `ins` / `tall.sh` ([run 51880679213](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51880679213)). Por isso o `app.js` marca os pontos de quebra com `<wbr>`. O texto copiado não muda.

O guia do ZSH tinha o mesmo `sed` nos plugins e ganhou a mesma trava. O do tema ficou: ali a pessoa escolhe o tema de propósito.

## 15. Revisão final

Runs de referência, no commit `f9cceae`, o último de código, todos os jobs verdes: `scripts.yml` [51885137083](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51885137083) e `site.yml` [51885138421](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51885138421).

| Defeito | Correção | Prova |
|---|---|---|
| Um aviso só para tema e plugins do `~/.zshrc`, errado quando só um dos dois tinha sido preservado | Um aviso para cada um | `dev.sh full`: nenhum preservado, os dois, só o tema e só os plugins |
| O CI não rodava Ubuntu 26.04 nem Debian 13 | Os dois entraram na matriz, nos dois roteiros | jobs `dev-setup` |
| PHP não instalava no Ubuntu 26.04 | Repositório `packages.sury.org`, o mesmo do Debian | `dev.sh full` nas três versões do Ubuntu |
| Código curto dentro de `dd` partia no meio em tela larga | A regra de `p` e `li` vale para `dd` de 768 px para cima | `site.spec.js`, de 768 a 1920 px de 32 em 32, nos três navegadores |

O PHP no 26.04 tinha duas causas, uma atrás da outra:

- O `apt` recusava a chave antiga do PPA: `untrusted public key algorithm: rsa1024` ([run 51883145177](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51883145177)).
- Com a chave atual, `E: Unable to locate package php8.4-cli` ([run 51883726132](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51883726132)). A lista de pacotes do PPA para o 26.04 está vazia, e a descrição dele no Launchpad diz que está congelado e que os pacotes saem agora em `packages.sury.org/php`.

Opções: (a) usar o repositório novo só no 26.04; (b) usar em todo Ubuntu. Escolha: (b), porque o PPA também não recebe mais correção no 22.04 e no 24.04, e o script fica com um caminho só. O repositório tem o 8.3, o 8.4 e o 8.5 para as cinco distribuições; o CI instala só o 8.4.

A lista de extensões do PHP na página de deploy não cabia sem quebrar e virou dois códigos. Com `<wbr>` depois do espaço, o Firefox e o WebKit não quebravam.

## 16. Pendências do MinIO, do Node e do ZSH

Runs de referência, no commit `84cce0b`, todos os jobs verdes: `scripts.yml` [51971347253](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51971347253) e `site.yml` [51971347228](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51971347228).

| Defeito | Correção | Prova |
|---|---|---|
| ZSH que só instala na segunda tentativa deixava o terminal sem Node e sem Laravel | As linhas do NVM e do Composer saíram dos módulos para `add_shell_paths`, chamada também depois das retentativas | `dev.sh zsh-retry`, que faz o primeiro download do Oh My Zsh falhar: três conferências falham no [run 51971102696](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51971102696), sem a correção, e passam no run de referência |
| Menus ofereciam Node sem suporte, e o da máquina local não tinha o 26 | 26, 24 e 22 nos dois, com "manter a versão atual" para quem já tem Node | `dev.sh full` mantém o 20, que saiu do menu; `dev.sh no-zsh` instala o 26; `deploy.sh` repete a instalação sem tocar no Node |

- **Retentar `node` e `php`**, como a pendência sugeria, baixaria tudo de novo para gravar duas linhas. A função não baixa nada e não repete linha que já existe.
- **Criar o `~/.zshrc` antes** não resolve: o instalador do Oh My Zsh guarda o arquivo que encontra com outro nome e cria um novo.
- **O 24 continua recomendado** e já marcado no servidor. O 26 virou LTS em 10/2026.
- **MinIO sem mudança no compose** (C2). Nenhum registro oficial publica a versão aberta, e a imagem oficial que resta, o AIStor, exige licença por pessoa. O detalhe está em [pendencias.md](pendencias.md).

Fontes: `nodejs.org/dist/index.json` e `Release/schedule.json` do projeto nodejs; API de registro do Docker Hub, do quay.io e do ECR público; README do `minio/minio`; página de instalação em container do AIStor em `docs.min.io`.

## 17. Manter só a versão que serve

Run de referência, no commit `8ef2968`, com todos os jobs verdes: `scripts.yml` [51989394954](https://github.com/edsuuu/Linux-Devlopment/actions/runs/51989394954).

| Defeito | Correção | Prova |
|---|---|---|
| Os dois scripts ofereciam manter qualquer Node instalado, e o de máquina local, qualquer PHP | A opção só aparece se a versão instalada não for anterior à mais antiga do menu: Node 22 e PHP 8.3. Senão, uma frase diz o motivo e o menu mostra só as versões para instalar | `dev.sh full`: Node 20 recusado e trocado pelo 24, PHP 8.2 simulado recusado; `deploy.sh existing`: Node 18 do Ubuntu recusado e trocado pelo 24 |

- **O mínimo sai do próprio menu.** Quando uma versão sair dele, o mínimo muda junto. Isto troca a escolha da seção 16, que deixava manter uma versão fora do menu.
- **O Node diz a própria versão.** O padrão do NVM pode ser um apelido, como `lts/*` ou `system`, que não dá para comparar. Se o padrão aponta para uma versão que não está instalada, não há o que manter e a opção não aparece.
- **A comparação está nos dois scripts.** Cada um é baixado sozinho, então não há arquivo comum. No de máquina local, PHP e Node usam a mesma função, `can_keep`.
- **Node 23 e 25** passam no mínimo e podem ser mantidos, embora já estejam sem suporte.
- Nginx, Apache, Docker e Composer não têm essa opção: se já existem, os scripts não mexem neles.

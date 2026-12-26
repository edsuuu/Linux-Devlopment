# Pendências

O que mudou de comportamento e o que espera uma decisão do dono. Os códigos (D2, C2...) são os das tabelas de `docs/plano.md`.

## Comportamento que mudou

### Script de máquina local (`scripts/dev-machine-setup/setup.sh`)

- **D2, falha aparece como falha.** Antes um passo que falhava no meio terminava em `[SUCCESS]`. Agora o módulo para no primeiro passo que falha, é retentado uma vez no final e, se falhar de novo, aparece em "Atenção manual necessária". Nesse caso o letreiro "SETUP COMPLETE" não é impresso e, sem ZSH, o script sai com código 1. Consequência: um repositório quebrado que já estava na máquina faz o `apt-get update` falhar e o módulo de pacotes aparece como falho.
- **D2, container que não sobe** não derruba o módulo Docker: o script avisa qual foi, mostra o motivo e a linha final lista só os containers que estão no ar (D16).
- **D2, lista de repositório** (PHP, Nginx, Docker) sai de `/etc/apt/sources.list.d` se o `apt-get update` falhar logo depois de ela entrar, para não travar os próximos passos.
- **D3, apt sem perguntas.** Num pacote atualizado, arquivo de configuração alterado à mão é mantido.
- **D4, ZSH.** Quem respondeu "Não" e não tem zsh termina no shell de sempre, com uma mensagem e código 0.
- **ZSH, tema e plugins.** Só os valores que o Oh My Zsh grava ao instalar (`robbyrussell` e `plugins=(git)`) viram `duellj` e os dois plugins. Antes toda execução reescrevia as duas linhas, apagava a escolha da pessoa e, com `plugins` em várias linhas, deixava o `~/.zshrc` com erro de sintaxe. O que a pessoa já tinha mudado fica, com um aviso para o tema e outro para os plugins, que diz como ligar os dois à mão.
- **PHP no Ubuntu vem de `packages.sury.org`**, o mesmo repositório que o script já usava no Debian e do mesmo autor. O PPA `ondrej/php` está congelado e vazio no Ubuntu 26.04. Numa máquina que já tem o PPA, a troca só acontece quando a pessoa escolhe uma versão no menu; "Manter versão atual" não mexe no repositório.
- **D5, Ctrl+C sai do script** (código 130). Antes só pulava o passo atual. Um `apt-get` que já estava rodando termina sozinho em segundo plano.
- **D6, `~/configs`** aponta para `/etc/nginx/sites-available` se a pasta existe, senão para `/etc/nginx/conf.d`. O link quebrado de uma execução antiga é refeito.
- **D8, `/var/www/projects`.** Só a própria pasta tem o dono ajustado. O que está dentro não muda mais.
- **Agente SSH.** O script não abre mais um `ssh-agent`. A chave tem o nome padrão e não tem senha, então o `ssh` a usa direto.
- **D14, sem terminal** (cron, pipe) o script sai com erro claro em vez de morrer calado.
- **D12, rótulos** de PHP e Node mostram até quando vai o suporte.
- **Menu do Node só com as LTS em suporte**: 26, 24 e 22. Quem já tem uma versão padrão no NVM vê primeiro "Manter versão atual", que deixa o Node como está.
- **Manter só o que serve.** "Manter versão atual" aparece se o PHP for 8.3 ou mais novo e o Node for 22 ou mais novo, as versões mais antigas de cada menu. Abaixo disso o script diz o motivo e mostra só as versões para instalar. Quem precisa do PHP antigo escolhe "Pular instalação do PHP". O Node antigo continua no NVM, mas deixa de ser o padrão.
- **ZSH que só instala na segunda tentativa** não deixa mais o terminal sem Node e sem Laravel. As linhas do NVM e do Composer são conferidas de novo depois das retentativas, quando o `~/.zshrc` já existe.

### Scripts de servidor (`scripts/deploy/setup.sh` e `scripts/deploy/deploy.template.sh`)

- **S2, Apache que já estava no servidor fica.** Antes era removido com `purge`, junto com `/etc/apache2`. Agora o script avisa e não toca nele. Consequência: com o Apache na porta 80 o Nginx é instalado mas não sobe, e o script diz o comando para trocar um pelo outro. Apache que vier só como dependência do PHP continua sendo removido.
- **S3, config de Nginx recusada** pelo `nginx -t` não fica habilitada: o link sai de `sites-enabled`, o arquivo continua em `sites-available` e o erro do Nginx aparece na tela. O script segue e termina com código 0.
- **S5, respostas validadas.** Nome de projeto, repositório, branch e domínio com caractere fora do esperado param o script com código 1, antes de criar qualquer pasta. Nome de projeto: só letras, números, ponto, hífen e sublinhado, começando por letra ou número. Mais de um domínio, separado por espaço, continua valendo.
- **Projeto com o mesmo nome de um site do Nginx.** Se foi informado um domínio e já existe `/etc/nginx/sites-available/<projeto>` ou `/etc/nginx/sites-enabled/<projeto>`, o script para com código 1 antes de criar qualquer pasta. Antes o arquivo era sobrescrito sem cópia. Sem domínio o projeto é criado e o Nginx não é tocado.
- **S7, Nginx sem `sites-available`** (o pacote do nginx.org): o script avisa e pula a config do site. Antes abortava no meio.
- **S10, `git` e `openssh-client`** entram nas dependências base, porque os próprios scripts usam os dois.
- **T1, deploy que falha** antes da troca do `current` apaga a pasta da própria release. Para investigar, o que resta é a saída do terminal e o `laravel.log`. Uma migration que já rodou não é desfeita.
- **T3, `umask 002` no deploy.** Todo arquivo que o deploy cria nasce com escrita para o grupo, inclusive o código da release.
- **Nginx parado** não derruba mais o script no fim: vira aviso, e o script de deploy é gerado.
- **Menu do Node** oferece 26, 24 e 22. Num servidor que já tem npm e Node 22 ou mais novo em `/usr/bin`, a primeira opção é "Manter a versao atual", que não troca o repositório nem o pacote. Com Node mais antigo, o script diz o motivo e mostra só as versões para instalar.

Script de deploy já gerado em servidor antigo não muda sozinho: ele é uma cópia do modelo. Para receber T1, T2 e T3 precisa ser gerado de novo.

### Página

- **`/scripts/...` sai do Pages.** Hoje `edsuuu.github.io/Linux-Devlopment/scripts/deploy/setup.sh` e o do script de máquina local respondem 200, e com o `_config.yml` novo passam a 404. Nada no repositório aponta para eles: os comandos usam o `raw.githubusercontent.com`. Se alguém guardou esse endereço, basta tirar `scripts` do `exclude`.
- **Tema duellj e Spaceship** viraram duas opções no guia do ZSH. Antes o guia instalava o Spaceship e ativava o duellj.
- **Guia do Docker** sobe só MySQL e Mailpit, por causa do MinIO (C2).

## Para o dono decidir

### Docker (`docs/docker-compose.yml`)

- **C2, MinIO não sobe para ninguém.** Nenhum registro oficial publica mais a versão aberta, conferido pela API de cada um em 26/12/2026: `minio/minio` recusa o acesso anônimo no Docker Hub e no `quay.io`, não existe no ECR público, e o README oficial diz que agora ela é distribuída só como código-fonte. O que a MinIO ainda publica é o `quay.io/minio/aistor/minio`, outro produto, que não roda sem um arquivo de licença pedido no site por cada pessoa. O compose continua como estava. Opções: imagem mantida por terceiros (`pgsty/minio`, `chainguard/minio`; a `alpine/minio` não é atualizada desde 10/2025), o AIStor com licença, outro servidor S3, ou tirar do compose.
- **`mysql:8.0` sem suporte.** A 8.0.46, de abril de 2026, foi a última. A MySQL recomenda ir para a 8.4 ou a 9.7, as duas LTS. Trocar a imagem atualiza os dados do volume na primeira subida e não tem volta, por isso a cópia vem antes. Comando para a 8.4, ainda não testado:

  ```bash
  cd ~/database \
    && sudo docker exec mysql_container sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --all-databases --routines --events' > mysql-8.0.sql \
    && sed -i 's/mysql:8.0/mysql:8.4/' docker-compose.yml \
    && sudo docker compose up -d mysql
  ```

  Para quem instalar daqui em diante, o mesmo `sed` vale para `docs/docker-compose.yml`.
- **Postgres** voltar ou não ao compose. O arquivo só tinha o volume dele, sem o serviço, e a página antiga dizia que ele vinha junto. O volume saiu, a página diz que o serviço não vem e os comandos de Postgres do guia ficaram.
- **Portas abertas para a rede.** As portas do compose valem em todas as interfaces, com senha de exemplo (`root`). Quem estiver na mesma rede entra no banco. A página avisa. Para deixar só na própria máquina, em quem já instalou (o mesmo `sed` vale para `docs/docker-compose.yml`), comando ainda não testado:

  ```bash
  cd ~/database \
    && sed -i -E 's/- "([0-9]+:[0-9]+)"/- "127.0.0.1:\1"/' docker-compose.yml \
    && sudo docker compose up -d mysql mailpit
  ```

### Versões nos menus

- **PHP 8.3** continua com o rótulo "recomendado", mas só recebe correção de segurança. O 8.5 é o que tem suporte por mais tempo dos três.

### Script de máquina local

- **`dnf`, `pacman` e `zypper`** são detectados, mas o script só funciona com `apt`: os nomes dos pacotes e os repositórios são de Debian e Ubuntu. Tirar a detecção ou completar o suporte. A página e o README já dizem que precisa de `apt`.
- **Nginx e PHP-FPM com usuários diferentes.** O Nginx do nginx.org roda como `nginx`, e o socket do php-fpm é do `www-data`. Um site PHP nessa máquina responde 502 até o `nginx` entrar no grupo `www-data` ou o `user` do `nginx.conf` mudar. Visto só por leitura.

### Scripts de servidor

- **Setup que para no meio** não pode ser retomado com o mesmo nome: a pasta já existe e o nome é recusado. É a regra atual, mantida. Até decidir, a saída é apagar a pasta do projeto que ficou pela metade e, se já tiver sido criada, a config dele em `sites-available` e `sites-enabled`.
- **pnpm deixa `node_modules` na release.** O ramo npm do deploy apaga a pasta depois do build, o ramo pnpm não. São três releases guardadas, cada uma com a sua. Pode ser de propósito, para projeto com SSR.
- **Arquivo criado pelo php-fpm** em `shared/storage` nasce sem escrita para o grupo, então o usuário do deploy pode não conseguir limpar cache ou escrever no mesmo log. Visto só por leitura. Resolver exige mexer no serviço do php-fpm (`UMask=0002`).
- **`unzip`** não é instalado no servidor. O Composer funciona sem ele, mas avisa que perde a permissão de execução dos arquivos dos pacotes.

### Página

- **HSTS com subdomínios.** O guia do Nginx manda o navegador usar só HTTPS por dois anos, também nos subdomínios. Foi mantido, com aviso na página.
- **Navegador anterior a 2024** não entende `light-dark()` nem `popover`: a página perde as cores do tema e o menu do celular. O texto continua legível.

### Repositório

- **`settings.json` na raiz** é configuração do VS Code, não é usado por nada aqui e é publicado no Pages. Sugestão: apagar.
- **E-mail pessoal** no campo de autor de 36 commits antigos da `main`. Tirar exige reescrever o histórico e forçar o envio, e quem já clonou continua com a cópia. Os commits novos usam o endereço `noreply` do GitHub.

## Não testado

- Certificado: emissão e renovação, que precisam de um domínio público.
- Guia de SSH, comandos de PowerShell, instalação do Docker pela página e os comandos de apagar tudo do Docker.
- Máquina local: WSL, Apache, PHP 8.5 e 8.3, instalar o Node 22 pelo menu, hash errado do Composer e arquivo de configuração alterado à mão durante o `apt-get upgrade`.
- Servidor: Debian, `sudo` com senha, projeto com `pnpm-lock.yaml`, clone por SSH, hash errado do Composer e Apache vindo como dependência do PHP.
- O Pages de verdade, que só publica da `main`. O CI prova o build do Jekyll.

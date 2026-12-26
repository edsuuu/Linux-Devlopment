# Pendências

O que mudou de comportamento e o que espera uma decisão do dono. Os códigos (D2, C2...) são os das tabelas de `docs/plano.md`.

## Comportamento que mudou

### Script de máquina local (`scripts/dev-machine-setup/setup.sh`)

- **D2, falha aparece como falha.** Antes um passo que falhava no meio terminava em `[SUCCESS]`. Agora o módulo para no primeiro passo que falha, é retentado uma vez no final e, se falhar de novo, aparece em "Atenção manual necessária". Nesse caso o letreiro "SETUP COMPLETE" não é impresso e, sem ZSH, o script sai com código 1. Consequência: um repositório quebrado que já estava na máquina faz o `apt-get update` falhar e o módulo de pacotes aparece como falho.
- **D2, container que não sobe** não derruba o módulo Docker: o script avisa qual foi, mostra o motivo e a linha final lista só os containers que estão no ar (D16).
- **D2, lista de repositório** (PHP, Nginx, Docker) sai de `/etc/apt/sources.list.d` se o `apt-get update` falhar logo depois de ela entrar, para não travar os próximos passos.
- **D3, apt sem perguntas.** Num pacote atualizado, arquivo de configuração alterado à mão é mantido.
- **D4, ZSH.** Quem respondeu "Não" e não tem zsh termina no shell de sempre, com uma mensagem e código 0.
- **D5, Ctrl+C sai do script** (código 130). Antes só pulava o passo atual. Um `apt-get` que já estava rodando termina sozinho em segundo plano.
- **D6, `~/configs`** aponta para `/etc/nginx/sites-available` se a pasta existe, senão para `/etc/nginx/conf.d`. O link quebrado de uma execução antiga é refeito.
- **D8, `/var/www/projects`.** Só a própria pasta tem o dono ajustado. O que está dentro não muda mais.
- **Agente SSH.** O script não abre mais um `ssh-agent`. A chave tem o nome padrão e não tem senha, então o `ssh` a usa direto.
- **D14, sem terminal** (cron, pipe) o script sai com erro claro em vez de morrer calado.
- **D12, rótulos** de PHP e Node mostram até quando vai o suporte. As opções são as mesmas.

### Scripts de servidor (`scripts/deploy/setup.sh` e `scripts/deploy/deploy.template.sh`)

- **S2, Apache que já estava no servidor fica.** Antes era removido com `purge`, junto com `/etc/apache2`. Agora o script avisa e não toca nele. Consequência: com o Apache na porta 80 o Nginx é instalado mas não sobe, e o script diz o comando para trocar um pelo outro. Apache que vier só como dependência do PHP continua sendo removido.
- **S3, config de Nginx recusada** pelo `nginx -t` não fica habilitada: o link sai de `sites-enabled`, o arquivo continua em `sites-available` e o erro do Nginx aparece na tela. O script segue e termina com código 0.
- **S5, respostas validadas.** Nome de projeto, repositório, branch e domínio com caractere fora do esperado param o script com código 1, antes de criar qualquer pasta. Nome de projeto: só letras, números, ponto, hífen e sublinhado, começando por letra ou número. Mais de um domínio, separado por espaço, continua valendo.
- **S7, Nginx sem `sites-available`** (o pacote do nginx.org): o script avisa e pula a config do site. Antes abortava no meio.
- **S10, `git` e `openssh-client`** entram nas dependências base, porque os próprios scripts usam os dois.
- **T1, deploy que falha** antes da troca do `current` apaga a pasta da própria release. Para investigar, o que resta é a saída do terminal e o `laravel.log`. Uma migration que já rodou não é desfeita.
- **T3, `umask 002` no deploy.** Todo arquivo que o deploy cria nasce com escrita para o grupo, inclusive o código da release.
- **Nginx parado** não derruba mais o script no fim: vira aviso, e o script de deploy é gerado.

Script de deploy já gerado em servidor antigo não muda sozinho: ele é uma cópia do modelo. Para receber T1, T2 e T3 precisa ser gerado de novo.

### Página

- **`/scripts/...` sai do Pages.** Hoje `edsuuu.github.io/Linux-Devlopment/scripts/deploy/setup.sh` e o do script de máquina local respondem 200, e com o `_config.yml` novo passam a 404. Nada no repositório aponta para eles: os comandos usam o `raw.githubusercontent.com`. Se alguém guardou esse endereço, basta tirar `scripts` do `exclude`.
- **Tema duellj e Spaceship** viraram duas opções no guia do ZSH. Antes o guia instalava o Spaceship e ativava o duellj.
- **Guia do Docker** sobe só MySQL e Mailpit, por causa do MinIO (C2).

## Para o dono decidir

- **C2, MinIO não sobe para ninguém.** A imagem `minio/minio` saiu do Docker Hub e o projeto parou de publicar binários e imagens da versão aberta. O compose continua com ela, porque a troca é escolha do dono: imagem mantida por terceiros (`pgsty/minio`, `chainguard/minio`, `alpine/minio`), outro servidor S3, ou tirar do compose.
- **Node 26**, o LTS ativo, não está no menu. Node 20, 23 e 25, sem suporte, continuam nele.
- **PHP 8.3** continua com o rótulo "recomendado", mas só recebe correção de segurança. O 8.5 é o que tem suporte por mais tempo dos três.
- **Projeto com o mesmo nome de um site do Nginx.** O `setup.sh` do servidor escreve em `/etc/nginx/sites-available/<projeto>` sem olhar se já existe um arquivo lá. Um site feito à mão com esse nome é sobrescrito. Sugestão: parar com erro.
- **Setup que para no meio** não pode ser retomado: a pasta já existe e o nome é recusado. É a regra atual, mantida.
- **Arquivo criado pelo php-fpm** em `shared/storage` nasce sem escrita para o grupo, então o usuário do deploy pode não conseguir limpar cache ou escrever no mesmo log. Visto só por leitura. Resolver exige mexer no serviço do php-fpm (`UMask=0002`).
- **`unzip`** não é instalado no servidor. O Composer funciona sem ele, mas avisa que perde a permissão de execução dos arquivos dos pacotes.
- **HSTS com subdomínios.** O guia do Nginx manda o navegador usar só HTTPS por dois anos, também nos subdomínios. Foi mantido, com aviso na página.

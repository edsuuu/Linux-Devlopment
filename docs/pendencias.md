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

## Para o dono decidir

- **C2, MinIO não sobe para ninguém.** A imagem `minio/minio` saiu do Docker Hub e o projeto parou de publicar binários e imagens da versão aberta. O compose continua com ela, porque a troca é escolha do dono: imagem mantida por terceiros (`pgsty/minio`, `chainguard/minio`, `alpine/minio`), outro servidor S3, ou tirar do compose.
- **Node 26**, o LTS ativo, não está no menu. Node 20, 23 e 25, sem suporte, continuam nele.
- **PHP 8.3** continua com o rótulo "recomendado", mas só recebe correção de segurança. O 8.5 é o que tem suporte por mais tempo dos três.

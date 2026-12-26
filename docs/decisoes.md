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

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

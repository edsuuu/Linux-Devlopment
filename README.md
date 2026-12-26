# Linux Development

Dois scripts e cinco guias para deixar o Linux pronto: um script configura a máquina de desenvolvimento, o outro prepara um servidor para projetos Laravel.

**Página com os comandos e os guias: https://edsuuu.github.io/Linux-Devlopment/**

## Máquina local

Instala o que você escolher entre ZSH, Node.js, PHP, Nginx ou Apache, Docker com bancos de desenvolvimento, pastas de projeto e chave SSH. Precisa de uma distribuição com `apt`.

### Ubuntu ou WSL

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/edsuuu/Linux-Devlopment/main/scripts/dev-machine-setup/setup.sh)
```

### Debian ou sistema mínimo, ainda sem curl

```bash
sudo apt-get update && sudo apt-get install -y curl && bash <(curl -fsSL https://raw.githubusercontent.com/edsuuu/Linux-Devlopment/main/scripts/dev-machine-setup/setup.sh)
```

## Servidor de deploy (Laravel)

Instala PHP, Composer, Node.js, Nginx e pnpm, cria as pastas do projeto e gera o script que publica sem tirar o site do ar.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/edsuuu/Linux-Devlopment/main/scripts/deploy/setup.sh)
```

## O que tem em cada pasta

| Pasta | Conteúdo |
|---|---|
| `scripts/` | Os dois scripts de instalação e o modelo do script de deploy |
| `index.html`, `site/` | A página, em HTML, CSS e JS puros, publicada da `main` pelo GitHub Pages |
| `docs/` | O `docker-compose.yml` dos bancos, as decisões e as pendências do projeto |
| `tests/` | Os testes dos scripts e da página |

## Testes

Rodam no GitHub Actions, em dois workflows. Cada um dispara sozinho quando um arquivo dele muda; as transcrições e as fotos das telas ficam como artefato do run.

- **`scripts.yml`**: shellcheck e os scripts de verdade em containers limpos com systemd. O de máquina local roda duas vezes seguidas em Ubuntu 26.04, 24.04 e 22.04 e em Debian 13 e 12. O de servidor roda em Ubuntu 24.04 e faz deploys de um Laravel novo.
- **`site.yml`**: build do Pages, comandos dos guias e a página em Chromium, Firefox e WebKit, de 320 a 1920 px, nos dois temas.

Para rodar os dois à mão, use o botão "Run workflow" na aba Actions ou o [GitHub CLI](https://cli.github.com):

```bash
gh workflow run scripts.yml -R edsuuu/Linux-Devlopment --ref main
gh workflow run site.yml -R edsuuu/Linux-Devlopment --ref main
```

Não rode os testes de `tests/scripts/` no seu computador: eles instalam programas e mudam a configuração da máquina, e foram feitos para o container do Actions.

Só as telas, na sua máquina, com Node.js 24:

```bash
cd tests/site
npm install
npx playwright install --with-deps
npx playwright test
```

O que mudou de comportamento e o que espera decisão está em [docs/pendencias.md](docs/pendencias.md). O motivo das escolhas está em [docs/decisoes.md](docs/decisoes.md).

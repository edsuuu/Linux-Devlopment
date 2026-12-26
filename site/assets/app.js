const root = document.documentElement;

try {
    root.dataset.theme = localStorage.theme || '';
} catch {
    root.dataset.theme = '';
}

const systemDark = matchMedia('(prefers-color-scheme: dark)');

function isDark() {
    return root.dataset.theme ? root.dataset.theme === 'dark' : systemDark.matches;
}

function setupTheme() {
    const buttons = document.querySelectorAll('.theme-btn');
    const sync = () => buttons.forEach(button => button.setAttribute('aria-pressed', isDark()));

    buttons.forEach(button => {
        button.hidden = false;
        button.addEventListener('click', () => {
            root.dataset.theme = isDark() ? 'light' : 'dark';
            sync();

            try {
                localStorage.theme = root.dataset.theme;
            } catch (error) {
                console.warn('O navegador não deixou guardar o tema.', error);
            }
        });
    });

    systemDark.addEventListener('change', sync);
    sync();
}

// Marca onde o comando pode quebrar: depois de espaço ou de barra. Sozinho, o navegador parte "-fsSL" no hífen.
function splitWords(code) {
    const parts = code.textContent.split(/(?<=\s|\w\/)/).flatMap(part => {
        const word = document.createElement('span');
        word.textContent = part;
        return [word, document.createElement('wbr')];
    });
    code.replaceChildren(...parts);
}

function setupCodeBlocks() {
    const status = document.createElement('p');
    status.className = 'sr-only';
    status.setAttribute('aria-live', 'polite');
    document.body.append(status);

    document.querySelectorAll('.cb').forEach(block => {
        const pre = block.querySelector('pre');
        const code = pre.querySelector('code');
        const button = document.createElement('button');
        button.type = 'button';
        button.textContent = 'Copiar';

        button.addEventListener('click', async () => {
            try {
                await navigator.clipboard.writeText(code.textContent);
                button.textContent = 'Copiado';
                status.textContent = 'Copiado';
            } catch {
                getSelection().selectAllChildren(code);
                button.textContent = 'Use Ctrl+C';
                status.textContent = 'Não deu para copiar. O texto ficou selecionado: use Ctrl+C.';
            }

            setTimeout(() => { button.textContent = 'Copiar'; }, 2000);
        });

        block.prepend(button);
        if (!code.textContent.includes('\n')) {
            block.classList.add('one-line');
            splitWords(code);
        }

        new ResizeObserver(() => {
            pre.tabIndex = pre.scrollWidth > pre.clientWidth ? 0 : -1;
        }).observe(pre);
    });
}

function setupPageIndex() {
    const list = document.createElement('ul');

    document.querySelectorAll('.content h2[id]').forEach(heading => {
        const link = document.createElement('a');
        link.href = `#${heading.id}`;
        link.textContent = heading.textContent;

        const item = document.createElement('li');
        item.append(link);
        list.append(item);
    });

    const title = document.createElement('h2');
    title.id = 'nesta-pagina';
    title.textContent = 'Nesta página';

    const index = document.createElement('nav');
    index.className = 'toc';
    index.setAttribute('aria-labelledby', title.id);
    index.append(title, list);
    document.querySelector('main').append(index);
}

document.addEventListener('DOMContentLoaded', () => {
    setupTheme();
    setupCodeBlocks();
    setupPageIndex();
});

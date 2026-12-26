const { test, expect } = require('@playwright/test');
const { AxeBuilder } = require('@axe-core/playwright');

const PAGES = ['index', 'site/deploy', 'site/zsh', 'site/ssh', 'site/docker', 'site/nginx', 'site/ssl'];
const WIDTHS = [320, 375, 768, 1024, 1440, 1920];
const THEMES = ['light', 'dark'];
const BACKGROUND = { light: 'rgb(250, 248, 249)', dark: 'rgb(23, 14, 20)' };

const phone = { width: 375, height: 800 };
const desktop = { width: 1440, height: 900 };

const background = page => page.evaluate(() => getComputedStyle(document.body).backgroundColor);
const visibleThemeButton = page => page.locator('.theme-btn:visible');

test.beforeEach(async ({ page }) => {
    page.on('pageerror', error => { throw error; });
});

for (const name of PAGES) {
    test.describe(name, () => {
        for (const theme of THEMES) {
            for (const width of WIDTHS) {
                test(`sem rolagem lateral, ${width} px, ${theme}`, async ({ page }, info) => {
                    await page.emulateMedia({ colorScheme: theme });
                    await page.setViewportSize({ width, height: width < 768 ? 800 : 1000 });
                    await page.goto(`/${name}.html`);
                    await page.evaluate(() => document.fonts.ready);
                    await page.screenshot({
                        path: `shots/${info.project.name}/${name.replace('/', '-')}-${width}-${theme}.jpg`,
                        type: 'jpeg',
                        quality: 75,
                        fullPage: true,
                    });

                    const size = await page.evaluate(() => [document.documentElement.scrollWidth, document.documentElement.clientWidth]);
                    expect(size[0]).toBeLessThanOrEqual(size[1]);
                });
            }

            for (const viewport of [phone, desktop]) {
                test(`axe, ${viewport.width} px, ${theme}`, async ({ page }) => {
                    await page.emulateMedia({ colorScheme: theme });
                    await page.setViewportSize(viewport);
                    await page.goto(`/${name}.html`);
                    const { violations } = await new AxeBuilder({ page }).analyze();
                    const serious = violations.filter(({ impact }) => ['serious', 'critical'].includes(impact));
                    expect(serious.map(({ id, nodes }) => `${id}: ${nodes.map(node => node.html).join(' | ')}`)).toEqual([]);
                });
            }
        }

        test('botão Copiar entrega o texto do bloco', async ({ page }) => {
            await page.addInitScript(() => {
                Object.defineProperty(navigator, 'clipboard', {
                    value: { writeText: async text => { window.copied = text; } },
                });
            });
            await page.goto(`/${name}.html`);

            const blocks = await page.locator('.cb').all();
            expect(blocks.length).toBeGreaterThan(0);

            for (const block of blocks) {
                await block.getByRole('button', { name: 'Copiar' }).click();
                expect(await page.evaluate(() => window.copied)).toBe(await block.locator('code').textContent());
                await expect(block.getByRole('button')).toHaveText('Copiado');
                await expect(page.locator('[aria-live="polite"]')).toHaveText('Copiado');
            }
        });

        test('comando de uma linha aparece inteiro em 320 px', async ({ page }) => {
            await page.setViewportSize({ width: 320, height: 800 });
            await page.goto(`/${name}.html`);
            const cut = await page.locator('.cb pre').evaluateAll(blocks => blocks
                .filter(pre => !pre.textContent.trim().includes('\n') && pre.scrollWidth > pre.clientWidth)
                .map(pre => pre.textContent));
            expect(cut).toEqual([]);
        });

        test('comando de uma linha não parte palavra de 768 px para cima', async ({ page }) => {
            await page.setViewportSize({ width: 768, height: 900 });
            await page.goto(`/${name}.html`);
            await page.evaluate(() => document.fonts.ready);

            const broken = new Set();
            for (let width = 768; width <= 1920; width += 32) {
                await page.setViewportSize({ width, height: 900 });
                const found = await page.locator('.cb.one-line code').evaluateAll(codes => codes.flatMap(code => {
                    const text = code.textContent;
                    const walker = document.createTreeWalker(code, NodeFilter.SHOW_TEXT);
                    const tops = [];
                    while (walker.nextNode()) {
                        for (let index = 0; index < walker.currentNode.length; index++) {
                            const range = document.createRange();
                            range.setStart(walker.currentNode, index);
                            range.setEnd(walker.currentNode, index + 1);
                            tops.push(range.getBoundingClientRect().top);
                        }
                    }

                    return tops.flatMap((top, index) => {
                        const before = text.slice(0, index);
                        const after = text.slice(index);
                        const split = /\w$/.test(before) && /^\w/.test(after);
                        const looseHyphen = /\s-+$/.test(before);
                        return index > 0 && top > tops[index - 1] + 5 && (split || looseHyphen)
                            ? [`${before.slice(-15)}|${after.slice(0, 15)}`]
                            : [];
                    });
                }));
                found.forEach(place => broken.add(`${width} px: ${place}`));
                const cut = await page.locator('.cb.one-line pre').evaluateAll(blocks => blocks
                    .filter(pre => pre.scrollWidth > pre.clientWidth)
                    .map(pre => pre.textContent));
                cut.forEach(command => broken.add(`${width} px, cortado: ${command}`));
            }
            expect([...broken]).toEqual([]);
        });

        test('código no meio do texto não quebra nem passa da coluna de 768 px para cima', async ({ page }) => {
            await page.setViewportSize({ width: 768, height: 900 });
            await page.goto(`/${name}.html`);
            await page.evaluate(() => document.fonts.ready);

            const broken = new Set();
            for (let width = 768; width <= 1920; width += 32) {
                await page.setViewportSize({ width, height: 900 });
                const found = await page.locator('.content :is(p, li, dd) code').evaluateAll(codes => codes
                    .filter(code => (code.getClientRects().length > 1 && !code.querySelector('wbr'))
                        || code.getBoundingClientRect().right > code.closest('p, li, dd').getBoundingClientRect().right + 1)
                    .map(code => code.textContent));
                found.forEach(text => broken.add(`${width} px: ${text}`));
            }
            expect([...broken]).toEqual([]);
        });

        test('alvos de toque com 44 px', async ({ page }) => {
            for (const viewport of [{ width: 320, height: 800 }, desktop]) {
                await page.setViewportSize(viewport);
                await page.goto(`/${name}.html`);
                if (viewport !== desktop) {
                    await page.getByRole('button', { name: 'Menu' }).click();
                }

                const small = await page.evaluate(() => [...document.querySelectorAll('button, nav a, .topbar a, .source')]
                    .filter(element => element.checkVisibility())
                    .map(element => ({ text: element.textContent.trim(), box: element.getBoundingClientRect() }))
                    .filter(({ box }) => Math.min(box.width, box.height) < 43.99)
                    .map(({ text, box }) => `${text} ${box.width}x${box.height}`));
                expect(small).toEqual([]);
            }
        });

        test('Tab alcança tudo com contorno visível', async ({ page, browserName }) => {
            await page.setViewportSize(desktop);
            await page.goto(`/${name}.html`);
            await page.evaluate(() => {
                window.reached = new Set();
                window.noOutline = [];
                document.addEventListener('focusin', ({ target }) => {
                    window.reached.add(target);
                    const { outlineStyle, outlineWidth } = getComputedStyle(target);
                    if (outlineStyle === 'none' || parseFloat(outlineWidth) < 2) {
                        window.noOutline.push(target.outerHTML.slice(0, 120));
                    }
                });
            });

            const targets = '.nav a, .nav .theme-btn, .cb button, .toc a';
            const total = await page.locator('a, button, pre').count();
            for (let step = 0; step <= total; step++) {
                await page.keyboard.press(browserName === 'webkit' ? 'Alt+Tab' : 'Tab');
            }

            const missed = await page.evaluate(selector => [...document.querySelectorAll(selector)]
                .filter(element => !window.reached.has(element))
                .map(element => element.textContent.trim()), targets);
            expect(missed).toEqual([]);
            expect(await page.evaluate(() => window.noOutline)).toEqual([]);
        });

        test('sem JavaScript continua legível', async ({ browser }) => {
            const context = await browser.newContext({ javaScriptEnabled: false });
            const page = await context.newPage();
            await page.goto(`/${name}.html`);
            await expect(page.locator('h1')).toBeVisible();
            for (const block of await page.locator('.cb code').all()) {
                await expect(block).toBeVisible();
            }
            await expect(visibleThemeButton(page)).toHaveCount(0);
            await context.close();
        });

        test('links internos e âncoras existem', async ({ page, request, baseURL }) => {
            await page.goto(`/${name}.html`);
            const links = await page.evaluate(() => [...document.querySelectorAll('a[href], link[rel="stylesheet"], script[src]')]
                .map(element => element.href || element.src));

            for (const link of new Set(links.filter(href => href.startsWith(baseURL)))) {
                const { hash, pathname } = new URL(link);
                const response = await request.get(pathname);
                expect(response.status(), pathname).toBe(200);
                if (hash) {
                    expect(await response.text() + await page.content(), link).toContain(`id="${hash.slice(1)}"`);
                }
            }
        });

        test('todo h2 do conteúdo tem id próprio', async ({ page }) => {
            await page.goto(`/${name}.html`);
            const ids = await page.locator('.content h2').evaluateAll(headings => headings.map(heading => heading.id));
            expect(ids.length).toBeGreaterThan(1);
            expect(new Set(ids).size).toBe(ids.length);
            expect(ids.filter(id => !/^[a-z0-9]+(-[a-z0-9]+)*$/.test(id))).toEqual([]);
        });
    });
}

test('tema segue o sistema até a pessoa escolher', async ({ page }) => {
    await page.goto('/');
    for (const theme of THEMES) {
        await page.emulateMedia({ colorScheme: theme });
        expect(await background(page)).toBe(BACKGROUND[theme]);
        await expect(visibleThemeButton(page)).toHaveAttribute('aria-pressed', String(theme === 'dark'));
    }

    await visibleThemeButton(page).click();
    expect(await background(page)).toBe(BACKGROUND.light);

    await page.reload();
    expect(await background(page)).toBe(BACKGROUND.light);
    await expect(visibleThemeButton(page)).toHaveAttribute('aria-pressed', 'false');

    await page.goto('/site/docker.html');
    expect(await background(page)).toBe(BACKGROUND.light);
});

test('menu do celular abre pelo teclado e fecha com Esc', async ({ page }) => {
    await page.setViewportSize(phone);
    await page.goto('/site/ssh.html');
    const nav = page.locator('#nav');
    await expect(nav).toBeHidden();

    await page.getByRole('button', { name: 'Menu' }).press('Enter');
    await expect(nav).toBeVisible();
    await page.screenshot({ path: `shots/${test.info().project.name}/menu-375.jpg`, type: 'jpeg', quality: 75 });

    await page.keyboard.press('Escape');
    await expect(nav).toBeHidden();
    await expect(page.getByRole('button', { name: 'Menu' })).toBeFocused();
});

test('sem movimento quando o sistema pede', async ({ page }) => {
    const moving = () => page.evaluate(() => [...document.querySelectorAll('*')]
        .filter(element => {
            const { transitionDuration, animationName } = getComputedStyle(element);
            return parseFloat(transitionDuration) > 0 || animationName !== 'none';
        }).length);

    await page.goto('/');
    expect(await moving()).toBeGreaterThan(0);
    await page.emulateMedia({ reducedMotion: 'reduce' });
    expect(await moving()).toBe(0);
});

test('copiar recusado deixa o texto selecionado', async ({ page }) => {
    await page.addInitScript(() => {
        Object.defineProperty(navigator, 'clipboard', {
            value: { writeText: () => Promise.reject(new Error('recusado')) },
        });
    });
    await page.goto('/');
    const block = page.locator('.cb').first();
    await block.getByRole('button').click();
    await expect(block.getByRole('button')).toHaveText('Use Ctrl+C');
    expect(await page.evaluate(() => getSelection().toString())).toBe(await block.locator('code').textContent());
});

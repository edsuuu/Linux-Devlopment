const { defineConfig, devices } = require('@playwright/test');

module.exports = defineConfig({
    testDir: __dirname,
    fullyParallel: true,
    reporter: 'list',
    use: { baseURL: 'http://127.0.0.1:8000' },
    webServer: {
        command: 'python3 -m http.server 8000 --bind 127.0.0.1 --directory ../..',
        url: 'http://127.0.0.1:8000',
        stderr: 'ignore',
    },
    projects: [
        { name: 'chromium', use: devices['Desktop Chrome'] },
        { name: 'firefox', use: devices['Desktop Firefox'] },
        { name: 'webkit', use: devices['Desktop Safari'] },
    ],
});

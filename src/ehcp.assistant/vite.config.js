
import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { demoPlugin } from './tools/demo-plugin.mjs';

export default defineConfig(({ mode }) => {
    const env = loadEnv(mode, process.cwd(), '');

    const certDir = path.join(
        os.homedir(),
        '.office-addin-dev-certs'
    );

    return {
        build: {
            rollupOptions: {
                input: {
                    main: 'index.html',
                    taskpane: 'taskpane.html'
                }
            }
        },

        plugins: [
            react(),
            ...(env.VITE_EHCP_DEMO === 'true' ? [demoPlugin()] : [])
        ],

        server: {
            host: 'localhost',
            port: 5173,
            strictPort: true,

            // DemoSeed builds while Vite is running. Ignore its generated .NET files
            // so Windows file locks cannot crash the dev-server watcher.
            watch: {
                ignored: ['**/tools/DemoSeed/bin/**', '**/tools/DemoSeed/obj/**']
            },

            https: env.EHCP_HTTPS === 'true'
                ? {
                    key: fs.readFileSync(
                        path.join(certDir, 'localhost.key')
                    ),
                    cert: fs.readFileSync(
                        path.join(certDir, 'localhost.crt')
                    )
                }
                : undefined,

            proxy: {
                '/api': {
                    target: env.EHCP_API_TARGET || 'http://localhost:5100',
                    changeOrigin: true
                }
            }
        }
    };
});

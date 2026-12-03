
import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import { specProcessingPlugin } from './dev/spec-processing.mjs';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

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
            specProcessingPlugin(env)
        ],

        server: {
            host: 'localhost',
            port: 5173,
            strictPort: true,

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

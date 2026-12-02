import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import basicSsl from '@vitejs/plugin-basic-ssl';
import { specProcessingPlugin } from './dev/spec-processing.mjs';
export default defineConfig(({mode}) => {
  const env = loadEnv(mode, process.cwd(), '');
  return { build: { rollupOptions: { input: { main: 'index.html', taskpane: 'taskpane.html' } } }, plugins: [react(), specProcessingPlugin(env), ...(env.EHCP_HTTPS === 'true' ? [basicSsl()] : [])], server: { host: 'localhost', port: 5173, strictPort: true, proxy: { '/api': { target: env.EHCP_API_TARGET || 'http://localhost:5100', changeOrigin: true } } } };
});

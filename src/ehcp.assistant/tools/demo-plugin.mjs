import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { demoIds } from '../src/demo.mjs';
import { makeFixture } from './demo-fixtures.mjs';

const project = fileURLToPath(new URL('./DemoSeed/DemoSeed.csproj', import.meta.url));
const assembly = fileURLToPath(new URL('./DemoSeed/bin/Debug/net10.0/DemoSeed.dll', import.meta.url));
function buildHelper() {
    return new Promise((resolve, reject) => {
        const child = spawn('dotnet', ['build', project, '--configuration', 'Debug'], { stdio: 'inherit', windowsHide: true });
        child.on('error', reject);
        child.on('close', code => code === 0 ? resolve() : reject(new Error('DemoSeed build failed (' + code + ')')));
    });
}
function seed(fixture) {
    return new Promise((resolve, reject) => {
        const process = spawn('dotnet', [assembly], { stdio: ['pipe', 'inherit', 'inherit'], windowsHide: true });
        const timeout = setTimeout(() => { process.kill(); reject(new Error('Demo seed timed out')); }, 120000);
        process.on('error', error => { clearTimeout(timeout); reject(error); });
        process.on('close', code => { clearTimeout(timeout); code === 0 ? resolve() : reject(new Error('Demo seed exited with code ' + code)); });
        process.stdin.on('error', error => { clearTimeout(timeout); reject(error); });
        process.stdin.end(JSON.stringify(fixture));
    });
}
export function demoPlugin() {
    const pending = new Map();
    // Serialise fixture submission to avoid duplicate queue messages.
    let serial = Promise.resolve();
    return { name: 'ehcp-local-demo', apply: 'serve', async configureServer(server) {
        // Build once before Vite serves either entry point; selection runs the compiled helper only.
        await buildHelper();
        server.middlewares.use('/__ehcp_demo/prepare', async (req, res) => {
            const send = status => { res.statusCode = status; res.end(); };
            if (req.method !== 'POST' || !req.headers['content-type']?.startsWith('application/json')) return send(405);
            if (!['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(req.socket.remoteAddress)) return send(403);
            try {
                if (req.headers.origin && new URL(req.headers.origin).host !== req.headers.host) return send(403);
                let body = '';
                for await (const chunk of req) { body += chunk; if (body.length > 1024) return send(413); }
                const { emailId } = JSON.parse(body);
                if (!demoIds.includes(emailId)) return send(400);
                let operation = pending.get(emailId);
                if (!operation) {
                    operation = serial.then(async () => seed(await makeFixture(emailId)));
                    serial = operation.catch(() => {});
                    pending.set(emailId, operation);
                    operation.catch(() => pending.delete(emailId));
                }
                await operation;
                send(204);
            } catch (error) { server.config.logger.error('Local EHCP demo: ' + error.message); send(500); }
        });
    } };
}

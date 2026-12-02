import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { QueueClient } from '@azure/storage-queue';
import { specExamples } from '../src/spec-examples.mjs';
import { validateId } from '../src/api.mjs';

const route = '/__dev/process-example/';
const loopback = new Set(['localhost', '127.0.0.1', '[::1]']);

function localUrl(value) {
    const url = new URL(value);
    if (url.protocol !== 'http:' || !loopback.has(url.hostname) || url.username || url.password || url.search || url.hash || url.pathname !== '/') {
        throw new Error('Specification processing requires local HTTP mock services.');
    }
    return url.href.replace(/\/$/, '');
}

export async function loadExample(exampleId, mailboxId, runId = randomUUID()) {
    if (!specExamples.some(example => example.id === exampleId)) throw new Error('Unknown specification example.');
    const read = async suffix => JSON.parse(await readFile(new URL(`../../../tests/Ehcp.Specs/data/${exampleId}-${suffix}.json`, import.meta.url), 'utf8'));
    const [graph, extraction, emails] = await Promise.all([read('graph-email'), read('ai-extract'), read('data')]);
    const emailId = `assistant-${runId}`;
    const graphMessageId = `${graph.id}-${runId}`;
    return {
        message: { mailboxId, emailId, graphMessageId },
        graph: { ...graph, id: graphMessageId, receivedDateTime: emails[0].receivedDateTime },
        extraction: { mailboxId, emailId: graphMessageId, result: {
            children: extraction.extractedChildren, relevance: extraction.relevance, rationale: extraction.rationale ?? null,
        } },
    };
}

export function specProcessingPlugin(env, { fetch: send = globalThis.fetch, queueFactory = name => new QueueClient('UseDevelopmentStorage=true', name, { retryOptions: { maxTries: 1, tryTimeoutInMs: 10000 } }) } = {}) {
    return {
        name: 'ehcp-local-spec-processing',
        apply: 'serve',
        configureServer(server) {
            server.middlewares.use((request, response, next) => {
                const path = new URL(request.url, 'http://localhost').pathname;
                if (!path.startsWith(route)) return next();
                const json = (status, body) => {
                    response.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
                    response.end(JSON.stringify(body));
                };
                if (request.method !== 'POST') {
                    response.setHeader('Allow', 'POST');
                    json(405, { message: 'Use POST to process a specification email.' });
                    return;
                }
                const origin = `${env.EHCP_HTTPS === 'true' ? 'https' : 'http'}://${request.headers.host}`;
                if (!loopback.has(new URL(origin).hostname) || request.headers.origin !== origin || request.headers['x-ehcp-development'] !== 'true') {
                    json(403, { message: 'Specification processing is available only to the local development page.' });
                    return;
                }
                if (env.EHCP_ENABLE_SPEC_PROCESSING !== 'true') {
                    json(503, { message: 'Enable EHCP_ENABLE_SPEC_PROCESSING=true in .env.local after starting the local processing stack. Examples can create or update cases.' });
                    return;
                }
                const exampleId = path.slice(route.length);
                if (!specExamples.some(example => example.id === exampleId)) {
                    json(404, { message: 'Unknown specification example.' });
                    return;
                }
                void (async () => {
                    if (env.AzureWebJobsStorage && env.AzureWebJobsStorage !== 'UseDevelopmentStorage=true') {
                        throw new Error('Only local Azurite storage is supported.');
                    }
                    const graphUrl = localUrl(env.EHCP_MOCK_GRAPH_TARGET || 'http://localhost:7101');
                    const extractionUrl = localUrl(env.EHCP_MOCK_EXTRACTION_TARGET || 'http://localhost:7102');
                    localUrl(env.EHCP_API_TARGET || 'http://localhost:5100');
                    const mailboxId = env.VITE_MAILBOX_ID || 'ehcp-team-shared-1';
                    validateId(mailboxId);
                    const input = await loadExample(exampleId, mailboxId);
                    const queue = queueFactory(env.ProcessingQueueName || 'ehcp-processing');
                    await queue.createIfNotExists();
                    for (const [url, body] of [[graphUrl, input.graph], [extractionUrl, input.extraction]]) {
                        const seeded = await send(`${url}/api/seed`, {
                            method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body), signal: AbortSignal.timeout(10000),
                        });
                        if (!seeded.ok) throw new Error('A local mock service rejected its input fixture.');
                    }
                    await queue.sendMessage(Buffer.from(JSON.stringify(input.message), 'utf8').toString('base64'));
                    json(202, { mailboxId, emailId: input.message.emailId });
                })().catch(() => {
                    server.config.logger.error('Specification submission failed. Check local Graph/extraction hosts, Azurite and processing queue configuration.');
                    json(503, { message: 'Unable to enqueue the example. Check the local mock services, Azurite and queue settings. The queue may already have accepted the message; check stored emails before retrying.' });
                });
            });
        },
    };
}
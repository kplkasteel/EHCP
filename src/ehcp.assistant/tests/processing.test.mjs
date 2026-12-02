import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { QueueClient } from '@azure/storage-queue';
import { loadExample, specProcessingPlugin } from '../dev/spec-processing.mjs';
import { enqueueExample, specExamples } from '../src/spec-examples.mjs';
import { waitForEmail } from '../src/api.mjs';

async function bridge(t, env = {}, dependencies = {}) {
    let middleware;
    const sent = [];
    const seeds = [];
    const errors = [];
    specProcessingPlugin({ EHCP_ENABLE_SPEC_PROCESSING: 'true', ...env }, {
        queueFactory: name => ({
            async createIfNotExists() { sent.push({ queue: name }); },
            async sendMessage(body) {
                const message = JSON.parse(Buffer.from(body, 'base64').toString('utf8'));
                assert.equal(seeds.at(-2).body.id, message.graphMessageId);
                assert.equal(seeds.at(-1).body.emailId, message.graphMessageId);
                sent.push(message);
            },
        }),
        fetch: async (url, options) => { seeds.push({ url, body: JSON.parse(options.body) }); return new Response(null, { status: 204 }); },
        ...dependencies,
    }).configureServer({
        middlewares: { use(value) { middleware = value; } },
        config: { logger: { error(message) { errors.push(message); } } },
    });
    const server = createServer((request, response) => middleware(request, response, () => { response.writeHead(404); response.end(); }));
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    t.after(() => new Promise(resolve => { server.closeAllConnections(); server.close(resolve); }));
    const origin = `http://127.0.0.1:${server.address().port}`;
    return {
        sent, seeds, errors,
        submit: (id = specExamples[0].id, options = {}) => fetch(`${origin}/__dev/process-example/${id}`, {
            method: 'POST', headers: { Origin: origin, 'X-EHCP-Development': 'true' }, ...options,
        }),
    };
}

test('all examples use original Graph and extraction inputs, not expected outcomes', async () => {
    for (const example of specExamples) {
        const input = await loadExample(example.id, 'mailbox', 'unique-run');
        const fixture = async suffix => JSON.parse(await readFile(new URL(`../../../tests/Ehcp.Specs/data/${example.id}-${suffix}.json`, import.meta.url), 'utf8'));
        const graph = await fixture('graph-email');
        const extraction = await fixture('ai-extract');
        const emails = await fixture('data');
        assert.deepEqual(input.message, { mailboxId: 'mailbox', emailId: 'assistant-unique-run', graphMessageId: `${graph.id}-unique-run` });
        assert.equal(input.graph.body.content, graph.body.content);
        assert.equal(input.graph.receivedDateTime, emails[0].receivedDateTime);
        assert.equal(input.graph.id, input.message.graphMessageId);
        assert.equal(input.extraction.emailId, input.message.graphMessageId);
        assert.deepEqual(input.extraction.result.children, extraction.extractedChildren);
        assert.equal(input.extraction.result.relevance, extraction.relevance);
        assert.equal(input.extraction.result.rationale, extraction.rationale ?? null);
        assert.ok(input.extraction.result.children.every(child => !('matchedCaseId' in child) && !('possibleCaseMatches' in child) && !('status' in child)));
    }
});

test('submission seeds both mocks before sending a base64 normal processing message', async t => {
    const app = await bridge(t, { ProcessingQueueName: 'assistant-test', VITE_MAILBOX_ID: 'mailbox' });
    const response = await app.submit('scenario-12-multi-child');
    assert.equal(response.status, 202);
    const accepted = await response.json();
    assert.deepEqual(Object.keys(accepted).sort(), ['emailId', 'mailboxId']);
    assert.match(accepted.emailId, /^assistant-[0-9a-f-]{36}$/);
    assert.equal(accepted.mailboxId, 'mailbox');
    assert.deepEqual(app.sent[0], { queue: 'assistant-test' });
    assert.equal(app.sent[1].emailId, accepted.emailId);
    assert.equal(app.sent[1].mailboxId, 'mailbox');
    assert.equal(app.seeds[0].url, 'http://localhost:7101/api/seed');
    assert.equal(app.seeds[1].url, 'http://localhost:7102/api/seed');
    assert.equal(app.seeds[0].body.id, app.sent[1].graphMessageId);
    assert.equal(app.seeds[1].body.emailId, app.sent[1].graphMessageId);
    assert.equal(app.seeds[1].body.result.children.length, 3);
    assert.deepEqual(app.errors, []);
    const second = await app.submit();
    assert.notEqual((await second.json()).emailId, accepted.emailId);
    assert.notEqual(app.sent[3].graphMessageId, app.sent[1].graphMessageId);
});

test('submission is opt-in and rejects cross-origin, unknown or non-POST requests without queue writes', async t => {
    const disabled = await bridge(t, { EHCP_ENABLE_SPEC_PROCESSING: 'false' });
    assert.equal((await disabled.submit()).status, 503);
    assert.deepEqual(disabled.sent, []);
    const app = await bridge(t);
    assert.equal((await app.submit(undefined, { headers: { Origin: 'https://other.example', 'X-EHCP-Development': 'true' } })).status, 403);
    assert.equal((await app.submit(undefined, { headers: {} })).status, 403);
    assert.equal((await app.submit('not-a-fixture')).status, 404);
    assert.equal((await app.submit(undefined, { method: 'GET' })).status, 405);
    assert.deepEqual(app.sent, []);
    assert.deepEqual(app.seeds, []);
});

test('remote targets and storage are refused before seeding or enqueueing', async t => {
    for (const env of [
        { AzureWebJobsStorage: 'not-local-storage' },
        { EHCP_MOCK_GRAPH_TARGET: 'https://remote.example' },
        { EHCP_MOCK_EXTRACTION_TARGET: 'http://remote.example' },
        { EHCP_API_TARGET: 'https://remote.example' },
        { VITE_MAILBOX_ID: 'invalid/mailbox' },
    ]) {
        const app = await bridge(t, env);
        assert.equal((await app.submit()).status, 503);
        assert.deepEqual(app.sent, []);
        assert.deepEqual(app.seeds, []);
        assert.equal(app.errors.length, 1);
    }
});

test('failed mock seeding prevents queue submission and reports failure', async t => {
    let sends = 0;
    const app = await bridge(t, {}, {
        queueFactory: () => ({ async createIfNotExists() {}, async sendMessage() { sends++; } }),
        fetch: async () => new Response(null, { status: 503 }),
    });
    const response = await app.submit();
    assert.equal(response.status, 503);
    assert.match((await response.json()).message, /Unable to enqueue/);
    assert.equal(sends, 0);
    assert.equal(app.errors.length, 1);
});

test('frontend submission uses the dev route and returns queue identifiers, not a result', async t => {
    t.mock.method(globalThis, 'fetch', async (url, options) => {
        assert.equal(url, '/__dev/process-example/scenario-1-single-child');
        assert.equal(options.method, 'POST');
        assert.equal(options.headers['X-EHCP-Development'], 'true');
        return new Response(JSON.stringify({ mailboxId: 'mailbox', emailId: 'queued-email' }), { status: 202 });
    });
    assert.deepEqual(await enqueueExample('scenario-1-single-child'), { mailboxId: 'mailbox', emailId: 'queued-email' });
    await assert.rejects(enqueueExample('unknown'), /Select a specification email/);
});

test('polling waits through missing and pending records and displays the actual stored result', async t => {
    const statuses = [404, 'Unprocessed', 'Processing', 'Processed'];
    const actual = { id: 'queued-email', status: 'Processed', children: [{ name: 'Actual matching result', status: 'Folded', matchedCaseId: 'real-case' }] };
    t.mock.method(globalThis, 'fetch', async url => {
        assert.equal(url, '/api/mailboxes/mailbox/emails/queued-email');
        const status = statuses.shift();
        return status === 404 ? new Response(null, { status: 404 }) : new Response(JSON.stringify({ ...actual, status }));
    });
    assert.deepEqual(await waitForEmail('mailbox', 'queued-email', undefined, 1000, 1), actual);
    assert.equal(statuses.length, 0);
});

test('polling returns discarded and failed outcomes and does not swallow service errors', async t => {
    let responseStatus = 'Discarded';
    t.mock.method(globalThis, 'fetch', async () => responseStatus === 'Unavailable'
        ? new Response(null, { status: 503 })
        : new Response(JSON.stringify({ id: 'email', status: responseStatus, children: [] })));
    for (const status of ['Discarded', 'Failed']) {
        responseStatus = status;
        assert.equal((await waitForEmail('mailbox', 'email')).status, status);
    }
    responseStatus = 'Unavailable';
    await assert.rejects(waitForEmail('mailbox', 'email'), /temporarily unavailable/);
});

test('polling stops on cancellation and times out explicitly without resubmitting', async t => {
    t.mock.method(globalThis, 'fetch', async () => new Response(null, { status: 404 }));
    await assert.rejects(waitForEmail('mailbox', 'queued-email', undefined, 20, 1), /Timed out waiting for queued-email/);
    const controller = new AbortController();
    const pending = waitForEmail('mailbox', 'queued-email', controller.signal, 1000, 100);
    controller.abort();
    await assert.rejects(pending, { name: 'AbortError' });
});

test('examples traverse the real local queue, processor, matching and stored-record API', {
    skip: process.env.EHCP_ASSISTANT_INTEGRATION !== 'true',
}, async t => {
    assert.match(process.env.Cosmos__Database || '', /^ehcp-assistant-verify-/u, 'Use an isolated verification database and matching hosts.');
    assert.match(process.env.ProcessingQueueName || '', /^ehcp-assistant-verify-/u);
    const network = globalThis.fetch;
    const app = await bridge(t, {
        ProcessingQueueName: process.env.ProcessingQueueName,
    }, {
        fetch: network,
        queueFactory: name => new QueueClient('UseDevelopmentStorage=true', name),
    });
    t.mock.method(globalThis, 'fetch', (url, options) => network(String(url).startsWith('/') ? `http://localhost:5100${url}` : url, options));
    const queued = await Promise.all(specExamples.map(async example => {
        const response = await app.submit(example.id);
        const body = await response.json();
        assert.equal(response.status, 202, JSON.stringify(body));
        return { example, ...body };
    }));
    for (const submission of queued) {
        const result = await waitForEmail(submission.mailboxId, submission.emailId, undefined, 60000, 200);
        const input = await loadExample(submission.example.id, submission.mailboxId, 'comparison');
        assert.equal(result.id, submission.emailId);
        assert.equal(result.conversationId, input.graph.conversationId);
        if (input.extraction.result.relevance === false || input.extraction.result.children.length === 0) {
            assert.equal(result.status, 'Discarded');
            assert.deepEqual(result.children, []);
            assert.ok(result.rationale);
        } else {
            assert.equal(result.status, 'Processed');
            assert.deepEqual(result.children.map(child => child.name), input.extraction.result.children.map(child => child.name));
            for (const child of result.children) {
                assert.notEqual(child.status, 'Unprocessed');
                if (child.status === 'Folded') {
                    const response = await network(`http://localhost:5100/api/mailboxes/${submission.mailboxId}/cases/${child.matchedCaseId}`);
                    assert.equal(response.status, 200);
                    const record = await response.json();
                    assert.equal(record.name, child.name);
                    assert.ok(record.communications.some(item => item.emailId === submission.emailId));
                }
            }
            if (submission.example.id === 'scenario-12-multi-child') {
                assert.ok(result.children.some(child => child.status === 'Folded'), 'Matching should create and persist cases in the empty sandbox.');
            }
        }
        console.log(`${submission.example.id}: ${result.status}; children=${result.children.map(child => `${child.name}:${child.status}`).join(', ')}`);
    }
});

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { candidateGroups, demoIds, demoEmailKey } from '../src/demo.mjs';
import { casePath, getCase, lookupEmail } from '../src/api.mjs';
import { makeFixture } from '../tools/demo-fixtures.mjs';
const match = (entityId, score) => ({ entityId, score, confidenceBand: 'Low' });
test('zero, single, multiple and mixed children preserve API order and score', () => {
    const rows = [
        { name: 'Empty', status: 'PendingMatch', possibleCaseMatches: [] },
        { name: 'One', status: 'PendingMatch', possibleCaseMatches: [match('x', 3)] },
        { name: 'Many', status: 'Conflict', possibleCaseMatches: [match('b', 1), match('a', 8)] },
        { name: 'Folded', status: 'Folded', matchedCaseId: 'c', possibleCaseMatches: [] },
    ];
    assert.deepEqual(candidateGroups({ children: rows }), rows);
    assert.deepEqual(candidateGroups({ children: [] }), []);
});
test('exact demo mapping only; each fixture supplies source data, not matching results', async () => {
    assert.equal(new Set(demoIds).size, 4);
    assert.equal(demoEmailKey('unknown'), null);
    for (const id of demoIds) {
        assert.equal(demoEmailKey(id), id);
        const f = await makeFixture(id);
        assert.equal(f.graph.id, id);
        assert.equal(f.email.id, id);
        assert.equal(f.email.status, 'Unprocessed');
        assert.equal(f.graph.conversationId, f.email.conversationId);
        assert.equal(f.graph.receivedDateTime, f.email.receivedDateTime);
        assert.deepEqual(f.message, { mailboxId: 'ehcp-team-shared-1', emailId: id, graphMessageId: id });
        assert.ok(f.email.children.every(c => c.status === 'Unprocessed' && c.possibleCaseMatches.length === 0));
        assert.ok(f.extraction.children.length);
        assert.ok(f.cases.every(c => c.id === c.entityId && c.id.startsWith('us0012-demo-')));
        assert.ok(f.extraction.children.every(c => !('possibleCaseMatches' in c)));
    }
});
test('case selection uses encoded GET route without mutating state', async () => {
    const old = globalThis.fetch;
    try {
        const requests = [];
        globalThis.fetch = async (url, options) => {
            requests.push([url, options.method || 'GET']);
            return new Response(JSON.stringify({ entityId: 'a+b=', name: 'Case', relationships: [], attributes: [], communications: [] }));
        };
        assert.equal(casePath('mailbox', 'a+b='), '/api/mailboxes/mailbox/cases/a%2Bb%3D');
        assert.equal((await getCase('mailbox', 'a+b=')).name, 'Case');
        assert.deepEqual(requests, [['/api/mailboxes/mailbox/cases/a%2Bb%3D', 'GET']]);
        globalThis.fetch = async () => new Response('', { status: 404 });
        await assert.rejects(getCase('mailbox', 'missing'), /Case not found/);
    } finally { globalThis.fetch = old; }
});
test('normal lookup never invokes demo preparation', async () => {
    const old = globalThis.fetch;
    try {
        let calls = 0;
        globalThis.fetch = async () => { calls++; return new Response('', { status: 404 }); };
        await assert.rejects(lookupEmail('mailbox', 'normal', undefined, true), /No email record/);
        assert.equal(calls, 1);
    } finally { globalThis.fetch = old; }
});
test('demo lookup seeds only after missing GET then reads backend result', async () => {
    const old = globalThis.fetch;
    try {
        const calls = [];
        globalThis.fetch = async (url, options) => {
            calls.push([url, options.method || 'GET']);
            if (calls.length === 1) return new Response('', { status: 404 });
            if (calls.length === 2) return new Response(null, { status: 204 });
            return new Response(JSON.stringify({ id: demoIds[0], status: 'Processed', children: [] }));
        };
        assert.equal((await lookupEmail('mailbox', demoIds[0], undefined, true)).status, 'Processed');
        assert.deepEqual(calls.map(c => c[1]), ['GET', 'POST', 'GET']);
        assert.equal(calls[1][0], '/__ehcp_demo/prepare');
    } finally { globalThis.fetch = old; }
});

import { readFile } from 'node:fs/promises';
import { demoIds } from '../src/demo.mjs';
// This file is one level below the frontend; traverse to repository root.
const data = new URL('../../../tests/Ehcp.Specs/data/', import.meta.url);
const read = async name => JSON.parse(await readFile(new URL(name, data), 'utf8'));
const child = (name, fields = {}) => ({ name, nhsNumber: null, dateOfBirth: null, relationships: [], attributes: [], ...fields });
export async function makeFixture(emailId) {
    const index = demoIds.indexOf(emailId);
    if (index < 0) throw new Error('Unknown demo ID');
    const fuzzy = 'scenario-5-fuzzy-name-possible-matches';
    const multi = 'scenario-12-multi-child';
    const cases = await read((index === 3 ? multi : fuzzy) + '-cases.json');
    // Synthetic case documents use a distinct ID namespace in the existing local database.
    // Run demos separately from the Specs; their fixture lifecycle is not isolated.
    const demoCases = cases.map(c => ({ ...c, id: 'us0012-demo-' + c.id, entityId: 'us0012-demo-' + c.entityId }));
    let children, subject, body;
    if (index === 3) {
        const extraction = await read(multi + '-ai-extract.json');
        const original = await read(multi + '-graph-email.json');
        children = extraction.extractedChildren.map(c => ({
            ...c,
            relationships: c.relationships.map(r => ({ confidenceBand: 'VeryLow', ...r })),
        }));
        subject = original.subject; body = original.body.content;
    } else {
        const examples = [
            [child('Tom', { dateOfBirth: '2019-03-01' }), 'Tom, born 1 March 2019'],
            [child('Freddy'), 'Freddy'],
            [child('Alice', { nhsNumber: '123 456 7890', attributes: [{ type: 'dfeId', value: 'D-20002', confidenceBand: 'High' }] }), 'Alice, NHS number 123 456 7890, DfE ID D-20002'],
        ];
        [children, body] = [[examples[index][0]], examples[index][1]];
        subject = 'Request for EHCP support';
        body = 'Hello, I am writing to ask for support for ' + body + '. Kind regards, Sam Example';
    }
    const graph = { id: emailId, conversationId: 'us0012-demo-thread-' + index, receivedDateTime: '2026-11-01T09:00:00Z', subject, body: { contentType: 'text', content: body }, from: { emailAddress: { name: 'Sam Example', address: 'sam.example@example.com' } } };
    return { emailId, graph, extraction: { children, relevance: true }, cases: demoCases };
}

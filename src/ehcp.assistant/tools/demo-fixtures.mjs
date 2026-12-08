import { readFile } from 'node:fs/promises';
import { demoIds } from '../src/demo.mjs';

const data = new URL('../../../tests/Ehcp.Specs/data/', import.meta.url);
const read = async (name, values = {}) => {
    const template = await readFile(new URL(name, data), 'utf8');
    return JSON.parse(template.replace(/\{\{(\w+)(:json)?\}\}/g, (_, key, json) => {
        if (!Object.hasOwn(values, key)) throw new Error('Missing fixture value: ' + key);
        const value = values[key];
        if (json || typeof value !== 'string') return JSON.stringify(value);
        return JSON.stringify(value).slice(1, -1);
    }));
};
const mailboxId = 'ehcp-team-shared-1';
// These are the inputs of the existing GetEmail.feature examples, not expected results.
const examples = [
    { childName: 'Tom', dateOfBirth: '2019-03-01', nhsNumber: null, attributes: [] },
    { childName: 'Freddy', dateOfBirth: null, nhsNumber: null, attributes: [] },
    { childName: 'Alice', dateOfBirth: null, nhsNumber: '123 456 7890', attributes: [{ type: 'dfeId', value: 'D-20002', confidenceBand: 'High' }] },
];
export async function makeFixture(emailId) {
    const index = demoIds.indexOf(emailId);
    if (index < 0) throw new Error('Unknown demo ID');
    const multi = index === 3;
    const prefix = multi ? 'scenario-12-multi-child' : 'scenario-5-fuzzy-name-possible-matches';
    const example = examples[index];
    const conversationId = 'us0012-demo-thread-' + index;
    const values = {
        ...example, emailId, graphMessageId: emailId, conversationId,
        parentName: 'Sam Example', parentEmail: 'sam.example@example.com',
        subject: 'Request for EHCP support', childLabel: example?.childName || '',
        identifierLines: [
            example?.dateOfBirth && 'Date of birth: ' + example.dateOfBirth,
            example?.nhsNumber && 'NHS number: ' + example.nhsNumber,
            ...(example?.attributes || []).map(a => a.type + ': ' + a.value),
        ].filter(Boolean).join('\n'),
    };
    const [emails, cases, graph, extraction, queue] = await Promise.all(
        ['data', 'cases', 'graph-email', 'ai-extract', 'queue'].map(suffix => read(prefix + '-' + suffix + '.json', values))
    );
    // Follow the existing test setup: seed an Unprocessed email and baseline cases.
    const email = { ...emails[0], id: emailId, conversationId };
    const message = { ...queue, mailboxId, emailId, graphMessageId: emailId };
    const source = { ...graph, id: emailId, conversationId, receivedDateTime: email.receivedDateTime };
    const result = {
        children: extraction.extractedChildren.map(c => ({
            ...c, relationships: c.relationships.map(r => ({ confidenceBand: 'VeryLow', ...r })),
        })),
        relevance: extraction.relevance, rationale: extraction.rationale ?? null,
    };
    // Avoid overwriting existing fixture documents; matching still uses the shared local database.
    const demoCases = cases.map(c => ({ ...c, id: 'us0012-demo-' + c.id, entityId: 'us0012-demo-' + c.entityId }));
    return { emailId, email, graph: source, extraction: result, cases: demoCases, message };
}

export const specExamples = [
    { id: 'scenario-1-single-child', label: 'Single child' },
    { id: 'scenario-3-no-child', label: 'No child information' },
    { id: 'scenario-4-out-of-office', label: 'Out of office' },
    { id: 'scenario-12-multi-child', label: 'Multiple children' },
];

export async function enqueueExample(exampleId, signal) {
    if (!specExamples.some(example => example.id === exampleId)) throw new Error('Select a specification email.');
    const response = await fetch(`/__dev/process-example/${exampleId}`, {
        method: 'POST', signal, headers: { 'X-EHCP-Development': 'true', Accept: 'application/json' },
    });
    const body = await response.json();
    if (!body || typeof body !== 'object') throw new Error('Unexpected response while enqueueing specification email.');
    if (!response.ok) throw new Error(body.message || `Unable to enqueue example (HTTP ${response.status}).`);
    if (response.status !== 202 || typeof body.mailboxId !== 'string' || typeof body.emailId !== 'string') {
        throw new Error('Unexpected response while enqueueing specification email.');
    }
    return { mailboxId: body.mailboxId, emailId: body.emailId };
}
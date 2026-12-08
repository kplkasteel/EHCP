import { demoEmailKey } from './demo.mjs';

export class ApiError extends Error {
    constructor(message, status) {
        super(message);
        this.name = 'ApiError';
        this.status = status;
    }
}

export function validateId(emailId) {
    if (!emailId || emailId.length > 512 || /[\\/?#\u0000-\u001f\u007f]/u.test(emailId) || !emailId.trim() || emailId === '.' || emailId === '..') throw new Error('Enter a valid EHCP email ID (Cosmos-safe application key).');
}
export function recordPath(mailboxId, emailId) {
    validateId(emailId);
    return `/api/mailboxes/${encodeURIComponent(mailboxId)}/emails/${encodeURIComponent(emailId)}`;
}
export function casePath(mailboxId, entityId) {
    validateId(entityId);
    return `/api/mailboxes/${encodeURIComponent(mailboxId)}/cases/${encodeURIComponent(entityId)}`;
}
async function read(path, signal, kind) {
    const response = await fetch(path, { signal, cache: 'no-store', headers: { Accept: 'application/json' } });
    if (!response.ok) throw new ApiError(({ 400: `Invalid ${kind} identifier.`, 404: kind === 'email' ? 'No email record found in this mailbox.' : 'Case not found in this mailbox.', 503: 'Document storage is temporarily unavailable.' })[response.status] || `${kind === 'email' ? 'Email' : 'Case'} lookup failed (HTTP ${response.status}).`, response.status);
    return response.json();
}
export async function getEmail(mailboxId, emailId, signal) {
    const record = await read(recordPath(mailboxId, emailId), signal, 'email');
    if (!record || typeof record.id !== 'string' || typeof record.status !== 'string' || !Array.isArray(record.children)) throw new Error('Unexpected email response from EHCP API.');
    return record;
}
export async function getCase(mailboxId, entityId, signal) {
    const record = await read(casePath(mailboxId, entityId), signal, 'case');
    if (!record || record.entityId !== entityId || typeof record.name !== 'string' || !Array.isArray(record.relationships) || !Array.isArray(record.attributes) || !Array.isArray(record.communications)) throw new Error('Unexpected case response from EHCP API.');
    return record;
}
const terminal = record => ['Processed', 'Discarded', 'Failed'].includes(record.status);
function delay(ms, signal) {
    return new Promise((resolve, reject) => {
        if (signal?.aborted) { reject(signal.reason); return; }
        const abort = () => { clearTimeout(timer); reject(signal.reason); };
        const timer = setTimeout(() => { signal?.removeEventListener('abort', abort); resolve(); }, ms);
        signal?.addEventListener('abort', abort, { once: true });
    });
}
// Ordinary lookups stay read-only. Only the four explicitly mapped demo IDs may
// invoke the opt-in local harness; no browser-side matching or fabricated responses.
export async function lookupEmail(mailboxId, emailId, signal, demoEnabled = false) {
    let record;
    try { record = await getEmail(mailboxId, emailId, signal); }
    catch (error) {
        if (!(demoEnabled && demoEmailKey(emailId) && error instanceof ApiError && error.status === 404)) throw error;
    }
    if (!demoEnabled || !demoEmailKey(emailId) || (record && terminal(record))) return record;
    if (!record || record.status === 'Unprocessed') {
        const response = await fetch('/__ehcp_demo/prepare', { method: 'POST', signal, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ emailId }) });
        if (!response.ok) throw new Error(`Demo preparation failed (HTTP ${response.status}). Check the Vite terminal and local services.`);
    }
    for (let i = 0; i < 60; i++) {
        signal?.throwIfAborted();
        try { record = await getEmail(mailboxId, emailId, signal); if (terminal(record)) return record; }
        catch (error) { if (!(error instanceof ApiError && error.status === 404)) throw error; }
        await delay(1000, signal);
    }
    throw new Error('Email processing did not finish in time. Check the processing host and try lookup again.');
}

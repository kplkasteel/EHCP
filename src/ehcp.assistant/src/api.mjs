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
export async function getEmail(mailboxId, emailId, signal) {
    const response = await fetch(recordPath(mailboxId, emailId), { signal, cache: 'no-store', headers: { Accept: 'application/json' } });
    if (!response.ok) throw new ApiError(({ 400: 'Invalid email identifier.', 404: 'No email record found in this mailbox.', 503: 'Document storage is temporarily unavailable.' })[response.status] || `Email lookup failed (HTTP ${response.status}).`, response.status);
    const record = await response.json();
    if (!record || typeof record.id !== 'string' || typeof record.status !== 'string' || !Array.isArray(record.children)) throw new Error('Unexpected email response from EHCP API.');
    return record;
}

export async function waitForEmail(mailboxId, emailId, signal, timeoutMs = 60000, pollIntervalMs = 1000) {
    const timeout = new AbortController();
    const timer = setTimeout(() => timeout.abort(new Error(`Timed out waiting for ${emailId}. The queued email may still be processing. Use the email ID lookup to check it; do not resubmit it.`)), timeoutMs);
    const polling = signal ? AbortSignal.any([signal, timeout.signal]) : timeout.signal;
    try {
        while (true) {
            polling.throwIfAborted();
            try {
                const record = await getEmail(mailboxId, emailId, polling);
                if (['Processed', 'Discarded', 'Failed'].includes(record.status)) return record;
                if (!['Unprocessed', 'Processing'].includes(record.status)) throw new Error('Unexpected email processing status from EHCP API.');
            } catch (error) {
                if (!(error instanceof ApiError) || error.status !== 404) throw error;
            }
            await new Promise((resolve, reject) => {
                const aborted = () => { clearTimeout(pause); reject(polling.reason); };
                const pause = setTimeout(() => { polling.removeEventListener('abort', aborted); resolve(undefined); }, pollIntervalMs);
                polling.addEventListener('abort', aborted, { once: true });
                if (polling.aborted) { polling.removeEventListener('abort', aborted); aborted(); }
            });
        }
    } finally { clearTimeout(timer); }
}

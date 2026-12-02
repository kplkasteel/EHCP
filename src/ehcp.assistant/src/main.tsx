import { useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { getEmail, waitForEmail } from './api.mjs';
import { enqueueExample, specExamples } from './spec-examples.mjs';
import { officeHost, selectedContext } from './office';
import './style.css';
type Match = { entityId: string; confidenceBand: string; score?: number };
type Child = { name?: string; status: string; matchedCaseId?: string; possibleCaseMatches?: Match[] };
type Email = { id: string; status: string; conversationId: string; direction: string; receivedDateTime: string; rationale?: string; children: Child[] };
const mailboxId = import.meta.env.VITE_MAILBOX_ID || 'ehcp-team-shared-1';
function App() {
    const [mode, setMode] = useState<'initializing' | 'standalone' | 'outlook'>('initializing');
    const [id, setId] = useState(''); const [record, setRecord] = useState<Email | null>(null);
    const [message, setMessage] = useState(''); const [busy, setBusy] = useState(false);
    const [context, setContext] = useState<string | null>(null);
    const [example, setExample] = useState('');
    const request = useRef<AbortController | null>(null);
    useEffect(() => {
        let active = true; let cleanup = () => { };
        const office = officeHost();
        if (!office) { setMode('standalone'); return () => { request.current?.abort(); }; }
        const timer = window.setTimeout(() => { if (active) { active = false; setMode('outlook'); setMessage('Office initialization timed out. Reopen the pane.'); } }, 10000);
        office.onReady().then(info => {
            if (!active) return; clearTimeout(timer);
            if (!info.host) { setMode('standalone'); return; }
            setMode('outlook'); const mailbox = office.context.mailbox;
            if (!mailbox) { setMessage('Outlook mailbox context is unavailable.'); return; }
            const changed = () => { if (!active) return; request.current?.abort(); setRecord(null); setBusy(false); setMessage(''); setContext(null); try { setContext(selectedContext(office, mailbox)); } catch { setMessage('Unable to convert selected email identifier.'); } };
            mailbox.addHandlerAsync(office.EventType.ItemChanged, changed, result => { if (!active) { if (result.status === 'succeeded') mailbox.removeHandlerAsync(office.EventType.ItemChanged, { handler: changed }); return; } if (result.status !== 'succeeded') setMessage('Unable to subscribe to email changes. Reopen the pane.'); });
            cleanup = () => mailbox.removeHandlerAsync(office.EventType.ItemChanged, { handler: changed }); changed();
        }).catch(() => { if (active) { clearTimeout(timer); setMode('outlook'); setMessage('Office initialization failed. Reopen the pane.'); } });
        return () => { active = false; clearTimeout(timer); cleanup(); request.current?.abort(); };
    }, []);
    async function lookup() {
        request.current?.abort(); const controller = new AbortController(); request.current = controller;
        setExample(''); setRecord(null); setMessage(''); setBusy(true);
        try { const result = await getEmail(mailboxId, id.trim(), controller.signal); if (!controller.signal.aborted) setRecord(result); }
        catch (e) { if (!controller.signal.aborted) setMessage(e instanceof Error ? e.message : 'Lookup failed.'); }
        finally { if (!controller.signal.aborted) setBusy(false); }
    }
    async function processExample() {
        request.current?.abort(); const controller = new AbortController(); request.current = controller;
        setId(''); setRecord(null); setMessage('Submitting example to the processing queue...'); setBusy(true);
        try {
            const queued = await enqueueExample(example, controller.signal);
            if (controller.signal.aborted) return;
            setId(queued.emailId);
            setMessage(`Queued ${queued.emailId}. Waiting for processing and matching...`);
            const result = await waitForEmail(queued.mailboxId, queued.emailId, controller.signal);
            if (!controller.signal.aborted) {
                setRecord(result);
                setMessage(result.status === 'Failed' ? 'Email processing failed. Check the processing host logs; the queue may retry it.' : '');
            }
        } catch (e) { if (!controller.signal.aborted) setMessage(e instanceof Error ? e.message : 'Unable to process specification email.'); }
        finally { if (!controller.signal.aborted) setBusy(false); }
    }
    return <main><header><span className="logo">✧</span><div><h1>EHCP Assistant</h1><small>{mode === 'standalone' ? 'Standalone test harness' : mode === 'outlook' ? 'Outlook task pane' : 'Initializing'}</small></div></header>
        {mode === 'standalone' && <section><form onSubmit={e => { e.preventDefault(); void lookup(); }}><label htmlFor="emailId">Email ID</label><div className="inputrow"><input id="emailId" value={id} onChange={e => { request.current?.abort(); setBusy(false); setRecord(null); setMessage(''); setExample(''); setId(e.target.value); }} placeholder="Enter EHCP email ID" required autoComplete="off" /><button disabled={busy || !id.trim()}>Click</button></div></form><small>Mailbox: {mailboxId}</small>
            {import.meta.env.DEV && <><label htmlFor="specExample">Specification email</label><select id="specExample" value={example} disabled={busy} onChange={e => { setExample(e.target.value); setRecord(null); setMessage(''); }}>
                <option value="">Select an example email</option>{specExamples.map(item => <option key={item.id} value={item.id}>{item.label}</option>)}
            </select><button type="button" disabled={busy || !example} onClick={() => { void processExample(); }}>Process example</button>
                <p className="muted">Runs the real queue, processing and matching flow using synthetic Graph/extraction inputs. Uses the current local cases and can create or update them.</p></>}
        </section>}
        {mode === 'outlook' && <section><h2>Selected email</h2>{context ? <><p className="identifier">{context}</p><p>Graph identifier obtained. EHCP application-key mapping is not yet configured.</p></> : <p>No email selected. Open an email to continue.</p>}</section>}
        <div role="status" aria-live="polite">{busy && <p>Retrieving email…</p>}{message && <p className="error">{message}</p>}</div>
        {record && <><section><h2>Email record <span className="status">{record.status}</span></h2><dl><dt>ID</dt><dd>{record.id}</dd><dt>Conversation</dt><dd>{record.conversationId}</dd><dt>Direction</dt><dd>{record.direction}</dd><dt>Received</dt><dd>{record.receivedDateTime}</dd></dl>{record.rationale && <p>{record.rationale}</p>}</section><section><h2>Results</h2>{record.children.length === 0 ? <p>No extracted children.</p> : <ul>{record.children.map((child, i) => <li key={i}><strong>{child.name || 'Unnamed child'}</strong> <span className="status">{child.status}</span>
            {child.matchedCaseId && <p>Matched case: {child.matchedCaseId}</p>}
            {child.possibleCaseMatches?.length ? <ul>{child.possibleCaseMatches.map(match => <li key={match.entityId}>{match.entityId} · {match.confidenceBand}{match.score != null ? ` · Score ${match.score}` : ''}</li>)}</ul> : <p>No possible matches.</p>}
        </li>)}</ul>}</section><section><details><summary>Raw API response</summary><pre>{JSON.stringify(record, null, 2)}</pre></details></section></>}
        {!record && !busy && <section><h2>Case view</h2><p className="muted">No record loaded.</p><h2>Possible matches</h2><p className="muted">No matches loaded.</p></section>}</main>;
}
createRoot(document.getElementById('root')!).render(<App />);
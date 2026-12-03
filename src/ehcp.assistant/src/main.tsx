import { useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { getEmail } from './api.mjs';
import { officeHost, trackSelectedEmail } from './office';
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
    const request = useRef<AbortController | null>(null);
    useEffect(() => {
        const office = officeHost();
        if (!office) { setMode('standalone'); return () => { request.current?.abort(); }; }
        const cleanup = trackSelectedEmail(office, {
            onMode: setMode,
            onSelection: selection => { request.current?.abort(); setRecord(null); setBusy(false); setMessage(''); setContext(selection); },
            onError: setMessage,
        });
        return () => { cleanup(); request.current?.abort(); };
    }, []);
    async function lookup() {
        request.current?.abort(); const controller = new AbortController(); request.current = controller;
        setRecord(null); setMessage(''); setBusy(true);
        try { const result = await getEmail(mailboxId, id.trim(), controller.signal); if (!controller.signal.aborted) setRecord(result); }
        catch (e) { if (!controller.signal.aborted) setMessage(e instanceof Error ? e.message : 'Lookup failed.'); }
        finally { if (!controller.signal.aborted) setBusy(false); }
    }
    return <main><header><span className="logo">✧</span><div><h1>EHCP Assistant</h1><small>{mode === 'standalone' ? 'Standalone test harness' : mode === 'outlook' ? 'Outlook task pane' : 'Initializing'}</small></div></header>
        {mode === 'standalone' && <section><form onSubmit={e => { e.preventDefault(); void lookup(); }}><label htmlFor="emailId">Email ID</label><div className="inputrow"><input id="emailId" value={id} onChange={e => { request.current?.abort(); setBusy(false); setRecord(null); setMessage(''); setId(e.target.value); }} placeholder="Enter EHCP email ID" required autoComplete="off" /><button disabled={busy || !id.trim()}>Click</button></div></form><small>Mailbox: {mailboxId}</small></section>}
        {mode === 'outlook' && <section><h2>Selected email</h2>{context ? <><p className="identifier">{context}</p><p>Graph identifier obtained. EHCP application-key mapping is not yet configured.</p></> : <p>No email selected. Open an email to continue.</p>}</section>}
        <div role="status" aria-live="polite">{busy && <p>Retrieving email…</p>}{message && <p className="error">{message}</p>}</div>
        {record && <><section><h2>Email record <span className="status">{record.status}</span></h2><dl><dt>ID</dt><dd>{record.id}</dd><dt>Conversation</dt><dd>{record.conversationId}</dd><dt>Direction</dt><dd>{record.direction}</dd><dt>Received</dt><dd>{record.receivedDateTime}</dd></dl>{record.rationale && <p>{record.rationale}</p>}</section><section><h2>Results</h2>{record.children.length === 0 ? <p>No extracted children.</p> : <ul>{record.children.map((child, i) => <li key={i}><strong>{child.name || 'Unnamed child'}</strong> <span className="status">{child.status}</span>
            {child.matchedCaseId && <p>Matched case: {child.matchedCaseId}</p>}
            {child.possibleCaseMatches?.length ? <ul>{child.possibleCaseMatches.map(match => <li key={match.entityId}>{match.entityId} · {match.confidenceBand}{match.score != null ? ` · Score ${match.score}` : ''}</li>)}</ul> : <p>No possible matches.</p>}
        </li>)}</ul>}</section><section><details><summary>Raw API response</summary><pre>{JSON.stringify(record, null, 2)}</pre></details></section></>}
        {!record && !busy && <section><h2>Case view</h2><p className="muted">No record loaded.</p><h2>Possible matches</h2><p className="muted">No matches loaded.</p></section>}</main>;
}
createRoot(document.getElementById('root')!).render(<App />);
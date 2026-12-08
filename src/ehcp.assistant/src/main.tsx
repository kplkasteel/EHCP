import { useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { getCase, lookupEmail } from './api.mjs';
import { candidateGroups, demoEmailKey } from './demo.mjs';
import { officeHost, trackSelectedEmail } from './office';
import './style.css';

type Match = { entityId: string; confidenceBand: string; score?: number | null };
type Child = { name?: string; status: string; matchedCaseId?: string; possibleCaseMatches: Match[] };
type Email = { id: string; status: string; conversationId: string; direction: string; receivedDateTime: string; rationale?: string; children: Child[] };
type Relationship = { type: string; name: string; email?: string; phone?: string; confidenceBand?: string };
type Attribute = { type: string; value: string; confidenceBand?: string };
type Communication = { emailId: string; receivedDateTime: string; subject?: string; summary?: string; keyFacts?: string[] };
type CaseRecord = { entityId: string; name: string; caseId?: string; nhsNumber?: string; dateOfBirth?: string; relationships: Relationship[]; attributes: Attribute[]; communications: Communication[] };
const mailboxId = import.meta.env.VITE_MAILBOX_ID || 'ehcp-team-shared-1';
const demoEnabled = import.meta.env.DEV && import.meta.env.VITE_EHCP_DEMO === 'true' && mailboxId === 'ehcp-team-shared-1';

function CaseDetails({ record, onBack }: { record: CaseRecord; onBack: () => void }) {
    return <section aria-label="Case details" className="case-details">
        <button className="secondary" onClick={onBack}>Back</button>
        <div className="case-banner"><small>CASE DETAILS · READ ONLY</small><h2>{record.name}</h2><p>{record.caseId || record.entityId}</p>{record.caseId && <small>{record.entityId}</small>}</div>
        <dl>{record.dateOfBirth && <><dt>Date of birth</dt><dd>{record.dateOfBirth}</dd></>}{record.nhsNumber && <><dt>NHS number</dt><dd>{record.nhsNumber}</dd></>}</dl>
        <h3>Relationships</h3>
        {record.relationships.length ? <ul className="detail-list">{record.relationships.map((r, i) => <li key={i}><small>{r.type}</small><strong>{r.name}</strong>{r.confidenceBand && <span className="status">{r.confidenceBand}</span>}{r.email && <div>{r.email}</div>}{r.phone && <div>{r.phone}</div>}</li>)}</ul> : <p className="muted">No relationships recorded.</p>}
        <h3>Attributes</h3>
        {record.attributes.length ? <dl>{record.attributes.map((a, i) => <div key={i}><dt>{a.type}</dt><dd>{a.value}{a.confidenceBand && <> <span className="status">{a.confidenceBand}</span></>}</dd></div>)}</dl> : <p className="muted">No attributes recorded.</p>}
        <h3>Correspondence summary</h3>
        <p className="notice">Verify AI-generated information before acting.</p>
        {record.communications.length ? <ul className="detail-list">{record.communications.map((c, i) => <li key={i}><strong>{c.subject || 'Correspondence'}</strong><small>{c.receivedDateTime}</small>{c.summary && <p>{c.summary}</p>}{c.keyFacts?.length ? <ul>{c.keyFacts.map((fact, j) => <li key={j}>{fact}</li>)}</ul> : null}</li>)}</ul> : <p className="muted">No correspondence recorded.</p>}
    </section>;
}
function App() {
    const [mode, setMode] = useState<'initializing' | 'standalone' | 'outlook'>('initializing');
    const [id, setId] = useState('');
    const [record, setRecord] = useState<Email | null>(null);
    const [message, setMessage] = useState('');
    const [officeMessage, setOfficeMessage] = useState('');
    const [busy, setBusy] = useState(false);
    const [context, setContext] = useState<string | null>(null);
    const [selectedCase, setSelectedCase] = useState<string | null>(null);
    const [caseRecord, setCaseRecord] = useState<CaseRecord | null>(null);
    const [caseError, setCaseError] = useState('');
    const request = useRef<AbortController | null>(null);
    const caseRequest = useRef<AbortController | null>(null);
    function closeCase() {
        caseRequest.current?.abort(); setSelectedCase(null); setCaseRecord(null); setCaseError('');
    }
    function clearEmail() {
        request.current?.abort(); closeCase(); setRecord(null); setBusy(false); setMessage('');
    }
    async function lookup(emailId: string) {
        clearEmail();
        const controller = new AbortController(); request.current = controller; setBusy(true);
        try {
            const result = await lookupEmail(mailboxId, emailId, controller.signal, demoEnabled);
            if (!controller.signal.aborted) setRecord(result);
        } catch (e) { if (!controller.signal.aborted) setMessage(e instanceof Error ? e.message : 'Lookup failed.'); }
        finally { if (!controller.signal.aborted) setBusy(false); }
    }
    async function openCase(entityId: string) {
        closeCase(); setSelectedCase(entityId);
        const controller = new AbortController(); caseRequest.current = controller;
        try {
            const result = await getCase(mailboxId, entityId, controller.signal);
            if (!controller.signal.aborted) setCaseRecord(result);
        } catch (e) { if (!controller.signal.aborted) setCaseError(e instanceof Error ? e.message : 'Case lookup failed.'); }
    }
    useEffect(() => {
        const office = officeHost();
        const dispose = () => { request.current?.abort(); caseRequest.current?.abort(); };
        if (!office) { setMode('standalone'); return dispose; }
        const cleanup = trackSelectedEmail(office, {
            onMode: setMode,
            onSelection: selection => {
                clearEmail(); setOfficeMessage(''); setContext(selection);
                const key = selection && demoEmailKey(selection);
                if (key) void lookup(key);
            },
            onError: setOfficeMessage,
        });
        return () => { cleanup(); dispose(); };
    }, []);
    return <main><header><span className="logo">✧</span><div><h1>EHCP Assistant</h1><small>{mode === 'standalone' ? 'Standalone test harness' : mode === 'outlook' ? 'Outlook task pane' : 'Initializing'}</small></div></header>
        {mode === 'standalone' && <section><form onSubmit={e => { e.preventDefault(); void lookup(id.trim()); }}><label htmlFor="emailId">Email ID</label><div className="inputrow"><input id="emailId" value={id} onChange={e => { clearEmail(); setId(e.target.value); }} placeholder="Enter EHCP email ID" required autoComplete="off" /><button disabled={busy || !id.trim()}>Click</button></div></form><small>Mailbox: {mailboxId}</small></section>}
        {mode === 'outlook' && <section><h2>Selected email</h2>{context ? <><p className="identifier">{context}</p>{!demoEmailKey(context) && <p>Graph identifier obtained. EHCP application-key mapping is not yet configured.</p>}</> : <p>No email selected. Open an email to continue.</p>}</section>}
        <div role="status" aria-live="polite">{busy && <p>Retrieving email…</p>}{officeMessage && <p className="error">{officeMessage}</p>}{message && <p className="error">{message}</p>}</div>
        {record && selectedCase === null && <><section><h2>Email record <span className="status">{record.status}</span></h2><dl><dt>ID</dt><dd>{record.id}</dd><dt>Conversation</dt><dd>{record.conversationId}</dd><dt>Direction</dt><dd>{record.direction}</dd><dt>Received</dt><dd>{record.receivedDateTime}</dd></dl>{record.rationale && <p>{record.rationale}</p>}</section>
        <section><h2>Results</h2>{record.children.length === 0 ? <p>No extracted children.</p> : (candidateGroups(record) as Child[]).map((child, i) => <article className="child-group" key={i} aria-label={child.name || 'Unnamed child'}><h3>{child.name || 'Unnamed child'} <span className="status">{child.status}</span></h3>
            {child.matchedCaseId && <button className="candidate" onClick={() => void openCase(child.matchedCaseId!)}><strong>Matched case: {child.matchedCaseId}</strong></button>}
            {['PendingMatch', 'Conflict'].includes(child.status) && (child.possibleCaseMatches.length ? <ul className="candidate-list" aria-label="Possible matches">{child.possibleCaseMatches.map((match, j) => <li key={j}><button className="candidate" onClick={() => void openCase(match.entityId)}><strong>{match.entityId}</strong><span className="status">{match.confidenceBand}</span>{match.score != null && <small>Score {match.score}</small>}<span className="open-label">View case ›</span></button></li>)}</ul> : <p>No possible matches available</p>)}
        </article>)}</section><section><details><summary>Raw API response</summary><pre>{JSON.stringify(record, null, 2)}</pre></details></section></>}
        {selectedCase !== null && (caseRecord ? <CaseDetails record={caseRecord} onBack={closeCase} /> : <section aria-label="Case details"><button className="secondary" onClick={closeCase}>Back</button><h2>Case details</h2><p>{selectedCase}</p>{caseError ? <p role="alert" className="error">{caseError}</p> : <p role="status">Retrieving case…</p>}</section>)}
        {!record && !busy && <section><h2>Case view</h2><p className="muted">No record loaded.</p><h2>Possible matches</h2><p className="muted">No matches loaded.</p></section>}</main>;
}
createRoot(document.getElementById('root')!).render(<App />);

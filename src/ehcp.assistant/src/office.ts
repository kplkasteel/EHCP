type Mailbox = { item?: { itemId?: string }; addHandlerAsync: (event: string, handler: () => void, callback: (result: { status: string }) => void) => void; removeHandlerAsync: (event: string, options: { handler: () => void }) => void; convertToRestId: (id: string, version: string) => string };
type OfficeHost = { onReady: () => Promise<{ host: string | null }>; context: { mailbox?: Mailbox }; EventType: { ItemChanged: string }; MailboxEnums: { RestVersion: { v2_0: string } } };
export function officeHost(): OfficeHost | undefined { return (window as Window & { Office?: OfficeHost }).Office; }
// Graph ID and EHCP application key are distinct; no verified mapping exists yet.
export function selectedContext(office: OfficeHost, mailbox: Mailbox): string | null {
    const id = mailbox.item?.itemId;
    return id ? mailbox.convertToRestId(id, office.MailboxEnums.RestVersion.v2_0) : null;
}

type SelectionCallbacks = {
    onMode: (mode: 'standalone' | 'outlook') => void;
    onSelection: (id: string | null) => void;
    onError: (message: string) => void;
};

export function trackSelectedEmail(office: OfficeHost, callbacks: SelectionCallbacks): () => void {
    let active = true;
    let cleanup = () => { };
    const timer = setTimeout(() => {
        if (!active) return;
        callbacks.onMode('outlook');
        callbacks.onError('Office initialization timed out. Still waiting for Office to become ready.');
    }, 10000);
    void office.onReady().then(info => {
        if (!active) return;
        clearTimeout(timer);
        callbacks.onError('');
        if (!info.host) { callbacks.onMode('standalone'); return; }
        callbacks.onMode('outlook');
        const mailbox = office.context.mailbox;
        if (!mailbox) { callbacks.onError('Outlook mailbox context is unavailable.'); return; }
        const changed = () => {
            if (!active) return;
            callbacks.onSelection(null);
            try { callbacks.onSelection(selectedContext(office, mailbox)); }
            catch { callbacks.onError('Unable to convert selected email identifier.'); }
        };
        let subscribed = false;
        cleanup = () => {
            if (subscribed) {
                subscribed = false;
                mailbox.removeHandlerAsync(office.EventType.ItemChanged, { handler: changed });
            }
        };
        changed();
        mailbox.addHandlerAsync(office.EventType.ItemChanged, changed, result => {
            if (result.status === 'succeeded') {
                subscribed = true;
                if (!active) cleanup();
            } else if (active) callbacks.onError('Unable to subscribe to email changes. Reopen the pane.');
        });
    }).catch(() => {
        if (!active) return;
        clearTimeout(timer);
        callbacks.onError('Office initialization failed. Reopen the pane.');
        callbacks.onMode('outlook');
    });
    return () => { active = false; clearTimeout(timer); cleanup(); };
}

type Mailbox = { item?: { itemId?: string }; addHandlerAsync: (event: string, handler: () => void, callback: (result: { status: string }) => void) => void; removeHandlerAsync: (event: string, options: { handler: () => void }) => void; convertToRestId: (id: string, version: string) => string };
type OfficeHost = { onReady: () => Promise<{ host: string | null }>; context: { mailbox?: Mailbox }; EventType: { ItemChanged: string }; MailboxEnums: { RestVersion: { v2_0: string } } };
export function officeHost(): OfficeHost | undefined { return (window as Window & { Office?: OfficeHost }).Office; }
// Graph ID and EHCP application key are distinct; no verified mapping exists yet.
export function selectedContext(office: OfficeHost, mailbox: Mailbox): string | null {
    const id = mailbox.item?.itemId;
    return id ? mailbox.convertToRestId(id, office.MailboxEnums.RestVersion.v2_0) : null;
}
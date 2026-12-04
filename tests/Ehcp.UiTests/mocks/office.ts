// A fake office.js, served in place of Microsoft's script when the task pane page loads.
// It gives the app only what it uses: Office.onReady, the mailbox item id, its REST conversion
// and the ItemChanged event. Tests drive it through window.__fakeOffice (see the helpers below).

export const officeScriptUrl = 'https://appsforoffice.microsoft.com/**';

export const fakeEwsId = 'FAKE-EWS-ID-001';
export const restId = (ewsId: string) => `REST-${ewsId}`;
export const fakeRestId = restId(fakeEwsId);

// now:    Office reports an Outlook host straight away
// never:  Office loads but never becomes ready
// manual: Office becomes ready only when the test calls window.__fakeOffice.ready()
export type Readiness = 'now' | 'never' | 'manual';

export function fakeOfficeScript(readiness: Readiness): string {
  return `(function () {
  var handlers = [];
  var releaseReady = null;
  var mailbox = {
    item: { itemId: '${fakeEwsId}' },
    addHandlerAsync: function (event, handler, callback) { handlers.push(handler); callback({ status: 'succeeded' }); },
    removeHandlerAsync: function (event, options) { handlers = handlers.filter(function (h) { return h !== options.handler; }); },
    convertToRestId: function (id) { return 'REST-' + id; }
  };
  window.Office = {
    EventType: { ItemChanged: 'olkItemSelectedChanged' },
    MailboxEnums: { RestVersion: { v2_0: 'v2.0' } },
    context: { mailbox: mailbox },
    onReady: function () {
      var mode = '${readiness}';
      if (mode === 'now') return Promise.resolve({ host: 'Outlook' });
      if (mode === 'never') return new Promise(function () {});
      return new Promise(function (resolve) { releaseReady = function () { resolve({ host: 'Outlook' }); }; });
    }
  };
  window.__fakeOffice = {
    // The user selects another email (null means nothing is selected).
    select: function (ewsId) {
      mailbox.item = ewsId ? { itemId: ewsId } : null;
      handlers.slice().forEach(function (h) { h(); });
    },
    ready: function () { if (releaseReady) releaseReady(); },
    listenerCount: function () { return handlers.length; }
  };
})();`;
}

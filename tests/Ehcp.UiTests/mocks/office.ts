// A fake office.js, served in place of Microsoft's script when the task pane page loads.
// It gives the app only what it uses: Office.onReady, the mailbox item id and its REST conversion.

export const officeScriptUrl = 'https://appsforoffice.microsoft.com/**';

export const fakeEwsId = 'FAKE-EWS-ID-001';
export const fakeRestId = `REST-${fakeEwsId}`;

const mailbox = `{
  item: { itemId: '${fakeEwsId}' },
  addHandlerAsync: function (event, handler, callback) { callback({ status: 'succeeded' }); },
  removeHandlerAsync: function () {},
  convertToRestId: function (id) { return 'REST-' + id; }
}`;

const common = `
  EventType: { ItemChanged: 'olkItemSelectedChanged' },
  MailboxEnums: { RestVersion: { v2_0: 'v2.0' } },
  context: { mailbox: ${mailbox} },`;

// Office reports an Outlook host with one email selected.
export const outlookReady = `window.Office = {${common}
  onReady: function () { return Promise.resolve({ host: 'Outlook' }); }
};`;

// Office loads but never becomes ready, so the app's 10-second timeout fires.
export const neverReady = `window.Office = {${common}
  onReady: function () { return new Promise(function () {}); }
};`;

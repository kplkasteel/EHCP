import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import ts from 'typescript';

const source = await readFile(new URL('../src/office.ts', import.meta.url), 'utf8');
const { outputText } = ts.transpileModule(source, {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext },
});
const { trackSelectedEmail } = await import(`data:text/javascript;base64,${Buffer.from(outputText).toString('base64')}`);

function setup(t, { deferSubscription = false } = {}) {
    t.mock.timers.enable({ apis: ['setTimeout'] });
    let ready;
    let fail;
    let handler;
    let subscribed;
    const registrations = [];
    const removals = [];
    const state = { mode: 'initializing', selection: null, error: '' };
    const updates = [];
    const mailbox = {
        item: { itemId: 'first-email' },
        convertToRestId: (id, version) => `${version}:${id}`,
        addHandlerAsync(event, callback, complete) {
            registrations.push(event);
            handler = callback;
            subscribed = complete;
            if (!deferSubscription) complete({ status: 'succeeded' });
        },
        removeHandlerAsync(event, options) { removals.push({ event, handler: options.handler }); },
    };
    const office = {
        onReady: () => new Promise((resolve, reject) => { ready = resolve; fail = reject; }),
        context: { mailbox },
        EventType: { ItemChanged: 'item-changed' },
        MailboxEnums: { RestVersion: { v2_0: 'v2' } },
    };
    const stop = trackSelectedEmail(office, {
        onMode: mode => { state.mode = mode; updates.push(['mode', mode]); },
        onSelection: selection => { state.selection = selection; state.error = ''; updates.push(['selection', selection]); },
        onError: message => { state.error = message; updates.push(['error', message]); },
    });
    t.after(stop);
    return {
        state, updates, office, mailbox, stop, registrations, removals,
        async ready(host = 'Outlook') { ready({ host }); await Promise.resolve(); },
        async fail() { fail(new Error('Office failed')); await Promise.resolve(); await Promise.resolve(); },
        changed() { handler(); },
        finishSubscription(status = 'succeeded') { subscribed({ status }); },
        get handler() { return handler; },
    };
}

test('late Office readiness after ten seconds registers ItemChanged and tracks new selections', async t => {
    const app = setup(t);
    t.mock.timers.tick(10000);
    assert.equal(app.state.mode, 'outlook');
    assert.match(app.state.error, /timed out.*Still waiting/);
    assert.deepEqual(app.registrations, []);

    await app.ready();
    assert.deepEqual(app.registrations, ['item-changed']);
    assert.equal(app.state.error, '');
    assert.equal(app.state.selection, 'v2:first-email');
    app.mailbox.item = { itemId: 'second-email' };
    app.changed();
    assert.equal(app.state.selection, 'v2:second-email');
    app.mailbox.item = undefined;
    app.changed();
    assert.equal(app.state.selection, null);

    app.stop();
    assert.deepEqual(app.removals, [{ event: 'item-changed', handler: app.handler }]);
    const count = app.updates.length;
    app.changed();
    t.mock.timers.tick(10000);
    assert.equal(app.updates.length, count);
});

test('normal Office readiness cancels the initialization timeout', async t => {
    const app = setup(t);
    await app.ready();
    assert.equal(app.state.mode, 'outlook');
    assert.equal(app.state.selection, 'v2:first-email');
    const count = app.updates.length;
    t.mock.timers.tick(10000);
    assert.equal(app.updates.length, count);
    assert.equal(app.state.error, '');
});

test('disposing before Office readiness prevents registration and callbacks', async t => {
    const app = setup(t);
    app.stop();
    t.mock.timers.tick(10000);
    await app.ready();
    assert.deepEqual(app.registrations, []);
    assert.deepEqual(app.removals, []);
    assert.deepEqual(app.updates, []);
});

test('a subscription that completes after disposal is removed exactly once', async t => {
    const app = setup(t, { deferSubscription: true });
    await app.ready();
    app.stop();
    assert.deepEqual(app.removals, []);
    const count = app.updates.length;
    app.finishSubscription();
    app.stop();
    app.changed();
    assert.deepEqual(app.removals, [{ event: 'item-changed', handler: app.handler }]);
    assert.equal(app.updates.length, count);
});

test('late readiness without a host returns to standalone and clears the timeout message', async t => {
    const app = setup(t);
    t.mock.timers.tick(10000);
    await app.ready(null);
    assert.equal(app.state.mode, 'standalone');
    assert.equal(app.state.error, '');
    assert.deepEqual(app.registrations, []);
});

test('late readiness failures are reported explicitly', async t => {
    const app = setup(t);
    t.mock.timers.tick(10000);
    await app.fail();
    assert.equal(app.state.mode, 'outlook');
    assert.match(app.state.error, /Office initialization failed/);
    assert.deepEqual(app.registrations, []);
});

test('missing mailbox context is reported after Office becomes ready', async t => {
    const app = setup(t);
    app.office.context.mailbox = undefined;
    await app.ready();
    assert.match(app.state.error, /mailbox context is unavailable/);
    assert.deepEqual(app.registrations, []);
});

test('subscription failures remain visible and are not cleared by the initial selection read', async t => {
    const app = setup(t, { deferSubscription: true });
    await app.ready();
    app.finishSubscription('failed');
    assert.match(app.state.error, /Unable to subscribe/);
    app.stop();
    assert.deepEqual(app.removals, []);
});

test('selection conversion errors clear stale context and report the failure', async t => {
    const app = setup(t);
    await app.ready();
    app.mailbox.convertToRestId = () => { throw new Error('Invalid item ID'); };
    app.changed();
    assert.equal(app.state.selection, null);
    assert.match(app.state.error, /Unable to convert/);
});
import { expect } from '@playwright/test';
import { Given, When, Then } from './fixtures';
import { hostedUrl, mailboxId } from '../fixtures/env';
import { apiProblems, emailRecord } from '../mocks/emails';
import { fakeOfficeScript, fakeRestId, officeScriptUrl, restId, type Readiness } from '../mocks/office';
import type { Page } from '@playwright/test';

// Step code for features/us-0011-addin-shell.feature (the @automate scenarios).
// The EHCP API is always faked (see the api fixture); office.js is faked or blocked per scenario.

const validationMessage = 'Enter a valid EHCP email ID (Cosmos-safe application key).';

// The descriptive inputs used in the N2 and N3 examples, and the value typed for each.
const describedInputs: Record<string, string> = {
  'an id containing + and =': 'spec+email=002',
  'an id containing / or ? or \\ or #': 'spec/email?00\\2#x',
  'a 513-character id': 'a'.repeat(513),
};

// ---------- Opening the app ----------

Given('the app is open in standalone mode', async ({ app }) => {
  await app.openStandalone();
});

When('I open the app in a browser without Office', async ({ page }) => {
  await page.goto('/');
});

When('I open the hosted add-in address in a normal browser tab', async ({ page }) => {
  await page.goto(hostedUrl);
});

const secondEwsId = 'FAKE-EWS-ID-002';

async function serveFakeOffice(page: Page, readiness: Readiness) {
  await page.route(officeScriptUrl, route => route.fulfill({ contentType: 'application/javascript', body: fakeOfficeScript(readiness) }));
}

Given('the task pane page is loaded with a fake Office that reports an Outlook host and a selected email', async ({ page, app }) => {
  await serveFakeOffice(page, 'now');
  await app.openTaskPane();
});

Given('the task pane page is loaded with a fake Office that never becomes ready', async ({ page, app }) => {
  // A fake clock, so the 10-second timeout can be passed without waiting 10 seconds.
  await page.clock.install();
  await serveFakeOffice(page, 'never');
  await app.openTaskPane();
});

Given('the task pane page is loaded with a fake Office that becomes ready only when told', async ({ page, app }) => {
  await page.clock.install();
  await serveFakeOffice(page, 'manual');
  await app.openTaskPane();
});

When('Office becomes ready', async ({ page }) => {
  await page.evaluate(() => (window as unknown as { __fakeOffice: { ready(): void } }).__fakeOffice.ready());
});

When('the user selects another email in Outlook', async ({ page }) => {
  await page.evaluate(id => (window as unknown as { __fakeOffice: { select(id: string): void } }).__fakeOffice.select(id), secondEwsId);
});

When('the user leaves no email selected in Outlook', async ({ page }) => {
  await page.evaluate(() => (window as unknown as { __fakeOffice: { select(id: null): void } }).__fakeOffice.select(null));
});

Given('the office.js address is blocked', async ({ page }) => {
  await page.route(officeScriptUrl, route => route.abort());
});

When('I open the task pane page', async ({ app }) => {
  await app.openTaskPane();
});

When('{int} seconds pass', async ({ page }, seconds: number) => {
  await page.clock.runFor(seconds * 1000);
});

// ---------- Fake API ----------

Given('the API returns an email record for {string}', async ({ api }, id: string) => {
  api.response = { status: 200, body: emailRecord(id) };
});

Given(/^the API answers the email lookup with (.+)$/, async ({ api }, problem: string) => {
  const answer = apiProblems[problem];
  if (!answer) throw new Error(`No fake API answer is defined for "${problem}"`);
  api.response = answer;
});

// ---------- Typing and clicking ----------

// Handles both a quoted value ("spec-email-002") and a described one (a 513-character id).
When(/^I enter (?!only spaces )(.+) in the "Email ID" box$/, async ({ app }, input: string) => {
  let value: string;
  if (input.startsWith('"') && input.endsWith('"')) value = input.slice(1, -1);
  else if (input in describedInputs) value = describedInputs[input];
  else value = input; // typed exactly as written, e.g. <script>alert(1)</script>
  await app.emailBox.fill(value);
});

When('I leave the "Email ID" box empty', async ({ app }) => {
  await app.emailBox.fill('');
});

When('I enter only spaces in the "Email ID" box', async ({ app }) => {
  await app.emailBox.fill('     ');
});

When('I press the "Click" button', async ({ app }) => {
  await app.clickButton.click();
});

When('I press Enter', async ({ app }) => {
  await app.emailBox.press('Enter');
});

// ---------- What is shown ----------

Then('the title {string} is shown', async ({ app }, title: string) => {
  await expect(app.title).toHaveText(title);
});

Then('the mode label {string} is shown', async ({ app }, label: string) => {
  await expect(app.modeLabel).toHaveText(label);
});

Then('the "Email ID" box and the "Click" button are shown', async ({ app }) => {
  await expect(app.emailBox).toBeVisible();
  await expect(app.clickButton).toBeVisible();
});

Then('the "Email ID" box and the "Click" button are not shown', async ({ app }) => {
  await expect(app.emailBox).toHaveCount(0);
  await expect(app.clickButton).toHaveCount(0);
});

Then('the mailbox in use is shown', async ({ app }) => {
  await expect(app.mailbox).toHaveText(`Mailbox: ${mailboxId}`);
});

Then('the "Click" button is disabled', async ({ app }) => {
  await expect(app.clickButton).toBeDisabled();
});

Then('the email record is shown with its status, id, conversation, direction and received date', async ({ app, api }) => {
  const sent = emailRecord((api.response!.body as { id: string }).id);
  await expect(app.recordHeading).toContainText(sent.status);
  await expect(app.recordField('ID')).toHaveText(sent.id);
  await expect(app.recordField('Conversation')).toHaveText(sent.conversationId);
  await expect(app.recordField('Direction')).toHaveText(sent.direction);
  await expect(app.recordField('Received')).toHaveText(sent.receivedDateTime);
});

Then('the REST id of the selected email is shown under "Selected email"', async ({ app }) => {
  await expect(app.selectedEmailHeading).toBeVisible();
  await expect(app.selectedEmailId).toHaveText(fakeRestId);
});

Then('the REST id of the new email is shown under "Selected email"', async ({ app }) => {
  await expect(app.selectedEmailId).toHaveText(restId(secondEwsId));
});

Then('the id of the first email is not shown', async ({ page }) => {
  await expect(page.getByText(fakeRestId)).toHaveCount(0);
});

Then('{string} is shown under "Selected email"', async ({ page, app }, text: string) => {
  await expect(app.selectedEmailHeading).toBeVisible();
  await expect(page.locator('section', { has: app.selectedEmailHeading }).getByText(text, { exact: true })).toBeVisible();
  await expect(app.selectedEmailId).toHaveCount(0);
});

Then('the timeout message is no longer shown', async ({ app }) => {
  await expect(app.status.getByText(/timed out/)).toHaveCount(0);
});

Then('the message {string} is shown', async ({ app }, text: string) => {
  await expect(app.message(text)).toBeVisible();
});

Then('no email record is shown', async ({ app }) => {
  await expect(app.recordHeading).toHaveCount(0);
});

Then('the page is never blank', async ({ app, page }) => {
  await expect(app.title).toBeVisible();
  expect((await page.locator('body').innerText()).trim().length).toBeGreaterThan(0);
});

Then('the {string} list is not shown', async ({ page }, label: string) => {
  await expect(page.getByLabel(label)).toHaveCount(0);
});

Then('the {string} button is not shown', async ({ page }, name: string) => {
  await expect(page.getByRole('button', { name })).toHaveCount(0);
});

// ---------- N2 and N3 outcomes ----------

Then('the lookup is sent with the id URL-encoded', async ({ api }) => {
  await expect.poll(() => api.requests.length).toBeGreaterThan(0);
  const path = new URL(api.requests[0].url()).pathname;
  expect(path).toBe(`/api/mailboxes/${mailboxId}/emails/${encodeURIComponent(describedInputs['an id containing + and ='])}`);
});

Then(/^the message "(.+)" is shown and nothing is sent$/, async ({ app, api }, text: string) => {
  await expect(app.message(text)).toBeVisible();
  expect(api.requests).toHaveLength(0);
});

Then('it is shown as plain text and no script runs', async ({ app, dialogs, page }) => {
  // The box keeps the text exactly as typed, and the page never runs it.
  await expect(app.emailBox).toHaveValue('<script>alert(1)</script>');
  await page.waitForTimeout(500);
  expect(dialogs).toHaveLength(0);
  // The "/" in the text is not allowed in an id, so the app also refuses to send it.
  await expect(app.message(validationMessage)).toBeVisible();
});

// ---------- N9 console and N10 browsers ----------

Given('the browser console is being watched', async ({ consoleWatch }) => {
  expect(consoleWatch.problems).toHaveLength(0);
});

// A short run through the standalone page: open it, look up a record, try a bad id.
When('the standalone scenarios are run', async ({ app, api }) => {
  api.response = { status: 200, body: emailRecord('spec-email-002') };
  await app.openStandalone();
  await app.emailBox.fill('spec-email-002');
  await app.clickButton.click();
  await expect(app.recordHeading).toBeVisible();
  await app.emailBox.fill('bad/id');
  await app.clickButton.click();
  await expect(app.message(validationMessage)).toBeVisible();
});

Then('there are no unhandled errors or failed requests', async ({ consoleWatch }) => {
  expect(consoleWatch.problems, consoleWatch.problems.join('\n')).toEqual([]);
});

// This scenario runs once per browser project (chromium and edge in playwright.config.ts).
// Each run checks the same expected results, so passing in both means both browsers behave the same.
When('the automated scenarios are run in Chrome and in Edge', async ({ app, api }) => {
  api.response = { status: 200, body: emailRecord('spec-email-002') };
  await app.openStandalone();
  await app.emailBox.fill('spec-email-002');
  await app.clickButton.click();
});

Then('the results are the same in both', async ({ app }) => {
  const expected = emailRecord('spec-email-002');
  await expect(app.modeLabel).toHaveText('Standalone test harness');
  await expect(app.recordHeading).toContainText(expected.status);
  await expect(app.recordField('ID')).toHaveText(expected.id);
  await expect(app.page.getByText('Alex Example', { exact: true })).toBeVisible();
});

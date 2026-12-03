import type { Request } from '@playwright/test';
import { test as base, createBdd } from 'playwright-bdd';
import { AssistantPage } from '../pages/AssistantPage';
import type { FakeResponse } from '../mocks/emails';

// What the fake API answers and what the app sent to it.
export class FakeApi {
  response: FakeResponse | null = null;
  readonly requests: Request[] = [];
}

// Browser problems seen during a scenario (US-0011 N9).
export class ConsoleWatch {
  readonly problems: string[] = [];
}

type Fixtures = {
  app: AssistantPage;
  api: FakeApi;
  consoleWatch: ConsoleWatch;
  dialogs: string[];
};

export const test = base.extend<Fixtures>({
  app: async ({ page }, use) => {
    await use(new AssistantPage(page));
  },

  // Every scenario gets a fake EHCP API, so no test ever reaches a real one.
  // Calls are recorded; the answer is whatever a step set (none set means 404).
  api: [async ({ page }, use) => {
    const api = new FakeApi();
    await page.route('**/api/**', async route => {
      api.requests.push(route.request());
      const answer = api.response ?? { status: 404, body: { error: 'not found' } };
      await route.fulfill({ status: answer.status, contentType: 'application/json', body: JSON.stringify(answer.body) });
    });
    await use(api);
  }, { auto: true }],

  consoleWatch: [async ({ page }, use) => {
    const watch = new ConsoleWatch();
    page.on('pageerror', error => watch.problems.push(`page error: ${error.message}`));
    page.on('console', message => {
      if (message.type() === 'error') watch.problems.push(`console error: ${message.text()}`);
    });
    page.on('requestfailed', request => watch.problems.push(`request failed: ${request.url()}`));
    page.on('response', response => {
      if (response.status() >= 400) watch.problems.push(`HTTP ${response.status()}: ${response.url()}`);
    });
    await use(watch);
  }, { auto: true }],

  // Any alert, confirm or prompt the page opens (a sign that injected script ran).
  dialogs: [async ({ page }, use) => {
    const seen: string[] = [];
    page.on('dialog', async dialog => {
      seen.push(dialog.message());
      await dialog.dismiss();
    });
    await use(seen);
  }, { auto: true }],
});

// Step functions used by the files in this folder: import { Given, When, Then } from './fixtures';
export const { Given, When, Then } = createBdd(test);

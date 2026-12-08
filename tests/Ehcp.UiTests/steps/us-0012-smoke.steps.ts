import { expect } from '@playwright/test';
import { Given, When, Then } from './fixtures';
import { emailRecord } from '../mocks/emails';

const emailId = 'spec-us0012-ui';
const candidates = [
  { entityId: 'case-b', confidenceBand: 'Low', score: 3 },
  { entityId: 'case-a', confidenceBand: 'High', score: 22 },
  { entityId: 'case-c', confidenceBand: 'Medium', score: 14 },
];
const child = (name: string, matches: typeof candidates) => ({
  name, status: 'PendingMatch', matchedCaseId: null, possibleCaseMatches: matches,
});

Given('the US-0012 email API returns {int} candidates', async ({ api }, count: number) => {
  api.response = { status: 200, body: { ...emailRecord(emailId), children: [child('Alex Example', candidates.slice(0, count))] } };
});

Given('the US-0012 email API returns two children', async ({ api }) => {
  api.response = { status: 200, body: { ...emailRecord(emailId), children: [
    child('Alex Example', candidates.slice(0, 2)), child('Sam Example', candidates.slice(2)),
  ] } };
});

Given('the US-0012 case details endpoint is available', async ({ page }) => {
  await page.route('**/api/mailboxes/**/cases/**', async route => {
    expect(route.request().method()).toBe('GET');
    expect(new URL(route.request().url()).pathname).toMatch(/\/cases\/case-a$/);
    await route.fulfill({ json: { entityId: 'case-a', id: 'case-a', name: 'Candidate A', relationships: [], attributes: [], communications: [] } });
  });
});

When('I perform the US-0012 standalone lookup', async ({ app }) => {
  await app.emailBox.fill(emailId);
  await app.clickButton.click();
});

Then('the US-0012 candidate list displays {int} cases in API order', async ({ page, api }, count: number) => {
  const group = page.getByRole('article', { name: 'Alex Example' });
  await expect(group).toBeVisible();
  const buttons = group.getByRole('button');
  await expect(buttons).toHaveCount(count);
  if (!count) await expect(group.getByText('No possible matches available')).toBeVisible();
  for (let i = 0; i < count; i++) {
    await expect(buttons.nth(i)).toContainText(candidates[i].entityId);
    await expect(buttons.nth(i)).toContainText(candidates[i].confidenceBand);
    await expect(buttons.nth(i)).toContainText('Score ' + candidates[i].score);
  }
  expect(api.requests.every(request => request.method() === 'GET')).toBe(true);
});

When('I open the second US-0012 candidate', async ({ page }) => {
  await page.getByRole('article', { name: 'Alex Example' }).getByRole('button').nth(1).click();
});

Then('the US-0012 case details are visible', async ({ page }) => {
  const details = page.getByRole('region', { name: 'Case details' });
  await expect(details.getByRole('heading', { name: 'Candidate A' })).toBeVisible();
  await expect(details.getByText('case-a', { exact: true })).toBeVisible();
});

When('I return from the US-0012 case details', async ({ page }) => {
  await page.getByRole('button', { name: 'Back' }).click();
});

Then('the US-0012 candidates are grouped by child', async ({ page }) => {
  const alex = page.getByRole('article', { name: 'Alex Example' });
  const sam = page.getByRole('article', { name: 'Sam Example' });
  await expect(alex.getByRole('button')).toHaveCount(2);
  await expect(alex.getByRole('button').nth(0)).toContainText('case-b');
  await expect(alex.getByRole('button').nth(1)).toContainText('case-a');
  await expect(sam.getByRole('button')).toHaveCount(1);
  await expect(sam.getByRole('button')).toContainText('case-c');
});

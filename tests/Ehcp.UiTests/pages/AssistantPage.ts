import { expect, type Locator, type Page } from '@playwright/test';

// The EHCP Assistant screen (src/ehcp.assistant). Elements are found by role and visible text,
// so a wording change on screen means a one-line change here.
export class AssistantPage {
  readonly title: Locator;
  readonly modeLabel: Locator;
  readonly emailBox: Locator;
  readonly clickButton: Locator;
  readonly mailbox: Locator;
  readonly status: Locator;
  readonly recordHeading: Locator;
  readonly selectedEmailHeading: Locator;
  readonly selectedEmailId: Locator;
  readonly specExampleList: Locator;
  readonly processExampleButton: Locator;

  constructor(readonly page: Page) {
    this.title = page.getByRole('heading', { level: 1 });
    this.modeLabel = page.locator('header small');
    this.emailBox = page.getByLabel('Email ID');
    this.clickButton = page.getByRole('button', { name: 'Click', exact: true });
    this.mailbox = page.getByText(/^Mailbox: /);
    this.status = page.getByRole('status');
    this.recordHeading = page.getByRole('heading', { name: /^Email record/ });
    this.selectedEmailHeading = page.getByRole('heading', { name: 'Selected email' });
    this.selectedEmailId = page.locator('p.identifier');
    this.specExampleList = page.getByLabel('Specification email');
    this.processExampleButton = page.getByRole('button', { name: 'Process example' });
  }

  async openStandalone(url = '/') {
    await this.page.goto(url);
    await expect(this.modeLabel).toHaveText('Standalone test harness');
  }

  async openTaskPane() {
    await this.page.goto('/taskpane.html');
  }

  // The value of a field in the email record (ID, Conversation, Direction, Received).
  recordField(label: string): Locator {
    return this.page.locator('dt', { hasText: new RegExp(`^${label}$`) }).locator('xpath=following-sibling::dd[1]');
  }

  message(text: string): Locator {
    return this.status.getByText(text, { exact: true });
  }
}

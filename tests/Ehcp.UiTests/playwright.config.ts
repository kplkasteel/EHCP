import { defineConfig, devices } from '@playwright/test';
import { defineBddConfig } from 'playwright-bdd';
import { hostedUrl } from './fixtures/env';

// All settings come from environment variables so the same tests can run locally,
// in the pipeline or against the sandbox, and so this folder can move to its own repo.
//   UI_BASE_URL   address of the add-in web app (default: the hosted copy, UI_HOSTED_URL;
//                 use http://localhost:5173 for the Vite dev server of src/ehcp.assistant)
//   UI_HOSTED_URL address of the hosted copy (see fixtures/env.ts)
//   CI            set by the pipeline; turns on retries and the JUnit report
const isCI = !!process.env.CI;
// True when started with an npm script whose name ends in ":wip" (e.g. npm run test:wip).
const wipRun = (process.env.npm_lifecycle_event ?? '').endsWith(':wip');

// Gherkin scenarios in features/ are turned into Playwright tests (in .features-gen/) by "bddgen".
// A scenario whose steps have no code yet fails when run, not silently skipped;
// unfinished scenarios are tagged @wip @fixme so they never run.
const testDir = defineBddConfig({
  features: 'features/**/*.feature',
  steps: 'steps/**/*.ts',
  missingSteps: 'fail-on-run',
});

export default defineConfig({
  testDir,
  // @wip scenarios are not ready and @manual ones are checked by hand, so neither runs by default.
  // Run the @wip ones on purpose with: npm run test:wip
  grepInvert: wipRun ? undefined : /@wip|@manual/,
  fullyParallel: true,
  forbidOnly: isCI,
  retries: isCI ? 2 : 0,
  reporter: isCI
    ? [['list'], ['junit', { outputFile: 'test-results/junit.xml' }], ['html', { open: 'never' }]]
    : [['list'], ['html', { open: 'never' }]],
  use: {
    baseURL: process.env.UI_BASE_URL ?? hostedUrl,
    trace: 'on-first-retry',
    screenshot: 'only-on-failure',
    // With EHCP_HTTPS=true the dev server uses a self-signed certificate.
    ignoreHTTPSErrors: true,
  },
  projects: [
    { name: 'chromium', use: { ...devices['Desktop Chrome'] } },
    // Manual scenarios are listed once (under chromium); Edge only repeats the automated ones.
    { name: 'edge', grep: /@automate/, use: { ...devices['Desktop Edge'], channel: 'msedge' } },
  ],
});

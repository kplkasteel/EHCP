# Ehcp.UiTests

UI tests for the **Email AI Assistant** Outlook add-in. They're written as BDD scenarios (Gherkin, Given/When/Then), the same style as the Reqnroll specs in `tests/Ehcp.Specs`, and run with [Playwright](https://playwright.dev) through [playwright-bdd](https://vitalets.github.io/playwright-bdd), using TypeScript for the step code. Owned by QA.

This folder is **self-contained**, so it can move to its own repository later (or into a shared test repo if ASC goes ahead):

- It has its own `package.json`, lock file, Node version (`.nvmrc`), TypeScript settings and `.gitignore`.
- It has no links into the rest of the repo. It doesn't import the add-in's source code or read the Specs data files.
- It reads every setting from environment variables.
- It isn't part of the .NET solution, so `dotnet build` and `dotnet test` never touch it.

## Prerequisites

- Node.js 24 (the same version the pipeline uses)
- Browsers: `npx playwright install chromium` (Edge uses the installed Microsoft Edge)

## How it works

1. You write scenarios in `features/*.feature`.
2. You write the code for each step in `steps/*.ts`, using `Given`, `When` and `Then` from `steps/fixtures.ts`.
3. `bddgen` turns the feature files into Playwright tests in `.features-gen/`. That folder is generated and not committed. Every `npm` command below runs `bddgen` first.
4. If a step has no code yet, its scenario **fails** when run ("Missing step"). It never passes by mistake.

## Commands

Run these from this folder:

| Command | What it does |
|---|---|
| `npm ci` | Install the packages from the lock file |
| `npm test` | Run the ready scenarios. `@wip` and `@manual` scenarios are skipped |
| `npm run test:ui` | Open Playwright's visual runner, for writing and debugging |
| `npm run test:wip` | Run the automated `@wip` scenarios on purpose. They fail until their steps exist |
| `npm run list` | List the scenarios a normal run would pick up |
| `npm run list:wip` | List every `@wip` scenario |
| `npm run list:manual:wip` | List the manual checks (the Outlook smoke test) |
| `npm run report` | Open the last HTML report |
| `npm run lint` | Type-check the step code |

## Settings (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `UI_BASE_URL` | the value of `UI_HOSTED_URL` | Address of the add-in web app the tests open (`/` is standalone, `/taskpane.html` is the Outlook page). Use `http://localhost:5173` for the Vite dev server of `src/ehcp.assistant` |
| `UI_HOSTED_URL` | `https://proud-mud-0cbdc6903.3.azurestaticapps.net` | The hosted copy (Azure Static Web App). The "hosted" scenarios (US-0011 D1, D4) always use it |
| `UI_MAILBOX_ID` | `ehcp-team-shared-1` | The mailbox the app was built with (`VITE_MAILBOX_ID`) |
| `CI` | not set | Set by the pipeline. Turns on retries, the JUnit report (`test-results/junit.xml`) and stops `.only` |

## Tags

| Tag | Meaning |
|---|---|
| `@wip` | Not ready yet. Skipped by a normal run and by the pipeline |
| `@manual` | Needs real Outlook Web, so it's checked by hand. These make up the smoke test checklist, are never automated and are skipped by a normal run |
| `@automate` | Planned as an automated test. Edge runs only these; Chrome runs everything |
| `@e2e` | Automated, but needs the real API and seeded data (`rake up`), not fake responses |
| `@US-0011` etc. | The user story the scenarios cover |

"TBC" in a feature file marks an expected result that's waiting on an open question.

Don't put `@fixme` or `@skip` on a Feature line, or on every scenario in a file: playwright-bdd then leaves the whole file out, and it won't even be listed.

## Layout

```
features/  Gherkin feature files, one per story (e.g. us-0011-addin-shell.feature)
steps/     step code; fixtures.ts holds the shared Given/When/Then and fixtures
           (a fake EHCP API on every scenario, a console watcher and a dialog watcher)
pages/     page objects (AssistantPage.ts: the add-in screen, found by role and visible text)
mocks/     fake API responses (emails.ts) and a fake office.js (office.ts)
fixtures/  settings read from environment variables (env.ts)
```

No test ever reaches a real EHCP API: every call to `/api/...` is answered by the fake API in `steps/fixtures.ts`. The Outlook page's office.js is replaced by a fake (or blocked) in the scenarios that need it.

## Current status

- **US-0011 (5103):** 43 tests: 21 manual and 22 automated. The automated ones have step code and run in Chrome and Edge, so `npm test` runs them. N13 and N14 check that the pane follows email changes, including when Office becomes ready after the 10-second timeout (fixed in 3c0abf7). The manual checks were run by hand on 3 Dec in the new Outlook on the web. O4 and O7 showed the pane not following an email change in a personal outlook.com account, and still did on 4 Dec after 3c0abf7 was deployed. Patrick couldn't reproduce it, so they're passed by decision; if it's seen again in a later story, it will be raised as a bug.
- **US-0012 (5112):** 30 planned tests (28 automated with fake API responses, 2 end-to-end against `rake up`), all `@wip`. The `@e2e` tag marks tests that need the real API and seeded data.
- **Not yet hooked into the pipeline.** The plan is to add a `rake ui` task and a separate pipeline template that publishes the JUnit results. This will be agreed with the devs first.

## Moving this folder to its own repo

1. Copy this folder to the root of the new repo, keeping its git history (for example with `git subtree split --prefix tests/Ehcp.UiTests`).
2. Move the pipeline template for these tests across, and change its working directory to the new repo root.
3. Set `UI_BASE_URL` (and any later variables) in the new pipeline.
4. Remove the `rake ui` task from this repo.

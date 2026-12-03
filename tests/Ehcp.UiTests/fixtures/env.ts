// Addresses come from environment variables so the same tests run against any copy of the app.
//   UI_BASE_URL    the app the tests open (see playwright.config.ts)
//   UI_HOSTED_URL  the hosted copy, used by the "hosted" scenarios (D1, D4)
export const hostedUrl = process.env.UI_HOSTED_URL ?? 'https://proud-mud-0cbdc6903.3.azurestaticapps.net';

// The mailbox the app uses unless VITE_MAILBOX_ID was set when it was built.
export const mailboxId = process.env.UI_MAILBOX_ID ?? 'ehcp-team-shared-1';

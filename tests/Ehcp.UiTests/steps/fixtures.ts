import { test as base, createBdd } from 'playwright-bdd';

// Shared fixtures go here (page objects, fake office.js, fake API) once the app exists.
export const test = base;

// Step functions used by the files in this folder: import { Given, When, Then } from './fixtures';
export const { Given, When, Then } = createBdd(test);

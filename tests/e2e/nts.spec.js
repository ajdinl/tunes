// NTS Radio shows: found in Search and Discover, played through the SoundCloud or Mixcloud
// widget that holds the recording. Both widgets are stand-ins (tests/support), and the NTS
// API answers come from the fake internet.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { test, expect, open, expectPlaying } from './helpers.js';

const support = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'support');
const SC_WIDGET = fs.readFileSync(path.join(support, 'fake-soundcloud-widget.js'), 'utf8');
const MC_WIDGET = fs.readFileSync(path.join(support, 'fake-mixcloud-widget.js'), 'utf8');

test.beforeEach(async ({ context }) => {
  const html = (r) => r.fulfill({ contentType: 'text/html', body: '<!doctype html><title>widget</title>' });
  await context.route('https://w.soundcloud.com/player/api.js', (r) => r.fulfill({ contentType: 'text/javascript', body: SC_WIDGET }));
  await context.route('https://w.soundcloud.com/player/?**', html);
  await context.route('https://widget.mixcloud.com/media/js/widgetApi.js', (r) => r.fulfill({ contentType: 'text/javascript', body: MC_WIDGET }));
  await context.route('https://player-widget.mixcloud.com/widget/iframe/?**', html);
});

const show = (page, title) => page.locator('#main .tr', { has: page.locator('.tr__title', { hasText: title }) });

test('Discover: NTS Picks play through SoundCloud or Mixcloud, whichever holds the recording', async ({ page }) => {
  await open(page, '/discover?source=nts');
  await expect(page.locator('#main .tr__title')).toHaveText(['Coastline Selects', 'Harbor Hour w/ Kaito']);

  await show(page, 'Harbor Hour w/ Kaito').locator('.tr__title').click();
  await expect(page.locator('.scdock.scdock--soundcloud')).toBeVisible();
  await expect(page.locator('.scdock__label')).toHaveText('SoundCloud');
  await expect(page.locator('.scdock iframe[title="SoundCloud"]')).toHaveAttribute('src', /^https:\/\/w\.soundcloud\.com\/player\/\?url=https%3A%2F%2Fsoundcloud\.com%2Fnts-latest%2Fharbor-hour-w-kaito&/);
  await expectPlaying(page);
  // The show's own title stays, not the name of the SoundCloud upload.
  await expect(page.locator('.deck__title')).toHaveText('Harbor Hour w/ Kaito');

  await show(page, 'Coastline Selects').locator('.tr__title').click();
  await expect(page.locator('.scdock.scdock--mixcloud')).toBeVisible();
  await expect(page.locator('.scdock__label')).toHaveText('Mixcloud');
  await expect(page.locator('.scdock iframe[title="Mixcloud"]')).toHaveAttribute('src', /feed=%2FNTSRadio%2Fcoastline-selects-2nd-may-2024%2F/);
  await expect(page.locator('.deck__title')).toHaveText('Coastline Selects');
  await expectPlaying(page);
  expect(await page.evaluate(() => window.__sc.widgets.at(-1).playing)).toBe(false);

  // A genre lists its newest shows.
  await page.locator('#main .chip', { hasText: 'Jazz' }).click();
  await expect(page.locator('#main .tr__title')).toHaveText(['Harbor Hour w/ Kaito']);
});

test('the player stays folded; it opens by itself when it needs a tap to start, and folds again once playing', async ({ page }) => {
  await open(page, '/discover?source=nts');
  await show(page, 'Harbor Hour w/ Kaito').locator('.tr__title').click();
  await expect(page.locator('.scdock.scdock--soundcloud')).toHaveClass(/is-min/);
  await expectPlaying(page);

  // Like an iPhone: Play waits for a tap inside the player.
  await page.evaluate(() => { window.__sc.blocked = true; });
  await page.locator('.deck .dial').hover();
  await page.locator('.deck .play').click();
  await expectPlaying(page, false);
  await page.locator('.deck .play').click();
  await expect(page.locator('.scdock')).not.toHaveClass(/is-min/, { timeout: 8000 });
  await expect(page.locator('.toast')).toContainText('Tap play in the SoundCloud player to start');
  await page.evaluate(() => window.__sc.tap());
  await expectPlaying(page);
  await expect(page.locator('.scdock')).toHaveClass(/is-min/);

  // Opened by hand, it stays open.
  await page.getByRole('button', { name: 'Show the SoundCloud player' }).click();
  await expect(page.locator('.scdock')).not.toHaveClass(/is-min/);
  await page.reload();
  await expect(page.locator('.scdock')).not.toHaveClass(/is-min/);
});

test('Search: NTS shows count as sets; NTS can be turned off like any source', async ({ page }) => {
  await open(page, '/search?q=harbor&type=sets');
  const section = page.locator('#main .sec', { has: page.locator('.sec__title', { hasText: 'NTS Radio: shows from the archive' }) });
  await expect(section.locator('.tr__title')).toHaveText(['Harbor Hour w/ Kaito']);
  await expect(page.locator('.searchsrc .chip--nts')).toHaveAttribute('aria-pressed', 'true');

  await open(page, '/settings?tab=music');
  await page.locator('.switch[data-source="nts"]').click();
  await expect(page.locator('.switch[data-source="nts"]')).toHaveAttribute('aria-checked', 'false');
  await open(page, '/discover');
  await expect(page.locator('.tabs .tab[data-tab="hearthis"]')).toHaveCount(1);
  await expect(page.locator('.tabs .tab[data-tab="nts"]')).toHaveCount(0);
  await open(page, '/search?q=harbor&type=sets');
  await expect(page.locator('.searchsrc .chip--nts')).toHaveCount(0);
  await expect(page.locator('#main .sec__title', { hasText: 'NTS Radio' })).toHaveCount(0);
});

test('everything that needs an API key or token (Jamendo, ListenBrainz) is hidden', async ({ page }) => {
  await open(page, '/settings?tab=music');
  await expect(page.locator('.switch[data-source="nts"]')).toHaveCount(1);
  await expect(page.locator('.switch[data-source="jamendo"]')).toHaveCount(0);
  await expect(page.locator('#main h2', { hasText: 'Jamendo' })).toHaveCount(0);
  await open(page, '/discover?source=jamendo');
  await expect(page.locator('.tabs .tab[data-tab="jamendo"]')).toHaveCount(0);
  await expect(page.locator('.tabs .tab.is-on')).toHaveAttribute('data-tab', 'audius');
  await open(page, '/settings?tab=more');
  await expect(page.locator('#main h2', { hasText: 'Backup' })).toHaveCount(1);
  await expect(page.locator('#main h2', { hasText: 'ListenBrainz' })).toHaveCount(0);
});

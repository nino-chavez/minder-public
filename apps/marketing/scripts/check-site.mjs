import { readFile, stat } from 'node:fs/promises';
import { join } from 'node:path';

const routes = ['', 'features', 'demo', 'walkthroughs', 'privacy', 'support', 'app-store'];
const failures = [];
// Minder is public; every App Store link must be its own product page.
const minderAppStoreUrl = 'https://apps.apple.com/us/app/minder-your-day/id6803974428';

for (const route of routes) {
  const file = join('dist', route, 'index.html');
  try {
    await stat(file);
  } catch {
    failures.push(`${file}: missing built route`);
    continue;
  }

  const html = await readFile(file, 'utf8');
  const h1Count = (html.match(/<h1(?:\s|>)/g) ?? []).length;
  if (h1Count !== 1) failures.push(`${file}: expected one h1, found ${h1Count}`);
  if (!/<main[\s>]/.test(html)) failures.push(`${file}: missing main landmark`);
  if (!/aria-label="Primary navigation"/.test(html)) failures.push(`${file}: missing named primary navigation`);
  if (/<img(?![^>]*\balt=)[^>]*>/g.test(html)) failures.push(`${file}: image without alt text`);
  if (/\b(TBD|REPLACE_FOR_PROJECT)\b/.test(html)) failures.push(`${file}: unresolved placeholder reached public output`);
  const appStoreLinks = html.match(/https:\/\/apps\.apple\.com\/[^"'\s<]*/g) ?? [];
  for (const link of appStoreLinks) {
    if (link !== minderAppStoreUrl) failures.push(`${file}: App Store link is not Minder's product page: ${link}`);
  }
  if (['', 'app-store'].includes(route) && !appStoreLinks.length) failures.push(`${file}: missing the App Store download link`);
  if (/\bAI-powered\b/i.test(html)) failures.push(`${file}: unsupported AI-powered claim`);
  if (/nanny-bubble\.pages\.dev\/(today|capture|routines)\/?/.test(html)) failures.push(`${file}: retired prototype route reached public output`);
  if (!html.includes(`rel="canonical" href="https://mindyourday.app/${route ? `${route}/` : ''}"`)) {
    failures.push(`${file}: missing official mindyourday.app canonical URL`);
  }
  if (route === 'demo' && !/Every name and detail is invented/.test(html)) failures.push(`${file}: missing fictional-data disclosure`);
}

try {
  const redirects = await readFile(join('dist', '_redirects'), 'utf8');
  for (const legacyRoute of ['/today', '/capture', '/routines']) {
    if (!redirects.includes(legacyRoute)) failures.push(`dist/_redirects: missing legacy route ${legacyRoute}`);
  }
} catch {
  failures.push('dist/_redirects: missing legacy prototype redirects');
}

if (failures.length > 0) {
  for (const failure of failures) console.error(failure);
  process.exit(1);
}

console.log(`site checks passed for ${routes.length} routes`);

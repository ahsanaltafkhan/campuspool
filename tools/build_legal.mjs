// Turns assets/legal/*.md (shown in the app) into the web pages Google Play
// links to, so there is one source of truth. Run: node tools/build_legal.mjs
import { readFileSync, writeFileSync } from 'node:fs';

const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const inline = (s) => esc(s).replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>');

for (const doc of ['privacy', 'terms']) {
  const md = readFileSync(new URL(`../assets/legal/${doc}.md`, import.meta.url), 'utf8');
  let title = '', body = '', list = false;
  for (const line of md.split(/\r?\n/)) {
    if (!line.startsWith('- ') && list) { body += '</ul>\n'; list = false; }
    if (line.startsWith('## ')) body += `<h2>${inline(line.slice(3))}</h2>\n`;
    else if (line.startsWith('# ')) { title = line.slice(2); body += `<h1>${inline(title)}</h1>\n`; }
    else if (line.startsWith('- ')) { if (!list) { body += '<ul>\n'; list = true; } body += `<li>${inline(line.slice(2))}</li>\n`; }
    else if (line.trim()) body += `<p>${inline(line)}</p>\n`;
  }
  if (list) body += '</ul>\n';
  writeFileSync(new URL(`../admin_web/${doc}.html`, import.meta.url), `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>CampusPool – ${esc(title)}</title>
  <link rel="stylesheet" href="styles.css">
  <style>.legal { max-width: 720px; line-height: 1.6; } .legal h2 { margin-top: 28px; } .legal li { margin: 6px 0; }</style>
</head>
<body>
<main class="legal">
${body}<p><a href="privacy.html">Privacy Policy</a> · <a href="terms.html">Terms of Use</a> · <a href="delete-account.html">Delete your account</a></p>
</main>
</body>
</html>
`);
}

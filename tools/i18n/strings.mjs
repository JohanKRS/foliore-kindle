// Writes foliore/strings.lua: the app's words in each language of the interface. Most are the
// web's own (tools/i18n/strings.json names the web's key); the few the Kindle alone says are
// written there in every language. Usage: node tools/i18n/strings.mjs [foliore-web/assets/i18n]
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const ui = ['en', 'pt-BR', 'es', 'fr', 'de', 'it', 'ja', 'zh-CN'];
const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const webDir = process.argv[2] || path.join(root, '..', 'foliore-web', 'assets', 'i18n');
const source = JSON.parse(fs.readFileSync(path.join(root, 'tools', 'i18n', 'strings.json'), 'utf8'));
const web = Object.fromEntries(ui.map((lang) => [lang, JSON.parse(fs.readFileSync(path.join(webDir, `${lang}.json`), 'utf8'))]));
const q = (s) => '"' + s.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n') + '"';

/** The web's text for a key in a language ({name} → %{name}, renamed as vars say); a count's
 * form a language lacks (Japanese and Chinese have only "other") takes its "other". */
function fromWeb(lang, entry) {
  let text = web[lang][entry.web];
  if (typeof text !== 'string' && /\.one$/.test(entry.web)) text = web[lang][entry.web.replace(/\.one$/, '.other')];
  if (typeof text !== 'string') return null;
  return text.replace(/\{(\w+)\}/g, (_, name) => `%{${(entry.vars && entry.vars[name]) || name}}`);
}

const missing = [];
let out = `--[[--
The app's words in each language of the interface. Made by tools/i18n/strings.mjs
from the web's translations and tools/i18n/strings.json: change those, not this.
]]
return {
`;
for (const lang of ui) {
  out += `    [${q(lang)}] = {\n`;
  for (const [key, entry] of Object.entries(source)) {
    const text = entry.web ? fromWeb(lang, entry) : entry[lang];
    if (typeof text !== 'string') {
      missing.push(`${lang} ${key}`);
      continue;
    }
    out += `        [${q(key)}] = ${q(text)},\n`;
  }
  out += '    },\n';
}
out += '}\n';
fs.writeFileSync(path.join(root, 'foliore.koplugin', 'foliore', 'strings.lua'), out);
if (missing.length) console.warn(`Not translated (English is shown): ${missing.join(', ')}`);

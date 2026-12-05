// Writes foliore/languages.lua: the names of the books' languages in each language of the interface,
// as the web shows them. Usage: node tools/i18n/languages.mjs path/to/foliore-web
import fs from 'fs';
const src = fs.readFileSync(process.argv[2] + '/assets/js/languages.js', 'utf8');
const codes = eval(src.match(/const CODES = \(([\s\S]*?)\)\.split/)[1]).split(' ');
const three = eval('(' + src.match(/const THREE_LETTER = (\{[\s\S]*?\});/)[1] + ')');
const ui = ['en', 'pt-BR', 'es', 'fr', 'de', 'it', 'ja', 'zh-CN'];
const q = (s) => '"' + s.replace(/\\/g, '\\\\').replace(/"/g, '\\"') + '"';
let out = `--[[--
The names of the books' languages (BCP 47 codes, as Foliore keeps them) in
each language of the interface, as the web shows them (Intl.DisplayNames,
written out here: KOReader has no such table). Made by
tools/i18n/languages.mjs from the web's list of codes.
]]
local Languages = {}

-- ISO 639-2 codes found in EPUBs, to their ISO 639-1 one.
Languages.THREE = {\n`;
for (const [k, v] of Object.entries(three)) out += `    ${k} = ${q(v)},\n`;
out += `}\n\nLanguages.NAMES = {\n`;
for (const lang of ui) {
  const names = new Intl.DisplayNames([lang], { type: 'language', languageDisplay: 'standard', fallback: 'none' });
  out += `    [${q(lang)}] = {\n`;
  for (const code of codes) {
    const name = names.of(code);
    if (!name) continue;
    const cap = name.charAt(0).toLocaleUpperCase(lang) + name.slice(1);
    out += `        [${q(code.toLowerCase())}] = ${q(cap)},\n`;
  }
  out += `    },\n`;
}
out += `}\n\n--- "pt-BR" → "Português (Brasil)" in the interface's language; an unknown value as it is.
function Languages.name(value, ui)
    local raw = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("_", "-")
    if raw == "" then
        return ""
    end
    local names = Languages.NAMES[ui] or Languages.NAMES.en
    local lower = raw:lower()
    if names[lower] then
        return names[lower]
    end
    local base = lower:match("^([^-]+)")
    base = Languages.THREE[base] or base
    return names[base] or raw
end

return Languages
`;
fs.writeFileSync(new URL('../../foliore.koplugin/foliore/languages.lua', import.meta.url), out);


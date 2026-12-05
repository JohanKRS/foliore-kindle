// Writes foliore/dates.lua: months, days, hours and number signs in each language of the
// interface, as the browser writes them (Intl). Usage: node tools/i18n/dates.mjs
import fs from 'fs';
const ui = ['en', 'pt-BR', 'es', 'fr', 'de', 'it', 'ja', 'zh-CN'];
const q = (s) => '"' + s.replace(/\\/g, '\\\\').replace(/"/g, '\\"') + '"';
const list = (a) => '{ ' + a.map(q).join(', ') + ' }';
let out = `--[[--
Months, days of the week, hours, durations and numbers in each language of
the interface, as the web writes them (Intl), written out here. Made by
tools/i18n/dates.mjs from the browser's own formats.
]]
local Dates = {}

Dates.FORMATS = {\n`;
for (const lang of ui) {
  const month = (style) => Array.from({ length: 12 }, (_, m) => new Intl.DateTimeFormat(lang, { month: style, timeZone: 'UTC' }).format(new Date(Date.UTC(2000, m, 1))).replace('.', ''));
  const sunday = new Date(2023, 0, 1);
  const weekdays = Array.from({ length: 7 }, (_, d) => new Intl.DateTimeFormat(lang, { weekday: 'short' }).format(new Date(2023, 0, 1 + d)).replace('.', ''));
  const hours = Array.from({ length: 24 }, (_, h) => {
    const text = new Intl.DateTimeFormat(lang, { hour: 'numeric' }).format(new Date(2000, 0, 1, h));
    return /^\d+$/.test(text) ? `${Number(text)}h` : text;
  });
  const unit = (name) => new Intl.NumberFormat(lang, { style: 'unit', unit: name, unitDisplay: 'short', maximumFractionDigits: 0 }).format(7).replace('7', '%d');
  const decimal = new Intl.NumberFormat(lang).format(1.5).replace(/[15]/g, '');
  const group = new Intl.NumberFormat(lang).format(12345).replace(/[0-9]/g, '');
  const group4 = /[^0-9]/.test(new Intl.NumberFormat(lang).format(1234));
  let first = 1;
  try {
    const l = new Intl.Locale(lang);
    const info = l.getWeekInfo ? l.getWeekInfo() : l.weekInfo;
    if (info && info.firstDay) first = info.firstDay % 7;
  } catch {}
  out += `    [${q(lang)}] = {
        months = ${list(month('long'))},
        months_short = ${list(month('short'))},
        months_narrow = ${list(month('narrow'))},
        weekdays = ${list(weekdays)},
        hours = ${list(hours)},
        hour = ${q(unit('hour'))},
        minute = ${q(unit('minute'))},
        decimal = ${q(decimal)},
        group = ${q(group)},
        week_start = ${first},
        group4 = ${group4},
    },\n`;
}
out += `}

function Dates.format(lang)
    return Dates.FORMATS[lang] or Dates.FORMATS.en
end

return Dates
`;
fs.writeFileSync(new URL('../../foliore.koplugin/foliore/dates.lua', import.meta.url), out);


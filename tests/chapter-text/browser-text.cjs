// node browser-text.cjs <file>...: each file's text as the web's reader counts it (its
// EpubPublication.sanitize, then runtime.js's text nodes), written to <file>.web.txt.
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const file of process.argv.slice(2)) {
    const source = fs.readFileSync(file, 'utf8');
    const text = await page.evaluate((source) => {
      const doc = new DOMParser().parseFromString(source, 'text/html');
      doc.querySelectorAll('script, iframe, frame, frameset, object, embed, form, input, button, textarea, audio, video, base, meta[http-equiv]')
        .forEach((element) => element.remove());
      const block = document.createElement('div');
      [...doc.body.childNodes].filter((n) => n.nodeName !== 'SCRIPT').forEach((n) => block.appendChild(document.importNode(n, true)));
      const walker = document.createTreeWalker(block, NodeFilter.SHOW_TEXT, { acceptNode(n) {
        return n.parentElement && !n.parentElement.closest('script,style,nav,noscript,iframe,object,mark[data-foliore-hidden]')
          ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT;
      } });
      const out = [];
      let n;
      while ((n = walker.nextNode())) out.push(n.textContent);
      return out.join('');
    }, source);
    fs.writeFileSync(file + '.web.txt', text);
  }
  await browser.close();
})().catch((error) => { console.error(error); process.exit(1); });

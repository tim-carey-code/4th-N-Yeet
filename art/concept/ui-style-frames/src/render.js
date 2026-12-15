const { chromium } = require('playwright');
(async () => {
  const [file, prefix, scale] = process.argv.slice(2);
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1280, height: 800 }, deviceScaleFactor: +(scale || 1) });
  await p.goto('file://' + require('path').resolve(file));
  await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(300);
  for (const id of ['menu', 'call', 'hud']) await (await p.$('#' + id)).screenshot({ path: `${prefix}_${id}.png` });
  await b.close();
})();

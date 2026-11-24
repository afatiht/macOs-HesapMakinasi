#!/usr/bin/env node
// Resources/design altındaki HTML kaynaklarından uygulama simgesini ve DMG arka planını üretir.
// Kullanım: node scripts/render-assets.js   (Playwright + Chromium gerekir)
// Çıktılar depoya işlenmiştir; yalnızca tasarım değiştiğinde yeniden çalıştırmak gerekir.
const path = require('path');
const fs = require('fs');
const { chromium } = require('playwright');

const root = path.resolve(__dirname, '..');
const design = path.join(root, 'Resources', 'design');
const iconset = path.join(root, 'Resources', 'AppIcon.iconset');
const dmgDir = path.join(root, 'Resources', 'dmg');

async function shot(browser, file, out, width, height, scale) {
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: scale });
  await page.goto('file://' + path.join(design, file));
  await page.waitForTimeout(200);
  await page.screenshot({ path: out, omitBackground: true });
  await page.close();
}

(async () => {
  fs.mkdirSync(iconset, { recursive: true });
  fs.mkdirSync(dmgDir, { recursive: true });
  const browser = await chromium.launch();

  const icons = [
    ['icon_16x16.png', 16], ['icon_16x16@2x.png', 32],
    ['icon_32x32.png', 32], ['icon_32x32@2x.png', 64],
    ['icon_128x128.png', 128], ['icon_128x128@2x.png', 256],
    ['icon_256x256.png', 256], ['icon_256x256@2x.png', 512],
    ['icon_512x512.png', 512], ['icon_512x512@2x.png', 1024],
  ];
  for (const [name, size] of icons) {
    await shot(browser, 'icon.html', path.join(iconset, name), 1024, 1024, size / 1024);
  }

  await shot(browser, 'dmg-background.html', path.join(dmgDir, 'background.png'), 600, 380, 1);
  await shot(browser, 'dmg-background.html', path.join(dmgDir, 'background@2x.png'), 600, 380, 2);

  await browser.close();
  console.log('Tamam:', iconset, dmgDir);
})();

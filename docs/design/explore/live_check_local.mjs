import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

// Set KHARCHA_LOCAL_SHOT_DIR to the output folder (e.g. under Downloads).
const outDir = process.env.KHARCHA_LOCAL_SHOT_DIR ?? 'local-shots'
await mkdir(outDir, { recursive: true })
const URL = 'http://127.0.0.1:8765/'

async function tour(browser, prefix, colorScheme) {
  const context = await browser.newContext({
    viewport: { width: 412, height: 915 },
    deviceScaleFactor: 2,
    isMobile: true,
    hasTouch: true,
    colorScheme
  })
  const page = await context.newPage()
  page.on('pageerror', (err) => console.log('PAGEERROR', String(err).slice(0, 200)))
  await page.goto(URL, { waitUntil: 'networkidle', timeout: 120000 })
  await page.waitForTimeout(6000)
  for (const y of [728, 736, 720, 744]) {
    await page.mouse.click(206, y)
    await page.waitForTimeout(2500)
  }
  await page.screenshot({ path: `${outDir}\\${prefix}01_pulse.png` })
  console.log('SHOT', `${prefix}01_pulse.png`)
  const shot = async (name) => {
    await page.waitForTimeout(1400)
    await page.screenshot({ path: `${outDir}\\${prefix}${name}.png` })
    console.log('SHOT', `${prefix}${name}.png`)
  }
  const tab = async (x, name) => {
    await page.mouse.click(x, 869)
    await shot(name)
  }
  await tab(130, '02_ledger')
  await tab(206, '03_insights')
  await tab(282, '04_split')
  await tab(358, '05_profile')
  await tab(54, '06_pulse_back')
  await page.mouse.click(364, 793)
  await shot('07_quickadd')
  await context.close()
}

const browser = await chromium.launch()
await tour(browser, 'local_', 'light')
await tour(browser, 'dark_', 'dark')
await browser.close()
console.log('DONE')

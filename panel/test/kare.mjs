// Gerçek tarayıcı kanıtı: 4 boyut × sayfalar (yerel test sunucusu, test parolası)
import { chromium } from "/Users/hayli/.hermes/hermes-agent/node_modules/playwright/index.mjs"
const U = "http://127.0.0.1:8088"
const b = await chromium.launch({ executablePath: "/Users/hayli/Library/Caches/ms-playwright/chromium_headless_shell-1243/chrome-headless-shell-mac-arm64/chrome-headless-shell" })
const boyutlar = [[1440, 900], [1024, 768], [768, 1024], [390, 844]]
for (const [w, h] of boyutlar) {
  const c = await b.newContext({ viewport: { width: w, height: h }, colorScheme: w === 1024 ? "dark" : "light" })
  const p = await c.newPage()
  const hatalar = []; p.on("pageerror", (e) => hatalar.push(e.message)); p.on("console", (m) => m.type() === "error" && hatalar.push(m.text()))
  await p.goto(U); await p.waitForSelector("#parola")
  if (w === 1440) await p.screenshot({ path: `kare/giris-${w}.png` })
  await p.fill("#parola", "Cli-parola1"); await p.click("button[type=submit]")
  await p.waitForSelector("text=Depolama", { timeout: 10000 })
  for (const s of ["genel", "dosyalar", "tv", "tm", "disk", "sistem"]) {
    await p.goto(`${U}/#${s}`); await p.reload(); await p.waitForTimeout(900)
    await p.screenshot({ path: `kare/${s}-${w}.png`, fullPage: true })
  }
  await p.goto(`${U}/#dosyalar`); await p.reload(); await p.waitForTimeout(600)
  await p.click("text=Depo"); await p.waitForTimeout(700)
  await p.screenshot({ path: `kare/dosyalar-depo-${w}.png`, fullPage: true })
  console.log(w, "x", h, hatalar.length ? "HATA: " + hatalar.join(" | ") : "konsol temiz")
  await c.close()
}
await b.close()

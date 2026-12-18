// Fotoğraflar sayfası gerçek tarayıcı kanıtı: 4 boyut (yerel Docker test sunucusu, test parolası)
import { chromium } from "/Users/hayli/.hermes/hermes-agent/node_modules/playwright/index.mjs"
const U = "http://127.0.0.1:8088"
const b = await chromium.launch({ executablePath: "/Users/hayli/Library/Caches/ms-playwright/chromium_headless_shell-1243/chrome-headless-shell-mac-arm64/chrome-headless-shell" })
for (const [w, h] of [[1440, 900], [1920, 1080], [1280, 720], [390, 844]]) {
  const c = await b.newContext({ viewport: { width: w, height: h } })
  const p = await c.newPage()
  const hatalar = []; p.on("pageerror", (e) => hatalar.push(e.message)); p.on("console", (m) => m.type() === "error" && hatalar.push(m.text()))
  await p.goto(U); await p.waitForSelector("#parola")
  await p.fill("#parola", "Cli-parola1"); await p.click("button[type=submit]")
  await p.waitForSelector("text=Depolama", { timeout: 10000 })
  await p.goto(`${U}/#foto`); await p.reload()
  await p.waitForSelector("text=Mass Storage Camera bağlı", { timeout: 10000 })
  await p.waitForTimeout(800)
  await p.screenshot({ path: `kare/foto-${w}.png`, fullPage: true })
  await p.click("text=Aktar ve telefondan sil"); await p.waitForSelector("text=Aktarılanlar telefondan silinsin mi?"); await p.waitForTimeout(500)
  await p.screenshot({ path: `kare/foto-onay-${w}.png` })
  const tasma = await p.evaluate(() => document.documentElement.scrollWidth > innerWidth)
  console.log(w, "x", h, hatalar.length ? "HATA: " + hatalar.join(" | ") : "konsol temiz", tasma ? "YATAY TAŞMA" : "taşma yok")
  await c.close()
}
await b.close()

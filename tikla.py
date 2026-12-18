# Görünür, tam metni eşleşen son öğeye fareyle tıklar; /api isteklerini basar. Kullanım: tikla.py "<metin>"
import sys, asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.connect_over_cdp("http://localhost:9450")
        pg = next(pg for c in b.contexts for pg in c.pages if "192.168.2.100" in pg.url)
        istek = []
        pg.on("request", lambda r: istek.append(f"{r.method} {r.url} {(r.post_data or '')[:400]}") if "/api/" in r.url else None)
        xy = await pg.evaluate("(t)=>{const e=[...document.querySelectorAll('button,a,span,div')].filter(e=>e.offsetParent&&e.innerText&&e.innerText.trim()===t).pop(); if(!e) return null; const r=e.getBoundingClientRect(); return [r.x+r.width/2,r.y+r.height/2];}", sys.argv[1])
        print("öğe", xy)
        if xy: await pg.mouse.click(*xy); await pg.wait_for_timeout(8000)
        await pg.screenshot(path="/tmp/nas_menu.png")
        print("\n".join(istek))
asyncio.run(main())

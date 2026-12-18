# Servis satırının düzenle düğmesine basar, açılan menüyü ve /api isteklerini basar. Kullanım: menu.py "<servis>" ["<menü öğesi>"]
import sys, asyncio
from playwright.async_api import async_playwright
BUL = """(ad)=>{const s=[...document.querySelectorAll('span[id*=col_name]')].find(e=>e.innerText.trim()===ad);
 const b=s&&s.closest('tr').querySelector('button.labutton-edit'); if(!b) return 'yok';
 const r=b.getBoundingClientRect(); return [r.x+r.width/2, r.y+r.height/2];}"""
async def main():
    ad = sys.argv[1]; oge = sys.argv[2] if len(sys.argv) > 2 else None
    async with async_playwright() as p:
        b = await p.chromium.connect_over_cdp("http://localhost:9450")
        pg = next(pg for c in b.contexts for pg in c.pages if "192.168.2.100" in pg.url)
        istek = []
        pg.on("request", lambda r: istek.append(f"{r.method} {r.url} {(r.post_data or '')[:400]}") if "/api/" in r.url else None)
        xy = await pg.evaluate(BUL, ad); print("düğme", xy)
        await pg.mouse.move(*xy); await pg.wait_for_timeout(300); await pg.mouse.click(*xy); await pg.wait_for_timeout(1500)
        print("POPUP:", await pg.evaluate("[...document.querySelectorAll('.gwt-PopupPanel,.gwt-DecoratedPopupPanel,[class*=opup],[class*=enu]')].filter(e=>e.offsetParent).map(e=>e.innerText.trim().replace(/\\s+/g,' ')).filter(Boolean).join(' || ')"))
        if oge:
            xy2 = await pg.evaluate("(t)=>{const e=[...document.querySelectorAll('*')].filter(e=>e.offsetParent&&e.children.length===0&&e.innerText&&e.innerText.trim()===t).pop(); if(!e) return null; const r=e.getBoundingClientRect(); return [r.x+r.width/2,r.y+r.height/2];}", oge)
            print("öğe", xy2)
            if xy2: await pg.mouse.click(*xy2); await pg.wait_for_timeout(5000)
        await pg.screenshot(path="/tmp/nas_menu.png")
        print("\n".join(istek))
asyncio.run(main())

# UI'nin set_config isteğini yakalayıp spindown_wait_time değerini değiştirir. Kullanım: ara_degistir.py <saniye> "<UI'de tıklanacak seçenek>"
import sys, asyncio, json
from playwright.async_api import async_playwright
async def main():
    sn = int(sys.argv[1]); secenek = sys.argv[2]
    async with async_playwright() as p:
        b = await p.chromium.connect_over_cdp("http://localhost:9450")
        pg = next(pg for c in b.contexts for pg in c.pages if "192.168.2.100" in pg.url)
        sonuc = []
        async def degistir(route, req):
            d = json.loads(req.post_data); d["config"]["__properties__"]["spindown_wait_time"]["__value__"] = sn
            yeni = json.dumps(d); sonuc.append("gönderilen: " + yeni[:200])
            await route.continue_(post_data=yeni)
        await pg.route("**/powersave.PowersaveAdministration.set_config", degistir)
        pg.on("response", lambda r: sonuc.append(f"yanıt {r.status}") if "set_config" in r.url else None)
        pg.on("request", lambda r: sonuc.append("istek " + r.url.split("/")[-1]) if "/api/" in r.url else None)
        await pg.mouse.click(575, 251); await pg.wait_for_timeout(1500)
        print("açık seçenekler:", await pg.evaluate("[...document.querySelectorAll(\"*\")].filter(e=>e.offsetParent&&e.children.length===0&&/dakika/.test(e.innerText||\"\")).length"))
        xy = await pg.evaluate("(t)=>{const e=[...document.querySelectorAll('*')].filter(e=>e.offsetParent&&e.children.length===0&&e.innerText&&e.innerText.trim()===t).pop(); const r=e.getBoundingClientRect(); return [r.x+r.width/2,r.y+r.height/2];}", secenek)
        print("tık", xy); await pg.mouse.click(*xy); await pg.wait_for_timeout(6000)
        print("\n".join(sonuc))
asyncio.run(main())

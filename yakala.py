# Sayfayı yeniler, ilk /api isteğinin başlıklarını basar (değerler kısaltılır).
import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.connect_over_cdp("http://localhost:9450")
        pg = next(pg for c in b.contexts for pg in c.pages if "192.168.2.100" in pg.url)
        h = []
        async def kaydet(r):
            if "/api/" in r.url and not h: h.append((r.url, await r.all_headers()))
        pg.on("request", lambda r: asyncio.ensure_future(kaydet(r)))
        await pg.reload(); await pg.wait_for_timeout(6000)
        for url, hd in h:
            print(url)
            for k, v in hd.items(): print(f"  {k}: {v[:12]}{'…' if len(v)>12 else ''}")
asyncio.run(main())

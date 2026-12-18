# Güç sayfasını yeniler, sunucudan gelen get_config yanıtını basar.
import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.connect_over_cdp("http://localhost:9450")
        pg = next(pg for c in b.contexts for pg in c.pages if "192.168.2.100" in pg.url)
        out = []
        async def yanit(r):
            if "powersave" in r.url or "get_infos" in r.url: out.append(r.url.split("/")[-1] + " → " + (await r.text())[:900])
        pg.on("response", lambda r: asyncio.ensure_future(yanit(r)))
        await pg.reload(); await pg.wait_for_timeout(7000)
        print("\n".join(out))
asyncio.run(main())

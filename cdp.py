# NAS paneli: ayrı Chrome (9450) sekmesine bağlanır. Kullanım: cdp.py shot <png> | text | eval <js>
import sys, asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.connect_over_cdp("http://localhost:9450")
        pg = next(pg for c in b.contexts for pg in c.pages if "192.168.2.100" in pg.url)
        cmd = sys.argv[1]
        if cmd == "shot": await pg.screenshot(path=sys.argv[2])
        elif cmd == "text": print(pg.url); print(await pg.inner_text("body"))
        elif cmd == "eval": print(await pg.evaluate(sys.argv[2]))
        elif cmd == "click": await pg.click(sys.argv[2], timeout=8000); await pg.wait_for_timeout(2500)
        elif cmd == "mclick": await pg.mouse.click(float(sys.argv[2]), float(sys.argv[3])); await pg.wait_for_timeout(1500)
        elif cmd == "goto": await pg.goto(sys.argv[2]); await pg.wait_for_timeout(4000)
asyncio.run(main())

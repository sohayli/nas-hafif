"""Panel sayfasına kanca: b64_hmac_sha1'i sarar (imzalanan metin + imza kaydedilir, anahtar KAYDEDİLMEZ);
istenirse spindown_wait_time'ı hem gövdede hem imzalanan metinde değiştirir. Kullanım: kanca.py kur [saniye] | oku"""
import sys, asyncio, json
from playwright.async_api import async_playwright
KUR = r"""(sn)=>{
 const re=/("spindown_wait_time":\s*\{"__type__":\s*"Time",\s*"__value__":\s*)\d+/;
 window.__imza=window.__imza||[]; window.__sn=sn;
 if(!window.__orjHmac){ window.__orjHmac=window.b64_hmac_sha1;
  window.b64_hmac_sha1=function(k,m){ if(window.__sn) m=m.replace(re,'$1'+window.__sn);
    const s=window.__orjHmac(k,m); window.__imza.push({m:m,s:s}); return s; };
  const send=XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send=function(b){ if(window.__sn&&typeof b==='string') b=b.replace(re,'$1'+window.__sn); return send.call(this,b); }; }
 return typeof window.__orjHmac; }"""
async def main():
    async with async_playwright() as p:
        b = await p.chromium.connect_over_cdp("http://localhost:9450")
        pg = next(pg for c in b.contexts for pg in c.pages if "192.168.2.100" in pg.url)
        if sys.argv[1] == "kur":
            print(await pg.evaluate(KUR, int(sys.argv[2]) if len(sys.argv) > 2 else 0))
        else:
            print(json.dumps(await pg.evaluate("window.__imza||[]"), ensure_ascii=False))
asyncio.run(main())

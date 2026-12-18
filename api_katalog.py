"""NAS OS web panelinin derlenmiş JS dosyalarından API yöntem listesini çıkarır (girişsiz, yalnız statik dosya)."""
import re, sys, urllib.request, json, pathlib
IP = "192.168.2.100"; OUT = pathlib.Path(__file__).parent / "ui"
def al(yol):
    p = OUT / yol.strip("/").replace("/", "_")
    if not p.exists():
        with urllib.request.urlopen(f"http://{IP}/{yol.lstrip('/')}", timeout=20) as r: p.write_bytes(r.read())
    return p.read_text(errors="ignore")
nocache = al("dashboard.nocache.js")
hashler = sorted(set(re.findall(r"[0-9A-F]{32}", nocache)))
print("permütasyon:", len(hashler))
metin = ""
for h in hashler:
    for yol in (f"dashboard/{h}.cache.js", f"{h}.cache.js", f"dashboard/{h}.cache.html"):
        try:
            t = al(yol)
            if len(t) > 50000: metin = t; print("bundle:", yol, len(t)); break
        except Exception: pass
    if metin: break
if not metin: sys.exit("bundle bulunamadı")
moduller = sorted(set(re.findall(r"['\"]([a-z_0-9]+\.[A-Z][A-Za-z0-9]+)['\"]", metin)))
yontem = sorted(set(re.findall(r"['\"]([a-z][a-z_0-9]{2,40})['\"]", metin)))
print("modül.sınıf:", len(moduller))
json.dump({"moduller": moduller}, open(OUT / "katalog.json", "w"), indent=1, ensure_ascii=False)
for m in moduller: print(" ", m)
for k in ("HmacSHA1", "HMAC", "Date-Auth", "Authentication", "hmac", "sha1"):
    for mm in list(re.finditer(re.escape(k), metin))[:2]:
        print(f"--- {k} @{mm.start()}: …{metin[max(0,mm.start()-200):mm.start()+200]}…")

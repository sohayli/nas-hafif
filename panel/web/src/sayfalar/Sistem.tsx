import { useEffect, useRef, useState } from "react"
import { toast } from "sonner"
import { al, gonder, paketYukle, sure, tarih, type GucPlan, type GuncellemeDurum } from "@/api"
import type { SayfaProps } from "@/App"
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter,
  AlertDialogHeader, AlertDialogTitle,
} from "@/components/ui/alert-dialog"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Switch } from "@/components/ui/switch"
import { VarsayilanUyari } from "./GenelBakis"

export default function Sistem({ durum: d, yenile, git }: SayfaProps) {
  const [p1, setP1] = useState("")
  const [p2, setP2] = useState("")
  const [guc, setGuc] = useState<"yeniden" | "kapat" | null>(null)

  const parolaHata = !p1 ? "" : p1.length < 6 ? "En az 6 karakter" : !/^[\x21-\x7e]+$/.test(p1) ? "Boşluk ve Türkçe harf (ğ ş ı ö ü ç) kullanma" : p2 && p1 !== p2 ? "Parolalar aynı değil" : ""

  const parola = async (e: React.FormEvent) => {
    e.preventDefault()
    try { await gonder("/api/parola", { yeni: p1 }); toast.success("Parola değişti. Depo ve Time Machine de bu parolayla."); setP1(""); setP2("") }
    catch (e) { toast.error((e as Error).message) }
    yenile()
  }

  return (
    <div className="grid gap-4">
      {d.varsayilan && <VarsayilanUyari git={git} />}
      <Card>
        <CardHeader>
          <CardTitle className="text-base">Açılış</CardTitle>
          <CardDescription>{d.kalici ? "Her açılışta nas-hafif başlar. Kapatırsan sonraki açılış Seagate sistemi olur."
            : "Şu an tek seferlik: fişten çekip takınca Seagate sistemi açılır. Denemen bittiyse aç."}</CardDescription>
        </CardHeader>
        <CardContent className="flex items-center gap-3">
          <Switch id="kalici" checked={d.kalici} onCheckedChange={async (v) => {
            try { await gonder("/api/kalici", { acik: v }); toast.success(v ? "nas-hafif kalıcı" : "Sonraki açılış Seagate") } catch (e) { toast.error((e as Error).message) }
            yenile()
          }} />
          <Label htmlFor="kalici">nas-hafif kalıcı olsun</Label>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">Parola</CardTitle>
          <CardDescription>Panel, Depo ve Time Machine girişi için tek parola. Kullanıcı adı <b>{d.kullanici}</b>.</CardDescription>
        </CardHeader>
        <CardContent>
          <form onSubmit={parola} className="grid max-w-sm gap-3">
            <div className="space-y-2"><Label htmlFor="p1">Yeni parola</Label><Input id="p1" type="password" autoComplete="new-password" value={p1} onChange={(e) => setP1(e.target.value)} /></div>
            <div className="space-y-2"><Label htmlFor="p2">Tekrar</Label><Input id="p2" type="password" autoComplete="new-password" value={p2} onChange={(e) => setP2(e.target.value)} /></div>
            {parolaHata && <p className="text-sm text-destructive">{parolaHata}</p>}
            <Button type="submit" className="w-fit" disabled={!p1 || p1 !== p2 || !!parolaHata}>Parolayı değiştir</Button>
          </form>
        </CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle className="text-base">Güç</CardTitle><CardDescription>Kapatınca yeniden açmak için güç düğmesi ya da fişi çekip takmak gerekir.</CardDescription></CardHeader>
        <CardContent className="flex gap-2">
          <Button variant="outline" onClick={() => setGuc("yeniden")}>Yeniden başlat</Button>
          <Button variant="outline" className="text-destructive" onClick={() => setGuc("kapat")}>Kapat</Button>
        </CardContent>
      </Card>

      <ZamanliGuc kalici={d.kalici} />

      <Guncelleme />

      <Card>
        <CardHeader><CardTitle className="text-base">Bilgi</CardTitle></CardHeader>
        <CardContent className="grid gap-1 text-sm text-muted-foreground">
          <div>Sürüm <span className="text-foreground">{d.surum}</span> · çekirdek <span className="text-foreground">{d.cekirdek}</span></div>
          <div>Açık {sure(d.acik_sn)} · adres {(d.adres ?? []).join(", ") || "—"} · nas-hafif.local</div>
        </CardContent>
      </Card>

      <AlertDialog open={!!guc} onOpenChange={(a) => !a && setGuc(null)}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{guc === "yeniden" ? "NAS yeniden başlasın mı?" : "NAS kapansın mı?"}</AlertDialogTitle>
            <AlertDialogDescription>{guc === "yeniden" ? (d.kalici ? "Yaklaşık 1 dakika erişilemez." : "Kalıcı açılış kapalı: yeniden başlayınca Seagate sistemi açılır.") : "Açmak için güç düğmesi gerekir."}</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Vazgeç</AlertDialogCancel>
            <AlertDialogAction onClick={async () => { await gonder("/api/guc", { islem: guc }); toast(guc === "yeniden" ? "Yeniden başlıyor…" : "Kapanıyor…") }}>
              {guc === "yeniden" ? "Yeniden başlat" : "Kapat"}
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  )
}

// Zamanlanmış kapanma: cihaz tam kapanmaz (saat alarmı tam kapalı kartı açamıyor); disk durur, sabah kendiliğinden açılır.
function ZamanliGuc({ kalici }: { kalici: boolean }) {
  const [p, setP] = useState<GucPlan | null>(null)
  const [kapan, setKapan] = useState("01:00")
  const [uyan, setUyan] = useState("08:00")
  const yukle = (g: GucPlan) => { setP(g); setKapan(g.plan.kapan); setUyan(g.plan.uyan) }
  useEffect(() => { al<GucPlan>("/api/guc-plan").then(yukle).catch(() => {}) }, [])
  const kaydet = async (acik: boolean) => {
    try {
      yukle(await gonder<GucPlan>("/api/guc-plan", { acik, kapan, uyan, ofset: -new Date().getTimezoneOffset() }))
      toast.success(acik ? "Plan kaydedildi" : "Zamanlanmış kapanma kapalı")
    } catch (e) { toast.error((e as Error).message) }
  }
  const acik = !!p?.plan.acik
  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-base">Zamanlanmış kapanma</CardTitle>
        <CardDescription>Her gün kapanma saatinde Samba, TV ve panel durur, disk durur ve ses kesilir; açılma saatinde kendiliğinden açılır.
          Arada açmak için güç düğmesine bir kez bas. Fiş takılı kalmalı.</CardDescription>
      </CardHeader>
      <CardContent className="grid gap-4">
        <div className="flex flex-wrap items-end gap-3">
          <div className="space-y-2"><Label htmlFor="kapan">Kapanma</Label><Input id="kapan" type="time" className="w-32" value={kapan} onChange={(e) => setKapan(e.target.value)} /></div>
          <div className="space-y-2"><Label htmlFor="uyan">Açılma</Label><Input id="uyan" type="time" className="w-32" value={uyan} onChange={(e) => setUyan(e.target.value)} /></div>
          <Button onClick={() => kaydet(acik)} disabled={!p || kapan === uyan}>Kaydet</Button>
        </div>
        <div className="flex items-center gap-3">
          <Switch id="plan" checked={acik} disabled={!p || (!kalici && !acik)} onCheckedChange={kaydet} />
          <Label htmlFor="plan">Her gün uygula</Label>
        </div>
        {!kalici && <p className="text-sm text-muted-foreground">Önce yukarıdan nas-hafif'i kalıcı yap: yoksa sabah Seagate sistemi açılır.</p>}
        {acik && p && <p className="text-sm text-muted-foreground">Sıradaki kapanma {tarih(p.sonraki_kapan)}, açılma {tarih(p.sonraki_uyan)}.</p>}
      </CardContent>
    </Card>
  )
}

// Güncelleme: imzalı .nhp paketi yüklenir, NAS sınar, kurulur. Dosyalar ve ayarlar yerinde kalır.
function Guncelleme() {
  const [g, setG] = useState<GuncellemeDurum | null>(null)
  const [oran, setOran] = useState<number | null>(null)
  const [onay, setOnay] = useState(false)
  const [bekle, setBekle] = useState<number | null>(null) // kurulum başladığındaki panelin açılış saati
  const secici = useRef<HTMLInputElement>(null)
  const oku = () => al<GuncellemeDurum>("/api/guncelleme").then((y) => { setG(y); return y })
  useEffect(() => { oku().then((y) => y.asama && setBekle(y.basla)).catch(() => {}) }, [])

  useEffect(() => {
    if (bekle === null) return
    const z = setInterval(() => {
      oku().then((y) => {
        if (y.basla !== bekle) { toast.success("Güncelleme kuruldu"); setBekle(null); setTimeout(() => location.reload(), 1500) }
        else if (y.hata) { toast.error(y.hata); setBekle(null) }
      }).catch(() => {}) // yeniden başlarken cevap yok
    }, 3000)
    return () => clearInterval(z)
  }, [bekle])

  const sec = async (d?: File) => {
    if (!d) return
    setOran(0)
    try { await paketYukle(d, setOran) } catch (e) { toast.error((e as Error).message) }
    setOran(null)
    if (secici.current) secici.current.value = ""
    oku().catch(() => {})
  }
  const kur = async () => {
    try { await gonder("/api/guncelleme/kur"); setBekle(g!.basla) } catch (e) { toast.error((e as Error).message) }
  }
  const h = g?.hazir
  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-base">Güncelleme</CardTitle>
        <CardDescription>Güncelleme paketini (.nhp) seç. Dosyaların, parolan ve ayarların yerinde kalır.</CardDescription>
      </CardHeader>
      <CardContent className="grid gap-3">
        <input ref={secici} type="file" accept=".nhp" className="hidden" aria-label="Güncelleme paketi" onChange={(e) => sec(e.target.files?.[0])} />
        {bekle !== null ? (
          <p role="status" className="text-sm">Kuruluyor. Sayfa yaklaşık 10 saniyede kendiliğinden yenilenir.</p>
        ) : (
          <div className="flex flex-wrap items-center gap-3">
            <Button variant="outline" disabled={!g || oran !== null} onClick={() => secici.current?.click()}>
              {oran === null ? "Paket seç" : oran < 1 ? `Yükleniyor %${Math.round(oran * 100)}` : "Paket sınanıyor…"}
            </Button>
            {h && oran === null && <Button onClick={() => setOnay(true)}>Kur: {h.surum}</Button>}
          </div>
        )}
        {h && bekle === null && <p className="text-sm text-muted-foreground">NAS yeniden başlamaz, dosya paylaşımı sürer.</p>}
        {g?.hata && bekle === null && <p role="alert" className="text-sm text-destructive">{g.hata}</p>}
        {g?.panel && <p className="text-sm text-muted-foreground">Panel sürümü {g.panel}</p>}
      </CardContent>
      <AlertDialog open={onay} onOpenChange={setOnay}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{h?.surum} kurulsun mu?</AlertDialogTitle>
            <AlertDialogDescription>Panel birkaç saniye kapanır. Dosya paylaşımı sürer.</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Vazgeç</AlertDialogCancel>
            <AlertDialogAction onClick={kur}>Kur</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </Card>
  )
}

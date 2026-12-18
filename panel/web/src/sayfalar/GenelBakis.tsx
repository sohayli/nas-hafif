import { useEffect, useState } from "react"
import { AlertTriangle, Copy } from "lucide-react"
import { toast } from "sonner"
import { al, boyut, sure, type Ornek } from "@/api"
import type { SayfaProps } from "@/App"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Progress } from "@/components/ui/progress"

export function VarsayilanUyari({ git }: Pick<SayfaProps, "git">) {
  return (
    <div className="mb-6 flex items-start gap-3 rounded-lg border border-destructive/40 bg-destructive/5 p-4 text-sm">
      <AlertTriangle className="mt-0.5 size-4 shrink-0 text-destructive" />
      <div className="flex-1"><b>Varsayılan parola kullanılıyor.</b> Ağdaki herkes bilebilir.</div>
      <Button size="sm" variant="outline" onClick={() => git("sistem")}>Değiştir</Button>
    </div>
  )
}

function Kutu({ baslik, deger, alt, ton }: { baslik: string; deger: string; alt?: string; ton?: "ok" | "uyari" }) {
  return (
    <Card className="gap-1 py-5">
      <CardHeader className="px-5"><CardDescription>{baslik}</CardDescription></CardHeader>
      <CardContent className="px-5">
        <div className={`text-2xl font-semibold tracking-tight ${ton === "uyari" ? "text-destructive" : ""}`}>{deger}</div>
        {alt && <div className={`mt-1 text-xs ${ton === "ok" ? "text-ok" : "text-muted-foreground"}`}>{alt}</div>}
      </CardContent>
    </Card>
  )
}

function Cizgi({ veri, renk, min = 0 }: { veri: number[]; renk: string; min?: number }) {
  if (veri.length < 2) return <div className="h-16 text-xs text-muted-foreground">ölçüm birikiyor…</div>
  const ust = Math.max(...veri, min + 1), alt = Math.min(min, ...veri)
  const n = (v: number) => 60 - ((v - alt) / (ust - alt || 1)) * 56
  const yol = veri.map((v, i) => `${(i / (veri.length - 1)) * 300},${n(v).toFixed(1)}`).join(" ")
  return (
    <svg viewBox="0 0 300 64" preserveAspectRatio="none" className="h-16 w-full">
      <polyline points={`0,64 ${yol} 300,64`} fill={renk} fillOpacity={0.08} stroke="none" />
      <polyline points={yol} fill="none" stroke={renk} strokeWidth={1.5} vectorEffect="non-scaling-stroke" />
    </svg>
  )
}

function Canli() {
  const [l, setL] = useState<Ornek[]>([])
  useEffect(() => {
    const yukle = () => !document.hidden && al<Ornek[]>("/api/gecmis").then(setL).catch(() => {})
    yukle(); const t = setInterval(yukle, 10000); return () => clearInterval(t)
  }, [])
  const son = l[l.length - 1]
  const dk = l.length ? Math.round((l[l.length - 1].t - l[0].t) / 60) : 0
  return (
    <Card className="mt-4">
      <CardHeader>
        <CardTitle className="text-base">Son {dk || "—"} dakika</CardTitle>
        <CardDescription>10 saniyede bir ölçülür. Kısma yok; işlemci 100 °C / disk 60 °C'de son uyarı, 105 / 68 °C'de temiz kapanma (Seagate sınırı).</CardDescription>
      </CardHeader>
      <CardContent className="grid gap-6 sm:grid-cols-2">
        <div>
          <div className="mb-1 flex items-baseline justify-between text-sm"><span className="text-muted-foreground">İşlemci sıcaklığı</span>
            <span className="font-medium">{son ? `${son.c} °C · en yüksek ${Math.max(...l.map((o) => o.c))} °C` : "—"}</span></div>
          <Cizgi veri={l.map((o) => o.c)} renk="var(--destructive)" min={60} />
        </div>
        <div>
          <div className="mb-1 flex items-baseline justify-between text-sm"><span className="text-muted-foreground">Ağ (NAS'tan giden)</span>
            <span className="font-medium">{son ? `${son.tx.toFixed(1)} Mbit/sn` : "—"}</span></div>
          <Cizgi veri={l.map((o) => o.tx)} renk="var(--ok)" />
        </div>
      </CardContent>
    </Card>
  )
}

export function kopyala(metin: string) {
  navigator.clipboard?.writeText(metin).then(() => toast.success("Kopyalandı"), () => toast(metin))
}

export function Adres({ metin }: { metin: string }) {
  return (
    <span className="inline-flex items-center gap-1 rounded-md border bg-muted/50 py-0.5 pl-2 pr-0.5 font-mono text-xs">
      {metin}
      <Button variant="ghost" size="icon" className="size-6" onClick={() => kopyala(metin)} aria-label="Kopyala"><Copy className="size-3" /></Button>
    </span>
  )
}

export default function GenelBakis({ durum: d, git }: SayfaProps) {
  const uyuyor = d.disk === "standby"
  const dolu = d.toplam ? ((d.toplam - d.bos) / d.toplam) * 100 : 0
  const ad = location.hostname
  return (
    <>
      {d.varsayilan && <VarsayilanUyari git={git} />}
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
        <Kutu baslik="Disk" deger={uyuyor ? "Uyuyor" : "Çalışıyor"} alt={uyuyor ? "sessiz" : d.disk_isi ? `${d.disk_isi} °C` : undefined} ton={uyuyor ? "ok" : undefined} />
        <Kutu baslik="İşlemci" deger={`${d.islemci} °C`} alt={d.hiz === "tam" ? "tam hız" : `ısı koruması: ${d.hiz.replace("mbit", " Mbit")}`}
          ton={d.islemci >= 100 ? "uyari" : undefined} />
        <Kutu baslik="Ağ" deger={d.ag_tx >= 0.1 ? `${d.ag_tx.toFixed(1)} Mbit/sn` : "Boşta"} alt={`işlemci %${Math.round(d.cpu)} meşgul`} />
        <Kutu baslik="Bellek" deger={`${d.ram_mb} MB`} alt={`/ ${d.ram_toplam} MB · açık ${sure(d.acik_sn)}`} />
      </div>

      <Canli />

      <Card className="mt-4">
        <CardHeader>
          <CardTitle className="text-base">Depolama</CardTitle>
          <CardDescription>{d.veri ? `${boyut(d.toplam - d.bos)} dolu · ${boyut(d.bos)} boş` : "Veri diski bağlanamadı"}</CardDescription>
        </CardHeader>
        <CardContent><Progress value={dolu} /></CardContent>
      </Card>

      <Card className="mt-4">
        <CardHeader><CardTitle className="text-base">Bağlantılar</CardTitle></CardHeader>
        <CardContent className="space-y-3 text-sm">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-muted-foreground">Mac'te Depo (Finder → ⌘K)</span><Adres metin={`smb://${ad}/Depo`} />
          </div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-muted-foreground">TV akışı</span>
            <span className="flex items-center gap-2">
              {d.tv.acik ? <Badge variant="secondary">açık · {d.tv.klasor}</Badge> : <Badge variant="outline">kapalı</Badge>}
              <Button variant="link" size="sm" className="h-auto p-0" onClick={() => git("tv")}>Ayarla</Button>
            </span>
          </div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-muted-foreground">Ağ adresi</span>
            <span className="flex flex-wrap gap-1">{(d.adres ?? []).map((a) => <Adres key={a} metin={a} />)}<Adres metin="nas-hafif.local" /></span>
          </div>
        </CardContent>
      </Card>
    </>
  )
}

import { useEffect, useState } from "react"
import { toast } from "sonner"
import { al, gonder, type Oge } from "@/api"
import type { SayfaProps } from "@/App"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Switch } from "@/components/ui/switch"

export default function TV({ durum: d, yenile }: SayfaProps) {
  const [acik, setAcik] = useState(d.tv.acik)
  const [klasor, setKlasor] = useState(d.tv.klasor || "/Depo")
  const [secenekler, setSecenekler] = useState<string[]>([])

  useEffect(() => {
    al<Oge[]>("/api/dosya/liste?yol=/").then(async (kok) => {
      const l = ["/"]
      for (const k of kok.filter((o) => o.klasor)) {
        l.push("/" + k.ad)
        const alt = await al<Oge[]>(`/api/dosya/liste?yol=${encodeURIComponent("/" + k.ad)}`).catch(() => [])
        alt.filter((o) => o.klasor).forEach((o) => l.push(`/${k.ad}/${o.ad}`))
      }
      setSecenekler(l)
    }).catch(() => {})
  }, [])

  const kaydet = async () => {
    try { await gonder("/api/tv", { acik, klasor }); toast.success(acik ? "TV akışı açık" : "TV akışı kapalı") }
    catch (e) { toast.error((e as Error).message) }
    yenile()
  }

  return (
    <div className="grid gap-4">
      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2 text-base">TV'den izle
            {d.tv.acik ? <Badge variant="secondary">yayında</Badge> : <Badge variant="outline">kapalı</Badge>}</CardTitle>
          <CardDescription>Akıllı TV, NAS'ı medya sunucusu (DLNA) olarak görür. Dosyalar dönüştürülmeden akar; işlemci ısınmaz.</CardDescription>
        </CardHeader>
        <CardContent className="space-y-5">
          <div className="flex items-center gap-3"><Switch id="tv" checked={acik} onCheckedChange={setAcik} /><Label htmlFor="tv">Medya sunucusu açık</Label></div>
          <div className="space-y-2">
            <Label>TV'de görünecek klasör</Label>
            <Select value={klasor} onValueChange={setKlasor}>
              <SelectTrigger className="w-full sm:w-80"><SelectValue /></SelectTrigger>
              <SelectContent>{(secenekler.length ? secenekler : [klasor]).map((s) => <SelectItem key={s} value={s}>{s === "/" ? "Tüm disk" : s}</SelectItem>)}</SelectContent>
            </Select>
          </div>
          {d.tv.hata && <p className="text-sm text-destructive">{d.tv.hata}</p>}
          <Button onClick={kaydet}>Kaydet</Button>
        </CardContent>
      </Card>
      <Card>
        <CardHeader><CardTitle className="text-base">TV'de açmak</CardTitle></CardHeader>
        <CardContent className="space-y-3 text-sm">
          <ol className="list-decimal space-y-1.5 pl-5">
            <li>NAS ile TV aynı modeme bağlı olsun (NAS'ı Mac yerine modeme tak).</li>
            <li>TV'de <b>Kaynak</b> / <b>Medya</b> / <b>Ağ</b> menüsünü aç (Samsung: Bağlı Aygıtlar, LG: Medya Oynatıcı, Android TV: VLC ya da Kodi).</li>
            <li><b>nas-hafif</b> sunucusunu seç, klasörlerde gez, dosyaya bas.</li>
          </ol>
          <p className="text-muted-foreground">Oynatmayan dosya TV'nin desteklemediği biçimdedir (çoğu TV MP4/H.264 ve MKV oynatır). Android TV'de VLC, Depo paylaşımını (SMB) doğrudan da açar.</p>
        </CardContent>
      </Card>
    </div>
  )
}

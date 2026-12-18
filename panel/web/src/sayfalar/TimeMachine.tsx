import { useState } from "react"
import { toast } from "sonner"
import { gonder } from "@/api"
import type { SayfaProps } from "@/App"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Switch } from "@/components/ui/switch"
import { Adres } from "./GenelBakis"

export default function TimeMachine({ durum: d, yenile }: SayfaProps) {
  const [acik, setAcik] = useState(d.tm)
  const [kota, setKota] = useState(d.tm_kota || 1500)
  const ad = location.hostname

  const kaydet = async () => {
    try { await gonder("/api/tm", { acik, kota: Number(kota) }); toast.success("Kaydedildi") }
    catch (e) { toast.error((e as Error).message) }
    yenile()
  }

  return (
    <div className="grid gap-4">
      <Card>
        <CardHeader>
          <CardTitle className="text-base">Time Machine yedeği</CardTitle>
          <CardDescription>Mac'ler NAS'a kendiliğinden yedek alır. Açıkken Mac'in Time Machine ayarında disk olarak görünür.</CardDescription>
        </CardHeader>
        <CardContent className="space-y-5">
          <div className="flex items-center gap-3"><Switch id="tm" checked={acik} onCheckedChange={setAcik} /><Label htmlFor="tm">Time Machine paylaşımı açık</Label></div>
          <div className="space-y-2">
            <Label htmlFor="kota">Yedek için en çok</Label>
            <div className="flex items-center gap-2"><Input id="kota" type="number" min={50} step={50} className="w-32" value={kota} onChange={(e) => setKota(Number(e.target.value))} /><span className="text-sm text-muted-foreground">GB</span></div>
          </div>
          <Button onClick={kaydet}>Kaydet</Button>
          <p className="text-xs text-muted-foreground">Kapatınca paylaşım gizlenir; eski yedekler silinmez.</p>
        </CardContent>
      </Card>
      <Card>
        <CardHeader><CardTitle className="text-base">Mac'te kurulum (bir kez)</CardTitle></CardHeader>
        <CardContent className="space-y-3 text-sm">
          <ol className="list-decimal space-y-1.5 pl-5">
            <li>Sistem Ayarları → Genel → Time Machine → <b>Yedekleme Diski Ekle</b> → <b>TimeMachine (nas-hafif)</b>.</li>
            <li>Kullanıcı <code className="rounded bg-muted px-1">{d.kullanici}</code>, parola panel parolası.</li>
          </ol>
          <p className="text-muted-foreground">Listede yoksa Finder → ⌘K → <Adres metin={`smb://${ad}/TimeMachine`} /> ile bağlan, sonra tekrar bak.</p>
        </CardContent>
      </Card>
    </div>
  )
}

import { useCallback, useEffect, useState } from "react"
import { toast } from "sonner"
import { al, gonder, tarih } from "@/api"
import type { SayfaProps } from "@/App"
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter,
  AlertDialogHeader, AlertDialogTitle,
} from "@/components/ui/alert-dialog"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Progress } from "@/components/ui/progress"

type Foto = {
  calisiyor: boolean; telefon: string; log: string[]
  durum: { asama?: string; sil?: string; toplam?: string; mesaj?: string; zaman?: string }
}

const ASAMA: Record<string, string> = {
  bagla: "Telefona bağlanıyor", liste: "Dosyalar listeleniyor", aktar: "Aktarılıyor",
  dogrula: "Doğrulanıyor", sil: "Telefondan siliniyor", bitti: "Son aktarma", hata: "Son aktarma başarısız",
}

export default function Fotograflar({ durum: d }: SayfaProps) {
  const [f, setF] = useState<Foto | null>(null)
  const [onay, setOnay] = useState(false)

  const oku = useCallback(() => al<Foto>("/api/foto").then(setF).catch(() => {}), [])
  useEffect(() => { oku(); const t = setInterval(() => !document.hidden && oku(), 3000); return () => clearInterval(t) }, [oku])

  const baslat = async (sil: boolean) => {
    try { await gonder("/api/foto", { sil }); toast.success(sil ? "Aktarma başladı; doğrulananlar telefondan silinecek" : "Aktarma başladı") }
    catch (e) { toast.error((e as Error).message) }
    oku()
  }

  if (!f) return <p className="text-sm text-muted-foreground">Yükleniyor…</p>
  const a = f.durum.asama ?? ""
  const [n, t] = (f.durum.mesaj ?? "").split(" / ").map(Number)
  const oran = f.calisiyor && t > 0 ? Math.min(100, (n / t) * 100) : undefined
  const hazir = !f.calisiyor && !!f.telefon && d.veri

  return (
    <div className="grid gap-4">
      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2 text-base">
            Telefondan aktar
            {f.calisiyor ? <Badge variant="secondary">Çalışıyor</Badge>
              : f.telefon ? <Badge className="bg-emerald-600 text-white">{f.telefon} bağlı</Badge>
              : <Badge variant="outline">Telefon takılı değil</Badge>}
          </CardTitle>
          <CardDescription>Fotoğraf ve videolar <code className="rounded bg-muted px-1">Depo/Fotograflar/YIL/YIL-AY</code> klasörlerine, çekim tarihine göre girer. NAS'ta zaten olanlar atlanır.</CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          {f.calisiyor && (
            <div className="space-y-2">
              <div className="flex justify-between text-sm"><span>{ASAMA[a] ?? a}</span><span className="tabular-nums text-muted-foreground">{f.durum.mesaj}</span></div>
              <Progress value={oran ?? (a === "liste" || a === "bagla" ? 5 : 50)} />
            </div>
          )}
          <div className="flex flex-wrap gap-2">
            <Button disabled={!hazir} onClick={() => baslat(false)}>Aktar</Button>
            <Button variant="outline" disabled={!hazir} className="text-destructive" onClick={() => setOnay(true)}>Aktar ve telefondan sil</Button>
          </div>
          {!d.veri && <p className="text-sm text-destructive">Veri diski bağlı değil.</p>}
          {!f.calisiyor && a && (
            <div className={`rounded-md border p-3 text-sm ${a === "hata" ? "border-destructive/40 text-destructive" : ""}`}>
              <div className="font-medium">{ASAMA[a] ?? a}{f.durum.zaman && <span className="ml-2 font-normal text-muted-foreground">{tarih(Number(f.durum.zaman))}</span>}</div>
              <div>{f.durum.mesaj}</div>
            </div>
          )}
        </CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle className="text-base">Nasıl</CardTitle></CardHeader>
        <CardContent className="space-y-3 text-sm">
          <ol className="list-decimal space-y-1.5 pl-5">
            <li>Telefonu kabloyla NAS'ın arkasındaki USB girişine tak.</li>
            <li>iPhone: kilidi aç, "Bu bilgisayara güvenilsin mi?" sorusuna <b>Güven</b> de. Aktarma bitene dek kilidi açık tut.</li>
            <li><b>Aktar</b>'a bas. Telefonda hiçbir şey silinmez; önce böyle bir kez dene.</li>
            <li>Yer açmak için <b>Aktar ve telefondan sil</b>: yalnız NAS'taki kopyası bayt bayt aynı olan dosyalar silinir.</li>
          </ol>
          <p className="text-muted-foreground">Asıl HEIC/MOV dosyaları için iPhone'da Ayarlar → Fotoğraflar → "Mac'e veya PC'ye aktar" → <b>Orijinalleri Koru</b>. Android telefonda USB bildiriminden "Dosya aktarımı" ya da "PTP" seç.</p>
        </CardContent>
      </Card>

      <AlertDialog open={onay} onOpenChange={setOnay}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>Aktarılanlar telefondan silinsin mi?</AlertDialogTitle>
            <AlertDialogDescription>
              Yalnız NAS'a aynı boyutta kopyalandığı doğrulanan dosyalar silinir. iCloud Fotoğrafları açıksa silinenler iCloud'dan ve
              diğer Apple aygıtlarından da gider.
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Vazgeç</AlertDialogCancel>
            <AlertDialogAction className="bg-destructive text-white hover:bg-destructive/90" onClick={() => baslat(true)}>Aktar ve sil</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  )
}

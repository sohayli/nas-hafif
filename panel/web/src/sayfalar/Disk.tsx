import { useState } from "react"
import { toast } from "sonner"
import { gonder } from "@/api"
import type { SayfaProps } from "@/App"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"

const SURELER = [["5", "5 dakika"], ["10", "10 dakika"], ["20", "20 dakika"], ["30", "30 dakika"], ["60", "1 saat"], ["0", "Hiç uyumasın"]]
const ESIKLER = [[100, 60, "30 MB/sn (son uyarı)", "240mbit"], [105, 68, "90 sn sürerse temiz kapanma", "kapanma"]] as const

export default function Disk({ durum: d, yenile }: SayfaProps) {
  const [uyku, setUyku] = useState(String(d.uyku_dk))
  const kaydet = async () => {
    try { await gonder("/api/uyku", { dk: Number(uyku) }); toast.success("Kaydedildi") } catch (e) { toast.error((e as Error).message) }
    yenile()
  }
  return (
    <div className="grid gap-4">
      <Card>
        <CardHeader>
          <CardTitle className="text-base">Disk uykusu</CardTitle>
          <CardDescription>Boşta kalınca disk durur: ses ve ısı biter. İlk erişimde ~8 saniyede uyanır. Şu an: <b>{d.disk === "standby" ? "uyuyor" : "çalışıyor"}</b>.</CardDescription>
        </CardHeader>
        <CardContent className="flex flex-wrap items-center gap-3">
          <span className="text-sm">Boşta</span>
          <Select value={uyku} onValueChange={setUyku}>
            <SelectTrigger className="w-40"><SelectValue /></SelectTrigger>
            <SelectContent>{SURELER.map(([v, ad]) => <SelectItem key={v} value={v}>{ad}</SelectItem>)}</SelectContent>
          </Select>
          <span className="text-sm">sonra uyusun</span>
          <Button onClick={kaydet}>Kaydet</Button>
        </CardContent>
      </Card>
      <Card>
        <CardHeader>
          <CardTitle className="text-base">Isı koruması</CardTitle>
          <CardDescription>Cihaz ısınınca kapanmaz, ağ hızını düşürür. Seagate bu cihazı işlemci 105 °C ya da disk 68 °C'de kapatıyordu; disk üreticisinin sınırı 60 °C. Şu an işlemci {d.islemci} °C{d.disk_isi ? `, disk ${d.disk_isi} °C` : ""}.</CardDescription>
        </CardHeader>
        <CardContent>
          <Table>
            <TableHeader><TableRow><TableHead>İşlemci</TableHead><TableHead>Disk</TableHead><TableHead>Ağ hızı</TableHead></TableRow></TableHeader>
            <TableBody>
              <TableRow data-state={d.hiz === "tam" ? "selected" : undefined}><TableCell>100 °C altı</TableCell><TableCell>60 °C altı</TableCell><TableCell>Tam hız</TableCell></TableRow>
              {ESIKLER.map(([c, dk, hiz, kod]) => (
                <TableRow key={c} data-state={d.hiz === kod ? "selected" : undefined}><TableCell>{c} °C</TableCell><TableCell>{dk} °C</TableCell><TableCell>{hiz}</TableCell></TableRow>
              ))}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </div>
  )
}

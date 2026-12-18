import { useState } from "react"
import { gonder } from "@/api"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"

export default function Giris({ tamam }: { tamam: () => Promise<void> }) {
  const [parola, setParola] = useState("")
  const [hata, setHata] = useState("")
  const [bekle, setBekle] = useState(false)

  const gir = async (e: React.FormEvent) => {
    e.preventDefault()
    setBekle(true); setHata("")
    try {
      await gonder("/api/giris", { parola })
      await tamam()
    } catch {
      setHata("Parola yanlış.")
    } finally {
      setBekle(false)
    }
  }

  return (
    <div className="grid min-h-dvh place-items-center bg-muted/40 p-4">
      <Card className="w-full max-w-sm">
        <CardHeader>
          <CardTitle className="text-xl">nas-hafif</CardTitle>
          <CardDescription>Panele girmek için parolanı yaz.</CardDescription>
        </CardHeader>
        <CardContent>
          <form onSubmit={gir} className="space-y-4">
            <div className="space-y-2">
              <Label htmlFor="parola">Parola</Label>
              <Input id="parola" type="password" autoFocus autoComplete="current-password"
                value={parola} onChange={(e) => setParola(e.target.value)} />
              {hata && <p className="text-sm text-destructive">{hata}</p>}
            </div>
            <Button type="submit" className="w-full" disabled={bekle || !parola}>{bekle ? "Kontrol ediliyor…" : "Giriş"}</Button>
          </form>
        </CardContent>
      </Card>
    </div>
  )
}

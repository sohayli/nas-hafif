import { useCallback, useEffect, useState } from "react"
import { FolderOpen, HardDrive, History, Images, LayoutDashboard, LogOut, Menu, Settings, Tv } from "lucide-react"
import { al, GirisGerekli, gonder, type Durum } from "@/api"
import { Button } from "@/components/ui/button"
import { cn } from "@/lib/utils"
import Giris from "@/sayfalar/Giris"
import GenelBakis from "@/sayfalar/GenelBakis"
import Dosyalar from "@/sayfalar/Dosyalar"
import TV from "@/sayfalar/TV"
import Fotograflar from "@/sayfalar/Fotograflar"
import TimeMachine from "@/sayfalar/TimeMachine"
import Disk from "@/sayfalar/Disk"
import Sistem from "@/sayfalar/Sistem"

const SAYFALAR = [
  { id: "genel", ad: "Genel bakış", ikon: LayoutDashboard },
  { id: "dosyalar", ad: "Dosyalar", ikon: FolderOpen },
  { id: "foto", ad: "Fotoğraflar", ikon: Images },
  { id: "tv", ad: "TV akışı", ikon: Tv },
  { id: "tm", ad: "Time Machine", ikon: History },
  { id: "disk", ad: "Disk ve ısı", ikon: HardDrive },
  { id: "sistem", ad: "Sistem", ikon: Settings },
] as const
export type SayfaId = (typeof SAYFALAR)[number]["id"]

export default function App() {
  const [durum, setDurum] = useState<Durum | null>(null)
  const [giris, setGiris] = useState(false)
  const [baglanti, setBaglanti] = useState(true)
  const [sayfa, setSayfa] = useState<SayfaId>(() => (location.hash.slice(1) as SayfaId) || "genel")
  const [menu, setMenu] = useState(false)

  const yenile = useCallback(async () => {
    try {
      setDurum(await al<Durum>("/api/durum"))
      setGiris(false)
      setBaglanti(true)
    } catch (e) {
      if (e instanceof GirisGerekli) setGiris(true)
      else setBaglanti(false)
    }
  }, [])

  useEffect(() => {
    yenile()
    const t = setInterval(() => !document.hidden && yenile(), 10000)
    return () => clearInterval(t)
  }, [yenile])

  const git = (id: SayfaId) => { setSayfa(id); location.hash = id; setMenu(false) }

  if (giris) return <Giris tamam={yenile} />
  if (!durum) return <div className="grid h-dvh place-items-center text-sm text-muted-foreground">{baglanti ? "Yükleniyor…" : "NAS'a ulaşılamıyor"}</div>

  const Aktif = { genel: GenelBakis, dosyalar: Dosyalar, foto: Fotograflar, tv: TV, tm: TimeMachine, disk: Disk, sistem: Sistem }[sayfa]

  return (
    <div className="flex min-h-dvh">
      <aside className={cn("fixed inset-y-0 left-0 z-40 w-60 border-r bg-card px-3 py-5 transition-transform md:static md:translate-x-0",
        menu ? "translate-x-0" : "-translate-x-full")}>
        <div className="mb-6 px-3">
          <div className="text-[15px] font-semibold tracking-tight">nas-hafif</div>
          <div className="text-xs text-muted-foreground">{durum.surum || "geliştirme"}</div>
        </div>
        <nav className="space-y-0.5">
          {SAYFALAR.map(({ id, ad, ikon: Ikon }) => (
            <button key={id} onClick={() => git(id)}
              className={cn("flex w-full items-center gap-3 rounded-md px-3 py-2 text-sm transition-colors",
                sayfa === id ? "bg-secondary font-medium text-foreground" : "text-muted-foreground hover:bg-secondary/60 hover:text-foreground")}>
              <Ikon className="size-4" />{ad}
            </button>
          ))}
        </nav>
        <div className="absolute inset-x-3 bottom-5">
          <Button variant="ghost" size="sm" className="w-full justify-start gap-3 text-muted-foreground"
            onClick={() => gonder("/api/cikis").finally(() => setGiris(true))}>
            <LogOut className="size-4" />Çıkış
          </Button>
        </div>
      </aside>
      {menu && <div className="fixed inset-0 z-30 bg-black/30 md:hidden" onClick={() => setMenu(false)} />}
      <main className="min-w-0 flex-1">
        <header className="flex h-14 items-center gap-3 border-b px-4 md:px-8">
          <Button variant="ghost" size="icon" className="md:hidden" onClick={() => setMenu(true)} aria-label="Menü"><Menu /></Button>
          <h1 className="text-sm font-medium">{SAYFALAR.find((s) => s.id === sayfa)?.ad}</h1>
          <span className="ml-auto flex items-center gap-3 text-xs text-muted-foreground">
            {!baglanti && <span className="text-destructive">Bağlantı koptu, yeniden deneniyor</span>}
            <Saat nas={durum.saat} yenile={yenile} />
          </span>
        </header>
        <div className="mx-auto max-w-5xl p-4 md:p-8">
          <Aktif durum={durum} yenile={yenile} git={git} />
        </div>
      </main>
    </div>
  )
}

// NAS saati: tarayıcıdan 2 dk'dan fazla sapınca "Eşitle" (doğrudan kabloda NAS internete çıkamaz)
function Saat({ nas, yenile }: { nas: number; yenile: () => Promise<void> }) {
  const [simdi, setSimdi] = useState(Date.now())
  const [alindi] = useState(() => ({ nas, tarayici: Date.now() }))
  useEffect(() => { const t = setInterval(() => setSimdi(Date.now()), 1000); return () => clearInterval(t) }, [])
  const fark = Math.round((nas * 1000 - Date.now()) / 60000)
  const nasSimdi = alindi.nas * 1000 + (simdi - alindi.tarayici)
  return (
    <span className="flex items-center gap-2 tabular-nums">
      {Math.abs(fark) >= 2 && <Button variant="outline" size="sm" className="h-6 px-2 text-xs text-destructive"
        onClick={() => gonder("/api/saat", { unix: Math.floor(Date.now() / 1000) }).then(() => location.reload())}>
        NAS saati {Math.abs(fark)} dk {fark > 0 ? "ileri" : "geri"} · Eşitle</Button>}
      <span title="NAS saati">{new Date(nasSimdi).toLocaleString("tr-TR", { weekday: "short", hour: "2-digit", minute: "2-digit", second: "2-digit" })}</span>
    </span>
  )
}

export type SayfaProps = { durum: Durum; yenile: () => Promise<void>; git: (id: SayfaId) => void }

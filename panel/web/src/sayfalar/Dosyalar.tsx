import { useCallback, useEffect, useRef, useState } from "react"
import {
  ArrowLeft, Download, File, FileImage, FileText, FileVideo, Folder, FolderPlus, Music, MoreHorizontal, Pencil,
  RotateCcw, Trash2, Upload,
} from "lucide-react"
import { toast } from "sonner"
import { al, boyut, gonder, q, tarih, yukle, type CopOge, type Oge } from "@/api"
import type { SayfaProps } from "@/App"
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter,
  AlertDialogHeader, AlertDialogTitle,
} from "@/components/ui/alert-dialog"
import {
  Breadcrumb, BreadcrumbItem, BreadcrumbLink, BreadcrumbList, BreadcrumbPage, BreadcrumbSeparator,
} from "@/components/ui/breadcrumb"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import {
  DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu"
import { Input } from "@/components/ui/input"
import { Progress } from "@/components/ui/progress"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"

const uzanti = (ad: string) => ad.split(".").pop()?.toLowerCase() ?? ""
const RESIM = ["jpg", "jpeg", "png", "gif", "webp", "heic", "avif"]
const VIDEO = ["mp4", "m4v", "mov", "webm", "mkv"]
const SES = ["mp3", "m4a", "aac", "wav", "flac", "ogg"]
const METIN = ["txt", "md", "log", "json", "csv", "pdf"]

function Ikon({ o }: { o: Oge }) {
  const u = uzanti(o.ad)
  const s = "size-4 shrink-0"
  if (o.klasor) return <Folder className={`${s} text-sky-600 dark:text-sky-400`} />
  if (RESIM.includes(u)) return <FileImage className={`${s} text-muted-foreground`} />
  if (VIDEO.includes(u)) return <FileVideo className={`${s} text-muted-foreground`} />
  if (SES.includes(u)) return <Music className={`${s} text-muted-foreground`} />
  if (METIN.includes(u)) return <FileText className={`${s} text-muted-foreground`} />
  return <File className={`${s} text-muted-foreground`} />
}

const birlestir = (klasor: string, ad: string) => (klasor === "/" ? "" : klasor) + "/" + ad

export default function Dosyalar(_: SayfaProps) {
  const [yol, setYol] = useState("/")
  const [liste, setListe] = useState<Oge[] | null>(null)
  const [secili, setSecili] = useState<Set<string>>(new Set())
  const [ilerleme, setIlerleme] = useState<number | null>(null)
  const [surukle, setSurukle] = useState(false)
  const [yeniKlasor, setYeniKlasor] = useState<string | null>(null)
  const [yenidenAd, setYenidenAd] = useState<{ oge: Oge; ad: string } | null>(null)
  const [silinecek, setSilinecek] = useState<string[] | null>(null)
  const [onizle, setOnizle] = useState<Oge | null>(null)
  const [cop, setCop] = useState<CopOge[] | null>(null)
  const [bosalt, setBosalt] = useState(false)
  const dosyaInput = useRef<HTMLInputElement>(null)

  const yukleListe = useCallback(async (y = yol) => {
    try { setListe(await al<Oge[]>(`/api/dosya/liste?yol=${q(y)}`)); setSecili(new Set()) }
    catch (e) { toast.error(String((e as Error).message)) }
  }, [yol])
  useEffect(() => { yukleListe(yol) }, [yol, yukleListe])

  const copAc = async () => setCop(await al<CopOge[]>("/api/cop"))

  const islem = async (f: () => Promise<unknown>, basari: string) => {
    try { await f(); toast.success(basari) } catch (e) { toast.error((e as Error).message) }
    yukleListe()
  }

  const dosyalariYukle = async (dosyalar: File[]) => {
    if (!dosyalar.length) return
    setIlerleme(0)
    try {
      await yukle(yol, dosyalar, setIlerleme)
      toast.success(`${dosyalar.length} dosya yüklendi`)
    } catch (e) { toast.error("Yükleme: " + (e as Error).message) }
    setIlerleme(null)
    yukleListe()
  }

  const ac = (o: Oge) => {
    if (o.klasor) return setYol(birlestir(yol, o.ad))
    const u = uzanti(o.ad)
    if ([...RESIM, ...VIDEO, ...SES, ...METIN].includes(u)) setOnizle(o)
    else location.href = `/api/dosya/indir?yol=${q(birlestir(yol, o.ad))}`
  }

  const parcalar = yol.split("/").filter(Boolean)
  const tumSecili = !!liste?.length && secili.size === liste.length

  if (cop) return (
    <Card className="p-0">
      <div className="flex items-center gap-2 border-b p-3">
        <Button variant="ghost" size="sm" onClick={() => { setCop(null); yukleListe() }}><ArrowLeft />Dosyalar</Button>
        <span className="text-sm font-medium">Çöp kutusu</span>
        <Button variant="outline" size="sm" className="ml-auto text-destructive" disabled={!cop.length} onClick={() => setBosalt(true)}>
          <Trash2 />Çöpü boşalt
        </Button>
      </div>
      {cop.length ? (
        <Table>
          <TableHeader><TableRow><TableHead>Eski yeri</TableHead><TableHead className="w-28">Boyut</TableHead><TableHead className="w-44">Silindi</TableHead><TableHead className="w-28" /></TableRow></TableHeader>
          <TableBody>{cop.map((c) => (
            <TableRow key={c.kimlik}>
              <TableCell className="font-mono text-xs">{c.yol}</TableCell>
              <TableCell className="text-muted-foreground">{c.klasor ? "klasör" : boyut(c.boyut)}</TableCell>
              <TableCell className="text-muted-foreground">{tarih(c.zaman)}</TableCell>
              <TableCell><Button size="sm" variant="ghost" onClick={async () => {
                try { await gonder("/api/cop/geri", { kimlik: c.kimlik }); toast.success("Geri alındı: " + c.yol) } catch (e) { toast.error((e as Error).message) }
                copAc()
              }}><RotateCcw />Geri al</Button></TableCell>
            </TableRow>))}
          </TableBody>
        </Table>
      ) : <p className="p-10 text-center text-sm text-muted-foreground">Çöp boş.</p>}
      <AlertDialog open={bosalt} onOpenChange={setBosalt}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>Çöp kalıcı olarak silinsin mi?</AlertDialogTitle>
            <AlertDialogDescription>{cop.length} öğe diskten silinir. Bu geri alınamaz.</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Vazgeç</AlertDialogCancel>
            <AlertDialogAction className="bg-destructive text-white hover:bg-destructive/90"
              onClick={async () => { await gonder("/api/cop/bosalt"); toast.success("Çöp boşaltıldı"); copAc() }}>Kalıcı sil</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </Card>
  )

  return (
    <Card className={`relative gap-0 p-0 ${surukle ? "ring-2 ring-ring" : ""}`}
      onDragOver={(e) => { e.preventDefault(); setSurukle(true) }} onDragLeave={() => setSurukle(false)}
      onDrop={(e) => { e.preventDefault(); setSurukle(false); dosyalariYukle([...e.dataTransfer.files]) }}>
      <div className="flex flex-wrap items-center gap-2 border-b p-3">
        <Breadcrumb className="min-w-0 flex-1">
          <BreadcrumbList>
            <BreadcrumbItem>{parcalar.length ? <BreadcrumbLink className="cursor-pointer" onClick={() => setYol("/")}>Disk</BreadcrumbLink> : <BreadcrumbPage>Disk</BreadcrumbPage>}</BreadcrumbItem>
            {parcalar.map((p, i) => (
              <span key={i} className="contents">
                <BreadcrumbSeparator />
                <BreadcrumbItem>{i === parcalar.length - 1 ? <BreadcrumbPage>{p}</BreadcrumbPage> :
                  <BreadcrumbLink className="cursor-pointer" onClick={() => setYol("/" + parcalar.slice(0, i + 1).join("/"))}>{p}</BreadcrumbLink>}</BreadcrumbItem>
              </span>
            ))}
          </BreadcrumbList>
        </Breadcrumb>
        {secili.size > 0 && <Button variant="outline" size="sm" className="text-destructive" onClick={() => setSilinecek([...secili])}><Trash2 />{secili.size} öğeyi sil</Button>}
        <Button variant="outline" size="sm" onClick={() => setYeniKlasor("")}><FolderPlus />Yeni klasör</Button>
        <Button size="sm" onClick={() => dosyaInput.current?.click()} disabled={ilerleme !== null}><Upload />Yükle</Button>
        <Button variant="ghost" size="icon" className="size-8" onClick={copAc} aria-label="Çöp kutusu" title="Çöp kutusu"><Trash2 /></Button>
        <input ref={dosyaInput} type="file" multiple hidden onChange={(e) => { dosyalariYukle([...(e.target.files ?? [])]); e.target.value = "" }} />
      </div>
      {ilerleme !== null && (
        <div className="flex items-center gap-3 border-b px-4 py-2 text-xs text-muted-foreground">
          Yükleniyor <Progress value={ilerleme * 100} className="h-1.5" /> %{Math.round(ilerleme * 100)}
        </div>
      )}
      <Table>
        <TableHeader>
          <TableRow>
            <TableHead className="w-10 pl-4"><Checkbox checked={tumSecili} onCheckedChange={(v) => setSecili(v ? new Set(liste?.map((o) => o.ad)) : new Set())} aria-label="Hepsini seç" /></TableHead>
            <TableHead>Ad</TableHead>
            <TableHead className="hidden w-28 sm:table-cell">Boyut</TableHead>
            <TableHead className="hidden w-48 md:table-cell">Değişim</TableHead>
            <TableHead className="w-12" />
          </TableRow>
        </TableHeader>
        <TableBody>
          {liste?.map((o) => {
            const tam = birlestir(yol, o.ad)
            return (
              <TableRow key={o.ad} data-state={secili.has(o.ad) ? "selected" : undefined} className="cursor-default" onDoubleClick={() => ac(o)}>
                <TableCell className="pl-4"><Checkbox checked={secili.has(o.ad)} aria-label={o.ad} onCheckedChange={(v) => {
                  const s = new Set(secili); if (v) s.add(o.ad); else s.delete(o.ad); setSecili(s)
                }} /></TableCell>
                <TableCell>
                  <button className="flex max-w-full items-center gap-2 truncate text-left hover:underline" onClick={() => ac(o)}>
                    <Ikon o={o} /><span className="truncate">{o.ad}</span>
                  </button>
                </TableCell>
                <TableCell className="hidden text-muted-foreground sm:table-cell">{o.klasor ? "—" : boyut(o.boyut)}</TableCell>
                <TableCell className="hidden text-muted-foreground md:table-cell">{tarih(o.degisim)}</TableCell>
                <TableCell>
                  <DropdownMenu>
                    <DropdownMenuTrigger asChild><Button variant="ghost" size="icon" className="size-8" aria-label="İşlemler"><MoreHorizontal /></Button></DropdownMenuTrigger>
                    <DropdownMenuContent align="end">
                      {!o.klasor && <DropdownMenuItem asChild><a href={`/api/dosya/indir?yol=${q(tam)}`}><Download />İndir</a></DropdownMenuItem>}
                      <DropdownMenuItem onClick={() => setYenidenAd({ oge: o, ad: o.ad })}><Pencil />Yeniden adlandır</DropdownMenuItem>
                      <DropdownMenuSeparator />
                      <DropdownMenuItem variant="destructive" onClick={() => setSilinecek([o.ad])}><Trash2 />Sil</DropdownMenuItem>
                    </DropdownMenuContent>
                  </DropdownMenu>
                </TableCell>
              </TableRow>
            )
          })}
        </TableBody>
      </Table>
      {liste && !liste.length && <p className="p-10 text-center text-sm text-muted-foreground">Klasör boş. Dosyaları buraya sürükle ya da <b>Yükle</b>.</p>}

      <Dialog open={yeniKlasor !== null} onOpenChange={(a) => !a && setYeniKlasor(null)}>
        <DialogContent>
          <DialogHeader><DialogTitle>Yeni klasör</DialogTitle></DialogHeader>
          <form onSubmit={(e) => { e.preventDefault(); const ad = yeniKlasor!; setYeniKlasor(null); islem(() => gonder("/api/dosya/klasor", { yol, ad }), "Klasör oluşturuldu") }}>
            <Input autoFocus value={yeniKlasor ?? ""} onChange={(e) => setYeniKlasor(e.target.value)} placeholder="Klasör adı" />
            <DialogFooter className="mt-4"><Button type="submit" disabled={!yeniKlasor?.trim()}>Oluştur</Button></DialogFooter>
          </form>
        </DialogContent>
      </Dialog>

      <Dialog open={!!yenidenAd} onOpenChange={(a) => !a && setYenidenAd(null)}>
        <DialogContent>
          <DialogHeader><DialogTitle>Yeniden adlandır</DialogTitle></DialogHeader>
          <form onSubmit={(e) => {
            e.preventDefault(); const y = yenidenAd!; setYenidenAd(null)
            islem(() => gonder("/api/dosya/ad", { yol: birlestir(yol, y.oge.ad), yeni: y.ad }), "Ad değişti")
          }}>
            <Input autoFocus value={yenidenAd?.ad ?? ""} onChange={(e) => setYenidenAd((y) => y && { ...y, ad: e.target.value })} />
            <DialogFooter className="mt-4"><Button type="submit" disabled={!yenidenAd?.ad.trim()}>Kaydet</Button></DialogFooter>
          </form>
        </DialogContent>
      </Dialog>

      <AlertDialog open={!!silinecek} onOpenChange={(a) => !a && setSilinecek(null)}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{silinecek?.length === 1 ? `"${silinecek[0]}" silinsin mi?` : `${silinecek?.length} öğe silinsin mi?`}</AlertDialogTitle>
            <AlertDialogDescription>Çöp kutusuna taşınır; oradan geri alabilirsin.</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Vazgeç</AlertDialogCancel>
            <AlertDialogAction onClick={() => { const s = silinecek!; islem(() => gonder("/api/dosya/sil", { yollar: s.map((a) => birlestir(yol, a)) }), "Çöpe taşındı") }}>Çöpe taşı</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>

      <Dialog open={!!onizle} onOpenChange={(a) => !a && setOnizle(null)}>
        <DialogContent className="sm:max-w-4xl">
          <DialogHeader><DialogTitle className="truncate pr-8">{onizle?.ad}</DialogTitle></DialogHeader>
          {onizle && (() => {
            const src = `/api/dosya/indir?gor=1&yol=${q(birlestir(yol, onizle.ad))}`
            const u = uzanti(onizle.ad)
            if (RESIM.includes(u)) return <img src={src} className="max-h-[70vh] w-full rounded-md object-contain" />
            if (VIDEO.includes(u)) return <video src={src} controls autoPlay className="max-h-[70vh] w-full rounded-md bg-black" />
            if (SES.includes(u)) return <audio src={src} controls autoPlay className="w-full" />
            return <iframe src={src} className="h-[70vh] w-full rounded-md border bg-white" />
          })()}
          <DialogFooter>
            <Button variant="outline" asChild><a href={onizle ? `/api/dosya/indir?yol=${q(birlestir(yol, onizle.ad))}` : "#"}><Download />İndir</a></Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </Card>
  )
}

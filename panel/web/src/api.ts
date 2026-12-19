// nas-panel API istemcisi. Oturum çerezle; değiştiren isteklerde X-NAS başlığı (başka siteden istek engeli).
export type Durum = {
  surum: string; cekirdek: string; acik_sn: number; ram_mb: number; ram_toplam: number
  islemci: number; disk_isi: number; hiz: string; disk: string; veri: boolean; toplam: number; bos: number
  tm: boolean; tm_kota: number; uyku_dk: number; kalici: boolean; varsayilan: boolean
  tv: { acik: boolean; klasor: string; hata: string }; adres: string[] | null; ag_tx: number; ag_rx: number; cpu: number; saat: number; kullanici: string
}
export type GucPlan = { plan: { acik: boolean; kapan: string; uyan: string; ofset: number }; sonraki_kapan: number; sonraki_uyan: number }
export type GuncellemeDurum = {
  sistem: string; panel: string; hazir: { surum: string } | null
  asama: "" | "kuruluyor" | "yeniden"; hata: string; basla: number
}
export type Ornek = { t: number; c: number; d: number; tx: number; rx: number; cpu: number }
export type Oge = { ad: string; klasor: boolean; boyut: number; degisim: number }
export type CopOge = { kimlik: string; yol: string; klasor: boolean; boyut: number; zaman: number }

export class GirisGerekli extends Error {}

async function cevap<T>(r: Response): Promise<T> {
  if (r.status === 401) throw new GirisGerekli()
  const j = await r.json().catch(() => ({ hata: `NAS cevap vermedi (${r.status})` }))
  if (!r.ok) throw new Error(j.hata || String(r.status))
  return j as T
}

export const al = <T>(yol: string) => fetch(yol, { credentials: "same-origin" }).then((r) => cevap<T>(r))

export const gonder = <T = { ok: boolean }>(yol: string, govde: unknown = {}) =>
  fetch(yol, {
    method: "POST", credentials: "same-origin",
    headers: { "Content-Type": "application/json", "X-NAS": "1" }, body: JSON.stringify(govde),
  }).then((r) => cevap<T>(r))

export const q = (yol: string) => encodeURIComponent(yol)

// yukle: XHR (fetch yükleme ilerlemesi vermez)
export function yukle(klasor: string, dosyalar: File[], ilerleme: (oran: number) => void) {
  const fd = new FormData()
  dosyalar.forEach((d) => fd.append("dosya", d, d.name))
  return xhrGonder(`/api/dosya/yukle?yol=${q(klasor)}`, fd, ilerleme)
}

export const paketYukle = (d: File, ilerleme: (oran: number) => void) => xhrGonder("/api/guncelleme/yukle", d, ilerleme)

function xhrGonder(yol: string, govde: FormData | File, ilerleme: (oran: number) => void) {
  return new Promise<void>((tamam, ret) => {
    const x = new XMLHttpRequest()
    x.open("POST", yol)
    x.setRequestHeader("X-NAS", "1")
    x.upload.onprogress = (e) => e.lengthComputable && ilerleme(e.loaded / e.total)
    x.onload = () => (x.status === 200 ? tamam() : ret(new Error(JSON.parse(x.responseText || "{}").hata || x.status)))
    x.onerror = () => ret(new Error("bağlantı koptu"))
    x.send(govde)
  })
}

export const boyut = (b: number) => {
  if (b < 1024) return `${b} B`
  const b1 = ["KB", "MB", "GB", "TB"]
  let i = -1
  do { b /= 1024; i++ } while (b >= 1024 && i < b1.length - 1)
  return `${b.toFixed(b < 10 ? 1 : 0)} ${b1[i]}`
}

export const sure = (s: number) =>
  s < 3600 ? `${Math.max(1, Math.round(s / 60))} dk` : s < 86400 ? `${(s / 3600).toFixed(1)} sa` : `${Math.floor(s / 86400)} gün`

export const tarih = (unix: number) =>
  new Date(unix * 1000).toLocaleString("tr-TR", { day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" })

package main

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestGuncelleme(t *testing.T) {
	t.Setenv("NAS_TEST", "1")
	acik, ozel, _ := ed25519.GenerateKey(nil)
	eskiA, eskiV, eskiD := paketAnahtar, veri, ayarDiz
	defer func() { paketAnahtar, veri, ayarDiz = eskiA, eskiV, eskiD }()
	paketAnahtar = base64.StdEncoding.EncodeToString(acik)
	veri = t.TempDir()
	ayarDiz = filepath.Join(veri, ".nas-hafif")

	paket := func(d map[string]string) []byte {
		var b bytes.Buffer
		z := gzip.NewWriter(&b)
		w := tar.NewWriter(z)
		for ad, s := range d {
			w.WriteHeader(&tar.Header{Name: ad, Mode: 0o755, Size: int64(len(s)), Typeflag: tar.TypeReg})
			w.Write([]byte(s))
		}
		w.Close()
		z.Close()
		h := sha256.Sum256(b.Bytes())
		return append(ed25519.Sign(ozel, append([]byte(paketImzaOn), h[:]...)), b.Bytes()...)
	}
	yukle := func(b []byte) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		guncellemeYukle(w, httptest.NewRequest("POST", "/", bytes.NewReader(b)))
		return w
	}
	kur := func() int {
		w := httptest.NewRecorder()
		guncellemeKur(w, httptest.NewRequest("POST", "/", nil))
		return w.Code
	}
	bekle := func(ad string, w *httptest.ResponseRecorder, kod int, metin string) {
		t.Helper()
		if w.Code != kod || !strings.Contains(w.Body.String(), metin) {
			t.Fatalf("%s: %d %s", ad, w.Code, w.Body)
		}
	}
	panel := map[string]string{"VERSION": "p2\n", "nas-panel": "#!/bin/sh\n[ \"$1\" = surum ] && echo p2\n"}
	iyi := paket(panel)
	bozuk := bytes.Clone(iyi)
	bozuk[len(bozuk)-1] ^= 1
	bekle("bozuk", yukle(bozuk), 400, "imzası geçersiz")
	bekle("kısa", yukle([]byte("x")), 400, "paketi değil")
	bekle("yol kaçışı", yukle(paket(map[string]string{"../x": "a", "VERSION": "1"})), 400, "beklenmeyen dosya")
	bekle("eksik", yukle(paket(map[string]string{"VERSION": "1"})), 400, "paket eksik")
	bekle("çalışmayan panel", yukle(paket(map[string]string{"VERSION": "p3", "nas-panel": "#!/bin/sh\nexit 1\n"})), 400, "çalışmadı")
	if kur() != http.StatusBadRequest {
		t.Fatal("reddedilen paket kurulabiliyor")
	}
	if a, _ := filepath.Glob(filepath.Join(guncellemeDiz(), "web-*")); len(a) != 0 {
		t.Fatal("reddedilen paket diskte kaldı", a)
	}

	bekle("iyi panel", yukle(iyi), 200, `"surum":"p2"`)
	yama := filepath.Join(ayarDiz, "yama", "nas-panel")
	os.MkdirAll(filepath.Dir(yama), 0o755)
	os.WriteFile(yama+".bozuk", nil, 0o644)
	if err := panelKur(guncelleme.hazir); err != nil || !dosyaVar(yama) || dosyaVar(yama+".bozuk") {
		t.Fatal("panel yaması kurulmadı", err)
	}
}

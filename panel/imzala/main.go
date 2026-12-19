// imzala: güncelleme paketini imzalar. Özel anahtar yalnız bu bilgisayarda (varsayılan ~/.config/nas-hafif/imza.key).
//
//	go run ./imzala anahtar           → yoksa üretir, açık anahtarı basar (panel/guncelle.go paketAnahtar)
//	go run ./imzala <tar.gz> <çıktı>  → imza + tar.gz
package main

import (
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"fmt"
	"log"
	"os"
	"path/filepath"
	"strings"
)

func main() {
	log.SetFlags(0)
	ev, err := os.UserHomeDir()
	tamam(err)
	yol := filepath.Join(ev, ".config", "nas-hafif", "imza.key")
	if len(os.Args) == 2 && os.Args[1] == "anahtar" {
		if _, err := os.Stat(yol); os.IsNotExist(err) {
			_, ozel, err := ed25519.GenerateKey(rand.Reader)
			tamam(err)
			tamam(os.MkdirAll(filepath.Dir(yol), 0o700))
			tamam(os.WriteFile(yol, []byte(base64.StdEncoding.EncodeToString(ozel.Seed())+"\n"), 0o600))
		}
		fmt.Println(base64.StdEncoding.EncodeToString(oku(yol).Public().(ed25519.PublicKey)))
		return
	}
	if len(os.Args) != 3 {
		log.Fatal("kullanım: imzala anahtar | imzala <tar.gz> <çıktı.nhp>")
	}
	b, err := os.ReadFile(os.Args[1])
	tamam(err)
	h := sha256.Sum256(b)
	imza := ed25519.Sign(oku(yol), append([]byte("nas-hafif-guncelleme-1\n"), h[:]...))
	tamam(os.WriteFile(os.Args[2], append(imza, b...), 0o644))
}

func oku(yol string) ed25519.PrivateKey {
	b, err := os.ReadFile(yol)
	tamam(err)
	t, err := base64.StdEncoding.DecodeString(strings.TrimSpace(string(b)))
	tamam(err)
	if len(t) != ed25519.SeedSize {
		log.Fatal("imza anahtarı bozuk: ", yol)
	}
	return ed25519.NewKeyFromSeed(t)
}

func tamam(err error) {
	if err != nil {
		log.Fatal(err)
	}
}

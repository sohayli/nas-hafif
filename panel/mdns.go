package main

import (
	"io"
	"log"
	"net"
	"os"
	"slices"
	"sync"
	"time"

	"github.com/hashicorp/mdns"
	"github.com/miekg/dns"
)

// Ağda görünme (Bonjour): nas-hafif.local adı, Finder kenar çubuğu (SMB), panel, Time Machine diski (açıksa).
// Modeme takılınca IP değişir: dakikada bir bakılır, değiştiyse kayıt yenilenir.
type cokluBolge []*mdns.MDNSService

func (c cokluBolge) Records(q dns.Question) []dns.RR {
	var rr []dns.RR
	for _, s := range c {
		rr = append(rr, s.Records(q)...)
	}
	return rr
}

var (
	mdnsMu   sync.Mutex
	mdnsSrv  *mdns.Server
	mdnsIPLr []net.IP
)

func ipAdresleri() []string {
	var l []string
	for _, ip := range ipler() {
		l = append(l, ip.String())
	}
	return l
}

func ipler() []net.IP {
	ifc, err := net.InterfaceByName(ortam("NAS_IFACE", "eth0"))
	if err != nil {
		return nil
	}
	adr, _ := ifc.Addrs()
	var l []net.IP
	for _, a := range adr {
		if n, ok := a.(*net.IPNet); ok && n.IP.To4() != nil {
			l = append(l, n.IP.To4())
		}
	}
	return l
}

func mdnsYenile() {
	mdnsMu.Lock()
	defer mdnsMu.Unlock()
	if mdnsSrv != nil {
		mdnsSrv.Shutdown()
		mdnsSrv = nil
	}
	ips := ipler()
	mdnsIPLr = ips
	if len(ips) == 0 {
		return
	}
	host, _ := os.Hostname()
	fqdn := host + ".local."
	yeni := func(tip string, port int, txt ...string) *mdns.MDNSService {
		s, err := mdns.NewMDNSService(host, tip, "", fqdn, port, ips, txt)
		if err != nil {
			log.Print("mdns ", tip, ": ", err)
		}
		return s
	}
	bolge := cokluBolge{yeni("_http._tcp", 80), yeni("_smb._tcp", 445), yeni("_device-info._tcp", 9, "model=RackMac")}
	if anahtarDeger("/run/ayar", "=")["TM"] == "1" { // Time Machine "Yedekleme Diski Ekle" listesinde kendiliğinden görünür
		bolge = append(bolge, yeni("_adisk._tcp", 9, "sys=waMa=0,adVF=0x100", "dk0=adVN=TimeMachine,adVF=0x82"))
	}
	bolge = slices.DeleteFunc(bolge, func(s *mdns.MDNSService) bool { return s == nil })
	ifc, _ := net.InterfaceByName(ortam("NAS_IFACE", "eth0"))
	s, err := mdns.NewServer(&mdns.Config{Zone: bolge, Iface: ifc, Logger: log.New(io.Discard, "", 0)})
	if err != nil {
		log.Print("mdns: ", err)
		return
	}
	mdnsSrv = s
}

func mdnsBekci() {
	mdnsYenile()
	for range time.Tick(time.Minute) {
		mdnsMu.Lock()
		eski := mdnsIPLr
		mdnsMu.Unlock()
		if !slices.EqualFunc(eski, ipler(), func(a, b net.IP) bool { return a.Equal(b) }) {
			mdnsYenile()
			tvMu.Lock() // DLNA duyurusu yeni adresle
			if tvA.Acik {
				tvUygula(tvA)
			}
			tvMu.Unlock()
		}
	}
}

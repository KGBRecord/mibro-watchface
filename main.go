package main

import (
	"embed"
	"encoding/json"
	"flag"
	"io/fs"
	"log"
	"net"
	"net/http"
)

//go:embed web
var web embed.FS

func handler(base string) http.Handler {
	static, err := fs.Sub(web, "web")
	if err != nil {
		panic(err)
	}
	mux := http.NewServeMux()
	mux.Handle("GET /", http.FileServerFS(static))
	mux.HandleFunc("POST /build", func(w http.ResponseWriter, r *http.Request) {
		// bắt buộc JSON: trang lạ không gửi được cross-origin nếu không qua preflight
		if r.Header.Get("Content-Type") != "application/json" {
			http.Error(w, "cần application/json", http.StatusUnsupportedMediaType)
			return
		}
		var d Design
		if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64<<10)).Decode(&d); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		z, err := Build(d, base)
		if err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "application/zip")
		w.Header().Set("Content-Disposition", `attachment; filename="15413_1_dial.zip"`)
		w.Write(z)
	})
	return mux
}

func main() {
	addr := flag.String("addr", "127.0.0.1:8360", "địa chỉ nghe")
	base := flag.String("base", "../dump/dial/15413_1_dial.zip", "zip face gốc 15413 (không commit)")
	flag.Parse()
	l, err := net.Listen("tcp", *addr)
	if err != nil {
		log.Fatal(err)
	}
	log.Printf("http://%s", l.Addr())
	log.Fatal(http.Serve(l, handler(*base)))
}

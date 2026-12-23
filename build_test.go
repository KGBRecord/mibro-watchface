package main

import (
	"encoding/json"
	"os"
	"testing"
)

func TestBuild(t *testing.T) {
	if got := crc32mpeg2([]byte("123456789")); got != 0x0376e6e7 {
		t.Fatalf("crc %x", got)
	}
	raw, err := os.ReadFile("web/default.json")
	if err != nil {
		t.Fatal(err)
	}
	var d Design
	if err := json.Unmarshal(raw, &d); err != nil {
		t.Fatal(err)
	}
	if _, err := compile(d); err != nil {
		t.Fatal(err)
	}
	d.Elements[0].Color = "1;system()"
	if _, err := d.header(); err == nil {
		t.Fatal("nhận màu rác")
	}
}

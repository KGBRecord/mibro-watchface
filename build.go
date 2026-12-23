package main

import (
	"archive/zip"
	"bytes"
	"debug/elf"
	_ "embed"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
)

//go:embed face/face.c
var faceC []byte

//go:embed face/face.ld
var faceLD []byte

const soPath = "dyn/dynamic_app/watchface/installer/wf_50145.so"

type Element struct {
	Type   int    `json:"type"`
	X      int    `json:"x"`
	Y      int    `json:"y"`
	W      int    `json:"w"`
	H      int    `json:"h"`
	Color  string `json:"color"`
	Radius int    `json:"radius"`
}

type Design struct {
	Background string    `json:"background"`
	Elements   []Element `json:"elements"`
}

// Chỉ những hàm face.c khai báo. Hàm lạ (memcpy do compiler chèn...) có thể không có trên đồng hồ.
var allowed = strings.Fields(`rt_malloc rt_free dlmodule_set_res_mng dlmodule_get_res_mng dlmodule_find
lv_i18n_lang_pack lv_ext_res_mng_builtin_init lv_ext_res_mng_builtin_destroy lv_ext_get_locale lv_ext_set_locale
app_clock_register service_get_current_time lv_obj_create lv_obj_set_pos lv_obj_set_size lv_obj_set_click
lv_obj_set_drag_parent lv_obj_set_parent_event lv_page_glue_obj lv_label_create lv_label_set_text_fmt
_lv_obj_set_style_local_color _lv_obj_set_style_local_opa _lv_obj_set_style_local_int lv_task_create lv_task_del`)

func rgb565(s string) (uint16, error) {
	v, err := strconv.ParseUint(strings.TrimPrefix(s, "#"), 16, 32)
	if err != nil || len(s) != 7 || s[0] != '#' {
		return 0, fmt.Errorf("màu không hợp lệ: %q", s)
	}
	return uint16(v>>8&0xf800 | v>>5&0x07e0 | v>>3&0x001f), nil
}

// header sinh layout.h. Chỉ có số đi vào mã C nên input web không chèn được code.
func (d Design) header() ([]byte, error) {
	if n := len(d.Elements); n < 1 || n > 40 {
		return nil, errors.New("cần 1..40 phần tử")
	}
	bg, err := rgb565(d.Background)
	if err != nil {
		return nil, err
	}
	var b bytes.Buffer
	fmt.Fprintf(&b, "#define BG %d\n#define N %d\nstatic const el_t EL[N] = {\n", bg, len(d.Elements))
	digits := map[int]bool{}
	for i, e := range d.Elements {
		c, err := rgb565(e.Color)
		if err != nil {
			return nil, err
		}
		if e.Type < 0 || e.Type > 5 || e.X < 0 || e.X > 359 || e.Y < 0 || e.Y > 359 ||
			e.W < 1 || e.W > 360 || e.H < 1 || e.H > 360 || e.Radius < 0 || e.Radius > 180 {
			return nil, fmt.Errorf("phần tử %d ngoài giới hạn", i)
		}
		if e.Type >= 1 && e.Type <= 4 {
			if digits[e.Type] || e.W < 10 || e.H < 20 {
				return nil, fmt.Errorf("phần tử %d: mỗi chữ số một lần, tối thiểu 10x20", i)
			}
			digits[e.Type] = true
		}
		fmt.Fprintf(&b, "  {%d, %d, %d, %d, %d, %d, %d},\n", e.Type, e.X, e.Y, e.W, e.H, c, e.Radius)
	}
	b.WriteString("};\n")
	return b.Bytes(), nil
}

// CRC-32/MPEG-2, nối little-endian vào cuối file. hash/crc32 chỉ có biến thể reflected.
func crc32mpeg2(p []byte) uint32 {
	c := ^uint32(0)
	for _, x := range p {
		c ^= uint32(x) << 24
		for range 8 {
			if c&0x80000000 != 0 {
				c = c<<1 ^ 0x04c11db7
			} else {
				c <<= 1
			}
		}
	}
	return c
}

func checkELF(so []byte) error {
	f, err := elf.NewFile(bytes.NewReader(so))
	if err != nil {
		return err
	}
	syms, err := f.DynamicSymbols()
	if err != nil {
		return err
	}
	for _, s := range syms {
		if s.Section == elf.SHN_UNDEF && !slices.Contains(allowed, s.Name) {
			return fmt.Errorf("symbol lạ: %s", s.Name)
		}
	}
	if f.Section(".rel.plt") != nil {
		return errors.New("có PLT, face gốc không dùng")
	}
	rel := f.Section(".rel.dyn")
	if rel == nil {
		return errors.New("thiếu .rel.dyn")
	}
	data, err := rel.Data()
	if err != nil {
		return err
	}
	for i := 0; i+8 <= len(data); i += 8 {
		t := elf.R_ARM(binary.LittleEndian.Uint32(data[i+4:]) & 0xff)
		if t != elf.R_ARM_RELATIVE && t != elf.R_ARM_GLOB_DAT {
			return fmt.Errorf("relocation loader chưa từng gặp: %v", t)
		}
	}
	return nil
}

func compile(d Design) ([]byte, error) {
	h, err := d.header()
	if err != nil {
		return nil, err
	}
	dir, err := os.MkdirTemp("", "face")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(dir)
	for name, p := range map[string][]byte{"face.c": faceC, "face.ld": faceLD, "layout.h": h} {
		if err := os.WriteFile(filepath.Join(dir, name), p, 0o600); err != nil {
			return nil, err
		}
	}
	for _, args := range [][]string{
		{"clang", "--target=thumbv8m.main-none-eabihf", "-mcpu=cortex-m33", "-mfpu=fpv5-sp-d16", "-mfloat-abi=hard",
			"-Os", "-ffreestanding", "-fno-builtin", "-fPIC", "-fvisibility=hidden", "-Wall", "-Werror",
			"-c", "face.c", "-o", "face.o"},
		{"ld.lld", "-shared", "-s", "--hash-style=sysv", "-z", "norelro", "-z", "max-page-size=4",
			"-T", "face.ld", "face.o", "-o", "face.so"},
	} {
		cmd := exec.Command(args[0], args[1:]...)
		cmd.Dir = dir
		if out, err := cmd.CombinedOutput(); err != nil {
			return nil, fmt.Errorf("%s: %w\n%s", args[0], err, out)
		}
	}
	so, err := os.ReadFile(filepath.Join(dir, "face.so"))
	if err != nil {
		return nil, err
	}
	if err := checkELF(so); err != nil {
		return nil, err
	}
	return binary.LittleEndian.AppendUint32(so, crc32mpeg2(so)), nil
}

// Build thay .so trong zip face gốc 15413 bằng face của mình.
func Build(d Design, base string) ([]byte, error) {
	so, err := compile(d)
	if err != nil {
		return nil, err
	}
	src, err := zip.OpenReader(base)
	if err != nil {
		return nil, fmt.Errorf("thiếu zip face gốc: %w", err)
	}
	defer src.Close()
	var out bytes.Buffer
	dst := zip.NewWriter(&out)
	found := false
	for _, f := range src.File {
		if f.Name != soPath {
			if err := dst.Copy(f); err != nil {
				return nil, err
			}
			continue
		}
		r, err := f.Open()
		if err != nil {
			return nil, err
		}
		old, err := io.ReadAll(r)
		r.Close()
		if err != nil {
			return nil, err
		}
		if n := len(old) - 4; n < 0 || crc32mpeg2(old[:n]) != binary.LittleEndian.Uint32(old[n:]) {
			return nil, errors.New("CRC face gốc không khớp")
		}
		w, err := dst.Create(soPath)
		if err != nil {
			return nil, err
		}
		if _, err := w.Write(so); err != nil {
			return nil, err
		}
		found = true
	}
	if !found {
		return nil, errors.New("zip gốc không có " + soPath)
	}
	if err := dst.Close(); err != nil {
		return nil, err
	}
	return out.Bytes(), nil
}

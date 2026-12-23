# mibro-watchface

Web thiết kế watch face cho Mibro Watch Lite 3, viết bằng Go.

```sh
go run .        # cần clang (target ARM), ld.lld, và ../dump/dial/15413_1_dial.zip
./deploy.sh ~/Downloads/15413_1_dial.zip   # cần adb
go test ./...
```

**Cảnh báo:** file build ra là code native chạy trên đồng hồ. Lỗi có thể làm treo hoặc bootloop, chưa biết cách cứu. Chưa thử trên đồng hồ thật.

File của Mibro không commit. ABI: `docs/abi.md`.

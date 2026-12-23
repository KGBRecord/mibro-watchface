# mibro-watchface

Web thiết kế watch face cho Mibro Watch Lite 3, viết bằng Zig.

```sh
zig build run   # Zig 0.17.1 (zvm i 0.17.1), zip/unzip, và ../dump/dial/15413_1_dial.zip
./deploy.sh ~/Downloads/15413_1_dial.zip   # cần adb
zig build test
```

**Cảnh báo:** file build ra là code native chạy trên đồng hồ. Lỗi có thể làm treo hoặc bootloop, chưa biết cách cứu. Chưa thử trên đồng hồ thật.

File của Mibro không commit. ABI: `docs/abi.md`.

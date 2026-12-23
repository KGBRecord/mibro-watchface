# ABI watch face Mibro Watch Lite 3

Suy ra từ 34 face gốc. Chưa được hãng xác nhận.

- SoC SiFli SF32LB551 (Cortex-M33), RT-Thread dlmodule, LVGL v7, 360x360.
- Gói: zip gồm `installer/{wf_ID.so, wf_ID_res.so, wf_ID.dsc, wf_ID_tn.bin}` và `wf_ID/{ezip,gif,h264,ring}`.
- Mỗi file kết thúc bằng CRC-32/MPEG-2 (4 byte, little-endian).
- `.so`: ELF32 ARM hard-float, chỉ có `R_ARM_RELATIVE` và `R_ARM_GLOB_DAT`, 2 `PT_LOAD`.
- `module_init(mod)` gọi `app_clock_register(id, tên, ops, 0)`.
- `ops` = `{create(lv_obj_t **root), pause, resume, destroy}`.
- `service_get_current_time()`: byte 2 tháng, 3 ngày, 4 giờ, 5 phút, 10 thứ (byte 2 là suy đoán).

Tham khảo: https://habr.com/ru/articles/938024/ và https://github.com/m0tral/MibroWatchFace

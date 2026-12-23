# Mibro Watch Lite 3 watch face ABI

Inferred from 34 stock faces. Not confirmed by the vendor.

- SoC SiFli SF32LB551 (Cortex-M33), RT-Thread dlmodule, LVGL v7, 360x360.
- Package: zip with `installer/{wf_ID.so, wf_ID_res.so, wf_ID.dsc, wf_ID_tn.bin}` and `wf_ID/{ezip,gif,h264,ring}`.
- Every file ends with CRC-32/MPEG-2 (4 bytes, little-endian).
- `.so`: ELF32 ARM hard-float, only `R_ARM_RELATIVE` and `R_ARM_GLOB_DAT`, 2 `PT_LOAD`.
- `module_init(mod)` calls `app_clock_register(id, name, ops, 0)`.
- `ops` = `{create(lv_obj_t **root), pause, resume, destroy}`.
- `service_get_current_time()`: byte 2 month, 3 day, 4 hour, 5 minute, 10 weekday (byte 2 is a guess).
- Images: LVGL v7 header `cf | w << 10 | h << 21`, then raw pixels (`cf` 4 = RGB565, 5 = RGB565 + alpha) or ezip, then the CRC. The runtime uses raw only.
- `lv_img_set_angle`: 0.1 degree units around the pivot.
- `app_db_get_rt_data(n)`: 0 = steps (u32 at 0) and calories (u16 at 4), 1 = heart rate (u8), 2 = SpO2 (u8), 5 = battery (u16). Guessed by matching stock previews with the ids their code reads.
- `mbr_data_share_get_rt_weather_data()`: byte 0 is the temperature in Celsius (i8).
- `wf_ID_tn.bin`: ezip thumbnail 230x230; SiFli `ezip_mac` (SiFli-SDK `tools/png2ezip`) decodes it.

References: https://habr.com/ru/articles/938024/ and https://github.com/m0tral/MibroWatchFace

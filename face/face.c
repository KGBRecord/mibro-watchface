// Face tối giản cho Mibro Watch Lite 3 (SF32LB55x, LVGL v7, 360x360): giờ 7 đoạn + ngày.
// Vẽ toàn bằng hình chữ nhật: không cần ảnh ezip, không cần font riêng.
// ABI suy ra từ face gốc, xem docs/abi.md.
#include <stdint.h>

typedef struct obj lv_obj_t;
typedef struct task lv_task_t;

extern void *rt_malloc(unsigned);
extern void rt_free(void *);
extern void dlmodule_set_res_mng(void *, void *);
extern void *dlmodule_get_res_mng(void *);
extern void *dlmodule_find(const char *);
extern const char lv_i18n_lang_pack[];
extern void lv_ext_res_mng_builtin_init(void *, const void *);
extern void lv_ext_res_mng_builtin_destroy(void *);
extern const char *lv_ext_get_locale(void);
extern void lv_ext_set_locale(void *, const char *);
extern int app_clock_register(const char *, const char *, const void *, int);
extern const uint8_t *service_get_current_time(int);
extern lv_obj_t *lv_obj_create(lv_obj_t *, const lv_obj_t *);
extern void lv_obj_set_pos(lv_obj_t *, int, int);
extern void lv_obj_set_size(lv_obj_t *, int, int);
extern void lv_obj_set_click(lv_obj_t *, int);
extern void lv_obj_set_drag_parent(lv_obj_t *, int);
extern void lv_obj_set_parent_event(lv_obj_t *, int);
extern void lv_page_glue_obj(lv_obj_t *, int);
extern void lv_obj_align(lv_obj_t *, const lv_obj_t *, int, int, int);
extern lv_obj_t *lv_label_create(lv_obj_t *, const lv_obj_t *);
extern void lv_label_set_text_fmt(lv_obj_t *, const char *, ...);
extern void _lv_obj_set_style_local_color(lv_obj_t *, int, int, int);
extern void _lv_obj_set_style_local_opa(lv_obj_t *, int, int, int);
extern void _lv_obj_set_style_local_int(lv_obj_t *, int, int, int);
extern lv_task_t *lv_task_create(void (*)(lv_task_t *), int, int, void *);
extern void lv_task_del(lv_task_t *);

// clang ARM không có -fno-plt. Gọi qua con trỏ volatile để ra R_ARM_GLOB_DAT như face gốc.
#define GOT(f) ({ __typeof__(&f) volatile p_ = &f; p_; })
#define rt_malloc(...) GOT(rt_malloc)(__VA_ARGS__)
#define rt_free(...) GOT(rt_free)(__VA_ARGS__)
#define dlmodule_set_res_mng(...) GOT(dlmodule_set_res_mng)(__VA_ARGS__)
#define dlmodule_get_res_mng(...) GOT(dlmodule_get_res_mng)(__VA_ARGS__)
#define dlmodule_find(...) GOT(dlmodule_find)(__VA_ARGS__)
#define lv_ext_res_mng_builtin_init(...) GOT(lv_ext_res_mng_builtin_init)(__VA_ARGS__)
#define lv_ext_res_mng_builtin_destroy(...) GOT(lv_ext_res_mng_builtin_destroy)(__VA_ARGS__)
#define lv_ext_get_locale(...) GOT(lv_ext_get_locale)(__VA_ARGS__)
#define lv_ext_set_locale(...) GOT(lv_ext_set_locale)(__VA_ARGS__)
#define app_clock_register(...) GOT(app_clock_register)(__VA_ARGS__)
#define service_get_current_time(...) GOT(service_get_current_time)(__VA_ARGS__)
#define lv_obj_create(...) GOT(lv_obj_create)(__VA_ARGS__)
#define lv_obj_set_pos(...) GOT(lv_obj_set_pos)(__VA_ARGS__)
#define lv_obj_set_size(...) GOT(lv_obj_set_size)(__VA_ARGS__)
#define lv_obj_set_click(...) GOT(lv_obj_set_click)(__VA_ARGS__)
#define lv_obj_set_drag_parent(...) GOT(lv_obj_set_drag_parent)(__VA_ARGS__)
#define lv_obj_set_parent_event(...) GOT(lv_obj_set_parent_event)(__VA_ARGS__)
#define lv_page_glue_obj(...) GOT(lv_page_glue_obj)(__VA_ARGS__)
#define lv_label_create(...) GOT(lv_label_create)(__VA_ARGS__)
#define lv_label_set_text_fmt(...) GOT(lv_label_set_text_fmt)(__VA_ARGS__)
#define _lv_obj_set_style_local_color(...) GOT(_lv_obj_set_style_local_color)(__VA_ARGS__)
#define _lv_obj_set_style_local_opa(...) GOT(_lv_obj_set_style_local_opa)(__VA_ARGS__)
#define _lv_obj_set_style_local_int(...) GOT(_lv_obj_set_style_local_int)(__VA_ARGS__)
#define lv_task_create(...) GOT(lv_task_create)(__VA_ARGS__)
#define lv_task_del(...) GOT(lv_task_del)(__VA_ARGS__)

#define ID "wf_50145"  // mượn ID của face "Abstract" để app chịu cài
#define RADIUS 0x01
#define BG_COLOR 0x29
#define BG_OPA 0x2c
#define BORDER_WIDTH 0x30
#define TEXT_COLOR 0x8089
#define BLACK 0x0000
#define WHITE 0xffff  // RGB565

// type: 0 khối, 1..4 chữ số giờ/phút, 5 ngày/tháng
typedef struct { uint8_t type; int16_t x, y, w, h; uint16_t color; int16_t radius; } el_t;
#include "layout.h"  // sinh bởi build.go: BG, N, EL[]

static lv_obj_t *seg[4][7], *date[N];
static lv_task_t *task;
static int shown = -1;

static lv_obj_t *rect(lv_obj_t *parent, int x, int y, int w, int h, int color, int radius) {
    lv_obj_t *o = lv_obj_create(parent, 0);
    lv_obj_set_pos(o, x, y);
    lv_obj_set_size(o, w, h);
    _lv_obj_set_style_local_color(o, 0, BG_COLOR, color);
    _lv_obj_set_style_local_opa(o, 0, BG_OPA, 255);
    _lv_obj_set_style_local_int(o, 0, RADIUS, radius);
    _lv_obj_set_style_local_int(o, 0, BORDER_WIDTH, 0);
    lv_obj_set_click(o, 0);  // để vuốt / nhấn giữ vẫn tới màn hình cha
    return o;
}

// 7 đoạn a..g trong ô w x h. web/index.html vẽ preview bằng đúng công thức này.
static void digit(lv_obj_t *parent, const el_t *e, lv_obj_t **out) {
    int t = e->w / 5, x = e->x, y = e->y, w = e->w, h = e->h, half = h / 2;
    const int16_t box[7][4] = {
        {t / 2, 0, w - t, t},        {w - t, t / 2, t, half - t},        {w - t, half + t / 2, t, half - t},
        {t / 2, h - t, w - t, t},    {0, half + t / 2, t, half - t},     {0, t / 2, t, half - t},
        {t / 2, half - t / 2, w - t, t}};
    for (int s = 0; s < 7; s++)
        out[s] = rect(parent, x + box[s][0], y + box[s][1], box[s][2], box[s][3], e->color, e->radius);
}

static void draw(int force) {
    static const uint8_t mask[10] = {0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f};
    const uint8_t *t = service_get_current_time(1);
    int hh = t[4], mm = t[5], now = t[3] * 10000 + hh * 100 + mm;
    if (now == shown && !force) return;
    shown = now;
    const int d[4] = {hh / 10, hh % 10, mm / 10, mm % 10};
    for (int i = 0; i < 4; i++)
        for (int s = 0; s < 7; s++)
            if (seg[i][s])
                _lv_obj_set_style_local_opa(seg[i][s], 0, BG_OPA, (mask[d[i] % 10] >> s) & 1 ? 255 : 30);
    for (int i = 0; i < N; i++)
        if (date[i]) lv_label_set_text_fmt(date[i], "%02d/%02d", t[3], t[2]);
}

static void tick(lv_task_t *unused) { (void)unused; draw(0); }

static int create(lv_obj_t **root) {
    lv_obj_t *bg = rect(*root, 0, 0, 360, 360, BG, 0);
    lv_obj_set_click(bg, 1);
    lv_obj_set_drag_parent(bg, 1);
    lv_obj_set_parent_event(bg, 1);
    lv_page_glue_obj(bg, 1);
    for (int i = 0; i < 4; i++)
        for (int s = 0; s < 7; s++) seg[i][s] = 0;
    for (int i = 0; i < N; i++) {
        const el_t *e = &EL[i];
        date[i] = 0;
        if (e->type == 0) rect(bg, e->x, e->y, e->w, e->h, e->color, e->radius);
        else if (e->type < 5) digit(bg, e, seg[e->type - 1]);
        else {
            date[i] = lv_label_create(bg, 0);
            _lv_obj_set_style_local_color(date[i], 0, TEXT_COLOR, e->color);
            lv_obj_set_pos(date[i], e->x, e->y);
        }
    }
    draw(1);
    return 0;
}

static int pause_face(void) {
    if (task) lv_task_del(task);
    task = 0;
    return 0;
}

static int resume_face(void) {
    if (!task) task = lv_task_create(tick, 500, 2, 0);
    return 0;
}

static int destroy(void) { return pause_face(); }

static const void *const ops[4] = {(void *)create, (void *)pause_face, (void *)resume_face, (void *)destroy};

#define EXPORT __attribute__((visibility("default")))

EXPORT int module_init(void *module) {
    void *res = rt_malloc(0x2c);
    if (!res) return -1;
    dlmodule_set_res_mng(module, res);
    lv_ext_res_mng_builtin_init(res, lv_i18n_lang_pack);
    lv_ext_set_locale(res, lv_ext_get_locale());
    return app_clock_register(ID, "Awedere", ops, 0);
}

EXPORT int module_cleanup(void) {
    void *res = dlmodule_get_res_mng(dlmodule_find(ID));
    if (res) {
        lv_ext_res_mng_builtin_destroy(res);
        rt_free(res);
    }
    return 0;
}

// Watch face runtime for Mibro Watch Lite 3 (SF32LB55x, LVGL v7, 360x360).
// Everything visible is a raw image or an arc; layout.h (generated) says where. ABI: docs/abi.md.
#include <stdint.h>

typedef struct obj lv_obj_t;
typedef struct task lv_task_t;

extern void *rt_malloc(unsigned);
extern void rt_free(void *);
extern void dlmodule_set_res_mng(void *, void *);
extern void *dlmodule_get_res_mng(void *);
extern void *dlmodule_find(const char *);
extern void lv_ext_res_mng_builtin_init(void *, const void *);
extern void lv_ext_res_mng_builtin_destroy(void *);
extern const char *lv_ext_get_locale(void);
extern void lv_ext_set_locale(void *, const char *);
extern int app_clock_register(const char *, const char *, const void *, int);
extern const uint8_t *service_get_current_time(int);
extern const void *app_db_get_rt_data(int);
extern int mbr_gui_cal_steps_goal_perent(void);
extern int mbr_gui_cal_calories_goal_perent(void);
extern const int8_t *mbr_data_share_get_rt_weather_data(void);
extern int mbr_data_share_get_rt_weather_valid(void);
extern lv_obj_t *lv_obj_create(lv_obj_t *, const lv_obj_t *);
extern void lv_obj_set_pos(lv_obj_t *, int, int);
extern void lv_obj_set_size(lv_obj_t *, int, int);
extern void lv_obj_set_click(lv_obj_t *, int);
extern void lv_obj_set_drag_parent(lv_obj_t *, int);
extern void lv_obj_set_parent_event(lv_obj_t *, int);
extern void lv_page_glue_obj(lv_obj_t *, int);
extern lv_obj_t *lv_img_create(lv_obj_t *, const lv_obj_t *);
extern void lv_img_set_src(lv_obj_t *, const void *);
extern void lv_img_set_pivot(lv_obj_t *, int, int);
extern void lv_img_set_angle(lv_obj_t *, int);
extern lv_obj_t *lv_arc_create(lv_obj_t *, const lv_obj_t *);
extern void lv_arc_set_rotation(lv_obj_t *, int);
extern void lv_arc_set_bg_angles(lv_obj_t *, int, int);
extern void lv_arc_set_angles(lv_obj_t *, int, int);
extern void _lv_obj_set_style_local_color(lv_obj_t *, int, int, int);
extern void _lv_obj_set_style_local_opa(lv_obj_t *, int, int, int);
extern void _lv_obj_set_style_local_int(lv_obj_t *, int, int, int);
extern lv_task_t *lv_task_create(void (*)(lv_task_t *), int, int, void *);
extern void lv_task_del(lv_task_t *);
extern const char lv_i18n_lang_pack[];

// clang ARM has no -fno-plt. Calling through a volatile pointer yields R_ARM_GLOB_DAT like stock faces.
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
#define app_db_get_rt_data(...) GOT(app_db_get_rt_data)(__VA_ARGS__)
#define mbr_gui_cal_steps_goal_perent(...) GOT(mbr_gui_cal_steps_goal_perent)(__VA_ARGS__)
#define mbr_gui_cal_calories_goal_perent(...) GOT(mbr_gui_cal_calories_goal_perent)(__VA_ARGS__)
#define mbr_data_share_get_rt_weather_data(...) GOT(mbr_data_share_get_rt_weather_data)(__VA_ARGS__)
#define mbr_data_share_get_rt_weather_valid(...) GOT(mbr_data_share_get_rt_weather_valid)(__VA_ARGS__)
#define lv_obj_create(...) GOT(lv_obj_create)(__VA_ARGS__)
#define lv_obj_set_pos(...) GOT(lv_obj_set_pos)(__VA_ARGS__)
#define lv_obj_set_size(...) GOT(lv_obj_set_size)(__VA_ARGS__)
#define lv_obj_set_click(...) GOT(lv_obj_set_click)(__VA_ARGS__)
#define lv_obj_set_drag_parent(...) GOT(lv_obj_set_drag_parent)(__VA_ARGS__)
#define lv_obj_set_parent_event(...) GOT(lv_obj_set_parent_event)(__VA_ARGS__)
#define lv_page_glue_obj(...) GOT(lv_page_glue_obj)(__VA_ARGS__)
#define lv_img_create(...) GOT(lv_img_create)(__VA_ARGS__)
#define lv_img_set_src(...) GOT(lv_img_set_src)(__VA_ARGS__)
#define lv_img_set_pivot(...) GOT(lv_img_set_pivot)(__VA_ARGS__)
#define lv_img_set_angle(...) GOT(lv_img_set_angle)(__VA_ARGS__)
#define lv_arc_create(...) GOT(lv_arc_create)(__VA_ARGS__)
#define lv_arc_set_rotation(...) GOT(lv_arc_set_rotation)(__VA_ARGS__)
#define lv_arc_set_bg_angles(...) GOT(lv_arc_set_bg_angles)(__VA_ARGS__)
#define lv_arc_set_angles(...) GOT(lv_arc_set_angles)(__VA_ARGS__)
#define _lv_obj_set_style_local_color(...) GOT(_lv_obj_set_style_local_color)(__VA_ARGS__)
#define _lv_obj_set_style_local_opa(...) GOT(_lv_obj_set_style_local_opa)(__VA_ARGS__)
#define _lv_obj_set_style_local_int(...) GOT(_lv_obj_set_style_local_int)(__VA_ARGS__)
#define lv_task_create(...) GOT(lv_task_create)(__VA_ARGS__)
#define lv_task_del(...) GOT(lv_task_del)(__VA_ARGS__)

#define ID "wf_50145"  // borrows the ID of the stock face "Abstract" so the app installs it
#define DIR "/dyn/dynamic_app/watchface/" ID "/ezip/"
#define RADIUS 0x01
#define PAD_LEFT 0x10
#define BG_COLOR 0x29
#define BG_OPA 0x2c
#define BORDER_WIDTH 0x30
#define LINE_WIDTH 0x90
#define LINE_COLOR 0x99

enum { IMAGE, ANIM, NUMBER, WEEKDAY, HAND, RING };
enum { HOUR, MINUTE, SECOND, DAY, MONTH, STEPS, KCAL, HEART, SPO2, BATTERY, TEMP, STEPS_PCT, KCAL_PCT, HOUR12 };
enum { BLANK = 10, MINUS = 11 };  // glyph order inside a number image set: 0-9, blank, minus
#define NONE (-1000)

// a,b,c,d by type. ANIM: frames, ms. NUMBER: digits, zero pad, step. HAND: pivot x, y.
// RING: radius, width, start, sweep.
typedef struct { uint8_t type, source; int16_t x, y, a, b, c, d, img; uint16_t color, track; } el_t;
#include "layout.h"  // generated by main.zig: BG, N, EL[], IMG[]

static lv_obj_t *obj[N][6];
static int last[N];
static lv_task_t *task;

static void quiet(lv_obj_t *o) { lv_obj_set_click(o, 0); }  // swipes and long presses reach the screen

static void fill(lv_obj_t *o, int color, int opa) {
    _lv_obj_set_style_local_color(o, 0, BG_COLOR, color);
    _lv_obj_set_style_local_opa(o, 0, BG_OPA, opa);
    _lv_obj_set_style_local_int(o, 0, RADIUS, 0);
    _lv_obj_set_style_local_int(o, 0, BORDER_WIDTH, 0);
}

static int read(int source, const uint8_t *t) {
    const void *p;
    switch (source) {
    case HOUR: return t[4];
    case HOUR12: return t[4] % 12 ? t[4] % 12 : 12;
    case MINUTE: return t[5];
    case SECOND: return t[6];
    case DAY: return t[3];
    case MONTH: return t[2];
    case STEPS: p = app_db_get_rt_data(0); return p ? (int)*(const uint32_t *)p : NONE;
    case KCAL: p = app_db_get_rt_data(0); return p ? ((const uint16_t *)p)[2] : NONE;
    case HEART: p = app_db_get_rt_data(1); return p ? *(const uint8_t *)p : NONE;
    case SPO2: p = app_db_get_rt_data(2); return p ? *(const uint8_t *)p : NONE;
    case BATTERY: p = app_db_get_rt_data(5); return p ? *(const uint16_t *)p : NONE;
    case TEMP: p = mbr_data_share_get_rt_weather_data();
        return p && mbr_data_share_get_rt_weather_valid() ? *(const int8_t *)p : NONE;
    case STEPS_PCT: return mbr_gui_cal_steps_goal_perent();
    case KCAL_PCT: return mbr_gui_cal_calories_goal_perent();
    }
    return NONE;
}

static void number(const el_t *e, lv_obj_t **digit, int v) {
    int g[6], max = 1;
    if (v == NONE) {  // no data yet: dashes
        for (int i = 0; i < e->a; i++) lv_img_set_src(digit[i], IMG[e->img + MINUS]);
        return;
    }
    int neg = v < 0;
    for (int i = 0; i < e->a; i++) max *= 10;
    if (neg) v = -v;
    if (v >= max) v = max - 1;
    for (int i = e->a - 1; i >= 0; i--, v /= 10) g[i] = v || i == e->a - 1 || e->b ? v % 10 : BLANK;
    if (neg) g[0] = MINUS;
    // centre what is visible: leading blanks give up their room, d = width of the suffix (13th picture)
    int blanks = 0;
    for (int i = 0; i < e->a; i++) blanks += g[i] == BLANK;
    int x = e->x + (blanks * e->c - e->d) / 2;
    for (int i = 0; i < e->a; i++) {
        lv_img_set_src(digit[i], IMG[e->img + g[i]]);
        lv_obj_set_pos(digit[i], x + (i - blanks) * e->c, e->y);
    }
    if (e->d) lv_obj_set_pos(digit[e->a], x + (e->a - blanks) * e->c, e->y);
}

static void draw(int force) {
    const uint8_t *t = service_get_current_time(1);
    int ms = *(const uint16_t *)(t + 8);
    for (int i = 0; i < N; i++) {
        const el_t *e = &EL[i];
        int v;
        if (e->type == IMAGE) {  // d: pixels the picture climbs over an hour
            if (e->d) lv_obj_set_pos(obj[i][0], e->x, e->y - e->d * t[5] / 59);
            continue;
        }
        if (e->type == ANIM) v = (t[6] * 1000 + ms) / e->b % e->a;
        else if (e->type == WEEKDAY) v = e->a == 12 ? (t[2] + 11) % 12 : e->a == 2 ? t[4] >= 12 : t[10] % 7;  // 12 pictures: month, 2: AM/PM
        else if (e->type == HAND && e->source == HOUR) v = t[4] % 12 * 300 + t[5] * 5;  // 0.1 degree units
        else if (e->type == HAND && e->source == MINUTE) v = t[5] * 60 + t[6];
        else if (e->type == HAND) v = t[6] * 60 + ms * 60 / 1000;
        else v = read(e->source, t);
        if (v == last[i] && !force) continue;
        last[i] = v;
        if (e->type == ANIM || e->type == WEEKDAY) lv_img_set_src(obj[i][0], IMG[e->img + v]);
        else if (e->type == NUMBER) number(e, obj[i], v);
        else if (e->type == HAND) lv_img_set_angle(obj[i][0], v);
        else {
            int pct = v < 0 ? 0 : v > 100 ? 100 : v;
            lv_arc_set_angles(obj[i][0], 0, e->d * pct / 100);
        }
    }
}

static void tick(lv_task_t *unused) { (void)unused; draw(0); }

static lv_obj_t *image(lv_obj_t *parent, int x, int y, int img) {
    lv_obj_t *o = lv_img_create(parent, 0);
    lv_img_set_src(o, IMG[img]);
    lv_obj_set_pos(o, x, y);
    quiet(o);
    return o;
}

static int create(lv_obj_t **root) {
    lv_obj_t *bg = lv_obj_create(*root, 0);
    lv_obj_set_pos(bg, 0, 0);
    lv_obj_set_size(bg, 360, 360);
    fill(bg, BG, 255);
    lv_obj_set_drag_parent(bg, 1);
    lv_obj_set_parent_event(bg, 1);
    lv_page_glue_obj(bg, 1);
    for (int i = 0; i < N; i++) {
        const el_t *e = &EL[i];
        last[i] = NONE - 1;
        if (e->type == NUMBER) {
            for (int k = 0; k < e->a; k++) obj[i][k] = image(bg, e->x + k * e->c, e->y, e->img + BLANK);
            if (e->d) obj[i][(int)e->a] = image(bg, e->x + e->a * e->c, e->y, e->img + 12);
        } else if (e->type == RING) {
            lv_obj_t *o = obj[i][0] = lv_arc_create(bg, 0);
            lv_obj_set_pos(o, e->x - e->a, e->y - e->a);
            lv_obj_set_size(o, 2 * e->a, 2 * e->a);
            fill(o, BG, 0);
            for (int s = PAD_LEFT; s < PAD_LEFT + 4; s++) _lv_obj_set_style_local_int(o, 0, s, 0);
            for (int part = 0; part < 2; part++) {
                _lv_obj_set_style_local_int(o, part, LINE_WIDTH, e->b);
                _lv_obj_set_style_local_color(o, part, LINE_COLOR, part ? e->color : e->track);
            }
            lv_arc_set_rotation(o, e->c);
            lv_arc_set_bg_angles(o, 0, e->d);
            quiet(o);
        } else {
            obj[i][0] = image(bg, e->x, e->y, e->img);
            if (e->type == HAND) lv_img_set_pivot(obj[i][0], e->a, e->b);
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
    if (!task) task = lv_task_create(tick, 100, 2, 0);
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

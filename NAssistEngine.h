/*
 * NAssistEngine.h — Nasser X Sari  ·  8 Ball Pool  ·  Pure C engine
 * ---------------------------------------------------------------
 * لا يعتمد على أي مكتبة خارجية. يعمل على أي معمارية.
 * كل الوحدات داخل نفس نظام إحداثيات الطاولة (world units).
 */

#ifndef NASSIST_ENGINE_H
#define NASSIST_ENGINE_H

#ifdef __cplusplus
extern "C" {
#endif

#define NA_MAX_BALLS     24
#define NA_MAX_POCKETS    8
#define NA_MAX_PATH      96
#define NA_MAX_RAILS      3

typedef struct { double x, y; } na_vec;

/* أنواع اللعب */
enum {
    NA_MODE_WILD = 0,   /* شرس  */
    NA_MODE_SAFE = 1,   /* آمن   */
    NA_MODE_HUMAN = 2   /* محاكاة لاعب طبيعي */
};

typedef struct {
    int    number;          /* 0 = 母ball */
    int    classification;  /* 1=solid 2=stripe */
    int    on_table;
    na_vec pos;
    na_vec vel;
    double radius;
} na_ball;

typedef struct {
    na_vec min, max;                 /* حدود منطقة اللعب الداخلية */
    na_vec pockets[NA_MAX_POCKETS];
    int    pocket_count;
    double pocket_radius;            /* نصف قطر فتحة الجيب */
} na_table;

typedef struct {
    double rail_restitution;   /* 0..1  ارتداد الكوشن */
    double cushion_width;      /* سماكة الكوشن (للضربات على الحافة) */
    double max_cut_deg;        /* أقصى زاوية قطع مقبولة */
    int    allow_bank;         /* السماح بضربات البنك */
    int    allow_thin;         /* السماح بضربة الحافة الداخلية */
    int    max_bank_rails;
    double power_gain;         /* معامل معايرة القوة */
} na_params;

typedef struct {
    int    valid;

    int    target;             /* رقم الكرة الهدف */
    int    pocket;             /* فهرس الجيب */
    na_vec aim_dir;            /* اتجاه خروج عصا التصويب (وحدة) */
    na_vec ghost;              /* مركز الكرة الوهمية */

    double cut_deg;            /* زاوية القطع */
    double power;              /* 0..1 */
    double score;              /* أقل = أفضل */
    double confidence;         /* 0..1 */

    int    bank;               /* عدد الكوشنات المستخدمة في البنك */
    na_vec rail_points[NA_MAX_RAILS];
    int    rail_count;

    int    thin_cut;           /* 1 = ضربة حافة داخلية */
    double english_x, english_y;  /* دوران مقترح -1..1 */

    double travel_cue;         /* مسافة الكرة البيضاء إلى نقطة التلامس */
    double travel_obj;         /* مسافة الهدف إلى الجيب */
} na_shot;

/* ---------- هندسة أساسية ---------- */
na_vec na_v(double x, double y);
na_vec na_add(na_vec a, na_vec b);
na_vec na_sub(na_vec a, na_vec b);
na_vec na_scale(na_vec a, double k);
double na_len(na_vec a);
double na_dist(na_vec a, na_vec b);
na_vec na_norm(na_vec a);
double na_dot(na_vec a, na_vec b);
double na_clamp(double v, double lo, double hi);

/* ---------- تحليل المسار ---------- */

/* هل القطعة p->q مقطوعة بكرة (مع هامش)؟ */
int na_segment_blocked(na_vec p, na_vec q,
                       const na_ball *balls, int n,
                       int skip_a, int skip_b,
                       double margin);

/*
 * يتوقع مسار كرة تتحرك بسرعة vel داخل na_table مع ارتدادات الكوشن.
 * يكتب المسار في pts (بحد max_pts) ويعيد عدد النقاط.
 * stop = نقطة التوقف النهائية. rails = عدد الكوشنات الملموسة.
 * decel = التباطؤ بوحدات/ثانية².
 */
int na_predict_path(na_vec pos, na_vec vel,
                    const na_table *t, double decel,
                    int max_rails, int max_pts,
                    na_vec *pts, na_vec *stop, int *rails);

/*
 * يتوقع أين تتوقف كرة بسرعة ابتدائية speed باتجاه dir.
 * (بدون كوشن/مع كوشن، حسب max_rails)
 */
na_vec na_predict_stop(na_vec pos, na_vec dir, double speed,
                       const na_table *t, double decel, int max_rails);

/* تقدير التباطؤ من قراءتين متتاليتين للسرعة */
double na_estimate_decel(double v_prev, double v_now, double dt, double fallback);

/* ---------- حل التصويب ---------- */

/* نقطة الكرة الوهمية لضرب ball نحو pocket */
na_vec na_ghost_point(na_vec ball, na_vec pocket, double R);

/* القوة المطلوبة لتغطية مسافة معينة (0..1) */
double na_power_for(double dist_cue, double dist_obj,
                    const na_table *t, const na_params *p);

/*
 * يبحث عن أفضل ضربة.
 * cue    = الكرة البيضاء
 * balls  = جميع الكرات (بما فيها البيضاء، تُستثنى تلقائياً)
 * mode   = NA_MODE_*
 * في حال فشل كل الحلول المباشرة تلقائياً يجرّب البنك (إن كان مسموحاً).
 * يعيد 1 عند وجود حل.
 */
int na_solve(const na_ball *cue,
             const na_ball *balls, int n_balls,
             const na_table *t,
             const na_params *p,
             int mode,
             int group,          /* 0=الكل  1=صلبة  2=مخططة */
             na_shot *out);

/* لون الكرة القياسي (0..1) */
void na_ball_color(int number, double *r, double *g, double *b);

/* يضيف ارتجافاً بشرياً لطيفاً لضربة (يُستخدم في وضع المحاكاة) */
void na_apply_human_jitter(na_shot *shot, unsigned int *seed);

#ifdef __cplusplus
}
#endif

#endif /* NASSIST_ENGINE_H */

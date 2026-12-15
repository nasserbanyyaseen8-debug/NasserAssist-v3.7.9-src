/*
 * test_engine.c — اختبارات وحدة لمحرك Nasser X Sari
 * البناء:  gcc -std=c99 -Wall -Wextra -O2 -o test_engine test_engine.c ../NAssistEngine.c -lm
 */
#include "../NAssistEngine.h"
#include <stdio.h>
#include <math.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static int g_pass = 0, g_fail = 0;

#define CHECK(cond, msg) do { \
    if (cond) { g_pass++; printf("  [OK]   %s\n", msg); } \
    else      { g_fail++; printf("  [FAIL] %s  (line %d)\n", msg, __LINE__); } \
} while (0)

#define NEAR(a, b, eps) (fabs((double)(a) - (double)(b)) <= (eps))

static na_ball mk(int number, int cls, double x, double y)
{
    na_ball b;
    memset(&b, 0, sizeof(b));
    b.number = number;
    b.classification = cls;
    b.on_table = 1;
    b.pos = na_v(x, y);
    b.radius = 12.0;
    return b;
}

static na_table mk_table(void)
{
    na_table t;
    memset(&t, 0, sizeof(t));
    t.min = na_v(0, 0);
    t.max = na_v(1000, 500);
    t.pocket_count = 1;
    t.pockets[0] = na_v(1000, 250);
    t.pocket_radius = 26.0;
    return t;
}

static na_params mk_params(int bank)
{
    na_params p;
    memset(&p, 0, sizeof(p));
    p.rail_restitution = 0.7;
    p.cushion_width = 18.0;
    p.max_cut_deg = 80.0;
    p.allow_bank = bank;
    p.max_bank_rails = bank ? 1 : 0;
    p.power_gain = 1.0;
    return p;
}

/* ============================ الاختبارات ============================ */

static void test_vectors(void)
{
    printf("\n== متجهات ==\n");
    CHECK(NEAR(na_len(na_v(3, 4)), 5.0, 1e-9), "طول (3,4) = 5");
    CHECK(NEAR(na_dist(na_v(0, 0), na_v(0, 100)), 100.0, 1e-9), "المسافة");
    na_vec n = na_norm(na_v(0, 7));
    CHECK(NEAR(n.x, 0.0, 1e-9) && NEAR(n.y, 1.0, 1e-9), "التطبيع");
    CHECK(NEAR(na_clamp(5, 0, 1), 1.0, 1e-9), "الحصر");
}

static void test_ghost(void)
{
    printf("\n== الكرة الوهمية ==\n");
    /* الكرة عند 600 والجيب عند 1000 → الوهمية تتراجع 2R */
    na_vec g = na_ghost_point(na_v(600, 250), na_v(1000, 250), 12.0);
    CHECK(NEAR(g.x, 576.0, 1e-6) && NEAR(g.y, 250.0, 1e-6), "وهمية أفقية = 576");
    /* من الأعلى */
    g = na_ghost_point(na_v(500, 300), na_v(500, 500), 12.0);
    CHECK(NEAR(g.x, 500.0, 1e-6) && NEAR(g.y, 276.0, 1e-6), "وهمية رأسية = 276");
}

static void test_blocked(void)
{
    printf("\n== الحجب ==\n");
    na_ball balls[3];
    balls[0] = mk(0, 0, 200, 250);
    balls[1] = mk(1, 1, 600, 250);
    balls[2] = mk(2, 1, 400, 250);
    CHECK(na_segment_blocked(na_v(200, 250), na_v(576, 250), balls, 3, -1, 1, 0.0) == 1,
          "كرة في المنتصف تحجب المسار");
    CHECK(na_segment_blocked(na_v(200, 250), na_v(576, 250), balls, 3, 0, 2, 0.0) == 0,
          "خط فوق الكرة مباشرة لا يُحجب");
    CHECK(na_segment_blocked(na_v(200, 250), na_v(300, 250), balls, 3, 0, 1, 0.0) == 0,
          "مسار قصير لا يُحجب");
}

static void test_direct_solve(void)
{
    printf("\n== ضربة مباشرة ==\n");
    na_table t = mk_table();
    na_params p = mk_params(0);
    na_ball balls[2];
    na_shot s;

    balls[0] = mk(0, 0, 200, 250);
    balls[1] = mk(1, 1, 600, 250);

    int ok = na_solve(&balls[0], balls, 2, &t, &p, NA_MODE_SAFE, 0, &s);
    CHECK(ok == 1, "وجد حل");
    CHECK(s.valid == 1, "الحل صالح");
    CHECK(s.target == 1, "الهدف كرة رقم 1");
    CHECK(NEAR(s.cut_deg, 0.0, 0.6), "القطع صفر (ضربة مستقيمة)");
    CHECK(s.power > 0.1 && s.power <= 1.0, "القوة داخل المدى");
    CHECK(s.confidence > 0.5, "الثقة عالية");
    CHECK(NEAR(s.ghost.x, 576.0, 1.0), "نقطة الوهمية صحيحة");
    CHECK(s.aim_dir.x > 0.9, "الاتجاه نحو اليمين");
}

static void test_blocked_no_solution(void)
{
    printf("\n== محجوب بدون بنك ==\n");
    na_table t = mk_table();
    na_params p = mk_params(0);
    na_ball balls[3];
    na_shot s;

    balls[0] = mk(0, 0, 200, 250);
    balls[1] = mk(1, 1, 600, 250);
    balls[2] = mk(2, 1, 400, 250);   /* سادّة */

    int ok = na_solve(&balls[0], balls, 3, &t, &p, NA_MODE_WILD, 0, &s);
    CHECK(ok == 0, "لا يوجد حل مباشر (البانك ممنوع)");
}

static void test_bank_solution(void)
{
    printf("\n== حل بالبنك ==\n");
    na_table t = mk_table();
    na_params p = mk_params(1);
    na_ball balls[3];
    na_shot s;

    balls[0] = mk(0, 0, 200, 250);
    balls[1] = mk(1, 1, 600, 250);
    balls[2] = mk(2, 1, 400, 250);

    int ok = na_solve(&balls[0], balls, 3, &t, &p, NA_MODE_WILD, 0, &s);
    CHECK(ok == 1, "وجد حل بالبنك");
    CHECK(s.bank == 1, "الحل عبر كوشن");
    CHECK(s.rail_count == 1, "نقطة كوشن مسجلة");
    CHECK(s.rail_points[0].y > 400.0 || s.rail_points[0].y < 100.0,
          "نقطة الكوشن قريبة من الحد");
}

static void test_power_monotonic(void)
{
    printf("\n== تدرّج القوة ==\n");
    na_table t = mk_table();
    na_params p = mk_params(0);
    double near_p = na_power_for(100, 100, &t, &p);
    double far_p  = na_power_for(800, 400, &t, &p);
    CHECK(far_p > near_p, "المسافة الأبعد = قوة أكبر");
    CHECK(near_p >= 0.14, "حد أدنى للقوة");
    CHECK(far_p <= 1.0, "حد أعلى للقوة");
}

static void test_predict_straight(void)
{
    printf("\n== توقع التوقف (مستقيم) ==\n");
    na_table t = mk_table();
    t.pocket_count = 0;            /* بدون جيوب لقياس المسافة فقط */
    na_vec pts[NA_MAX_PATH];
    na_vec stop;
    int rails = 0;
    double decel = 500.0, speed = 500.0;
    double expect = (speed * speed) / (2 * decel);   /* = 250 */

    na_predict_path(na_v(100, 250), na_v(speed, 0), &t, decel, 0,
                    NA_MAX_PATH, pts, &stop, &rails);
    CHECK(NEAR(stop.x, 100 + expect, 1.0), "مسافة التوقف = v²/2a");
    CHECK(NEAR(stop.y, 250, 1e-6), "لا انحراف جانبي");
    CHECK(rails == 0, "لم يلمس كوشن");
}

static void test_predict_rail(void)
{
    printf("\n== توقع التوقف (مع كوشن) ==\n");
    na_table t = mk_table();
    t.pocket_count = 0;
    na_vec pts[NA_MAX_PATH];
    na_vec stop;
    int rails = 0;
    na_predict_path(na_v(100, 250), na_v(2000, 0), &t, 300.0, 3,
                    NA_MAX_PATH, pts, &stop, &rails);
    CHECK(rails >= 1, "ارتطم بالكوشن");
    CHECK(stop.x <= 1000.0 + 1.0 && stop.x >= 0.0 - 1.0, "بقي داخل الطاولة");
}

static void test_predict_pocket(void)
{
    printf("\n== دخول الجيب ==\n");
    na_table t = mk_table();
    na_vec pts[NA_MAX_PATH];
    na_vec stop;
    int rails = 0;
    na_predict_path(na_v(800, 250), na_v(400, 0), &t, 60.0, 0,
                    NA_MAX_PATH, pts, &stop, &rails);
    CHECK(NEAR(stop.x, 1000.0, 2.0), "توقف عند الجيب");
}

static void test_group_filter(void)
{
    printf("\n== تصفية المجموعة ==\n");
    na_table t = mk_table();
    na_params p = mk_params(0);
    na_ball balls[4];
    na_shot s;

    balls[0] = mk(0, 0, 200, 250);
    balls[1] = mk(1, 1, 600, 250);   /* صلبة */
    balls[2] = mk(9, 2, 700, 400);   /* مخططة */

    p.max_cut_deg = 88.0;
    int ok = na_solve(&balls[0], balls, 3, &t, &p, NA_MODE_WILD, 2, &s);
    CHECK(ok == 1, "حل موجود للمخططة");
    CHECK(s.target == 9, "استهدف 9 وليس 1");
}

static void test_last_ball(void)
{
    printf("\n== ضربة الحافة على آخر كرة ==\n");
    na_table t = mk_table();
    na_params p = mk_params(0);
    na_ball balls[2];
    na_shot s;

    balls[0] = mk(0, 0, 200, 250);
    balls[1] = mk(8, 0, 600, 250);

    int ok = na_solve(&balls[0], balls, 2, &t, &p, NA_MODE_WILD, 0, &s);
    CHECK(ok == 1, "استهدف الكرة الأخيرة");
    CHECK(s.target == 8, "الهدف = 8");
}

static void test_decel_estimate(void)
{
    printf("\n== تقدير التباطؤ ==\n");
    double a = na_estimate_decel(500.0, 400.0, 0.1, 999.0);
    CHECK(NEAR(a, 1000.0, 1e-6), "a = Δv/Δt");
    CHECK(NEAR(na_estimate_decel(400.0, 500.0, 0.1, 999.0), 999.0, 1e-6),
          "تسارع → يرجع للقيمة الاحتياطية");
    CHECK(NEAR(na_estimate_decel(0.0, 0.0, 0.1, 999.0), 999.0, 1e-6),
          "سرعة صفر → احتياطي");
}

static void test_jitter(void)
{
    printf("\n== الارتجاف البشري ==\n");
    na_shot s;
    unsigned int seed = 12345u;
    int i;
    double max_dev = 0.0, max_powdev = 0.0;

    memset(&s, 0, sizeof(s));
    s.valid = 1;
    s.aim_dir = na_v(1, 0);
    s.power = 0.6;

    for (i = 0; i < 500; i++) {
        na_shot c = s;
        na_apply_human_jitter(&c, &seed);
        max_dev = fmax(max_dev, fabs(atan2(c.aim_dir.y, c.aim_dir.x)) * 180.0 / M_PI);
        max_powdev = fmax(max_powdev, fabs(c.power - 0.6));
        if (max_powdev < 0.001) max_powdev = 0.001;
    }
    CHECK(max_dev > 0.05, "الزاوية تتغير");
    CHECK(max_dev <= 1.11, "الانحراف <= 1.1 درجة");
    CHECK(max_powdev <= 0.026, "القوة تنحرف <= 4%");
    CHECK(NEAR(na_len(s.aim_dir), 1.0, 1e-9), "الاتجاه الأصلي لم يُعدّل");
}

static void test_colors(void)
{
    printf("\n== ألوان الكرات ==\n");
    double r, g, b;
    na_ball_color(1, &r, &g, &b);
    CHECK(r > 0.9 && g > 0.7 && b < 0.2, "الكرة 1 صفراء");
    na_ball_color(8, &r, &g, &b);
    CHECK(r < 0.2 && g < 0.2 && b < 0.2, "الكرة 8 سوداء");
    na_ball_color(3, &r, &g, &b);
    CHECK(r > 0.8 && g < 0.3, "الكرة 3 حمراء");
    na_ball_color(14, &r, &g, &b);
    CHECK(g > 0.5 && r < 0.3, "الكرة 14 خضراء");
}

static void test_modes_differ(void)
{
    printf("\n== فروق الأنماط ==\n");
    na_table t = mk_table();
    na_params p = mk_params(0);
    p.max_cut_deg = 88.0;
    na_ball balls[3];
    na_shot sw, ss;

    /* كرة بزاوية مائلة: الهدف يميل عن خط الجيب */
    balls[0] = mk(0, 0, 300, 250);
    balls[1] = mk(1, 1, 600, 250);
    balls[2] = mk(3, 1, 620, 330);

    int a = na_solve(&balls[0], balls, 3, &t, &p, NA_MODE_WILD, 0, &sw);
    int b = na_solve(&balls[0], balls, 3, &t, &p, NA_MODE_SAFE, 0, &ss);
    CHECK(a == 1 && b == 1, "النمطان أنتجا حلاً");
    if (a && b) {
        CHECK(sw.cut_deg <= ss.cut_deg + 1e-6, "الشرس يقبل زوايا قطع أكبر أو مساوية");
        CHECK(sw.power >= ss.power - 1e-6, "الشرس يستخدم قوة أكبر أو مساوية");
    }
}

int main(void)
{
    printf("==========================================\n");
    printf("  Nasser X Sari — اختبار محرك التصويب\n");
    printf("==========================================\n");

    test_vectors();
    test_ghost();
    test_blocked();
    test_direct_solve();
    test_blocked_no_solution();
    test_bank_solution();
    test_power_monotonic();
    test_predict_straight();
    test_predict_rail();
    test_predict_pocket();
    test_group_filter();
    test_last_ball();
    test_decel_estimate();
    test_jitter();
    test_colors();
    test_modes_differ();

    printf("\n------------------------------------------\n");
    printf("  نجح: %d   فشل: %d\n", g_pass, g_fail);
    printf("------------------------------------------\n");
    return g_fail == 0 ? 0 : 1;
}

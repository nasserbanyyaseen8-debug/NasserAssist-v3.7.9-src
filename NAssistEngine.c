/*
 * NAssistEngine.c — Nasser X Sari  ·  محرك التصويب والفيزياء
 * ----------------------------------------------------------
 * بلا أي اعتماد خارجي. C99.
 */
#include "NAssistEngine.h"
#include <math.h>
#include <string.h>

#define NA_EPS      1e-9
#define NA_PI       3.14159265358979323846

/* ============================ متجهات ============================ */

na_vec na_v(double x, double y) { na_vec r; r.x = x; r.y = y; return r; }

na_vec na_add(na_vec a, na_vec b) { return na_v(a.x + b.x, a.y + b.y); }
na_vec na_sub(na_vec a, na_vec b) { return na_v(a.x - b.x, a.y - b.y); }
na_vec na_scale(na_vec a, double k) { return na_v(a.x * k, a.y * k); }

double na_len(na_vec a) { return sqrt(a.x * a.x + a.y * a.y); }

double na_dist(na_vec a, na_vec b)
{
    double dx = a.x - b.x, dy = a.y - b.y;
    return sqrt(dx * dx + dy * dy);
}

na_vec na_norm(na_vec a)
{
    double l = na_len(a);
    if (l < NA_EPS) return na_v(0.0, 0.0);
    return na_v(a.x / l, a.y / l);
}

double na_dot(na_vec a, na_vec b) { return a.x * b.x + a.y * b.y; }

double na_clamp(double v, double lo, double hi)
{
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static na_vec na_perp(na_vec a) { return na_v(-a.y, a.x); }

/* ============================ تحليل المسار ============================ */

static double seg_point_dist2(na_vec p, na_vec q, na_vec c)
{
    na_vec v = na_sub(q, p);
    na_vec w = na_sub(c, p);
    double vv = na_dot(v, v);
    double t = 0.0;
    if (vv > NA_EPS) {
        t = na_dot(w, v) / vv;
        t = na_clamp(t, 0.0, 1.0);
    }
    na_vec closest = na_add(p, na_scale(v, t));
    na_vec d = na_sub(c, closest);
    return na_dot(d, d);
}

int na_segment_blocked(na_vec p, na_vec q,
                       const na_ball *balls, int n,
                       int skip_a, int skip_b,
                       double margin)
{
    int i;
    for (i = 0; i < n; i++) {
        double r;
        if (!balls[i].on_table) continue;
        if (i == skip_a || i == skip_b) continue;
        r = balls[i].radius + margin;
        if (seg_point_dist2(p, q, balls[i].pos) < r * r) return 1;
    }
    return 0;
}

/* أقل خلوص (مسافة سطحية) بين الخط والكرات الأخرى; سالب = مقطوع */
static double min_clearance(na_vec p, na_vec q,
                            const na_ball *balls, int n,
                            int skip_a, int skip_b)
{
    int i;
    double best = 1e18;
    for (i = 0; i < n; i++) {
        double d, c;
        if (!balls[i].on_table) continue;
        if (i == skip_a || i == skip_b) continue;
        d = sqrt(seg_point_dist2(p, q, balls[i].pos)) - balls[i].radius;
        c = d;
        if (c < best) best = c;
    }
    return (best == 1e18) ? 1e9 : best;
}

/* أي جيب تقع عليه النقطة (أو قريبة جداً)؟ */
static int pocket_at(const na_table *t, na_vec p)
{
    int i;
    for (i = 0; i < t->pocket_count; i++) {
        if (na_dist(p, t->pockets[i]) <= t->pocket_radius * 1.15) return i;
    }
    return -1;
}

/* يعيد 1 إذا وجد تقاطعاً مع الكوشن، ويكتب النقطة والنرمال */
static int next_rail_hit(const na_table *t, na_vec pos, na_vec dir,
                         double *out_t, na_vec *out_p, na_vec *out_n)
{
    double best = 1e18;
    na_vec bestp = pos, bestn = na_v(0, 0);
    int found = 0;

    if (dir.x > NA_EPS) {
        double d = (t->max.x - pos.x) / dir.x;
        if (d > NA_EPS && d < best) { best = d; bestp = na_add(pos, na_scale(dir, d));
                                     bestn = na_v(-1, 0); found = 1; }
    } else if (dir.x < -NA_EPS) {
        double d = (t->min.x - pos.x) / dir.x;
        if (d > NA_EPS && d < best) { best = d; bestp = na_add(pos, na_scale(dir, d));
                                     bestn = na_v(1, 0); found = 1; }
    }
    if (dir.y > NA_EPS) {
        double d = (t->max.y - pos.y) / dir.y;
        if (d > NA_EPS && d < best) { best = d; bestp = na_add(pos, na_scale(dir, d));
                                     bestn = na_v(0, -1); found = 1; }
    } else if (dir.y < -NA_EPS) {
        double d = (t->min.y - pos.y) / dir.y;
        if (d > NA_EPS && d < best) { best = d; bestp = na_add(pos, na_scale(dir, d));
                                     bestn = na_v(0, 1); found = 1; }
    }

    if (!found) return 0;
    *out_t = best;
    *out_p = bestp;
    *out_n = bestn;
    return 1;
}

/* هل تقطع القطعة فتحة جيب؟ يكتب أول نقطة دخول */
static int segment_pocket_hit(na_vec p, na_vec q, const na_table *t, na_vec *out)
{
    int i;
    for (i = 0; i < t->pocket_count; i++) {
        if (sqrt(seg_point_dist2(p, q, t->pockets[i])) <= t->pocket_radius) {
            na_vec v = na_sub(q, p);
            na_vec w = na_sub(t->pockets[i], p);
            double vv = na_dot(v, v);
            double s = 0.0;
            if (vv > NA_EPS) s = na_clamp(na_dot(w, v) / vv, 0.0, 1.0);
            *out = na_add(p, na_scale(v, s));
            return 1;
        }
    }
    return 0;
}

int na_predict_path(na_vec pos, na_vec vel,
                    const na_table *t, double decel,
                    int max_rails, int max_pts,
                    na_vec *pts, na_vec *stop, int *rails)
{
    int npts = 0, nr = 0;
    double speed, remain;
    na_vec dir;

    if (pts && max_pts > 0) pts[npts++] = pos;

    speed = na_len(vel);
    if (speed < NA_EPS || decel <= NA_EPS) {
        if (pts && max_pts > 0) pts[0] = pos;
        if (stop) *stop = pos;
        if (rails) *rails = 0;
        return npts;
    }
    dir = na_scale(vel, 1.0 / speed);
    remain = (speed * speed) / (2.0 * decel);

    while (remain > NA_EPS && npts < max_pts - 1) {
        double t_hit = 0.0;
        na_vec hitp = pos, nrm = na_v(0, 0);

        if (nr >= max_rails || !next_rail_hit(t, pos, dir, &t_hit, &hitp, &nrm)) {
            na_vec endp = na_add(pos, na_scale(dir, remain));
            na_vec hp;
            if (segment_pocket_hit(pos, endp, t, &hp)) endp = hp;
            if (pts) pts[npts++] = endp;
            pos = endp;
            remain = 0.0;
            break;
        }

        if (t_hit >= remain) {
            na_vec endp = na_add(pos, na_scale(dir, remain));
            na_vec hp;
            if (segment_pocket_hit(pos, endp, t, &hp)) endp = hp;
            if (pts) pts[npts++] = endp;
            pos = endp;
            remain = 0.0;
            break;
        }

        /* وصل الكوشن */
        pos = hitp;
        nr++;
        {
            int pk = pocket_at(t, hitp);
            if (pts) pts[npts++] = hitp;
            if (pk >= 0) { remain = 0.0; break; }   /* دخل الجيب */
        }
        remain -= t_hit;
        /* انعكاس */
        {
            double dn = na_dot(dir, nrm);
            dir = na_sub(dir, na_scale(nrm, 2.0 * dn));
            dir = na_norm(dir);
        }
        remain *= 0.55;             /* فقدان طاقة عند الكوشن */
    }

    if (stop) *stop = pos;
    if (rails) *rails = nr;
    return npts;
}

na_vec na_predict_stop(na_vec pos, na_vec dir, double speed,
                       const na_table *t, double decel, int max_rails)
{
    na_vec pts[NA_MAX_PATH];
    na_vec stop = pos;
    int rails = 0;
    na_vec d = na_norm(dir);
    na_predict_path(pos, na_scale(d, speed), t, decel, max_rails,
                    NA_MAX_PATH, pts, &stop, &rails);
    return stop;
}

double na_estimate_decel(double v_prev, double v_now, double dt, double fallback)
{
    double a;
    if (dt <= NA_EPS) return fallback;
    if (v_prev <= NA_EPS) return fallback;
    if (v_now >= v_prev) return fallback;         /* تسارع أو ضربة جديدة */
    a = (v_prev - v_now) / dt;
    if (!(a > 0.0) || a > 1e7) return fallback;
    return a;
}

/* ============================ التصويب ============================ */

na_vec na_ghost_point(na_vec ball, na_vec pocket, double R)
{
    na_vec d = na_sub(pocket, ball);
    na_vec u = na_norm(d);
    return na_sub(ball, na_scale(u, 2.0 * R));
}

double na_power_for(double dist_cue, double dist_obj,
                    const na_table *t, const na_params *p)
{
    double diag = na_dist(t->min, t->max);
    double need, ratio;
    if (diag < NA_EPS) diag = 1.0;
    need = dist_cue + 0.62 * dist_obj;
    ratio = need / (diag * 0.92);
    ratio = pow(na_clamp(ratio, 0.0, 4.0), 0.70);
    ratio *= (p && p->power_gain > NA_EPS) ? p->power_gain : 1.0;
    return na_clamp(ratio, 0.14, 1.0);
}

/* انعكاس نقطة حول كوشن (المحور x أو y) */
static na_vec mirror_point(na_vec p, int rail, const na_table *t)
{
    switch (rail) {
        case 0: return na_v(2.0 * t->min.x - p.x, p.y);  /* يسار  */
        case 1: return na_v(2.0 * t->max.x - p.x, p.y);  /* يمين  */
        case 2: return na_v(p.x, 2.0 * t->min.y - p.y);  /* تحت   */
        default:return na_v(p.x, 2.0 * t->max.y - p.y);  /* فوق   */
    }
}

/* نقطة تقاطع القطعة مع مستوى الكوشن */
static int segment_rail_cross(na_vec p, na_vec q, int rail,
                              const na_table *t, na_vec *out)
{
    double s;
    na_vec d = na_sub(q, p);

    if (rail == 0 || rail == 1) {
        double x = (rail == 0) ? t->min.x : t->max.x;
        if (fabs(d.x) < NA_EPS) return 0;
        s = (x - p.x) / d.x;
    } else {
        double y = (rail == 2) ? t->min.y : t->max.y;
        if (fabs(d.y) < NA_EPS) return 0;
        s = (y - p.y) / d.y;
    }
    if (s < 0.0 || s > 1.0) return 0;
    *out = na_add(p, na_scale(d, s));
    return 1;
}

/* هل الكرة قانونية للاعب؟ */
static int ball_is_legal(const na_ball *b, int group, int group_remaining)
{
    if (!b->on_table || b->number <= 0) return 0;
    if (b->number == 8) return group_remaining ? 0 : 1;
    if (group == 0) return 1;
    return b->classification == group;
}

static double score_shot(double cut, double travel_cue, double travel_obj,
                         int bank, int thin, double diag, int mode)
{
    double ref = (diag > NA_EPS) ? diag : 1.0;
    double s;
    double w_cut, w_cue, w_obj, w_bank;

    switch (mode) {
        case NA_MODE_WILD:  w_cut = 0.55; w_cue = 55.0; w_obj = 26.0; w_bank = 14.0; break;
        case NA_MODE_SAFE:  w_cut = 2.10; w_cue = 70.0; w_obj = 34.0; w_bank = 55.0; break;
        default:            w_cut = 1.30; w_cue = 62.0; w_obj = 30.0; w_bank = 30.0; break;
    }

    s = cut * w_cut
      + (travel_cue / ref) * w_cue
      + (travel_obj / ref) * w_obj
      + bank * w_bank;

    if (thin) s += (mode == NA_MODE_WILD) ? 3.0 : 12.0;
    if (mode == NA_MODE_SAFE) {
        if (cut > 55.0) s += (cut - 55.0) * 2.0;
    }
    return s;
}

static double confidence_of(double cut, double travel_cue, double travel_obj,
                            double clearance, double diag)
{
    double ref = (diag > NA_EPS) ? diag : 1.0;
    double c_cut, c_dist, c_clear;
    c_cut   = na_clamp(1.0 - cut / 92.0, 0.0, 1.0);
    c_dist  = na_clamp(1.0 - (travel_cue + 0.5 * travel_obj) / (ref * 1.55), 0.0, 1.0);
    c_clear = na_clamp(clearance / (ref * 0.05), 0.0, 1.0);
    return na_clamp(0.52 * c_cut + 0.30 * c_dist + 0.18 * c_clear, 0.0, 1.0);
}

/* يقيّم مرشحاً واحداً ويحدّث أفضل حل */
static void consider(const na_ball *cue, const na_ball *balls, int n, int cue_idx,
                     const na_table *t, const na_params *p,
                     int mode, int i, int pocket, int bank, int rail,
                     double *best_score, na_shot *best)
{
    double R = cue->radius > NA_EPS ? cue->radius : 1.0;
    na_vec ballp = balls[i].pos;
    na_vec pocketp = t->pockets[pocket];
    na_vec ghost, ghost_target, aim, u;
    double al, cut, dotv, diag, score, conf, clearance, power;
    double travel_obj, travel_cue;
    int thin = 0;
    na_vec rail_pt = na_v(0, 0);

    ghost = na_ghost_point(ballp, pocketp, R);

    if (bank) {
        na_vec mir = mirror_point(ghost, rail, t);
        /* القطعة من الكرة البيضاء إلى النقطة المرآة يجب أن تقطع الكوشن */
        if (!segment_rail_cross(cue->pos, mir, rail, t, &rail_pt)) return;
        ghost_target = mir;
    } else {
        ghost_target = ghost;
    }

    aim = na_sub(ghost_target, cue->pos);
    al = na_len(aim);
    if (al < R * 0.6) return;

    /* هل المسار حر؟ */
    if (na_segment_blocked(cue->pos,
                           bank ? rail_pt : ghost,
                           balls, n, cue_idx, i, R * 0.02)) return;

    if (bank) {
        if (na_segment_blocked(rail_pt, ghost, balls, n, cue_idx, i, R * 0.02)) return;
    }

    /* مسار كرة الهدف إلى الجيب */
    u = na_norm(na_sub(pocketp, ballp));
    travel_obj = na_dist(ballp, pocketp);
    travel_cue = (bank ? na_dist(cue->pos, rail_pt) + na_dist(rail_pt, ghost) : al);

    if (na_segment_blocked(ballp, pocketp, balls, n, i, -1, R * 0.03)) return;

    /* زاوية القطع */
    dotv = na_dot(na_norm(aim), u);
    dotv = na_clamp(dotv, -1.0, 1.0);
    cut = acos(dotv) * 180.0 / NA_PI;
    if (cut > p->max_cut_deg) return;

    /* قصيرة جداً إلى الجيب؟ */
    if (travel_obj > na_dist(t->min, t->max) * 0.98) return;

    /* ضربة الحافة الداخلية: نُزيح نقطة التلامس قليلاً نحو جهة الجيب */
    if (!bank && p->allow_thin && cut > 52.0 && mode == NA_MODE_WILD) {
        na_vec side = na_perp(u);
        double sgn = (na_dot(side, na_norm(aim)) >= 0.0) ? 1.0 : -1.0;
        ghost = na_add(ghost, na_scale(side, sgn * R * 0.16));
        aim = na_sub(ghost, cue->pos);
        al = na_len(aim);
        if (al > NA_EPS) {
            dotv = na_clamp(na_dot(na_norm(aim), u), -1.0, 1.0);
            cut = acos(dotv) * 180.0 / NA_PI;
            thin = 1;
        }
    }

    diag = na_dist(t->min, t->max);
    score = score_shot(cut, travel_cue, travel_obj, bank, thin, diag, mode);

    /* في الوضع الآمن نرفض أي شيء غير موثوق */
    if (mode == NA_MODE_SAFE && cut > 64.0) return;
    if (mode == NA_MODE_HUMAN && cut > 72.0) return;

    if (score >= *best_score) return;

    if (bank) {
        double c1 = min_clearance(cue->pos, rail_pt, balls, n, cue_idx, i);
        double c2 = min_clearance(rail_pt, ghost, balls, n, cue_idx, i);
        clearance = (c1 < c2) ? c1 : c2;
    } else {
        clearance = min_clearance(cue->pos, ghost, balls, n, cue_idx, i);
    }
    if (clearance < 0.0) return;

    conf = confidence_of(cut, travel_cue, travel_obj, clearance, diag);
    power = na_power_for(travel_cue, travel_obj, t, p);

    if (mode == NA_MODE_SAFE) {
        power = na_clamp(power * 0.94 + 0.04, 0.0, 0.97);
    } else if (mode == NA_MODE_WILD) {
        power = na_clamp(power * 1.02 + 0.06, 0.0, 1.0);
    } else {
        power = na_clamp(power * 0.97 + 0.02, 0.0, 0.94);
    }

    *best_score = score;
    memset(best, 0, sizeof(*best));
    best->valid      = 1;
    best->target     = balls[i].number;
    best->pocket     = pocket;
    best->aim_dir    = na_norm(aim);
    best->ghost      = ghost;
    best->cut_deg    = cut;
    best->power      = power;
    best->score      = score;
    best->confidence = conf;
    best->bank       = bank;
    best->rail_count = bank ? 1 : 0;
    if (bank) best->rail_points[0] = rail_pt;
    best->thin_cut   = thin;
    best->travel_cue = travel_cue;
    best->travel_obj = travel_obj;

    if (thin) {
        na_vec side = na_perp(u);
        double sgn = (na_dot(side, na_norm(aim)) >= 0.0) ? 1.0 : -1.0;
        best->english_x = sgn * 0.22;
        best->english_y = 0.0;
    }

}

int na_solve(const na_ball *cue,
             const na_ball *balls, int n_balls,
             const na_table *t,
             const na_params *p,
             int mode,
             int group,
             na_shot *out)
{
    int i, pk, rail;
    double best_score = 1e18;
    int group_remaining = 0;
    int cue_idx;

    if (!cue || !balls || !t || !p || !out) return 0;
    if (t->pocket_count <= 0 || n_balls <= 0) return 0;

    memset(out, 0, sizeof(*out));

    cue_idx = -1;
    for (i = 0; i < n_balls; i++) {
        if (&balls[i] == cue) { cue_idx = i; break; }
    }

    if (group != 0) {
        for (i = 0; i < n_balls; i++) {
            if (balls[i].on_table && balls[i].number > 0 && balls[i].number != 8
                && balls[i].classification == group) group_remaining++;
        }
    }

    /* ---------- 1) الضربات المباشرة ---------- */
    for (i = 0; i < n_balls; i++) {
        if (!ball_is_legal(&balls[i], group, group_remaining)) continue;
        for (pk = 0; pk < t->pocket_count; pk++) {
            consider(cue, balls, n_balls, cue_idx, t, p, mode, i, pk, 0, -1,
                     &best_score, out);
        }
    }

    /* ---------- 2) البنك (كوشن واحد) ---------- */
    if (p->allow_bank && (!out->valid || mode == NA_MODE_WILD) && p->max_bank_rails >= 1) {
        for (rail = 0; rail < 4; rail++) {
            for (i = 0; i < n_balls; i++) {
                if (!ball_is_legal(&balls[i], group, group_remaining)) continue;
                for (pk = 0; pk < t->pocket_count; pk++) {
                    consider(cue, balls, n_balls, cue_idx, t, p, mode, i, pk, 1, rail,
                             &best_score, out);
                }
            }
        }
    }

    return out->valid;
}

/* يضيف ارتجافاً بشرياً: زاوية ±1.1° وقوة ±4% */
void na_apply_human_jitter(na_shot *shot, unsigned int *seed)
{
    unsigned int s;
    double jr, jp, ca, sa, ang;

    if (!shot || !shot->valid || !seed) return;
    s = *seed;
    s ^= s << 13; s ^= s >> 17; s ^= s << 5;
    *seed = s;

    jr = ((double)(s & 0xFFFF) / 65535.0) * 2.0 - 1.0;   /* -1..1 */
    s ^= s << 13; s ^= s >> 17; s ^= s << 5;
    *seed = s;
    jp = ((double)(s & 0xFFFF) / 65535.0) * 2.0 - 1.0;

    ang = jr * (1.1 * NA_PI / 180.0);
    ca = cos(ang); sa = sin(ang);
    {
        na_vec d = shot->aim_dir;
        shot->aim_dir = na_v(d.x * ca - d.y * sa, d.x * sa + d.y * ca);
    }
    shot->power = na_clamp(shot->power * (1.0 + jp * 0.04), 0.08, 1.0);
}

/* ألوان كرات البلياردو القياسية */
void na_ball_color(int number, double *r, double *g, double *b)
{
    double c[3] = { 0.95, 0.95, 0.95 };
    switch (number) {
        case 1: case 9:  c[0]=1.00; c[1]=0.84; c[2]=0.10; break; /* أصفر  */
        case 2: case 10: c[0]=0.10; c[1]=0.36; c[2]=0.85; break; /* أزرق  */
        case 3: case 11: c[0]=0.90; c[1]=0.16; c[2]=0.14; break; /* أحمر  */
        case 4: case 12: c[0]=0.55; c[1]=0.20; c[2]=0.72; break; /* بنفسجي */
        case 5: case 13: c[0]=1.00; c[1]=0.50; c[2]=0.05; break; /* برتقالي */
        case 6: case 14: c[0]=0.10; c[1]=0.62; c[2]=0.28; break; /* أخضر  */
        case 7: case 15: c[0]=0.62; c[1]=0.10; c[2]=0.18; break; /* عنابي */
        case 8:          c[0]=0.10; c[1]=0.10; c[2]=0.10; break; /* أسود  */
        default:         c[0]=0.97; c[1]=0.97; c[2]=0.97; break; /* بيضاء */
    }
    if (r) *r = c[0];
    if (g) *g = c[1];
    if (b) *b = c[2];
}

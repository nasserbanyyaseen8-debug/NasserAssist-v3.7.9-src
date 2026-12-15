/* aim_core.c — 台面几何瞄准核心实现 */
#include "aim_core.h"
#include <math.h>

#define AIM_EPS 1e-9

static double vlen(double x, double y) { return sqrt(x * x + y * y); }

/* 点到线段的最短距离平方 */
static double seg_point_d2(vec2 p, vec2 q, vec2 c)
{
    double vx = q.x - p.x, vy = q.y - p.y;
    double wx = c.x - p.x, wy = c.y - p.y;
    double vv = vx * vx + vy * vy;
    double t = 0.0;
    if (vv > AIM_EPS) {
        t = (wx * vx + wy * vy) / vv;
        if (t < 0.0) t = 0.0;
        if (t > 1.0) t = 1.0;
    }
    {
        double dx = c.x - (p.x + t * vx);
        double dy = c.y - (p.y + t * vy);
        return dx * dx + dy * dy;
    }
}

int aim_segment_blocked(vec2 p, vec2 q, const aim_ball *balls, int n, int skip_a, int skip_b)
{
    int i;
    for (i = 0; i < n; i++) {
        double d2, r;
        if (!balls[i].on_table) continue;
        if (i == skip_a || i == skip_b) continue;
        r = balls[i].radius;
        d2 = seg_point_d2(p, q, balls[i].pos);
        if (d2 < (r + r) * (r + r) * 0.94) return 1; /* 0.94: 允许极薄的"擦球"通过 */
    }
    return 0;
}

int aim_best(const aim_ball *cue,
             const aim_ball *balls, int n_balls,
             const vec2 *pockets, int n_pockets,
             double pocket_radius,
             aim_result *out)
{
    int i, p;
    int found = 0;
    double best = 1e18;
    double R = cue->radius > AIM_EPS ? cue->radius : 1.0;

    if (!cue || !balls || !pockets || !out) return 0;
    out->valid = 0;

    for (i = 0; i < n_balls; i++) {
        double bx, by;
        if (!balls[i].on_table || balls[i].number <= 0) continue; /* 跳过母球 */
        bx = balls[i].pos.x;
        by = balls[i].pos.y;

        for (p = 0; p < n_pockets; p++) {
            double dx = pockets[p].x - bx;
            double dy = pockets[p].y - by;
            double dl = vlen(dx, dy);
            double ux, uy, gx, gy, ax, ay, al, cut, travel, score, dotv;

            if (dl < AIM_EPS) continue;
            ux = dx / dl;
            uy = dy / dl;

            /* 幽灵球中心:目标球中心沿"目标球->袋口"反方向退 2R */
            gx = bx - ux * 2.0 * R;
            gy = by - uy * 2.0 * R;

            ax = gx - cue->pos.x;
            ay = gy - cue->pos.y;
            al = vlen(ax, ay);
            if (al < AIM_EPS) continue;

            if (aim_segment_blocked(cue->pos, (vec2){gx, gy}, balls, n_balls, -1, i)) continue;

            dotv = (ax / al) * ux + (ay / al) * uy;
            if (dotv > 1.0) dotv = 1.0;
            if (dotv < -1.0) dotv = -1.0;
            cut = acos(dotv) * 180.0 / M_PI;
            if (cut > 82.0) continue;              /* 切角过大,物理上不可行 */
            if (dl > pocket_radius * 14.0) continue;

            travel = al;
            score = cut * 1.0 + travel / 900.0 + dl / 2600.0;
            if (score < best) {
                best = score;
                found = 1;
                out->valid = 1;
                out->target_number = balls[i].number;
                out->pocket_index = p;
                out->ghost.x = gx;
                out->ghost.y = gy;
                out->dir_x = ax / al;
                out->dir_y = ay / al;
                out->cut_deg = cut;
                out->travel = travel;
                out->score = score;
            }
        }
    }
    return found;
}

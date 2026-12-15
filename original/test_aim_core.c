/* test_aim_core.c — 几何引擎单元测试:gcc -O2 -o test_aim test_aim_core.c test_aim_core.c */
#include "aim_core.h"
#include <math.h>
#include <stdio.h>

static int fails = 0;

#define CHECK(cond, msg) do { \
    if (!(cond)) { printf("FAIL: %s\n", msg); fails++; } \
    else { printf("ok  : %s\n", msg); } \
} while (0)

/* 台面物理坐标:按 dump 的 MCRect 习惯,原点左上,宽 2400 高 1200(仅用于测试) */
static const double W = 2400.0, H = 1200.0;
static const double R = 20.0;

static vec2 P[6] = {
    {0, 0}, {W / 2, 0}, {W, 0},
    {0, H}, {W / 2, H}, {W, H}
};

static aim_ball ball(int n, double x, double y)
{
    aim_ball b;
    b.number = n; b.classification = 1; b.on_table = 1;
    b.pos.x = x; b.pos.y = y; b.radius = R;
    return b;
}

int main(void)
{
    aim_result r;
    aim_ball balls[4];
    aim_ball cue = ball(0, W / 2, H - 300);

    /* 用例 1:目标球正对着顶中袋,母球在正下方 -> 应选中袋、切角≈0 */
    balls[0] = ball(3, W / 2, 200);
    balls[1] = ball(9, 300, 800);
    balls[2] = ball(12, 2100, 900);
    balls[3] = balls[2];
    CHECK(aim_best(&cue, balls, 3, P, 6, R, &r) == 1, "用例1:找到解");
    CHECK(r.valid == 1, "用例1:valid 置位");
    CHECK(r.target_number == 3, "用例1:选中 3 号球");
    CHECK(r.pocket_index == 1, "用例1:选中顶中袋");
    CHECK(fabs(r.cut_deg) < 1.0, "用例1:切角接近 0 度");
    CHECK(fabs(r.dir_x) < 0.05 && r.dir_y < 0.0, "用例1:出杆方向朝上");

    /* 用例 2:母球与袋口之间夹着一颗挡球 -> 必须换目标/袋口或拒绝 */
    {
        aim_ball block[3];
        block[0] = ball(3, W / 2, 900);   /* 挡在母球与 3 号球之间 */
        block[1] = ball(5, 20, H - 30);   /* 贴左下角袋的球 */
        block[2] = ball(7, W - 20, 60);   /* 贴右上角袋的球 */
        cue.pos.x = W / 2; cue.pos.y = H - 60;
        CHECK(aim_best(&cue, block, 3, P, 6, R, &r) == 1, "用例2:仍能找到解");
        CHECK(r.target_number != 3 || r.pocket_index != 1, "用例2:未被挡球挡死的解");
    }

    /* 用例 3:全部球都在台面外 -> 无解 */
    {
        aim_ball none[1];
        none[0] = ball(4, 100, 100);
        none[0].on_table = 0;
        CHECK(aim_best(&cue, none, 1, P, 6, R, &r) == 0, "用例3:无解返回 0");
    }

    /* 用例 4:遮挡检测函数本身 */
    {
        aim_ball one[1];
        one[0] = ball(6, W / 2, 500);
        CHECK(aim_segment_blocked((vec2){W / 2, 1000}, (vec2){W / 2, 100}, one, 1, -1, -1) == 1,
              "用例4:直线穿过球 -> 阻挡");
        CHECK(aim_segment_blocked((vec2){100, 1000}, (vec2){100, 100}, one, 1, -1, -1) == 0,
              "用例4:远离球 -> 不阻挡");
    }

    /* 用例 5:袋口半径参数不影响死球判定(只用于距离过滤) */
    {
        aim_ball b[1];
        b[0] = ball(2, W / 2, 150);
        CHECK(aim_best(&cue, b, 1, P, 6, R, &r) == 1, "用例5:近袋球可解");
        printf("     best: target=%d pocket=%d cut=%.2f travel=%.1f score=%.3f\n",
               r.target_number, r.pocket_index, r.cut_deg, r.travel, r.score);
    }

    printf(fails ? "\n%d 项失败\n" : "\n全部通过\n", fails);
    return fails ? 1 : 0;
}

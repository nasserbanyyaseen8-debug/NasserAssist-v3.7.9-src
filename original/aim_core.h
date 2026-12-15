/* aim_core.h — 8 Ball Pool 台面几何瞄准核心(纯 C,无平台依赖) */
#ifndef AIM_CORE_H
#define AIM_CORE_H

typedef struct { double x, y; } vec2;

typedef struct {
    int    number;      /* 球号,0 = 母球 */
    int    classification;
    int    on_table;    /* 1 = 仍在台面 */
    vec2   pos;
    double radius;
} aim_ball;

typedef struct {
    int   valid;
    int   target_number;
    int   pocket_index;
    vec2  ghost;        /* 幽灵球中心(母球应到达的位置) */
    double dir_x, dir_y;/* 母球出杆单位方向 */
    double cut_deg;     /* 切角,0 = 正对 */
    double travel;      /* 母球行进距离 */
    double score;       /* 越小越优 */
} aim_result;

/* 返回 1 表示找到可行解。allow_bank 暂未实现库边解。 */
int aim_best(const aim_ball *cue,
             const aim_ball *balls, int n_balls,
             const vec2 *pockets, int n_pockets,
             double pocket_radius,
             aim_result *out);

/* 线段 p->q 是否被半径 r 的圆(balls 中 on_table 且非 skip 索引)阻挡 */
int aim_segment_blocked(vec2 p, vec2 q, const aim_ball *balls, int n, int skip_a, int skip_b);

#endif

//
//  Tweak.xm — Nasser X Sari
//  8 Ball Pool · Autoplay + Aim Assist + Gold Menu
//  ------------------------------------------------------------
//  يعتمد على Theos / Logos.  البناء:
//      make package
//  ------------------------------------------------------------

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <math.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>

#import "NAssistConfig.h"
#import "NAOverlay.h"
#import "NAMenu.h"
#include "NAssistEngine.h"

/* =====================================================================
 *  1) خريطة الذاكرة (offset = raw & 0x0FFFFFFF)
 * ===================================================================== */

#define GM_TABLE             0x430
#define GM_VISUAL_CUE        0x500
#define GM_SHOT_ID           0x684
#define GM_AIM_QUEUE         0x698

#define T_BALLS              0x498
#define T_BALLS_POTTED       0x4A0
#define T_BOUNDS             0x5D0
#define T_POCKETS            0x798

#define B_PHYS               0x020
#define B_CLASSIFICATION     0x0A8
#define B_STATE              0x0AC
#define B_NUMBER             0x0B0

#define VC_TABLE             0x3E0
#define VC_POWER             0x3F0
#define VC_ENABLED           0x3FF
#define VC_AIM_ENABLED       0x405

#define PHYS_POS_X           0x00
#define PHYS_POS_Y           0x08
#define PHYS_VEL_X           0x10
#define PHYS_VEL_Y           0x18
#define PHYS_RADIUS          0x20

typedef struct { double v; } MCNumber;
typedef struct { double x; double y; } MCNumberPoint;

/* =====================================================================
 *  2) واجهات اللعبة (نستخدم أسماء بديلة لتجنّب التعارض)
 * ===================================================================== */

@interface PoolBallLike : NSObject
- (BOOL)onTable;
- (BOOL)isMoving;
- (double)renderedDiameter;
- (MCNumberPoint)position;
- (MCNumberPoint)velocity;
- (MCNumber)radius;
@end

@interface PoolTableLike : NSObject
- (NSArray *)balls;
- (id)getCueBall;
- (id)getObjectBall;
- (CGPoint)getPositionForPocket:(unsigned long long)index;
@end

@interface VisualCueLike : NSObject
- (MCNumber)getAngleFromPoint:(CGPoint)point;
- (MCNumber)aimAngle;
- (void)setAimAngle:(MCNumber)angle;
- (void)setPower:(MCNumber)power;
- (MCNumber)power;
- (BOOL)enabled;
- (BOOL)aimEnabled;
- (void)setInputStart:(BOOL)v;
- (void)setInputActive:(BOOL)v;
- (void)touchesEnded:(NSSet *)touches;
- (void)simulateDragWithDistance:(MCNumber)distance;
- (CGPoint)convertDeviceToTableCoordinates:(CGPoint)p;
- (void)lockAim;
- (void)unlockAim;
@end

@interface GameManagerLike : NSObject
- (BOOL)isWaitingForPlayerShot;
- (void)addAngleAimEventToQueue:(MCNumber)angle;
- (void)addPowerAimEventToQueue:(MCNumber)power;
- (void)flushAimEvents;
- (void)clearAimEvents;
@end

/* =====================================================================
 *  3) حالة عامة
 * ===================================================================== */

static __unsafe_unretained GameManagerLike *gGM = nil;
static __unsafe_unretained VisualCueLike    *gVC = nil;

typedef NS_ENUM(NSInteger, NAState) {
    NAStateIdle = 0,
    NAStateArm,        /* حل جاهز، ننتظر لحظة قبل التطبيق */
    NAStateRelease,    /* تم توجيه التصويب، ننتظر لحظة قبل الإطلاق */
    NAStateCooling     /* أُطلقت الضربة، ننتظر انتهاء الرمية */
};

static NAState  gState        = NAStateIdle;
static double   gNextActionAt = 0.0;
static na_shot  gCurrentShot;
static BOOL     gHasShot      = NO;
static int      gFireRetries  = 0;
static uint32_t gLastShotId   = 0;
static double   gDecel        = 0.0;
static double   gPrevCueSpeed = 0.0;
static double   gPrevTick     = 0.0;
static double   gAccum        = 0.0;
static BOOL     gInTick       = NO;     /* حارس إعادة الدخول ضد التجميد */
static BOOL     gWasMoving    = NO;     /* آخر حالة حركة (للتحديث السلس) */
static double   gLastTickAt   = 0.0;
static long     gLastSolveHash = 0;
static double   gLastSolveAt   = 0.0;

static int      gFlashColor[NA_MAX_POCKETS];
static double   gFlashTime[NA_MAX_POCKETS];
static int      gTargetBall   = -1;
static int      gTargetPocket = -1;

/* =====================================================================
 *  4) قراءة الذاكرة
 * ===================================================================== */

/* قراءة ذاكرة آمنة عبر vm_read_overwrite (أسلوب KAlert):
 * ترجع فشلاً بدل EXC_BAD_ACCESS عند أي عنوان غير صالح. */
static inline BOOL NAMemCopy(void *dst, const void *src, size_t len)
{
    vm_size_t outLen = 0;
    kern_return_t kr;
    if (!dst || !src || len == 0) return NO;
    kr = vm_read_overwrite(mach_task_self(), (vm_address_t)src, (vm_size_t)len,
                            (vm_address_t)dst, &outLen);
    return (kr == KERN_SUCCESS && outLen == (vm_size_t)len) ? YES : NO;
}

static inline id NAObjAt(id obj, size_t off)
{
    void *base, *v = NULL;
    if (!obj) return nil;
    base = (__bridge void *)obj;
    if (!NAMemCopy(&v, (char *)base + off, sizeof(void *))) return nil;
    if (!v) return nil;
    return (__bridge id)v;
}

static inline double NADblAt(void *base, size_t off)
{
    double v = 0.0;
    if (!NAMemCopy(&v, (char *)base + off, sizeof(double))) return 0.0;
    return v;
}

static inline int32_t NAS32At(void *base, size_t off)
{
    int32_t v = 0;
    if (!NAMemCopy(&v, (char *)base + off, sizeof(int32_t))) return 0;
    return v;
}

static inline uint32_t NAU32At(void *base, size_t off)
{
    uint32_t v = 0;
    if (!NAMemCopy(&v, (char *)base + off, sizeof(uint32_t))) return 0;
    return v;
}

/* =====================================================================
 *  5) تحويل إحداثيات الطاولة ↔ الشاشة
 * ===================================================================== */

typedef struct {
    double a, b, c, d;     /* معكوس المصفوفة */
    double ox, oy;         /* نقطة الأصل */
    double scale;          /* نقاط الشاشة لكل وحدة طاولة */
    double sx, sy;         /* معايرة إحداثيات الجهاز إلى نافذة الرسم */
    double ox2, oy2;
    int    valid;
} NAProj;

static NAProj gProj;
static double gProjAt = 0.0;

/* حالة التشخيص المعروضة في القائمة (stage: 0=off 1=noVC 2=noTable 3=collectFail 4=ok) */
static long   gDbgTicks = 0;
static int    gDbgStage = 0;
static int    gDbgBalls = 0;
static double gDbgProjScale = 0.0;
static double gDbgCueX = -1.0, gDbgCueY = -1.0;
static double gDbgWinW = 0.0, gDbgWinH = 0.0;
static double gDbgTickMs = 0.0;
static int    gSkipTicks = 0;          /* تخطي تكيفي عند بطء التحديث (أسلوب المرفق) */
static CGPoint gAimPtTable;            /* نقطة تصويب اللمس الأخيرة بإحداثيات الطاولة */
static double gAimUntil = 0.0;
static BOOL   gAimOK = NO;

extern "C" NSString *NAGetDebugStatus(void)
{
    return [NSString stringWithFormat:@"ticks:%ld st:%d balls:%d proj:%d scale:%.3f cue:(%.0f,%.0f) win:(%.0fx%.0f) ms:%.1f",
            gDbgTicks, gDbgStage, gDbgBalls, gProj.valid,
            gDbgProjScale, gDbgCueX, gDbgCueY, gDbgWinW, gDbgWinH, gDbgTickMs];
}

static NAProj NAMakeProj(VisualCueLike *vc)
{
    NAProj p;
    memset(&p, 0, sizeof(p));
    p.sx = 1.0;
    p.sy = 1.0;
    if (!vc) return p;

    @try {
        CGPoint t0 = [vc convertDeviceToTableCoordinates:CGPointMake(0.0, 0.0)];
        CGPoint t1 = [vc convertDeviceToTableCoordinates:CGPointMake(100.0, 0.0)];
        CGPoint t2 = [vc convertDeviceToTableCoordinates:CGPointMake(0.0, 100.0)];

        double m00 = (t1.x - t0.x) / 100.0;
        double m01 = (t2.x - t0.x) / 100.0;
        double m10 = (t1.y - t0.y) / 100.0;
        double m11 = (t2.y - t0.y) / 100.0;
        double det = m00 * m11 - m01 * m10;

        if (fabs(det) < 1e-12) return p;

        p.a =  m11 / det;
        p.b = -m01 / det;
        p.c = -m10 / det;
        p.d =  m00 / det;
        p.ox = t0.x;
        p.oy = t0.y;
        p.scale = sqrt(fabs(p.a * p.d - p.b * p.c));
        p.valid = (p.scale > 1e-9 && isfinite(p.scale)) ? 1 : 0;
    } @catch (__unused NSException *e) {
        p.valid = 0;
    }
    return p;
}

static CGPoint NAProject(const NAProj *p, na_vec w)
{
    double dx = w.x - p->ox;
    double dy = w.y - p->oy;
    double x = p->a * dx + p->b * dy;
    double y = p->c * dx + p->d * dy;
    double sx, sy;
    if (!isfinite(x) || !isfinite(y)) return CGPointMake(-9999.0, -9999.0);
    sx = (p->sx != 0.0) ? p->sx : 1.0;
    sy = (p->sy != 0.0) ? p->sy : 1.0;
    return CGPointMake(x * sx + p->ox2, y * sy + p->oy2);
}

/* =====================================================================
 *  6) جمع بيانات الطاولة
 * ===================================================================== */

static inline BOOL NAObjBigEnough(id obj, size_t need) {
    if (!obj) return NO;
    Class c = object_getClass(obj);
    if (!c) return NO;
    size_t sz = class_getInstanceSize(c);
    return sz >= need;
}

static BOOL NACollect(PoolTableLike *table,
                      na_ball *balls, int cap, int *out_n,
                      na_ball *cue, na_table *t)
{
    NSArray *arr;
    id cueObj;
    int n = 0, count = 0, i;

    if (!table || !balls || !cue || !t) return NO;

    memset(t, 0, sizeof(*t));

    @try {
        if (![table respondsToSelector:@selector(balls)] || ![table respondsToSelector:@selector(getCueBall)]) return NO;
        arr = [table balls];
        cueObj = [table getCueBall];
    } @catch (__unused NSException *e) {
        return NO;
    }
    if (!arr || !cueObj) return NO;

    count = (int)[arr count];
    if (count <= 0) return NO;

    for (i = 0; i < count && n < cap; i++) {
        PoolBallLike *b = (PoolBallLike *)[arr objectAtIndex:i];
        void *base = (__bridge void *)b;
        if (!base) continue;
        if (!NAObjBigEnough(b, (size_t)(B_NUMBER + 8))) continue;

        memset(&balls[n], 0, sizeof(na_ball));
        balls[n].number         = (int)NAU32At(base, B_NUMBER);
        balls[n].classification = NAS32At(base, B_CLASSIFICATION);
        balls[n].on_table       = 1;
        balls[n].pos.x          = NADblAt(base, B_PHYS + PHYS_POS_X);
        balls[n].pos.y          = NADblAt(base, B_PHYS + PHYS_POS_Y);
        balls[n].vel.x          = NADblAt(base, B_PHYS + PHYS_VEL_X);
        balls[n].vel.y          = NADblAt(base, B_PHYS + PHYS_VEL_Y);
        balls[n].radius         = NADblAt(base, B_PHYS + PHYS_RADIUS);

        /* أسلوب KAlert: الدوال الرسمية أولاً (position/velocity/radius)، والـ ivars احتياطياً أعلاه */
        @try {
            if ([b respondsToSelector:@selector(position)]) {
                MCNumberPoint gp = [b position];
                if (isfinite(gp.x) && isfinite(gp.y)) { balls[n].pos.x = gp.x; balls[n].pos.y = gp.y; }
            }
            if ([b respondsToSelector:@selector(velocity)]) {
                MCNumberPoint gv = [b velocity];
                if (isfinite(gv.x) && isfinite(gv.y)) { balls[n].vel.x = gv.x; balls[n].vel.y = gv.y; }
            }
            if ([b respondsToSelector:@selector(radius)]) {
                MCNumber gr = [b radius];
                if (isfinite(gr.v) && gr.v > 0.0) balls[n].radius = gr.v;
            }
        } @catch (__unused NSException *e) { }

        @try {
            if ([b respondsToSelector:@selector(onTable)] && ![b onTable]) balls[n].on_table = 0;
        } @catch (__unused NSException *e) { }

        if (balls[n].radius <= 0.0 || balls[n].radius > 1e6) balls[n].radius = 1.0;
        if (!isfinite(balls[n].pos.x) || !isfinite(balls[n].pos.y)) continue;
        n++;
    }

    if (n <= 0) return NO;

    /* الكرة البيضاء */
    {
        void *base = (__bridge void *)cueObj;
        if (!NAObjBigEnough(cueObj, (size_t)(B_PHYS + PHYS_RADIUS + 8))) return NO;
        memset(cue, 0, sizeof(*cue));
        cue->number  = 0;
        cue->on_table = 1;
        cue->pos.x   = NADblAt(base, B_PHYS + PHYS_POS_X);
        cue->pos.y   = NADblAt(base, B_PHYS + PHYS_POS_Y);
        cue->vel.x   = NADblAt(base, B_PHYS + PHYS_VEL_X);
        cue->vel.y   = NADblAt(base, B_PHYS + PHYS_VEL_Y);
        cue->radius  = NADblAt(base, B_PHYS + PHYS_RADIUS);
        @try {
            PoolBallLike *cb = (PoolBallLike *)cueObj;
            if ([cb respondsToSelector:@selector(position)]) {
                MCNumberPoint gp = [cb position];
                if (isfinite(gp.x) && isfinite(gp.y)) { cue->pos.x = gp.x; cue->pos.y = gp.y; }
            }
            if ([cb respondsToSelector:@selector(velocity)]) {
                MCNumberPoint gv = [cb velocity];
                if (isfinite(gv.x) && isfinite(gv.y)) { cue->vel.x = gv.x; cue->vel.y = gv.y; }
            }
            if ([cb respondsToSelector:@selector(radius)]) {
                MCNumber gr = [cb radius];
                if (isfinite(gr.v) && gr.v > 0.0) cue->radius = gr.v;
            }
        } @catch (__unused NSException *e) { }
        if (cue->radius <= 0.0 || cue->radius > 1e6) cue->radius = balls[0].radius;
        if (!isfinite(cue->pos.x) || !isfinite(cue->pos.y)) return NO;
    }

    /* حدود الطاولة (MCRect: 4 doubles) */
    {
        void *base = (__bridge void *)table;
        double ox = 0, oy = 0, w = 0, h = 0;
        if (NAObjBigEnough(table, (size_t)(T_BOUNDS + 0x20))) {
            ox = NADblAt(base, T_BOUNDS + 0x00);
            oy = NADblAt(base, T_BOUNDS + 0x08);
            w  = NADblAt(base, T_BOUNDS + 0x10);
            h  = NADblAt(base, T_BOUNDS + 0x18);
        }
        if (isfinite(ox) && isfinite(oy) && isfinite(w) && isfinite(h) && w > 0 && h > 0) {
            t->min = na_v(ox, oy);
            t->max = na_v(ox + w, oy + h);
        } else {
            /* احتياطي: من مواقع الكرات */
            double minx = 1e18, miny = 1e18, maxx = -1e18, maxy = -1e18;
            int k;
            for (k = 0; k < n; k++) {
                minx = fmin(minx, balls[k].pos.x); maxx = fmax(maxx, balls[k].pos.x);
                miny = fmin(miny, balls[k].pos.y); maxy = fmax(maxy, balls[k].pos.y);
            }
            t->min = na_v(minx - 100.0, miny - 100.0);
            t->max = na_v(maxx + 100.0, maxy + 100.0);
        }
    }

    /* الجيوب الستة (ثابتة لكل طاولة — تُخزّن ثانية كاملة لتخفيف الحمل) */
    {
        static na_vec sPocketCache[6];
        static int sPocketCacheN = 0;
        static double sPocketCacheAt = 0.0;
        double nowP = (double)CACurrentMediaTime();
        if (sPocketCacheN > 0 && nowP - sPocketCacheAt < 1.0) {
            int pi;
            t->pocket_count = sPocketCacheN;
            for (pi = 0; pi < sPocketCacheN && pi < NA_MAX_POCKETS; pi++) t->pockets[pi] = sPocketCache[pi];
        } else {
            t->pocket_count = 0;
            for (i = 0; i < 6; i++) {
                @try {
                    CGPoint pp = [table getPositionForPocket:(unsigned long long)i];
                    if (!isfinite(pp.x) || !isfinite(pp.y)) continue;
                    if (fabs(pp.x) > 1e7 || fabs(pp.y) > 1e7) continue;
                    t->pockets[t->pocket_count].x = pp.x;
                    t->pockets[t->pocket_count].y = pp.y;
                    t->pocket_count++;
                } @catch (__unused NSException *e) { }
            }
            if (t->pocket_count > 0) {
                int pi;
                sPocketCacheN = t->pocket_count;
                for (pi = 0; pi < sPocketCacheN && pi < 6; pi++) sPocketCache[pi] = t->pockets[pi];
                sPocketCacheAt = nowP;
            }
        }
    }
    t->pocket_radius = cue->radius * 2.15;

    *out_n = n;
    return (t->pocket_count > 0);
}

/* =====================================================================
 *  7) تقدير التباطؤ تلقائياً (من حركة الكرة البيضاء)
 * ===================================================================== */

static void NAUpdateDecel(const na_ball *cue, const na_table *t, double dt)
{
    double speed = sqrt(cue->vel.x * cue->vel.x + cue->vel.y * cue->vel.y);
    double diag = na_dist(t->min, t->max);
    double fallback = (diag > 1.0) ? diag * 1.15 : 1000.0;

    if (gDecel <= 0.0) gDecel = fallback;

    if (dt > 0.0 && gPrevCueSpeed > speed && speed > 1.0 && gPrevCueSpeed > 1.0) {
        double a = na_estimate_decel(gPrevCueSpeed, speed, dt, gDecel);
        if (a > 0.0 && a < 1e7) {
            gDecel = gDecel * 0.85 + a * 0.15;   /* تنعيم */
        }
    }
    gPrevCueSpeed = speed;
    if (!isfinite(gDecel) || gDecel <= 0.0) gDecel = fallback;
}

/* =====================================================================
 *  8) هل الدور دورنا؟
 * ===================================================================== */

static BOOL NAIsMyTurn(VisualCueLike *vc)
{
    /* إن عرفنا مدير اللعبة نعتمد عليه فقط — وإلا قد نضرب في دور الخصم */
    if (gGM) {
        @try { return [gGM isWaitingForPlayerShot] ? YES : NO; }
        @catch (__unused NSException *e) { return NO; }
    }
    @try { return [vc enabled] ? YES : NO; }
    @catch (__unused NSException *e) { return NO; }
}

static BOOL NAAnythingMoving(const na_ball *balls, int n, const na_ball *cue)
{
    int i;
    for (i = 0; i < n; i++) {
        if (!balls[i].on_table) continue;
        if (fabs(balls[i].vel.x) > 0.5 || fabs(balls[i].vel.y) > 0.5) return YES;
    }
    if (fabs(cue->vel.x) > 0.5 || fabs(cue->vel.y) > 0.5) return YES;
    return NO;
}

/* =====================================================================
 *  9) مجموعة اللاعب (صلبة/مخططة)
 * ===================================================================== */

static int NADetectGroup(const na_ball *balls, int n)
{
    int solids = 0, stripes = 0, i;
    for (i = 0; i < n; i++) {
        if (!balls[i].on_table || balls[i].number <= 0) continue;
        if (balls[i].classification == 1) solids++;
        else if (balls[i].classification == 2) stripes++;
    }
    (void)solids; (void)stripes;
    return 0;   /* 0 = لا تقييد */
}

/* =====================================================================
 *  10) تطبيق التصويب وإطلاق الضربة
 * ===================================================================== */

static na_params NAMakeParams(void)
{
    NAConfig *cfg = [NAConfig shared];
    na_params p;
    memset(&p, 0, sizeof(p));
    p.rail_restitution = 0.72;
    p.cushion_width    = 18.0;
    p.max_cut_deg      = (cfg.mode == NAModeSafe) ? 64.0 : 82.0;
    p.allow_bank       = cfg.bankShots ? 1 : 0;
    p.allow_thin       = cfg.edgeShot ? 1 : 0;
    p.max_bank_rails   = cfg.bankShots ? 1 : 0;
    p.power_gain       = 1.0;
    return p;
}

static BOOL NAApplyAim(VisualCueLike *vc, const na_shot *s, double power)
{
    BOOL ok = NO;
    @try {
        CGPoint ghost = CGPointMake(s->ghost.x, s->ghost.y);
        MCNumber ang = [vc getAngleFromPoint:ghost];
        MCNumber pw;
        pw.v = power;

        [vc setAimAngle:ang];
        [vc setPower:pw];

        if (gGM) {
            @try {
                [gGM clearAimEvents];
                [gGM addAngleAimEventToQueue:ang];
                [gGM addPowerAimEventToQueue:pw];
            } @catch (__unused NSException *e) { }
        }
        ok = YES;
    } @catch (__unused NSException *e) {
        ok = NO;
    }
    return ok;
}

/*
 * محاولة إطلاق الضربة — لكل محاولة مسار مختلف:
 *   0 : simulateDragWithDistance  (الأنسب: يحاكي سحب العصا كاملاً)
 *   1 : touchesEnded              (مسار اللمس الأصلي)
 *   2 : الاثنان معاً
 */
static BOOL NAReleaseShot(VisualCueLike *vc, int attempt)
{
    BOOL ok = NO;

    if (attempt == 0 || attempt == 2) {
        @try {
            [vc simulateDragWithDistance:(MCNumber){ 138.0 }];
            ok = YES;
        } @catch (__unused NSException *e) {
            ok = NO;
        }
        if (attempt == 0) return ok;
    }

    @try {
        [vc setInputStart:YES];
        [vc setInputActive:YES];
        [vc touchesEnded:[NSSet set]];
        ok = YES;
    } @catch (__unused NSException *e) {
        ok = NO;
    }
    return ok;
}

/* =====================================================================
 *  11) آلة الحالة
 * ===================================================================== */

static double NANow(void)
{
    return (double)CACurrentMediaTime();
}

static void NAArm(VisualCueLike *vc, GameManagerLike *gm,
                  const na_ball *balls, int n, const na_ball *cue, const na_table *t)
{
    NAConfig *cfg = [NAConfig shared];
    (void)gm;
    na_params p = NAMakeParams();
    na_shot s;
    int mode = (int)cfg.mode;
    int group = NADetectGroup(balls, n);

    if (!na_solve(cue, balls, n, t, &p, mode, group, &s)) return;
    if (!s.valid) return;

    /* قفل الجيب: إعادة توجيه الضربة نحو الجيب المختار (اختياري) */
    /* ملاحظة: s.target هو رقم الكرة وليس فهرسها — نبحث عن الفهرس */
    int tidx = -1;
    if (cfg.lockedPocket >= 0 && cfg.lockedPocket < t->pocket_count) {
        int kk;
        for (kk = 0; kk < n; kk++) {
            if (balls[kk].number == s.target) { tidx = kk; break; }
        }
    }
    if (tidx >= 0) {
        na_vec pk = t->pockets[cfg.lockedPocket];
        na_vec gh = na_ghost_point(balls[tidx].pos, pk, balls[tidx].radius);
        if (isfinite(gh.x) && isfinite(gh.y)) {
            double R = cue->radius > 0.0 ? cue->radius : 1.0;
            double dc = na_dist(cue->pos, gh);
            double dobject = na_dist(balls[tidx].pos, pk);
            if (!na_segment_blocked(cue->pos, gh, balls, n, -1, tidx, R * 0.02) &&
                !na_segment_blocked(balls[tidx].pos, pk, balls, n, tidx, -1, R * 0.03) &&
                dc > R * 0.6) {
                na_vec dir = na_norm(na_sub(gh, cue->pos));
                s.ghost = gh;
                s.pocket = (int)cfg.lockedPocket;
                s.aim_dir = dir;
                s.power = na_clamp(na_power_for(dc, dobject, t, &p), 0.15, 1.0);
                s.cut_deg = 0.0;
                s.bank = 0;
                s.rail_count = 0;
                s.thin_cut = 0;
                s.valid = 1;
            }
        }
    }

    /* وضع المحاكاة: ارتجاف بشري بسيط */
    if (mode == NAModeHuman) {
        unsigned int seed = (unsigned int)(NANow() * 1000.0) ^ (unsigned int)(s.target * 2654435761u);
        na_apply_human_jitter(&s, &seed);
    }

    gCurrentShot = s;
    gHasShot = YES;
    gState = NAStateArm;
    gFireRetries = 0;
    gNextActionAt = NANow() + MAX(0.08, cfg.aimDelay);
}

/* =====================================================================
 *  محاكاة تصويب يدوي: اتجاه العصا/قوتها الحاليتان + تصادم الكرات
 *  (تعمل حتى والأوتو بلاي مطفأ — تُظهر أين ستقف الكرتان)
 * ===================================================================== */

static double NADeltaAngle(double a)
{
    const double PI = 3.141592653589793;
    while (a > PI) a -= 2.0 * PI;
    while (a <= -PI) a += 2.0 * PI;
    return a;
}

/* تسجيل نقطة اللمس (أسلوب المرفق): اتجاه التصويب من إصبع اللاعب نفسه */
static void NATouchRecord(VisualCueLike *vc, NSSet *touches)
{
    UITouch *t;
    CGPoint p, tp;
    if (!vc || !touches) return;
    t = [touches anyObject];
    if (!t) return;
    @try {
        p = [t locationInView:nil];
        tp = [vc convertDeviceToTableCoordinates:p];
        if (isfinite(tp.x) && isfinite(tp.y)) {
            gAimPtTable = tp;
            gAimOK = YES;
            gAimUntil = NANow() + 3.0;
        }
    } @catch (__unused NSException *e) { }
}

/* معايرة ذاتية: getAngleFromPoint لنقطتين معروفتين الاتجاه من الكرة البيضاء */
static BOOL NAGetAimDir(VisualCueLike *vc, na_vec cuePos, na_vec *outDir)
{
    const double PI = 3.141592653589793;
    MCNumber aE, aN, aC;
    double span, phi;
    (void)PI;
    if (!vc || !outDir) return NO;
    @try {
        aE = [vc getAngleFromPoint:CGPointMake(cuePos.x + 100.0, cuePos.y)];
        aN = [vc getAngleFromPoint:CGPointMake(cuePos.x, cuePos.y + 100.0)];
        aC = [vc aimAngle];
    } @catch (__unused NSException *e) { return NO; }
    if (!isfinite(aE.v) || !isfinite(aN.v) || !isfinite(aC.v)) return NO;
    span = NADeltaAngle(aN.v - aE.v);
    if (fabs(span) < 0.01) return NO;
    phi = ((span > 0.0) ? 1.0 : -1.0) * NADeltaAngle(aC.v - aE.v);
    *outDir = na_v(cos(phi), sin(phi));
    return YES;
}

static void NASimulateAim(na_vec cuePos, na_vec dir0, double speed0, double cueR,
                          const na_ball *balls, int n, const na_table *t,
                          double decel,
                          na_vec *cuePts, int maxCue, int *outCueN, na_vec *cueStop,
                          int *hitIdx, na_vec *ghostPt,
                          na_vec *objPts, int maxObj, int *outObjN, na_vec *objStop)
{
    na_vec pos = cuePos;
    na_vec d = na_norm(dir0);
    double E = speed0 * speed0;      /* طاقة حركية ∝ v² */
    int cn = 0, skipIdx = -1, iter;
    double R = (cueR > 0.0) ? cueR : 1.0;

    if (outCueN) *outCueN = 0;
    if (outObjN) *outObjN = 0;
    if (hitIdx) *hitIdx = -1;
    if (cueStop) *cueStop = cuePos;
    if (objStop) *objStop = cuePos;
    if (cuePts && maxCue > 0) cuePts[cn++] = pos;

    for (iter = 0; iter < 10; iter++) {
        double travelMax, tBall = 1e18, tRail = 1e18;
        na_vec railN = na_v(0, 0);
        int ballIdx = -1, i, pk;

        if (E <= 1e-9) break;
        travelMax = (decel > 1e-9) ? E / (2.0 * decel) : 1e9;

        /* أقرب كرة في الطريق */
        for (i = 0; i < n; i++) {
            na_vec rel;
            double proj, perp2, rad, th;
            if (!balls[i].on_table || balls[i].number == 0 || i == skipIdx) continue;
            rel = na_sub(balls[i].pos, pos);
            proj = na_dot(rel, d);
            if (proj <= 0.0) continue;
            perp2 = na_dot(rel, rel) - proj * proj;
            rad = R + balls[i].radius;
            if (perp2 > rad * rad) continue;
            th = proj - sqrt(rad * rad - perp2);
            if (th < 1e-4) th = 0.0;
            if (th < tBall) { tBall = th; ballIdx = i; }
        }

        /* أقرب كوشن */
        if (d.x > 1e-12) { double th = (t->max.x - R - pos.x) / d.x; if (th > 1e-4 && th < tRail) { tRail = th; railN = na_v(-1, 0); } }
        if (d.x < -1e-12) { double th = (t->min.x + R - pos.x) / d.x; if (th > 1e-4 && th < tRail) { tRail = th; railN = na_v(1, 0); } }
        if (d.y > 1e-12) { double th = (t->max.y - R - pos.y) / d.y; if (th > 1e-4 && th < tRail) { tRail = th; railN = na_v(0, -1); } }
        if (d.y < -1e-12) { double th = (t->min.y + R - pos.y) / d.y; if (th > 1e-4 && th < tRail) { tRail = th; railN = na_v(0, 1); } }

        /* جيب في الطريق؟ */
        {
            double tLim = travelMax;
            na_vec endp0;
            if (tBall < tLim) tLim = tBall;
            if (tRail < tLim) tLim = tRail;
            endp0 = na_add(pos, na_scale(d, tLim));
            for (pk = 0; pk < t->pocket_count; pk++) {
                /* مسافة مركز الجيب من القطعة pos..endp0 */
                na_vec seg = na_sub(endp0, pos);
                na_vec rel = na_sub(t->pockets[pk], pos);
                double L2 = na_dot(seg, seg);
                double tt = (L2 > 1e-12) ? na_dot(rel, seg) / L2 : 0.0;
                na_vec closest;
                if (tt < 0.0) tt = 0.0;
                if (tt > 1.0) tt = 1.0;
                closest = na_add(pos, na_scale(seg, tt));
                if (na_dist(closest, t->pockets[pk]) < t->pocket_radius * 0.55) {
                    pos = closest;
                    if (cuePts && cn < maxCue) cuePts[cn++] = pos;
                    if (cueStop) *cueStop = pos;
                    if (outCueN) *outCueN = cn;
                    return;
                }
            }
        }

        if (ballIdx < 0 && tRail >= 1e17) {
            /* لا اصطدام: توقف بالقصور */
            pos = na_add(pos, na_scale(d, travelMax));
            if (cuePts && cn < maxCue) cuePts[cn++] = pos;
            break;
        }

        if (tBall <= tRail && tBall <= travelMax) {
            double speedNow, cdot, objSpeed, cueE;
            na_vec objDir, raw, ghost;
            int railsDummy = 0;

            ghost = na_add(pos, na_scale(d, tBall));
            E -= 2.0 * decel * tBall;
            if (E < 0.0) E = 0.0;
            speedNow = sqrt(E);
            objDir = na_norm(na_sub(balls[ballIdx].pos, ghost));
            cdot = na_clamp(na_dot(d, objDir), -1.0, 1.0);
            objSpeed = speedNow * cdot * 0.96;

            if (cuePts && cn < maxCue) cuePts[cn++] = ghost;
            if (ghostPt) *ghostPt = ghost;
            if (hitIdx && *hitIdx < 0) *hitIdx = ballIdx;

            /* مسار الكرة المضروبة حتى توقفها */
            if (objPts && outObjN && objSpeed > 1e-6) {
                *outObjN = na_predict_path(balls[ballIdx].pos,
                                            na_scale(objDir, objSpeed),
                                            t, decel, 2, maxObj, objPts, objStop, &railsDummy);
            }

            /* انحراف الكرة البيضاء (المركّبة المماسية) */
            raw = na_sub(d, na_scale(objDir, cdot));
            cueE = E * na_dot(raw, raw);
            pos = ghost;
            skipIdx = ballIdx;
            if (cueE <= 1e-9 || na_len(raw) < 1e-6) { E = 0.0; break; }
            d = na_norm(raw);
            E = cueE;
            continue;
        }

        if (tRail <= travelMax) {
            double dn;
            pos = na_add(pos, na_scale(d, tRail));
            E -= 2.0 * decel * tRail;
            if (E < 0.0) E = 0.0;
            E *= 0.5625;   /* سرعة ×0.75 بعد الكوشن (تقريب طاقة) */
            if (cuePts && cn < maxCue) cuePts[cn++] = pos;
            dn = na_dot(d, railN);
            d = na_norm(na_sub(d, na_scale(railN, 2.0 * dn)));
            continue;
        }

        /* الطاقة تنفد قبل أي اصطدام */
        pos = na_add(pos, na_scale(d, travelMax));
        if (cuePts && cn < maxCue) cuePts[cn++] = pos;
        break;
    }

    if (cueStop) *cueStop = pos;
    if (outCueN) *outCueN = cn;
}

static void NATickThrottled(double dt)
{
    double now = NANow();
    gDbgTicks++;
    if (dt <= 0.0 || dt > 2.0) dt = 0.016;
    gAccum += dt;
    /* عند حركة الكرات: ~30Hz حتى "ينسحب" الخط بسلاسة دون إغراق خيط الرسم */
    if (gAccum < (gWasMoving ? 0.033 : 0.09)) return;
    if (gSkipTicks > 0) { gSkipTicks--; return; }   /* تخطي تكيفي بعد تحديث بطيء */
    gAccum = 0.0;
    if (gInTick) return;            /* إعادة دخول متداخلة — امنع التجميد */
    gInTick = YES;
    double tickStart = now;

    /* إعادة إلحاق القائمة إذا تغيّرت نافذة اللعبة بالتدوير (فحص كل ثانية) */
    {
        static double sLastEnsure = 0.0;
        if (now - sLastEnsure > 1.0) {
            sLastEnsure = now;
            [[NAMenuController shared] ensureAttached];
        }
    }

    VisualCueLike *vc = gVC;
    NAConfig *cfg = [NAConfig shared];

    if (!vc || !cfg.enabled) {
        gDbgStage = vc ? 0 : 1;
        [[NAOverlay shared] beginFrame];
        [[NAOverlay shared] endFrame];
        gInTick = NO;
        return;
    }

    PoolTableLike *table = NAObjAt(vc, VC_TABLE);
    if (!table) { gDbgStage = 2; gInTick = NO; return; }

    na_ball balls[NA_MAX_BALLS];
    na_ball cue;
    na_table t;
    int n = 0;

    if (!NACollect(table, balls, NA_MAX_BALLS, &n, &cue, &t)) {
        gDbgStage = 3;
        gDbgBalls = 0;
        [[NAOverlay shared] beginFrame];
        [[NAOverlay shared] endFrame];
        gInTick = NO;
        return;
    }
    gDbgStage = 4;
    gDbgBalls = n;

    gWasMoving = NAAnythingMoving(balls, n, &cue);
    {
        double elapsed = (gLastTickAt > 0.0) ? (now - gLastTickAt) : dt;
        if (elapsed <= 0.0 || elapsed > 2.0) elapsed = dt;
        gLastTickAt = now;
        NAUpdateDecel(&cue, &t, elapsed);
    }

    /* ---------------- الأوتو بلاي ---------------- */
    if (cfg.autoPlay) {
        BOOL moving = NAAnythingMoving(balls, n, &cue);

        switch (gState) {
            case NAStateIdle:
                if (!moving && NAIsMyTurn(vc)) {
                    /* كاش الحلّ: لا نعيد حساب نفس الوضعية الثابتة ~11 مرة/ثانية */
                    long hh = (long)(cue.pos.x * 8.0) * 1000003L + (long)(cue.pos.y * 8.0);
                    int bi;
                    for (bi = 0; bi < n; bi++) {
                        hh += (long)(balls[bi].pos.x * 8.0) * 31L + (long)(balls[bi].pos.y * 8.0);
                        hh += (long)balls[bi].number * 7919L + (balls[bi].on_table ? 13L : 0L);
                    }
                    if (hh != gLastSolveHash || now - gLastSolveAt > 0.6) {
                        gLastSolveHash = hh;
                        gLastSolveAt = now;
                        NAArm(vc, gGM, balls, n, &cue, &t);
                    }
                }
                break;

            case NAStateArm:
                if (now >= gNextActionAt) {
                    if (NAApplyAim(vc, &gCurrentShot, gCurrentShot.power * cfg.powerScale)) {
                        gState = NAStateRelease;
                        gNextActionAt = now + 0.18;
                    } else {
                        gState = NAStateIdle;
                    }
                }
                break;

            case NAStateRelease: {
                if (now < gNextActionAt) break;
                uint32_t before = 0;
                if (gGM) {
                    void *gb = (__bridge void *)gGM;
                    before = NAU32At(gb, GM_SHOT_ID);
                }
                NAReleaseShot(vc, gFireRetries);

                if (gGM) {
                    void *gb = (__bridge void *)gGM;
                    gLastShotId = NAU32At(gb, GM_SHOT_ID);
                    @try { [gGM flushAimEvents]; } @catch (__unused NSException *e) { }

                    if (gLastShotId == before) {
                        if (gFireRetries < 2) {
                            gFireRetries++;
                            gState = NAStateArm;
                            gNextActionAt = now + 0.30;
                        } else {
                            /* لم تُطلق — نعود ونحاول رمية جديدة لاحقاً */
                            gFireRetries = 0;
                            gState = NAStateIdle;
                        }
                        break;
                    }
                }

                /* تسجيل هدف الإضاءة */
                gTargetBall = gCurrentShot.target;
                gTargetPocket = gCurrentShot.pocket;

                gState = NAStateCooling;
                gNextActionAt = now + 1.2;
                break;
            }

            case NAStateCooling:
                if (now >= gNextActionAt && !moving) {
                    /* ما دخل؟ نتحقق: هل الهدف اختفى من الطاولة */
                    int i, stillThere = 0;
                    for (i = 0; i < n; i++) {
                        if (balls[i].number == gTargetBall && balls[i].on_table) stillThere = 1;
                    }
                    if (gTargetPocket >= 0 && gTargetPocket < NA_MAX_POCKETS) {
                        gFlashColor[gTargetPocket] = stillThere ? 2 : 1;
                        gFlashTime[gTargetPocket] = now;
                    }
                    gState = NAStateIdle;
                }
                break;
        }
    } else {
        gState = NAStateIdle;
    }

    /* ---------------- الرسم ---------------- */
    if (now - gProjAt > 0.8 || !gProj.valid) {
        gProj = NAMakeProj(vc);
        gProjAt = now;
    }
    /* معايرة الجهاز إلى نافذة الرسم: محاذاة صندوق الطاولة مع الشاشة */
    gProj.sx = 1.0; gProj.sy = 1.0; gProj.ox2 = 0.0; gProj.oy2 = 0.0;
    if (gProj.valid) {
        UIWindow *owin = [NAOverlay shared].window;
        double winW = owin ? owin.bounds.size.width : 0.0;
        double winH = owin ? owin.bounds.size.height : 0.0;
        if (winW <= 0.0) { winW = [UIScreen mainScreen].bounds.size.width; winH = [UIScreen mainScreen].bounds.size.height; }
        if (winW > 0.0 && winH > 0.0) {
            CGPoint ca = NAProject(&gProj, t.min);
            CGPoint cb = NAProject(&gProj, na_v(t.max.x, t.min.y));
            CGPoint cc2 = NAProject(&gProj, na_v(t.min.x, t.max.y));
            CGPoint cd2 = NAProject(&gProj, t.max);
            double mnx = fmin(fmin(ca.x, cb.x), fmin(cc2.x, cd2.x));
            double mxx = fmax(fmax(ca.x, cb.x), fmax(cc2.x, cd2.x));
            double mny = fmin(fmin(ca.y, cb.y), fmin(cc2.y, cd2.y));
            double mxy = fmax(fmax(ca.y, cb.y), fmax(cc2.y, cd2.y));
            double bw = mxx - mnx, bh = mxy - mny;
            if (bw > 1.0 && bh > 1.0 && isfinite(bw) && isfinite(bh)) {
                double sx = winW / bw, sy = winH / bh;
                if (sx >= 0.15 && sx <= 6.0 && sy >= 0.15 && sy <= 6.0) {
                    gProj.sx = sx;
                    gProj.sy = sy;
                    gProj.ox2 = (winW - bw * sx) * 0.5 - mnx * sx;
                    gProj.oy2 = (winH - bh * sy) * 0.5 - mny * sy;
                }
            }
        }
    }
    gDbgProjScale = gProj.scale * ((gProj.sx != 0.0) ? gProj.sx : 1.0);
    if (gProj.valid) {
        CGPoint scp = NAProject(&gProj, cue.pos);
        gDbgCueX = scp.x;
        gDbgCueY = scp.y;
        UIWindow *win = [NAOverlay shared].window;
        if (win) { gDbgWinW = win.bounds.size.width; gDbgWinH = win.bounds.size.height; }
    }

    NAOverlay *ov = [NAOverlay shared];
    [ov beginFrame];

    if (gProj.valid) {
        CGPoint pts[NA_MAX_PATH];
        int i, k;

        /* خطوط الكرات المتحركة: محاكاة كاملة من موقعها وسرعتها الحاليين،
         * فتبدأ من الكرة الآن وتنكمش تدريجياً حتى توقفها (سلوك الفيديو) */
        if (cfg.aimLines) {
            for (i = 0; i < n; i++) {
                na_vec path[NA_MAX_PATH];
                na_vec objPath2[NA_MAX_PATH];
                na_vec stop, objStop2, ghost2;
                int count = 0, hit2 = -1, oc2 = 0;
                double speed, r, g, b;

                if (!balls[i].on_table) continue;
                if ((NANow() - tickStart) > 0.006) break;   /* ميزانية 6ms لهذا التحديث */
                speed = sqrt(balls[i].vel.x * balls[i].vel.x + balls[i].vel.y * balls[i].vel.y);
                if (speed <= 0.5) continue;

                NASimulateAim(balls[i].pos, na_norm(balls[i].vel), speed, balls[i].radius,
                              balls, n, &t, gDecel,
                              path, NA_MAX_PATH, &count, &stop,
                              &hit2, &ghost2, objPath2, NA_MAX_PATH, &oc2, &objStop2);
                if (count < 2) continue;

                na_ball_color(balls[i].number, &r, &g, &b);
                for (k = 0; k < count; k++) pts[k] = NAProject(&gProj, path[k]);
                [ov addPolyline:pts
                          count:(NSUInteger)count
                          color:[UIColor colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:0.95]
                          width:(balls[i].number == 0 ? 3.0 : 2.4)
                         dashed:NO];

                if (hit2 >= 0 && oc2 >= 2 && hit2 < n) {
                    double r3, g3, b3;
                    na_ball_color(balls[hit2].number, &r3, &g3, &b3);
                    for (k = 0; k < oc2; k++) pts[k] = NAProject(&gProj, objPath2[k]);
                    [ov addPolyline:pts count:(NSUInteger)oc2
                              color:[UIColor colorWithRed:(CGFloat)r3 green:(CGFloat)g3 blue:(CGFloat)b3 alpha:0.85]
                              width:2.0 dashed:NO];
                }

                if (cfg.ghostBall) {
                    CGPoint sc = NAProject(&gProj, stop);
                    CGFloat rad = (CGFloat)(balls[i].radius * gProj.scale);
                    [ov addCircle:sc
                           radius:rad
                            color:[UIColor colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:1.0]
                            alpha:(CGFloat)cfg.ghostAlpha];
                }
            }
        }

        /* الكرة البيضاء: محاكاة من اتجاه العصا وقوتها الحاليتين (حتى بدون أوتو بلاي) */
        if (cfg.aimLines && !NAAnythingMoving(balls, n, &cue)) {
            na_vec aimDir;
            double pw = 0.0;
            @try { pw = [vc power].v; } @catch (__unused NSException *e) { pw = 0.0; }
            BOOL haveDir = NO;
            if (gAimOK && NANow() < gAimUntil) {
                na_vec td = na_sub(na_v(gAimPtTable.x, gAimPtTable.y), cue.pos);
                if (na_len(td) > 1.0) { aimDir = na_norm(td); haveDir = YES; }
            }
            if (!haveDir) haveDir = NAGetAimDir(vc, cue.pos, &aimDir);
            if (haveDir) {
                double diag = na_dist(t.min, t.max);
                double v0 = diag * 1.05 * na_clamp(pw, 0.0, 1.0) * cfg.predictPower;
                if (pw < 0.01) v0 = diag * 0.5 * cfg.predictPower;
                na_vec cuePath[NA_MAX_PATH];
                na_vec objPath[NA_MAX_PATH];
                na_vec cueStop, objStop, ghostPt;
                int cn = 0, on2 = 0, hit = -1, k2;

                NASimulateAim(cue.pos, aimDir, v0, cue.radius, balls, n, &t, gDecel,
                              cuePath, NA_MAX_PATH, &cn, &cueStop,
                              &hit, &ghostPt, objPath, NA_MAX_PATH, &on2, &objStop);

                if (cn >= 2) {
                    for (k2 = 0; k2 < cn; k2++) pts[k2] = NAProject(&gProj, cuePath[k2]);
                    [ov addPolyline:pts count:(NSUInteger)cn
                              color:[UIColor colorWithRed:1.0 green:1.0 blue:1.0 alpha:0.95]
                              width:3.0 dashed:NO];
                }
                if (hit >= 0 && hit < n) {
                    if (on2 >= 2) {
                        double r2, g2, b2;
                        na_ball_color(balls[hit].number, &r2, &g2, &b2);
                        for (k2 = 0; k2 < on2; k2++) pts[k2] = NAProject(&gProj, objPath[k2]);
                        [ov addPolyline:pts count:(NSUInteger)on2
                                  color:[UIColor colorWithRed:(CGFloat)r2 green:(CGFloat)g2 blue:(CGFloat)b2 alpha:0.95]
                                  width:2.6 dashed:NO];
                    }
                    if (cfg.ghostBall) {
                        CGPoint gs = NAProject(&gProj, ghostPt);
                        [ov addRing:gs radius:(CGFloat)(cue.radius * gProj.scale)
                              color:[UIColor whiteColor] width:2.2 glow:NO];
                    }
                }
                if (cfg.ghostBall && cn >= 1) {
                    CGPoint ss = NAProject(&gProj, cueStop);
                    [ov addCircle:ss radius:(CGFloat)(cue.radius * gProj.scale)
                            color:[UIColor whiteColor]
                            alpha:0.95];
                }
            }
        }

        /* خط التصويب نحو الكرة الوهمية */
        if (cfg.aimLines && gHasShot && gCurrentShot.valid) {
            CGPoint a = NAProject(&gProj, cue.pos);
            CGPoint b = NAProject(&gProj, gCurrentShot.ghost);
            CGPoint line[2];
            line[0] = a; line[1] = b;
            [ov addPolyline:line count:2 color:NAGoldBright() width:2.2 dashed:NO];
        }

        /* حلقات الجيوب */
        if (cfg.pocketLights) {
            for (i = 0; i < t.pocket_count && i < NA_MAX_POCKETS; i++) {
                CGPoint pc = NAProject(&gProj, t.pockets[i]);
                CGFloat rad = (CGFloat)(t.pocket_radius * gProj.scale);
                double age = now - gFlashTime[i];

                if (gFlashColor[i] != 0 && age >= 0.0 && age < 1.8) {
                    UIColor *c = (gFlashColor[i] == 1)
                        ? [UIColor colorWithRed:0.15 green:0.95 blue:0.45 alpha:1.0]
                        : [UIColor colorWithRed:1.0 green:0.22 blue:0.22 alpha:1.0];
                    [ov addRing:pc radius:rad color:c width:3.5 glow:YES];
                } else {
                    [ov addRing:pc radius:rad color:[UIColor colorWithRed:0.15 green:0.95 blue:0.45 alpha:0.85] width:2.0 glow:NO];
                }
            }
        }
    }

    [ov endFrame];
    gDbgTickMs = (NANow() - tickStart) * 1000.0;
    if (gDbgTickMs > 8.0) gSkipTicks = 2;   /* خفف العبء بالتحديثات القادمة */
    gInTick = NO;
}

/* =====================================================================
 *  12) الهوكات
 * ===================================================================== */

%hook VisualCue

- (void)update:(double)dt
{
    gVC = (VisualCueLike *)self;
    %orig;
    /* لا عمل هنا (أسلوب KAlert): التحديث عبر CADisplayLink حتى لا نعيد الدخول داخل تحديث اللعبة */
}

- (void)touchesBegan:(NSSet *)touches
{
    NATouchRecord((VisualCueLike *)self, touches);
    %orig;
}

- (void)touchesMoved:(NSSet *)touches
{
    NATouchRecord((VisualCueLike *)self, touches);
    %orig;
}

- (void)touchesEnded:(NSSet *)touches
{
    NATouchRecord((VisualCueLike *)self, touches);
    %orig;
}

%end

%hook GameManager

- (BOOL)isWaitingForPlayerShot
{
    gGM = (GameManagerLike *)self;
    return %orig;
}

- (void)enterStatePlayerTurn
{
    gGM = (GameManagerLike *)self;
    gState = NAStateIdle;
    %orig;
}

- (void)showPlayerInputs
{
    gGM = (GameManagerLike *)self;
    %orig;
}

- (void)addAngleAimEventToQueue:(MCNumber)angle
{
    gGM = (GameManagerLike *)self;
    %orig;
}

%end

%hook Table

- (void)createBalls
{
    %orig;
    gState = NAStateIdle;
    gHasShot = NO;
}

%end

/* =====================================================================
 *  13) الإقلاع
 * ===================================================================== */

/* مشغّل التحديث عبر CADisplayLink (نفس أسلوب KAlert) */
@interface NATickDriver : NSObject
- (void)onDisplayLink:(CADisplayLink *)link;
@end

@implementation NATickDriver
- (void)onDisplayLink:(CADisplayLink *)link
{
    double dt = link.duration;
    if (dt <= 0.0) dt = 1.0 / 60.0;
    NATickThrottled(dt);
}
@end

static NATickDriver *gTickDriver = nil;
static CADisplayLink *gDisplayLink = nil;

static void NAInstallUI(void)
{
    @autoreleasepool {
        UIWindow *win = nil;
        UIApplication *app = [UIApplication sharedApplication];
        if ([app respondsToSelector:@selector(keyWindow)]) {
            win = [app performSelector:@selector(keyWindow)];
        }
        if (!win) {
            for (UIWindow *w in [app windows]) {
                if (w.isKeyWindow) { win = w; break; }
            }
        }
        if (!win) return;

        [[NAOverlay shared] attachToWindow:win];
        [[NAMenuController shared] install];

        if (!gDisplayLink) {
            gTickDriver = [[NATickDriver alloc] init];
            gDisplayLink = [CADisplayLink displayLinkWithTarget:gTickDriver
                                                       selector:@selector(onDisplayLink:)];
            [gDisplayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
    }
}

%ctor
{
    @autoreleasepool {
        [NAConfig shared];
        NSLog(@"[NasserXSari] loaded — engine ready");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            NAInstallUI();
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            NAInstallUI();
        });
    }
}

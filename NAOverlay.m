/*
 * NAOverlay.m — Nasser X Sari
 * رسم خطوط التوقع / الكرة الوهمية / حلقات الجيوب عبر CAShapeLayer.
 * لا يعترض اللمس إطلاقاً (userInteractionEnabled = NO).
 */

#import "NAOverlay.h"

@interface NAOverlay ()
@property (nonatomic, strong) NSMutableArray *pool;
@property (nonatomic, assign) NSUInteger cursor;
@property (nonatomic, strong) UIWindow *hostWindow;
@end

/* نافذة شفافة تماماً للمس: لا تمتص أي ضغطة وتبقى خلف أحداث اللعبة */
@interface NAOverlayWindow : UIWindow
@end

@implementation NAOverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    (void)point; (void)event;
    return nil;
}
@end

/* المتحكم الجذر يجبر الأفقي فقط حتى لا تنقلب اللعبة طولياً */
@interface NAOverlayRootVC : UIViewController
@end

@implementation NAOverlayRootVC
- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskLandscape;
}
- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation
{
    return UIInterfaceOrientationLandscapeRight;
}
@end

@implementation NAOverlay

+ (instancetype)shared
{
    static NAOverlay *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[NAOverlay alloc] initWithFrame:CGRectZero];
    });
    return inst;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.layer.masksToBounds = NO;
        _pool = [NSMutableArray array];
        _cursor = 0;
    }
    return self;
}

- (void)attachToWindow:(UIWindow *)window
{
    UIWindowScene *scene;
    UIWindow *w;

    if (!window) return;
    if (self.hostWindow) {
        self.hostWindow.frame = [UIScreen mainScreen].bounds;
        self.frame = self.hostWindow.bounds;
        return;
    }

    /* نافذة رسم منفصلة فوق الكل (أسلوب KAlert) حتى لا تُحجب تحت GL اللعبة */
    scene = window.windowScene;
    if (!scene) {
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) { scene = (UIWindowScene *)s; break; }
        }
    }
    w = scene ? [[NAOverlayWindow alloc] initWithWindowScene:scene]
              : [[NAOverlayWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    if (!w) return;

    w.windowLevel = UIWindowLevelStatusBar + 1.0;
    w.backgroundColor = [UIColor clearColor];
    {
        UIViewController *root = [[NAOverlayRootVC alloc] init];
        root.view = self;
        w.rootViewController = root;
    }
    w.frame = [UIScreen mainScreen].bounds;
    self.frame = w.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    w.hidden = NO;
    self.hostWindow = w;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    (void)point; (void)event;
    return nil;   /* اللمس يمر للعبة تحتنا دائماً */
}

- (void)detach
{
    [self removeFromSuperview];
}

/* ---------- إدارة الطبقات ---------- */

- (CAShapeLayer *)layerAtCursor
{
    while ([self.pool count] <= self.cursor) {
        CAShapeLayer *l = [CAShapeLayer layer];
        l.fillColor = [UIColor clearColor].CGColor;
        l.strokeColor = [UIColor clearColor].CGColor;
        l.lineCap = kCALineCapRound;
        l.lineJoin = kCALineJoinRound;
        l.hidden = YES;
        [self.layer addSublayer:l];
        [self.pool addObject:l];
    }
    CAShapeLayer *l = (CAShapeLayer *)[self.pool objectAtIndex:self.cursor];
    self.cursor += 1;
    l.hidden = NO;
    return l;
}

/* ---------- الإطار ---------- */

- (void)beginFrame
{
    self.cursor = 0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
}

- (void)endFrame
{
    NSUInteger i = self.cursor;
    for (; i < [self.pool count]; i++) {
        CAShapeLayer *l = (CAShapeLayer *)[self.pool objectAtIndex:i];
        l.hidden = YES;
    }
    [CATransaction commit];
}

/* ---------- عناصر ---------- */

- (void)addPolyline:(const CGPoint *)pts
              count:(NSUInteger)count
              color:(UIColor *)color
              width:(CGFloat)width
             dashed:(BOOL)dashed
{
    if (!pts || count < 2) return;

    CGMutablePathRef path = CGPathCreateMutable();
    NSUInteger qi;
    CGPathMoveToPoint(path, NULL, pts[0].x, pts[0].y);
    for (qi = 1; qi < count; qi++) {
        CGPathAddLineToPoint(path, NULL, pts[qi].x, pts[qi].y);
    }

    CAShapeLayer *l = [self layerAtCursor];
    l.path = path;
    CGPathRelease(path);
    l.strokeColor = color.CGColor;
    l.fillColor = [UIColor clearColor].CGColor;
    l.lineWidth = width;
    l.opacity = 1.0f;
    if (dashed) {
        l.lineDashPattern = @[ @6, @5 ];
    } else {
        l.lineDashPattern = nil;
    }
}

- (void)addCircle:(CGPoint)center
           radius:(CGFloat)radius
            color:(UIColor *)color
            alpha:(CGFloat)alpha
{
    CGMutablePathRef path;
    CAShapeLayer *l;
    if (radius <= 0.5) return;
    path = CGPathCreateMutable();
    CGPathAddEllipseInRect(path, NULL, CGRectMake(center.x - radius, center.y - radius, radius * 2.0, radius * 2.0));

    l = [self layerAtCursor];
    l.path = path;
    CGPathRelease(path);
    l.fillColor = color.CGColor;
    l.strokeColor = color.CGColor;
    l.lineWidth = 1.0;
    l.lineDashPattern = nil;
    l.opacity = (float)alpha;
}

- (void)addRing:(CGPoint)center
         radius:(CGFloat)radius
          color:(UIColor *)color
          width:(CGFloat)width
           glow:(BOOL)glow
{
    if (radius <= 0.5) return;
    CGRect r = CGRectMake(center.x - radius, center.y - radius, radius * 2.0, radius * 2.0);
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddEllipseInRect(path, NULL, r);

    CAShapeLayer *l = [self layerAtCursor];
    l.path = path;
    CGPathRelease(path);
    l.fillColor = [UIColor clearColor].CGColor;
    l.strokeColor = color.CGColor;
    l.lineWidth = width;
    l.lineDashPattern = nil;
    l.opacity = 1.0f;

    /* لا ظلال: تُعاد كتابتها كل تحديث وتسبب دروب فريم */
    l.shadowOpacity = 0.0f;
    (void)glow;
}

@end

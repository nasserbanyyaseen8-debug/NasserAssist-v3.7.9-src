/*
 * NAOverlay.m — Nasser X Sari
 * رسم خطوط التوقع / الكرة الوهمية / حلقات الجيوب عبر CAShapeLayer.
 * لا يعترض اللمس إطلاقاً (userInteractionEnabled = NO).
 */

#import "NAOverlay.h"

@interface NAOverlay ()
@property (nonatomic, strong) NSMutableArray *pool;
@property (nonatomic, assign) NSUInteger cursor;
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
    if (!window) return;
    if (self.superview == window) {
        self.frame = window.bounds;
        return;
    }
    [self removeFromSuperview];
    self.frame = window.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [window addSubview:self];
    [window bringSubviewToFront:self];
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
}

- (void)endFrame
{
    NSUInteger i = self.cursor;
    for (; i < [self.pool count]; i++) {
        CAShapeLayer *l = (CAShapeLayer *)[self.pool objectAtIndex:i];
        l.hidden = YES;
    }
}

/* ---------- عناصر ---------- */

- (void)addPolyline:(const CGPoint *)pts
              count:(NSUInteger)count
              color:(UIColor *)color
              width:(CGFloat)width
             dashed:(BOOL)dashed
{
    if (!pts || count < 2) return;

    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:pts[0]];
    for (NSUInteger i = 1; i < count; i++) {
        [path addLineToPoint:pts[i]];
    }

    CAShapeLayer *l = [self layerAtCursor];
    l.path = path.CGPath;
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
    if (radius <= 0.5) return;
    CGRect r = CGRectMake(center.x - radius, center.y - radius, radius * 2.0, radius * 2.0);
    UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:r];

    CAShapeLayer *l = [self layerAtCursor];
    l.path = path.CGPath;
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
    UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:r];

    CAShapeLayer *l = [self layerAtCursor];
    l.path = path.CGPath;
    l.fillColor = [UIColor clearColor].CGColor;
    l.strokeColor = color.CGColor;
    l.lineWidth = width;
    l.lineDashPattern = nil;
    l.opacity = 1.0f;

    if (glow) {
        l.shadowColor = color.CGColor;
        l.shadowRadius = 6.0;
        l.shadowOpacity = 0.95f;
        l.shadowOffset = CGSizeZero;
        l.masksToBounds = NO;
    } else {
        l.shadowOpacity = 0.0f;
    }
}

@end

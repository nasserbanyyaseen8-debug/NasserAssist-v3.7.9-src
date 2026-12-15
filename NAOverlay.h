/*
 * NAOverlay.h — Nasser X Sari : طبقة الرسم فوق اللعبة
 */

#import <UIKit/UIKit.h>

@interface NAOverlay : UIView

+ (instancetype)shared;
- (void)attachToWindow:(UIWindow *)window;
- (void)detach;

- (void)beginFrame;
- (void)addPolyline:(const CGPoint *)pts
              count:(NSUInteger)count
              color:(UIColor *)color
              width:(CGFloat)width
             dashed:(BOOL)dashed;
- (void)addCircle:(CGPoint)center
           radius:(CGFloat)radius
            color:(UIColor *)color
            alpha:(CGFloat)alpha;
- (void)addRing:(CGPoint)center
         radius:(CGFloat)radius
          color:(UIColor *)color
          width:(CGFloat)width
           glow:(BOOL)glow;
- (void)endFrame;

@end

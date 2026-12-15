/*
 * NAssistConfig.h — Nasser X Sari
 * إعدادات مشتركة بين المحرك والواجهة (محفوظة تلقائياً)
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, NAMode) {
    NAModeWild  = 0,   /* شرس  */
    NAModeSafe  = 1,   /* آمن  */
    NAModeHuman = 2    /* محاكاة لاعب طبيعي */
};

@interface NAConfig : NSObject

+ (instancetype)shared;

@property (nonatomic, assign) BOOL      enabled;        /* المفتاح العام */
@property (nonatomic, assign) NSInteger mode;
@property (nonatomic, assign) BOOL      autoPlay;       /* الأوتو بلاي */
@property (nonatomic, assign) BOOL      aimLines;       /* خطوط التوقع */
@property (nonatomic, assign) BOOL      ghostBall;      /* الكرة الوهمية */
@property (nonatomic, assign) BOOL      pocketLights;   /* إضاءة الجيوب */
@property (nonatomic, assign) BOOL      edgeShot;       /* ضربة الحافة */
@property (nonatomic, assign) BOOL      bankShots;      /* ضربات البنك */
@property (nonatomic, assign) NSInteger lockedPocket;   /* -1 = تلقائي، 0..5 = رقم الجيب */

@property (nonatomic, assign) double    powerScale;     /* 0.30 .. 1.00 */
@property (nonatomic, assign) double    predictPower;   /* 0.50 .. 1.00  قوة خط التوقع */
@property (nonatomic, assign) double    ghostAlpha;     /* 0.00 .. 1.00  شفافية الكرة الوهمية */
@property (nonatomic, assign) double    aimDelay;       /* 0.0 .. 2.0 ثانية قبل الضربة */

@property (nonatomic, assign) double    nudgeX;
@property (nonatomic, assign) double    nudgeY;
@property (nonatomic, assign) double    nudgeScale;

- (void)persist;

@end

/* ألوان الهوية */
#ifdef __cplusplus
extern "C" {
#endif
UIColor *NAGold(void);
UIColor *NAGoldBright(void);
UIColor *NAInk(void);
UIColor *NAGoldWithAlpha(CGFloat a);
#ifdef __cplusplus
}
#endif

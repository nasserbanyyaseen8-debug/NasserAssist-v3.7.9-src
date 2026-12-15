/*
 * NAssistConfig.h â€” Nasser X Sari
 * Ø¥Ø¹Ø¯Ø§Ø¯Ø§Øª Ù…Ø´ØªØ±ÙƒØ© Ø¨ÙŠÙ† Ø§Ù„Ù…Ø­Ø±Ùƒ ÙˆØ§Ù„ÙˆØ§Ø¬Ù‡Ø© (Ù…Ø­ÙÙˆØ¸Ø© ØªÙ„Ù‚Ø§Ø¦ÙŠØ§Ù‹)
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, NAMode) {
    NAModeWild  = 0,   /* Ø´Ø±Ø³  */
    NAModeSafe  = 1,   /* Ø¢Ù…Ù†  */
    NAModeHuman = 2    /* Ù…Ø­Ø§ÙƒØ§Ø© Ù„Ø§Ø¹Ø¨ Ø·Ø¨ÙŠØ¹ÙŠ */
};

@interface NAConfig : NSObject

+ (instancetype)shared;

@property (nonatomic, assign) BOOL      enabled;        /* Ø§Ù„Ù…ÙØªØ§Ø­ Ø§Ù„Ø¹Ø§Ù… */
@property (nonatomic, assign) NSInteger mode;
@property (nonatomic, assign) BOOL      autoPlay;       /* Ø§Ù„Ø£ÙˆØªÙˆ Ø¨Ù„Ø§ÙŠ */
@property (nonatomic, assign) BOOL      aimLines;       /* Ø®Ø·ÙˆØ· Ø§Ù„ØªÙˆÙ‚Ø¹ */
@property (nonatomic, assign) BOOL      ghostBall;      /* Ø§Ù„ÙƒØ±Ø© Ø§Ù„ÙˆÙ‡Ù…ÙŠØ© */
@property (nonatomic, assign) BOOL      pocketLights;   /* Ø¥Ø¶Ø§Ø¡Ø© Ø§Ù„Ø¬ÙŠÙˆØ¨ */
@property (nonatomic, assign) BOOL      edgeShot;       /* Ø¶Ø±Ø¨Ø© Ø§Ù„Ø­Ø§ÙØ© */
@property (nonatomic, assign) BOOL      bankShots;      /* bank shots */
@property (nonatomic, assign) NSInteger lockedPocket;   /* -1 = auto, 0..5 = pocket index */

@property (nonatomic, assign) double    powerScale;     /* 0.30 .. 1.00 */
@property (nonatomic, assign) double    predictPower;   /* 0.50 .. 1.00  Ù‚ÙˆØ© Ø®Ø· Ø§Ù„ØªÙˆÙ‚Ø¹ */
@property (nonatomic, assign) double    ghostAlpha;     /* 0.00 .. 1.00  Ø´ÙØ§ÙÙŠØ© Ø§Ù„ÙƒØ±Ø© Ø§Ù„ÙˆÙ‡Ù…ÙŠØ© */
@property (nonatomic, assign) double    aimDelay;       /* 0.0 .. 2.0 Ø«Ø§Ù†ÙŠØ© Ù‚Ø¨Ù„ Ø§Ù„Ø¶Ø±Ø¨Ø© */

@property (nonatomic, assign) double    nudgeX;
@property (nonatomic, assign) double    nudgeY;
@property (nonatomic, assign) double    nudgeScale;

- (void)persist;

@end

/* Ø£Ù„ÙˆØ§Ù† Ø§Ù„Ù‡ÙˆÙŠØ© */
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



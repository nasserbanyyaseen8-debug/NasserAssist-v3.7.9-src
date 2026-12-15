/*
 * NAssistConfig.m â€” Nasser X Sari
 */

#import "NAssistConfig.h"

static NSString *const kNAStoreKey = @"com.nasserxsari.assist.settings.v1";

@implementation NAConfig {
    BOOL _loaded;
}

+ (instancetype)shared
{
    static NAConfig *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[NAConfig alloc] init];
        [inst load];
    });
    return inst;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        /* Ø§Ù„Ù‚ÙŠÙ… Ø§Ù„Ø§ÙØªØ±Ø§Ø¶ÙŠØ© */
        _enabled      = NO;
        _mode         = NAModeWild;
        _autoPlay     = NO;
        _aimLines     = YES;
        _ghostBall    = YES;
        _pocketLights = YES;
        _edgeShot     = YES;
        _bankShots    = YES;
        _lockedPocket = -1;
        _powerScale   = 0.92;
        _predictPower = 1.00;
        _ghostAlpha   = 0.45;
        _aimDelay     = 0.55;
        _nudgeX       = 0.0;
        _nudgeY       = 0.0;
        _nudgeScale   = 1.0;
    }
    return self;
}

- (void)load
{
    if (_loaded) return;
    _loaded = YES;

    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kNAStoreKey];
    if (![d isKindOfClass:[NSDictionary class]] || d.count == 0) return;

    if (d[@"enabled"])      _enabled      = [d[@"enabled"] boolValue];
    if (d[@"mode"])         _mode         = [d[@"mode"] integerValue];
    if (d[@"autoPlay"])     _autoPlay     = [d[@"autoPlay"] boolValue];
    if (d[@"aimLines"])     _aimLines     = [d[@"aimLines"] boolValue];
    if (d[@"ghostBall"])    _ghostBall    = [d[@"ghostBall"] boolValue];
    if (d[@"pocketLights"]) _pocketLights = [d[@"pocketLights"] boolValue];
    if (d[@"edgeShot"])     _edgeShot     = [d[@"edgeShot"] boolValue];
    if (d[@"bankShots"])    _bankShots    = [d[@"bankShots"] boolValue];
    if (d[@"lockedPocket"]) _lockedPocket = [d[@"lockedPocket"] integerValue];
    if (d[@"powerScale"])   _powerScale   = [d[@"powerScale"] doubleValue];
    if (d[@"predictPower"]) _predictPower = [d[@"predictPower"] doubleValue];
    if (d[@"ghostAlpha"])   _ghostAlpha   = [d[@"ghostAlpha"] doubleValue];
    if (d[@"aimDelay"])     _aimDelay     = [d[@"aimDelay"] doubleValue];
    if (d[@"nudgeX"])       _nudgeX       = [d[@"nudgeX"] doubleValue];
    if (d[@"nudgeY"])       _nudgeY       = [d[@"nudgeY"] doubleValue];
    if (d[@"nudgeScale"])   _nudgeScale   = [d[@"nudgeScale"] doubleValue];

    if (_mode < 0 || _mode > 2) _mode = NAModeWild;
    if (_lockedPocket < -1 || _lockedPocket > 5) _lockedPocket = -1;
    if (_powerScale < 0.3) _powerScale = 0.3;
    if (_powerScale > 1.0) _powerScale = 1.0;
}

- (void)persist
{
    NSDictionary *d = @{
        @"enabled"      : @(self.enabled),
        @"mode"         : @(self.mode),
        @"autoPlay"     : @(self.autoPlay),
        @"aimLines"     : @(self.aimLines),
        @"ghostBall"    : @(self.ghostBall),
        @"pocketLights" : @(self.pocketLights),
        @"edgeShot"     : @(self.edgeShot),
        @"bankShots"    : @(self.bankShots),
        @"lockedPocket" : @(self.lockedPocket),
        @"powerScale"   : @(self.powerScale),
        @"predictPower" : @(self.predictPower),
        @"ghostAlpha"   : @(self.ghostAlpha),
        @"aimDelay"     : @(self.aimDelay),
        @"nudgeX"       : @(self.nudgeX),
        @"nudgeY"       : @(self.nudgeY),
        @"nudgeScale"   : @(self.nudgeScale)
    };
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:kNAStoreKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

@end

/* ============================ Ø§Ù„Ø£Ù„ÙˆØ§Ù† ============================ */

static UIColor *NAColorRGB(CGFloat r, CGFloat g, CGFloat b, CGFloat a)
{
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

UIColor *NAGold(void)       { return NAColorRGB(0.85, 0.68, 0.26, 1.0); }
UIColor *NAGoldBright(void) { return NAColorRGB(1.00, 0.84, 0.40, 1.0); }
UIColor *NAInk(void)        { return NAColorRGB(0.045, 0.045, 0.055, 0.94); }
UIColor *NAGoldWithAlpha(CGFloat a) { return NAColorRGB(0.85, 0.68, 0.26, a); }


/*
 * NAMenu.m — Nasser X Sari
 * لوحة تحكم ذهبية/سوداء + زر عائم "NS" + مفتاح تشغيل/إيقاف تحته.
 * كل شيء UIKit خالص — لا يعتمد على أي مكتبة إضافية.
 */

#import "NAMenu.h"
#import "NAssistConfig.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

NSString *NAGetDebugStatus(void);

/* ============================ أدوات ============================ */

static char kNAAssocKey;

static UILabel *NALabel(NSString *text, CGFloat size, UIColor *color, UIFontWeight weight)
{
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.text = text;
    l.textColor = color;
    l.font = [UIFont systemFontOfSize:size weight:weight];
    l.backgroundColor = [UIColor clearColor];
    l.numberOfLines = 1;
    return l;
}

static UIView *NASeparator(void)
{
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [NAGoldWithAlpha(0.18) copy];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [v.heightAnchor constraintEqualToConstant:1.0].active = YES;
    return v;
}

/* ============================ اللوحة ============================ */

@interface NAMenuPanel : UIView <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) NSMutableDictionary *switches;
@property (nonatomic, strong) NSMutableDictionary *sliderLabels;
@property (nonatomic, strong) NSMutableArray *modeButtons;
@property (nonatomic, strong) UILabel *modeHint;
@property (nonatomic, strong) UILabel *statusLabel;
- (void)buildUI;
- (void)refreshAll;
@end

@implementation NAMenuPanel

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        _switches = [NSMutableDictionary dictionary];
        _sliderLabels = [NSMutableDictionary dictionary];
        _modeButtons = [NSMutableArray array];
        [self buildUI];
    }
    return self;
}

/* ---------- عناصر ---------- */

- (UIView *)sectionHeader:(NSString *)title
{
    UILabel *l = NALabel(title, 11.5, NAGoldWithAlpha(0.85), UIFontWeightHeavy);
    l.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *box = [[UIView alloc] initWithFrame:CGRectZero];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:l];
    [l.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:2].active = YES;
    [l.centerYAnchor constraintEqualToAnchor:box.centerYAnchor].active = YES;
    [l.trailingAnchor constraintLessThanOrEqualToAnchor:box.trailingAnchor].active = YES;
    [box.heightAnchor constraintEqualToConstant:26].active = YES;
    return box;
}

- (UIView *)switchRow:(NSString *)title key:(NSString *)key
{
    UILabel *l = NALabel(title, 14.0, [UIColor colorWithWhite:0.94 alpha:1.0], UIFontWeightMedium);
    l.translatesAutoresizingMaskIntoConstraints = NO;

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectZero];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    sw.onTintColor = NAGold();
    sw.thumbTintColor = [UIColor colorWithWhite:0.97 alpha:1.0];
    sw.transform = CGAffineTransformMakeScale(0.82, 0.82);
    sw.on = [[NAConfig shared] valueForKey:key] ? [[[NAConfig shared] valueForKey:key] boolValue] : NO;
    sw.tag = (NSInteger)self.switches.count;
    [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    [self.switches setObject:sw forKey:key];

    UIView *row = [[UIView alloc] initWithFrame:CGRectZero];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:l];
    [row addSubview:sw];

    [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2].active = YES;
    [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor].active = YES;
    [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-2].active = YES;
    [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor].active = YES;
    [l.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-8].active = YES;
    [row.heightAnchor constraintEqualToConstant:44].active = YES;
    return row;
}

- (UIView *)sliderRow:(NSString *)title key:(NSString *)key min:(double)mn max:(double)mx
{
    NAConfig *cfg = [NAConfig shared];

    UILabel *l = NALabel(title, 13.0, [UIColor colorWithWhite:0.94 alpha:1.0], UIFontWeightMedium);
    l.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *val = NALabel(@"", 12.5, NAGoldBright(), UIFontWeightBold);
    val.textAlignment = NSTextAlignmentRight;
    val.translatesAutoresizingMaskIntoConstraints = NO;

    UISlider *s = [[UISlider alloc] initWithFrame:CGRectZero];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    s.minimumValue = (float)mn;
    s.maximumValue = (float)mx;
    s.minimumTrackTintColor = NAGold();
    s.maximumTrackTintColor = [UIColor colorWithWhite:0.22 alpha:1.0];
    s.thumbTintColor = NAGoldBright();
    s.value = (float)[[cfg valueForKey:key] doubleValue];
    [s addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    objc_setAssociatedObject(s, &kNAAssocKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.sliderLabels setObject:val forKey:key];

    UIView *row = [[UIView alloc] initWithFrame:CGRectZero];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:l];
    [row addSubview:val];
    [row addSubview:s];

    [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2].active = YES;
    [l.topAnchor constraintEqualToAnchor:row.topAnchor constant:2].active = YES;
    [val.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-2].active = YES;
    [val.centerYAnchor constraintEqualToAnchor:l.centerYAnchor].active = YES;
    [val.widthAnchor constraintEqualToConstant:54].active = YES;
    [l.trailingAnchor constraintLessThanOrEqualToAnchor:val.leadingAnchor constant:-6].active = YES;
    [s.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2].active = YES;
    [s.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-2].active = YES;
    [s.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-2].active = YES;
    [row.heightAnchor constraintEqualToConstant:62].active = YES;

    [self updateSliderLabel:key value:[s value]];
    return row;
}

- (void)updateSliderLabel:(NSString *)key value:(float)v
{
    UILabel *val = [self.sliderLabels objectForKey:key];
    if (!val) return;
    if ([key isEqualToString:@"aimDelay"]) {
        val.text = [NSString stringWithFormat:@"%.2f ث", v];
    } else {
        val.text = [NSString stringWithFormat:@"%.2f", v];
    }
}

- (UIView *)modeRow
{
    UIView *box = [[UIView alloc] initWithFrame:CGRectZero];
    box.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *h = [[UIStackView alloc] initWithFrame:CGRectZero];
    h.axis = UILayoutConstraintAxisHorizontal;
    h.distribution = UIStackViewDistributionFillEqually;
    h.spacing = 6.0;
    h.translatesAutoresizingMaskIntoConstraints = NO;

    NSArray *titles = @[ @"شرس", @"آمن", @"محاكاة" ];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold];
        b.tag = i;
        b.layer.cornerRadius = 9.0;
        b.layer.borderWidth = 1.0;
        b.layer.borderColor = NAGoldWithAlpha(0.55).CGColor;
        b.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.045];
        [b addTarget:self action:@selector(modeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [h addArrangedSubview:b];
        [self.modeButtons addObject:b];
    }
    [box addSubview:h];

    [h.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:2].active = YES;
    [h.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-2].active = YES;
    [h.topAnchor constraintEqualToAnchor:box.topAnchor].active = YES;
    [h.heightAnchor constraintEqualToConstant:38].active = YES;
    [box.heightAnchor constraintEqualToConstant:46].active = YES;

    [self refreshModeButtons];
    return box;
}

- (UIView *)stepperRow:(NSString *)title key:(NSString *)key step:(double)step
{
    UILabel *l = NALabel(title, 13.0, [UIColor colorWithWhite:0.94 alpha:1.0], UIFontWeightMedium);
    l.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *minus = [UIButton buttonWithType:UIButtonTypeSystem];
    minus.translatesAutoresizingMaskIntoConstraints = NO;
    [minus setTitle:@"−" forState:UIControlStateNormal];
    [minus setTitleColor:NAGoldBright() forState:UIControlStateNormal];
    minus.titleLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightBold];
    minus.layer.cornerRadius = 7.0;
    minus.layer.borderWidth = 1.0;
    minus.layer.borderColor = NAGoldWithAlpha(0.45).CGColor;
    minus.tag = (NSInteger)(step * 100000.0);
    objc_setAssociatedObject(minus, &kNAAssocKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [minus addTarget:self action:@selector(stepMinus:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *plus = [UIButton buttonWithType:UIButtonTypeSystem];
    plus.translatesAutoresizingMaskIntoConstraints = NO;
    [plus setTitle:@"+" forState:UIControlStateNormal];
    [plus setTitleColor:NAGoldBright() forState:UIControlStateNormal];
    plus.titleLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightBold];
    plus.layer.cornerRadius = 7.0;
    plus.layer.borderWidth = 1.0;
    plus.layer.borderColor = NAGoldWithAlpha(0.45).CGColor;
    plus.tag = (NSInteger)(step * 100000.0);
    objc_setAssociatedObject(plus, &kNAAssocKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [plus addTarget:self action:@selector(stepPlus:) forControlEvents:UIControlEventTouchUpInside];

    UIView *row = [[UIView alloc] initWithFrame:CGRectZero];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:l];
    [row addSubview:minus];
    [row addSubview:plus];

    [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2].active = YES;
    [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor].active = YES;
    [plus.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-2].active = YES;
    [plus.centerYAnchor constraintEqualToAnchor:row.centerYAnchor].active = YES;
    [plus.widthAnchor constraintEqualToConstant:34].active = YES;
    [plus.heightAnchor constraintEqualToConstant:30].active = YES;
    [minus.trailingAnchor constraintEqualToAnchor:plus.leadingAnchor constant:-6].active = YES;
    [minus.centerYAnchor constraintEqualToAnchor:row.centerYAnchor].active = YES;
    [minus.widthAnchor constraintEqualToConstant:34].active = YES;
    [minus.heightAnchor constraintEqualToConstant:30].active = YES;
    [l.trailingAnchor constraintLessThanOrEqualToAnchor:minus.leadingAnchor constant:-6].active = YES;
    [row.heightAnchor constraintEqualToConstant:40].active = YES;
    return row;
}

/* ---------- بناء الواجهة ---------- */

- (void)buildUI
{
    self.translatesAutoresizingMaskIntoConstraints = NO;

    /* خلفية سوداء + حدود ذهبية متوهجة */
    self.backgroundColor = NAInk();
    self.layer.cornerRadius = 20.0;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = NAGoldWithAlpha(0.55).CGColor;
    self.layer.shadowColor = NAGold().CGColor;
    self.layer.shadowRadius = 18.0;
    self.layer.shadowOpacity = 0.55;
    self.layer.shadowOffset = CGSizeMake(0, 0);
    self.layer.masksToBounds = NO;

    /* ---------- الترويسة ---------- */
    UIView *header = [[UIView alloc] initWithFrame:CGRectZero];
    header.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *mono = NALabel(@"NS", 25.0, NAGoldBright(), UIFontWeightHeavy);
    mono.translatesAutoresizingMaskIntoConstraints = NO;
    mono.layer.shadowColor = NAGold().CGColor;
    mono.layer.shadowRadius = 9.0;
    mono.layer.shadowOpacity = 0.95;
    mono.layer.shadowOffset = CGSizeZero;
    mono.layer.masksToBounds = NO;

    UILabel *title = NALabel(@"NASSER X SARI", 12.5, [UIColor colorWithWhite:0.95 alpha:1.0], UIFontWeightHeavy);
    title.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *sub = NALabel(@"8 BALL POOL · AUTOPLAY", 9.5, NAGoldWithAlpha(0.75), UIFontWeightSemibold);
    sub.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setTitle:@"✕" forState:UIControlStateNormal];
    [close setTitleColor:NAGold() forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];

    [header addSubview:mono];
    [header addSubview:title];
    [header addSubview:sub];
    [header addSubview:close];

    [mono.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16].active = YES;
    [mono.centerYAnchor constraintEqualToAnchor:header.centerYAnchor].active = YES;
    [title.leadingAnchor constraintEqualToAnchor:mono.trailingAnchor constant:10].active = YES;
    [title.bottomAnchor constraintEqualToAnchor:header.centerYAnchor constant:-1].active = YES;
    [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor].active = YES;
    [sub.topAnchor constraintEqualToAnchor:header.centerYAnchor constant:2].active = YES;
    [close.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-12].active = YES;
    [close.centerYAnchor constraintEqualToAnchor:header.centerYAnchor].active = YES;
    [close.widthAnchor constraintEqualToConstant:32].active = YES;
    [close.heightAnchor constraintEqualToConstant:32].active = YES;
    [header.heightAnchor constraintEqualToConstant:64].active = YES;

    /* ---------- المحتوى ---------- */
    self.scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.scroll.showsVerticalScrollIndicator = NO;
    self.scroll.alwaysBounceVertical = YES;

    self.stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 4.0;
    self.stack.alignment = UIStackViewAlignmentFill;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;

    [self.stack addArrangedSubview:[self sectionHeader:@"نمط اللعب"]];
    [self.stack addArrangedSubview:[self modeRow]];

    /* سطر التشخيص: يُحدَّث عند فتح القائمة */
    self.statusLabel = NALabel(@"debug: —", 10.5, NAGoldWithAlpha(0.85), UIFontWeightSemibold);
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.numberOfLines = 2;
    [self.statusLabel.heightAnchor constraintEqualToConstant:28.0].active = YES;
    [self.stack addArrangedSubview:self.statusLabel];

    [self.stack addArrangedSubview:[self sectionHeader:@"التشغيل التلقائي"]];
    [self.stack addArrangedSubview:[self switchRow:@"أوتو بلاي" key:@"autoPlay"]];
    [self.stack addArrangedSubview:[self sliderRow:@"قوة الضربة" key:@"powerScale" min:0.30 max:1.00]];
    [self.stack addArrangedSubview:[self sliderRow:@"تأخير قبل الضربة" key:@"aimDelay" min:0.0 max:2.0]];
    [self.stack addArrangedSubview:[self sectionHeader:@"الخطوط والتوقع"]];
    [self.stack addArrangedSubview:[self switchRow:@"خطوط توقع لكل كرة" key:@"aimLines"]];
    [self.stack addArrangedSubview:[self switchRow:@"الكرة الوهمية" key:@"ghostBall"]];
    [self.stack addArrangedSubview:[self sliderRow:@"سماكة/قوة الخط" key:@"predictPower" min:0.50 max:1.00]];
    [self.stack addArrangedSubview:[self sliderRow:@"شفافية الكرة الوهمية" key:@"ghostAlpha" min:0.0 max:1.0]];
    [self.stack addArrangedSubview:[self sectionHeader:@"الطاولة"]];
    [self.stack addArrangedSubview:[self switchRow:@"إضاءة الجيوب أخضر/أحمر" key:@"pocketLights"]];
    [self.stack addArrangedSubview:[self switchRow:@"ضربة الحافة الداخلية" key:@"edgeShot"]];
    [self.stack addArrangedSubview:[self switchRow:@"ضربات البنك" key:@"bankShots"]];
    [self.stack addArrangedSubview:[self stepperRow:@"قفل الجيب (-1 تلقائي)" key:@"lockedPocket" step:1.0]];
    [self.stack addArrangedSubview:[self sectionHeader:@"معايرة الرسم"]];
    [self.stack addArrangedSubview:[self stepperRow:@"إزاحة أفقية" key:@"nudgeX" step:2.0]];
    [self.stack addArrangedSubview:[self stepperRow:@"إزاحة عمودية" key:@"nudgeY" step:2.0]];
    [self.stack addArrangedSubview:[self stepperRow:@"مقياس" key:@"nudgeScale" step:0.01]];

    [self.scroll addSubview:self.stack];
    [self addSubview:header];
    [self addSubview:self.scroll];

    UILabel *footer = NALabel(@"NASSER X SARI · v3.7", 9.0, NAGoldWithAlpha(0.55), UIFontWeightSemibold);
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    footer.textAlignment = NSTextAlignmentCenter;
    [self addSubview:footer];

    /* ---------- القيود ---------- */
    [header.topAnchor constraintEqualToAnchor:self.topAnchor].active = YES;
    [header.leadingAnchor constraintEqualToAnchor:self.leadingAnchor].active = YES;
    [header.trailingAnchor constraintEqualToAnchor:self.trailingAnchor].active = YES;

    [self.scroll.topAnchor constraintEqualToAnchor:header.bottomAnchor].active = YES;
    [self.scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12].active = YES;
    [self.scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12].active = YES;
    [self.scroll.bottomAnchor constraintEqualToAnchor:footer.topAnchor constant:-6].active = YES;

    [self.stack.topAnchor constraintEqualToAnchor:self.scroll.topAnchor].active = YES;
    [self.stack.leadingAnchor constraintEqualToAnchor:self.scroll.leadingAnchor].active = YES;
    [self.stack.trailingAnchor constraintEqualToAnchor:self.scroll.trailingAnchor].active = YES;
    [self.stack.bottomAnchor constraintEqualToAnchor:self.scroll.bottomAnchor].active = YES;
    [self.stack.widthAnchor constraintEqualToAnchor:self.scroll.widthAnchor].active = YES;

    [footer.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8].active = YES;
    [footer.leadingAnchor constraintEqualToAnchor:self.leadingAnchor].active = YES;
    [footer.trailingAnchor constraintEqualToAnchor:self.trailingAnchor].active = YES;
    [footer.heightAnchor constraintEqualToConstant:14].active = YES;
}

/* ---------- الأحداث ---------- */

- (void)refreshModeButtons
{
    NSInteger mode = [NAConfig shared].mode;
    for (UIButton *b in self.modeButtons) {
        BOOL on = (b.tag == mode);
        b.backgroundColor = on ? NAGoldWithAlpha(0.90) : [UIColor colorWithWhite:1.0 alpha:0.045];
        [b setTitleColor:on ? [UIColor blackColor] : [UIColor colorWithWhite:0.92 alpha:1.0]
                forState:UIControlStateNormal];
        b.layer.shadowColor = NAGold().CGColor;
        b.layer.shadowOpacity = on ? 0.8f : 0.0f;
        b.layer.shadowRadius = on ? 8.0 : 0.0;
        b.layer.shadowOffset = CGSizeZero;
        b.layer.masksToBounds = NO;
    }
}

- (void)refreshAll
{
    if (self.statusLabel) {
        NSString *s = NAGetDebugStatus();
        if (s) self.statusLabel.text = s;
    }
    NAConfig *cfg = [NAConfig shared];
    for (NSString *key in self.switches) {
        UISwitch *sw = [self.switches objectForKey:key];
        sw.on = [[cfg valueForKey:key] boolValue];
    }
    for (NSString *key in self.sliderLabels) {
        [self updateSliderLabel:key value:(float)[[cfg valueForKey:key] doubleValue]];
    }
    [self refreshModeButtons];
}

- (void)switchChanged:(UISwitch *)sw
{
    NSString *key = nil;
    for (NSString *k in self.switches) {
        if ([self.switches objectForKey:k] == sw) { key = k; break; }
    }
    if (!key) return;
    [[NAConfig shared] setValue:@(sw.on) forKey:key];
    [[NAConfig shared] persist];
    [[NAMenuController shared] refreshUI];
}

- (void)sliderChanged:(UISlider *)s
{
    NSString *key = objc_getAssociatedObject(s, &kNAAssocKey);
    if (!key) return;
    [[NAConfig shared] setValue:@(s.value) forKey:key];
    [self updateSliderLabel:key value:[s value]];
    [[NAConfig shared] persist];
}

- (void)modeTapped:(UIButton *)b
{
    [NAConfig shared].mode = b.tag;
    [[NAConfig shared] persist];
    [self refreshModeButtons];
    [[NAMenuController shared] refreshUI];
}

- (void)stepPlus:(UIButton *)b   { [self applyStep:b sign:1.0]; }
- (void)stepMinus:(UIButton *)b  { [self applyStep:b sign:-1.0]; }

- (void)applyStep:(UIButton *)b sign:(double)sign
{
    NSString *key = objc_getAssociatedObject(b, &kNAAssocKey);
    if (!key) return;
    double step = (double)b.tag / 100000.0;
    NAConfig *cfg = [NAConfig shared];
    double v = [[cfg valueForKey:key] doubleValue] + sign * step;
    if ([key isEqualToString:@"nudgeScale"]) {
        v = MAX(0.50, MIN(2.00, v));
    } else if ([key isEqualToString:@"lockedPocket"]) {
        v = MAX(-1.0, MIN(5.0, v));
    } else {
        v = MAX(-400.0, MIN(400.0, v));
    }
    [cfg setValue:@(v) forKey:key];
    [cfg persist];
}

- (void)closeTapped
{
    [[NAMenuController shared] hideMenu];
}

@end

/* ============================ المتحكم ============================ */

@interface NAMenuController () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIButton *floatButton;
@property (nonatomic, strong) UIButton *toggleButton;
@property (nonatomic, strong) NAMenuPanel *panel;
@property (nonatomic, weak) UIWindow *hostWindow;
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, assign) BOOL menuVisible;
@property (nonatomic, assign) CGPoint floatCenter;
@end

@implementation NAMenuController

+ (instancetype)shared
{
    static NAMenuController *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[NAMenuController alloc] init]; });
    return inst;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _floatCenter = CGPointMake(-1, -1);
    }
    return self;
}

- (UIWindow *)keyWindowNow
{
    UIApplication *app = [UIApplication sharedApplication];
    if ([app respondsToSelector:@selector(keyWindow)]) {
        UIWindow *w = [app performSelector:@selector(keyWindow)];
        if (w) return w;
    }
    NSArray *wins = [app windows];
    for (UIWindow *w in wins) {
        if (w.isKeyWindow) return w;
    }
    return [wins firstObject];
}

- (void)install
{
    if (self.installed) return;

    UIWindow *win = [self keyWindowNow];
    if (!win) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self install]; });
        return;
    }
    self.hostWindow = win;
    self.installed = YES;

    CGFloat w = 46.0, h = 44.0;
    CGPoint c = self.floatCenter;
    if (c.x < 0) c = CGPointMake(win.bounds.size.width - 40.0, 150.0);

    /* ---------- الزر العائم: حرفان NS بدون أي دائرة ---------- */
    UIButton *fb = [UIButton buttonWithType:UIButtonTypeCustom];
    fb.frame = CGRectMake(c.x - w / 2.0, c.y - h / 2.0, w, h);
    fb.backgroundColor = [UIColor clearColor];
    [fb setTitle:@"NS" forState:UIControlStateNormal];
    [fb setTitleColor:NAGoldBright() forState:UIControlStateNormal];
    fb.titleLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightHeavy];
    fb.layer.shadowColor = NAGold().CGColor;
    fb.layer.shadowRadius = 10.0;
    fb.layer.shadowOpacity = 0.9;
    fb.layer.shadowOffset = CGSizeZero;
    fb.layer.masksToBounds = NO;
    [fb addTarget:self action:@selector(floatTapped) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                          action:@selector(floatPanned:)];
    pan.delegate = self;
    [fb addGestureRecognizer:pan];

    /* نبضة توهج */
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"shadowOpacity"];
    pulse.fromValue = @0.45;
    pulse.toValue = @1.0;
    pulse.duration = 1.4;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    [fb.layer addAnimation:pulse forKey:@"naPulse"];

    [win addSubview:fb];
    self.floatButton = fb;

    /* ---------- مفتاح تشغيل/إيقاف تحته ---------- */
    UIButton *tb = [UIButton buttonWithType:UIButtonTypeCustom];
    tb.frame = CGRectMake(c.x - 40.0, CGRectGetMaxY(fb.frame) + 4.0, 80.0, 26.0);
    tb.layer.cornerRadius = 13.0;
    tb.layer.borderWidth = 1.0;
    tb.layer.borderColor = NAGoldWithAlpha(0.75).CGColor;
    tb.backgroundColor = [UIColor colorWithWhite:0.02 alpha:0.72];
    tb.titleLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightHeavy];
    [tb addTarget:self action:@selector(toggleTapped) forControlEvents:UIControlEventTouchUpInside];
    [win addSubview:tb];
    self.toggleButton = tb;

    [self refreshUI];

    /* ---------- اللوحة ---------- */
    NAMenuPanel *panel = [[NAMenuPanel alloc] initWithFrame:CGRectZero];
    panel.hidden = YES;
    panel.alpha = 0.0;
    [win addSubview:panel];
    self.panel = panel;

    CGFloat maxH = win.bounds.size.height - 90.0;
    CGFloat panelH = MIN(MAX(maxH, 320.0), 600.0);
    [panel.widthAnchor constraintEqualToConstant:318.0].active = YES;
    [panel.heightAnchor constraintEqualToConstant:panelH].active = YES;
    [panel.centerXAnchor constraintEqualToAnchor:win.centerXAnchor].active = YES;
    [panel.centerYAnchor constraintEqualToAnchor:win.centerYAnchor].active = YES;
}

/* عند تدوير الشاشة/دخول المباراة قد تُستبدل نافذة اللعبة:
 * إن لم تعد القائمة على النافذة الرئيسية الحالية، أعد إلحاقها فوراً. */
- (void)ensureAttached
{
    UIWindow *kw = [self keyWindowNow];
    if (!kw) return;
    if (self.floatButton && self.floatButton.superview && self.floatButton.window == kw) return;
    if (!self.floatButton && self.installed) return;

    self.installed = NO;
    self.hostWindow = nil;
    self.floatButton = nil;
    self.toggleButton = nil;
    self.panel = nil;
    self.menuVisible = NO;
    [self install];
}

- (void)floatTapped
{
    CABasicAnimation *pop = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    pop.fromValue = @1.0;
    pop.toValue = @1.22;
    pop.duration = 0.09;
    pop.autoreverses = YES;
    [self.floatButton.layer addAnimation:pop forKey:@"naPop"];
    [self toggleMenu];
}

- (void)floatPanned:(UIPanGestureRecognizer *)g
{
    UIView *v = self.floatButton;
    CGPoint t = [g translationInView:v.superview];
    CGPoint c = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    UIWindow *win = v.window;
    CGFloat hx = v.bounds.size.width / 2.0, hy = v.bounds.size.height / 2.0;
    c.x = MAX(hx + 4.0, MIN(win.bounds.size.width - hx - 4.0, c.x));
    c.y = MAX(hy + 40.0, MIN(win.bounds.size.height - hy - 60.0, c.y));
    v.center = c;
    self.toggleButton.center = CGPointMake(c.x, c.y + hy + 17.0);
    [g setTranslation:CGPointZero inView:v.superview];
    if (g.state == UIGestureRecognizerStateEnded) {
        self.floatCenter = c;
    }
}

- (void)toggleTapped
{
    NAConfig *cfg = [NAConfig shared];
    cfg.enabled = !cfg.enabled;
    [cfg persist];
    [self refreshUI];
}

- (void)refreshUI
{
    NAConfig *cfg = [NAConfig shared];
    NSString *t = cfg.enabled ? @"ON" : @"OFF";
    [self.toggleButton setTitle:t forState:UIControlStateNormal];
    [self.toggleButton setTitleColor:cfg.enabled ? [UIColor blackColor] : NAGoldBright()
                            forState:UIControlStateNormal];
    self.toggleButton.backgroundColor = cfg.enabled ? NAGoldWithAlpha(0.92)
                                                    : [UIColor colorWithWhite:0.02 alpha:0.72];
    self.toggleButton.layer.borderColor = NAGoldWithAlpha(0.75).CGColor;
}

- (void)showMenu
{
    if (!self.panel || self.menuVisible) return;
    [self.panel refreshAll];
    self.menuVisible = YES;
    self.panel.hidden = NO;
    self.panel.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.24
                          delay:0.0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.4
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.panel.alpha = 1.0;
        self.panel.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)hideMenu
{
    if (!self.menuVisible) return;
    self.menuVisible = NO;
    [UIView animateWithDuration:0.16
                     animations:^{
        self.panel.alpha = 0.0;
        self.panel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        self.panel.hidden = YES;
    }];
}

- (void)toggleMenu
{
    if (self.menuVisible) [self hideMenu];
    else [self showMenu];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o
{
    return YES;
}

@end

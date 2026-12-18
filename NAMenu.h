/*
 * NAMenu.h — Nasser X Sari : الزر العائم + اللوحة الذهبية
 */

#import <UIKit/UIKit.h>

@interface NAMenuController : NSObject

+ (instancetype)shared;
- (void)install;
- (void)ensureAttached;
- (void)showMenu;
- (void)hideMenu;
- (void)toggleMenu;
- (void)refreshUI;

@end

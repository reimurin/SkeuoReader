#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SRPaperTheme) {
    SRPaperThemeIvory = 0,     // 象牙棉纸 (matching Reader-Icon!)
    SRPaperThemeParchment = 1, // 暖羊皮纸
    SRPaperThemeSage = 2,      // 护眼淡青
    SRPaperThemeMidnight = 3   // 深夜墨蓝
};

@interface SRTheme : NSObject

+ (void)applyGlobalAppearance;
+ (BOOL)isPad;

// Reader-Icon inspired palette
+ (UIColor *)petrolColor;
+ (UIColor *)petrolDarkColor;
+ (UIColor *)ivoryColor;
+ (UIColor *)cardColor;
+ (UIColor *)cardBorderColor;
+ (UIColor *)brassColor;
+ (UIColor *)brassLightColor;
+ (UIColor *)crimsonColor;
+ (UIColor *)inkColor;
+ (UIColor *)secondaryTextColor;
+ (UIColor *)shelfBgColor;

// Paper theme helpers
+ (UIColor *)paperBackground:(SRPaperTheme)theme;
+ (UIColor *)paperText:(SRPaperTheme)theme;
+ (UIColor *)paperSubText:(SRPaperTheme)theme;
+ (UIColor *)paperCardBg:(SRPaperTheme)theme;
+ (UIColor *)paperBorder:(SRPaperTheme)theme;
+ (NSString *)paperName:(SRPaperTheme)theme;

// Format badge color
+ (UIColor *)colorForFormat:(NSString *)fmt;

// Typography (respects SRSettings fontScale)
+ (UIFont *)uiFont:(CGFloat)size bold:(BOOL)bold;
+ (UIFont *)readerFont:(CGFloat)size bold:(BOOL)bold family:(NSInteger)family;
+ (UIFont *)monoFont:(CGFloat)size;

// Helpers
+ (void)styleCard:(UIView *)view;
+ (UIButton *)glossyButtonWithTitle:(NSString *)title top:(UIColor *)top bottom:(UIColor *)bot;
+ (UIImage *)gradientImageTop:(UIColor *)top bottom:(UIColor *)bottom height:(CGFloat)h cornerRadius:(CGFloat)r;
+ (NSString *)formatBytes:(unsigned long long)bytes;
+ (UIColor *)colorFromHex:(NSString *)hex fallback:(UIColor *)fallback;

@end

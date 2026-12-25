#import "SRTheme.h"
#import "../Services/SRSettings.h"
#import <QuartzCore/QuartzCore.h>

@implementation SRTheme

+ (BOOL)isPad {
    return (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad);
}

+ (UIColor *)petrolColor {
    return [UIColor colorWithRed:0.08f green:0.25f blue:0.36f alpha:1.0f]; // #14405C
}

+ (UIColor *)petrolDarkColor {
    return [UIColor colorWithRed:0.04f green:0.15f blue:0.23f alpha:1.0f]; // #0A263B
}

+ (UIColor *)ivoryColor {
    return [UIColor colorWithRed:0.97f green:0.94f blue:0.88f alpha:1.0f]; // #F7F0E0
}

+ (UIColor *)cardColor {
    return [UIColor colorWithRed:0.99f green:0.97f blue:0.93f alpha:1.0f];
}

+ (UIColor *)cardBorderColor {
    return [UIColor colorWithRed:0.82f green:0.76f blue:0.66f alpha:1.0f];
}

+ (UIColor *)brassColor {
    return [UIColor colorWithRed:0.67f green:0.52f blue:0.22f alpha:1.0f]; // #AB8538
}

+ (UIColor *)brassLightColor {
    return [UIColor colorWithRed:0.87f green:0.72f blue:0.38f alpha:1.0f]; // #DEB861
}

+ (UIColor *)crimsonColor {
    return [UIColor colorWithRed:0.64f green:0.11f blue:0.13f alpha:1.0f]; // #A31C21
}

+ (UIColor *)inkColor {
    return [UIColor colorWithRed:0.10f green:0.17f blue:0.24f alpha:1.0f]; // #1A2B3D
}

+ (UIColor *)secondaryTextColor {
    return [UIColor colorWithRed:0.38f green:0.42f blue:0.47f alpha:1.0f];
}

+ (UIColor *)shelfBgColor {
    return [UIColor colorWithRed:0.92f green:0.89f blue:0.82f alpha:1.0f];
}

+ (UIColor *)paperBackground:(SRPaperTheme)theme {
    switch (theme) {
        case SRPaperThemeParchment: return [UIColor colorWithRed:0.93f green:0.87f blue:0.74f alpha:1.0f];
        case SRPaperThemeSage:      return [UIColor colorWithRed:0.83f green:0.90f blue:0.82f alpha:1.0f];
        case SRPaperThemeMidnight:  return [UIColor colorWithRed:0.08f green:0.12f blue:0.17f alpha:1.0f];
        default:                    return [UIColor colorWithRed:0.97f green:0.94f blue:0.88f alpha:1.0f];
    }
}

+ (UIColor *)paperText:(SRPaperTheme)theme {
    if (theme == SRPaperThemeMidnight) {
        return [UIColor colorWithRed:0.82f green:0.85f blue:0.89f alpha:1.0f];
    }
    return [self inkColor];
}

+ (UIColor *)paperSubText:(SRPaperTheme)theme {
    if (theme == SRPaperThemeMidnight) {
        return [UIColor colorWithRed:0.55f green:0.61f blue:0.68f alpha:1.0f];
    }
    return [self secondaryTextColor];
}

+ (UIColor *)paperCardBg:(SRPaperTheme)theme {
    switch (theme) {
        case SRPaperThemeParchment: return [UIColor colorWithRed:0.89f green:0.82f blue:0.68f alpha:1.0f];
        case SRPaperThemeSage:      return [UIColor colorWithRed:0.78f green:0.85f blue:0.77f alpha:1.0f];
        case SRPaperThemeMidnight:  return [UIColor colorWithRed:0.12f green:0.17f blue:0.24f alpha:1.0f];
        default:                    return [UIColor colorWithRed:0.94f green:0.90f blue:0.82f alpha:1.0f];
    }
}

+ (UIColor *)paperBorder:(SRPaperTheme)theme {
    if (theme == SRPaperThemeMidnight) {
        return [UIColor colorWithRed:0.24f green:0.31f blue:0.40f alpha:1.0f];
    }
    return [self cardBorderColor];
}

+ (NSString *)paperName:(SRPaperTheme)theme {
    switch (theme) {
        case SRPaperThemeParchment: return @"羊皮";
        case SRPaperThemeSage:      return @"淡青";
        case SRPaperThemeMidnight:  return @"墨夜";
        default:                    return @"象牙";
    }
}

+ (UIColor *)colorForFormat:(NSString *)fmt {
    NSString *f = [fmt lowercaseString];
    if ([f isEqualToString:@"pdf"]) return [UIColor colorWithRed:0.72f green:0.16f blue:0.18f alpha:1.0f];
    if ([f isEqualToString:@"docx"] || [f isEqualToString:@"doc"]) return [UIColor colorWithRed:0.16f green:0.37f blue:0.67f alpha:1.0f];
    if ([f isEqualToString:@"xlsx"] || [f isEqualToString:@"csv"]) return [UIColor colorWithRed:0.15f green:0.50f blue:0.28f alpha:1.0f];
    if ([f isEqualToString:@"pptx"]) return [UIColor colorWithRed:0.78f green:0.36f blue:0.12f alpha:1.0f];
    if ([f isEqualToString:@"md"]) return [UIColor colorWithRed:0.42f green:0.28f blue:0.62f alpha:1.0f];
    return [UIColor colorWithRed:0.34f green:0.40f blue:0.44f alpha:1.0f];
}

+ (UIFont *)uiFont:(CGFloat)size bold:(BOOL)bold {
    CGFloat scale = [SRSettings shared].uiScale;
    CGFloat pt = roundf(size * scale);
    NSString *name = bold ? @"STHeitiSC-Medium" : @"STHeitiSC-Light";
    UIFont *f = [UIFont fontWithName:name size:pt];
    return f ?: (bold ? [UIFont boldSystemFontOfSize:pt] : [UIFont systemFontOfSize:pt]);
}

+ (UIFont *)readerFont:(CGFloat)size bold:(BOOL)bold family:(NSInteger)family {
    if (family == 1) {
        // Serif aesthetic for classic books (Georgia / fallback STSongti-SC)
        NSString *name = bold ? @"Georgia-Bold" : @"Georgia";
        UIFont *f = [UIFont fontWithName:name size:size];
        if (f) return f;
    } else if (family == 2) {
        return [self monoFont:size];
    }
    NSString *name = bold ? @"STHeitiSC-Medium" : @"STHeitiSC-Light";
    UIFont *f = [UIFont fontWithName:name size:size];
    return f ?: (bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size]);
}

+ (UIFont *)monoFont:(CGFloat)size {
    UIFont *f = [UIFont fontWithName:@"Courier" size:size];
    return f ?: [UIFont systemFontOfSize:size];
}

+ (void)applyGlobalAppearance {
    UIImage *navBg = [[UIImage imageNamed:@"nav_bar_bg.png"] resizableImageWithCapInsets:UIEdgeInsetsMake(0, 2, 0, 2)];
    [[UINavigationBar appearance] setBackgroundImage:navBg forBarMetrics:UIBarMetricsDefault];
    [[UINavigationBar appearance] setTintColor:[self petrolDarkColor]];
    [[UINavigationBar appearance] setTitleTextAttributes:@{
        UITextAttributeFont: [UIFont fontWithName:@"STHeitiSC-Medium" size:18.0f] ?: [UIFont boldSystemFontOfSize:18.0f],
        UITextAttributeTextColor: [self ivoryColor],
        UITextAttributeTextShadowColor: [UIColor colorWithWhite:0.0f alpha:0.65f],
        UITextAttributeTextShadowOffset: [NSValue valueWithUIOffset:UIOffsetMake(0, -1)]
    }];
    [[UITabBar appearance] setTintColor:[self petrolDarkColor]];
    [[UITabBar appearance] setSelectedImageTintColor:[self brassLightColor]];
}

// NO shouldRasterize + shadowOpacity (A5 GPU performance rule from SkeuoBili!)
+ (void)styleCard:(UIView *)view {
    view.backgroundColor = [self cardColor];
    view.layer.cornerRadius = 6.0f;
    view.layer.borderWidth = 1.0f;
    view.layer.borderColor = [self cardBorderColor].CGColor;
    view.clipsToBounds = YES;
}

+ (UIImage *)gradientImageTop:(UIColor *)top bottom:(UIColor *)bottom height:(CGFloat)h cornerRadius:(CGFloat)r {
    CGSize sz = CGSizeMake(MAX(20.0f, r * 2.0f + 4.0f), h);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, sz.width, sz.height) cornerRadius:r];
    CGContextSaveGState(ctx);
    [path addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[ (__bridge id)top.CGColor, (__bridge id)bottom.CGColor ];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(0, h), 0);
    // Subtle iOS 6 glossy top highlight
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1.0f alpha:0.18f].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, sz.width, h * 0.45f));
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(ctx);
    [[UIColor colorWithWhite:0.0f alpha:0.25f] setStroke];
    path.lineWidth = 1.0f;
    [path stroke];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(r, r + 1, r, r + 1)];
}

+ (UIButton *)glossyButtonWithTitle:(NSString *)title top:(UIColor *)top bottom:(UIColor *)bot {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImage *bg = [self gradientImageTop:top bottom:bot height:40.0f cornerRadius:7.0f];
    [btn setBackgroundImage:bg forState:UIControlStateNormal];
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [btn setTitleShadowColor:[UIColor colorWithWhite:0.0f alpha:0.45f] forState:UIControlStateNormal];
    btn.titleLabel.shadowOffset = CGSizeMake(0, -1);
    btn.titleLabel.font = [self uiFont:15.0f bold:YES];
    return btn;
}

+ (NSString *)formatBytes:(unsigned long long)bytes {
    if (bytes >= 1024ULL * 1024 * 1024) return [NSString stringWithFormat:@"%.2f GB", bytes / 1073741824.0];
    if (bytes >= 1024ULL * 1024) return [NSString stringWithFormat:@"%.1f MB", bytes / 1048576.0];
    if (bytes >= 1024ULL) return [NSString stringWithFormat:@"%llu KB", (bytes + 1023) / 1024];
    return [NSString stringWithFormat:@"%llu B", bytes];
}

+ (UIColor *)colorFromHex:(NSString *)hex fallback:(UIColor *)fallback {
    if (!hex.length) return fallback;
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length != 6) return fallback;
    unsigned int val = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&val]) return fallback;
    CGFloat r = ((val >> 16) & 0xFF) / 255.0f;
    CGFloat g = ((val >> 8) & 0xFF) / 255.0f;
    CGFloat b = (val & 0xFF) / 255.0f;
    return [UIColor colorWithRed:r green:g blue:b alpha:1.0f];
}

@end

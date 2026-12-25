#import "SRSettings.h"

static NSString *const kPrefsPath = @"/var/mobile/Library/Preferences/SkeuoReader/settings.plist";

@implementation SRSettings

+ (instancetype)shared {
    static SRSettings *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [[SRSettings alloc] init];
        [s load];
    });
    return s;
}

- (void)load {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    BOOL isPad = [SRTheme isPad];
    self.uiScale = d[@"uiScale"] ? [d[@"uiScale"] floatValue] : (isPad ? 1.15f : 1.0f);
    self.readerFontSize = d[@"readerFontSize"] ? [d[@"readerFontSize"] floatValue] : (isPad ? 20.0f : 17.0f);
    self.lineHeight = d[@"lineHeight"] ? [d[@"lineHeight"] floatValue] : 1.65f;
    self.fontFamily = d[@"fontFamily"] ? [d[@"fontFamily"] integerValue] : 0;
    self.paperTheme = d[@"paperTheme"] ? (SRPaperTheme)[d[@"paperTheme"] integerValue] : SRPaperThemeIvory;
    self.pdfCropMargins = d[@"pdfCropMargins"] ? [d[@"pdfCropMargins"] boolValue] : NO;
    self.novelPageTurn = d[@"novelPageTurn"] ? [d[@"novelPageTurn"] boolValue] : YES;
    self.pageTurnStyle = d[@"pageTurnStyle"] ? [d[@"pageTurnStyle"] integerValue] : 0; // default: 覆盖重叠
    self.shelfGridMode = d[@"shelfGridMode"] ? [d[@"shelfGridMode"] boolValue] : YES;
}

- (NSString *)pageTurnStyleName {
    switch (self.pageTurnStyle) {
        case 1:  return @"平移滑动";
        case 2:  return @"仿真卷页";
        case 3:  return @"淡入淡出";
        case 4:  return @"无特效";
        default: return @"覆盖重叠";
    }
}

- (void)save {
    NSString *dir = [kPrefsPath stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSDictionary *d = @{
        @"uiScale": @(self.uiScale),
        @"readerFontSize": @(self.readerFontSize),
        @"lineHeight": @(self.lineHeight),
        @"fontFamily": @(self.fontFamily),
        @"paperTheme": @(self.paperTheme),
        @"pdfCropMargins": @(self.pdfCropMargins),
        @"novelPageTurn": @(self.novelPageTurn),
        @"pageTurnStyle": @(self.pageTurnStyle),
        @"shelfGridMode": @(self.shelfGridMode)
    };
    [d writeToFile:kPrefsPath atomically:YES];
}

@end

#import <Foundation/Foundation.h>
#import "../Theme/SRTheme.h"

@interface SRSettings : NSObject
+ (instancetype)shared;

@property (nonatomic, assign) CGFloat uiScale;         // 0.90 .. 1.40 (iPad default 1.15)
@property (nonatomic, assign) CGFloat readerFontSize;  // 12 .. 32
@property (nonatomic, assign) CGFloat lineHeight;      // 1.3 .. 2.2
@property (nonatomic, assign) NSInteger fontFamily;    // 0: 黑体, 1: 衬线, 2: 等宽
@property (nonatomic, assign) SRPaperTheme paperTheme;
@property (nonatomic, assign) BOOL pdfCropMargins;
@property (nonatomic, assign) BOOL novelPageTurn;      // YES: 左右翻页, NO: 上下滚动
@property (nonatomic, assign) NSInteger pageTurnStyle; // 0: 覆盖重叠, 1: 平移滑动, 2: 仿真卷页, 3: 淡入淡出, 4: 无特效
@property (nonatomic, assign) BOOL shelfGridMode;

- (NSString *)pageTurnStyleName;
- (void)save;
@end

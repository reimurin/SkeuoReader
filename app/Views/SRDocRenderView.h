#import <UIKit/UIKit.h>
#import "../Theme/SRTheme.h"

@interface SRDocRenderView : UIView

@property (nonatomic, strong, readonly) UIScrollView *scrollView;
@property (nonatomic, assign, readonly) CGFloat contentHeight;

- (void)renderChunk:(NSDictionary *)chunk
             bookId:(NSString *)bookId
               mode:(NSString *)mode // @"novel" | @"doc" | @"original"
              theme:(SRPaperTheme)theme
           fontSize:(CGFloat)fontSize
         lineHeight:(CGFloat)lineHeight
         fontFamily:(NSInteger)fontFamily
        restoreOffY:(CGFloat)restoreOffY;

- (NSString *)currentVisibleSnippet;
- (CGFloat)readingRatio;
- (UIImage *)captureViewportSnapshot;

@end

#import <UIKit/UIKit.h>
#import "../Theme/SRTheme.h"

@interface SRSlideView : UIView
- (void)renderSlide:(NSDictionary *)slide bookId:(NSString *)bookId theme:(SRPaperTheme)theme;
@end

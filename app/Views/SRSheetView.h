#import <UIKit/UIKit.h>
#import "../Theme/SRTheme.h"

@interface SRSheetView : UIView
- (void)renderSheet:(NSDictionary *)sheet theme:(SRPaperTheme)theme fontSize:(CGFloat)fontSize;
@end

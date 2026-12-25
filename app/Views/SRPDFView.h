#import <UIKit/UIKit.h>

@interface SRPDFView : UIView

@property (nonatomic, assign, readonly) NSInteger pageCount;
@property (nonatomic, assign, readonly) NSInteger currentPage; // 0-indexed
@property (nonatomic, assign) BOOL cropMargins;

- (BOOL)openPDFAtPath:(NSString *)path;
- (void)showPage:(NSInteger)index;
- (void)applyBackgroundColor:(UIColor *)bg;
- (void)closeDocument;

@end

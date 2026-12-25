#import "SRSlideView.h"
#import "../Services/SRCoreClient.h"
#import <QuartzCore/QuartzCore.h>

@interface SRSlideView ()
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIView *stage;
@property (nonatomic, strong) UILabel *notesLabel;
@property (nonatomic, assign) CGFloat aspect;
@end

@implementation SRSlideView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.aspect = 16.0f / 9.0f;
        self.scroll = [[UIScrollView alloc] initWithFrame:self.bounds];
        self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:self.scroll];

        self.stage = [[UIView alloc] initWithFrame:CGRectZero];
        self.stage.backgroundColor = [UIColor whiteColor];
        self.stage.layer.borderWidth = 1.0f;
        self.stage.layer.borderColor = [SRTheme cardBorderColor].CGColor;
        self.stage.clipsToBounds = YES;
        [self.scroll addSubview:self.stage];

        self.notesLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.notesLabel.numberOfLines = 0;
        self.notesLabel.font = [SRTheme uiFont:13.0f bold:NO];
        self.notesLabel.backgroundColor = [UIColor clearColor];
        [self.scroll addSubview:self.notesLabel];
    }
    return self;
}

- (void)renderSlide:(NSDictionary *)slide bookId:(NSString *)bookId theme:(SRPaperTheme)theme {
    for (UIView *v in self.stage.subviews) [v removeFromSuperview];
    self.backgroundColor = [SRTheme paperBackground:theme];
    self.scroll.backgroundColor = [SRTheme paperBackground:theme];
    self.notesLabel.textColor = [SRTheme paperSubText:theme];

    self.aspect = MAX(0.6f, MIN(2.6f, [slide[@"aspect"] floatValue] ?: (16.0f / 9.0f)));
    NSString *bgHex = [slide[@"bg_color"] isKindOfClass:[NSString class]] ? slide[@"bg_color"] : nil;
    self.stage.backgroundColor = [SRTheme colorFromHex:bgHex fallback:[UIColor whiteColor]];

    CGFloat availW = MAX(280.0f, self.bounds.size.width - 24.0f);
    CGFloat stageW = availW;
    CGFloat stageH = roundf(stageW / self.aspect);
    CGFloat maxStageH = MAX(220.0f, self.bounds.size.height - 80.0f);
    if (stageH > maxStageH) {
        stageH = maxStageH;
        stageW = roundf(stageH * self.aspect);
    }
    CGFloat offX = floorf((self.bounds.size.width - stageW) * 0.5f);
    self.stage.frame = CGRectMake(offX, 16.0f, stageW, stageH);

    NSArray *elems = [slide[@"elements"] isKindOfClass:[NSArray class]] ? slide[@"elements"] : @[];
    CGFloat baseFontScale = stageW / 680.0f;

    for (NSDictionary *el in elems) {
        NSString *kind = el[@"kind"] ?: @"text";
        CGFloat x = [el[@"x"] floatValue] * stageW;
        CGFloat y = [el[@"y"] floatValue] * stageH;
        CGFloat w = MAX(18.0f, [el[@"w"] floatValue] * stageW);
        CGFloat h = MAX(14.0f, [el[@"h"] floatValue] * stageH);
        CGRect r = CGRectMake(x, y, w, h);

        if ([kind isEqualToString:@"rect"]) {
            UIView *rv = [[UIView alloc] initWithFrame:r];
            NSString *bg = [el[@"bg_color"] isKindOfClass:[NSString class]] ? el[@"bg_color"] : nil;
            rv.backgroundColor = [SRTheme colorFromHex:bg fallback:[UIColor colorWithWhite:0.92f alpha:1.0f]];
            [self.stage addSubview:rv];
        } else if ([kind isEqualToString:@"image"]) {
            NSString *imgFile = [el[@"image_file"] isKindOfClass:[NSString class]] ? el[@"image_file"] : nil;
            if (imgFile.length) {
                UIImageView *iv = [[UIImageView alloc] initWithFrame:r];
                iv.contentMode = UIViewContentModeScaleAspectFit;
                iv.backgroundColor = [UIColor colorWithWhite:0.95f alpha:0.6f];
                [self.stage addSubview:iv];
                NSString *path = [NSString stringWithFormat:@"/api/media/%@/%@", bookId, imgFile];
                [[SRCoreClient shared] fetchRawData:path completion:^(NSData *data) {
                    if (data.length > 0) iv.image = [UIImage imageWithData:data];
                }];
            }
        } else if ([kind isEqualToString:@"text"]) {
            UILabel *lbl = [[UILabel alloc] initWithFrame:r];
            lbl.numberOfLines = 0;
            lbl.backgroundColor = [UIColor clearColor];
            NSString *bg = [el[@"bg_color"] isKindOfClass:[NSString class]] ? el[@"bg_color"] : nil;
            if (bg.length) lbl.backgroundColor = [SRTheme colorFromHex:bg fallback:[UIColor clearColor]];
            lbl.text = el[@"text"] ?: @"";
            CGFloat fsz = [el[@"font_size"] floatValue];
            if (fsz <= 0) fsz = 18.0f;
            CGFloat scaledPt = MAX(8.5f, MIN(36.0f, fsz * baseFontScale * 0.85f));
            BOOL bold = [el[@"bold"] boolValue];
            lbl.font = [SRTheme readerFont:scaledPt bold:bold family:0];
            NSString *fg = [el[@"color"] isKindOfClass:[NSString class]] ? el[@"color"] : nil;
            lbl.textColor = [SRTheme colorFromHex:fg fallback:[SRTheme inkColor]];
            NSString *al = [el[@"align"] isKindOfClass:[NSString class]] ? el[@"align"] : @"l";
            if ([al isEqualToString:@"ctr"]) lbl.textAlignment = NSTextAlignmentCenter;
            else if ([al isEqualToString:@"r"]) lbl.textAlignment = NSTextAlignmentRight;
            else lbl.textAlignment = NSTextAlignmentLeft;
            lbl.adjustsFontSizeToFitWidth = YES;
            lbl.minimumScaleFactor = 0.6f;
            [self.stage addSubview:lbl];
        } else if ([kind isEqualToString:@"table"]) {
            NSDictionary *td = [el[@"table"] isKindOfClass:[NSDictionary class]] ? el[@"table"] : nil;
            if (td) {
                NSArray *headers = [td[@"headers"] isKindOfClass:[NSArray class]] ? td[@"headers"] : @[];
                NSArray *trows = [td[@"rows"] isKindOfClass:[NSArray class]] ? td[@"rows"] : @[];
                NSMutableString *txt = [NSMutableString string];
                if (headers.count) [txt appendFormat:@"%@\n", [headers componentsJoinedByString:@" | "]];
                for (NSArray *row in trows) {
                    if ([row isKindOfClass:[NSArray class]]) [txt appendFormat:@"%@\n", [row componentsJoinedByString:@" | "]];
                }
                UILabel *tl = [[UILabel alloc] initWithFrame:r];
                tl.numberOfLines = 0;
                tl.text = txt;
                tl.font = [SRTheme uiFont:MAX(9.0f, 12.0f * baseFontScale) bold:NO];
                tl.textColor = [SRTheme inkColor];
                tl.backgroundColor = [UIColor colorWithWhite:0.97f alpha:0.92f];
                tl.layer.borderWidth = 0.5f;
                tl.layer.borderColor = [SRTheme cardBorderColor].CGColor;
                [self.stage addSubview:tl];
            }
        }
    }

    NSString *notes = [slide[@"notes"] isKindOfClass:[NSString class]] ? slide[@"notes"] : @"";
    CGFloat contentH = CGRectGetMaxY(self.stage.frame) + 18.0f;
    if (notes.length > 0) {
        NSString *full = [NSString stringWithFormat:@"演讲者备注：\n%@", notes];
        self.notesLabel.text = full;
        self.notesLabel.hidden = NO;
        CGSize fit = [full sizeWithFont:self.notesLabel.font
                      constrainedToSize:CGSizeMake(stageW, 800.0f)
                          lineBreakMode:NSLineBreakByWordWrapping];
        self.notesLabel.frame = CGRectMake(offX, contentH, stageW, fit.height + 8.0f);
        contentH = CGRectGetMaxY(self.notesLabel.frame) + 24.0f;
    } else {
        self.notesLabel.hidden = YES;
    }
    self.scroll.contentSize = CGSizeMake(self.bounds.size.width, MAX(self.bounds.size.height, contentH));
}

@end

#import "SRSheetView.h"
#import <QuartzCore/QuartzCore.h>

@interface SRSheetView () <UIScrollViewDelegate>
@property (nonatomic, strong) UIScrollView *gridScroll;
@property (nonatomic, strong) UIView *contentView;
@property (nonatomic, strong) UIScrollView *headerScroll;
@property (nonatomic, strong) UIView *headerRowView;
@property (nonatomic, strong) UILabel *cornerLabel;
@property (nonatomic, strong) UILabel *infoLabel;
@end

@implementation SRSheetView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.cornerLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 42, 32)];
        self.cornerLabel.text = @"#";
        self.cornerLabel.textAlignment = NSTextAlignmentCenter;
        self.cornerLabel.font = [SRTheme uiFont:12.0f bold:YES];
        self.cornerLabel.layer.borderWidth = 0.5f;
        [self addSubview:self.cornerLabel];

        self.headerScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        self.headerScroll.scrollEnabled = NO;
        self.headerScroll.showsHorizontalScrollIndicator = NO;
        [self addSubview:self.headerScroll];

        self.headerRowView = [[UIView alloc] initWithFrame:CGRectZero];
        [self.headerScroll addSubview:self.headerRowView];

        self.gridScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        self.gridScroll.delegate = self;
        self.gridScroll.directionalLockEnabled = NO;
        self.gridScroll.bounces = YES;
        [self addSubview:self.gridScroll];

        self.contentView = [[UIView alloc] initWithFrame:CGRectZero];
        [self.gridScroll addSubview:self.contentView];

        self.infoLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.infoLabel.font = [SRTheme uiFont:11.0f bold:NO];
        self.infoLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:self.infoLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat hdrH = 30.0f;
    CGFloat footH = 22.0f;
    CGFloat rowNumW = 42.0f;

    self.cornerLabel.frame = CGRectMake(0, 0, rowNumW, hdrH);
    self.headerScroll.frame = CGRectMake(rowNumW, 0, w - rowNumW, hdrH);
    self.gridScroll.frame = CGRectMake(0, hdrH, w, h - hdrH - footH);
    self.infoLabel.frame = CGRectMake(0, h - footH, w, footH);
}

- (NSString *)colLetters:(NSInteger)col {
    NSMutableString *s = [NSMutableString string];
    NSInteger c = col + 1;
    while (c > 0) {
        c--;
        unichar ch = (unichar)('A' + (c % 26));
        [s insertString:[NSString stringWithCharacters:&ch length:1] atIndex:0];
        c /= 26;
    }
    return s;
}

- (void)renderSheet:(NSDictionary *)sheet theme:(SRPaperTheme)theme fontSize:(CGFloat)fontSize {
    for (UIView *v in self.contentView.subviews) [v removeFromSuperview];
    for (UIView *v in self.headerRowView.subviews) [v removeFromSuperview];

    UIColor *bg = [SRTheme paperBackground:theme];
    UIColor *fg = [SRTheme paperText:theme];
    UIColor *hdrBg = [SRTheme petrolColor];
    UIColor *zebraBg = [SRTheme paperCardBg:theme];
    UIColor *borderCol = [SRTheme paperBorder:theme];

    self.backgroundColor = bg;
    self.gridScroll.backgroundColor = bg;
    self.cornerLabel.backgroundColor = hdrBg;
    self.cornerLabel.textColor = [SRTheme ivoryColor];
    self.cornerLabel.layer.borderColor = borderCol.CGColor;
    self.infoLabel.backgroundColor = zebraBg;
    self.infoLabel.textColor = [SRTheme paperSubText:theme];

    NSArray *rows = [sheet[@"rows"] isKindOfClass:[NSArray class]] ? sheet[@"rows"] : @[];
    NSArray *widths = [sheet[@"col_widths"] isKindOfClass:[NSArray class]] ? sheet[@"col_widths"] : @[];
    NSInteger totalRows = [sheet[@"total_rows"] integerValue];
    NSInteger totalCols = [sheet[@"total_cols"] integerValue];
    BOOL truncated = [sheet[@"truncated"] boolValue];

    self.infoLabel.text = [NSString stringWithFormat:@"%@ · %ld 行 × %ld 列%@",
                           sheet[@"name"] ?: @"工作表",
                           (long)totalRows, (long)totalCols,
                           truncated ? @"（已截取预览）" : @""];

    if (rows.count == 0) {
        UILabel *empty = [[UILabel alloc] initWithFrame:CGRectMake(16, 40, 280, 40)];
        empty.text = @"此工作表为空";
        empty.textColor = [SRTheme paperSubText:theme];
        empty.backgroundColor = [UIColor clearColor];
        empty.font = [SRTheme uiFont:15.0f bold:NO];
        [self.contentView addSubview:empty];
        self.gridScroll.contentSize = CGSizeMake(300, 120);
        return;
    }

    CGFloat scale = MAX(0.75f, MIN(1.45f, fontSize / 16.0f));
    CGFloat rowNumW = 42.0f;
    CGFloat hdrH = 30.0f;
    CGFloat rowH = roundf(28.0f * scale);
    UIFont *cellFont = [SRTheme uiFont:roundf(12.5f * scale) bold:NO];
    UIFont *boldCellFont = [SRTheme uiFont:roundf(12.5f * scale) bold:YES];

    NSInteger numCols = widths.count;
    if (numCols == 0 && [rows[0] isKindOfClass:[NSArray class]]) {
        numCols = [(NSArray *)rows[0] count];
    }

    CGFloat *colX = (CGFloat *)malloc(sizeof(CGFloat) * (numCols + 1));
    CGFloat *colW = (CGFloat *)malloc(sizeof(CGFloat) * MAX(1, numCols));
    CGFloat curX = 0.0f;
    for (NSInteger c = 0; c < numCols; c++) {
        CGFloat cw = (c < (NSInteger)widths.count) ? [widths[c] floatValue] : 100.0f;
        cw = roundf(cw * scale);
        cw = MAX(56.0f, MIN(260.0f, cw));
        colX[c] = curX;
        colW[c] = cw;
        curX += cw;

        UILabel *hl = [[UILabel alloc] initWithFrame:CGRectMake(colX[c], 0, cw, hdrH)];
        hl.text = [self colLetters:c];
        hl.textAlignment = NSTextAlignmentCenter;
        hl.backgroundColor = hdrBg;
        hl.textColor = [SRTheme ivoryColor];
        hl.font = [SRTheme uiFont:12.0f bold:YES];
        hl.layer.borderWidth = 0.5f;
        hl.layer.borderColor = borderCol.CGColor;
        [self.headerRowView addSubview:hl];
    }
    colX[numCols] = curX;
    self.headerRowView.frame = CGRectMake(0, 0, curX, hdrH);
    self.headerScroll.contentSize = CGSizeMake(curX, hdrH);

    // Cap UILabel count softly for silky A5 scrolling (120 rows × 20 cols visible max per render)
    NSInteger renderRows = MIN((NSInteger)rows.count, 160);
    NSInteger renderCols = MIN(numCols, 24);
    CGFloat totalW = rowNumW + (renderCols > 0 ? colX[renderCols] : 0);
    CGFloat totalH = renderRows * rowH;

    for (NSInteger r = 0; r < renderRows; r++) {
        CGFloat y = r * rowH;
        UIColor *rbg = (r == 0) ? [UIColor colorWithRed:0.15f green:0.35f blue:0.47f alpha:(theme == SRPaperThemeMidnight ? 0.55f : 0.14f)] : ((r % 2 == 0) ? bg : zebraBg);

        UILabel *rn = [[UILabel alloc] initWithFrame:CGRectMake(0, y, rowNumW, rowH)];
        rn.text = [NSString stringWithFormat:@"%ld", (long)(r + 1)];
        rn.textAlignment = NSTextAlignmentCenter;
        rn.backgroundColor = zebraBg;
        rn.textColor = [SRTheme paperSubText:theme];
        rn.font = [SRTheme uiFont:11.0f bold:NO];
        rn.layer.borderWidth = 0.5f;
        rn.layer.borderColor = borderCol.CGColor;
        [self.contentView addSubview:rn];

        NSArray *rowArr = [rows[r] isKindOfClass:[NSArray class]] ? rows[r] : @[];
        for (NSInteger c = 0; c < renderCols; c++) {
            NSString *val = (c < (NSInteger)rowArr.count) ? [NSString stringWithFormat:@"%@", rowArr[c]] : @"";
            UILabel *cell = [[UILabel alloc] initWithFrame:CGRectMake(rowNumW + colX[c], y, colW[c], rowH)];
            cell.text = val;
            cell.backgroundColor = rbg;
            cell.textColor = fg;
            cell.font = (r == 0) ? boldCellFont : cellFont;
            cell.lineBreakMode = NSLineBreakByTruncatingTail;
            cell.layer.borderWidth = 0.5f;
            cell.layer.borderColor = borderCol.CGColor;
            [self.contentView addSubview:cell];
        }
    }

    free(colX);
    free(colW);

    self.contentView.frame = CGRectMake(0, 0, totalW, totalH);
    self.gridScroll.contentSize = CGSizeMake(totalW, totalH);
    [self.gridScroll setContentOffset:CGPointZero animated:NO];
    self.headerScroll.contentOffset = CGPointZero;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    CGPoint off = scrollView.contentOffset;
    self.headerScroll.contentOffset = CGPointMake(off.x, 0);
}

@end

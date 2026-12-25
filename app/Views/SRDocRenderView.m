#import "SRDocRenderView.h"
#import "../Services/SRCoreClient.h"
#import <QuartzCore/QuartzCore.h>

@interface SRDocRenderView ()
@property (nonatomic, strong, readwrite) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *container;
@property (nonatomic, assign, readwrite) CGFloat contentHeight;
@property (nonatomic, copy) NSString *firstSnippet;
@property (nonatomic, assign) SRPaperTheme curTheme;
@end

@implementation SRDocRenderView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.scrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
        self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.scrollView.alwaysBounceVertical = YES;
        [self addSubview:self.scrollView];

        self.container = [[UIView alloc] initWithFrame:CGRectZero];
        [self.scrollView addSubview:self.container];
    }
    return self;
}

- (NSAttributedString *)attributedFromText:(NSString *)text
                                     spans:(NSArray *)spans
                                      font:(UIFont *)baseFont
                                  boldFont:(UIFont *)boldFont
                                 monoFont:(UIFont *)monoFont
                                     color:(UIColor *)baseColor
                                lineHeight:(CGFloat)lh
                               firstIndent:(CGFloat)indent
                                 alignment:(NSTextAlignment)align {
    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.lineSpacing = MAX(2.0f, baseFont.pointSize * (lh - 1.0f) * 0.55f);
    ps.firstLineHeadIndent = indent;
    ps.alignment = align;
    ps.lineBreakMode = NSLineBreakByWordWrapping;

    if (![spans isKindOfClass:[NSArray class]] || spans.count == 0) {
        return [[NSAttributedString alloc] initWithString:text ?: @""
                                               attributes:@{
                                                   NSFontAttributeName: baseFont,
                                                   NSForegroundColorAttributeName: baseColor,
                                                   NSParagraphStyleAttributeName: ps
                                               }];
    }

    NSMutableAttributedString *mas = [[NSMutableAttributedString alloc] init];
    for (NSDictionary *sp in spans) {
        if (![sp isKindOfClass:[NSDictionary class]]) continue;
        NSString *t = sp[@"text"];
        if (!t.length) continue;
        BOOL isBold = [sp[@"bold"] boolValue];
        BOOL isItalic = [sp[@"italic"] boolValue];
        BOOL isCode = [sp[@"code"] boolValue];
        BOOL isUnderline = [sp[@"underline"] boolValue];
        BOOL isStrike = [sp[@"strike"] boolValue];
        NSString *hex = [sp[@"color"] isKindOfClass:[NSString class]] ? sp[@"color"] : nil;

        UIFont *f = isCode ? monoFont : (isBold ? boldFont : baseFont);
        UIColor *fg = hex.length ? [SRTheme colorFromHex:hex fallback:baseColor] : baseColor;
        NSMutableDictionary *attrs = [NSMutableDictionary dictionaryWithDictionary:@{
            NSFontAttributeName: f,
            NSForegroundColorAttributeName: fg,
            NSParagraphStyleAttributeName: ps
        }];
        if (isUnderline) attrs[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
        if (isStrike) attrs[NSStrikethroughStyleAttributeName] = @(NSUnderlineStyleSingle);
        if (isItalic && !isCode) attrs[NSObliquenessAttributeName] = @(0.18f);
        if (isCode) attrs[NSBackgroundColorAttributeName] = [SRTheme paperCardBg:self.curTheme];
        [mas appendAttributedString:[[NSAttributedString alloc] initWithString:t attributes:attrs]];
    }
    if (mas.length == 0 && text.length) {
        return [[NSAttributedString alloc] initWithString:text
                                               attributes:@{
                                                   NSFontAttributeName: baseFont,
                                                   NSForegroundColorAttributeName: baseColor,
                                                   NSParagraphStyleAttributeName: ps
                                               }];
    }
    return mas;
}

- (CGFloat)measureAttributed:(NSAttributedString *)attr width:(CGFloat)w {
    if (!attr.length) return 0;
    CGRect r = [attr boundingRectWithSize:CGSizeMake(w, 12000.0f)
                                  options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                  context:nil];
    return ceilf(r.size.height) + 2.0f;
}

- (void)renderChunk:(NSDictionary *)chunk
             bookId:(NSString *)bookId
               mode:(NSString *)mode
              theme:(SRPaperTheme)theme
           fontSize:(CGFloat)fontSize
         lineHeight:(CGFloat)lineHeight
         fontFamily:(NSInteger)fontFamily
        restoreOffY:(CGFloat)restoreOffY {
    for (UIView *v in self.container.subviews) [v removeFromSuperview];
    self.curTheme = theme;

    UIColor *bg = [SRTheme paperBackground:theme];
    UIColor *fg = [SRTheme paperText:theme];
    UIColor *subFg = [SRTheme paperSubText:theme];
    UIColor *cardBg = [SRTheme paperCardBg:theme];
    UIColor *borderCol = [SRTheme paperBorder:theme];

    self.backgroundColor = bg;
    self.scrollView.backgroundColor = bg;
    self.container.backgroundColor = bg;

    CGFloat viewW = MAX(280.0f, self.bounds.size.width);
    BOOL isPad = [SRTheme isPad];
    BOOL isNovel = [mode isEqualToString:@"novel"];
    BOOL isOriginal = [mode isEqualToString:@"original"];

    CGFloat sideMargin = isPad ? (isNovel ? MAX(48.0f, (viewW - 660.0f) * 0.5f) : MAX(28.0f, (viewW - 760.0f) * 0.5f)) : 16.0f;
    CGFloat contentW = viewW - sideMargin * 2.0f;
    CGFloat y = isNovel ? 26.0f : 18.0f;

    UIFont *baseFont = [SRTheme readerFont:fontSize bold:NO family:fontFamily];
    UIFont *boldFont = [SRTheme readerFont:fontSize bold:YES family:fontFamily];
    UIFont *monoFont = [SRTheme monoFont:MAX(11.0f, fontSize - 2.0f)];

    NSString *chTitle = [chunk[@"title"] isKindOfClass:[NSString class]] ? chunk[@"title"] : @"";
    self.firstSnippet = chTitle;

    // Raw text shortcut for Original TXT
    if (isOriginal && [chunk[@"raw_text"] isKindOfClass:[NSString class]] && [(NSString *)chunk[@"raw_text"] length] > 0) {
        NSString *raw = chunk[@"raw_text"];
        UILabel *rawLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        rawLbl.numberOfLines = 0;
        rawLbl.backgroundColor = [UIColor clearColor];
        rawLbl.textColor = fg;
        rawLbl.font = monoFont;
        rawLbl.text = raw;
        CGSize sz = [raw sizeWithFont:rawLbl.font
                   constrainedToSize:CGSizeMake(contentW, 80000.0f)
                       lineBreakMode:NSLineBreakByWordWrapping];
        rawLbl.frame = CGRectMake(sideMargin, y, contentW, sz.height + 12.0f);
        [self.container addSubview:rawLbl];
        y = CGRectGetMaxY(rawLbl.frame) + 44.0f;
        self.contentHeight = y;
        self.container.frame = CGRectMake(0, 0, viewW, y);
        self.scrollView.contentSize = CGSizeMake(viewW, MAX(self.bounds.size.height, y));
        [self.scrollView setContentOffset:CGPointMake(0, MIN(restoreOffY, MAX(0, y - self.bounds.size.height))) animated:NO];
        return;
    }

    // Chapter heading banner in Novel mode
    if (chTitle.length > 0 && isNovel) {
        UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, 44.0f)];
        tLbl.text = chTitle;
        tLbl.textAlignment = NSTextAlignmentCenter;
        tLbl.numberOfLines = 2;
        tLbl.textColor = (theme == SRPaperThemeMidnight) ? [SRTheme brassLightColor] : [SRTheme petrolColor];
        tLbl.font = [SRTheme readerFont:fontSize + 5.0f bold:YES family:fontFamily];
        tLbl.backgroundColor = [UIColor clearColor];
        CGSize sz = [tLbl sizeThatFits:CGSizeMake(contentW, 120.0f)];
        tLbl.frame = CGRectMake(sideMargin, y, contentW, sz.height + 6.0f);
        [self.container addSubview:tLbl];
        y = CGRectGetMaxY(tLbl.frame) + 8.0f;

        UIView *rule = [[UIView alloc] initWithFrame:CGRectMake(sideMargin + contentW * 0.25f, y, contentW * 0.5f, 1.5f)];
        rule.backgroundColor = [SRTheme brassColor];
        [self.container addSubview:rule];
        y += 20.0f;
    }

    NSArray *blocks = [chunk[@"blocks"] isKindOfClass:[NSArray class]] ? chunk[@"blocks"] : @[];
    for (NSDictionary *blk in blocks) {
        NSString *kind = blk[@"kind"] ?: @"paragraph";
        NSArray *spans = [blk[@"spans"] isKindOfClass:[NSArray class]] ? blk[@"spans"] : nil;

        if ([kind isEqualToString:@"heading"]) {
            NSInteger lvl = MAX(1, MIN(6, [blk[@"level"] integerValue] ?: 2));
            NSString *txt = blk[@"text"] ?: @"";
            if (!self.firstSnippet.length && txt.length) self.firstSnippet = txt;
            CGFloat hsz = fontSize + MAX(0.0f, (7 - lvl) * 1.6f);
            UIFont *hf = [SRTheme readerFont:hsz bold:YES family:fontFamily];
            UILabel *hl = [[UILabel alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, 20)];
            hl.numberOfLines = 0;
            hl.backgroundColor = [UIColor clearColor];
            hl.textColor = (theme == SRPaperThemeMidnight) ? [SRTheme brassLightColor] : [SRTheme petrolColor];
            hl.font = hf;
            hl.text = txt;
            CGSize sz = [hl sizeThatFits:CGSizeMake(contentW, 600.0f)];
            y += (lvl <= 2 ? 10.0f : 6.0f);
            hl.frame = CGRectMake(sideMargin, y, contentW, sz.height + 2.0f);
            [self.container addSubview:hl];
            y = CGRectGetMaxY(hl.frame) + 8.0f;
            if (lvl <= 2 && !isNovel) {
                UIView *line = [[UIView alloc] initWithFrame:CGRectMake(sideMargin, y - 4.0f, contentW, 1.0f)];
                line.backgroundColor = borderCol;
                [self.container addSubview:line];
                y += 4.0f;
            }
        } else if ([kind isEqualToString:@"paragraph"]) {
            NSString *txt = blk[@"text"] ?: @"";
            if (!txt.length && !spans.count) continue;
            if (self.firstSnippet.length < 12 && txt.length) {
                self.firstSnippet = [txt substringToIndex:MIN(txt.length, (NSUInteger)36)];
            }
            CGFloat indent = isNovel ? fontSize * 2.0f : 0.0f;
            NSAttributedString *attr = [self attributedFromText:txt
                                                          spans:spans
                                                           font:baseFont
                                                       boldFont:boldFont
                                                      monoFont:monoFont
                                                          color:fg
                                                     lineHeight:lineHeight
                                                    firstIndent:indent
                                                      alignment:NSTextAlignmentLeft];
            CGFloat h = [self measureAttributed:attr width:contentW];
            UILabel *pl = [[UILabel alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, h)];
            pl.numberOfLines = 0;
            pl.backgroundColor = [UIColor clearColor];
            pl.attributedText = attr;
            [self.container addSubview:pl];
            y = CGRectGetMaxY(pl.frame) + (isNovel ? fontSize * 0.65f : fontSize * 0.55f);
        } else if ([kind isEqualToString:@"quote"]) {
            NSString *txt = blk[@"text"] ?: @"";
            UIFont *qf = [SRTheme readerFont:MAX(12.0f, fontSize - 1.0f) bold:NO family:fontFamily];
            UIFont *qbf = [SRTheme readerFont:MAX(12.0f, fontSize - 1.0f) bold:YES family:fontFamily];
            CGFloat qW = contentW - 22.0f;
            NSAttributedString *attr = [self attributedFromText:txt
                                                          spans:spans
                                                           font:qf
                                                       boldFont:qbf
                                                      monoFont:monoFont
                                                          color:subFg
                                                     lineHeight:lineHeight
                                                    firstIndent:0.0f
                                                      alignment:NSTextAlignmentLeft];
            CGFloat h = [self measureAttributed:attr width:qW] + 14.0f;
            UIView *box = [[UIView alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, h)];
            box.backgroundColor = cardBg;
            UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 4.0f, h)];
            bar.backgroundColor = [SRTheme brassColor];
            [box addSubview:bar];
            UILabel *ql = [[UILabel alloc] initWithFrame:CGRectMake(14.0f, 7.0f, qW, h - 14.0f)];
            ql.numberOfLines = 0;
            ql.backgroundColor = [UIColor clearColor];
            ql.attributedText = attr;
            [box addSubview:ql];
            [self.container addSubview:box];
            y = CGRectGetMaxY(box.frame) + 12.0f;
        } else if ([kind isEqualToString:@"list_item"]) {
            NSInteger depth = MIN(4, [blk[@"depth"] integerValue]);
            NSString *marker = blk[@"marker"] ?: @"•";
            NSString *txt = blk[@"text"] ?: @"";
            CGFloat ind = depth * 18.0f;
            UILabel *mk = [[UILabel alloc] initWithFrame:CGRectMake(sideMargin + ind, y, 22.0f, fontSize * 1.4f)];
            mk.text = marker;
            mk.font = boldFont;
            mk.textColor = [SRTheme brassColor];
            mk.backgroundColor = [UIColor clearColor];
            [self.container addSubview:mk];

            CGFloat lw = contentW - ind - 22.0f;
            NSAttributedString *attr = [self attributedFromText:txt spans:spans font:baseFont boldFont:boldFont monoFont:monoFont color:fg lineHeight:lineHeight firstIndent:0 alignment:NSTextAlignmentLeft];
            CGFloat h = [self measureAttributed:attr width:lw];
            UILabel *ll = [[UILabel alloc] initWithFrame:CGRectMake(sideMargin + ind + 22.0f, y, lw, h)];
            ll.numberOfLines = 0;
            ll.backgroundColor = [UIColor clearColor];
            ll.attributedText = attr;
            [self.container addSubview:ll];
            y = CGRectGetMaxY(ll.frame) + 6.0f;
        } else if ([kind isEqualToString:@"code"]) {
            NSString *code = blk[@"code"] ?: @"";
            UIFont *cf = [SRTheme monoFont:MAX(11.0f, fontSize - 2.5f)];
            CGSize sz = [code sizeWithFont:cf constrainedToSize:CGSizeMake(2400.0f, 4000.0f) lineBreakMode:NSLineBreakByClipping];
            CGFloat boxH = MIN(520.0f, sz.height + 20.0f);
            UIScrollView *cs = [[UIScrollView alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, boxH)];
            cs.backgroundColor = (theme == SRPaperThemeMidnight) ? [UIColor colorWithRed:0.05f green:0.08f blue:0.12f alpha:1.0f] : [UIColor colorWithRed:0.13f green:0.17f blue:0.22f alpha:1.0f];
            cs.layer.cornerRadius = 5.0f;
            cs.layer.borderWidth = 1.0f;
            cs.layer.borderColor = [SRTheme petrolColor].CGColor;
            UILabel *cl = [[UILabel alloc] initWithFrame:CGRectMake(12, 10, MAX(contentW - 24, sz.width + 16), sz.height)];
            cl.numberOfLines = 0;
            cl.font = cf;
            cl.textColor = [UIColor colorWithRed:0.93f green:0.90f blue:0.82f alpha:1.0f];
            cl.backgroundColor = [UIColor clearColor];
            cl.text = code;
            [cs addSubview:cl];
            cs.contentSize = CGSizeMake(cl.frame.size.width + 24.0f, sz.height + 20.0f);
            [self.container addSubview:cs];
            y = CGRectGetMaxY(cs.frame) + 12.0f;
        } else if ([kind isEqualToString:@"table"]) {
            NSDictionary *td = [blk[@"data"] isKindOfClass:[NSDictionary class]] ? blk[@"data"] : nil;
            if (td) {
                NSArray *headers = [td[@"headers"] isKindOfClass:[NSArray class]] ? td[@"headers"] : @[];
                NSArray *rows = [td[@"rows"] isKindOfClass:[NSArray class]] ? td[@"rows"] : @[];
                if (isNovel) {
                    NSInteger cap = MIN((NSInteger)rows.count, 100);
                    for (NSInteger r = 0; r < cap; r++) {
                        NSArray *row = [rows[r] isKindOfClass:[NSArray class]] ? rows[r] : @[];
                        NSMutableArray *parts = [NSMutableArray array];
                        for (NSInteger c = 0; c < (NSInteger)row.count; c++) {
                            NSString *k = (c < (NSInteger)headers.count) ? headers[c] : [NSString stringWithFormat:@"列%ld", (long)(c + 1)];
                            NSString *v = [NSString stringWithFormat:@"%@", row[c]];
                            if (v.length) [parts addObject:[NSString stringWithFormat:@"%@：%@", k, v]];
                        }
                        if (!parts.count) continue;
                        NSString *cardTxt = [parts componentsJoinedByString:@"\n"];
                        UIFont *cf = [SRTheme readerFont:MAX(13.0f, fontSize - 1.5f) bold:NO family:fontFamily];
                        NSAttributedString *attr = [self attributedFromText:cardTxt spans:nil font:cf boldFont:cf monoFont:monoFont color:fg lineHeight:1.45f firstIndent:0 alignment:NSTextAlignmentLeft];
                        CGFloat ch = [self measureAttributed:attr width:contentW - 20.0f] + 14.0f;
                        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, ch)];
                        card.backgroundColor = cardBg;
                        card.layer.cornerRadius = 4.0f;
                        card.layer.borderWidth = 0.5f;
                        card.layer.borderColor = borderCol.CGColor;
                        UILabel *cl = [[UILabel alloc] initWithFrame:CGRectMake(10, 7, contentW - 20.0f, ch - 14.0f)];
                        cl.numberOfLines = 0;
                        cl.backgroundColor = [UIColor clearColor];
                        cl.attributedText = attr;
                        [card addSubview:cl];
                        [self.container addSubview:card];
                        y = CGRectGetMaxY(card.frame) + 8.0f;
                    }
                } else {
                    NSInteger cols = headers.count;
                    if (cols == 0 && rows.count > 0 && [rows[0] isKindOfClass:[NSArray class]]) cols = [(NSArray *)rows[0] count];
                    cols = MAX(1, MIN(cols, 16));
                    CGFloat colW = MAX(92.0f, floorf(contentW / MIN(cols, 4)));
                    CGFloat rowH = MAX(28.0f, fontSize * 1.9f);
                    NSInteger capRows = MIN((NSInteger)rows.count, 120);
                    CGFloat tblW = cols * colW;
                    CGFloat tblH = (headers.count ? 1 : 0) * rowH + capRows * rowH;
                    UIScrollView *ts = [[UIScrollView alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, MIN(420.0f, tblH + 2))];
                    ts.layer.borderWidth = 0.5f;
                    ts.layer.borderColor = borderCol.CGColor;
                    ts.backgroundColor = bg;
                    CGFloat ty = 0;
                    if (headers.count) {
                        for (NSInteger c = 0; c < cols; c++) {
                            UILabel *hl = [[UILabel alloc] initWithFrame:CGRectMake(c * colW, 0, colW, rowH)];
                            hl.text = (c < (NSInteger)headers.count) ? [NSString stringWithFormat:@"%@", headers[c]] : @"";
                            hl.font = [SRTheme uiFont:12.5f bold:YES];
                            hl.textColor = [SRTheme ivoryColor];
                            hl.backgroundColor = [SRTheme petrolColor];
                            hl.textAlignment = NSTextAlignmentCenter;
                            hl.layer.borderWidth = 0.5f;
                            hl.layer.borderColor = borderCol.CGColor;
                            [ts addSubview:hl];
                        }
                        ty += rowH;
                    }
                    for (NSInteger r = 0; r < capRows; r++) {
                        NSArray *row = [rows[r] isKindOfClass:[NSArray class]] ? rows[r] : @[];
                        UIColor *rbg = (r % 2 == 0) ? bg : cardBg;
                        for (NSInteger c = 0; c < cols; c++) {
                            UILabel *cl = [[UILabel alloc] initWithFrame:CGRectMake(c * colW, ty, colW, rowH)];
                            cl.text = (c < (NSInteger)row.count) ? [NSString stringWithFormat:@" %@", row[c]] : @"";
                            cl.font = [SRTheme uiFont:12.0f bold:NO];
                            cl.textColor = fg;
                            cl.backgroundColor = rbg;
                            cl.lineBreakMode = NSLineBreakByTruncatingTail;
                            cl.layer.borderWidth = 0.5f;
                            cl.layer.borderColor = borderCol.CGColor;
                            [ts addSubview:cl];
                        }
                        ty += rowH;
                    }
                    ts.contentSize = CGSizeMake(tblW, tblH);
                    [self.container addSubview:ts];
                    y = CGRectGetMaxY(ts.frame) + 14.0f;
                }
            }
        } else if ([kind isEqualToString:@"image"]) {
            NSString *file = [blk[@"file"] isKindOfClass:[NSString class]] ? blk[@"file"] : nil;
            if (file.length) {
                CGFloat imgH = isPad ? 260.0f : 180.0f;
                UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(sideMargin, y, contentW, imgH)];
                iv.contentMode = UIViewContentModeScaleAspectFit;
                iv.backgroundColor = cardBg;
                iv.layer.borderWidth = 0.5f;
                iv.layer.borderColor = borderCol.CGColor;
                [self.container addSubview:iv];
                NSString *path = [NSString stringWithFormat:@"/api/media/%@/%@", bookId, file];
                [[SRCoreClient shared] fetchRawData:path completion:^(NSData *data) {
                    if (data.length > 0) iv.image = [UIImage imageWithData:data];
                }];
                y = CGRectGetMaxY(iv.frame) + 12.0f;
            }
        } else if ([kind isEqualToString:@"rule"]) {
            UIView *hr = [[UIView alloc] initWithFrame:CGRectMake(sideMargin, y + 6, contentW, 1.0f)];
            hr.backgroundColor = borderCol;
            [self.container addSubview:hr];
            y += 18.0f;
        }
    }

    if (blocks.count == 0) {
        UILabel *empty = [[UILabel alloc] initWithFrame:CGRectMake(sideMargin, y + 30, contentW, 60)];
        empty.numberOfLines = 0;
        empty.textAlignment = NSTextAlignmentCenter;
        empty.textColor = subFg;
        empty.backgroundColor = [UIColor clearColor];
        empty.font = [SRTheme uiFont:15.0f bold:NO];
        empty.text = @"本页暂无可重排文字，可切换至「原版」查看。";
        [self.container addSubview:empty];
        y += 120.0f;
    }

    self.contentHeight = y + 54.0f;
    self.container.frame = CGRectMake(0, 0, viewW, self.contentHeight);
    self.scrollView.contentSize = CGSizeMake(viewW, MAX(self.bounds.size.height, self.contentHeight));
    CGFloat maxOff = MAX(0.0f, self.scrollView.contentSize.height - self.bounds.size.height);
    [self.scrollView setContentOffset:CGPointMake(0, MIN(restoreOffY, maxOff)) animated:NO];
}

- (NSString *)currentVisibleSnippet {
    return self.firstSnippet ?: @"书签";
}

- (CGFloat)readingRatio {
    CGFloat maxOff = MAX(1.0f, self.scrollView.contentSize.height - self.bounds.size.height);
    return MAX(0.0f, MIN(1.0f, self.scrollView.contentOffset.y / maxOff));
}

// Accurate viewport snapshot that RESPECTS scrollView.contentOffset on iOS 6!
- (UIImage *)captureViewportSnapshot {
    CGRect b = self.bounds;
    if (b.size.width < 10 || b.size.height < 10) return nil;
    UIGraphicsBeginImageContextWithOptions(b.size, YES, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        UIGraphicsEndImageContext();
        return nil;
    }
    CGContextSetFillColorWithColor(ctx, [SRTheme paperBackground:self.curTheme].CGColor);
    CGContextFillRect(ctx, b);
    CGPoint off = self.scrollView.contentOffset;
    CGContextTranslateCTM(ctx, -off.x, -off.y);
    [self.container.layer renderInContext:ctx];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

@end

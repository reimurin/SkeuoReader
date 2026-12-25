#import "SRPageTurnPickerViewController.h"
#import "../Theme/SRTheme.h"
#import "../Services/SRSettings.h"
#import <QuartzCore/QuartzCore.h>

@interface SRPageTurnPickerViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *previewStage;
@property (nonatomic, strong) UIView *pageA;
@property (nonatomic, strong) UIView *pageB;
@property (nonatomic, strong) UIView *dimOverlay;
@property (nonatomic, strong) UIImageView *edgeShadow;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, assign) BOOL previewDragging;
@property (nonatomic, assign) BOOL previewAnimating;
@end

@implementation SRPageTurnPickerViewController

- (UIImage *)softEdgeShadowImage {
    CGSize sz = CGSizeMake(18.0f, 4.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[
        (__bridge id)[UIColor colorWithWhite:0.0f alpha:0.32f].CGColor,
        (__bridge id)[UIColor colorWithWhite:0.0f alpha:0.10f].CGColor,
        (__bridge id)[UIColor colorWithWhite:0.0f alpha:0.0f].CGColor
    ];
    CGFloat locs[] = { 0.0f, 0.45f, 1.0f };
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, locs);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(sz.width, 0), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(0, 0, 0, 0)];
}

- (UIView *)makePreviewPage:(NSString *)title body:(NSString *)body pageNum:(NSString *)num bg:(UIColor *)bg {
    UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = bg;
    v.layer.borderWidth = 1.0f;
    v.layer.borderColor = [SRTheme cardBorderColor].CGColor;
    v.clipsToBounds = YES;

    UILabel *tl = [[UILabel alloc] initWithFrame:CGRectMake(14, 10, 220, 22)];
    tl.text = title;
    tl.font = [SRTheme uiFont:14.0f bold:YES];
    tl.textColor = [SRTheme petrolColor];
    tl.backgroundColor = [UIColor clearColor];
    tl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:tl];

    UIView *rule = [[UIView alloc] initWithFrame:CGRectMake(14, 34, 120, 1.5f)];
    rule.backgroundColor = [SRTheme brassColor];
    [v addSubview:rule];

    UILabel *bl = [[UILabel alloc] initWithFrame:CGRectMake(14, 42, 220, 62)];
    bl.text = body;
    bl.numberOfLines = 3;
    bl.font = [SRTheme uiFont:12.0f bold:NO];
    bl.textColor = [SRTheme inkColor];
    bl.backgroundColor = [UIColor clearColor];
    bl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:bl];

    UILabel *nl = [[UILabel alloc] initWithFrame:CGRectMake(14, 104, 220, 18)];
    nl.text = num;
    nl.textAlignment = NSTextAlignmentRight;
    nl.font = [SRTheme monoFont:11.0f];
    nl.textColor = [SRTheme secondaryTextColor];
    nl.backgroundColor = [UIColor clearColor];
    nl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:nl];
    return v;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"小说翻页动画";
    self.view.backgroundColor = [SRTheme shelfBgColor];

    CGFloat w = self.view.bounds.size.width;
    CGFloat stageW = MIN(w - 32.0f, 440.0f);
    CGFloat stageH = 128.0f;

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 198)];
    header.backgroundColor = [SRTheme shelfBgColor];

    self.previewStage = [[UIView alloc] initWithFrame:CGRectMake((w - stageW) * 0.5f, 14, stageW, stageH)];
    self.previewStage.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    self.previewStage.backgroundColor = [SRTheme petrolDarkColor];
    self.previewStage.layer.cornerRadius = 8.0f;
    self.previewStage.layer.borderWidth = 1.5f;
    self.previewStage.layer.borderColor = [SRTheme brassColor].CGColor;
    self.previewStage.clipsToBounds = YES;
    [header addSubview:self.previewStage];

    CGRect pb = self.previewStage.bounds;
    self.pageB = [self makePreviewPage:@"第二章 活字与呼吸"
                                  body:@"　　按住页面左右拖动并停在半途，书页会严格跟手停在那一刻；松手后自然落定或回弹。"
                               pageNum:@"2 / 6"
                                    bg:[UIColor colorWithRed:0.94f green:0.90f blue:0.81f alpha:1.0f]];
    self.pageB.frame = pb;
    [self.previewStage addSubview:self.pageB];

    self.dimOverlay = [[UIView alloc] initWithFrame:pb];
    self.dimOverlay.backgroundColor = [UIColor blackColor];
    self.dimOverlay.alpha = 0.0f;
    self.dimOverlay.userInteractionEnabled = NO;
    [self.previewStage addSubview:self.dimOverlay];

    self.pageA = [self makePreviewPage:@"第一章 深孔雀蓝的封面"
                                  body:@"　　手指不离开屏幕，停在翻页中间，动画也停在一半。点击下方按钮或直接左右拖动试试！"
                               pageNum:@"1 / 6"
                                    bg:[SRTheme ivoryColor]];
    self.pageA.frame = pb;
    [self.previewStage addSubview:self.pageA];

    self.edgeShadow = [[UIImageView alloc] initWithImage:[self softEdgeShadowImage]];
    self.edgeShadow.frame = CGRectMake(pb.size.width, 0, 18.0f, pb.size.height);
    self.edgeShadow.hidden = YES;
    [self.previewStage addSubview:self.edgeShadow];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePreviewPan:)];
    [self.previewStage addGestureRecognizer:pan];

    UIButton *playBtn = [SRTheme glossyButtonWithTitle:@"播放演示" top:[SRTheme petrolColor] bottom:[SRTheme petrolDarkColor]];
    playBtn.frame = CGRectMake((w - 130) * 0.5f, 150, 130, 32);
    playBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [playBtn addTarget:self action:@selector(playDemo) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:playBtn];

    self.hintLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 182, w - 32, 16)];
    self.hintLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.hintLabel.text = @"提示：直接左右拖动上方预览书页，停在中间可感受跟手效果";
    self.hintLabel.textAlignment = NSTextAlignmentCenter;
    self.hintLabel.font = [SRTheme uiFont:11.0f bold:NO];
    self.hintLabel.textColor = [SRTheme secondaryTextColor];
    self.hintLabel.backgroundColor = [UIColor clearColor];
    [header addSubview:self.hintLabel];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [SRTheme shelfBgColor];
    self.tableView.tableHeaderView = header;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)resetPreview {
    [self.pageA.layer removeAllAnimations];
    [self.pageB.layer removeAllAnimations];
    [self.dimOverlay.layer removeAllAnimations];
    [self.edgeShadow.layer removeAllAnimations];
    CGRect pb = self.previewStage.bounds;
    self.pageA.layer.anchorPoint = CGPointMake(0.5f, 0.5f);
    self.pageA.layer.position = CGPointMake(pb.size.width * 0.5f, pb.size.height * 0.5f);
    self.pageA.layer.transform = CATransform3DIdentity;
    self.pageB.layer.transform = CATransform3DIdentity;
    self.pageA.alpha = 1.0f;
    self.pageB.alpha = 1.0f;
    self.dimOverlay.alpha = 0.0f;
    self.edgeShadow.hidden = YES;
    self.edgeShadow.frame = CGRectMake(pb.size.width, 0, 18.0f, pb.size.height);
    self.previewAnimating = NO;
}

- (void)applyProgress:(CGFloat)p forward:(BOOL)forward style:(NSInteger)style {
    p = MAX(0.0f, MIN(1.0f, p));
    CGFloat w = self.previewStage.bounds.size.width;
    CGFloat h = self.previewStage.bounds.size.height;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.pageA.layer.anchorPoint = CGPointMake(0.5f, 0.5f);
    self.pageA.layer.position = CGPointMake(w * 0.5f, h * 0.5f);
    self.pageB.layer.anchorPoint = CGPointMake(0.5f, 0.5f);
    self.pageB.layer.position = CGPointMake(w * 0.5f, h * 0.5f);

    if (style == 0) {
        self.pageA.alpha = 1.0f;
        self.pageB.alpha = 1.0f;
        self.pageA.layer.transform = CATransform3DMakeTranslation(forward ? -w * p : w * p, 0, 0);
        self.pageB.layer.transform = CATransform3DIdentity;
        self.dimOverlay.alpha = 0.24f * (1.0f - p);
        self.edgeShadow.hidden = (p <= 0.005f || p >= 0.995f);
        self.edgeShadow.frame = CGRectMake(forward ? w * (1.0f - p) : MAX(0, w * p - 18.0f), 0, 18.0f, h);
    } else if (style == 1) {
        self.pageA.alpha = 1.0f;
        self.pageB.alpha = 1.0f;
        self.pageA.layer.transform = CATransform3DMakeTranslation(forward ? -w * p : w * p, 0, 0);
        self.pageB.layer.transform = CATransform3DMakeTranslation(forward ? w * (1.0f - p) : -w * (1.0f - p), 0, 0);
        self.dimOverlay.alpha = 0.0f;
        self.edgeShadow.hidden = YES;
    } else if (style == 2) {
        self.pageA.alpha = (p < 0.88f) ? 1.0f : MAX(0.0f, 1.0f - (p - 0.88f) * 8.0f);
        self.pageB.alpha = 1.0f;
        CGFloat anchorX = forward ? 0.0f : 1.0f;
        self.pageA.layer.anchorPoint = CGPointMake(anchorX, 0.5f);
        self.pageA.layer.position = CGPointMake(anchorX * w, h * 0.5f);
        CATransform3D t = CATransform3DIdentity;
        t.m34 = -1.0f / 650.0f;
        CGFloat angle = forward ? (-p * (float)(M_PI * 0.55)) : (p * (float)(M_PI * 0.55));
        t = CATransform3DRotate(t, angle, 0.0f, 1.0f, 0.0f);
        self.pageA.layer.transform = t;
        self.dimOverlay.alpha = 0.28f * (1.0f - p);
        self.edgeShadow.hidden = YES;
    } else if (style == 3) {
        self.pageA.layer.transform = CATransform3DIdentity;
        self.pageB.layer.transform = CATransform3DIdentity;
        self.pageA.alpha = 1.0f - p;
        self.pageB.alpha = 1.0f;
        self.dimOverlay.alpha = 0.0f;
        self.edgeShadow.hidden = YES;
    } else {
        self.pageA.alpha = (p < 0.5f) ? 1.0f : 0.0f;
        self.dimOverlay.alpha = 0.0f;
        self.edgeShadow.hidden = YES;
    }
    [CATransaction commit];
}

- (void)handlePreviewPan:(UIPanGestureRecognizer *)pan {
    if (self.previewAnimating) return;
    CGFloat w = MAX(120.0f, self.previewStage.bounds.size.width);
    CGPoint tr = [pan translationInView:self.previewStage];
    NSInteger style = [SRSettings shared].pageTurnStyle;
    BOOL forward = (tr.x <= 0);
    CGFloat p = MAX(0.0f, MIN(1.0f, fabs(tr.x) / w));

    if (pan.state == UIGestureRecognizerStateBegan) {
        self.previewDragging = YES;
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        [self applyProgress:p forward:forward style:style];
    } else {
        self.previewDragging = NO;
        self.previewAnimating = YES;
        [UIView animateWithDuration:0.25 animations:^{
            [self applyProgress:(p > 0.30f ? 1.0f : 0.0f) forward:forward style:style];
        } completion:^(BOOL finished) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self resetPreview];
            });
        }];
    }
}

- (void)playDemo {
    [self resetPreview];
    NSInteger style = [SRSettings shared].pageTurnStyle;
    if (style == 4) {
        [self applyProgress:1.0f forward:YES style:4];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.42 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self resetPreview];
        });
        return;
    }
    self.previewAnimating = YES;
    NSTimeInterval dur = (style == 2) ? 0.55 : 0.42;
    [UIView animateWithDuration:dur delay:0.05 options:UIViewAnimationOptionCurveEaseInOut animations:^{
        [self applyProgress:1.0f forward:YES style:style];
    } completion:^(BOOL finished) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!self.previewAnimating) return;
            [UIView animateWithDuration:0.24 animations:^{
                [self applyProgress:0.0f forward:YES style:style];
            } completion:^(BOOL f2) {
                if (self.previewAnimating) [self resetPreview];
            }];
        });
    }];
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration {
    [self resetPreview];
    CGRect pb = self.previewStage.bounds;
    self.pageA.frame = pb;
    self.pageB.frame = pb;
    self.dimOverlay.frame = pb;
}

#pragma mark - Mini Diagram Icon

- (UIImage *)diagramForStyle:(NSInteger)style {
    CGSize sz = CGSizeMake(40, 28);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIColor *back = [UIColor colorWithRed:0.86f green:0.81f blue:0.71f alpha:1.0f];
    UIColor *front = [SRTheme ivoryColor];
    UIColor *stroke = [SRTheme petrolColor];
    [stroke setStroke];
    if (style == 0) {
        // Overlapping cover leaf
        [back setFill];
        UIRectFill(CGRectMake(12, 3, 24, 22));
        UIRectFrame(CGRectMake(12, 3, 24, 22));
        [front setFill];
        UIRectFill(CGRectMake(4, 3, 20, 22));
        UIRectFrame(CGRectMake(4, 3, 20, 22));
    } else if (style == 1) {
        // Side-by-side slide
        [front setFill];
        UIRectFill(CGRectMake(2, 4, 16, 20));
        UIRectFrame(CGRectMake(2, 4, 16, 20));
        [back setFill];
        UIRectFill(CGRectMake(22, 4, 16, 20));
        UIRectFrame(CGRectMake(22, 4, 16, 20));
    } else if (style == 2) {
        // 3D book fold
        [back setFill];
        UIRectFill(CGRectMake(10, 3, 26, 22));
        UIRectFrame(CGRectMake(10, 3, 26, 22));
        [front setFill];
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(6, 3)];
        [p addLineToPoint:CGPointMake(22, 6)];
        [p addLineToPoint:CGPointMake(22, 22)];
        [p addLineToPoint:CGPointMake(6, 25)];
        [p closePath];
        [p fill];
        [p stroke];
    } else if (style == 3) {
        // Cross-fade ghost
        [[SRTheme petrolColor] setFill];
        CGContextSetAlpha(ctx, 0.3f);
        UIRectFill(CGRectMake(6, 4, 22, 20));
        CGContextSetAlpha(ctx, 0.85f);
        [front setFill];
        UIRectFill(CGRectMake(12, 4, 22, 20));
        UIRectFrame(CGRectMake(12, 4, 22, 20));
    } else {
        // Instant cut
        [front setFill];
        UIRectFill(CGRectMake(8, 4, 24, 20));
        UIRectFrame(CGRectMake(8, 4, 24, 20));
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 5;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 56.0f;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"选择特效（支持跟手停在半途）";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"TurnCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.backgroundColor = [SRTheme cardColor];
        cell.contentView.backgroundColor = [UIColor clearColor];
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
    }
    NSArray *names = @[ @"覆盖重叠", @"平移滑动", @"仿真翻页（3D）", @"淡入淡出", @"无特效（瞬切）" ];
    NSArray *descs = @[
        @"旧页随手指掀开，边缘带柔和书脊阴影",
        @"双页严丝合缝左右连动推移，清晰利落",
        @"3D 透视绕书脊跟手翻开，停在任意角度",
        @"两页随手指比例柔和交叉溶解",
        @"直接切换下一章/页，零动画延迟"
    ];
    cell.imageView.image = [self diagramForStyle:indexPath.row];
    cell.textLabel.text = names[indexPath.row];
    cell.textLabel.font = [SRTheme uiFont:15.0f bold:YES];
    cell.textLabel.textColor = [SRTheme inkColor];
    cell.detailTextLabel.text = descs[indexPath.row];
    cell.detailTextLabel.font = [SRTheme uiFont:11.5f bold:NO];
    cell.detailTextLabel.textColor = [SRTheme secondaryTextColor];
    cell.accessoryType = ([SRSettings shared].pageTurnStyle == indexPath.row) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [SRSettings shared].pageTurnStyle = indexPath.row;
    [[SRSettings shared] save];
    [tableView reloadData];
    [self playDemo];
}

@end

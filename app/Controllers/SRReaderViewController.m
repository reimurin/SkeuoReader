#import "SRReaderViewController.h"
#import "SRPageTurnPickerViewController.h"
#import "../Theme/SRTheme.h"
#import "../Services/SRSettings.h"
#import "../Services/SRCoreClient.h"
#import "../Views/SRDocRenderView.h"
#import "../Views/SRPDFView.h"
#import "../Views/SRSheetView.h"
#import "../Views/SRSlideView.h"
#import <QuartzCore/QuartzCore.h>

// Interactive V-notched crimson silk bookmark ribbon (echoes Reader-Icon!)
@interface SRRibbonView : UIView
@end

@implementation SRRibbonView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) { self.backgroundColor = [UIColor clearColor]; }
    return self;
}
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(0, 0)];
    [p addLineToPoint:CGPointMake(w, 0)];
    [p addLineToPoint:CGPointMake(w, h)];
    [p addLineToPoint:CGPointMake(w * 0.5f, h - 10.0f)];
    [p addLineToPoint:CGPointMake(0, h)];
    [p closePath];
    CGContextSaveGState(ctx);
    [p addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *cols = @[
        (__bridge id)[UIColor colorWithRed:0.78f green:0.15f blue:0.17f alpha:1.0f].CGColor,
        (__bridge id)[UIColor colorWithRed:0.54f green:0.08f blue:0.10f alpha:1.0f].CGColor
    ];
    CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cols, NULL);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0, 0), CGPointMake(w, 0), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);
    // Crisp silk highlight center stripe
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1.0f alpha:0.16f].CGColor);
    CGContextFillRect(ctx, CGRectMake(w * 0.30f, 0, w * 0.14f, h));
    CGContextRestoreGState(ctx);
    [[UIColor colorWithRed:0.32f green:0.04f blue:0.05f alpha:0.55f] setStroke];
    p.lineWidth = 0.8f;
    [p stroke];
}
@end

@interface SRReaderViewController () <UITableViewDataSource, UITableViewDelegate, UIAlertViewDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSDictionary *book;
@property (nonatomic, strong) NSDictionary *docMeta;
@property (nonatomic, strong) NSDictionary *curChunkData;
@property (nonatomic, strong) NSDictionary *cachedPrevChunk;
@property (nonatomic, assign) NSInteger cachedPrevIdx;
@property (nonatomic, strong) NSDictionary *cachedNextChunk;
@property (nonatomic, assign) NSInteger cachedNextIdx;
@property (nonatomic, copy) NSString *bookId;
@property (nonatomic, copy) NSString *format;
@property (nonatomic, copy) NSString *layoutMode; // @"novel" | @"doc" | @"original"
@property (nonatomic, assign) NSInteger chunkIndex;
@property (nonatomic, assign) NSInteger chunkCount;
@property (nonatomic, assign) BOOL chromeHidden;

// Rendering views
@property (nonatomic, strong) SRDocRenderView *docView;
@property (nonatomic, strong) SRPDFView *pdfView;
@property (nonatomic, strong) SRSheetView *sheetView;
@property (nonatomic, strong) SRSlideView *slideView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) SRRibbonView *ribbonIndicator;
@property (nonatomic, strong) NSArray *bookmarks;
@property (nonatomic, strong) UILabel *miniHudLabel;
@property (nonatomic, strong) UILabel *toastLabel;
@property (nonatomic, strong) UILabel *fontSizeValueLabel;
@property (nonatomic, strong) NSMutableArray *themeSwatches;
@property (nonatomic, strong) UIView *drawerSheet;
@property (nonatomic, strong) UIBarButtonItem *bmNavBtn;

// Interactive 1:1 finger-tracking page-turn state
@property (nonatomic, assign) BOOL isAnimatingPageTurn;
@property (nonatomic, assign) BOOL isInteractiveDragging;
@property (nonatomic, assign) BOOL dragForward;
@property (nonatomic, assign) CGFloat dragProgress;
@property (nonatomic, strong) UIView *turnStage;
@property (nonatomic, strong) UIImageView *turnCurView;
@property (nonatomic, strong) UIImageView *turnTargetView;
@property (nonatomic, strong) UIView *turnDimView;
@property (nonatomic, strong) UIImageView *turnEdgeShadow;
@property (nonatomic, strong) UIImage *softShadowImg;
@property (nonatomic, strong) NSDictionary *dragTargetChunk;
@property (nonatomic, assign) NSInteger dragTargetIdx;
@property (nonatomic, assign) NSInteger pendingTurnSeq;
@property (nonatomic, strong) UIButton *animStyleBtn;
@property (nonatomic, strong) UIPanGestureRecognizer *novelPan;

// Chrome & Panels
@property (nonatomic, strong) UISegmentedControl *modeSegment;
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *progressLabel;
@property (nonatomic, strong) UIView *stylePanel;
@property (nonatomic, strong) UIView *drawerOverlay;
@property (nonatomic, strong) UITableView *drawerTable;
@property (nonatomic, strong) NSArray *drawerItems;
@property (nonatomic, assign) NSInteger drawerKind; // 0: TOC, 1: Bookmarks, 2: Search
@end

@implementation SRReaderViewController

- (instancetype)initWithBook:(NSDictionary *)book {
    self = [super init];
    if (self) {
        self.book = book;
        self.bookId = book[@"id"] ?: @"";
        self.format = [book[@"format"] lowercaseString] ?: @"txt";
        self.layoutMode = book[@"layout_mode"] ?: @"doc";
        self.chunkIndex = [book[@"chunk_index"] integerValue];
        self.cachedPrevIdx = -1;
        self.cachedNextIdx = -1;
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    SRPaperTheme th = [SRSettings shared].paperTheme;
    self.view.backgroundColor = [SRTheme paperBackground:th];
    self.title = self.book[@"title"] ?: @"阅读器";

    // Nav right: crimson bookmark ribbon toggle button
    self.bmNavBtn = [[UIBarButtonItem alloc] initWithTitle:@"书签" style:UIBarButtonItemStyleBordered target:self action:@selector(toggleBookmark)];
    self.bmNavBtn.tintColor = [SRTheme crimsonColor];
    self.navigationItem.rightBarButtonItem = self.bmNavBtn;

    // Quiet reading mini-HUD at bottom edge (visible when chrome is hidden!)
    self.miniHudLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, self.view.bounds.size.height - 20, self.view.bounds.size.width - 32, 18)];
    self.miniHudLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.miniHudLabel.backgroundColor = [UIColor clearColor];
    self.miniHudLabel.font = [SRTheme uiFont:11.0f bold:NO];
    self.miniHudLabel.textAlignment = NSTextAlignmentRight;
    self.miniHudLabel.alpha = 0.0f;
    self.miniHudLabel.userInteractionEnabled = NO;

    // Content views
    CGRect contentFrame = self.view.bounds;
    self.docView = [[SRDocRenderView alloc] initWithFrame:contentFrame];
    self.docView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.docView];

    self.pdfView = [[SRPDFView alloc] initWithFrame:contentFrame];
    self.pdfView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.pdfView.hidden = YES;
    [self.view addSubview:self.pdfView];

    self.sheetView = [[SRSheetView alloc] initWithFrame:contentFrame];
    self.sheetView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.sheetView.hidden = YES;
    [self.view addSubview:self.sheetView];

    self.slideView = [[SRSlideView alloc] initWithFrame:contentFrame];
    self.slideView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.slideView.hidden = YES;
    [self.view addSubview:self.slideView];

    // V-notched crimson silk bookmark ribbon hanging top-right (synced to actual bookmarks!)
    self.ribbonIndicator = [[SRRibbonView alloc] initWithFrame:CGRectMake(self.view.bounds.size.width - 36, 0, 20, 48)];
    self.ribbonIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.ribbonIndicator.hidden = YES;
    self.ribbonIndicator.userInteractionEnabled = NO;
    [self.view addSubview:self.ribbonIndicator];
    [self.view addSubview:self.miniHudLabel];

    self.toastLabel = [[UILabel alloc] initWithFrame:CGRectMake((self.view.bounds.size.width - 210) * 0.5f, self.view.bounds.size.height * 0.42f, 210, 34)];
    self.toastLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    self.toastLabel.backgroundColor = [UIColor colorWithWhite:0.08f alpha:0.86f];
    self.toastLabel.textColor = [SRTheme ivoryColor];
    self.toastLabel.font = [SRTheme uiFont:13.0f bold:YES];
    self.toastLabel.textAlignment = NSTextAlignmentCenter;
    self.toastLabel.layer.cornerRadius = 7.0f;
    self.toastLabel.clipsToBounds = YES;
    self.toastLabel.alpha = 0.0f;
    self.toastLabel.userInteractionEnabled = NO;
    [self.view addSubview:self.toastLabel];

    // Bottom petrol control bar
    CGFloat barH = 92.0f;
    self.bottomBar = [[UIView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - barH, self.view.bounds.size.width, barH)];
    self.bottomBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.bottomBar.backgroundColor = [SRTheme petrolDarkColor];
    self.bottomBar.layer.borderWidth = 1.0f;
    self.bottomBar.layer.borderColor = [SRTheme brassColor].CGColor;
    [self.view addSubview:self.bottomBar];

    // Mode switcher row inside bottom bar
    self.modeSegment = [[UISegmentedControl alloc] initWithItems:@[@"小说", @"文档", @"原版"]];
    self.modeSegment.segmentedControlStyle = UISegmentedControlStyleBar;
    self.modeSegment.tintColor = [SRTheme petrolColor];
    self.modeSegment.frame = CGRectMake(12, 6, 176, 30);
    [self syncModeSegment];
    [self.modeSegment addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventValueChanged];
    [self.bottomBar addSubview:self.modeSegment];

    self.progressLabel = [[UILabel alloc] initWithFrame:CGRectMake(194, 6, self.view.bounds.size.width - 206, 30)];
    self.progressLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.progressLabel.textAlignment = NSTextAlignmentRight;
    self.progressLabel.backgroundColor = [UIColor clearColor];
    self.progressLabel.textColor = [SRTheme ivoryColor];
    self.progressLabel.font = [SRTheme uiFont:12.0f bold:NO];
    self.progressLabel.text = @"加载中…";
    [self.bottomBar addSubview:self.progressLabel];

    // Slider row with crisp vector chevrons (no emoji!)
    UIButton *prevBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    prevBtn.frame = CGRectMake(8, 38, 42, 24);
    [prevBtn setImage:[self chevronImageLeft:YES] forState:UIControlStateNormal];
    [prevBtn addTarget:self action:@selector(prevChunk) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:prevBtn];

    self.progressSlider = [[UISlider alloc] initWithFrame:CGRectMake(54, 38, self.view.bounds.size.width - 108, 24)];
    self.progressSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.progressSlider.minimumTrackTintColor = [SRTheme brassLightColor];
    [self.progressSlider addTarget:self action:@selector(sliderValueChanged:) forControlEvents:UIControlEventValueChanged];
    [self.progressSlider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [self.bottomBar addSubview:self.progressSlider];

    UIButton *nextBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    nextBtn.frame = CGRectMake(self.view.bounds.size.width - 50, 38, 42, 24);
    nextBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [nextBtn setImage:[self chevronImageLeft:NO] forState:UIControlStateNormal];
    [nextBtn addTarget:self action:@selector(nextChunk) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:nextBtn];

    // Bottom action buttons
    NSArray *titles = @[@"目录", @"书签夹", @"搜索", @"Aa 排版"];
    CGFloat bw = self.view.bounds.size.width / titles.count;
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(i * bw, 62, bw, 28);
        b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        b.tag = i;
        [b setTitle:titles[i] forState:UIControlStateNormal];
        [b setTitleColor:[SRTheme ivoryColor] forState:UIControlStateNormal];
        b.titleLabel.font = [SRTheme uiFont:13.0f bold:YES];
        [b addTarget:self action:@selector(bottomAction:) forControlEvents:UIControlEventTouchUpInside];
        [self.bottomBar addSubview:b];
    }

    // 1:1 Interactive finger-tracking pan gesture on docView (for Novel mode!)
    UITapGestureRecognizer *docTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleContentTap:)];
    docTap.cancelsTouchesInView = NO;
    [self.docView addGestureRecognizer:docTap];

    self.novelPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleNovelPan:)];
    self.novelPan.delegate = self;
    self.novelPan.maximumNumberOfTouches = 1;
    [self.docView addGestureRecognizer:self.novelPan];
    [docTap requireGestureRecognizerToFail:self.novelPan];

    // Also allow docView non-novel swipes
    UISwipeGestureRecognizer *docSwipeL = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleDocSwipeLeft)];
    docSwipeL.direction = UISwipeGestureRecognizerDirectionLeft;
    [self.docView addGestureRecognizer:docSwipeL];
    UISwipeGestureRecognizer *docSwipeR = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleDocSwipeRight)];
    docSwipeR.direction = UISwipeGestureRecognizerDirectionRight;
    [self.docView addGestureRecognizer:docSwipeR];

    // Attach tap & manual left/right swipe page-turn gestures to pdfView & slideView
    for (UIView *targetView in @[self.pdfView, self.slideView]) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleContentTap:)];
        tap.cancelsTouchesInView = NO;
        [targetView addGestureRecognizer:tap];

        UISwipeGestureRecognizer *swipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(nextChunk)];
        swipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
        [targetView addGestureRecognizer:swipeLeft];

        UISwipeGestureRecognizer *swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(prevChunk)];
        swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
        [targetView addGestureRecognizer:swipeRight];
    }
    UITapGestureRecognizer *sheetTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleSheetTap:)];
    sheetTap.cancelsTouchesInView = NO;
    [self.sheetView addGestureRecognizer:sheetTap];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.center = CGPointMake(self.view.bounds.size.width * 0.5f, self.view.bounds.size.height * 0.45f);
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:self.spinner];

    [self buildStylePanel];
    [self buildDrawer];
    [self loadDocument];
    [self reloadBookmarks];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self cancelPageTurnAnimation];
    [self saveProgress];
}

- (UIImage *)softEdgeShadowImage {
    if (self.softShadowImg) return self.softShadowImg;
    CGSize sz = CGSizeMake(22.0f, 4.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[
        (__bridge id)[UIColor colorWithWhite:0.0f alpha:0.34f].CGColor,
        (__bridge id)[UIColor colorWithWhite:0.0f alpha:0.12f].CGColor,
        (__bridge id)[UIColor colorWithWhite:0.0f alpha:0.0f].CGColor
    ];
    CGFloat locs[] = { 0.0f, 0.42f, 1.0f };
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, locs);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(sz.width, 0), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);
    self.softShadowImg = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return self.softShadowImg;
}

- (void)cancelPageTurnAnimation {
    self.pendingTurnSeq++;
    [self.turnCurView.layer removeAllAnimations];
    [self.turnTargetView.layer removeAllAnimations];
    [self.turnDimView.layer removeAllAnimations];
    [self.turnEdgeShadow.layer removeAllAnimations];
    [self.turnStage removeFromSuperview];
    self.turnStage = nil;
    self.turnCurView = nil;
    self.turnTargetView = nil;
    self.turnDimView = nil;
    self.turnEdgeShadow = nil;
    self.dragTargetChunk = nil;
    self.docView.scrollView.scrollEnabled = YES;
    self.isInteractiveDragging = NO;
    self.isAnimatingPageTurn = NO;
}

- (void)showToast:(NSString *)msg {
    self.toastLabel.text = msg;
    [self.toastLabel.layer removeAllAnimations];
    self.toastLabel.alpha = 1.0f;
    [UIView animateWithDuration:0.30 delay:0.85 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.toastLabel.alpha = 0.0f;
    } completion:nil];
}

- (UIImage *)snapshotForView:(UIView *)v {
    if (v == self.docView) {
        return [self.docView captureViewportSnapshot];
    }
    CGRect b = v.bounds;
    if (b.size.width < 10 || b.size.height < 10) return nil;
    UIGraphicsBeginImageContextWithOptions(b.size, YES, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        UIGraphicsEndImageContext();
        return nil;
    }
    [v.layer renderInContext:ctx];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (UIImage *)snapshotForChunk:(NSDictionary *)chunk {
    SRSettings *st = [SRSettings shared];
    SRDocRenderView *off = [[SRDocRenderView alloc] initWithFrame:self.docView.bounds];
    [off renderChunk:chunk
              bookId:self.bookId
                mode:self.layoutMode
               theme:st.paperTheme
            fontSize:st.readerFontSize
          lineHeight:st.lineHeight
          fontFamily:st.fontFamily
         restoreOffY:0.0f];
    return [self snapshotForView:off];
}

- (void)prefetchAdjacentChunks {
    NSInteger prevIdx = self.chunkIndex - 1;
    NSInteger nextIdx = self.chunkIndex + 1;
    if (prevIdx >= 0 && self.cachedPrevIdx != prevIdx) {
        NSString *u = [NSString stringWithFormat:@"/api/doc/chunk?id=%@&idx=%ld",
                       [SRCoreClient urlEncode:self.bookId], (long)prevIdx];
        [[SRCoreClient shared] getPath:u completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            if (ok && [json[@"chunk"] isKindOfClass:[NSDictionary class]]) {
                self.cachedPrevIdx = prevIdx;
                self.cachedPrevChunk = json[@"chunk"];
            }
        }];
    }
    if (nextIdx < self.chunkCount && self.cachedNextIdx != nextIdx) {
        NSString *u = [NSString stringWithFormat:@"/api/doc/chunk?id=%@&idx=%ld",
                       [SRCoreClient urlEncode:self.bookId], (long)nextIdx];
        [[SRCoreClient shared] getPath:u completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            if (ok && [json[@"chunk"] isKindOfClass:[NSDictionary class]]) {
                self.cachedNextIdx = nextIdx;
                self.cachedNextChunk = json[@"chunk"];
            }
        }];
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.novelPan) {
        if (![self.layoutMode isEqualToString:@"novel"] || self.docView.hidden) return NO;
        if ([SRSettings shared].pageTurnStyle == 4) return NO;
        if (self.isAnimatingPageTurn) return NO;
        CGPoint v = [self.novelPan velocityInView:self.docView];
        return (fabs(v.x) > fabs(v.y) * 1.15f && fabs(v.x) > 10.0f);
    }
    return YES;
}

- (void)handleDocSwipeLeft {
    if ([self.layoutMode isEqualToString:@"novel"]) return; // handled by 1:1 pan!
    [self nextChunk];
}

- (void)handleDocSwipeRight {
    if ([self.layoutMode isEqualToString:@"novel"]) return; // handled by 1:1 pan!
    [self prevChunk];
}

- (void)setupInteractiveStageCurSnap:(UIImage *)curSnap targetSnap:(UIImage *)targetSnap forward:(BOOL)forward {
    CGRect frame = self.docView.frame;
    CGFloat w = frame.size.width;
    CGFloat h = frame.size.height;

    self.turnStage = [[UIView alloc] initWithFrame:frame];
    self.turnStage.backgroundColor = [SRTheme paperBackground:[SRSettings shared].paperTheme];
    self.turnStage.clipsToBounds = YES;
    self.turnStage.userInteractionEnabled = NO;

    self.turnTargetView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    self.turnTargetView.image = targetSnap;
    self.turnCurView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    self.turnCurView.image = curSnap;

    self.turnDimView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    self.turnDimView.backgroundColor = [UIColor blackColor];
    self.turnDimView.alpha = 0.0f;

    self.turnEdgeShadow = [[UIImageView alloc] initWithImage:[self softEdgeShadowImage]];
    self.turnEdgeShadow.frame = CGRectMake(w, 0, 22.0f, h);

    if (forward) {
        [self.turnStage addSubview:self.turnTargetView];
        [self.turnStage addSubview:self.turnDimView];
        [self.turnStage addSubview:self.turnCurView];
        [self.turnStage addSubview:self.turnEdgeShadow];
    } else {
        [self.turnStage addSubview:self.turnCurView];
        [self.turnStage addSubview:self.turnDimView];
        [self.turnStage addSubview:self.turnTargetView];
        [self.turnStage addSubview:self.turnEdgeShadow];
    }
    [self.view insertSubview:self.turnStage aboveSubview:self.docView];
}

- (void)applyInteractiveProgress:(CGFloat)p forward:(BOOL)forward style:(NSInteger)style {
    p = MAX(0.0f, MIN(1.0f, p));
    CGFloat w = self.turnStage.bounds.size.width;
    CGFloat h = self.turnStage.bounds.size.height;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.turnCurView.layer.anchorPoint = CGPointMake(0.5f, 0.5f);
    self.turnCurView.layer.position = CGPointMake(w * 0.5f, h * 0.5f);
    self.turnTargetView.layer.anchorPoint = CGPointMake(0.5f, 0.5f);
    self.turnTargetView.layer.position = CGPointMake(w * 0.5f, h * 0.5f);

    if (style == 0) {
        // 覆盖重叠式（1:1 跟手揭开/盖入，停在任意位置！）
        self.turnCurView.alpha = 1.0f;
        self.turnTargetView.alpha = 1.0f;
        if (forward) {
            self.turnCurView.layer.transform = CATransform3DMakeTranslation(-w * p, 0, 0);
            self.turnTargetView.layer.transform = CATransform3DIdentity;
            self.turnDimView.alpha = 0.24f * (1.0f - p);
            self.turnEdgeShadow.hidden = (p <= 0.005f || p >= 0.995f);
            self.turnEdgeShadow.frame = CGRectMake(w * (1.0f - p), 0, 22.0f, h);
        } else {
            self.turnCurView.layer.transform = CATransform3DIdentity;
            self.turnTargetView.layer.transform = CATransform3DMakeTranslation(-w * (1.0f - p), 0, 0);
            self.turnDimView.alpha = 0.24f * p;
            self.turnEdgeShadow.hidden = (p <= 0.005f || p >= 0.995f);
            self.turnEdgeShadow.frame = CGRectMake(w * p, 0, 22.0f, h);
        }
    } else if (style == 1) {
        // 平移滑动式（双页严丝合缝跟手推移）
        self.turnCurView.alpha = 1.0f;
        self.turnTargetView.alpha = 1.0f;
        self.turnDimView.alpha = 0.0f;
        self.turnEdgeShadow.hidden = YES;
        if (forward) {
            self.turnCurView.layer.transform = CATransform3DMakeTranslation(-w * p, 0, 0);
            self.turnTargetView.layer.transform = CATransform3DMakeTranslation(w * (1.0f - p), 0, 0);
        } else {
            self.turnCurView.layer.transform = CATransform3DMakeTranslation(w * p, 0, 0);
            self.turnTargetView.layer.transform = CATransform3DMakeTranslation(-w * (1.0f - p), 0, 0);
        }
    } else if (style == 2) {
        // 仿真翻页（3D 透视绕书脊跟手翻开，停在任意角度！）
        self.turnCurView.alpha = 1.0f;
        self.turnTargetView.alpha = 1.0f;
        self.turnEdgeShadow.hidden = YES;
        if (forward) {
            self.turnCurView.alpha = (p < 0.88f) ? 1.0f : MAX(0.0f, 1.0f - (p - 0.88f) * 8.0f);
            self.turnTargetView.alpha = 1.0f;
            self.turnCurView.layer.anchorPoint = CGPointMake(0.0f, 0.5f);
            self.turnCurView.layer.position = CGPointMake(0.0f, h * 0.5f);
            CATransform3D t = CATransform3DIdentity;
            t.m34 = -1.0f / 750.0f;
            t = CATransform3DRotate(t, -p * (float)(M_PI * 0.56), 0.0f, 1.0f, 0.0f);
            self.turnCurView.layer.transform = t;
            self.turnTargetView.layer.transform = CATransform3DIdentity;
            self.turnDimView.alpha = 0.28f * (1.0f - p);
        } else {
            self.turnTargetView.alpha = (p > 0.12f) ? 1.0f : MAX(0.0f, p * 8.0f);
            self.turnCurView.alpha = 1.0f;
            self.turnTargetView.layer.anchorPoint = CGPointMake(0.0f, 0.5f);
            self.turnTargetView.layer.position = CGPointMake(0.0f, h * 0.5f);
            CATransform3D t = CATransform3DIdentity;
            t.m34 = -1.0f / 750.0f;
            t = CATransform3DRotate(t, -(1.0f - p) * (float)(M_PI * 0.56), 0.0f, 1.0f, 0.0f);
            self.turnTargetView.layer.transform = t;
            self.turnCurView.layer.transform = CATransform3DIdentity;
            self.turnDimView.alpha = 0.28f * p;
        }
    } else {
        // 淡入淡出（1:1 跟手溶解，停在中间即为 50/50 叠化）
        self.turnCurView.layer.transform = CATransform3DIdentity;
        self.turnTargetView.layer.transform = CATransform3DIdentity;
        self.turnDimView.alpha = 0.0f;
        self.turnEdgeShadow.hidden = YES;
        if (forward) {
            self.turnCurView.alpha = 1.0f - p;
            self.turnTargetView.alpha = 1.0f;
        } else {
            self.turnTargetView.alpha = p;
            self.turnCurView.alpha = 1.0f;
        }
    }
    [CATransaction commit];
}

- (void)handleNovelPan:(UIPanGestureRecognizer *)pan {
    if (self.isAnimatingPageTurn) return;
    CGFloat w = MAX(180.0f, self.docView.bounds.size.width);
    CGPoint tr = [pan translationInView:self.docView];
    CGPoint vel = [pan velocityInView:self.docView];
    NSInteger style = [SRSettings shared].pageTurnStyle;

    if (pan.state == UIGestureRecognizerStateBegan) {
        BOOL forward = (tr.x < 0 || (tr.x == 0 && vel.x < 0));
        NSInteger targetIdx = forward ? self.chunkIndex + 1 : self.chunkIndex - 1;
        if (targetIdx < 0 || targetIdx >= self.chunkCount) {
            [self showToast:(forward ? @"已是最后一章" : @"已是第一章")];
            return;
        }
        NSDictionary *targetChunk = forward
            ? (self.cachedNextIdx == targetIdx ? self.cachedNextChunk : nil)
            : (self.cachedPrevIdx == targetIdx ? self.cachedPrevChunk : nil);
        if (!targetChunk) {
            [self prefetchAdjacentChunks];
            return;
        }
        UIImage *curSnap = [self snapshotForView:self.docView];
        UIImage *targetSnap = [self snapshotForChunk:targetChunk];
        if (!curSnap || !targetSnap) return;

        self.isInteractiveDragging = YES;
        self.dragForward = forward;
        self.dragProgress = 0.0f;
        self.dragTargetIdx = targetIdx;
        self.dragTargetChunk = targetChunk;
        self.docView.scrollView.scrollEnabled = NO;

        [self setupInteractiveStageCurSnap:curSnap targetSnap:targetSnap forward:forward];
        [self applyInteractiveProgress:0.0f forward:forward style:style];
    } else if (pan.state == UIGestureRecognizerStateChanged && self.isInteractiveDragging) {
        CGFloat raw = self.dragForward ? (-tr.x / w) : (tr.x / w);
        self.dragProgress = MAX(0.0f, MIN(1.0f, raw));
        [self applyInteractiveProgress:self.dragProgress forward:self.dragForward style:style];
    } else if (self.isInteractiveDragging) {
        BOOL sameDirFlick = self.dragForward ? (vel.x < -360.0f) : (vel.x > 360.0f);
        BOOL commit = (self.dragProgress > 0.28f || sameDirFlick);
        CGFloat remaining = commit ? (1.0f - self.dragProgress) : self.dragProgress;
        NSTimeInterval dur = MAX(0.11, MIN(0.28, remaining * 0.30));

        self.isInteractiveDragging = NO;
        self.isAnimatingPageTurn = YES;
        NSInteger mySeq = ++self.pendingTurnSeq;
        BOOL fwd = self.dragForward;
        NSInteger targetIdx = self.dragTargetIdx;
        NSDictionary *targetChunk = self.dragTargetChunk;

        [UIView animateWithDuration:dur delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            [self applyInteractiveProgress:(commit ? 1.0f : 0.0f) forward:fwd style:style];
        } completion:^(BOOL finished) {
            if (self.pendingTurnSeq != mySeq) return;
            if (commit && targetChunk) {
                self.chunkIndex = targetIdx;
                self.curChunkData = targetChunk;
                self.progressSlider.value = self.chunkIndex;
                [self renderCurrentChunkRestoreY:0.0f];
                [self saveProgress];
                [self prefetchAdjacentChunks];
            }
            [self cancelPageTurnAnimation];
        }];
    }
}

- (void)playNovelPageTurnFromSnapshot:(UIImage *)snap forward:(BOOL)forward {
    NSInteger style = [SRSettings shared].pageTurnStyle;
    if (style == 4 || !snap || ![self.layoutMode isEqualToString:@"novel"]) {
        self.isAnimatingPageTurn = NO;
        return;
    }
    UIImage *targetSnap = [self snapshotForView:self.docView];
    if (!targetSnap) {
        self.isAnimatingPageTurn = NO;
        return;
    }
    [self setupInteractiveStageCurSnap:snap targetSnap:targetSnap forward:forward];
    [self applyInteractiveProgress:0.0f forward:forward style:style];
    NSInteger mySeq = ++self.pendingTurnSeq;
    NSTimeInterval dur = (style == 2) ? 0.38 : 0.28;
    [UIView animateWithDuration:dur delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        [self applyInteractiveProgress:1.0f forward:forward style:style];
    } completion:^(BOOL finished) {
        if (self.pendingTurnSeq == mySeq) [self cancelPageTurnAnimation];
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((dur + 0.12) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.pendingTurnSeq == mySeq) [self cancelPageTurnAnimation];
    });
}

- (void)syncModeSegment {
    if ([self.layoutMode isEqualToString:@"novel"]) self.modeSegment.selectedSegmentIndex = 0;
    else if ([self.layoutMode isEqualToString:@"original"]) self.modeSegment.selectedSegmentIndex = 2;
    else self.modeSegment.selectedSegmentIndex = 1;
}

- (void)modeChanged:(UISegmentedControl *)seg {
    if (seg.selectedSegmentIndex == 0) self.layoutMode = @"novel";
    else if (seg.selectedSegmentIndex == 2) self.layoutMode = @"original";
    else self.layoutMode = @"doc";
    [self renderCurrentChunkRestoreY:0.0f];
    [self saveProgress];
}

- (void)loadDocument {
    [self.spinner startAnimating];
    if ([self.format isEqualToString:@"pdf"]) {
        NSString *path = self.book[@"path"] ?: @"";
        [self.pdfView openPDFAtPath:path];
        self.pdfView.cropMargins = [SRSettings shared].pdfCropMargins;
    }

    NSString *url = [NSString stringWithFormat:@"/api/doc/meta?id=%@", [SRCoreClient urlEncode:self.bookId]];
    [[SRCoreClient shared] getPath:url completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        [self.spinner stopAnimating];
        if (ok && [json[@"meta"] isKindOfClass:[NSDictionary class]]) {
            self.docMeta = json[@"meta"];
            self.chunkCount = MAX(1, [self.docMeta[@"chunk_count"] integerValue]);
            BOOL scanned = [self.docMeta[@"scanned_pdf"] boolValue];
            if (scanned && [self.format isEqualToString:@"pdf"]) {
                self.layoutMode = @"original";
                [self syncModeSegment];
            }
            if (self.chunkIndex >= self.chunkCount) self.chunkIndex = self.chunkCount - 1;
            self.progressSlider.minimumValue = 0;
            self.progressSlider.maximumValue = MAX(1, self.chunkCount - 1);
            [self loadChunkAtIndex:self.chunkIndex restoreY:[self.book[@"scroll_offset"] floatValue]];
        } else if ([self.format isEqualToString:@"pdf"] && self.pdfView.pageCount > 0) {
            // Native PDF fallback even if Rust text parse hit an exotic PDF
            self.chunkCount = self.pdfView.pageCount;
            self.layoutMode = @"original";
            [self syncModeSegment];
            self.progressSlider.minimumValue = 0;
            self.progressSlider.maximumValue = MAX(1, self.chunkCount - 1);
            [self renderCurrentChunkRestoreY:0.0f];
        } else {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"解析失败" message:err ?: @"无法解析此文档" delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
        }
    }];
}

- (void)loadChunkAtIndex:(NSInteger)idx restoreY:(CGFloat)offY {
    [self loadChunkAtIndex:idx restoreY:offY animated:NO forward:YES];
}

- (void)loadChunkAtIndex:(NSInteger)idx restoreY:(CGFloat)offY animated:(BOOL)animated forward:(BOOL)forward {
    NSInteger clamped = MAX(0, MIN(MAX(0, self.chunkCount - 1), idx));
    if (animated && self.isAnimatingPageTurn) {
        return; // Strictly ignore rapid overlapping turns so animations never glitch!
    }
    UIImage *snapshot = nil;
    BOOL useNovelAnim = animated && [self.layoutMode isEqualToString:@"novel"] && !self.docView.hidden
                        && [SRSettings shared].pageTurnStyle != 4;
    if (useNovelAnim) {
        snapshot = [self snapshotForView:self.docView];
        if (snapshot) self.isAnimatingPageTurn = YES;
    }

    self.chunkIndex = clamped;
    self.progressSlider.value = self.chunkIndex;
    [self updateProgressLabel];

    if ([self.format isEqualToString:@"pdf"] && [self.layoutMode isEqualToString:@"original"]) {
        [self renderCurrentChunkRestoreY:0.0f];
        self.isAnimatingPageTurn = NO;
        return;
    }

    if (!useNovelAnim) [self.spinner startAnimating];
    NSString *url = [NSString stringWithFormat:@"/api/doc/chunk?id=%@&idx=%ld",
                     [SRCoreClient urlEncode:self.bookId], (long)self.chunkIndex];
    [[SRCoreClient shared] getPath:url completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        [self.spinner stopAnimating];
        if (ok && [json[@"chunk"] isKindOfClass:[NSDictionary class]]) {
            self.curChunkData = json[@"chunk"];
            [self renderCurrentChunkRestoreY:offY];
            [self prefetchAdjacentChunks];
            if (useNovelAnim && snapshot) {
                [self playNovelPageTurnFromSnapshot:snapshot forward:forward];
            } else {
                self.isAnimatingPageTurn = NO;
            }
        } else {
            self.isAnimatingPageTurn = NO;
        }
    }];
}

- (void)renderCurrentChunkRestoreY:(CGFloat)offY {
    SRSettings *st = [SRSettings shared];
    UIColor *bg = [SRTheme paperBackground:st.paperTheme];
    self.view.backgroundColor = bg;

    self.docView.hidden = YES;
    self.pdfView.hidden = YES;
    self.sheetView.hidden = YES;
    self.slideView.hidden = YES;

    if ([self.format isEqualToString:@"pdf"] && [self.layoutMode isEqualToString:@"original"]) {
        self.pdfView.hidden = NO;
        self.pdfView.cropMargins = st.pdfCropMargins;
        [self.pdfView applyBackgroundColor:bg];
        [self.pdfView showPage:self.chunkIndex];
    } else if (([self.format isEqualToString:@"xlsx"] || [self.format isEqualToString:@"csv"])
               && [self.layoutMode isEqualToString:@"original"]
               && [self.curChunkData[@"sheet"] isKindOfClass:[NSDictionary class]]) {
        self.sheetView.hidden = NO;
        [self.sheetView renderSheet:self.curChunkData[@"sheet"] theme:st.paperTheme fontSize:st.readerFontSize];
    } else if ([self.format isEqualToString:@"pptx"]
               && [self.layoutMode isEqualToString:@"original"]
               && [self.curChunkData[@"slide"] isKindOfClass:[NSDictionary class]]) {
        self.slideView.hidden = NO;
        [self.slideView renderSlide:self.curChunkData[@"slide"] bookId:self.bookId theme:st.paperTheme];
    } else if (self.curChunkData) {
        self.docView.hidden = NO;
        [self.docView renderChunk:self.curChunkData
                           bookId:self.bookId
                             mode:self.layoutMode
                            theme:st.paperTheme
                         fontSize:st.readerFontSize
                       lineHeight:st.lineHeight
                       fontFamily:st.fontFamily
                      restoreOffY:offY];
    }
    [self updateProgressLabel];
    [self syncBookmarkRibbon];
}

- (void)updateProgressLabel {
    NSInteger tot = MAX(1, self.chunkCount);
    NSInteger cur = self.chunkIndex + 1;
    NSString *unit = @"章";
    if ([self.format isEqualToString:@"pdf"] || [self.format isEqualToString:@"pptx"]) unit = @"页";
    else if ([self.format isEqualToString:@"xlsx"] || [self.format isEqualToString:@"csv"]) unit = @"表";
    self.progressLabel.text = [NSString stringWithFormat:@"%ld / %ld %@", (long)cur, (long)tot, unit];
    NSInteger pct = (NSInteger)roundf((CGFloat)cur / (CGFloat)tot * 100.0f);
    NSString *ct = self.curChunkData[@"title"] ?: @"";
    self.miniHudLabel.text = [NSString stringWithFormat:@"%@  ·  %ld/%ld %@ (%ld%%)", ct, (long)cur, (long)tot, unit, (long)pct];
    self.miniHudLabel.textColor = [SRTheme paperSubText:[SRSettings shared].paperTheme];
}

- (void)reloadBookmarks {
    NSString *url = [NSString stringWithFormat:@"/api/bookmarks?id=%@", [SRCoreClient urlEncode:self.bookId]];
    [[SRCoreClient shared] getPath:url completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        if (ok && [json[@"bookmarks"] isKindOfClass:[NSArray class]]) {
            self.bookmarks = json[@"bookmarks"];
            [self syncBookmarkRibbon];
        }
    }];
}

- (NSDictionary *)bookmarkForCurrentChunk {
    for (NSDictionary *bm in self.bookmarks) {
        if ([bm[@"chunk_index"] integerValue] == self.chunkIndex) return bm;
    }
    return nil;
}

- (void)syncBookmarkRibbon {
    BOOL hasBm = ([self bookmarkForCurrentChunk] != nil);
    self.ribbonIndicator.hidden = !hasBm;
    self.bmNavBtn.title = hasBm ? @"已签" : @"书签";
}

- (void)saveProgress {
    if (!self.bookId.length || self.chunkCount <= 0) return;
    CGFloat offY = self.docView.hidden ? 0.0f : self.docView.scrollView.contentOffset.y;
    CGFloat prog = (self.chunkCount <= 1) ? 1.0f : ((CGFloat)(self.chunkIndex + 1) / (CGFloat)self.chunkCount);
    NSDictionary *payload = @{
        @"id": self.bookId,
        @"chunk_index": @(self.chunkIndex),
        @"scroll_offset": @(MAX(0.0f, offY)),
        @"progress": @(prog),
        @"layout_mode": self.layoutMode ?: @"doc"
    };
    [[SRCoreClient shared] postPath:@"/api/books/progress" jsonBody:payload completion:nil];
}

- (void)prevChunk {
    if (self.isAnimatingPageTurn) return;
    if (self.chunkIndex > 0) {
        [self saveProgress];
        [self loadChunkAtIndex:self.chunkIndex - 1 restoreY:0.0f animated:YES forward:NO];
    } else {
        [self showToast:@"已是第一页"];
    }
}

- (void)nextChunk {
    if (self.isAnimatingPageTurn) return;
    if (self.chunkIndex + 1 < self.chunkCount) {
        [self saveProgress];
        [self loadChunkAtIndex:self.chunkIndex + 1 restoreY:0.0f animated:YES forward:YES];
    } else {
        [self showToast:@"已是最后一页"];
    }
}

- (void)sliderValueChanged:(UISlider *)slider {
    NSInteger target = (NSInteger)roundf(slider.value);
    self.progressLabel.text = [NSString stringWithFormat:@"松手跳至 %ld / %ld", (long)(target + 1), (long)MAX(1, self.chunkCount)];
}

- (void)sliderChanged:(UISlider *)slider {
    NSInteger target = (NSInteger)roundf(slider.value);
    if (target != self.chunkIndex) {
        [self cancelPageTurnAnimation];
        [self loadChunkAtIndex:target restoreY:0.0f animated:NO forward:(target > self.chunkIndex)];
    } else {
        [self updateProgressLabel];
    }
}

- (UIImage *)chevronImageLeft:(BOOL)isLeft {
    CGSize sz = CGSizeMake(18, 18);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, [SRTheme brassLightColor].CGColor);
    CGContextSetLineWidth(ctx, 2.4f);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    if (isLeft) {
        CGContextMoveToPoint(ctx, 12.0f, 3.0f);
        CGContextAddLineToPoint(ctx, 6.0f, 9.0f);
        CGContextAddLineToPoint(ctx, 12.0f, 15.0f);
    } else {
        CGContextMoveToPoint(ctx, 6.0f, 3.0f);
        CGContextAddLineToPoint(ctx, 12.0f, 9.0f);
        CGContextAddLineToPoint(ctx, 6.0f, 15.0f);
    }
    CGContextStrokePath(ctx);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)toggleChrome {
    self.chromeHidden = !self.chromeHidden;
    [self.navigationController setNavigationBarHidden:self.chromeHidden animated:YES];
    CGFloat slideOut = self.bottomBar.bounds.size.height + 4.0f;
    self.bottomBar.userInteractionEnabled = !self.chromeHidden;
    [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
        self.bottomBar.transform = self.chromeHidden ? CGAffineTransformMakeTranslation(0, slideOut) : CGAffineTransformIdentity;
        self.miniHudLabel.alpha = self.chromeHidden ? 0.82f : 0.0f;
    } completion:nil];
}

- (void)handleSheetTap:(UITapGestureRecognizer *)tap {
    if (!self.stylePanel.hidden) {
        self.stylePanel.hidden = YES;
        return;
    }
    CGPoint p = [tap locationInView:self.view];
    if (p.y > self.view.bounds.size.height * 0.25f && p.y < self.view.bounds.size.height * 0.75f) {
        [self toggleChrome];
    }
}

- (void)handleContentTap:(UITapGestureRecognizer *)tap {
    if (!self.stylePanel.hidden) {
        self.stylePanel.hidden = YES;
        return;
    }
    CGPoint p = [tap locationInView:self.view];
    CGFloat w = self.view.bounds.size.width;
    if (p.x < w * 0.22f) {
        [self prevChunk];
    } else if (p.x > w * 0.78f) {
        [self nextChunk];
    } else {
        [self toggleChrome];
    }
}

- (void)toggleBookmark {
    NSDictionary *existing = [self bookmarkForCurrentChunk];
    if (existing) {
        NSString *bid = existing[@"id"] ?: @"";
        [[SRCoreClient shared] postPath:@"/api/bookmarks/delete" jsonBody:@{ @"id": bid } completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            if (ok) {
                [self reloadBookmarks];
                [self showToast:@"已移除书签"];
            }
        }];
        return;
    }
    CGFloat offY = self.docView.hidden ? 0.0f : self.docView.scrollView.contentOffset.y;
    NSString *title = self.curChunkData[@"title"] ?: [NSString stringWithFormat:@"第 %ld 页", (long)(self.chunkIndex + 1)];
    NSString *snippet = self.docView.hidden ? title : [self.docView currentVisibleSnippet];
    NSDictionary *payload = @{
        @"book_id": self.bookId,
        @"chunk_index": @(self.chunkIndex),
        @"scroll_offset": @(MAX(0.0f, offY)),
        @"title": title,
        @"snippet": snippet
    };
    [[SRCoreClient shared] postPath:@"/api/bookmarks/add" jsonBody:payload completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        if (ok) {
            [self reloadBookmarks];
            self.ribbonIndicator.hidden = NO;
            self.ribbonIndicator.frame = CGRectMake(self.view.bounds.size.width - 36, -50, 20, 48);
            [UIView animateWithDuration:0.36 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
                self.ribbonIndicator.frame = CGRectMake(self.view.bounds.size.width - 36, 0, 20, 48);
            } completion:nil];
            [self showToast:@"已添加绯红书签"];
        }
    }];
}

#pragma mark - Style Panel (Aa)

- (void)buildStylePanel {
    CGFloat pw = MIN(self.view.bounds.size.width - 24.0f, 380.0f);
    CGFloat ph = 200.0f;
    self.stylePanel = [[UIView alloc] initWithFrame:CGRectMake((self.view.bounds.size.width - pw) * 0.5f, self.view.bounds.size.height - 92 - ph - 8, pw, ph)];
    self.stylePanel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin;
    self.stylePanel.backgroundColor = [SRTheme petrolDarkColor];
    self.stylePanel.layer.cornerRadius = 10.0f;
    self.stylePanel.layer.borderWidth = 1.0f;
    self.stylePanel.layer.borderColor = [SRTheme brassColor].CGColor;
    self.stylePanel.hidden = YES;
    [self.view addSubview:self.stylePanel];

    // Paper theme swatches
    UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 12, 60, 28)];
    tLbl.text = @"纸张";
    tLbl.textColor = [SRTheme ivoryColor];
    tLbl.backgroundColor = [UIColor clearColor];
    tLbl.font = [SRTheme uiFont:13.0f bold:YES];
    [self.stylePanel addSubview:tLbl];

    CGFloat sw = (pw - 90) / 4.0f;
    self.themeSwatches = [NSMutableArray array];
    for (NSInteger i = 0; i < 4; i++) {
        UIButton *sb = [UIButton buttonWithType:UIButtonTypeCustom];
        sb.frame = CGRectMake(72 + i * sw, 10, sw - 6, 32);
        sb.tag = 100 + i;
        sb.backgroundColor = [SRTheme paperBackground:(SRPaperTheme)i];
        sb.layer.cornerRadius = 5.0f;
        sb.layer.borderWidth = ([SRSettings shared].paperTheme == i) ? 2.5f : 1.0f;
        sb.layer.borderColor = ([SRSettings shared].paperTheme == i) ? [SRTheme brassLightColor].CGColor : [SRTheme cardBorderColor].CGColor;
        [sb setTitle:[SRTheme paperName:(SRPaperTheme)i] forState:UIControlStateNormal];
        [sb setTitleColor:[SRTheme paperText:(SRPaperTheme)i] forState:UIControlStateNormal];
        sb.titleLabel.font = [SRTheme uiFont:12.0f bold:YES];
        [sb addTarget:self action:@selector(pickTheme:) forControlEvents:UIControlEventTouchUpInside];
        [self.stylePanel addSubview:sb];
        [self.themeSwatches addObject:sb];
    }

    // Font size A- / readout / A+
    UILabel *fLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 56, 56, 30)];
    fLbl.text = @"字号";
    fLbl.textColor = [SRTheme ivoryColor];
    fLbl.backgroundColor = [UIColor clearColor];
    fLbl.font = [SRTheme uiFont:13.0f bold:YES];
    [self.stylePanel addSubview:fLbl];

    CGFloat btnW = (pw - 148) * 0.5f;
    UIButton *aMinus = [SRTheme glossyButtonWithTitle:@"A-" top:[SRTheme petrolColor] bottom:[SRTheme petrolDarkColor]];
    aMinus.frame = CGRectMake(72, 54, btnW, 34);
    [aMinus addTarget:self action:@selector(fontSmaller) forControlEvents:UIControlEventTouchUpInside];
    [self.stylePanel addSubview:aMinus];

    self.fontSizeValueLabel = [[UILabel alloc] initWithFrame:CGRectMake(72 + btnW + 4, 54, 56, 34)];
    self.fontSizeValueLabel.text = [NSString stringWithFormat:@"%.0fpt", [SRSettings shared].readerFontSize];
    self.fontSizeValueLabel.textAlignment = NSTextAlignmentCenter;
    self.fontSizeValueLabel.textColor = [SRTheme brassLightColor];
    self.fontSizeValueLabel.backgroundColor = [UIColor clearColor];
    self.fontSizeValueLabel.font = [SRTheme monoFont:13.0f];
    [self.stylePanel addSubview:self.fontSizeValueLabel];

    UIButton *aPlus = [SRTheme glossyButtonWithTitle:@"A+" top:[SRTheme petrolColor] bottom:[SRTheme petrolDarkColor]];
    aPlus.frame = CGRectMake(72 + btnW + 62, 54, btnW, 34);
    [aPlus addTarget:self action:@selector(fontLarger) forControlEvents:UIControlEventTouchUpInside];
    [self.stylePanel addSubview:aPlus];

    // Font family
    UILabel *famLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 102, 60, 30)];
    famLbl.text = @"字体";
    famLbl.textColor = [SRTheme ivoryColor];
    famLbl.backgroundColor = [UIColor clearColor];
    famLbl.font = [SRTheme uiFont:13.0f bold:YES];
    [self.stylePanel addSubview:famLbl];

    UISegmentedControl *famSeg = [[UISegmentedControl alloc] initWithItems:@[@"黑体", @"衬线", @"等宽"]];
    famSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    famSeg.tintColor = [SRTheme petrolColor];
    famSeg.frame = CGRectMake(72, 102, pw - 86, 30);
    famSeg.selectedSegmentIndex = [SRSettings shared].fontFamily;
    [famSeg addTarget:self action:@selector(familyChanged:) forControlEvents:UIControlEventValueChanged];
    [self.stylePanel addSubview:famSeg];

    // PDF crop margin + Novel page-turn style + line spacing + brightness
    CGFloat ph2 = 316.0f;
    self.stylePanel.frame = CGRectMake((self.view.bounds.size.width - pw) * 0.5f, self.view.bounds.size.height - 92 - ph2 - 8, pw, ph2);

    UILabel *lhLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 146, 56, 30)];
    lhLbl.text = @"行距";
    lhLbl.textColor = [SRTheme ivoryColor];
    lhLbl.backgroundColor = [UIColor clearColor];
    lhLbl.font = [SRTheme uiFont:13.0f bold:YES];
    [self.stylePanel addSubview:lhLbl];

    UISegmentedControl *lhSeg = [[UISegmentedControl alloc] initWithItems:@[@"紧凑", @"适中", @"宽松"]];
    lhSeg.segmentedControlStyle = UISegmentedControlStyleBar;
    lhSeg.tintColor = [SRTheme petrolColor];
    lhSeg.frame = CGRectMake(72, 146, pw - 86, 30);
    CGFloat curLh = [SRSettings shared].lineHeight;
    lhSeg.selectedSegmentIndex = (curLh < 1.50f) ? 0 : (curLh > 1.80f ? 2 : 1);
    [lhSeg addTarget:self action:@selector(lineHeightChanged:) forControlEvents:UIControlEventValueChanged];
    [self.stylePanel addSubview:lhSeg];

    UILabel *brLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 190, 56, 28)];
    brLbl.text = @"亮度";
    brLbl.textColor = [SRTheme ivoryColor];
    brLbl.backgroundColor = [UIColor clearColor];
    brLbl.font = [SRTheme uiFont:13.0f bold:YES];
    [self.stylePanel addSubview:brLbl];

    UISlider *brSlider = [[UISlider alloc] initWithFrame:CGRectMake(72, 192, pw - 86, 24)];
    brSlider.minimumValue = 0.08f;
    brSlider.maximumValue = 1.0f;
    brSlider.value = [UIScreen mainScreen].brightness;
    brSlider.minimumTrackTintColor = [SRTheme brassLightColor];
    [brSlider addTarget:self action:@selector(brightnessChanged:) forControlEvents:UIControlEventValueChanged];
    [self.stylePanel addSubview:brSlider];

    UILabel *animLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 232, 86, 30)];
    animLbl.text = @"翻页动画";
    animLbl.textColor = [SRTheme ivoryColor];
    animLbl.backgroundColor = [UIColor clearColor];
    animLbl.font = [SRTheme uiFont:13.0f bold:YES];
    [self.stylePanel addSubview:animLbl];

    self.animStyleBtn = [SRTheme glossyButtonWithTitle:[NSString stringWithFormat:@"%@  ›", [[SRSettings shared] pageTurnStyleName]] top:[SRTheme petrolColor] bottom:[SRTheme petrolDarkColor]];
    self.animStyleBtn.frame = CGRectMake(100, 230, pw - 114, 32);
    [self.animStyleBtn addTarget:self action:@selector(pickAnimStyle) forControlEvents:UIControlEventTouchUpInside];
    [self.stylePanel addSubview:self.animStyleBtn];

    UILabel *cLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 274, 120, 30)];
    cLbl.text = @"PDF 智能切白边";
    cLbl.textColor = [SRTheme ivoryColor];
    cLbl.backgroundColor = [UIColor clearColor];
    cLbl.font = [SRTheme uiFont:13.0f bold:YES];
    [self.stylePanel addSubview:cLbl];

    UISwitch *cropSw = [[UISwitch alloc] initWithFrame:CGRectMake(pw - 92, 274, 79, 27)];
    cropSw.on = [SRSettings shared].pdfCropMargins;
    [cropSw addTarget:self action:@selector(cropChanged:) forControlEvents:UIControlEventValueChanged];
    [self.stylePanel addSubview:cropSw];
}

- (void)lineHeightChanged:(UISegmentedControl *)seg {
    CGFloat vals[] = { 1.40f, 1.65f, 1.95f };
    [SRSettings shared].lineHeight = vals[MAX(0, MIN(2, seg.selectedSegmentIndex))];
    [[SRSettings shared] save];
    if (!self.docView.hidden) [self renderCurrentChunkRestoreY:self.docView.scrollView.contentOffset.y];
}

- (void)brightnessChanged:(UISlider *)slider {
    [UIScreen mainScreen].brightness = slider.value;
}

- (void)pickAnimStyle {
    self.stylePanel.hidden = YES;
    SRPageTurnPickerViewController *picker = [[SRPageTurnPickerViewController alloc] init];
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.animStyleBtn setTitle:[NSString stringWithFormat:@"%@  ›", [[SRSettings shared] pageTurnStyleName]] forState:UIControlStateNormal];
}

- (void)pickTheme:(UIButton *)btn {
    NSInteger idx = btn.tag - 100;
    [SRSettings shared].paperTheme = (SRPaperTheme)idx;
    [[SRSettings shared] save];
    for (NSInteger i = 0; i < (NSInteger)self.themeSwatches.count; i++) {
        UIButton *sw = self.themeSwatches[i];
        sw.layer.borderWidth = (i == idx) ? 2.5f : 1.0f;
        sw.layer.borderColor = (i == idx) ? [SRTheme brassLightColor].CGColor : [SRTheme cardBorderColor].CGColor;
    }
    [self renderCurrentChunkRestoreY:self.docView.hidden ? 0.0f : self.docView.scrollView.contentOffset.y];
}

- (void)fontSmaller {
    SRSettings *s = [SRSettings shared];
    s.readerFontSize = MAX(12.0f, s.readerFontSize - 1.5f);
    [s save];
    self.fontSizeValueLabel.text = [NSString stringWithFormat:@"%.0fpt", s.readerFontSize];
    if (!self.docView.hidden) [self renderCurrentChunkRestoreY:self.docView.scrollView.contentOffset.y];
}

- (void)fontLarger {
    SRSettings *s = [SRSettings shared];
    s.readerFontSize = MIN(32.0f, s.readerFontSize + 1.5f);
    [s save];
    self.fontSizeValueLabel.text = [NSString stringWithFormat:@"%.0fpt", s.readerFontSize];
    if (!self.docView.hidden) [self renderCurrentChunkRestoreY:self.docView.scrollView.contentOffset.y];
}

- (void)familyChanged:(UISegmentedControl *)seg {
    [SRSettings shared].fontFamily = seg.selectedSegmentIndex;
    [[SRSettings shared] save];
    [self renderCurrentChunkRestoreY:self.docView.scrollView.contentOffset.y];
}

- (void)cropChanged:(UISwitch *)sw {
    [SRSettings shared].pdfCropMargins = sw.on;
    [[SRSettings shared] save];
    if ([self.format isEqualToString:@"pdf"]) [self renderCurrentChunkRestoreY:0.0f];
}

#pragma mark - Drawer (TOC / Bookmarks / Search)

- (void)buildDrawer {
    self.drawerOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.drawerOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.drawerOverlay.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.0f];
    self.drawerOverlay.hidden = YES;
    [self.view addSubview:self.drawerOverlay];

    // Tap dimmed backdrop outside drawer to dismiss!
    UITapGestureRecognizer *bgTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDrawerBgTap:)];
    bgTap.cancelsTouchesInView = NO;
    [self.drawerOverlay addGestureRecognizer:bgTap];

    CGFloat dw = MIN(self.view.bounds.size.width * 0.85f, 380.0f);
    self.drawerSheet = [[UIView alloc] initWithFrame:CGRectMake(-dw, 0, dw, self.view.bounds.size.height)];
    self.drawerSheet.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    self.drawerSheet.backgroundColor = [SRTheme ivoryColor];
    [self.drawerOverlay addSubview:self.drawerSheet];

    UIButton *closeBtn = [SRTheme glossyButtonWithTitle:@"关闭" top:[SRTheme petrolColor] bottom:[SRTheme petrolDarkColor]];
    closeBtn.frame = CGRectMake(dw - 74, 8, 64, 30);
    [closeBtn addTarget:self action:@selector(hideDrawer) forControlEvents:UIControlEventTouchUpInside];
    [self.drawerSheet addSubview:closeBtn];

    self.drawerTable = [[UITableView alloc] initWithFrame:CGRectMake(0, 44, dw, self.drawerSheet.bounds.size.height - 44) style:UITableViewStylePlain];
    self.drawerTable.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    self.drawerTable.backgroundColor = [SRTheme ivoryColor];
    self.drawerTable.dataSource = self;
    self.drawerTable.delegate = self;
    [self.drawerSheet addSubview:self.drawerTable];
}

- (void)handleDrawerBgTap:(UITapGestureRecognizer *)tap {
    CGPoint p = [tap locationInView:self.drawerOverlay];
    if (!CGRectContainsPoint(self.drawerSheet.frame, p)) {
        [self hideDrawer];
    }
}

- (void)showDrawer {
    self.drawerOverlay.hidden = NO;
    CGFloat dw = self.drawerSheet.bounds.size.width;
    self.drawerSheet.frame = CGRectMake(-dw, 0, dw, self.view.bounds.size.height);
    [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.drawerOverlay.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.46f];
        self.drawerSheet.frame = CGRectMake(0, 0, dw, self.view.bounds.size.height);
    } completion:nil];
}

- (void)hideDrawer {
    CGFloat dw = self.drawerSheet.bounds.size.width;
    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.drawerOverlay.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.0f];
        self.drawerSheet.frame = CGRectMake(-dw, 0, dw, self.view.bounds.size.height);
    } completion:^(BOOL finished) {
        self.drawerOverlay.hidden = YES;
    }];
}

- (void)bottomAction:(UIButton *)btn {
    if (btn.tag == 3) {
        self.stylePanel.hidden = !self.stylePanel.hidden;
        return;
    }
    self.stylePanel.hidden = YES;
    if (btn.tag == 0) {
        self.drawerKind = 0;
        self.drawerItems = [self.docMeta[@"toc"] isKindOfClass:[NSArray class]] ? self.docMeta[@"toc"] : @[];
        [self.drawerTable reloadData];
        [self showDrawer];
    } else if (btn.tag == 1) {
        self.drawerKind = 1;
        NSString *url = [NSString stringWithFormat:@"/api/bookmarks?id=%@", [SRCoreClient urlEncode:self.bookId]];
        [[SRCoreClient shared] getPath:url completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            self.bookmarks = ok && [json[@"bookmarks"] isKindOfClass:[NSArray class]] ? json[@"bookmarks"] : @[];
            self.drawerItems = self.bookmarks;
            [self.drawerTable reloadData];
            [self showDrawer];
        }];
    } else if (btn.tag == 2) {
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"全文搜索" message:@"输入关键词：" delegate:self cancelButtonTitle:@"取消" otherButtonTitles:@"搜索", nil];
        av.alertViewStyle = UIAlertViewStylePlainTextInput;
        [av show];
    }
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex != 1) return;
    NSString *q = [[alertView textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!q.length) return;
    NSString *url = [NSString stringWithFormat:@"/api/doc/search?id=%@&q=%@", [SRCoreClient urlEncode:self.bookId], [SRCoreClient urlEncode:q]];
    [[SRCoreClient shared] getPath:url completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        self.drawerKind = 2;
        self.drawerItems = ok && [json[@"hits"] isKindOfClass:[NSArray class]] ? json[@"hits"] : @[];
        [self.drawerTable reloadData];
        [self showDrawer];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.drawerItems.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"DrawerCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.contentView.backgroundColor = [SRTheme ivoryColor];
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
    }
    NSDictionary *item = self.drawerItems[indexPath.row];
    cell.textLabel.font = [SRTheme uiFont:14.0f bold:YES];
    cell.textLabel.textColor = [SRTheme inkColor];
    if (self.drawerKind == 0) {
        NSInteger idx = [item[@"chunk_index"] integerValue];
        cell.textLabel.text = item[@"title"] ?: @"";
        cell.detailTextLabel.text = @"";
        cell.textLabel.textColor = (idx == self.chunkIndex) ? [SRTheme crimsonColor] : [SRTheme inkColor];
        cell.accessoryType = (idx == self.chunkIndex) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if (self.drawerKind == 1) {
        cell.textLabel.text = item[@"title"] ?: @"书签";
        cell.detailTextLabel.text = item[@"snippet"] ?: @"";
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        cell.textLabel.text = item[@"title"] ?: @"";
        cell.detailTextLabel.text = item[@"snippet"] ?: @"";
        cell.accessoryType = UITableViewCellAccessoryNone;
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return (self.drawerKind == 1);
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.drawerKind == 1 && editingStyle == UITableViewCellEditingStyleDelete) {
        NSDictionary *item = self.drawerItems[indexPath.row];
        [[SRCoreClient shared] postPath:@"/api/bookmarks/delete" jsonBody:@{ @"id": item[@"id"] ?: @"" } completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            [self reloadBookmarks];
            NSMutableArray *m = [self.drawerItems mutableCopy];
            if (indexPath.row < (NSInteger)m.count) [m removeObjectAtIndex:indexPath.row];
            self.drawerItems = m;
            [tableView reloadData];
        }];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = self.drawerItems[indexPath.row];
    NSInteger idx = [item[@"chunk_index"] integerValue];
    CGFloat offY = [item[@"scroll_offset"] floatValue];
    [self hideDrawer];
    [self loadChunkAtIndex:idx restoreY:offY];
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration {
    [self cancelPageTurnAnimation];
    CGFloat ratio = self.docView.hidden ? 0.0f : [self.docView readingRatio];
    [self renderCurrentChunkRestoreY:0.0f];
    if (!self.docView.hidden && ratio > 0.0f) {
        CGFloat maxOff = MAX(0.0f, self.docView.scrollView.contentSize.height - self.docView.bounds.size.height);
        [self.docView.scrollView setContentOffset:CGPointMake(0, maxOff * ratio) animated:NO];
    }
}

@end

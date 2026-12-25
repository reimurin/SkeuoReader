#import "SRPDFView.h"
#import <CoreGraphics/CoreGraphics.h>

@interface SRPDFPageCanvas : UIView
@property (nonatomic, assign) CGPDFPageRef page;
@property (nonatomic, assign) BOOL cropMargins;
@end

@implementation SRPDFPageCanvas

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextFillRect(ctx, self.bounds);
    if (!self.page) return;

    CGRect box = CGPDFPageGetBoxRect(self.page, kCGPDFMediaBox);
    if (self.cropMargins) {
        CGRect crop = CGPDFPageGetBoxRect(self.page, kCGPDFCropBox);
        if (!CGRectIsEmpty(crop) && crop.size.width < box.size.width * 0.99f) {
            box = crop;
        } else {
            // Subtle symmetric white-margin trim (~7%) for comfortable iPad mini / iPhone reading
            box = CGRectInset(box, box.size.width * 0.06f, box.size.height * 0.05f);
        }
    }
    if (box.size.width <= 1 || box.size.height <= 1) return;

    CGFloat scaleX = self.bounds.size.width / box.size.width;
    CGFloat scaleY = self.bounds.size.height / box.size.height;
    CGFloat scale = MIN(scaleX, scaleY);
    CGFloat drawW = box.size.width * scale;
    CGFloat drawH = box.size.height * scale;
    CGFloat offX = (self.bounds.size.width - drawW) * 0.5f;
    CGFloat offY = (self.bounds.size.height - drawH) * 0.5f;

    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, offX, offY + drawH);
    CGContextScaleCTM(ctx, scale, -scale);
    CGContextTranslateCTM(ctx, -box.origin.x, -box.origin.y);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawPDFPage(ctx, self.page);
    CGContextRestoreGState(ctx);
}

@end

@interface SRPDFView () <UIScrollViewDelegate>
@property (nonatomic, assign) CGPDFDocumentRef pdfDoc;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) SRPDFPageCanvas *canvas;
@property (nonatomic, assign, readwrite) NSInteger pageCount;
@property (nonatomic, assign, readwrite) NSInteger currentPage;
@end

@implementation SRPDFView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.scrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
        self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.scrollView.delegate = self;
        self.scrollView.minimumZoomScale = 1.0f;
        self.scrollView.maximumZoomScale = 4.0f;
        self.scrollView.bouncesZoom = YES;
        self.scrollView.showsHorizontalScrollIndicator = YES;
        self.scrollView.showsVerticalScrollIndicator = YES;
        [self addSubview:self.scrollView];

        self.canvas = [[SRPDFPageCanvas alloc] initWithFrame:self.bounds];
        self.canvas.backgroundColor = [UIColor whiteColor];
        [self.scrollView addSubview:self.canvas];

        UITapGestureRecognizer *dbl = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
        dbl.numberOfTapsRequired = 2;
        [self.scrollView addGestureRecognizer:dbl];
    }
    return self;
}

- (void)dealloc {
    [self closeDocument];
}

- (void)closeDocument {
    if (self.pdfDoc) {
        self.canvas.page = NULL;
        CGPDFDocumentRelease(self.pdfDoc);
        self.pdfDoc = NULL;
    }
}

- (BOOL)openPDFAtPath:(NSString *)path {
    [self closeDocument];
    NSURL *url = [NSURL fileURLWithPath:path];
    self.pdfDoc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)url);
    if (!self.pdfDoc) return NO;
    self.pageCount = (NSInteger)CGPDFDocumentGetNumberOfPages(self.pdfDoc);
    return (self.pageCount > 0);
}

- (void)setCropMargins:(BOOL)cropMargins {
    _cropMargins = cropMargins;
    self.canvas.cropMargins = cropMargins;
    [self relayoutCanvas];
    [self.canvas setNeedsDisplay];
}

- (void)applyBackgroundColor:(UIColor *)bg {
    self.backgroundColor = bg;
    self.scrollView.backgroundColor = bg;
}

- (void)showPage:(NSInteger)index {
    if (!self.pdfDoc || self.pageCount <= 0) return;
    NSInteger clamped = MAX(0, MIN(self.pageCount - 1, index));
    self.currentPage = clamped;
    CGPDFPageRef page = CGPDFDocumentGetPage(self.pdfDoc, (size_t)(clamped + 1));
    self.canvas.page = page;
    self.canvas.cropMargins = self.cropMargins;
    [self.scrollView setZoomScale:1.0f animated:NO];
    [self relayoutCanvas];
    [self.canvas setNeedsDisplay];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.scrollView.zoomScale <= 1.01f) {
        [self relayoutCanvas];
    }
}

- (void)relayoutCanvas {
    if (!self.canvas.page) return;
    CGRect box = CGPDFPageGetBoxRect(self.canvas.page, kCGPDFMediaBox);
    if (self.cropMargins) {
        box = CGRectInset(box, box.size.width * 0.06f, box.size.height * 0.05f);
    }
    CGFloat bw = self.bounds.size.width;
    CGFloat bh = self.bounds.size.height;
    if (bw < 10 || bh < 10 || box.size.width < 1 || box.size.height < 1) return;

    CGFloat scale = MIN((bw - 12.0f) / box.size.width, (bh - 12.0f) / box.size.height);
    CGFloat cw = floorf(box.size.width * scale);
    CGFloat ch = floorf(box.size.height * scale);
    self.canvas.frame = CGRectMake(floorf((bw - cw) * 0.5f), floorf((bh - ch) * 0.5f), cw, ch);
    self.scrollView.contentSize = CGSizeMake(MAX(bw, cw), MAX(bh, ch));
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.canvas;
}

- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    CGFloat offX = MAX((scrollView.bounds.size.width - scrollView.contentSize.width) * 0.5f, 0.0f);
    CGFloat offY = MAX((scrollView.bounds.size.height - scrollView.contentSize.height) * 0.5f, 0.0f);
    self.canvas.center = CGPointMake(scrollView.contentSize.width * 0.5f + offX,
                                     scrollView.contentSize.height * 0.5f + offY);
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)tap {
    if (self.scrollView.zoomScale > 1.2f) {
        [self.scrollView setZoomScale:1.0f animated:YES];
    } else {
        CGPoint p = [tap locationInView:self.canvas];
        CGRect zr = CGRectMake(p.x - 80, p.y - 80, 160, 160);
        [self.scrollView zoomToRect:zr animated:YES];
    }
}

@end

#import "SRBookshelfViewController.h"
#import "SRReaderViewController.h"
#import "../Theme/SRTheme.h"
#import "../Services/SRCoreClient.h"
#import "../Services/SRSettings.h"
#import <QuartzCore/QuartzCore.h>

@interface SRBookshelfViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate, UIActionSheetDelegate, UIAlertViewDelegate>
@property (nonatomic, strong) NSArray *allBooks;
@property (nonatomic, strong) NSArray *books;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIScrollView *gridView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, assign) BOOL gridMode;
@property (nonatomic, assign) NSInteger pendingDeleteIdx;
@end

@implementation SRBookshelfViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"书韵经典";
    self.view.backgroundColor = [SRTheme shelfBgColor];
    self.gridMode = [SRSettings shared].shelfGridMode;

    UIBarButtonItem *refreshBtn = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reloadBooks)];
    self.navigationItem.leftBarButtonItem = refreshBtn;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:(self.gridMode ? @"列表" : @"书架") style:UIBarButtonItemStyleBordered target:self action:@selector(toggleLayout)];

    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 44)];
    self.searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.searchBar.tintColor = [SRTheme petrolColor];
    self.searchBar.placeholder = @"搜索本地书籍或格式（PDF/DOCX/XLSX/PPTX）";
    self.searchBar.delegate = self;
    [self.view addSubview:self.searchBar];

    CGRect body = CGRectMake(0, 44, self.view.bounds.size.width, self.view.bounds.size.height - 44);
    self.gridView = [[UIScrollView alloc] initWithFrame:body];
    self.gridView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.gridView.backgroundColor = [SRTheme shelfBgColor];
    self.gridView.delegate = self;
    [self.view addSubview:self.gridView];

    self.tableView = [[UITableView alloc] initWithFrame:body style:UITableViewStylePlain];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundColor = [SRTheme shelfBgColor];
    self.tableView.separatorColor = [SRTheme cardBorderColor];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectMake(24, 120, self.view.bounds.size.width - 48, 120)];
    self.emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.backgroundColor = [UIColor clearColor];
    self.emptyLabel.textColor = [SRTheme secondaryTextColor];
    self.emptyLabel.font = [SRTheme uiFont:15.0f bold:NO];
    self.emptyLabel.text = @"书架还是空的\n\n支持 PDF · DOCX · XLSX · PPTX · TXT · MD\n前往「传书」通过 Wi-Fi 拖入文件，\n或通过 Safari / 邮件 / Filza 打开文档";
    [self.view addSubview:self.emptyLabel];

    [self applyViewMode];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadBooks];
}

- (void)toggleLayout {
    self.gridMode = !self.gridMode;
    [SRSettings shared].shelfGridMode = self.gridMode;
    [[SRSettings shared] save];
    self.navigationItem.rightBarButtonItem.title = self.gridMode ? @"列表" : @"书架";
    [self applyViewMode];
    [self renderCurrent];
}

- (void)applyViewMode {
    self.gridView.hidden = !self.gridMode;
    self.tableView.hidden = self.gridMode;
}

- (void)reloadBooks {
    [[SRCoreClient shared] getPath:@"/api/books" completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        if (ok && [json[@"books"] isKindOfClass:[NSArray class]]) {
            self.allBooks = json[@"books"];
            [self applyFilter];
        }
    }];
}

- (void)applyFilter {
    NSString *q = [self.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    if (!q.length) {
        self.books = self.allBooks ?: @[];
    } else {
        NSMutableArray *f = [NSMutableArray array];
        for (NSDictionary *b in self.allBooks) {
            NSString *t = [(b[@"title"] ?: @"") lowercaseString];
            NSString *fmt = [(b[@"format"] ?: @"") lowercaseString];
            if ([t rangeOfString:q].location != NSNotFound || [fmt rangeOfString:q].location != NSNotFound) {
                [f addObject:b];
            }
        }
        self.books = f;
    }
    [self renderCurrent];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self applyFilter];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)renderCurrent {
    self.emptyLabel.hidden = (self.books.count > 0);
    if (self.gridMode) {
        [self layoutGrid];
    } else {
        [self.tableView reloadData];
    }
}

- (void)layoutGrid {
    for (UIView *v in self.gridView.subviews) [v removeFromSuperview];
    CGFloat w = self.gridView.bounds.size.width;
    if (w < 100) return;

    BOOL isPad = [SRTheme isPad];
    NSInteger cols = isPad ? (w > 850 ? 5 : 4) : (w > 400 ? 3 : 2);
    CGFloat pad = isPad ? 22.0f : 14.0f;
    CGFloat gap = isPad ? 20.0f : 14.0f;
    CGFloat cardW = floorf((w - pad * 2.0f - gap * (cols - 1)) / cols);
    CGFloat cardH = floorf(cardW * 1.38f);

    for (NSInteger i = 0; i < (NSInteger)self.books.count; i++) {
        NSDictionary *b = self.books[i];
        NSInteger col = i % cols;
        NSInteger row = i / cols;
        CGFloat x = pad + col * (cardW + gap);
        CGFloat y = pad + row * (cardH + gap + 12.0f);

        NSString *fmtRaw = [(b[@"format"] ?: @"txt") lowercaseString];
        UIColor *coverColor = [SRTheme petrolColor];
        if ([fmtRaw isEqualToString:@"pdf"]) coverColor = [UIColor colorWithRed:0.42f green:0.12f blue:0.14f alpha:1.0f];
        else if ([fmtRaw isEqualToString:@"docx"]) coverColor = [UIColor colorWithRed:0.11f green:0.24f blue:0.44f alpha:1.0f];
        else if ([fmtRaw isEqualToString:@"xlsx"] || [fmtRaw isEqualToString:@"csv"]) coverColor = [UIColor colorWithRed:0.11f green:0.32f blue:0.20f alpha:1.0f];
        else if ([fmtRaw isEqualToString:@"pptx"]) coverColor = [UIColor colorWithRed:0.50f green:0.22f blue:0.09f alpha:1.0f];
        else if ([fmtRaw isEqualToString:@"md"]) coverColor = [UIColor colorWithRed:0.26f green:0.18f blue:0.39f alpha:1.0f];

        UIButton *card = [UIButton buttonWithType:UIButtonTypeCustom];
        card.frame = CGRectMake(x, y, cardW, cardH);
        card.tag = i;
        card.backgroundColor = coverColor;
        card.layer.cornerRadius = 6.0f;
        card.layer.borderWidth = 1.0f;
        card.layer.borderColor = [SRTheme petrolDarkColor].CGColor;
        card.clipsToBounds = YES;
        [card addTarget:self action:@selector(openGridBook:) forControlEvents:UIControlEventTouchUpInside];

        // Spine highlight stripe on left edge
        UIView *spine = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 7, cardH)];
        spine.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.12f];
        spine.userInteractionEnabled = NO;
        [card addSubview:spine];

        // Inner ivory label sheet (echoes Reader-Icon!)
        UIView *sheet = [[UIView alloc] initWithFrame:CGRectMake(12, 12, cardW - 22, cardH - 36)];
        sheet.backgroundColor = [SRTheme ivoryColor];
        sheet.layer.cornerRadius = 3.0f;
        sheet.layer.borderWidth = 0.5f;
        sheet.layer.borderColor = [SRTheme cardBorderColor].CGColor;
        sheet.userInteractionEnabled = NO;
        [card addSubview:sheet];

        // Format ribbon badge
        NSString *fmt = [(b[@"format"] ?: @"txt") uppercaseString];
        UILabel *badge = [[UILabel alloc] initWithFrame:CGRectMake(8, 8, 52, 19)];
        badge.text = fmt;
        badge.textAlignment = NSTextAlignmentCenter;
        badge.backgroundColor = [SRTheme colorForFormat:fmt];
        badge.textColor = [UIColor whiteColor];
        badge.font = [SRTheme uiFont:10.5f bold:YES];
        badge.layer.cornerRadius = 3.0f;
        badge.clipsToBounds = YES;
        [sheet addSubview:badge];

        UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(8, 34, sheet.bounds.size.width - 16, sheet.bounds.size.height - 54)];
        titleLbl.text = b[@"title"] ?: @"未命名";
        titleLbl.numberOfLines = 4;
        titleLbl.textColor = [SRTheme inkColor];
        titleLbl.backgroundColor = [UIColor clearColor];
        titleLbl.font = [SRTheme uiFont:13.0f bold:YES];
        [sheet addSubview:titleLbl];

        NSInteger pct = (NSInteger)roundf([b[@"progress"] floatValue] * 100.0f);
        UILabel *metaLbl = [[UILabel alloc] initWithFrame:CGRectMake(8, sheet.bounds.size.height - 20, sheet.bounds.size.width - 16, 16)];
        metaLbl.text = [NSString stringWithFormat:@"%@ · %ld%%", [SRTheme formatBytes:[b[@"size"] unsignedLongLongValue]], (long)pct];
        metaLbl.textColor = [SRTheme secondaryTextColor];
        metaLbl.backgroundColor = [UIColor clearColor];
        metaLbl.font = [SRTheme uiFont:10.0f bold:NO];
        [sheet addSubview:metaLbl];

        // Crimson silk mini bookmark ribbon on bottom-right!
        UIView *ribbon = [[UIView alloc] initWithFrame:CGRectMake(cardW - 22, cardH - 28, 10, 28)];
        ribbon.backgroundColor = [SRTheme crimsonColor];
        ribbon.userInteractionEnabled = NO;
        [card addSubview:ribbon];

        // Progress bar at bottom
        UIView *progBg = [[UIView alloc] initWithFrame:CGRectMake(12, cardH - 14, cardW - 40, 4)];
        progBg.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.22f];
        progBg.userInteractionEnabled = NO;
        [card addSubview:progBg];
        UIView *progFill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, progBg.bounds.size.width * MAX(0.0f, MIN(1.0f, [b[@"progress"] floatValue])), 4)];
        progFill.backgroundColor = [SRTheme brassLightColor];
        [progBg addSubview:progFill];

        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleBookLongPress:)];
        [card addGestureRecognizer:lp];

        // Visible quick-action menu button ("···") so Upload/Export/Delete are discoverable!
        UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        moreBtn.frame = CGRectMake(cardW - 36, 12, 26, 22);
        moreBtn.tag = i;
        [moreBtn setTitle:@"•••" forState:UIControlStateNormal];
        [moreBtn setTitleColor:[SRTheme secondaryTextColor] forState:UIControlStateNormal];
        moreBtn.titleLabel.font = [SRTheme uiFont:10.0f bold:YES];
        moreBtn.backgroundColor = [UIColor clearColor];
        [moreBtn addTarget:self action:@selector(openBookMenuFromButton:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:moreBtn];

        [self.gridView addSubview:card];
    }

    NSInteger rows = (self.books.count + cols - 1) / cols;
    self.gridView.contentSize = CGSizeMake(w, MAX(self.gridView.bounds.size.height, pad * 2 + rows * (cardH + gap + 12.0f)));
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration {
    if (self.gridMode) [self layoutGrid];
}

- (void)openGridBook:(UIButton *)sender {
    [self.searchBar resignFirstResponder];
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.books.count) return;
    NSDictionary *book = self.books[sender.tag];
    SRReaderViewController *vc = [[SRReaderViewController alloc] initWithBook:book];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)openBookMenuFromButton:(UIButton *)sender {
    [self showBookMenuForIndex:sender.tag];
}

- (void)handleBookLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    [self showBookMenuForIndex:gr.view.tag];
}

- (void)showBookMenuForIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)self.books.count) return;
    NSDictionary *b = self.books[idx];
    UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:b[@"title"] ?: @"书籍操作"
                                                    delegate:self
                                           cancelButtonTitle:@"取消"
                                      destructiveButtonTitle:@"删除本地书籍"
otherButtonTitles:@"导出到系统书库（iBooks）", nil];
    as.tag = idx;
    [as showInView:self.view.window];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    if (actionSheet.tag < 0 || actionSheet.tag >= (NSInteger)self.books.count) return;
    NSDictionary *b = self.books[actionSheet.tag];
    NSString *bid = b[@"id"] ?: @"";
    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        self.pendingDeleteIdx = actionSheet.tag;
        UIAlertView *confirm = [[UIAlertView alloc] initWithTitle:@"确认删除"
                                                          message:[NSString stringWithFormat:@"确定要从本地书架删除「%@」吗？\n（不影响云端原文件）", b[@"title"] ?: @""]
                                                         delegate:self
                                                cancelButtonTitle:@"取消"
                                                otherButtonTitles:@"删除", nil];
        [confirm show];
        return;
    }
    NSString *title = [actionSheet buttonTitleAtIndex:buttonIndex];
    if ([title rangeOfString:@"导出到系统书库"].location != NSNotFound) {
        [[SRCoreClient shared] postPath:@"/api/system_books/export" jsonBody:@{ @"id": bid } completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:(ok ? @"导出成功" : @"导出失败")
                                                         message:(ok ? [NSString stringWithFormat:@"已复制到：\n%@", json[@"path"] ?: @""] : (err ?: @"写入失败"))
                                                        delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
        }];
    }
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex != 1) return;
    if (self.pendingDeleteIdx < 0 || self.pendingDeleteIdx >= (NSInteger)self.books.count) return;
    NSDictionary *b = self.books[self.pendingDeleteIdx];
    [[SRCoreClient shared] postPath:@"/api/books/delete" jsonBody:@{ @"id": b[@"id"] ?: @"" } completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        [self reloadBooks];
    }];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [self.searchBar resignFirstResponder];
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.books.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return roundf(62.0f * [SRSettings shared].uiScale);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"BookCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.backgroundColor = [SRTheme ivoryColor];
        cell.contentView.backgroundColor = [UIColor clearColor];
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    NSDictionary *b = self.books[indexPath.row];
    NSString *fmt = [(b[@"format"] ?: @"txt") uppercaseString];
    cell.textLabel.text = [NSString stringWithFormat:@"[%@] %@", fmt, b[@"title"] ?: @""];
    cell.textLabel.font = [SRTheme uiFont:15.0f bold:YES];
    cell.textLabel.textColor = [SRTheme inkColor];
    NSInteger pct = (NSInteger)roundf([b[@"progress"] floatValue] * 100.0f);
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · 进度 %ld%%", [SRTheme formatBytes:[b[@"size"] unsignedLongLongValue]], (long)pct];
    cell.detailTextLabel.font = [SRTheme uiFont:12.0f bold:NO];
    cell.detailTextLabel.textColor = [SRTheme secondaryTextColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.searchBar resignFirstResponder];
    NSDictionary *book = self.books[indexPath.row];
    SRReaderViewController *vc = [[SRReaderViewController alloc] initWithBook:book];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        NSDictionary *b = self.books[indexPath.row];
        [[SRCoreClient shared] postPath:@"/api/books/delete" jsonBody:@{ @"id": b[@"id"] ?: @"" } completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            [self reloadBooks];
        }];
    }
}

@end

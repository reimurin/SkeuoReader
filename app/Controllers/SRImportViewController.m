#import "SRImportViewController.h"
#import "../Theme/SRTheme.h"
#import "../Services/SRCoreClient.h"
#import "../Views/SRQRCodeView.h"
#import <QuartzCore/QuartzCore.h>

@interface SRImportViewController () <UITableViewDataSource, UITableViewDelegate, UIActionSheetDelegate>
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *urlLabel;
@property (nonatomic, strong) UIButton *toggleBtn;
@property (nonatomic, strong) SRQRCodeView *qrView;
@property (nonatomic, assign) BOOL wifiRunning;

@property (nonatomic, strong) UITableView *sysTable;
@property (nonatomic, strong) NSArray *sysItems;
@property (nonatomic, strong) UILabel *sysInfoLabel;
@end

@implementation SRImportViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"传书与系统书库";
    self.view.backgroundColor = [SRTheme shelfBgColor];

    self.scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scrollView];

    CGFloat w = self.view.bounds.size.width;
    CGFloat cardW = MIN(w - 32.0f, 480.0f);
    CGFloat ox = (w - cardW) * 0.5f;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(ox, 16, cardW, 386)];
    card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [SRTheme styleCard:card];
    [self.scrollView addSubview:card];

    UILabel *head = [[UILabel alloc] initWithFrame:CGRectMake(18, 14, cardW - 36, 26)];
    head.text = @"局域网 Wi-Fi 传书";
    head.textAlignment = NSTextAlignmentCenter;
    head.textColor = [SRTheme petrolColor];
    head.backgroundColor = [UIColor clearColor];
    head.font = [SRTheme uiFont:17.5f bold:YES];
    [card addSubview:head];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(18, 44, cardW - 36, 22)];
    self.statusLabel.text = @"切到后台会自动关闭端口以省电";
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.textColor = [SRTheme secondaryTextColor];
    self.statusLabel.backgroundColor = [UIColor clearColor];
    self.statusLabel.font = [SRTheme uiFont:12.5f bold:NO];
    [card addSubview:self.statusLabel];

    self.urlLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 72, cardW - 28, 30)];
    self.urlLabel.text = @"点击下方按钮开启传书服务";
    self.urlLabel.textAlignment = NSTextAlignmentCenter;
    self.urlLabel.textColor = [SRTheme crimsonColor];
    self.urlLabel.backgroundColor = [SRTheme ivoryColor];
    self.urlLabel.font = [SRTheme monoFont:15.0f];
    self.urlLabel.layer.cornerRadius = 5.0f;
    self.urlLabel.layer.borderWidth = 1.0f;
    self.urlLabel.layer.borderColor = [SRTheme cardBorderColor].CGColor;
    [card addSubview:self.urlLabel];

    self.qrView = [[SRQRCodeView alloc] initWithFrame:CGRectMake((cardW - 156) * 0.5f, 114, 156, 156)];
    self.qrView.layer.borderWidth = 1.0f;
    self.qrView.layer.borderColor = [SRTheme cardBorderColor].CGColor;
    self.qrView.hidden = YES;
    [card addSubview:self.qrView];

    self.toggleBtn = [SRTheme glossyButtonWithTitle:@"开启 Wi-Fi 传书" top:[SRTheme petrolColor] bottom:[SRTheme petrolDarkColor]];
    self.toggleBtn.frame = CGRectMake(28, 282, cardW - 56, 40);
    [self.toggleBtn addTarget:self action:@selector(toggleWifi) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:self.toggleBtn];

    UILabel *tip = [[UILabel alloc] initWithFrame:CGRectMake(18, 330, cardW - 36, 46)];
    tip.numberOfLines = 3;
    tip.textAlignment = NSTextAlignmentCenter;
    tip.backgroundColor = [UIColor clearColor];
    tip.textColor = [SRTheme secondaryTextColor];
    tip.font = [SRTheme uiFont:11.5f bold:NO];
    tip.text = @"适合电脑/手机无数据线批量导入 PDF/DOCX/XLSX/PPTX/TXT/MD\n也可在 Safari / 邮件 / Filza 中选择「用书韵经典打开」";
    [card addSubview:tip];

    // System Books (iBooks / Newsstand)联动卡片
    UIView *sysCard = [[UIView alloc] initWithFrame:CGRectMake(ox, 418, cardW, 220)];
    sysCard.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [SRTheme styleCard:sysCard];
    [self.scrollView addSubview:sysCard];

    UILabel *sh = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, cardW - 96, 24)];
    sh.text = @"系统书库 / 报刊杂志联动";
    sh.textColor = [SRTheme petrolColor];
    sh.backgroundColor = [UIColor clearColor];
    sh.font = [SRTheme uiFont:15.5f bold:YES];
    [sysCard addSubview:sh];

    UIButton *scanBtn = [SRTheme glossyButtonWithTitle:@"扫描" top:[SRTheme brassColor] bottom:[UIColor colorWithRed:0.50f green:0.38f blue:0.14f alpha:1.0f]];
    scanBtn.frame = CGRectMake(cardW - 76, 10, 62, 28);
    [scanBtn addTarget:self action:@selector(scanSystemBooks) forControlEvents:UIControlEventTouchUpInside];
    [sysCard addSubview:scanBtn];

    self.sysInfoLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 40, cardW - 32, 34)];
    self.sysInfoLabel.numberOfLines = 2;
    self.sysInfoLabel.textColor = [SRTheme secondaryTextColor];
    self.sysInfoLabel.backgroundColor = [UIColor clearColor];
    self.sysInfoLabel.font = [SRTheme uiFont:11.5f bold:NO];
    self.sysInfoLabel.text = @"扫描 iBooks（/var/mobile/Media/Books）及报刊杂志目录\n支持导入到书韵经典或删除原文件";
    [sysCard addSubview:self.sysInfoLabel];

    self.sysTable = [[UITableView alloc] initWithFrame:CGRectMake(8, 78, cardW - 16, 134) style:UITableViewStylePlain];
    self.sysTable.backgroundColor = [SRTheme ivoryColor];
    self.sysTable.layer.borderWidth = 0.5f;
    self.sysTable.layer.borderColor = [SRTheme cardBorderColor].CGColor;
    self.sysTable.dataSource = self;
    self.sysTable.delegate = self;
    [sysCard addSubview:self.sysTable];

    self.scrollView.contentSize = CGSizeMake(w, 660);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self scanSystemBooks];
}

- (void)toggleWifi {
    if (!self.wifiRunning) {
        [[SRCoreClient shared] postPath:@"/api/wifi/start" jsonBody:@{} completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            if (ok) {
                self.wifiRunning = YES;
                NSInteger port = [json[@"port"] integerValue] ?: 8088;
                NSString *url = [NSString stringWithFormat:@"http://%@:%ld", [SRCoreClient localWiFiIP], (long)port];
                self.statusLabel.text = @"传书已开启（同一 Wi-Fi 下扫码或打开网址）";
                self.urlLabel.text = url;
                [self.toggleBtn setTitle:@"停止 Wi-Fi 传书" forState:UIControlStateNormal];
                NSString *qrApi = [NSString stringWithFormat:@"/api/qr?text=%@", [SRCoreClient urlEncode:url]];
                [[SRCoreClient shared] getPath:qrApi completion:^(BOOL qok, NSDictionary *qjson, NSString *qerr) {
                    if (qok && [qjson[@"qr"][@"rows"] isKindOfClass:[NSArray class]]) {
                        self.qrView.matrixRows = qjson[@"qr"][@"rows"];
                        self.qrView.hidden = NO;
                    }
                }];
            }
        }];
    } else {
        [[SRCoreClient shared] postPath:@"/api/wifi/stop" jsonBody:@{} completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            self.wifiRunning = NO;
            self.statusLabel.text = @"当前状态：已停止";
            self.urlLabel.text = @"点击下方按钮开启传书服务";
            self.qrView.hidden = YES;
            [self.toggleBtn setTitle:@"开启 Wi-Fi 传书" forState:UIControlStateNormal];
        }];
    }
}

- (void)scanSystemBooks {
    [[SRCoreClient shared] getPath:@"/api/system_books" completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        if (ok) {
            self.sysItems = [json[@"items"] isKindOfClass:[NSArray class]] ? json[@"items"] : @[];
            BOOL ib = [json[@"ibooks_exists"] boolValue];
            BOOL ns = [json[@"newsstand_exists"] boolValue];
            self.sysInfoLabel.text = [NSString stringWithFormat:@"iBooks: %@ · 报刊杂志: %@ · 发现 %lu 个可读文件",
                                      ib ? @"可用" : @"未创建", ns ? @"可用" : @"暂无期刊",
                                      (unsigned long)self.sysItems.count];
            [self.sysTable reloadData];
        }
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.sysItems.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"SysCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.backgroundColor = [SRTheme ivoryColor];
        cell.contentView.backgroundColor = [UIColor clearColor];
    }
    NSDictionary *it = self.sysItems[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"[%@] %@", [(it[@"format"] ?: @"") uppercaseString], it[@"name"] ?: @""];
    cell.textLabel.font = [SRTheme uiFont:13.0f bold:YES];
    cell.textLabel.textColor = [SRTheme inkColor];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", it[@"source"] ?: @"", [SRTheme formatBytes:[it[@"size"] unsignedLongLongValue]]];
    cell.detailTextLabel.font = [SRTheme uiFont:11.0f bold:NO];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *it = self.sysItems[indexPath.row];
    UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:it[@"name"] ?: @"系统文件"
                                                    delegate:self
                                           cancelButtonTitle:@"取消"
                                      destructiveButtonTitle:@"删除原文件"
                                           otherButtonTitles:@"导入到书韵经典", nil];
    as.tag = indexPath.row;
    [as showInView:self.view.window];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    if (actionSheet.tag < 0 || actionSheet.tag >= (NSInteger)self.sysItems.count) return;
    NSDictionary *it = self.sysItems[actionSheet.tag];
    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        [[SRCoreClient shared] postPath:@"/api/system_books/delete" jsonBody:@{ @"path": it[@"path"] ?: @"" } completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            [self scanSystemBooks];
        }];
    } else {
        NSDictionary *payload = @{ @"path": it[@"path"] ?: @"", @"name": it[@"name"] ?: @"book", @"source": it[@"source"] ?: @"system" };
        [[SRCoreClient shared] postPath:@"/api/books/import_path" jsonBody:payload completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:(ok ? @"已导入" : @"导入失败")
                                                         message:(ok ? @"已加入书架，可前往书架阅读" : (err ?: @"失败"))
                                                        delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
        }];
    }
}

@end

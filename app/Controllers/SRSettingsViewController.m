#import "SRSettingsViewController.h"
#import "SRPageTurnPickerViewController.h"
#import "../Theme/SRTheme.h"
#import "../Services/SRSettings.h"
#import "../Services/SRCoreClient.h"

@interface SRSettingsViewController () <UITableViewDataSource, UITableViewDelegate, UIActionSheetDelegate, UIAlertViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, assign) NSInteger versionTaps;
@property (nonatomic, assign) BOOL showAdvanced;
@property (nonatomic, assign) NSInteger activeSheet; // 1: scale, 2: paper, 3: fontFamily
@end

@implementation SRSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"设置";
    self.view.backgroundColor = [SRTheme shelfBgColor];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [SRTheme shelfBgColor];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 5;
    if (section == 1) return 1;
    if (section == 2) return 2;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"阅读与界面";
    if (section == 1) return @"存储维护";
    if (section == 2) return @"关于";
    return @"高级选项";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"SetCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:cid];
        // Fix iOS 6 Grouped cell right-side discoloration: style cell itself, keep contentView clear!
        cell.backgroundColor = [SRTheme cardColor];
        cell.contentView.backgroundColor = [UIColor clearColor];
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
    }
    cell.textLabel.font = [SRTheme uiFont:15.0f bold:NO];
    cell.detailTextLabel.font = [SRTheme uiFont:14.0f bold:NO];
    cell.textLabel.textColor = [SRTheme inkColor];
    cell.detailTextLabel.textColor = [SRTheme secondaryTextColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.accessoryView = nil;

    SRSettings *s = [SRSettings shared];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"界面文字缩放";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%", (long)roundf(s.uiScale * 100.0f)];
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"默认纸张主题";
            cell.detailTextLabel.text = [SRTheme paperName:s.paperTheme];
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"默认阅读字体";
            cell.detailTextLabel.text = (s.fontFamily == 1) ? @"衬线" : ((s.fontFamily == 2) ? @"等宽" : @"黑体");
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"小说翻页动画";
            cell.detailTextLabel.text = [s pageTurnStyleName];
        } else {
            cell.textLabel.text = @"PDF 智能切白边";
            cell.detailTextLabel.text = @"";
            cell.accessoryType = UITableViewCellAccessoryNone;
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = s.pdfCropMargins;
            [sw addTarget:self action:@selector(cropSwitchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        }
    } else if (indexPath.section == 1) {
        cell.textLabel.text = @"清理文档解析缓存";
        cell.detailTextLabel.text = @"";
    } else if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"支持格式";
            cell.detailTextLabel.text = @"PDF/DOCX/XLSX/PPTX/TXT/MD";
            cell.accessoryType = UITableViewCellAccessoryNone;
        } else {
            cell.textLabel.text = @"版本";
            cell.detailTextLabel.text = @"0.1.0";
            cell.accessoryType = UITableViewCellAccessoryNone;
        }
    } else {
        cell.textLabel.text = @"高级选项";
        cell.detailTextLabel.text = @"点击修改";
    }
    return cell;
}

- (void)cropSwitchChanged:(UISwitch *)sw {
    [SRSettings shared].pdfCropMargins = sw.on;
    [[SRSettings shared] save];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SRSettings *s = [SRSettings shared];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            self.activeSheet = 1;
            NSInteger cur = (NSInteger)roundf(s.uiScale * 100.0f);
            UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:@"选择界面文字缩放"
                                                            delegate:self
                                                   cancelButtonTitle:@"取消"
                                              destructiveButtonTitle:nil
                                                   otherButtonTitles:
                                 [NSString stringWithFormat:@"90%% 紧凑%@", cur == 90 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"100%% 标准%@", cur == 100 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"115%% 舒适（iPad 推荐）%@", cur == 115 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"125%% 放大%@", cur == 125 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"140%% 超大%@", cur == 140 ? @" ✓" : @""],
                                 nil];
            [as showInView:self.view.window];
        } else if (indexPath.row == 1) {
            self.activeSheet = 2;
            UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:@"选择默认纸张主题"
                                                            delegate:self
                                                   cancelButtonTitle:@"取消"
                                              destructiveButtonTitle:nil
                                                   otherButtonTitles:
                                 [NSString stringWithFormat:@"象牙棉纸%@", s.paperTheme == 0 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"暖羊皮纸%@", s.paperTheme == 1 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"护眼淡青%@", s.paperTheme == 2 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"深夜墨蓝%@", s.paperTheme == 3 ? @" ✓" : @""],
                                 nil];
            [as showInView:self.view.window];
        } else if (indexPath.row == 2) {
            self.activeSheet = 3;
            UIActionSheet *as = [[UIActionSheet alloc] initWithTitle:@"选择默认阅读字体"
                                                            delegate:self
                                                   cancelButtonTitle:@"取消"
                                              destructiveButtonTitle:nil
                                                   otherButtonTitles:
                                 [NSString stringWithFormat:@"黑体（STHeitiSC）%@", s.fontFamily == 0 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"衬线（Georgia）%@", s.fontFamily == 1 ? @" ✓" : @""],
                                 [NSString stringWithFormat:@"等宽（Courier）%@", s.fontFamily == 2 ? @" ✓" : @""],
                                 nil];
            [as showInView:self.view.window];
        } else if (indexPath.row == 3) {
            SRPageTurnPickerViewController *picker = [[SRPageTurnPickerViewController alloc] init];
            [self.navigationController pushViewController:picker animated:YES];
        }
    } else if (indexPath.section == 1) {
        [[SRCoreClient shared] postPath:@"/api/cache/clear" jsonBody:@{} completion:^(BOOL ok, NSDictionary *json, NSString *err) {
            unsigned long long freed = [json[@"freed_bytes"] unsignedLongLongValue];
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"清理完成"
                                                         message:[NSString stringWithFormat:@"已释放 %@", [SRTheme formatBytes:freed]]
                                                        delegate:nil cancelButtonTitle:@"好" otherButtonTitles:nil];
            [av show];
        }];
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    SRSettings *s = [SRSettings shared];
    if (self.activeSheet == 1) {
        CGFloat vals[] = { 0.90f, 1.00f, 1.15f, 1.25f, 1.40f };
        if (buttonIndex >= 0 && buttonIndex < 5) s.uiScale = vals[buttonIndex];
    } else if (self.activeSheet == 2) {
        if (buttonIndex >= 0 && buttonIndex < 4) s.paperTheme = (SRPaperTheme)buttonIndex;
    } else if (self.activeSheet == 3) {
        if (buttonIndex >= 0 && buttonIndex < 3) s.fontFamily = buttonIndex;
    } else if (self.activeSheet == 4) {
        if (buttonIndex >= 0 && buttonIndex < 5) s.pageTurnStyle = buttonIndex;
    }
    [s save];
    [self.tableView reloadData];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex != 1) return;
}

@end

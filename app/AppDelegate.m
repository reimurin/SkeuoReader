#import "AppDelegate.h"
#import "Theme/SRTheme.h"
#import "Services/SRCoreClient.h"
#import "Controllers/SRBookshelfViewController.h"
#import "Controllers/SRImportViewController.h"
#import "Controllers/SRSettingsViewController.h"
#import "Controllers/SRReaderViewController.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [SRTheme applyGlobalAppearance];
    [[SRCoreClient shared] ensureCoreStarted];

    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];

    SRBookshelfViewController *shelfVC = [[SRBookshelfViewController alloc] init];
    UINavigationController *shelfNav = [[UINavigationController alloc] initWithRootViewController:shelfVC];
    shelfNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"书架" image:[UIImage imageNamed:@"tab_shelf.png"] tag:0];

    SRImportViewController *importVC = [[SRImportViewController alloc] init];
    UINavigationController *importNav = [[UINavigationController alloc] initWithRootViewController:importVC];
    importNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"传书" image:[UIImage imageNamed:@"tab_import.png"] tag:1];

    NSMutableArray *tabs = [NSMutableArray arrayWithObjects:shelfNav, importNav, nil];


    SRSettingsViewController *settingsVC = [[SRSettingsViewController alloc] init];
    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"设置" image:[UIImage imageNamed:@"tab_settings.png"] tag:3];
    [tabs addObject:settingsNav];

    self.tabBarController = [[UITabBarController alloc] init];
    self.tabBarController.viewControllers = tabs;
    self.tabBarController.tabBar.tintColor = [SRTheme petrolDarkColor];
    self.tabBarController.tabBar.selectedImageTintColor = [SRTheme brassLightColor];

    self.window.rootViewController = self.tabBarController;
    [self.window makeKeyAndVisible];
    return YES;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url sourceApplication:(NSString *)sourceApplication annotation:(id)annotation {
    if (![url isFileURL]) return NO;
    NSString *path = [url path];
    if (!path.length) return NO;
    NSString *name = [path lastPathComponent];
    NSDictionary *payload = @{ @"path": path, @"name": name ?: @"book.txt", @"source": @"open_in" };
    [[SRCoreClient shared] postPath:@"/api/books/import_path" jsonBody:payload completion:^(BOOL ok, NSDictionary *json, NSString *err) {
        if (ok && [json[@"book"] isKindOfClass:[NSDictionary class]]) {
            NSDictionary *book = json[@"book"];
            self.tabBarController.selectedIndex = 0;
            UINavigationController *nav = (UINavigationController *)self.tabBarController.viewControllers[0];
            [nav popToRootViewControllerAnimated:NO];
            SRReaderViewController *reader = [[SRReaderViewController alloc] initWithBook:book];
            [nav pushViewController:reader animated:YES];
        } else {
            UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"导入失败"
                                                         message:err ?: @"不支持的文件格式"
                                                        delegate:nil
                                               cancelButtonTitle:@"好"
                                               otherButtonTitles:nil];
            [av show];
        }
    }];
    return YES;
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    // Gracefully stop idle Wi-Fi transfer port & trim memory WITHOUT killing the core,
    // so temporary app switching keeps seamless instant resume.
    [[SRCoreClient shared] postPath:@"/api/memory/trim" jsonBody:@{} completion:nil];
}

- (void)applicationDidReceiveMemoryWarning:(UIApplication *)application {
    [[SRCoreClient shared] postPath:@"/api/memory/trim" jsonBody:@{} completion:nil];
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [[SRCoreClient shared] ensureCoreStarted];
    });
}

- (void)applicationWillTerminate:(UIApplication *)application {
    [[SRCoreClient shared] stopCore];
}

@end

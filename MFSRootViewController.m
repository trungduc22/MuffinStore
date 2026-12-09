#import "MFSRootViewController.h"
#import "MFSVersionPickerViewController.h"
#import "MFSVersionService.h"
#import "MFSDownload.h"

@interface MFSRootViewController () <UISearchBarDelegate>
@property (nonatomic, strong) NSArray<MFSInstalledAppInfo *> *installedApps;
@property (nonatomic, strong) NSArray<MFSInstalledAppInfo *> *filteredApps;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UIAlertController *progressAlert;
@end

@implementation MFSRootViewController

- (instancetype)init {
    UITableViewStyle style = UITableViewStyleGrouped;
    if (@available(iOS 13.0, *)) {
        style = UITableViewStyleInsetGrouped;
    }
    return [super initWithStyle:style];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"MuffinStore++";

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                      target:self
                                                      action:@selector(reloadInstalledApps)];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Info"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(showAboutAlert)];

    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 44)];
    self.searchBar.delegate = self;
    self.searchBar.placeholder = @"Tìm app đã cài (tên hoặc bundle ID)...";
    self.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.tableView.tableHeaderView = self.searchBar;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reloadInstalledApps)
                                                 name:UIApplicationWillEnterForegroundNotification
                                               object:nil];
    [self reloadInstalledApps];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reloadInstalledApps {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<MFSInstalledAppInfo *> *apps = [MFSVersionService loadInstalledUserApps];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.installedApps = apps;
            [self applySearchFilter:self.searchBar.text];
        });
    });
}

- (void)applySearchFilter:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!trimmed.length) {
        self.filteredApps = self.installedApps ?: @[];
    } else {
        NSMutableArray<MFSInstalledAppInfo *> *matches = [NSMutableArray array];
        for (MFSInstalledAppInfo *app in self.installedApps) {
            if ([app.name rangeOfString:trimmed options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [app.bundleIdentifier rangeOfString:trimmed options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [matches addObject:app];
            }
        }
        self.filteredApps = matches;
    }
    [self.tableView reloadData];
}

#pragma mark - UISearchBarDelegate

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    (void)searchBar;
    [self applySearchFilter:searchText];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    (void)tableView;
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    if (section == 0) return 2;
    return MAX(1, (NSInteger)self.filteredApps.count);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    if (section == 0) return @"Tải / Hạ cấp từ App Store";
    return [NSString stringWithFormat:@"Ứng dụng đã cài (%lu)", (unsigned long)self.filteredApps.count];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    if (section == 0) {
        return @"Tự động quét 4 nguồn Version ID (Bilin, Iosdump, Agzy, Timbrd). Hỗ trợ nhập tay Version ID (0 = bản mới nhất).";
    }
    return @"iOS 10.0+ Rootful · MuffinStore++ 1.4.0";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        static NSString *ActionCellID = @"MFSActionCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ActionCellID];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:ActionCellID];
        }
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.textColor = self.view.tintColor;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Nhập Link App Store / App ID";
            cell.detailTextLabel.text = @"VD: https://apps.apple.com/app/id310633997 hoặc 310633997";
        } else {
            cell.textLabel.text = @"Dán từ Clipboard & Kéo Version ID";
            NSString *clip = [UIPasteboard generalPasteboard].string;
            cell.detailTextLabel.text = clip.length ? [NSString stringWithFormat:@"Clipboard: %@", clip] : @"Dán nhanh link hoặc App ID vừa sao chép";
        }
        return cell;
    }

    if (self.filteredApps.count == 0) {
        static NSString *EmptyCellID = @"MFSEmptyCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:EmptyCellID];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:EmptyCellID];
        }
        cell.textLabel.text = self.installedApps ? @"Không tìm thấy ứng dụng phù hợp." : @"Đang tải danh sách ứng dụng...";
        cell.textLabel.textColor = [UIColor grayColor];
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    static NSString *AppCellID = @"MFSAppCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:AppCellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:AppCellID];
    }
    MFSInstalledAppInfo *app = self.filteredApps[indexPath.row];
    cell.textLabel.text = app.name;
    NSString *ver = app.shortVersion.length ? [NSString stringWithFormat:@"v%@ · ", app.shortVersion] : @"";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%@", ver, app.bundleIdentifier];
    cell.detailTextLabel.textColor = [UIColor grayColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.searchBar resignFirstResponder];

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            [self promptForLinkOrAppID];
        } else {
            NSString *clip = [UIPasteboard generalPasteboard].string ?: @"";
            long long appId = [MFSVersionService parseAppIDFromInput:clip];
            if (appId > 0) {
                [self presentVersionActionSheetForAppID:appId appTitle:[NSString stringWithFormat:@"App %lld", appId]];
            } else {
                [self showAlert:@"Clipboard không hợp lệ" message:@"Hãy sao chép link apps.apple.com/.../idXXXX hoặc số App ID trước."];
            }
        }
        return;
    }

    if (self.filteredApps.count == 0) return;
    MFSInstalledAppInfo *app = self.filteredApps[indexPath.row];
    if (app.itemID && [app.itemID longLongValue] > 0) {
        [self presentVersionActionSheetForAppID:[app.itemID longLongValue] appTitle:app.name];
        return;
    }

    [self showProgressAlert:@"Đang tra cứu App ID từ itunes.apple.com..."];
    [MFSVersionService lookupAppIDForBundleIdentifier:app.bundleIdentifier completion:^(long long appId, NSString *errorMessage) {
        [self dismissProgressAlertWithCompletion:^{
            if (appId > 0) {
                app.itemID = @(appId);
                [self presentVersionActionSheetForAppID:appId appTitle:app.name];
            } else {
                [self showAlert:@"Không tra cứu được App ID" message:errorMessage ?: @"Ứng dụng không có trên App Store."];
            }
        }];
    }];
}

#pragma mark - Actions

- (void)showAboutAlert {
    NSString *ver = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"1.4.0";
    NSString *msg = [NSString stringWithFormat:
        @"Phiên bản %@ (iOS 10.0+ Rootful)\n"
        @"Fork từ mineek/MuffinStore -> trungduc22/MuffinStore\n\n"
        @"Nguồn Version ID dự phòng:\n"
        @"1. apis.bilin.eu.org\n"
        @"2. iosdump.apdoilaan.work\n"
        @"3. app.agzy.cn\n"
        @"4. api.timbrd.com\n\n"
        @"Lưu ý: Cần đăng nhập sẵn Apple ID trong App Store (hoặc app đã từng Get/tải trước đó).",
        ver];
    [self showAlert:@"MuffinStore++" message:msg];
}

- (void)promptForLinkOrAppID {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Link hoặc App ID"
                                                                   message:@"Nhập link App Store hoặc số Apple ID (VD: 310633997)"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"https://apps.apple.com/app/idXXXXXXXXX";
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tiếp tục" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        NSString *input = alert.textFields.firstObject.text ?: @"";
        long long appId = [MFSVersionService parseAppIDFromInput:input];
        if (appId <= 0) {
            [self showAlert:@"ID không hợp lệ" message:@"Không tách được App ID (chữ số) từ nội dung đã nhập."];
            return;
        }
        [self presentVersionActionSheetForAppID:appId appTitle:[NSString stringWithFormat:@"App %lld", appId]];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)presentVersionActionSheetForAppID:(long long)appId appTitle:(NSString *)appTitle {
    if (![MFSVersionService isNetworkReachable]) {
        [self showAlert:@"Không có mạng" message:@"Vui lòng kiểm tra kết nối Wi-Fi / 4G rồi thử lại."];
        return;
    }

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:appTitle
                                                                   message:[NSString stringWithFormat:@"Apple ID: %lld", appId]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Kéo danh sách Version ID (4 nguồn)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        [self fetchAndShowVersionsForAppID:appId appTitle:appTitle];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Nhập Version ID thủ công" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        [self promptForManualVersionID:appId appTitle:appTitle];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Tải bản mới nhất / tương thích (ID=0)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        [self startDownloadForAppID:appId versionID:0];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)fetchAndShowVersionsForAppID:(long long)appId appTitle:(NSString *)appTitle {
    [self showProgressAlert:@"Đang kéo Version ID từ 4 máy chủ..."];
    [MFSVersionService fetchVersionsForAppID:appId completion:^(MFSVersionFetchResult *result) {
        [self dismissProgressAlertWithCompletion:^{
            if (result.versions.count == 0) {
                NSString *failSummary = result.failedSources.count
                    ? [result.failedSources componentsJoinedByString:@", "]
                    : @"Không có phản hồi";
                UIAlertController *errAlert = [UIAlertController alertControllerWithTitle:@"Không kéo được Version ID"
                                                                                  message:[NSString stringWithFormat:@"Cả 4 nguồn đều không có bản ghi cho ID %lld (%@).\nBạn vẫn có thể nhập Version ID thủ công.", appId, failSummary]
                                                                           preferredStyle:UIAlertControllerStyleAlert];
                [errAlert addAction:[UIAlertAction actionWithTitle:@"Nhập tay Version ID" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                    (void)a;
                    [self promptForManualVersionID:appId appTitle:appTitle];
                }]];
                [errAlert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:errAlert animated:YES completion:nil];
                return;
            }

            MFSVersionPickerViewController *picker =
                [[MFSVersionPickerViewController alloc] initWithAppTitle:appTitle
                                                                versions:result.versions
                                                       respondingSources:result.respondingSources
                                                              completion:^(NSDictionary *selectedVersion) {
                long long verId = [selectedVersion[@"external_identifier"] longLongValue];
                [self startDownloadForAppID:appId versionID:verId];
            }];
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
            nav.modalPresentationStyle = UIModalPresentationFormSheet;
            [self presentViewController:nav animated:YES completion:nil];
        }];
    }];
}

- (void)promptForManualVersionID:(long long)appId appTitle:(NSString *)appTitle {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:appTitle
                                                                   message:[NSString stringWithFormat:@"Nhập External Version ID cho App %lld (0 = bản mới nhất):", appId]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"VD: 840000000";
        tf.keyboardType = UIKeyboardTypeNumberPad;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tải xuống" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        (void)action;
        long long versionId = [alert.textFields.firstObject.text longLongValue];
        [self startDownloadForAppID:appId versionID:versionId];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)startDownloadForAppID:(long long)appId versionID:(long long)versionId {
    [self showProgressAlert:[NSString stringWithFormat:@"Đang gửi yêu cầu tải (ID %lld / ver %lld)...", appId, versionId]];
    MFSSubmitAppStoreDownload(appId, versionId, ^(BOOL started, NSString *errorMessage) {
        [self dismissProgressAlertWithCompletion:^{
            if (started) {
                [self showAlert:@"Đã gửi yêu cầu tải"
                        message:@"Kiểm tra biểu tượng app ngoài Màn hình chính hoặc trong App Store. Nếu không tự tải, hãy mở App Store bấm Get thử 1 lần để làm mới phiên Apple ID."];
            } else {
                [self showAlert:@"Không gửi được yêu cầu" message:errorMessage ?: @"Lỗi StoreKitUI không xác định."];
            }
        }];
    });
}

#pragma mark - Progress & Alert Helpers

- (void)showAlert:(NSString *)title message:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    });
}

- (void)showProgressAlert:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.progressAlert) {
            self.progressAlert.message = message;
            return;
        }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Đang xử lý"
                                                                       message:[message stringByAppendingString:@"\n\n"]
                                                                preferredStyle:UIAlertControllerStyleAlert];
        UIActivityIndicatorViewStyle spinnerStyle;
        if (@available(iOS 13.0, *)) {
            spinnerStyle = UIActivityIndicatorViewStyleMedium;
        } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            spinnerStyle = UIActivityIndicatorViewStyleGray;
#pragma clang diagnostic pop
        }
        UIActivityIndicatorView *indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:spinnerStyle];
        indicator.translatesAutoresizingMaskIntoConstraints = NO;
        [indicator startAnimating];
        [alert.view addSubview:indicator];
        [NSLayoutConstraint activateConstraints:@[
            [indicator.centerXAnchor constraintEqualToAnchor:alert.view.centerXAnchor],
            [indicator.bottomAnchor constraintEqualToAnchor:alert.view.bottomAnchor constant:-16]
        ]];
        self.progressAlert = alert;
        [self presentViewController:alert animated:YES completion:nil];
    });
}

- (void)dismissProgressAlertWithCompletion:(void (^)(void))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.progressAlert) {
            UIAlertController *current = self.progressAlert;
            self.progressAlert = nil;
            [current dismissViewControllerAnimated:YES completion:completion];
        } else if (completion) {
            completion();
        }
    });
}

@end

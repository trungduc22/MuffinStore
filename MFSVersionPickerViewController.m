#import "MFSVersionPickerViewController.h"

@interface MFSVersionPickerViewController () <UISearchBarDelegate>
@property (nonatomic, copy) NSString *appTitle;
@property (nonatomic, strong) NSArray<NSDictionary *> *versions;
@property (nonatomic, strong) NSArray<NSDictionary *> *filteredVersions;
@property (nonatomic, strong) NSArray<NSString *> *respondingSources;
@property (nonatomic, strong) UISearchBar *searchBar;
@end

@implementation MFSVersionPickerViewController

- (instancetype)initWithAppTitle:(NSString *)appTitle
                        versions:(NSArray<NSDictionary *> *)versions
               respondingSources:(NSArray<NSString *> *)respondingSources
                      completion:(MFSVersionPickerCompletion)completion {
    UITableViewStyle style = UITableViewStyleGrouped;
    if (@available(iOS 13.0, *)) {
        style = UITableViewStyleInsetGrouped;
    }
    self = [super initWithStyle:style];
    if (self) {
        _appTitle = [appTitle copy];
        _versions = versions ?: @[];
        _filteredVersions = _versions;
        _respondingSources = respondingSources ?: @[];
        _completionHandler = [completion copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.appTitle.length ? self.appTitle : @"Chọn phiên bản";

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                      target:self
                                                      action:@selector(cancelTapped)];

    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 44)];
    self.searchBar.delegate = self;
    self.searchBar.placeholder = @"Tìm phiên bản, Version ID hoặc ngày...";
    self.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.tableView.tableHeaderView = self.searchBar;
}

- (void)cancelTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - UISearchBarDelegate

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    (void)searchBar;
    NSString *query = [searchText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!query.length) {
        self.filteredVersions = self.versions;
        [self.tableView reloadData];
        return;
    }

    NSMutableArray *results = [NSMutableArray array];
    for (NSDictionary *version in self.versions) {
        NSString *bundleVer = [NSString stringWithFormat:@"%@", version[@"bundle_version"] ?: @""];
        NSString *extId = [NSString stringWithFormat:@"%@", version[@"external_identifier"] ?: @""];
        NSString *createdAt = [NSString stringWithFormat:@"%@", version[@"created_at"] ?: @""];
        NSString *haystack = [NSString stringWithFormat:@"%@ %@ %@", bundleVer, extId, createdAt];
        if ([haystack rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound) {
            [results addObject:version];
        }
    }
    self.filteredVersions = results;
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    (void)tableView;
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    (void)section;
    return self.filteredVersions.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    (void)section;
    NSString *srcText = self.respondingSources.count
        ? [self.respondingSources componentsJoinedByString:@" · "]
        : @"Server";
    if (self.searchBar.text.length > 0) {
        return [NSString stringWithFormat:@"%lu / %lu phiên bản (%@)",
                (unsigned long)self.filteredVersions.count,
                (unsigned long)self.versions.count,
                srcText];
    }
    return [NSString stringWithFormat:@"%lu phiên bản (%@)",
            (unsigned long)self.versions.count,
            srcText];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *CellID = @"MFSVersionCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:CellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:CellID];
    }

    NSDictionary *version = self.filteredVersions[indexPath.row];
    NSString *verText = [NSString stringWithFormat:@"%@", version[@"bundle_version"] ?: @"Unknown"];
    NSString *extId = [NSString stringWithFormat:@"%@", version[@"external_identifier"] ?: @""];
    NSString *date = [version[@"created_at"] length] ? version[@"created_at"] : nil;
    NSArray *sources = version[@"sources"];
    NSString *srcLabel = [sources isKindOfClass:[NSArray class]] && sources.count
        ? [sources componentsJoinedByString:@","]
        : @"";

    cell.textLabel.text = verText;
    if (@available(iOS 13.0, *)) {
        cell.textLabel.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium];
    } else {
        cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    }

    NSMutableString *detail = [NSMutableString stringWithFormat:@"ID: %@", extId];
    if (date.length) [detail appendFormat:@"  ·  %@", date];
    if (srcLabel.length) [detail appendFormat:@"  [%@]", srcLabel];

    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = [UIColor grayColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.searchBar resignFirstResponder];
    NSDictionary *selected = self.filteredVersions[indexPath.row];
    MFSVersionPickerCompletion handler = self.completionHandler;
    [self dismissViewControllerAnimated:YES completion:^{
        if (handler) handler(selected);
    }];
}

@end

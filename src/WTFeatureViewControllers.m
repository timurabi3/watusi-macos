#import "WTFeatureViewControllers.h"
#import "WTManager.h"
#import "WTInterfaceHooks.h"
#import "WTAutomationEngine.h"
#import "../include/Watusi.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <objc/message.h>

#pragma mark - Shared Helpers

static NSDateFormatter *WTShortTimestampFormatter(void) {
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateStyle = NSDateFormatterShortStyle;
        fmt.timeStyle = NSDateFormatterMediumStyle;
    });
    return fmt;
}

static void WTRevealURLInFinder(NSURL *url) {
    if (!url) return;
    Class wsClass = NSClassFromString(@"NSWorkspace");
    if (!wsClass) return;
    id ws = ((id (*)(id, SEL))objc_msgSend)(wsClass, sel_registerName("sharedWorkspace"));
    SEL actSel = sel_registerName("activateFileViewerSelectingURLs:");
    if (ws && [ws respondsToSelector:actSel]) {
        ((void (*)(id, SEL, NSArray *))objc_msgSend)(ws, actSel, @[url]);
        return;
    }
    SEL openSel = sel_registerName("openURL:");
    if (ws && [ws respondsToSelector:openSel]) {
        ((BOOL (*)(id, SEL, NSURL *))objc_msgSend)(ws, openSel, url);
    }
}

static void WTShowAlert(UIViewController *vc, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [vc presentViewController:alert animated:YES completion:nil];
}

static void WTPromptText(UIViewController *vc, NSString *title, NSString *message, NSString *initial, NSString *placeholder, void (^onSave)(NSString *text)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = initial;
        tf.placeholder = placeholder;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        if (onSave) {
            onSave(alert.textFields.firstObject.text ?: @"");
        }
    }]];
    [vc presentViewController:alert animated:YES completion:nil];
}

static UITableViewCell *WTSubtitleCell(NSString *title, NSString *subtitle, UITableViewCellAccessoryType accessory) {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = title;
    cell.detailTextLabel.text = subtitle;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.detailTextLabel.numberOfLines = 2;
    cell.accessoryType = accessory;
    return cell;
}

static UITableViewCell *WTValueCell(NSString *title, NSString *value, UITableViewCellAccessoryType accessory) {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.text = title;
    cell.detailTextLabel.text = value;
    cell.accessoryType = accessory;
    return cell;
}

static void WTAddDoneButtonIfModal(UIViewController *vc) {
    if (vc.navigationController.viewControllers.firstObject == vc &&
        vc.navigationController.presentingViewController) {
        vc.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Done"
                                                                               style:UIBarButtonItemStyleDone
                                                                              target:vc
                                                                              action:@selector(wt_dismissModal)];
    }
}

@implementation UIViewController (WTModalHelper)
- (void)wt_dismissModal {
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

#pragma mark - 1. WTMessageHistoryViewController

@interface WTMessageHistoryViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) UISegmentedControl *kindControl;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, copy) NSArray<NSDictionary *> *filteredEntries;
@end

@implementation WTMessageHistoryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Message History";
    WTAddDoneButtonIfModal(self);

    self.kindControl = [[UISegmentedControl alloc] initWithItems:@[@"All", @"Deleted", @"Edited"]];
    self.kindControl.selectedSegmentIndex = 0;
    [self.kindControl addTarget:self action:@selector(reloadFiltered) forControlEvents:UIControlEventValueChanged];
    self.tableView.tableHeaderView = self.kindControl;
    self.kindControl.frame = CGRectMake(0, 0, self.view.bounds.size.width, 36);

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.navigationItem.searchController = self.searchController;

    UIBarButtonItem *clearBtn = [[UIBarButtonItem alloc] initWithTitle:@"Clear" style:UIBarButtonItemStylePlain target:self action:@selector(clearAll)];
    UIBarButtonItem *exportBtn = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.up"] style:UIBarButtonItemStylePlain target:self action:@selector(exportJSON)];
    self.navigationItem.rightBarButtonItems = @[clearBtn, exportBtn];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadFiltered) name:WTMessageHistoryDidUpdateNotification object:nil];
    [self reloadFiltered];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self reloadFiltered];
}

- (void)reloadFiltered {
    NSArray<NSDictionary *> *all = [[WTManager sharedManager] messageHistoryEntries];
    NSInteger seg = self.kindControl.selectedSegmentIndex;
    NSString *query = [self.searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
    NSMutableArray *out = [NSMutableArray array];

    for (NSDictionary *entry in all) {
        if (self.filterChatJID.length > 0 && ![entry[@"chatJID"] isEqualToString:self.filterChatJID]) continue;
        NSString *kind = entry[@"kind"] ?: @"";
        if (seg == 1 && ![kind isEqualToString:WTMessageHistoryKindDeleted]) continue;
        if (seg == 2 && ![kind isEqualToString:WTMessageHistoryKindEdited]) continue;
        if (query.length > 0) {
            NSString *blob = [NSString stringWithFormat:@"%@ %@ %@", entry[@"sender"] ?: @"", entry[@"chatJID"] ?: @"", entry[@"text"] ?: @""].lowercaseString;
            if (![blob containsString:query]) continue;
        }
        [out addObject:entry];
    }
    self.filteredEntries = [out copy];
    [self.tableView reloadData];
}

- (void)clearAll {
    [[WTManager sharedManager] clearMessageHistory];
    [self reloadFiltered];
}

- (void)exportJSON {
    NSArray *entries = self.filteredEntries ?: @[];
    NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
    NSMutableArray *serializable = [NSMutableArray arrayWithCapacity:entries.count];
    for (NSDictionary *e in entries) {
        [serializable addObject:@{
            @"id": e[@"id"] ?: @"",
            @"kind": e[@"kind"] ?: @"",
            @"chatJID": e[@"chatJID"] ?: @"",
            @"sender": e[@"sender"] ?: @"",
            @"text": e[@"text"] ?: @"",
            @"previousText": e[@"previousText"] ?: @"",
            @"date": [e[@"eventDate"] isKindOfClass:[NSDate class]] ? [iso stringFromDate:e[@"eventDate"]] : @""
        }];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:serializable options:NSJSONWritingPrettyPrinted error:nil];
    NSString *dl = NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES).firstObject;
    if (data && dl.length > 0) {
        NSString *path = [dl stringByAppendingPathComponent:[NSString stringWithFormat:@"Watusi_MessageHistory_%ld.json", (long)[NSDate date].timeIntervalSince1970]];
        [data writeToFile:path atomically:YES];
        WTShowAlert(self, @"Exported JSON", path.lastPathComponent);
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.filteredEntries.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.filteredEntries.count == 0) {
        UITableViewCell *empty = WTSubtitleCell(@"No Recorded History Yet", @"Deleted & edited messages intercepted by Watusi appear here.", UITableViewCellAccessoryNone);
        empty.selectionStyle = UITableViewCellSelectionStyleNone;
        return empty;
    }
    NSDictionary *entry = self.filteredEntries[indexPath.row];
    BOOL isDel = [entry[@"kind"] isEqualToString:WTMessageHistoryKindDeleted];
    NSString *ts = [entry[@"eventDate"] isKindOfClass:[NSDate class]] ? [WTShortTimestampFormatter() stringFromDate:entry[@"eventDate"]] : @"";
    NSString *title = [NSString stringWithFormat:@"[%@] %@ — %@", isDel ? @"Deleted" : @"Edited", entry[@"sender"] ?: @"Unknown", ts];
    UITableViewCell *cell = WTSubtitleCell(title, entry[@"text"] ?: @"", UITableViewCellAccessoryDisclosureIndicator);
    cell.imageView.image = [UIImage systemImageNamed:(isDel ? @"xmark.circle.fill" : @"clock.arrow.circlepath")];
    cell.imageView.tintColor = isDel ? UIColor.systemRedColor : UIColor.systemBlueColor;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.filteredEntries.count == 0) return;
    NSDictionary *entry = self.filteredEntries[indexPath.row];
    NSString *text = entry[@"text"] ?: @"";
    NSMutableString *body = [NSMutableString stringWithFormat:@"Chat: %@\nMessage: %@", entry[@"chatJID"] ?: @"", text];
    NSArray *prevs = entry[@"previousTexts"];
    if ([prevs isKindOfClass:[NSArray class]] && prevs.count > 0) {
        [body appendFormat:@"\n\nVersions:\n• %@", [prevs componentsJoinedByString:@"\n• "]];
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:entry[@"sender"] ?: @"Message Details" message:body preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Copy Text" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        UIPasteboard.generalPasteboard.string = text;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

#pragma mark - 2. WTMediaVaultViewController

@interface WTMediaVaultViewController ()
@property (nonatomic, strong) UISegmentedControl *catControl;
@property (nonatomic, copy) NSArray<NSDictionary *> *items;
@end

@implementation WTMediaVaultViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Media Vault";
    WTAddDoneButtonIfModal(self);

    self.catControl = [[UISegmentedControl alloc] initWithItems:@[@"All", @"Statuses", @"ViewOnce", @"Profiles", @"Saved"]];
    self.catControl.selectedSegmentIndex = 0;
    [self.catControl addTarget:self action:@selector(reloadVault) forControlEvents:UIControlEventValueChanged];
    self.catControl.frame = CGRectMake(0, 0, self.view.bounds.size.width, 36);
    self.tableView.tableHeaderView = self.catControl;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"folder"]
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(openVaultInFinder)];
    [self reloadVault];
}

- (void)openVaultInFinder {
    WTRevealURLInFinder([NSURL fileURLWithPath:[WTManager sharedManager].mediaVaultDirectory isDirectory:YES]);
}

- (void)reloadVault {
    NSArray *cats = @[ @"", @"Statuses", @"ViewOnce", @"ProfilePhotos", @"Saved" ];
    NSString *cat = cats[self.catControl.selectedSegmentIndex];
    self.items = [[WTManager sharedManager] vaultItemsForCategory:(cat.length > 0 ? cat : nil)];
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.items.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.items.count == 0) {
        UITableViewCell *empty = WTSubtitleCell(@"Vault is Empty", @"Saved statuses, view-once media, and profile photos appear here.", UITableViewCellAccessoryNone);
        empty.selectionStyle = UITableViewCellSelectionStyleNone;
        return empty;
    }
    NSDictionary *item = self.items[indexPath.row];
    NSString *sizeStr = [NSByteCountFormatter stringFromByteCount:[item[@"size"] longLongValue] countStyle:NSByteCountFormatterCountStyleFile];
    NSString *ts = [item[@"date"] isKindOfClass:[NSDate class]] ? [WTShortTimestampFormatter() stringFromDate:item[@"date"]] : @"";
    NSString *sub = [NSString stringWithFormat:@"%@ • %@ • %@", item[@"category"], sizeStr, ts];
    UITableViewCell *cell = WTSubtitleCell(item[@"name"] ?: @"Item", sub, UITableViewCellAccessoryDisclosureIndicator);
    UIImage *thumb = [UIImage imageWithContentsOfFile:item[@"path"]];
    cell.imageView.image = thumb ?: [UIImage systemImageNamed:@"doc.fill"];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.items.count == 0) return;
    NSDictionary *item = self.items[indexPath.row];
    NSString *path = item[@"path"];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:item[@"name"] message:item[@"category"] preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Reveal in Finder" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        WTRevealURLInFinder([NSURL fileURLWithPath:path]);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete from Vault" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        [self reloadVault];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

@end

#pragma mark - 3. WTOnlineActivityViewController

@interface WTOnlineActivityViewController ()
@property (nonatomic, copy) NSArray<NSDictionary *> *entries;
@end

@implementation WTOnlineActivityViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Online Activity";
    WTAddDoneButtonIfModal(self);

    UIBarButtonItem *clearBtn = [[UIBarButtonItem alloc] initWithTitle:@"Clear" style:UIBarButtonItemStylePlain target:self action:@selector(clearLogs)];
    UIBarButtonItem *exportBtn = [[UIBarButtonItem alloc] initWithTitle:@"Export CSV" style:UIBarButtonItemStylePlain target:self action:@selector(exportCSV)];
    self.navigationItem.rightBarButtonItems = @[clearBtn, exportBtn];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadLogs) name:WTOnlineActivityDidUpdateNotification object:nil];
    [self reloadLogs];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reloadLogs {
    self.entries = [[WTManager sharedManager] onlineActivityEntries];
    [self.tableView reloadData];
}

- (void)clearLogs {
    [[WTManager sharedManager] clearOnlineActivity];
    [self reloadLogs];
}

- (void)exportCSV {
    NSString *csv = [[WTManager sharedManager] exportOnlineActivityAsCSV];
    NSString *dl = NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES).firstObject;
    if (dl.length > 0) {
        NSString *path = [dl stringByAppendingPathComponent:[NSString stringWithFormat:@"Watusi_OnlineActivity_%ld.csv", (long)[NSDate date].timeIntervalSince1970]];
        [csv writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        WTShowAlert(self, @"Exported CSV", path.lastPathComponent);
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Summary" : @"Activity Timeline";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    return MAX((NSInteger)self.entries.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    WTManager *mgr = [WTManager sharedManager];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            return WTValueCell(@"Currently Online Contacts", [NSString stringWithFormat:@"%lu", (unsigned long)[mgr onlineNowJIDsSnapshot].count], UITableViewCellAccessoryNone);
        }
        NSInteger hourCounts[24] = {0};
        NSCalendar *cal = NSCalendar.currentCalendar;
        for (NSDictionary *e in self.entries) {
            if ([e[@"date"] isKindOfClass:[NSDate class]]) {
                NSInteger h = [cal component:NSCalendarUnitHour fromDate:e[@"date"]];
                if (h >= 0 && h < 24) hourCounts[h]++;
            }
        }
        NSInteger peakHour = 0, peakCount = 0;
        for (NSInteger h = 0; h < 24; h++) {
            if (hourCounts[h] > peakCount) { peakCount = hourCounts[h]; peakHour = h; }
        }
        NSString *peakStr = peakCount > 0 ? [NSString stringWithFormat:@"%02ld:00 (%ld events)", (long)peakHour, (long)peakCount] : @"N/A";
        return WTValueCell(@"Peak Activity Hour", peakStr, UITableViewCellAccessoryNone);
    }

    if (self.entries.count == 0) {
        return WTSubtitleCell(@"No Activity Logged", @"Enable Track Online Activity in Privacy & Stealth.", UITableViewCellAccessoryNone);
    }
    NSDictionary *item = self.entries[indexPath.row];
    NSString *jid = item[@"jid"] ?: @"";
    NSString *name = [mgr spoofedNameForJID:jid] ?: jid;
    NSString *ts = [item[@"date"] isKindOfClass:[NSDate class]] ? [WTShortTimestampFormatter() stringFromDate:item[@"date"]] : @"";
    return WTSubtitleCell([NSString stringWithFormat:@"%@ — %@", name, item[@"event"] ?: @""], ts, UITableViewCellAccessoryNone);
}

@end

#pragma mark - 4. WTAutoReplyViewController

@implementation WTAutoReplyViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Auto Reply";
    WTAddDoneButtonIfModal(self);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Rules" : @"Template Placeholders: {name}, {time}, {date}";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 5 : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    WTManager *mgr = [WTManager sharedManager];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = WTSubtitleCell(@"Enable Auto Reply", @"Reply automatically when incoming messages arrive", UITableViewCellAccessoryNone);
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = mgr.autoReplyEnabled;
            [sw addTarget:self action:@selector(toggleAutoReply:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            return cell;
        }
        if (indexPath.row == 1) {
            UITableViewCell *cell = WTSubtitleCell(@"Reply in Group Chats", @"Allow auto-reply inside @g.us groups", UITableViewCellAccessoryNone);
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = mgr.autoReplyGroups;
            [sw addTarget:self action:@selector(toggleGroups:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            return cell;
        }
        if (indexPath.row == 2) {
            return WTSubtitleCell(@"Reply Message", mgr.autoReplyText.length > 0 ? mgr.autoReplyText : @"Tap to set auto-reply message…", UITableViewCellAccessoryDisclosureIndicator);
        }
        if (indexPath.row == 3) {
            return WTSubtitleCell(@"Keyword Filter (Optional)", mgr.autoReplyMatchKeyword.length > 0 ? mgr.autoReplyMatchKeyword : @"Match all incoming messages", UITableViewCellAccessoryDisclosureIndicator);
        }
        return WTValueCell(@"Per-Chat Cooldown", [NSString stringWithFormat:@"%d sec", (int)mgr.autoReplyCooldownSeconds], UITableViewCellAccessoryDisclosureIndicator);
    }
    return WTValueCell(@"Excluded Chats", [NSString stringWithFormat:@"%lu JID(s)", (unsigned long)mgr.autoReplyExcludedJIDs.count], UITableViewCellAccessoryDisclosureIndicator);
}

- (void)toggleAutoReply:(UISwitch *)sw {
    WTManager *mgr = [WTManager sharedManager];
    mgr.autoReplyEnabled = sw.on;
    [mgr saveSettings];
}

- (void)toggleGroups:(UISwitch *)sw {
    WTManager *mgr = [WTManager sharedManager];
    mgr.autoReplyGroups = sw.on;
    [mgr saveSettings];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    WTManager *mgr = [WTManager sharedManager];
    if (indexPath.section == 0) {
        if (indexPath.row == 2) {
            WTPromptText(self, @"Auto Reply Text", @"Use {name}, {time}, {date} placeholders.", mgr.autoReplyText, @"I'm away right now, {name}!", ^(NSString *txt) {
                mgr.autoReplyText = txt;
                [mgr saveSettings];
                [self.tableView reloadData];
            });
        } else if (indexPath.row == 3) {
            WTPromptText(self, @"Keyword Filter", @"Leave blank to reply to all messages.", mgr.autoReplyMatchKeyword, @"urgent", ^(NSString *txt) {
                mgr.autoReplyMatchKeyword = txt;
                [mgr saveSettings];
                [self.tableView reloadData];
            });
        } else if (indexPath.row == 4) {
            UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Cooldown Per Chat" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
            for (NSNumber *sec in @[@0, @60, @300, @1800, @3600]) {
                [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ seconds", sec] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                    mgr.autoReplyCooldownSeconds = sec.doubleValue;
                    [mgr saveSettings];
                    [self.tableView reloadData];
                }]];
            }
            [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
            sheet.popoverPresentationController.sourceView = self.view;
            [self presentViewController:sheet animated:YES completion:nil];
        }
    } else {
        WTPromptText(self, @"Exclude Chat JID", @"Enter JID (e.g. 49170...@s.whatsapp.net) to toggle exclusion.", @"", @"491701234567@s.whatsapp.net", ^(NSString *txt) {
            NSString *trimmed = [txt stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (trimmed.length > 0) {
                if ([mgr.autoReplyExcludedJIDs containsObject:trimmed]) {
                    [mgr.autoReplyExcludedJIDs removeObject:trimmed];
                } else {
                    [mgr.autoReplyExcludedJIDs addObject:trimmed];
                }
                [mgr saveSettings];
                [self.tableView reloadData];
            }
        });
    }
}

@end

#pragma mark - 5. WTSchedulerViewController

@implementation WTSchedulerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Message Scheduler";
    WTAddDoneButtonIfModal(self);

    UIBarButtonItem *addBtn = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(promptNewJob)];
    UIBarButtonItem *runBtn = [[UIBarButtonItem alloc] initWithTitle:@"Run Due" style:UIBarButtonItemStylePlain target:self action:@selector(runDueNow)];
    self.navigationItem.rightBarButtonItems = @[addBtn, runBtn];
}

- (void)runDueNow {
    [[WTAutomationEngine sharedEngine] processDueScheduledMessages];
    [self.tableView reloadData];
}

- (void)promptNewJob {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Schedule Message"
                                                                   message:@"Enter recipient JID or phone number, message text, delay in minutes (e.g. 5, 60), and optional repeat (none/daily/weekly)."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Recipient JID or phone (+49170...)";
        tf.text = self.prefillChatJID ?: @"";
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Message text";
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Delay minutes (e.g. 10)";
        tf.text = @"10";
        tf.keyboardType = UIKeyboardTypeNumberPad;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Repeat: none, daily, weekly";
        tf.text = @"none";
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Schedule" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *jid = [alert.textFields[0].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *text = alert.textFields[1].text ?: @"";
        double mins = [alert.textFields[2].text doubleValue];
        NSString *repeat = alert.textFields[3].text.lowercaseString ?: @"none";
        if (jid.length == 0 || text.length == 0) return;
        NSDate *fire = [NSDate dateWithTimeIntervalSinceNow:MAX(1.0, mins * 60.0)];
        [[WTManager sharedManager] addScheduledMessageToChatJID:jid
                                                       chatName:self.prefillChatName ?: jid
                                                           text:text
                                                       fireDate:fire
                                                 repeatInterval:repeat];
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)[WTManager sharedManager].scheduledMessages.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSDictionary *> *jobs = [WTManager sharedManager].scheduledMessages;
    if (jobs.count == 0) {
        UITableViewCell *empty = WTSubtitleCell(@"No Scheduled Messages", @"Tap + to schedule a future or recurring message.", UITableViewCellAccessoryNone);
        empty.selectionStyle = UITableViewCellSelectionStyleNone;
        return empty;
    }
    NSDictionary *job = jobs[indexPath.row];
    NSString *ts = [job[@"fireDate"] isKindOfClass:[NSDate class]] ? [WTShortTimestampFormatter() stringFromDate:job[@"fireDate"]] : @"";
    NSString *title = [NSString stringWithFormat:@"[%@] %@ (%@)", job[@"status"] ?: @"Pending", job[@"chatName"] ?: job[@"chatJID"], job[@"repeatInterval"] ?: @"none"];
    NSString *sub = [NSString stringWithFormat:@"%@ — %@", ts, job[@"text"] ?: @""];
    return WTSubtitleCell(title, sub, UITableViewCellAccessoryNone);
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSDictionary *> *jobs = [WTManager sharedManager].scheduledMessages;
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.row < (NSInteger)jobs.count) {
        [[WTManager sharedManager] removeScheduledMessageWithID:jobs[indexPath.row][@"id"]];
        [self.tableView reloadData];
    }
}

@end

#pragma mark - 6. WTNotificationHistoryViewController

@interface WTNotificationHistoryViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, copy) NSArray<NSDictionary *> *filtered;
@end

@implementation WTNotificationHistoryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Notification History";
    WTAddDoneButtonIfModal(self);

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.navigationItem.searchController = self.searchController;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Clear" style:UIBarButtonItemStylePlain target:self action:@selector(clearNotifs)];
    [self reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController { [self reloadData]; }

- (void)clearNotifs {
    [[WTManager sharedManager] clearNotificationHistory];
    [self reloadData];
}

- (void)reloadData {
    NSArray<NSDictionary *> *all = [[WTManager sharedManager] notificationHistoryEntries];
    NSString *q = [self.searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
    if (q.length == 0) {
        self.filtered = all;
    } else {
        NSMutableArray *out = [NSMutableArray array];
        for (NSDictionary *n in all) {
            NSString *blob = [NSString stringWithFormat:@"%@ %@ %@", n[@"sender"] ?: @"", n[@"chatJID"] ?: @"", n[@"preview"] ?: @""].lowercaseString;
            if ([blob containsString:q]) [out addObject:n];
        }
        self.filtered = [out copy];
    }
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.filtered.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.filtered.count == 0) {
        return WTSubtitleCell(@"No Notifications Logged", @"Incoming alerts recorded by Watusi appear here.", UITableViewCellAccessoryNone);
    }
    NSDictionary *item = self.filtered[indexPath.row];
    NSString *ts = [item[@"date"] isKindOfClass:[NSDate class]] ? [WTShortTimestampFormatter() stringFromDate:item[@"date"]] : @"";
    return WTSubtitleCell([NSString stringWithFormat:@"%@ — %@", item[@"sender"] ?: @"WhatsApp", ts], item[@"preview"] ?: @"", UITableViewCellAccessoryNone);
}

@end

#pragma mark - 7. WTStorageManagerViewController

@interface WTStorageManagerViewController ()
@property (nonatomic, copy) NSArray<NSDictionary *> *folders;
@property (nonatomic, copy) NSArray<NSDictionary *> *largestFiles;
@end

@implementation WTStorageManagerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Storage Manager";
    WTAddDoneButtonIfModal(self);
    [self scanStorage];
}

- (unsigned long long)directorySize:(NSString *)dir collectFiles:(NSMutableArray<NSDictionary *> *)files {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDirectoryEnumerator *en = [fm enumeratorAtPath:dir];
    unsigned long long total = 0;
    NSString *rel = nil;
    while ((rel = [en nextObject])) {
        NSString *full = [dir stringByAppendingPathComponent:rel];
        NSDictionary *attrs = [fm attributesOfItemAtPath:full error:nil];
        if ([attrs.fileType isEqualToString:NSFileTypeRegular]) {
            unsigned long long sz = [attrs[NSFileSize] unsignedLongLongValue];
            total += sz;
            if (files) {
                [files addObject:@{ @"name": rel.lastPathComponent, @"path": full, @"size": @(sz) }];
            }
        }
    }
    return total;
}

- (void)scanStorage {
    WTManager *mgr = [WTManager sharedManager];
    NSString *appSupport = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
    NSString *watusiData = [appSupport stringByAppendingPathComponent:@"WhatsAppWatusi"];
    NSString *cachesDir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();

    NSMutableArray<NSDictionary *> *allFiles = [NSMutableArray array];
    unsigned long long vaultSz = [self directorySize:mgr.mediaVaultDirectory collectFiles:allFiles];
    unsigned long long waDataSz = [self directorySize:watusiData collectFiles:allFiles];
    unsigned long long cacheSz = [self directorySize:cachesDir collectFiles:nil];

    [allFiles sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"size"] compare:a[@"size"]];
    }];
    self.largestFiles = [allFiles subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)15, allFiles.count))];
    self.folders = @[
        @{ @"name": @"Media Vault", @"path": mgr.mediaVaultDirectory, @"size": @(vaultSz) },
        @{ @"name": @"WhatsApp Watusi Container", @"path": watusiData, @"size": @(waDataSz) },
        @{ @"name": @"App Caches (Safe to Clear)", @"path": cachesDir, @"size": @(cacheSz) },
    ];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Folders";
    if (section == 1) return @"Maintenance";
    return @"Largest Files";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return self.folders.count;
    if (section == 1) return 1;
    return MAX((NSInteger)self.largestFiles.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        NSDictionary *f = self.folders[indexPath.row];
        NSString *sz = [NSByteCountFormatter stringFromByteCount:[f[@"size"] longLongValue] countStyle:NSByteCountFormatterCountStyleFile];
        return WTValueCell(f[@"name"], sz, UITableViewCellAccessoryDisclosureIndicator);
    }
    if (indexPath.section == 1) {
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        c.textLabel.text = @"Clear App Caches Now";
        c.textLabel.textColor = UIColor.systemRedColor;
        return c;
    }
    if (self.largestFiles.count == 0) {
        return WTSubtitleCell(@"No Large Files Found", @"", UITableViewCellAccessoryNone);
    }
    NSDictionary *file = self.largestFiles[indexPath.row];
    NSString *sz = [NSByteCountFormatter stringFromByteCount:[file[@"size"] longLongValue] countStyle:NSByteCountFormatterCountStyleFile];
    return WTValueCell(file[@"name"], sz, UITableViewCellAccessoryNone);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        WTRevealURLInFinder([NSURL fileURLWithPath:self.folders[indexPath.row][@"path"] isDirectory:YES]);
    } else if (indexPath.section == 1) {
        NSString *cachesDir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *item in ([fm contentsOfDirectoryAtPath:cachesDir error:nil] ?: @[])) {
            [fm removeItemAtPath:[cachesDir stringByAppendingPathComponent:item] error:nil];
        }
        [self scanStorage];
        WTShowAlert(self, @"Caches Cleared", @"Temporary caches were removed safely.");
    }
}

@end

#pragma mark - 8. WTHiddenChatsViewController

@interface WTHiddenChatsViewController ()
@property (nonatomic, strong) UISegmentedControl *modeControl;
@end

@implementation WTHiddenChatsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Privacy Lists & Hidden Chats";
    WTAddDoneButtonIfModal(self);

    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"Hidden", @"Locked", @"Blocked Calls", @"Spoofed"]];
    self.modeControl.selectedSegmentIndex = 0;
    [self.modeControl addTarget:self.tableView action:@selector(reloadData) forControlEvents:UIControlEventValueChanged];
    self.modeControl.frame = CGRectMake(0, 0, self.view.bounds.size.width, 36);
    self.tableView.tableHeaderView = self.modeControl;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addItem)];
}

- (NSArray<NSString *> *)currentKeys {
    WTManager *mgr = [WTManager sharedManager];
    switch (self.modeControl.selectedSegmentIndex) {
        case 0: return [mgr.hiddenChatJIDs.allObjects sortedArrayUsingSelector:@selector(compare:)];
        case 1: return [mgr.lockedChatJIDs.allObjects sortedArrayUsingSelector:@selector(compare:)];
        case 2: return [mgr.blockedCallJIDs.allObjects sortedArrayUsingSelector:@selector(compare:)];
        default: return [mgr.spoofedContactNames.allKeys sortedArrayUsingSelector:@selector(compare:)];
    }
}

- (void)addItem {
    WTManager *mgr = [WTManager sharedManager];
    NSInteger mode = self.modeControl.selectedSegmentIndex;
    if (mode == 3) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Spoof Contact Name" message:@"Enter JID and replacement local display name." preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"491701234567@s.whatsapp.net"; }];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"Spoofed display name"; }];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [mgr setSpoofedName:alert.textFields[1].text forJID:alert.textFields[0].text ?: @""];
            [self.tableView reloadData];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    WTPromptText(self, @"Add Chat JID", @"Enter JID (e.g. 491701234567@s.whatsapp.net).", @"", @"491701234567@s.whatsapp.net", ^(NSString *txt) {
        NSString *jid = [txt stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (jid.length == 0) return;
        if (mode == 0) [mgr setChatHidden:YES forJID:jid];
        else if (mode == 1) [mgr setChatLocked:YES forJID:jid];
        else if (mode == 2) [mgr setCallBlocked:YES forJID:jid];
        [self.tableView reloadData];
    });
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)[self currentKeys].count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSString *> *keys = [self currentKeys];
    if (keys.count == 0) {
        return WTSubtitleCell(@"No Entries Yet", @"Tap + to add a JID, or use Quick Controls from any chat.", UITableViewCellAccessoryNone);
    }
    NSString *key = keys[indexPath.row];
    if (self.modeControl.selectedSegmentIndex == 3) {
        return WTValueCell(key, [[WTManager sharedManager] spoofedNameForJID:key] ?: @"", UITableViewCellAccessoryNone);
    }
    return WTSubtitleCell(key, @"Swipe to remove", UITableViewCellAccessoryNone);
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSString *> *keys = [self currentKeys];
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.row < (NSInteger)keys.count) {
        NSString *key = keys[indexPath.row];
        WTManager *mgr = [WTManager sharedManager];
        switch (self.modeControl.selectedSegmentIndex) {
            case 0: [mgr setChatHidden:NO forJID:key]; break;
            case 1: [mgr setChatLocked:NO forJID:key]; break;
            case 2: [mgr setCallBlocked:NO forJID:key]; break;
            case 3: [mgr setSpoofedName:nil forJID:key]; break;
        }
        [self.tableView reloadData];
    }
}

@end

#pragma mark - 9. WTThemePickerViewController

@implementation WTThemePickerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Themes & Bubbles";
    WTAddDoneButtonIfModal(self);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Theme Library (Live Apply)" : @"Bubble Corner Radius";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? [WTInterfaceHooks availableThemes].count : 5;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    WTManager *mgr = [WTManager sharedManager];
    if (indexPath.section == 0) {
        NSDictionary *theme = [WTInterfaceHooks availableThemes][indexPath.row];
        BOOL selected = [mgr.activeThemeID isEqualToString:theme[@"id"]];
        UITableViewCell *cell = WTSubtitleCell(theme[@"name"], theme[@"subtitle"], selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone);
        UIColor *swatchColor = [theme[@"tint"] isKindOfClass:[UIColor class]] ? theme[@"tint"] : UIColor.systemTealColor;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(20, 20), NO, 0);
        [swatchColor setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 20, 20)] fill];
        cell.imageView.image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return cell;
    }

    NSArray<NSNumber *> *radii = @[@(-1.0), @(4.0), @(8.0), @(14.0), @(22.0)];
    NSArray<NSString *> *labels = @[@"Stock Default", @"Sharp (4 pt)", @"Crisp (8 pt)", @"Rounded (14 pt)", @"Pill (22 pt)"];
    double target = radii[indexPath.row].doubleValue;
    BOOL match = (target < 0 && mgr.bubbleCornerRadius < 0) || (target >= 0 && fabs(mgr.bubbleCornerRadius - target) < 0.5);
    return WTValueCell(labels[indexPath.row], @"", match ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    WTManager *mgr = [WTManager sharedManager];
    if (indexPath.section == 0) {
        NSDictionary *theme = [WTInterfaceHooks availableThemes][indexPath.row];
        mgr.activeThemeID = theme[@"id"];
    } else {
        NSArray<NSNumber *> *radii = @[@(-1.0), @(4.0), @(8.0), @(14.0), @(22.0)];
        mgr.bubbleCornerRadius = radii[indexPath.row].doubleValue;
    }
    [mgr saveSettings];
    [WTInterfaceHooks applyActiveThemeImmediately];
    [self.tableView reloadData];
}

@end

#pragma mark - 10. WTQuickControlsViewController

@interface WTQuickControlsViewController ()
@property (nonatomic, copy) NSString *chatJID;
@property (nonatomic, copy, nullable) NSString *displayName;
@end

@implementation WTQuickControlsViewController

- (instancetype)initWithChatJID:(NSString *)chatJID displayName:(nullable NSString *)displayName {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _chatJID = [chatJID copy];
        _displayName = [displayName copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.displayName.length > 0 ? self.displayName : @"Quick Controls";
    WTAddDoneButtonIfModal(self);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return [NSString stringWithFormat:@"Per-Chat Overrides (%@)", self.chatJID ?: @""];
    if (section == 1) return @"Protection & Identity";
    return @"Chat Data";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    if (section == 1) return 4;
    return 2;
}

- (UITableViewCell *)switchRow:(NSString *)title subtitle:(NSString *)sub on:(BOOL)on action:(SEL)action {
    UITableViewCell *cell = WTSubtitleCell(title, sub, UITableViewCellAccessoryNone);
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = on;
    [sw addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    WTManager *mgr = [WTManager sharedManager];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            NSString *val = @"Global Default";
            if ([mgr.alwaysReadReceiptJIDs containsObject:self.chatJID]) val = @"Always Send";
            else if ([mgr.neverReadReceiptJIDs containsObject:self.chatJID]) val = @"Never Send";
            return WTValueCell(@"Read Receipts Override", val, UITableViewCellAccessoryDisclosureIndicator);
        }
        NSString *sVal = @"Global Default";
        if ([mgr.alwaysSendStatusSeenJIDs containsObject:self.chatJID]) sVal = @"Always Send Seen";
        else if ([mgr.neverSendStatusSeenJIDs containsObject:self.chatJID]) sVal = @"Never Send Seen";
        return WTValueCell(@"Status Seen Override", sVal, UITableViewCellAccessoryDisclosureIndicator);
    }
    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            return [self switchRow:@"Lock Chat with Touch ID" subtitle:@"Require Touch ID when opening this chat" on:[mgr.lockedChatJIDs containsObject:self.chatJID] action:@selector(toggleLock:)];
        }
        if (indexPath.row == 1) {
            return [self switchRow:@"Hide Chat" subtitle:@"Hide from chat list and suppress alerts" on:[mgr.hiddenChatJIDs containsObject:self.chatJID] action:@selector(toggleHide:)];
        }
        if (indexPath.row == 2) {
            return [self switchRow:@"Block Incoming Calls" subtitle:@"Block calls from this JID" on:[mgr.blockedCallJIDs containsObject:self.chatJID] action:@selector(toggleCallBlock:)];
        }
        return WTValueCell(@"Spoof Contact Name", [mgr spoofedNameForJID:self.chatJID] ?: @"None", UITableViewCellAccessoryDisclosureIndicator);
    }
    if (indexPath.row == 0) {
        return WTSubtitleCell(@"Chat Message History", @"View deleted & edited messages in this chat", UITableViewCellAccessoryDisclosureIndicator);
    }
    return WTSubtitleCell(@"Schedule Message to Chat", @"Queue a timed or recurring message", UITableViewCellAccessoryDisclosureIndicator);
}

- (void)toggleLock:(UISwitch *)sw { [[WTManager sharedManager] setChatLocked:sw.on forJID:self.chatJID]; }
- (void)toggleHide:(UISwitch *)sw { [[WTManager sharedManager] setChatHidden:sw.on forJID:self.chatJID]; }
- (void)toggleCallBlock:(UISwitch *)sw { [[WTManager sharedManager] setCallBlocked:sw.on forJID:self.chatJID]; }

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    WTManager *mgr = [WTManager sharedManager];
    if (indexPath.section == 0 && indexPath.row == 0) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Read Receipts for Chat" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Global Default" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [mgr setAlwaysReadReceipts:NO forJID:self.chatJID];
            [mgr setNeverReadReceipts:NO forJID:self.chatJID];
            [self.tableView reloadData];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Always Send" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [mgr setAlwaysReadReceipts:YES forJID:self.chatJID];
            [self.tableView reloadData];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Never Send" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [mgr setNeverReadReceipts:YES forJID:self.chatJID];
            [self.tableView reloadData];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        sheet.popoverPresentationController.sourceView = self.view;
        [self presentViewController:sheet animated:YES completion:nil];
    } else if (indexPath.section == 0 && indexPath.row == 1) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Status Seen for Contact" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Global Default" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [mgr setAlwaysSendStatusSeen:NO forJID:self.chatJID];
            [mgr setNeverSendStatusSeen:NO forJID:self.chatJID];
            [self.tableView reloadData];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Always Send Seen" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [mgr setAlwaysSendStatusSeen:YES forJID:self.chatJID];
            [self.tableView reloadData];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Never Send Seen" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [mgr setNeverSendStatusSeen:YES forJID:self.chatJID];
            [self.tableView reloadData];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        sheet.popoverPresentationController.sourceView = self.view;
        [self presentViewController:sheet animated:YES completion:nil];
    } else if (indexPath.section == 1 && indexPath.row == 3) {
        WTPromptText(self, @"Spoof Name", @"Leave blank to clear spoofed name.", [mgr spoofedNameForJID:self.chatJID] ?: @"", @"Alias", ^(NSString *txt) {
            [mgr setSpoofedName:txt forJID:self.chatJID];
            [self.tableView reloadData];
        });
    } else if (indexPath.section == 2 && indexPath.row == 0) {
        WTMessageHistoryViewController *hist = [[WTMessageHistoryViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        hist.filterChatJID = self.chatJID;
        [self.navigationController pushViewController:hist animated:YES];
    } else if (indexPath.section == 2 && indexPath.row == 1) {
        WTSchedulerViewController *sched = [[WTSchedulerViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        sched.prefillChatJID = self.chatJID;
        sched.prefillChatName = self.displayName;
        [self.navigationController pushViewController:sched animated:YES];
    }
}

@end

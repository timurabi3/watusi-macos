#import <UIKit/UIKit.h>

@interface WATableRow : NSObject
@property (nonatomic, strong, readonly) UITableViewCell *cell;
@property (nonatomic) UITableViewCellSelectionStyle selectionStyle;
- (instancetype)initWithCell:(UITableViewCell *)cell;
@end

@implementation WATableRow
- (instancetype)initWithCell:(UITableViewCell *)cell {
    self = [super init];
    if (self) {
        _cell = cell;
    }
    return self;
}
@end

@interface WATableSection : NSObject
@property (nonatomic, strong) NSMutableArray<WATableRow *> *rows;
- (void)addRow:(WATableRow *)row;
@end

@implementation WATableSection
- (instancetype)init {
    self = [super init];
    if (self) {
        _rows = [NSMutableArray array];
    }
    return self;
}
- (void)addRow:(WATableRow *)row {
    [self.rows addObject:row];
}
@end

@interface WASettingsViewController : UITableViewController
@property (nonatomic, strong) NSMutableArray<WATableSection *> *sections;
- (void)setUpTableView;
@end

@implementation WASettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Host Settings Fixture";
    self.sections = [NSMutableArray array];
    [self setUpTableView];
    [self setUpTableView];
    NSAssert(self.sections.count == 2, @"Repeated setup must keep one Watusi section");
    [self.sections removeAllObjects];
    [self setUpTableView];
    NSAssert(self.sections.count == 2, @"Fresh host sections must get a Watusi section");
}

- (void)setUpTableView {
    if (self.sections.count == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.textLabel.text = @"Existing Host Setting";
        WATableSection *section = [[WATableSection alloc] init];
        [section addRow:[[WATableRow alloc] initWithCell:cell]];
        [self.sections addObject:section];
    }
}

- (WATableSection *)addSection:(WATableSection *)section {
    [self.sections addObject:section];
    return section;
}

- (void)reloadAllSections {
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[section].rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.sections[indexPath.section].rows[indexPath.row].cell;
}

@end

API_AVAILABLE(macCatalyst(18.0), ios(18.0))
@interface WATabSidebarController : UITabBarController <UITabBarControllerDelegate>
- (void)setupTabs;
@end

@implementation WATabSidebarController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.mode = UITabBarControllerModeTabSidebar;
    self.delegate = self;
    [self setupTabs];
    [self setupTabs];
    UITabGroup *group = (UITabGroup *)self.tabs.lastObject;
    NSAssert(group.children.count == 2, @"Repeated setup must preserve the existing tab and keep one Watusi entry");
}

- (void)setupTabs {
    if (self.tabs.count != 0) {
        return;
    }
    UIViewController *(^provider)(UITab *) = ^UIViewController *(UITab *tab) {
        UIViewController *page = [[UIViewController alloc] init];
        page.view.backgroundColor = UIColor.systemBackgroundColor;
        return page;
    };
    UITab *home = [[UITab alloc] initWithTitle:@"Fixture Home" image:[UIImage systemImageNamed:@"house"]
                                   identifier:@"fixture.home" viewControllerProvider:provider];
    UITab *example = [[UITab alloc] initWithTitle:@"Existing Destination" image:[UIImage systemImageNamed:@"star"]
                                      identifier:@"fixture.destination" viewControllerProvider:provider];
    NSString *moreTitle = [NSBundle.mainBundle localizedStringForKey:@"25A9Uq" value:@"More" table:nil];
    UITabGroup *more = [[UITabGroup alloc] initWithTitle:moreTitle image:nil identifier:@"fixture.more"
                                               children:@[example] viewControllerProvider:provider];
    self.tabs = @[home, more];
}

- (BOOL)tabBarController:(UITabBarController *)controller shouldSelectTab:(UITab *)tab {
    return YES;
}

@end

#import "WTStatusVideoViewController.h"
#import "WTStatusVideoSplitter.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface WTStatusVideoViewController () <UIDocumentPickerDelegate>
@property (nonatomic, strong) NSURL *videoURL;
@property (nonatomic, strong) NSURL *directoryURL;
@property (nonatomic, strong) UIButton *videoButton;
@property (nonatomic, strong) UIButton *directoryButton;
@property (nonatomic, strong) UISegmentedControl *durationControl;
@property (nonatomic, strong) UIButton *exportButton;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic) BOOL choosingDirectory;
@property (nonatomic) BOOL exporting;
@end

@implementation WTStatusVideoViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Split Status Video";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;

    self.videoButton = [self buttonWithTitle:@"Choose Video…" action:@selector(chooseVideo)];
    self.directoryButton = [self buttonWithTitle:@"Choose Output Folder…" action:@selector(chooseDirectory)];
    self.exportButton = [self buttonWithTitle:@"Export Clips" action:@selector(exportClips)];
    UIButtonConfiguration *exportConfiguration = [UIButtonConfiguration filledButtonConfiguration];
    exportConfiguration.title = @"Export Clips";
    self.exportButton.configuration = exportConfiguration;
    self.exportButton.enabled = NO;

    UILabel *durationLabel = [self labelWithStyle:UIFontTextStyleSubheadline];
    durationLabel.text = @"Maximum length per clip";
    self.durationControl = [[UISegmentedControl alloc] initWithItems:@[@"30 seconds", @"60 seconds", @"90 seconds"]];
    self.durationControl.selectedSegmentIndex = 0;
    self.durationControl.accessibilityLabel = durationLabel.text;

    self.statusLabel = [self labelWithStyle:UIFontTextStyleFootnote];
    self.statusLabel.textColor = UIColor.secondaryLabelColor;
    self.statusLabel.text = @"Clips are saved as numbered MP4 files for posting in order.";

    UIStackView *form = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.videoButton, self.directoryButton, durationLabel, self.durationControl,
        self.exportButton, self.statusLabel
    ]];
    form.axis = UILayoutConstraintAxisVertical;
    form.spacing = 12;
    [form setCustomSpacing:24 afterView:self.directoryButton];
    [form setCustomSpacing:24 afterView:self.durationControl];
    form.translatesAutoresizingMaskIntoConstraints = NO;

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:form];
    [self.view addSubview:scroll];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *width = [form.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-48];
    width.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [scroll.contentLayoutGuide.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        [form.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:24],
        [form.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [form.centerXAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.centerXAnchor],
        [form.widthAnchor constraintLessThanOrEqualToConstant:460],
        width
    ]];
}

- (UIButton *)buttonWithTitle:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *configuration = [UIButtonConfiguration grayButtonConfiguration];
    configuration.title = title;
    button.configuration = configuration;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UILabel *)labelWithStyle:(UIFontTextStyle)style {
    UILabel *label = [[UILabel alloc] init];
    label.font = [UIFont preferredFontForTextStyle:style];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    return label;
}

- (void)chooseVideo {
    [self chooseDocumentType:UTTypeMovie directory:NO];
}

- (void)chooseDirectory {
    [self chooseDocumentType:UTTypeFolder directory:YES];
}

- (void)chooseDocumentType:(UTType *)type directory:(BOOL)directory {
    self.choosingDirectory = directory;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[type] asCopy:NO];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *selectedURL = urls.firstObject;
    if (!selectedURL) {
        return;
    }
    UIButton *button = self.choosingDirectory ? self.directoryButton : self.videoButton;
    NSString *prefix = self.choosingDirectory ? @"Folder: " : @"Video: ";
    UIButtonConfiguration *configuration = button.configuration;
    configuration.title = [prefix stringByAppendingString:selectedURL.lastPathComponent];
    button.configuration = configuration;
    if (self.choosingDirectory) {
        self.directoryURL = selectedURL;
    } else {
        self.videoURL = selectedURL;
    }
    self.statusLabel.text = @"Clips are saved as numbered MP4 files for posting in order.";
    [self updateControls];
}

- (void)updateControls {
    self.videoButton.enabled = !self.exporting;
    self.directoryButton.enabled = !self.exporting;
    self.durationControl.enabled = !self.exporting;
    self.exportButton.enabled = !self.exporting && self.videoURL && self.directoryURL;
}

- (void)exportClips {
    self.exporting = YES;
    [self updateControls];
    self.statusLabel.text = @"Reading video…";
    NSInteger clipSeconds = 30 * (self.durationControl.selectedSegmentIndex + 1);
    [WTStatusVideoSplitter splitVideoAtURL:self.videoURL
                             intoDirectory:self.directoryURL
                        maximumClipSeconds:clipSeconds
                                   progress:^(NSUInteger completed, NSUInteger total) {
        self.statusLabel.text = [NSString stringWithFormat:@"Exported %lu of %lu clips…",
                                 (unsigned long)completed, (unsigned long)total];
    } completion:^(NSArray<NSURL *> *clips, NSError *error) {
        self.exporting = NO;
        [self updateControls];
        if (error) {
            self.statusLabel.text = error.localizedDescription;
        } else {
            NSString *folder = clips.firstObject.URLByDeletingLastPathComponent.lastPathComponent;
            self.statusLabel.text = [NSString stringWithFormat:@"Saved %lu %@ in %@.",
                                     (unsigned long)clips.count, clips.count == 1 ? @"clip" : @"clips", folder];
        }
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.statusLabel.text);
    }];
}

@end

#import "WTLinkViewer.h"
#import <WebKit/WebKit.h>

@interface WTLinkViewer () <UITextFieldDelegate, WKNavigationDelegate>
@property (nonatomic, strong, nullable) NSURL *initialURL;
@property (nonatomic, strong) UITextField *address;
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIButton *backButton;
@property (nonatomic, strong) UILabel *status;
@end

@implementation WTLinkViewer

- (instancetype)initWithInitialURL:(nullable NSURL *)initialURL {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _initialURL = initialURL;
    }
    return self;
}

static BOOL WTAllowsLink(NSURL *url) {
    return [url.scheme.lowercaseString isEqualToString:@"https"] &&
           url.host.length > 0 && !url.user && !url.password;
}

+ (BOOL)shouldOpenInAppViewer:(nullable NSURL *)url {
    if (!WTAllowsLink(url)) {
        return NO;
    }
    NSString *host = url.host.lowercaseString;
    if ([host isEqualToString:@"wa.me"] ||
        [host hasSuffix:@".wa.me"] ||
        [host isEqualToString:@"whatsapp.com"] ||
        [host hasSuffix:@".whatsapp.com"] ||
        [host isEqualToString:@"stripe.com"] ||
        [host hasSuffix:@".stripe.com"]) {
        return NO;
    }
    return YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Link Viewer";
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    if (self.navigationController.viewControllers.firstObject == self &&
        self.navigationController.presentingViewController) {
        self.navigationItem.rightBarButtonItem =
            [[UIBarButtonItem alloc] initWithTitle:@"Done"
                                             style:UIBarButtonItemStyleDone
                                            target:self
                                            action:@selector(dismissModal)];
    }

    self.address = [[UITextField alloc] init];
    self.address.placeholder = @"https://";
    self.address.accessibilityLabel = @"Web address";
    self.address.borderStyle = UITextBorderStyleRoundedRect;
    self.address.autocorrectionType = UITextAutocorrectionTypeNo;
    self.address.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.address.keyboardType = UIKeyboardTypeURL;
    self.address.returnKeyType = UIReturnKeyGo;
    self.address.delegate = self;

    self.backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.backButton setTitle:@"Previous Page" forState:UIControlStateNormal];
    [self.backButton addTarget:self action:@selector(previousPage) forControlEvents:UIControlEventPrimaryActionTriggered];
    self.backButton.enabled = NO;
    UIButton *open = [UIButton buttonWithType:UIButtonTypeSystem];
    [open setTitle:@"Open Link" forState:UIControlStateNormal];
    [open addTarget:self action:@selector(openAddress) forControlEvents:UIControlEventPrimaryActionTriggered];
    [open setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.backButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *toolbar = [[UIStackView alloc] initWithArrangedSubviews:@[self.backButton, self.address, open]];
    toolbar.spacing = 12;
    self.status = [[UILabel alloc] init];
    self.status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.status.textColor = UIColor.secondaryLabelColor;
    self.status.numberOfLines = 0;
    self.status.text = @"Enter an HTTPS link.";
    [self.status setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];

    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    configuration.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
    self.webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    self.webView.navigationDelegate = self;

    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[toolbar, self.status, self.webView]];
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 8;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:content];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [content.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [content.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [content.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor]
    ]];

    if (self.initialURL && WTAllowsLink(self.initialURL)) {
        self.address.text = self.initialURL.absoluteString;
        [self.webView loadRequest:[NSURLRequest requestWithURL:self.initialURL]];
    }
}

- (void)dismissModal {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)openAddress {
    NSString *input = [(self.address.text ?: @"") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSURL *url = [NSURL URLWithString:input];
    if (!WTAllowsLink(url)) {
        self.status.text = @"Enter a full HTTPS URL.";
        return;
    }
    [self.address resignFirstResponder];
    [self.webView loadRequest:[NSURLRequest requestWithURL:url]];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self openAddress];
    return YES;
}

- (void)previousPage {
    [self.webView goBack];
}

- (void)webView:(WKWebView *)webView
decidePolicyForNavigationAction:(WKNavigationAction *)action
decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    BOOL allowed = WTAllowsLink(action.request.URL) && !action.shouldPerformDownload;
    if (!action.targetFrame) {
        decisionHandler(WKNavigationActionPolicyCancel);
        if (allowed && action.navigationType == WKNavigationTypeLinkActivated) {
            [webView loadRequest:action.request];
        }
        return;
    }
    decisionHandler(allowed ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
    if (!allowed && action.targetFrame.mainFrame) {
        self.status.text = @"This viewer opens HTTPS web pages.";
    }
}

- (void)webView:(WKWebView *)webView
decidePolicyForNavigationResponse:(WKNavigationResponse *)response
decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler {
    BOOL allowed = WTAllowsLink(response.response.URL) && response.canShowMIMEType;
    decisionHandler(allowed ? WKNavigationResponsePolicyAllow : WKNavigationResponsePolicyCancel);
    if (!allowed && response.forMainFrame) {
        self.status.text = @"This content can’t be displayed in the viewer.";
    }
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    self.status.text = @"Loading…";
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    self.address.text = webView.URL.absoluteString;
    self.backButton.enabled = webView.canGoBack;
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    self.title = webView.title.length ? webView.title : @"Link Viewer";
    self.status.text = @"";
    self.backButton.enabled = webView.canGoBack;
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (![error.domain isEqualToString:NSURLErrorDomain] || error.code != NSURLErrorCancelled) {
        self.status.text = error.localizedDescription;
    }
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self webView:webView didFailProvisionalNavigation:navigation withError:error];
}

@end

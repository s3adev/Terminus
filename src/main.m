#import "krw.h"
#import "demo_remote.h"

#import <UIKit/UIKit.h>
#import <sys/sysctl.h>

static NSString *SystemValue(const char *name)
{
    size_t size = 0;
    if (sysctlbyname(name, NULL, &size, NULL, 0) != 0 || size < 2) {
        return @"?";
    }

    NSMutableData *data = [NSMutableData dataWithLength:size];
    if (sysctlbyname(name, data.mutableBytes, &size, NULL, 0) != 0) {
        return @"?";
    }
    return [NSString stringWithUTF8String:data.bytes] ?: @"?";
}

static const CGFloat kControlHeight = 44.0;

@interface TerminusViewController : UIViewController
    <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property(nonatomic) UITextView *output;
@property(nonatomic) UIButton *runButton;
@property(nonatomic) UIStackView *actionRow;
@property(nonatomic) UIButton *demoButton;
@property(nonatomic) UIButton *stopButton;
@property(nonatomic) UIButton *iconButton;
@property(nonatomic) NSMutableArray<NSString *> *pendingLogs;
@property(nonatomic) BOOL logFlushPending;
@property(nonatomic) BOOL running;
@property(nonatomic) BOOL autoStarted;
@property(nonatomic) BOOL testsPassed;
@property(nonatomic) BOOL overlayActive;
@end

@implementation TerminusViewController

+ (NSString *)customIconPath
{
    return [NSHomeDirectory()
        stringByAppendingPathComponent:@"Documents/custom_icon.png"];
}

+ (NSData *)selectedIconData
{
    NSData *custom = [NSData dataWithContentsOfFile:[self customIconPath]];
    if (custom.length) return custom;
    NSString *fallback = [NSBundle.mainBundle
        pathForResource:@"revealer_squircle" ofType:@"png"];
    return fallback ? [NSData dataWithContentsOfFile:fallback] : nil;
}

+ (NSData *)iconPNGDataFromImage:(UIImage *)image
{
    if (!image || image.size.width <= 0 || image.size.height <= 0) return nil;
    const CGFloat side = 100.0;
    UIGraphicsImageRendererFormat *format =
        [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 2.0;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc]
        initWithSize:CGSizeMake(side, side) format:format];
    UIImage *square = [renderer imageWithActions:
        ^(UIGraphicsImageRendererContext *context) {
            CGFloat scale = MAX(side / image.size.width, side / image.size.height);
            CGSize drawn = CGSizeMake(image.size.width * scale,
                                      image.size.height * scale);
            [image drawInRect:CGRectMake((side - drawn.width) / 2.0,
                                         (side - drawn.height) / 2.0,
                                         drawn.width, drawn.height)];
        }];
    NSData *png = UIImagePNGRepresentation(square);
    if (png.length <= 256 * 1024) return png;
    // Keep the remote byte-spill bounded; JPEG is smaller and the overlay
    // decodes either format through imageWithData:.
    NSData *jpeg = UIImageJPEGRepresentation(square, 0.85);
    return jpeg.length < png.length ? jpeg : png;
}

- (UIButton *)makeButtonWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = UIColor.whiteColor;
    button.tintColor = UIColor.blackColor;
    button.titleLabel.font = [UIFont monospacedSystemFontOfSize:14
                                                       weight:UIFontWeightSemibold];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    [button setTitleColor:UIColor.grayColor forState:UIControlStateDisabled];
    [button addTarget:self action:action
     forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintEqualToConstant:kControlHeight].active = YES;
    return button;
}

- (NSString *)headerText
{
    return [NSString stringWithFormat:
        @"Terminus\n%@ / %@\n\nTap RUN TESTS to initialize and verify kernel I/O.\n",
        SystemValue("hw.machine"), SystemValue("kern.osversion")];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;

    self.output = [UITextView new];
    self.output.translatesAutoresizingMaskIntoConstraints = NO;
    self.output.backgroundColor = UIColor.blackColor;
    self.output.textColor = UIColor.whiteColor;
    self.output.font = [UIFont monospacedSystemFontOfSize:12
                                                   weight:UIFontWeightRegular];
    self.output.editable = NO;
    self.output.alwaysBounceVertical = YES;
    self.output.text = self.headerText;
    self.pendingLogs = [NSMutableArray array];

    self.runButton = [self makeButtonWithTitle:@"RUN TESTS"
                                        action:@selector(run)];
    self.demoButton = [self makeButtonWithTitle:@"SPRINGBOARD DEMO"
                                         action:@selector(runDemo)];
    self.stopButton = [self makeButtonWithTitle:@"STOP BOUNCE"
                                         action:@selector(stopDemo)];
    self.iconButton = [self makeButtonWithTitle:@"UPLOAD ICON"
                                         action:@selector(pickIcon)];

    UIStackView *row = [[UIStackView alloc]
        initWithArrangedSubviews:@[self.demoButton, self.stopButton]];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.distribution = UIStackViewDistributionFillEqually;
    self.actionRow = row;

    UIStackView *controls = [[UIStackView alloc]
        initWithArrangedSubviews:@[self.runButton, row, self.iconButton]];
    controls.translatesAutoresizingMaskIntoConstraints = NO;
    controls.axis = UILayoutConstraintAxisVertical;
    controls.spacing = 8;

    [self.view addSubview:self.output];
    [self.view addSubview:controls];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.output.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [self.output.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor
                                                  constant:12],
        [self.output.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor
                                                   constant:-12],
        [self.output.bottomAnchor constraintEqualToAnchor:controls.topAnchor
                                                  constant:-8],
        [controls.leadingAnchor constraintEqualToAnchor:self.output.leadingAnchor],
        [controls.trailingAnchor constraintEqualToAnchor:self.output.trailingAnchor],
        [controls.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor
                                             constant:-10],
        [row.heightAnchor constraintEqualToConstant:kControlHeight],
    ]];
    [self updateControls];
}

- (void)updateControls
{
    self.actionRow.hidden = !self.testsPassed;
    self.demoButton.hidden = !self.testsPassed;
    self.stopButton.hidden = !self.testsPassed;
    self.iconButton.hidden = !self.testsPassed;
    self.runButton.enabled = !self.running && !self.testsPassed;
    self.demoButton.enabled = !self.running && self.testsPassed;
    self.stopButton.enabled = !self.running && self.testsPassed &&
                              self.overlayActive;
    self.iconButton.enabled = !self.running && self.testsPassed;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (self.autoStarted ||
        ![NSProcessInfo.processInfo.arguments containsObject:@"--auto"]) {
        return;
    }
    self.autoStarted = YES;
    [self run];
}

- (void)appendNow:(NSString *)line
{
    self.output.text = [self.output.text stringByAppendingFormat:@"%@\n", line];
    [self.output scrollRangeToVisible:NSMakeRange(self.output.text.length, 0)];
}

- (void)flushLogs
{
    if (!self.pendingLogs.count) return;
    [self appendNow:[self.pendingLogs componentsJoinedByString:@"\n"]];
    [self.pendingLogs removeAllObjects];
}

- (void)append:(NSString *)line
{
    if (!line.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self flushLogs];
        [self appendNow:line];
    });
}

- (void)appendLog:(NSString *)line
{
    if (!line.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.pendingLogs addObject:line];
        if (self.logFlushPending) return;
        self.logFlushPending = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 250 * NSEC_PER_MSEC),
                       dispatch_get_main_queue(), ^{
            self.logFlushPending = NO;
            [self flushLogs];
        });
    });
}

- (void)appendStage:(NSString *)title
{
    [self append:[NSString stringWithFormat:@"\n== %@ ==", title]];
}

- (void)setRunTitle:(NSString *)title
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.runButton setTitle:title forState:UIControlStateNormal];
    });
}

- (void)finish:(int)status
{
    dispatch_async(dispatch_get_main_queue(), ^{
        self.running = NO;
        self.testsPassed = status == KRWStatusOK && krw_is_ready();
        self.overlayActive = NO;
        self.runButton.enabled = status != KRWStatusOK;
        [self.runButton setTitle:status == KRWStatusOK ? @"PASS" : @"TRY AGAIN"
                         forState:UIControlStateNormal];
        [self.demoButton setTitle:@"SPRINGBOARD DEMO"
                         forState:UIControlStateNormal];
        [self.stopButton setTitle:@"STOP BOUNCE"
                         forState:UIControlStateNormal];
        [self updateControls];
    });
}

- (void)run
{
    if (self.running) return;
    self.running = YES;
    self.testsPassed = NO;
    self.overlayActive = NO;
    self.runButton.enabled = NO;
    [self updateControls];
    self.output.text = self.headerText;
    [self.runButton setTitle:@"INITIALIZING" forState:UIControlStateNormal];
    [self appendStage:@"1/2  Initialize"];
    [self append:@"Resolving KASLR and preparing the kernel primitive."];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;
        BOOL kaslrOnly = [arguments containsObject:@"--kaslr-only"];
        BOOL standardProofDuringInit =
            [arguments containsObject:@"--krw-proof"];
        BOOL bulkProofDuringInit =
            [arguments containsObject:@"--fast-bulk-rw-proof"];
        BOOL proofDuringInit = standardProofDuringInit || bulkProofDuringInit;
        krw_log_block_t logger = ^(NSString *line) {
            [self appendLog:line];
        };
        int status = krw_init(logger);

        if (status == KRWStatusSlideStaged) {
            if (kaslrOnly) {
                [self appendStage:@"PASS"];
                [self append:@"KASLR slide resolved and cached for this boot."];
                [self finish:KRWStatusOK];
                return;
            }
            [self append:@"KASLR slide cached. Continuing initialization."];
            status = krw_init(logger);
        }
        if (status != KRWStatusOK) {
            [self appendStage:@"FAIL"];
            [self append:krw_last_error() ?: @"Initialization failed."];
            [self finish:status];
            return;
        }

        NSString *machine = [SystemValue("hw.machine") lowercaseString];
        NSString *build = SystemValue("kern.osversion");
        // A zero read guard is reported only after this session has opened
        // its socket carrier and stopped ANE. Select its cleanup path from
        // that live state rather than from a fixed device name.
        KRWInfo sessionInfo = krw_info();
        BOOL stableSocket = sessionInfo.primitiveReadSize == sizeof(uint64_t) &&
            sessionInfo.sourceGuardSize == 0;
        BOOL verifiedStoreCarrier =
            (sessionInfo.capabilities & KRWCapabilityTransientZeroWrite) != 0;
        NSString *suite = (stableSocket || verifiedStoreCarrier) ?
            @"kernel I/O conformance" : @"target and carrier validation";
        if (stableSocket) {
            suite = @"stable socket regression";
        } else if (bulkProofDuringInit) {
            suite = @"bulk regression";
        } else if (verifiedStoreCarrier &&
                   [machine isEqualToString:@"iphone19,4"] &&
                   [build isEqualToString:@"24a94425"]) {
            suite = @"libkrw conformance";
        }
        if (stableSocket || !proofDuringInit) {
            [self setRunTitle:@"TESTING"];
            [self appendStage:[NSString stringWithFormat:@"2/2  %@", suite]];
            [self append:stableSocket ?
                @"Checking a kernel read, write, restore, and 128 socket reads." :
                (verifiedStoreCarrier ?
                    @"Verifying kernel base reads without modifying kernel memory." :
                    @"Validating target profile, KASLR slide, and pinned carrier layout without modifying kernel memory.")];
            status = krw_run_probe();
            if (status != KRWStatusOK) {
                NSString *proofError = [krw_last_error() copy];
                [self appendStage:@"FAIL"];
                [self append:proofError ?: @"Conformance failed."];
                [self finish:status];
                return;
            }
        }

        KRWInfo info = krw_info();
        // Keep the verified carrier live: the SpringBoard demo reuses this
        // exact session and must not re-run initialization or ANE teardown.
        [self appendStage:@"PASS"];
        [self append:[NSString stringWithFormat:@"%@ passed.", suite]];
        [self append:[NSString stringWithFormat:
            @"Kernel base: %#llx\nKernel slide: %#llx\nCapabilities: %#llx",
            info.kernelBase, info.kernelSlide, info.capabilities]];
        [self finish:KRWStatusOK];
    });
}

- (void)pickIcon
{
    if (self.running || !self.testsPassed || !krw_is_ready()) return;
    UIImagePickerController *picker = [UIImagePickerController new];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.allowsEditing = YES;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
    didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info
{
    UIImage *image = info[UIImagePickerControllerEditedImage] ?:
        info[UIImagePickerControllerOriginalImage];
    NSData *png = [TerminusViewController iconPNGDataFromImage:image];
    [picker dismissViewControllerAnimated:YES completion:^{
        if (!png.length) {
            [self append:@"Icon upload failed: could not encode image."];
            return;
        }
        NSError *writeError = nil;
        BOOL saved = [png writeToFile:[TerminusViewController customIconPath]
                              options:NSDataWritingAtomic
                                error:&writeError];
        if (saved) {
            [self append:[NSString stringWithFormat:
                @"Custom icon saved (%lu bytes). It will appear on SpringBoard when the demo runs.",
                (unsigned long)png.length]];
        } else {
            [self append:[NSString stringWithFormat:
                @"Icon upload failed: %@",
                writeError.localizedDescription ?: @"write error"]];
        }
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)runDemo
{
    if (self.running || !self.testsPassed || !krw_is_ready()) return;
    self.running = YES;
    [self updateControls];
    [self.demoButton setTitle:@"RUNNING DEMO" forState:UIControlStateNormal];
    [self appendStage:@"SpringBoard Demo"];
    [self append:@"Using the live KRW session to find SpringBoard and install the overlay."];
    NSData *iconData = [TerminusViewController selectedIconData];
    if (iconData.length) {
        [self append:[NSString stringWithFormat:@"Overlay icon: %lu bytes.",
            (unsigned long)iconData.length]];
    } else {
        [self append:@"Overlay icon: fallback SF Symbol."];
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *error = nil;
        BOOL passed = DemoRemoteCallUsingExistingSession(iconData,
            ^(NSInteger stage) {
                NSString *line = stage == 0 ? @"Finding SpringBoard..." :
                    stage == 1 ? @"Session established, installing overlay..." :
                    [NSString stringWithFormat:@"RemoteCall phase %ld...",
                        (long)stage + 1];
                [self append:line];
            }, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.running = NO;
            if (passed) {
                self.overlayActive = YES;
                [self appendStage:@"DEMO PASS"];
                [self append:@"SpringBoard overlay installed. Use STOP BOUNCE to hide it."];
                [self.demoButton setTitle:@"SHOW DEMO AGAIN"
                                 forState:UIControlStateNormal];
            } else {
                [self appendStage:@"DEMO FAIL"];
                [self append:error ?: @"RemoteCall failed."];
                [self.demoButton setTitle:@"SPRINGBOARD DEMO"
                                 forState:UIControlStateNormal];
            }
            [self.stopButton setTitle:@"STOP BOUNCE"
                             forState:UIControlStateNormal];
            [self updateControls];
        });
    });
}

- (void)stopDemo
{
    if (self.running || !self.overlayActive || !krw_is_ready()) return;
    self.running = YES;
    [self updateControls];
    [self.stopButton setTitle:@"STOPPING" forState:UIControlStateNormal];
    [self appendStage:@"Stop Overlay"];
    [self append:@"Hiding the SpringBoard window and removing the bounce animations."];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *error = nil;
        BOOL stopped = DemoRemoteStopUsingExistingSession(
            ^(NSInteger stage) {
                [self append:[NSString stringWithFormat:
                    @"Stop phase %ld...", (long)stage + 1]];
            }, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.running = NO;
            if (stopped) {
                self.overlayActive = NO;
                [self appendStage:@"STOP PASS"];
                [self append:@"Bounce stopped and overlay hidden."];
            } else {
                [self appendStage:@"STOP FAIL"];
                [self append:error ?: @"Could not stop overlay."];
            }
            [self.stopButton setTitle:@"STOP BOUNCE"
                             forState:UIControlStateNormal];
            [self updateControls];
        });
    });
}

@end


@interface TerminusSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic) UIWindow *window;
@end

@implementation TerminusSceneDelegate

- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)options
{
    (void)session;
    (void)options;
    if (![scene isKindOfClass:UIWindowScene.class]) return;

    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [TerminusViewController new];
    [self.window makeKeyAndVisible];
}

@end


@interface TerminusAppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation TerminusAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options
{
    (void)options;
    application.idleTimerDisabled = YES;
    return YES;
}

@end


int main(int argc, char *argv[])
{
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil,
            NSStringFromClass(TerminusAppDelegate.class));
    }
}

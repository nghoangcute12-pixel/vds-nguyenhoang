#import <UIKit/UIKit.h>
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kVDSUnlockedKey = @"vds_tool_key_unlocked_v1";
static NSString *const kVDSSavedKeyValue = @"vds_tool_saved_key_v1";
// Đổi key mẫu dưới đây theo key bạn muốn cấp (khuyến nghị kiểm tra qua server riêng nếu phân phối)
static NSString *const kVDSValidLocalKey = @"VDS-SILVER-2026";

typedef NS_ENUM(NSInteger, VDSEditMode) {
    VDSEditModeCodePerFrame = 0,
    VDSEditModeImagePerFrame = 1
};

@interface VDSFrameQueueItem : NSObject
@property (nonatomic, assign) NSInteger frameIndex;
@property (nonatomic, assign) CGFloat timestampSec;
@property (nonatomic, copy) NSString *codePayload;
@property (nonatomic, strong) UIImage *presetImage;
@end

@implementation VDSFrameQueueItem
@end

@interface VDSModMenuManager : NSObject <PHPickerViewControllerDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UIWindow *overlayWindow;
@property (nonatomic, strong) UIButton *floatingBtn;
@property (nonatomic, strong) UIView *menuContainer;
@property (nonatomic, strong) UIView *contentPanel;
@property (nonatomic, strong) UIButton *tabFeatureBtn;
@property (nonatomic, strong) UIButton *tabSettingBtn;
@property (nonatomic, strong) UITextField *keyInputField;
@property (nonatomic, strong) UILabel *keyStatusLabel;

@property (nonatomic, assign) BOOL isMenuOpen;
@property (nonatomic, assign) BOOL isKeyUnlocked;
@property (nonatomic, assign) BOOL autoCodeByFrame;
@property (nonatomic, assign) BOOL autoImageByFrame;
@property (nonatomic, assign) NSInteger projectFPS;
@property (nonatomic, strong) NSMutableArray<VDSFrameQueueItem *> *frameQueue;
@property (nonatomic, strong) NSMutableArray<UIImage *> *pickedLibraryImages;

+ (instancetype)sharedInstance;
- (void)setupOverlay;
@end

@implementation VDSModMenuManager

+ (instancetype)sharedInstance {
    static VDSModMenuManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[VDSModMenuManager alloc] init];
        instance.projectFPS = 30;
        instance.frameQueue = [NSMutableArray array];
        instance.pickedLibraryImages = [NSMutableArray array];
        instance.isKeyUnlocked = [[NSUserDefaults standardUserDefaults] boolForKey:kVDSUnlockedKey];
    });
    return instance;
}

- (UIViewController *)topMostViewController {
    UIViewController *topVC = self.overlayWindow.rootViewController;
    while (topVC.presentedViewController) {
        topVC = topVC.presentedViewController;
    }
    return topVC;
}

- (UIImage *)loadCharacterBannerImage {
    NSString *docPath = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *docImg = [docPath stringByAppendingPathComponent:@"char_bg.jpg"];
    UIImage *img = [UIImage imageWithContentsOfFile:docImg];
    if (!img) {
        NSString *bundlePath = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"char_bg.jpg"];
        img = [UIImage imageWithContentsOfFile:bundlePath];
    }
    if (!img) {
        img = [UIImage imageNamed:@"char_bg.jpg"];
    }
    return img;
}

- (NSArray<UIImage *> *)loadBuiltInFramePresets {
    // Ảnh có sẵn đặt trong thư mục Documents/VDSPresets (ví dụ: preset_0.jpg, preset_1.jpg...)
    NSMutableArray<UIImage *> *presets = [NSMutableArray array];
    NSString *docPath = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *presetDir = [docPath stringByAppendingPathComponent:@"VDSPresets"];
    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:presetDir error:nil];
    files = [files sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    for (NSString *fname in files) {
        NSString *ext = fname.pathExtension.lowercaseString;
        if ([ext isEqualToString:@"png"] || [ext isEqualToString:@"jpg"] || [ext isEqualToString:@"jpeg"]) {
            UIImage *img = [UIImage imageWithContentsOfFile:[presetDir stringByAppendingPathComponent:fname]];
            if (img) [presets addObject:img];
        }
    }
    return presets;
}

- (void)setupOverlay {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.overlayWindow) return;

        UIWindowScene *activeScene = nil;
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive && [scene isKindOfClass:[UIWindowScene class]]) {
                activeScene = (UIWindowScene *)scene;
                break;
            }
        }

        self.overlayWindow = activeScene
            ? [[UIWindow alloc] initWithWindowScene:activeScene]
            : [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];

        self.overlayWindow.windowLevel = UIWindowLevelAlert + 100;
        self.overlayWindow.backgroundColor = [UIColor clearColor];
        self.overlayWindow.userInteractionEnabled = YES;

        UIViewController *rootVC = [[UIViewController alloc] init];
        rootVC.view.backgroundColor = [UIColor clearColor];
        self.overlayWindow.rootViewController = rootVC;
        [self.overlayWindow makeKeyAndVisible];

        self.floatingBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        self.floatingBtn.frame = CGRectMake(20, 140, 50, 50);
        self.floatingBtn.backgroundColor = [UIColor colorWithRed:0.13 green:0.12 blue:0.16 alpha:0.94];
        self.floatingBtn.layer.cornerRadius = 25;
        self.floatingBtn.layer.borderWidth = 1.5;
        self.floatingBtn.layer.borderColor = [UIColor colorWithRed:0.68 green:0.52 blue:0.85 alpha:0.90].CGColor;
        [self.floatingBtn setTitle:@"VDS" forState:UIControlStateNormal];
        [self.floatingBtn setTitleColor:[UIColor colorWithRed:0.90 green:0.88 blue:0.95 alpha:1.0] forState:UIControlStateNormal];
        self.floatingBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        [self.floatingBtn addGestureRecognizer:pan];
        [self.floatingBtn addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];

        [rootVC.view addSubview:self.floatingBtn];
        [self buildMenuUIInView:rootVC.view];
    });
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    UIView *piece = gesture.view;
    CGPoint translation = [gesture translationInView:piece.superview];
    CGPoint newCenter = CGPointMake(piece.center.x + translation.x, piece.center.y + translation.y);

    CGFloat halfW = piece.bounds.size.width / 2.0;
    CGFloat halfH = piece.bounds.size.height / 2.0;
    CGSize screenSize = piece.superview.bounds.size;

    newCenter.x = MIN(MAX(newCenter.x, halfW + 8), screenSize.width - halfW - 8);
    newCenter.y = MIN(MAX(newCenter.y, halfH + 40), screenSize.height - halfH - 30);

    piece.center = newCenter;
    [gesture setTranslation:CGPointZero inView:piece.superview];
}

- (void)buildMenuUIInView:(UIView *)parentView {
    CGFloat w = MIN(parentView.bounds.size.width - 36, 348);
    CGFloat h = 490;

    self.menuContainer = [[UIView alloc] initWithFrame:CGRectMake((parentView.bounds.size.width - w) / 2.0,
                                                                 (parentView.bounds.size.height - h) / 2.0,
                                                                 w, h)];
    self.menuContainer.backgroundColor = [UIColor colorWithRed:0.10 green:0.10 blue:0.13 alpha:0.98];
    self.menuContainer.layer.cornerRadius = 18;
    self.menuContainer.layer.borderWidth = 1.2;
    self.menuContainer.layer.borderColor = [UIColor colorWithRed:0.62 green:0.46 blue:0.82 alpha:0.80].CGColor;
    self.menuContainer.clipsToBounds = YES;
    self.menuContainer.hidden = YES;

    UIView *headerBox = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 126)];
    UIImageView *bgImgView = [[UIImageView alloc] initWithFrame:headerBox.bounds];
    bgImgView.contentMode = UIViewContentModeScaleAspectFill;
    bgImgView.clipsToBounds = YES;
    UIImage *charImg = [self loadCharacterBannerImage];
    bgImgView.image = charImg;
    bgImgView.backgroundColor = [UIColor colorWithRed:0.18 green:0.17 blue:0.23 alpha:1.0];
    [headerBox addSubview:bgImgView];

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = headerBox.bounds;
    grad.colors = @[
        (id)[UIColor colorWithRed:0.08 green:0.08 blue:0.11 alpha:0.32].CGColor,
        (id)[UIColor colorWithRed:0.10 green:0.10 blue:0.13 alpha:0.96].CGColor
    ];
    [headerBox.layer addSublayer:grad];

    UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(16, 14, w - 70, 22)];
    titleLbl.text = @"SILVER VIOLET // VDS";
    titleLbl.textColor = [UIColor colorWithRed:0.92 green:0.90 blue:0.97 alpha:1.0];
    titleLbl.font = [UIFont boldSystemFontOfSize:16];
    [headerBox addSubview:titleLbl];

    UILabel *subLbl = [[UILabel alloc] initWithFrame:CGRectMake(16, 38, w - 90, 18)];
    subLbl.text = self.isKeyUnlocked ? @"Key Status: ĐÃ KÍCH HOẠT" : @"Key Status: CHƯA NHẬP KEY";
    subLbl.textColor = self.isKeyUnlocked
        ? [UIColor colorWithRed:0.55 green:0.90 blue:0.68 alpha:1.0]
        : [UIColor colorWithRed:0.95 green:0.55 blue:0.68 alpha:1.0];
    subLbl.font = [UIFont boldSystemFontOfSize:11];
    [headerBox addSubview:subLbl];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(w - 44, 12, 32, 32);
    closeBtn.backgroundColor = [UIColor colorWithRed:0.18 green:0.17 blue:0.22 alpha:0.88];
    closeBtn.layer.cornerRadius = 16;
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
    [headerBox addSubview:closeBtn];

    [self.menuContainer addSubview:headerBox];

    CGFloat tabY = 134;
    CGFloat tabW = (w - 36) / 2.0;

    self.tabFeatureBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.tabFeatureBtn.frame = CGRectMake(12, tabY, tabW, 34);
    self.tabFeatureBtn.layer.cornerRadius = 9;
    self.tabFeatureBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.tabFeatureBtn setTitle:@"TÍNH NĂNG" forState:UIControlStateNormal];
    [self.tabFeatureBtn addTarget:self action:@selector(switchToFeatureTab) forControlEvents:UIControlEventTouchUpInside];

    self.tabSettingBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.tabSettingBtn.frame = CGRectMake(24 + tabW, tabY, tabW, 34);
    self.tabSettingBtn.layer.cornerRadius = 9;
    self.tabSettingBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.tabSettingBtn setTitle:@"CÀI ĐẶT & KEY" forState:UIControlStateNormal];
    [self.tabSettingBtn addTarget:self action:@selector(switchToSettingTab) forControlEvents:UIControlEventTouchUpInside];

    [self.menuContainer addSubview:self.tabFeatureBtn];
    [self.menuContainer addSubview:self.tabSettingBtn];

    self.contentPanel = [[UIView alloc] initWithFrame:CGRectMake(12, 178, w - 24, h - 190)];
    [self.menuContainer addSubview:self.contentPanel];

    // Nếu chưa có key thì mở thẳng tab Cài đặt & Key
    if (self.isKeyUnlocked) {
        [self switchToFeatureTab];
    } else {
        [self switchToSettingTab];
    }
    [parentView addSubview:self.menuContainer];
}

- (void)styleActiveTab:(UIButton *)activeBtn inactiveBtn:(UIButton *)inactiveBtn {
    activeBtn.backgroundColor = [UIColor colorWithRed:0.58 green:0.42 blue:0.80 alpha:0.95];
    [activeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];

    inactiveBtn.backgroundColor = [UIColor colorWithRed:0.16 green:0.16 blue:0.20 alpha:0.9];
    [inactiveBtn setTitleColor:[UIColor colorWithRed:0.66 green:0.66 blue:0.74 alpha:1.0] forState:UIControlStateNormal];
}

- (void)clearContentPanel {
    for (UIView *sub in self.contentPanel.subviews) {
        [sub removeFromSuperview];
    }
}

- (BOOL)ensureKeyUnlockedOrPrompt {
    if (self.isKeyUnlocked) return YES;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Yêu Cầu Kích Hoạt Key"
                                                                    message:@"Bạn cần nhập Key hợp lệ trong tab CÀI ĐẶT & KEY để mở khóa tính năng tự động."
                                                             preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Mở Nhập Key"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction * _Nonnull action) {
        [self switchToSettingTab];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [[self topMostViewController] presentViewController:alert animated:YES completion:nil];
    return NO;
}

- (UIView *)createActionCardWithTitle:(NSString *)title
                             subtitle:(NSString *)subtitle
                                frame:(CGRect)frame
                                 isOn:(BOOL)isOn
                           toggleAction:(SEL)toggleAction
                              runTitle:(NSString *)runTitle
                              runAction:(SEL)runAction {
    UIView *card = [[UIView alloc] initWithFrame:frame];
    card.backgroundColor = [UIColor colorWithRed:0.15 green:0.15 blue:0.20 alpha:0.94];
    card.layer.cornerRadius = 12;
    card.layer.borderWidth = 0.8;
    card.layer.borderColor = [UIColor colorWithRed:0.48 green:0.38 blue:0.64 alpha:0.50].CGColor;

    UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, frame.size.width - 76, 20)];
    tLbl.text = title;
    tLbl.textColor = [UIColor colorWithRed:0.92 green:0.90 blue:0.97 alpha:1.0];
    tLbl.font = [UIFont boldSystemFontOfSize:13];
    [card addSubview:tLbl];

    UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 27, frame.size.width - 76, 28)];
    sLbl.text = subtitle;
    sLbl.textColor = [UIColor colorWithRed:0.68 green:0.68 blue:0.76 alpha:1.0];
    sLbl.font = [UIFont systemFontOfSize:11];
    sLbl.numberOfLines = 2;
    [card addSubview:sLbl];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(frame.size.width - 62, 12, 51, 31)];
    sw.on = isOn;
    sw.onTintColor = [UIColor colorWithRed:0.60 green:0.44 blue:0.84 alpha:1.0];
    [sw addTarget:self action:toggleAction forControlEvents:UIControlEventValueChanged];
    [card addSubview:sw];

    UIButton *runBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    runBtn.frame = CGRectMake(12, 58, frame.size.width - 24, 28);
    runBtn.backgroundColor = [UIColor colorWithRed:0.27 green:0.20 blue:0.38 alpha:0.95];
    runBtn.layer.cornerRadius = 7;
    [runBtn setTitle:runTitle forState:UIControlStateNormal];
    [runBtn setTitleColor:[UIColor colorWithRed:0.93 green:0.90 blue:0.99 alpha:1.0] forState:UIControlStateNormal];
    runBtn.titleLabel.font = [UIFont boldSystemFontOfSize:11.5];
    [runBtn addTarget:self action:runAction forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:runBtn];

    return card;
}

- (void)switchToFeatureTab {
    [self styleActiveTab:self.tabFeatureBtn inactiveBtn:self.tabSettingBtn];
    [self clearContentPanel];

    CGFloat cw = self.contentPanel.bounds.size.width;

    [self.contentPanel addSubview:[self createActionCardWithTitle:@"Tự Động Nhập Code Theo Khung Hình"
                                                         subtitle:@"Chạy chuỗi code/preset theo từng frame/mốc thời gian."
                                                            frame:CGRectMake(0, 0, cw, 94)
                                                             isOn:self.autoCodeByFrame
                                                     toggleAction:@selector(onToggleAutoCode:)
                                                         runTitle:@"Nạp & Chạy Code Theo Khung Hình"
                                                        runAction:@selector(promptCodeFrames)]];

    [self.contentPanel addSubview:[self createActionCardWithTitle:@"Tự Động Nhập Ảnh Theo Khung Hình"
                                                         subtitle:@"Hỏi chọn Thư viện hoặc Ảnh sẵn, tự nạp theo frame."
                                                            frame:CGRectMake(0, 102, cw, 94)
                                                             isOn:self.autoImageByFrame
                                                     toggleAction:@selector(onToggleAutoImage:)
                                                         runTitle:@"Chọn Nguồn Ảnh & Nhập Theo Frame"
                                                        runAction:@selector(askImageSourceForFrames)]];

    UIButton *inspectBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    inspectBtn.frame = CGRectMake(0, 206, cw, 34);
    inspectBtn.backgroundColor = [UIColor colorWithRed:0.18 green:0.18 blue:0.24 alpha:0.95];
    inspectBtn.layer.cornerRadius = 8;
    [inspectBtn setTitle:@"Soi Class Runtime Video Star (Debug)" forState:UIControlStateNormal];
    [inspectBtn setTitleColor:[UIColor colorWithRed:0.78 green:0.66 blue:0.95 alpha:1.0] forState:UIControlStateNormal];
    inspectBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [inspectBtn addTarget:self action:@selector(dumpRuntimeClassesPreview) forControlEvents:UIControlEventTouchUpInside];
    [self.contentPanel addSubview:inspectBtn];
}

- (void)switchToSettingTab {
    [self styleActiveTab:self.tabSettingBtn inactiveBtn:self.tabFeatureBtn];
    [self clearContentPanel];

    CGFloat cw = self.contentPanel.bounds.size.width;

    UIView *keyCard = [[UIView alloc] initWithFrame:CGRectMake(0, 0, cw, 138)];
    keyCard.backgroundColor = [UIColor colorWithRed:0.15 green:0.15 blue:0.20 alpha:0.94];
    keyCard.layer.cornerRadius = 12;
    keyCard.layer.borderWidth = 0.8;
    keyCard.layer.borderColor = [UIColor colorWithRed:0.48 green:0.38 blue:0.64 alpha:0.55].CGColor;

    UILabel *kTitle = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, cw - 24, 20)];
    kTitle.text = @"XÁC THỰC KEY SỬ DỤNG";
    kTitle.textColor = [UIColor colorWithRed:0.92 green:0.90 blue:0.97 alpha:1.0];
    kTitle.font = [UIFont boldSystemFontOfSize:13];
    [keyCard addSubview:kTitle];

    self.keyInputField = [[UITextField alloc] initWithFrame:CGRectMake(12, 34, cw - 24, 34)];
    self.keyInputField.backgroundColor = [UIColor colorWithRed:0.09 green:0.09 blue:0.12 alpha:1.0];
    self.keyInputField.textColor = [UIColor whiteColor];
    self.keyInputField.font = [UIFont systemFontOfSize:13];
    self.keyInputField.placeholder = @"Nhập Key kích hoạt...";
    self.keyInputField.borderStyle = UITextBorderStyleRoundedRect;
    self.keyInputField.returnKeyType = UIReturnKeyDone;
    self.keyInputField.delegate = self;
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kVDSSavedKeyValue];
    if (saved.length > 0) self.keyInputField.text = saved;
    [keyCard addSubview:self.keyInputField];

    UIButton *verifyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    verifyBtn.frame = CGRectMake(12, 74, (cw - 32) / 2.0, 30);
    verifyBtn.backgroundColor = [UIColor colorWithRed:0.56 green:0.40 blue:0.78 alpha:0.95];
    verifyBtn.layer.cornerRadius = 7;
    [verifyBtn setTitle:@"Kích Hoạt Key" forState:UIControlStateNormal];
    [verifyBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    verifyBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [verifyBtn addTarget:self action:@selector(verifyKeyAction) forControlEvents:UIControlEventTouchUpInside];
    [keyCard addSubview:verifyBtn];

    UIButton *lockBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    lockBtn.frame = CGRectMake(20 + (cw - 32) / 2.0, 74, (cw - 32) / 2.0, 30);
    lockBtn.backgroundColor = [UIColor colorWithRed:0.25 green:0.15 blue:0.20 alpha:0.95];
    lockBtn.layer.cornerRadius = 7;
    [lockBtn setTitle:@"Khóa Lại Key" forState:UIControlStateNormal];
    [lockBtn setTitleColor:[UIColor colorWithRed:1.0 green:0.70 blue:0.75 alpha:1.0] forState:UIControlStateNormal];
    lockBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [lockBtn addTarget:self action:@selector(lockKeyAction) forControlEvents:UIControlEventTouchUpInside];
    [keyCard addSubview:lockBtn];

    self.keyStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 108, cw - 24, 22)];
    self.keyStatusLabel.font = [UIFont boldSystemFontOfSize:11.5];
    self.keyStatusLabel.text = self.isKeyUnlocked ? @"Trạng thái: Đã mở khóa" : @"Trạng thái: Đang khóa (chưa nhập key đúng)";
    self.keyStatusLabel.textColor = self.isKeyUnlocked
        ? [UIColor colorWithRed:0.55 green:0.90 blue:0.68 alpha:1.0]
        : [UIColor colorWithRed:0.95 green:0.55 blue:0.68 alpha:1.0];
    [keyCard addSubview:self.keyStatusLabel];

    [self.contentPanel addSubview:keyCard];

    UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    resetBtn.frame = CGRectMake(0, 150, cw, 36);
    resetBtn.backgroundColor = [UIColor colorWithRed:0.22 green:0.18 blue:0.30 alpha:0.95];
    resetBtn.layer.cornerRadius = 8;
    [resetBtn setTitle:@"Đặt Lại Vị Trí Nút Nổi VDS" forState:UIControlStateNormal];
    [resetBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    resetBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [resetBtn addTarget:self action:@selector(resetFloatingBtn) forControlEvents:UIControlEventTouchUpInside];
    [self.contentPanel addSubview:resetBtn];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)verifyKeyAction {
    [self.keyInputField resignFirstResponder];
    NSString *entered = [self.keyInputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([entered isEqualToString:kVDSValidLocalKey]) {
        self.isKeyUnlocked = YES;
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kVDSUnlockedKey];
        [[NSUserDefaults standardUserDefaults] setObject:entered forKey:kVDSSavedKeyValue];
        [[NSUserDefaults standardUserDefaults] synchronize];
        self.keyStatusLabel.text = @"Trạng thái: Kích hoạt thành công!";
        self.keyStatusLabel.textColor = [UIColor colorWithRed:0.55 green:0.90 blue:0.68 alpha:1.0];
    } else {
        self.isKeyUnlocked = NO;
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kVDSUnlockedKey];
        self.keyStatusLabel.text = @"Trạng thái: Key không đúng!";
        self.keyStatusLabel.textColor = [UIColor colorWithRed:0.95 green:0.55 blue:0.68 alpha:1.0];
    }
}

- (void)lockKeyAction {
    self.isKeyUnlocked = NO;
    self.autoCodeByFrame = NO;
    self.autoImageByFrame = NO;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kVDSUnlockedKey];
    self.keyStatusLabel.text = @"Trạng thái: Đã khóa key";
    self.keyStatusLabel.textColor = [UIColor colorWithRed:0.95 green:0.55 blue:0.68 alpha:1.0];
}

- (void)resetFloatingBtn {
    self.floatingBtn.frame = CGRectMake(20, 140, 50, 50);
}

- (void)toggleMenu {
    self.isMenuOpen = !self.isMenuOpen;
    self.menuContainer.hidden = !self.isMenuOpen;
}

- (void)onToggleAutoCode:(UISwitch *)sender {
    if (![self ensureKeyUnlockedOrPrompt]) {
        sender.on = NO;
        return;
    }
    self.autoCodeByFrame = sender.isOn;
}

- (void)onToggleAutoImage:(UISwitch *)sender {
    if (![self ensureKeyUnlockedOrPrompt]) {
        sender.on = NO;
        return;
    }
    self.autoImageByFrame = sender.isOn;
    if (sender.isOn) {
        [self askImageSourceForFrames];
    }
}

- (void)promptCodeFrames {
    if (![self ensureKeyUnlockedOrPrompt]) return;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Nhập Code Theo Khung Hình"
                                                                    message:@"Nhập danh sách code/preset cách nhau bởi dấu phẩy (,). Hệ thống ánh xạ lần lượt theo frame (FPS hiện tại: 30)."
                                                             preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull tf) {
        tf.placeholder = @"VD: CODE_01, CODE_02, CODE_03";
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Chạy Theo Frame"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction * _Nonnull action) {
        NSString *raw = alert.textFields.firstObject.text ?: @"";
        NSArray<NSString *> *parts = [raw componentsSeparatedByString:@","];
        [self.frameQueue removeAllObjects];
        NSInteger idx = 0;
        for (NSString *p in parts) {
            NSString *trimmed = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length == 0) continue;
            VDSFrameQueueItem *item = [[VDSFrameQueueItem alloc] init];
            item.frameIndex = idx;
            item.timestampSec = (CGFloat)idx / (CGFloat)MAX(self.projectFPS, 1);
            item.codePayload = trimmed;
            [self.frameQueue addObject:item];
            idx++;
        }
        [self executeFrameQueueWithMode:VDSEditModeCodePerFrame];
    }]];
    [[self topMostViewController] presentViewController:alert animated:YES completion:nil];
}

- (void)askImageSourceForFrames {
    if (![self ensureKeyUnlockedOrPrompt]) return;

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn Nguồn Ảnh Theo Khung Hình"
                                                                  message:@"Bạn muốn chọn ảnh từ Thư viện ảnh hay dùng Ảnh có sẵn theo khung hình?"
                                                           preferredStyle:UIAlertControllerStyleActionSheet];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Ảnh Trong Thư Viện"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction * _Nonnull action) {
        [self openPhotoLibraryPicker];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Ảnh Có Sẵn Theo Khung Hình"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction * _Nonnull action) {
        NSArray<UIImage *> *presets = [self loadBuiltInFramePresets];
        if (presets.count == 0) {
            [self showSimpleAlert:@"Chưa có ảnh sẵn"
                            message:@"Hãy chép ảnh vào thư mục Documents/VDSPresets của app rồi thử lại."];
            return;
        }
        [self buildImageQueueFromArray:presets];
        [self executeFrameQueueWithMode:VDSEditModeImagePerFrame];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [[self topMostViewController] presentViewController:sheet animated:YES completion:nil];
}

- (void)openPhotoLibraryPicker {
    PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
    config.filter = [PHPickerFilter imagesFilter];
    config.selectionLimit = 0; // Chọn nhiều ảnh theo thứ tự khung hình

    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate = self;
    [[self topMostViewController] presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (results.count == 0) return;

    [self.pickedLibraryImages removeAllObjects];
    dispatch_group_t group = dispatch_group_create();
    NSMutableArray<UIImage *> *collected = [NSMutableArray arrayWithCapacity:results.count];
    for (NSUInteger i = 0; i < results.count; i++) {
        [collected addObject:[UIImage new]];
    }

    for (NSUInteger i = 0; i < results.count; i++) {
        NSItemProvider *provider = results[i].itemProvider;
        if ([provider canLoadObjectOfClass:[UIImage class]]) {
            dispatch_group_enter(group);
            [provider loadObjectOfClass:[UIImage class] completionHandler:^(__kindof id<NSItemProviderReading>  _Nullable object, NSError * _Nullable error) {
                if ([object isKindOfClass:[UIImage class]]) {
                    @synchronized (collected) {
                        collected[i] = (UIImage *)object;
                    }
                }
                dispatch_group_leave(group);
            }];
        }
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        for (UIImage *img in collected) {
            if (img.size.width > 0 && img.size.height > 0) {
                [self.pickedLibraryImages addObject:img];
            }
        }
        [self buildImageQueueFromArray:self.pickedLibraryImages];
        [self executeFrameQueueWithMode:VDSEditModeImagePerFrame];
    });
}

- (void)buildImageQueueFromArray:(NSArray<UIImage *> *)images {
    [self.frameQueue removeAllObjects];
    for (NSUInteger i = 0; i < images.count; i++) {
        VDSFrameQueueItem *item = [[VDSFrameQueueItem alloc] init];
        item.frameIndex = (NSInteger)i;
        item.timestampSec = (CGFloat)i / (CGFloat)MAX(self.projectFPS, 1);
        item.presetImage = images[i];
        [self.frameQueue addObject:item];
    }
}

- (void)executeFrameQueueWithMode:(VDSEditMode)mode {
    if (self.frameQueue.count == 0) return;

    // Duyệt từng frame theo hàng đợi; khi có class/selector thật của Video Star thì gắn vào đây
    for (VDSFrameQueueItem *item in self.frameQueue) {
        if (mode == VDSEditModeCodePerFrame) {
            [self applyCode:item.codePayload atFrame:item.frameIndex timeSec:item.timestampSec];
        } else {
            [self applyImage:item.presetImage atFrame:item.frameIndex timeSec:item.timestampSec];
        }
    }

    NSString *modeLabel = (mode == VDSEditModeCodePerFrame) ? @"Code" : @"Ảnh";
    [self showSimpleAlert:@"Hoàn Tất Nạp Hàng Đợi"
                    message:[NSString stringWithFormat:@"Đã chuẩn bị %lu khung hình %@ (FPS: %ld).",
                             (unsigned long)self.frameQueue.count, modeLabel, (long)self.projectFPS]];
}

- (void)applyCode:(NSString *)code atFrame:(NSInteger)frame timeSec:(CGFloat)sec {
    // Móc nối selector nhập code/preset của Video Star tại đây sau khi soi tên class
    NSLog(@"[VDSMenu] Frame %ld (%.2fs) -> Code: %@", (long)frame, sec, code);
}

- (void)applyImage:(UIImage *)image atFrame:(NSInteger)frame timeSec:(CGFloat)sec {
    // Móc nối selector chèn layer/ảnh của Video Star tại đây sau khi soi tên class
    NSLog(@"[VDSMenu] Frame %ld (%.2fs) -> Image size: %@", (long)frame, sec, NSStringFromCGSize(image.size));
}

- (void)dumpRuntimeClassesPreview {
    if (![self ensureKeyUnlockedOrPrompt]) return;

    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    NSMutableArray<NSString *> *matched = [NSMutableArray array];
    for (unsigned int i = 0; i < count; i++) {
        const char *cName = class_getName(classes[i]);
        NSString *name = [NSString stringWithUTF8String:cName ?: ""];
        if ([name containsString:@"Scene"] || [name containsString:@"Layer"] || [name containsString:@"QR"] || [name containsString:@"Preset"]) {
            [matched addObject:name];
            if (matched.count >= 25) break;
        }
    }
    free(classes);

    NSString *preview = matched.count > 0 ? [matched componentsJoinedByString:@"\n"] : @"Không tìm thấy tên class khớp từ khóa.";
    [self showSimpleAlert:@"Runtime Class Preview" message:preview];
}

- (void)showSimpleAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                    message:message
                                                             preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [[self topMostViewController] presentViewController:alert animated:YES completion:nil];
}

@end

static void __attribute__((constructor)) vds_init(void) {
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification * _Nonnull note) {
        [[VDSModMenuManager sharedInstance] setupOverlay];
    }];
}

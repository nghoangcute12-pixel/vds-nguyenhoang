#import <UIKit/UIKit.h>
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <Vision/Vision.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const kVDSUnlockedKey = @"vds_nh_key_unlocked_v4";
static NSString *const kVDSSavedKeyValue = @"vds_nh_saved_key_v4";
static NSString *const kVDSValidLocalKey = @"VDS-SILVER-2026";

@interface VDSPassThroughWindow : UIWindow
@property (nonatomic, weak) UIView *floatingTarget;
@property (nonatomic, weak) UIView *menuTarget;
@end

@implementation VDSPassThroughWindow
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.floatingTarget && !self.floatingTarget.hidden) {
        CGPoint pBtn = [self convertPoint:point toView:self.floatingTarget];
        if ([self.floatingTarget pointInside:pBtn withEvent:event]) {
            return YES;
        }
    }
    if (self.menuTarget && !self.menuTarget.hidden) {
        CGPoint pMenu = [self convertPoint:point toView:self.menuTarget];
        if ([self.menuTarget pointInside:pMenu withEvent:event]) {
            return YES;
        }
    }
    return NO;
}
@end

@interface VDSFrameTask : NSObject
@property (nonatomic, assign) NSInteger frameIndex;
@property (nonatomic, assign) CGFloat timeSec;
@property (nonatomic, copy) NSString *qrText;
@property (nonatomic, strong) UIImage *frameImage;
@end

@implementation VDSFrameTask
@end

@interface VDSMenuController : NSObject <PHPickerViewControllerDelegate, UITextFieldDelegate>
@property (nonatomic, strong) VDSPassThroughWindow *overlayWindow;
@property (nonatomic, strong) UIButton *floatingBtn;
@property (nonatomic, strong) UIView *menuCard;
@property (nonatomic, strong) UIScrollView *bodyScroll;
@property (nonatomic, strong) UIButton *tabFeatureBtn;
@property (nonatomic, strong) UIButton *tabSettingBtn;
@property (nonatomic, strong) UITextField *keyField;
@property (nonatomic, strong) UILabel *keyBadgeLabel;
@property (nonatomic, strong) UILabel *statusPillLabel;

@property (nonatomic, assign) BOOL isOpen;
@property (nonatomic, assign) BOOL isUnlocked;
@property (nonatomic, assign) BOOL showGridHome;
@property (nonatomic, assign) NSInteger targetFPS;
@property (nonatomic, strong) NSMutableArray<VDSFrameTask *> *tasks;
@property (nonatomic, assign) NSInteger pendingPickerPurpose;

+ (instancetype)shared;
- (void)startOverlay;
@end

@implementation VDSMenuController

+ (instancetype)shared {
    static VDSMenuController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[VDSMenuController alloc] init];
        inst.isUnlocked = [[NSUserDefaults standardUserDefaults] boolForKey:kVDSUnlockedKey];
        inst.showGridHome = YES;
        inst.targetFPS = 30;
        inst.tasks = [NSMutableArray array];
    });
    return inst;
}

- (UIColor *)bgDark {
    return [UIColor colorWithRed:0.08 green:0.05 blue:0.09 alpha:0.98];
}

- (UIColor *)cardDark {
    return [UIColor colorWithRed:0.14 green:0.09 blue:0.16 alpha:0.96];
}

- (UIColor *)pinkAccent {
    return [UIColor colorWithRed:0.96 green:0.66 blue:0.80 alpha:1.0];
}

- (UIColor *)borderRose {
    return [UIColor colorWithRed:0.68 green:0.42 blue:0.62 alpha:0.75];
}

- (UIImage *)generateFallbackArtSize:(CGSize)size {
    UIGraphicsBeginImageContextWithOptions(size, YES, 2.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    // Nền tím hồng đậm
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *cols = @[
        (id)[UIColor colorWithRed:0.14 green:0.07 blue:0.18 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.34 green:0.15 blue:0.32 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.09 green:0.05 blue:0.12 alpha:1.0].CGColor
    ];
    CGFloat locs[] = {0.0, 0.55, 1.0};
    CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cols, locs);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(size.width, size.height), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(space);

    // Vòng sáng sau đầu nhân vật
    CGFloat cx = size.width * 0.5;
    CGFloat cy = size.height * 0.44;
    CGFloat r = MIN(size.width, size.height) * 0.28;
    [[UIColor colorWithRed:0.86 green:0.72 blue:0.98 alpha:0.25] setFill];
    CGContextFillEllipseInRect(ctx, CGRectMake(cx - r * 1.2, cy - r * 1.2, r * 2.4, r * 2.4));

    // Tóc bạc phủ hai bên
    [[UIColor colorWithRed:0.86 green:0.88 blue:0.95 alpha:1.0] setFill];
    CGContextFillEllipseInRect(ctx, CGRectMake(cx - r * 1.05, cy - r * 0.95, r * 2.1, r * 2.05));

    // Khuôn mặt
    [[UIColor colorWithRed:0.98 green:0.91 blue:0.90 alpha:1.0] setFill];
    CGContextFillEllipseInRect(ctx, CGRectMake(cx - r * 0.72, cy - r * 0.65, r * 1.44, r * 1.45));

    // Mắt tím
    [[UIColor colorWithRed:0.55 green:0.25 blue:0.85 alpha:1.0] setFill];
    CGContextFillEllipseInRect(ctx, CGRectMake(cx - r * 0.42, cy - r * 0.12, r * 0.24, r * 0.24));
    CGContextFillEllipseInRect(ctx, CGRectMake(cx + r * 0.18, cy - r * 0.12, r * 0.24, r * 0.24));

    // Mái tóc bạc phía trước
    [[UIColor colorWithRed:0.92 green:0.93 blue:0.98 alpha:1.0] setFill];
    CGContextFillEllipseInRect(ctx, CGRectMake(cx - r * 0.85, cy - r * 1.05, r * 1.7, r * 0.75));

    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

- (UIImage *)loadUserArtwork {
    NSString *docDir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSArray<NSString *> *paths = @[
        [docDir stringByAppendingPathComponent:@"char_bg.jpg"],
        [docDir stringByAppendingPathComponent:@"char_bg.png"],
        [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"char_bg.jpg"],
        [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"char_bg.png"]
    ];
    for (NSString *p in paths) {
        UIImage *img = [UIImage imageWithContentsOfFile:p];
        if (img) return img;
    }
    UIImage *named = [UIImage imageNamed:@"char_bg.jpg"] ?: [UIImage imageNamed:@"char_bg"];
    if (named) return named;
    return [self generateFallbackArtSize:CGSizeMake(320, 160)];
}

- (UIViewController *)topVC {
    UIViewController *vc = self.overlayWindow.rootViewController;
    while (vc.presentedViewController) {
        vc = vc.presentedViewController;
    }
    return vc;
}

- (void)startOverlay {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.overlayWindow) return;

        UIWindowScene *scene = nil;
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if (s.activationState == UISceneActivationStateForegroundActive && [s isKindOfClass:[UIWindowScene class]]) {
                scene = (UIWindowScene *)s;
                break;
            }
        }

        self.overlayWindow = scene
            ? [[VDSPassThroughWindow alloc] initWithWindowScene:scene]
            : [[VDSPassThroughWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];

        self.overlayWindow.windowLevel = UIWindowLevelAlert + 50;
        self.overlayWindow.backgroundColor = [UIColor clearColor];

        UIViewController *root = [[UIViewController alloc] init];
        root.view.backgroundColor = [UIColor clearColor];
        self.overlayWindow.rootViewController = root;
        [self.overlayWindow makeKeyAndVisible];

        self.floatingBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        self.floatingBtn.frame = CGRectMake(16, 120, 46, 46);
        self.floatingBtn.backgroundColor = [self cardDark];
        self.floatingBtn.layer.cornerRadius = 23;
        self.floatingBtn.layer.borderWidth = 1.5;
        self.floatingBtn.layer.borderColor = [self pinkAccent].CGColor;
        [self.floatingBtn setTitle:@"VDS" forState:UIControlStateNormal];
        [self.floatingBtn setTitleColor:[self pinkAccent] forState:UIControlStateNormal];
        self.floatingBtn.titleLabel.font = [UIFont boldSystemFontOfSize:11.5];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragFloating:)];
        [self.floatingBtn addGestureRecognizer:pan];
        [self.floatingBtn addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
        [root.view addSubview:self.floatingBtn];

        [self buildMenuInView:root.view];
        self.overlayWindow.floatingTarget = self.floatingBtn;
        self.overlayWindow.menuTarget = self.menuCard;
    });
}

- (void)dragFloating:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    CGPoint d = [g translationInView:v.superview];
    CGPoint c = CGPointMake(v.center.x + d.x, v.center.y + d.y);
    CGFloat hw = v.bounds.size.width / 2.0;
    CGFloat hh = v.bounds.size.height / 2.0;
    CGSize sz = v.superview.bounds.size;
    c.x = MIN(MAX(c.x, hw + 6), sz.width - hw - 6);
    c.y = MIN(MAX(c.y, hh + 42), sz.height - hh - 30);
    v.center = c;
    [g setTranslation:CGPointZero inView:v.superview];
}

- (void)togglePanel {
    self.isOpen = !self.isOpen;
    self.menuCard.hidden = !self.isOpen;
}

- (void)buildMenuInView:(UIView *)parent {
    CGFloat w = MIN(parent.bounds.size.width - 28, 356);
    CGFloat h = MIN(parent.bounds.size.height - 96, 560);

    self.menuCard = [[UIView alloc] initWithFrame:CGRectMake((parent.bounds.size.width - w) / 2.0,
                                                            (parent.bounds.size.height - h) / 2.0,
                                                            w, h)];
    self.menuCard.backgroundColor = [self bgDark];
    self.menuCard.layer.cornerRadius = 20;
    self.menuCard.layer.borderWidth = 1.3;
    self.menuCard.layer.borderColor = [self borderRose].CGColor;
    self.menuCard.clipsToBounds = YES;
    self.menuCard.hidden = YES;

    UIView *topBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 58)];
    topBar.backgroundColor = [UIColor colorWithRed:0.11 green:0.07 blue:0.12 alpha:1.0];

    UIImageView *avatar = [[UIImageView alloc] initWithFrame:CGRectMake(14, 11, 36, 36)];
    avatar.image = [self loadUserArtwork];
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    avatar.clipsToBounds = YES;
    avatar.layer.cornerRadius = 18;
    avatar.layer.borderWidth = 1.0;
    avatar.layer.borderColor = [self pinkAccent].CGColor;
    [topBar addSubview:avatar];

    UILabel *brandLbl = [[UILabel alloc] initWithFrame:CGRectMake(58, 9, w - 136, 20)];
    brandLbl.text = @"NguyenHoang VDS";
    brandLbl.textColor = [UIColor whiteColor];
    brandLbl.font = [UIFont boldSystemFontOfSize:16];
    [topBar addSubview:brandLbl];

    self.statusPillLabel = [[UILabel alloc] initWithFrame:CGRectMake(58, 30, w - 136, 16)];
    self.statusPillLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    [self refreshKeyUI];
    [topBar addSubview:self.statusPillLabel];

    UIButton *homeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    homeBtn.frame = CGRectMake(w - 72, 14, 28, 28);
    homeBtn.backgroundColor = [self cardDark];
    homeBtn.layer.cornerRadius = 8;
    [homeBtn setTitle:@"⌂" forState:UIControlStateNormal];
    [homeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [homeBtn addTarget:self action:@selector(toggleGridHome) forControlEvents:UIControlEventTouchUpInside];
    [topBar addSubview:homeBtn];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(w - 38, 14, 28, 28);
    closeBtn.backgroundColor = [self cardDark];
    closeBtn.layer.cornerRadius = 8;
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [topBar addSubview:closeBtn];

    [self.menuCard addSubview:topBar];

    CGFloat tabW = (w - 36) / 2.0;
    self.tabFeatureBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.tabFeatureBtn.frame = CGRectMake(14, 62, tabW, 34);
    self.tabFeatureBtn.layer.cornerRadius = 10;
    self.tabFeatureBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.tabFeatureBtn setTitle:@"TÍNH NĂNG" forState:UIControlStateNormal];
    [self.tabFeatureBtn addTarget:self action:@selector(openFeatureTab) forControlEvents:UIControlEventTouchUpInside];

    self.tabSettingBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.tabSettingBtn.frame = CGRectMake(22 + tabW, 62, tabW, 34);
    self.tabSettingBtn.layer.cornerRadius = 10;
    self.tabSettingBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.tabSettingBtn setTitle:@"CÀI ĐẶT" forState:UIControlStateNormal];
    [self.tabSettingBtn addTarget:self action:@selector(openSettingTab) forControlEvents:UIControlEventTouchUpInside];

    [self.menuCard addSubview:self.tabFeatureBtn];
    [self.menuCard addSubview:self.tabSettingBtn];

    self.bodyScroll = [[UIScrollView alloc] initWithFrame:CGRectMake(14, 104, w - 28, h - 114)];
    self.bodyScroll.showsVerticalScrollIndicator = NO;
    [self.menuCard addSubview:self.bodyScroll];

    [self openFeatureTab];
    [parent addSubview:self.menuCard];
}

- (void)refreshKeyUI {
    if (self.isUnlocked) {
        self.statusPillLabel.text = @"● Đã kích hoạt Key";
        self.statusPillLabel.textColor = [UIColor colorWithRed:0.35 green:0.90 blue:0.65 alpha:1.0];
        self.keyBadgeLabel.text = @"Đã mở khóa • Key hợp lệ";
        self.keyBadgeLabel.textColor = [UIColor colorWithRed:0.35 green:0.90 blue:0.65 alpha:1.0];
    } else {
        self.statusPillLabel.text = @"● Yêu cầu nhập Key";
        self.statusPillLabel.textColor = [self pinkAccent];
        self.keyBadgeLabel.text = @"Đang khóa • Nhập Key để mở";
        self.keyBadgeLabel.textColor = [UIColor colorWithRed:0.98 green:0.55 blue:0.68 alpha:1.0];
    }
}

- (BOOL)checkKeyBeforeRun {
    if (self.isUnlocked) return YES;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Yêu Cầu Key"
                                                               message:@"Bạn chưa nhập đúng Key. Vào tab CÀI ĐẶT để kích hoạt Key trước khi dùng tính năng."
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Sang Cài Đặt"
                                        style:UIAlertActionStyleDefault
                                      handler:^(UIAlertAction * _Nonnull action) {
        [self openSettingTab];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [[self topVC] presentViewController:a animated:YES completion:nil];
    return NO;
}

- (void)toggleGridHome {
    self.showGridHome = !self.showGridHome;
    [self openFeatureTab];
}

- (void)clearBody {
    for (UIView *v in self.bodyScroll.subviews) {
        [v removeFromSuperview];
    }
}

- (void)openFeatureTab {
    self.tabFeatureBtn.backgroundColor = [self pinkAccent];
    [self.tabFeatureBtn setTitleColor:[UIColor colorWithRed:0.14 green:0.07 blue:0.12 alpha:1.0] forState:UIControlStateNormal];

    self.tabSettingBtn.backgroundColor = [self cardDark];
    [self.tabSettingBtn setTitleColor:[UIColor colorWithRed:0.78 green:0.72 blue:0.80 alpha:1.0] forState:UIControlStateNormal];

    [self clearBody];
    CGFloat w = self.bodyScroll.bounds.size.width;
    CGFloat y = 0;

    UIView *bannerBox = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 152)];
    bannerBox.backgroundColor = [self cardDark];
    bannerBox.layer.cornerRadius = 16;
    bannerBox.layer.borderWidth = 1.0;
    bannerBox.layer.borderColor = [self borderRose].CGColor;
    bannerBox.clipsToBounds = YES;

    UIImageView *bannerImg = [[UIImageView alloc] initWithFrame:bannerBox.bounds];
    bannerImg.image = [self loadUserArtwork];
    bannerImg.contentMode = UIViewContentModeScaleAspectFill;
    bannerImg.clipsToBounds = YES;
    [bannerBox addSubview:bannerImg];

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = bannerBox.bounds;
    grad.colors = @[
        (id)[UIColor clearColor].CGColor,
        (id)[UIColor colorWithRed:0.08 green:0.05 blue:0.09 alpha:0.82].CGColor
    ];
    [bannerBox.layer addSublayer:grad];

    UILabel *bannerCap = [[UILabel alloc] initWithFrame:CGRectMake(12, 124, w - 24, 20)];
    bannerCap.text = self.isUnlocked ? @"♡ VDS Menu • Đã mở khóa" : @"♡ VDS Menu • Chưa nhập Key";
    bannerCap.textAlignment = NSTextAlignmentCenter;
    bannerCap.textColor = [UIColor whiteColor];
    bannerCap.font = [UIFont boldSystemFontOfSize:12];
    [bannerBox addSubview:bannerCap];

    [self.bodyScroll addSubview:bannerBox];
    y += 162;

    if (self.showGridHome) {
        NSArray<NSDictionary *> *gridItems = @[
            @{@"icon": @"▶", @"title": @"Nhập lớp"},
            @{@"icon": @"QR", @"title": @"Quét QR"},
            @{@"icon": @"⚙", @"title": @"Cài đặt"},
            @{@"icon": @"★", @"title": @"Chia Frame"},
            @{@"icon": @"◆", @"title": @"Soi Class"},
            @{@"icon": @"?", @"title": @"Hướng dẫn"}
        ];

        CGFloat gap = 8;
        CGFloat itemW = (w - gap * 2) / 3.0;
        CGFloat itemH = 74;

        for (NSInteger i = 0; i < gridItems.count; i++) {
            NSInteger row = i / 3;
            NSInteger col = i % 3;
            UIButton *tile = [UIButton buttonWithType:UIButtonTypeCustom];
            tile.frame = CGRectMake(col * (itemW + gap), y + row * (itemH + gap), itemW, itemH);
            tile.backgroundColor = [self cardDark];
            tile.layer.cornerRadius = 14;
            tile.layer.borderWidth = 1.0;
            tile.layer.borderColor = [self borderRose].CGColor;
            tile.tag = i;

            UILabel *ic = [[UILabel alloc] initWithFrame:CGRectMake(0, 12, itemW, 24)];
            ic.text = gridItems[i][@"icon"];
            ic.textAlignment = NSTextAlignmentCenter;
            ic.textColor = [self pinkAccent];
            ic.font = [UIFont boldSystemFontOfSize:16];
            ic.userInteractionEnabled = NO;
            [tile addSubview:ic];

            UILabel *lb = [[UILabel alloc] initWithFrame:CGRectMake(4, 40, itemW - 8, 22)];
            lb.text = gridItems[i][@"title"];
            lb.textAlignment = NSTextAlignmentCenter;
            lb.textColor = [UIColor whiteColor];
            lb.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
            lb.userInteractionEnabled = NO;
            [tile addSubview:lb];

            [tile addTarget:self action:@selector(onGridTileTap:) forControlEvents:UIControlEventTouchUpInside];
            [self.bodyScroll addSubview:tile];
        }

        y += itemH * 2 + gap + 12;

        UIButton *allBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        allBtn.frame = CGRectMake(0, y, w, 28);
        [allBtn setTitle:@"Tất cả chức năng ›" forState:UIControlStateNormal];
        [allBtn setTitleColor:[UIColor colorWithRed:0.82 green:0.75 blue:0.86 alpha:1.0] forState:UIControlStateNormal];
        allBtn.titleLabel.font = [UIFont systemFontOfSize:12];
        [allBtn addTarget:self action:@selector(toggleGridHome) forControlEvents:UIControlEventTouchUpInside];
        [self.bodyScroll addSubview:allBtn];
        y += 34;
    } else {
        [self.bodyScroll addSubview:[self makeFeatureRow:@"Nhập Lớp / Ảnh Theo Frame"
                                                   badge:@"Multi-Layer"
                                                    desc:@"Hỏi chọn Thư viện hoặc Ảnh sẵn, xếp thứ tự theo khung hình."
                                                       y:y
                                                  action:@selector(askImageSourceAndRun)]];
        y += 86;

        [self.bodyScroll addSubview:[self makeFeatureRow:@"Quét & Nhập Mã QR Theo Frame"
                                                   badge:@"Vision QR"
                                                    desc:@"Chọn ảnh chứa mã QR để đọc nội dung và xếp theo từng frame."
                                                       y:y
                                                  action:@selector(pickQRImages)]];
        y += 86;

        [self.bodyScroll addSubview:[self makeFeatureRow:@"Chia Khung Hình Từ Video"
                                                   badge:@"AVFoundation"
                                                    desc:@"Chọn video để tách mốc thời gian & khung hình theo FPS."
                                                       y:y
                                                  action:@selector(pickVideoToSplitFrames)]];
        y += 86;

        [self.bodyScroll addSubview:[self makeFeatureRow:@"Soi Class & Method Video Star"
                                                   badge:@"Runtime Scan"
                                                    desc:@"Dò tên class/hàm liên quan Scene, Layer, QR, Preset trong app."
                                                       y:y
                                                  action:@selector(scanVideoStarRuntime)]];
        y += 86;
    }

    self.bodyScroll.contentSize = CGSizeMake(w, y + 10);
}

- (UIView *)makeFeatureRow:(NSString *)title
                     badge:(NSString *)badge
                      desc:(NSString *)desc
                         y:(CGFloat)y
                    action:(SEL)action {
    CGFloat w = self.bodyScroll.bounds.size.width;
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 78)];
    box.backgroundColor = [self cardDark];
    box.layer.cornerRadius = 14;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = [self borderRose].CGColor;

    UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 10, w - 120, 20)];
    tLbl.text = title;
    tLbl.textColor = [UIColor whiteColor];
    tLbl.font = [UIFont boldSystemFontOfSize:14];
    [box addSubview:tLbl];

    UILabel *bLbl = [[UILabel alloc] initWithFrame:CGRectMake(w - 102, 11, 88, 18)];
    bLbl.text = badge;
    bLbl.textAlignment = NSTextAlignmentRight;
    bLbl.textColor = [self pinkAccent];
    bLbl.font = [UIFont boldSystemFontOfSize:10.5];
    [box addSubview:bLbl];

    UILabel *dLbl = [[UILabel alloc] initWithFrame:CGRectMake(14, 32, w - 42, 36)];
    dLbl.text = desc;
    dLbl.textColor = [UIColor colorWithRed:0.75 green:0.70 blue:0.78 alpha:1.0];
    dLbl.font = [UIFont systemFontOfSize:11.5];
    dLbl.numberOfLines = 2;
    [box addSubview:dLbl];

    UIButton *tapBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    tapBtn.frame = box.bounds;
    [tapBtn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [box addSubview:tapBtn];

    return box;
}

- (void)openSettingTab {
    self.tabSettingBtn.backgroundColor = [self pinkAccent];
    [self.tabSettingBtn setTitleColor:[UIColor colorWithRed:0.14 green:0.07 blue:0.12 alpha:1.0] forState:UIControlStateNormal];

    self.tabFeatureBtn.backgroundColor = [self cardDark];
    [self.tabFeatureBtn setTitleColor:[UIColor colorWithRed:0.78 green:0.72 blue:0.80 alpha:1.0] forState:UIControlStateNormal];

    [self clearBody];
    CGFloat w = self.bodyScroll.bounds.size.width;
    CGFloat y = 0;

    UIView *keyBox = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 126)];
    keyBox.backgroundColor = [self cardDark];
    keyBox.layer.cornerRadius = 14;
    keyBox.layer.borderWidth = 1.0;
    keyBox.layer.borderColor = [self borderRose].CGColor;

    UILabel *kTitle = [[UILabel alloc] initWithFrame:CGRectMake(12, 10, w - 130, 20)];
    kTitle.text = @"Xác Thực Key";
    kTitle.textColor = [UIColor whiteColor];
    kTitle.font = [UIFont boldSystemFontOfSize:14];
    [keyBox addSubview:kTitle];

    self.keyBadgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 30, w - 24, 16)];
    self.keyBadgeLabel.font = [UIFont boldSystemFontOfSize:11];
    [self refreshKeyUI];
    [keyBox addSubview:self.keyBadgeLabel];

    self.keyField = [[UITextField alloc] initWithFrame:CGRectMake(12, 50, w - 104, 32)];
    self.keyField.backgroundColor = [self bgDark];
    self.keyField.textColor = [UIColor whiteColor];
    self.keyField.placeholder = @"Nhập Key tại đây...";
    self.keyField.font = [UIFont systemFontOfSize:12.5];
    self.keyField.borderStyle = UITextBorderStyleRoundedRect;
    self.keyField.returnKeyType = UIReturnKeyDone;
    self.keyField.delegate = self;
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kVDSSavedKeyValue];
    if (saved.length > 0) self.keyField.text = saved;
    [keyBox addSubview:self.keyField];

    UIButton *okKeyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    okKeyBtn.frame = CGRectMake(w - 84, 50, 72, 32);
    okKeyBtn.backgroundColor = [self pinkAccent];
    okKeyBtn.layer.cornerRadius = 8;
    [okKeyBtn setTitle:@"Mở Key" forState:UIControlStateNormal];
    [okKeyBtn setTitleColor:[UIColor colorWithRed:0.14 green:0.07 blue:0.12 alpha:1.0] forState:UIControlStateNormal];
    okKeyBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [okKeyBtn addTarget:self action:@selector(activateKey) forControlEvents:UIControlEventTouchUpInside];
    [keyBox addSubview:okKeyBtn];

    UIButton *clearKeyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearKeyBtn.frame = CGRectMake(12, 88, w - 24, 28);
    [clearKeyBtn setTitle:@"Khóa lại Key" forState:UIControlStateNormal];
    [clearKeyBtn setTitleColor:[self pinkAccent] forState:UIControlStateNormal];
    clearKeyBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    [clearKeyBtn addTarget:self action:@selector(lockKey) forControlEvents:UIControlEventTouchUpInside];
    [keyBox addSubview:clearKeyBtn];

    [self.bodyScroll addSubview:keyBox];
    y += 136;

    UIView *infoBox = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 114)];
    infoBox.backgroundColor = [self cardDark];
    infoBox.layer.cornerRadius = 14;
    infoBox.layer.borderWidth = 1.0;
    infoBox.layer.borderColor = [self borderRose].CGColor;

    NSArray<NSArray<NSString *> *> *rows = @[
        @[@"Chế độ:", @"NguyenHoang VDS"],
        @[@"Xác thực:", self.isUnlocked ? @"Đã nhập Key" : @"Bắt buộc nhập Key"],
        @[@"FPS chuẩn:", [NSString stringWithFormat:@"%ld FPS", (long)self.targetFPS]],
        @[@"Hàng đợi:", [NSString stringWithFormat:@"%lu frame", (unsigned long)self.tasks.count]]
    ];
    for (NSInteger i = 0; i < rows.count; i++) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(14, 10 + i * 24, 90, 20)];
        l.text = rows[i][0];
        l.textColor = [UIColor colorWithRed:0.72 green:0.68 blue:0.76 alpha:1.0];
        l.font = [UIFont systemFontOfSize:12];
        [infoBox addSubview:l];

        UILabel *r = [[UILabel alloc] initWithFrame:CGRectMake(108, 10 + i * 24, w - 122, 20)];
        r.text = rows[i][1];
        r.textColor = [UIColor whiteColor];
        r.font = [UIFont boldSystemFontOfSize:12];
        [infoBox addSubview:r];
    }
    [self.bodyScroll addSubview:infoBox];
    y += 124;

    UIButton *resetPosBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    resetPosBtn.frame = CGRectMake(0, y, w, 38);
    resetPosBtn.backgroundColor = [self cardDark];
    resetPosBtn.layer.cornerRadius = 12;
    resetPosBtn.layer.borderWidth = 1.0;
    resetPosBtn.layer.borderColor = [self borderRose].CGColor;
    [resetPosBtn setTitle:@"◎  Đặt Lại Vị Trí Nút & Menu" forState:UIControlStateNormal];
    [resetPosBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    resetPosBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    [resetPosBtn addTarget:self action:@selector(resetLayout) forControlEvents:UIControlEventTouchUpInside];
    [self.bodyScroll addSubview:resetPosBtn];
    y += 48;

    self.bodyScroll.contentSize = CGSizeMake(w, y + 10);
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)activateKey {
    [self.keyField resignFirstResponder];
    NSString *input = [self.keyField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([input isEqualToString:kVDSValidLocalKey]) {
        self.isUnlocked = YES;
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kVDSUnlockedKey];
        [[NSUserDefaults standardUserDefaults] setObject:input forKey:kVDSSavedKeyValue];
        [self refreshKeyUI];
        [self popup:@"Thành Công" msg:@"Đã mở khóa đầy đủ tính năng VDS."];
    } else {
        self.isUnlocked = NO;
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kVDSUnlockedKey];
        [self refreshKeyUI];
        [self popup:@"Sai Key" msg:@"Key nhập chưa đúng, vui lòng kiểm tra lại."];
    }
}

- (void)lockKey {
    self.isUnlocked = NO;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kVDSUnlockedKey];
    [self refreshKeyUI];
}

- (void)resetLayout {
    self.floatingBtn.frame = CGRectMake(16, 120, 46, 46);
    CGSize p = self.menuCard.superview.bounds.size;
    self.menuCard.center = CGPointMake(p.width / 2.0, p.height / 2.0);
    [self popup:@"Đã Đặt Lại" msg:@"Đã đưa nút nổi và menu về vị trí mặc định."];
}

- (void)onGridTileTap:(UIButton *)btn {
    switch (btn.tag) {
        case 0:
            [self askImageSourceAndRun];
            break;
        case 1:
            [self pickQRImages];
            break;
        case 2:
            [self openSettingTab];
            break;
        case 3:
            [self pickVideoToSplitFrames];
            break;
        case 4:
            [self scanVideoStarRuntime];
            break;
        case 5:
            [self popup:@"Hướng Dẫn" msg:@"1. Vào CÀI ĐẶT nhập Key.\n2. Đóng menu (bấm X) để thao tác bình thường trong Video Star.\n3. Chọn Nhập lớp / Quét QR / Chia Frame theo nhu cầu."];
            break;
        default:
            break;
    }
}

- (void)askImageSourceAndRun {
    if (![self checkKeyBeforeRun]) return;

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn Nguồn Ảnh Theo Khung Hình"
                                                                  message:@"Bạn muốn chọn ảnh trong thư viện hay ảnh có sẵn theo khung hình?"
                                                           preferredStyle:UIAlertControllerStyleActionSheet];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Ảnh Trong Thư Viện"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction * _Nonnull action) {
        self.pendingPickerPurpose = 1;
        PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
        cfg.filter = [PHPickerFilter imagesFilter];
        cfg.selectionLimit = 0;
        PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
        picker.delegate = self;
        [[self topVC] presentViewController:picker animated:YES completion:nil];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Ảnh Có Sẵn Theo Khung Hình"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction * _Nonnull action) {
        NSString *doc = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        NSString *dir = [doc stringByAppendingPathComponent:@"VDSPresets"];
        NSArray<NSString *> *files = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil] sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
        [self.tasks removeAllObjects];
        NSInteger idx = 0;
        for (NSString *f in files) {
            NSString *ext = f.pathExtension.lowercaseString;
            if ([ext isEqualToString:@"jpg"] || [ext isEqualToString:@"jpeg"] || [ext isEqualToString:@"png"]) {
                UIImage *img = [UIImage imageWithContentsOfFile:[dir stringByAppendingPathComponent:f]];
                if (img) {
                    VDSFrameTask *t = [[VDSFrameTask alloc] init];
                    t.frameIndex = idx;
                    t.timeSec = (CGFloat)idx / (CGFloat)MAX(self.targetFPS, 1);
                    t.frameImage = img;
                    [self.tasks addObject:t];
                    idx++;
                }
            }
        }
        if (self.tasks.count == 0) {
            [self popup:@"Chưa Có Ảnh Sẵn" msg:@"Hãy chép ảnh vào thư mục Documents/VDSPresets của app."];
        } else {
            [self popup:@"Đã Xếp Hàng Khung Hình" msg:[NSString stringWithFormat:@"Đã nạp %lu ảnh khung hình sẵn.", (unsigned long)self.tasks.count]];
        }
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [[self topVC] presentViewController:sheet animated:YES completion:nil];
}

- (void)pickQRImages {
    if (![self checkKeyBeforeRun]) return;
    self.pendingPickerPurpose = 2;
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.filter = [PHPickerFilter imagesFilter];
    cfg.selectionLimit = 0;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    picker.delegate = self;
    [[self topVC] presentViewController:picker animated:YES completion:nil];
}

- (void)pickVideoToSplitFrames {
    if (![self checkKeyBeforeRun]) return;
    self.pendingPickerPurpose = 3;
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.filter = [PHPickerFilter videosFilter];
    cfg.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    picker.delegate = self;
    [[self topVC] presentViewController:picker animated:YES completion:nil];
}

- (void)decodeQRFromImage:(UIImage *)img completion:(void(^)(NSString *decoded))completion {
    CGImageRef cgImg = img.CGImage;
    if (!cgImg) {
        completion(@"");
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        VNDetectBarcodesRequest *req = [[VNDetectBarcodesRequest alloc] initWithCompletionHandler:^(VNRequest * _Nonnull request, NSError * _Nullable error) {
            NSMutableArray<NSString *> *vals = [NSMutableArray array];
            for (VNBarcodeObservation *obs in request.results) {
                if (obs.payloadStringValue.length > 0) {
                    [vals addObject:obs.payloadStringValue];
                }
            }
            NSString *joined = vals.count > 0 ? [vals componentsJoinedByString:@" | "] : @"[Không đọc được QR]";
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(joined);
            });
        }];
        req.symbologies = @[VNBarcodeSymbologyQR];
        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:cgImg options:@{}];
        [handler performRequests:@[req] error:nil];
    });
}

- (void)splitVideoIntoFrameMarks:(NSURL *)videoURL {
    AVAsset *asset = [AVAsset assetWithURL:videoURL];
    Float64 duration = CMTimeGetSeconds(asset.duration);
    if (isnan(duration) || duration <= 0) {
        [self popup:@"Lỗi Video" msg:@"Không đọc được độ dài video đã chọn."];
        return;
    }

    [self.tasks removeAllObjects];
    CGFloat stepSec = 0.5;
    NSInteger idx = 0;
    for (CGFloat tSec = 0; tSec < duration && idx < 120; tSec += stepSec) {
        VDSFrameTask *task = [[VDSFrameTask alloc] init];
        task.frameIndex = (NSInteger)llround(tSec * self.targetFPS);
        task.timeSec = tSec;
        [self.tasks addObject:task];
        idx++;
    }

    [self popup:@"Đã Chia Khung Hình"
            msg:[NSString stringWithFormat:@"Video dài %.1fs -> tạo %lu mốc khung hình (chuẩn %ld FPS).",
                 duration, (unsigned long)self.tasks.count, (long)self.targetFPS]];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (results.count == 0) return;

    if (self.pendingPickerPurpose == 3) {
        NSItemProvider *provider = results.firstObject.itemProvider;
        NSString *movieType = UTTypeMovie.identifier;
        if ([provider hasItemConformingToTypeIdentifier:movieType]) {
            [provider loadFileRepresentationForTypeIdentifier:movieType completionHandler:^(NSURL * _Nullable url, NSError * _Nullable error) {
                if (!url) return;
                NSURL *tmpCopy = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"vds_split_%@", url.lastPathComponent]]];
                [[NSFileManager defaultManager] removeItemAtURL:tmpCopy error:nil];
                [[NSFileManager defaultManager] copyItemAtURL:url toURL:tmpCopy error:nil];
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self splitVideoIntoFrameMarks:tmpCopy];
                });
            }];
        }
        return;
    }

    [self.tasks removeAllObjects];
    dispatch_group_t group = dispatch_group_create();
    NSMutableArray<UIImage *> *imgs = [NSMutableArray arrayWithCapacity:results.count];
    for (NSUInteger i = 0; i < results.count; i++) [imgs addObject:[UIImage new]];

    for (NSUInteger i = 0; i < results.count; i++) {
        NSItemProvider *provider = results[i].itemProvider;
        if ([provider canLoadObjectOfClass:[UIImage class]]) {
            dispatch_group_enter(group);
            [provider loadObjectOfClass:[UIImage class] completionHandler:^(__kindof id<NSItemProviderReading>  _Nullable object, NSError * _Nullable error) {
                if ([object isKindOfClass:[UIImage class]]) {
                    @synchronized (imgs) {
                        imgs[i] = (UIImage *)object;
                    }
                }
                dispatch_group_leave(group);
            }];
        }
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (self.pendingPickerPurpose == 1) {
            NSInteger idx = 0;
            for (UIImage *im in imgs) {
                if (im.size.width > 0) {
                    VDSFrameTask *t = [[VDSFrameTask alloc] init];
                    t.frameIndex = idx;
                    t.timeSec = (CGFloat)idx / (CGFloat)MAX(self.targetFPS, 1);
                    t.frameImage = im;
                    [self.tasks addObject:t];
                    idx++;
                }
            }
            [self popup:@"Đã Nạp Ảnh Theo Frame" msg:[NSString stringWithFormat:@"Đã xếp %lu khung hình ảnh.", (unsigned long)self.tasks.count]];
        } else if (self.pendingPickerPurpose == 2) {
            NSMutableArray<NSString *> *decodedList = [NSMutableArray array];
            dispatch_group_t qrGroup = dispatch_group_create();
            for (NSUInteger i = 0; i < imgs.count; i++) {
                UIImage *im = imgs[i];
                if (im.size.width <= 0) continue;
                dispatch_group_enter(qrGroup);
                [self decodeQRFromImage:im completion:^(NSString *decoded) {
                    VDSFrameTask *t = [[VDSFrameTask alloc] init];
                    t.frameIndex = (NSInteger)i;
                    t.timeSec = (CGFloat)i / (CGFloat)MAX(self.targetFPS, 1);
                    t.qrText = decoded;
                    @synchronized (self.tasks) {
                        [self.tasks addObject:t];
                        [decodedList addObject:[NSString stringWithFormat:@"F%lu: %@", (unsigned long)i, decoded]];
                    }
                    dispatch_group_leave(qrGroup);
                }];
            }
            dispatch_group_notify(qrGroup, dispatch_get_main_queue(), ^{
                NSString *summary = decodedList.count > 0 ? [decodedList componentsJoinedByString:@"\n"] : @"Không có QR hợp lệ.";
                [self popup:@"Kết Quả Quét QR" msg:summary];
            });
        }
    });
}

- (void)scanVideoStarRuntime {
    if (![self checkKeyBeforeRun]) return;

    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    NSMutableArray<NSString *> *found = [NSMutableArray array];
    NSArray<NSString *> *keywords = @[@"Scene", @"Layer", @"Preset", @"QR", @"Timeline", @"Keyframe", @"VideoStar"];

    for (unsigned int i = 0; i < count; i++) {
        const char *cname = class_getName(classes[i]);
        NSString *name = [NSString stringWithUTF8String:cname ?: ""];
        if ([name hasPrefix:@"_"] || [name hasPrefix:@"NS"] || [name hasPrefix:@"UI"] || [name hasPrefix:@"CA"] || [name hasPrefix:@"VN"] || [name hasPrefix:@"AV"]) {
            continue;
        }
        for (NSString *kw in keywords) {
            if ([name containsString:kw]) {
                [found addObject:name];
                break;
            }
        }
        if (found.count >= 30) break;
    }
    free(classes);

    NSString *msg = found.count > 0
        ? [found componentsJoinedByString:@"\n"]
        : @"Không tìm thấy class khớp từ khóa trên bản app này.";
    [self popup:@"Class Runtime Video Star" msg:msg];
}

- (void)popup:(NSString *)title msg:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
                                                               message:msg
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [[self topVC] presentViewController:a animated:YES completion:nil];
}

@end

static void __attribute__((constructor)) nh_vds_entry(void) {
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification * _Nonnull note) {
        [[VDSMenuController shared] startOverlay];
    }];
}

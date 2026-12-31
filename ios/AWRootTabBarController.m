#import "AWRootTabBarController.h"
#import "AWActivityViewController.h"
#import "AWLibraryViewController.h"
#import "AWRootViewController.h"
#import "AWTheme.h"
#import "AWWorkbenchViewController.h"

@implementation AWRootTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];
    [self configureTabBar];
    [self buildTabs];
}

- (void)configureTabBar {
    UITabBarAppearance *appearance = [UITabBarAppearance new];
    [appearance configureWithOpaqueBackground];
    appearance.backgroundColor = AWSurfaceColor();
    appearance.shadowColor = AWRuleColor();
    [self configureItemAppearance:appearance.stackedLayoutAppearance];
    [self configureItemAppearance:appearance.inlineLayoutAppearance];
    [self configureItemAppearance:appearance.compactInlineLayoutAppearance];
    self.tabBar.standardAppearance = appearance;
    self.tabBar.scrollEdgeAppearance = appearance;
    self.tabBar.tintColor = AWAmberColor();
    self.tabBar.unselectedItemTintColor = AWMutedColor();
}

- (void)configureItemAppearance:(UITabBarItemAppearance *)item {
    UIFont *normalFont = [UIFont systemFontOfSize:10.0 weight:UIFontWeightMedium];
    UIFont *selectedFont = [UIFont systemFontOfSize:10.0 weight:UIFontWeightSemibold];
    item.normal.iconColor = AWMutedColor();
    item.normal.titleTextAttributes = @{
        NSForegroundColorAttributeName : AWMutedColor(),
        NSFontAttributeName : normalFont
    };
    item.selected.iconColor = AWAmberColor();
    item.selected.titleTextAttributes = @{
        NSForegroundColorAttributeName : AWAmberColor(),
        NSFontAttributeName : selectedFont
    };
}

- (void)buildTabs {
    AWWorkbenchViewController *workbench = [AWWorkbenchViewController new];
    __weak typeof(self) weakSelf = self;
    workbench.openActivity = ^{
        typeof(self) self = weakSelf;
        if (self) self.selectedIndex = 3;
    };
    workbench.openSettings = ^{
        typeof(self) self = weakSelf;
        if (self) self.selectedIndex = 4;
    };

    AWLibraryViewController *recordings = [[AWLibraryViewController alloc] initWithMode:AWLibraryModeRecordings];
    AWLibraryViewController *actions = [[AWLibraryViewController alloc] initWithMode:AWLibraryModeActions];
    AWActivityViewController *activity = [[AWActivityViewController alloc] initWithStatus:@{}];
    AWRootViewController *settings = [AWRootViewController new];

    self.viewControllers = @[
        [self navigationForRoot:workbench title:@"工作台" symbol:@"square.grid.2x2"],
        [self navigationForRoot:recordings title:@"录音" symbol:@"waveform"],
        [self navigationForRoot:actions title:@"待办" symbol:@"checkmark.circle"],
        [self navigationForRoot:activity title:@"动态" symbol:@"arrow.up.circle"],
        [self navigationForRoot:settings title:@"设置" symbol:@"gearshape"],
    ];
}

- (UINavigationController *)navigationForRoot:(UIViewController *)root
                                        title:(NSString *)title
                                       symbol:(NSString *)symbol {
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:root];
    navigation.navigationBar.prefersLargeTitles = YES;
    AWApplyNavigationBarAppearance(navigation.navigationBar);
    navigation.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
                                                         image:AWIcon(symbol, 24, UIFontWeightRegular)
                                                 selectedImage:AWIcon(symbol, 24, UIFontWeightSemibold)];
    return navigation;
}

@end

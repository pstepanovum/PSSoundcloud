#import "../Utils.h"

// SoundCloud's AppUpdatePromptService reads a minimum supported version from remote config and,
// when the installed build is older, shows a blocking "Update required" alert whose only button
// opens the App Store. The home screen loads fine behind it, so this is a client-side nag, not a
// server block: suppressing the alert lets an older build keep working.
//
// The service builds a UIAlertController and presents it on its own dedicated UIWindow, so we must
// both dismiss the alert and hide that window, otherwise a blank full-screen window would be left
// swallowing touches.

// The force-update alert's title and message, resolved from SoundCloud's own localization bundle so
// the match holds in every language. Falls back to the English strings if the lookup comes up empty.
static NSString *PSILocalizedUpdateString(NSString *key, NSString *fallback) {
    static NSBundle *localizationBundle;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *path = [[NSBundle mainBundle].privateFrameworksPath stringByAppendingPathComponent:@"Middleware.framework/Localization.bundle"];
        localizationBundle = [NSBundle bundleWithPath:path];
    });

    NSString *value = [localizationBundle localizedStringForKey:key value:nil table:@"Localizable"];
    // localizedStringForKey: returns the key itself when nothing matches
    if (value.length == 0 || [value isEqualToString:key]) return fallback;

    return value;
}

static BOOL PSIIsForceUpdateAlert(UIAlertController *alert) {
    if (![alert isKindOfClass:[UIAlertController class]]) return NO;

    NSString *title = PSILocalizedUpdateString(@"update_alert.force_update.title", @"Update required");
    NSString *message = PSILocalizedUpdateString(@"update_alert.force_update.message",
        @"Please update to the latest version to continue using the app without any interruptions.");

    return [alert.title isEqualToString:title] || [alert.message isEqualToString:message];
}

static BOOL PSIShouldSuppress(UIAlertController *alert) {
    return [PSIUtils getBoolPref:@"hide_update_prompt"] && PSIIsForceUpdateAlert(alert);
}

%hook UIAlertController
- (void)viewWillAppear:(BOOL)animated {
    %orig;

    // Hide the alert before it draws, so nothing flashes on screen while we tear it down
    if (PSIShouldSuppress(self)) self.view.hidden = YES;
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (!PSIShouldSuppress(self)) return;

    PSILog(@"Suppressed the force-update alert");

    // self.view.window is the service's dedicated alert window; hide it once the alert is gone,
    // otherwise it stays up as a blank window on top of the app and blocks every touch.
    UIWindow *alertWindow = self.view.window;
    [self dismissViewControllerAnimated:NO completion:^{
        alertWindow.hidden = YES;
    }];
}
%end

#import <AppKit/AppKit.h>
#import <Sparkle/Sparkle.h>

// Accept only an update for this disposable test bundle on loopback.
@interface Driver : SPUStandardUserDriver
@end
@implementation Driver
- (void)showUpdateFoundWithAppcastItem:(SUAppcastItem *)item state:(SPUUserUpdateState *)state reply:(void (^)(SPUUserUpdateChoice))reply {
    if (![item.fileURL.host isEqual:@"127.0.0.1"] || ![item.versionString isEqual:@"2"]) exit(3);
    reply(SPUUserUpdateChoiceInstall);
}
- (void)showReadyToInstallAndRelaunch:(void (^)(SPUUserUpdateChoice))reply {
    NSLog(@"Extracted and verified");
    reply(SPUUserUpdateChoiceInstall);
}
- (void)showUpdaterError:(NSError *)error acknowledgement:(void (^)(void))acknowledge {
    NSLog(@"%@", error);
    exit(4);
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSBundle *bundle = NSBundle.mainBundle;
        if (![bundle.bundleIdentifier hasPrefix:@"org.example.TinyDictateTest."]) return 1;
        if ([[bundle objectForInfoDictionaryKey:@"CFBundleVersion"] isEqual:@"2"]) {
            NSString *path = [[bundle.bundlePath stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"relaunched"];
            if ([NSUserDefaults.standardUserDefaults boolForKey:@"testPreference"]) {
                [@"OK" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
            }
            [NSUserDefaults.standardUserDefaults removePersistentDomainForName:bundle.bundleIdentifier];
            return 0;
        }
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"testPreference"];
        Driver *driver = [[Driver alloc] initWithHostBundle:bundle delegate:nil];
        SPUUpdater *updater = [[SPUUpdater alloc] initWithHostBundle:bundle applicationBundle:bundle userDriver:driver delegate:nil];
        NSError *error = nil;
        if (![updater startUpdater:&error]) { NSLog(@"%@", error); return 2; }
        [updater checkForUpdates];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40*NSEC_PER_SEC),dispatch_get_main_queue(),^{ exit(5); });
        [NSApp run];
    }
    return 0;
}

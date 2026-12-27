// What only macOS can do for Leech: Touch ID, the Finder, and the app's own resources.
// Every function here returns at once; Touch ID answers later, through leech_gui_auth_poll.
#import <AppKit/AppKit.h>
#import <LocalAuthentication/LocalAuthentication.h>
#include <stdatomic.h>
#include <stdint.h>
#include <string.h>

// The same numbers as in native.blood.
enum { IDLE = 0, WAITING = 1, ALLOWED = 2, REFUSED = 3 };

static _Atomic int32_t answer = IDLE;
// Which request an answer belongs to, so a late answer to a cancelled one is ignored.
static _Atomic int64_t asked = 0;
static LAContext *context;

static int64_t copy_out(NSString *s, uint8_t *out, size_t cap) {
    const char *utf8 = s.fileSystemRepresentation;
    size_t n = strlen(utf8);
    if (n > cap) return -1;
    memcpy(out, utf8, n);
    return (int64_t)n;
}

// Contents/Resources of Leech.app, or -1 outside an app bundle.
int64_t leech_gui_resources(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSBundle *app = NSBundle.mainBundle;
        if (![app.bundlePath hasSuffix:@".app"]) return -1;
        return copy_out(app.resourcePath, out, cap);
    }
}

// Asks for Touch ID, or the login password where there is none. Returns 1 if the Mac is
// asking, or 0 if it can't ask at all.
int32_t leech_gui_auth_begin(const uint8_t *reason, size_t len) {
    @autoreleasepool {
        [context invalidate];
        context = [LAContext new];
        NSError *error;
        if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) {
            context = nil;
            return 0;
        }
        NSString *why = [[NSString alloc] initWithBytes:reason length:len encoding:NSUTF8StringEncoding];
        int64_t mine = atomic_fetch_add(&asked, 1) + 1;
        atomic_store(&answer, WAITING);
        [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:why ?: @"delete folders"
                          reply:^(BOOL fine, NSError *_) {
            if (atomic_load(&asked) == mine) atomic_store(&answer, fine ? ALLOWED : REFUSED);
        }];
        return 1;
    }
}

// What came of the last request since the last look: an answer is given once.
int32_t leech_gui_auth_poll(void) {
    int32_t now = atomic_load(&answer);
    if (now == ALLOWED || now == REFUSED) atomic_store(&answer, IDLE);
    return now;
}

void leech_gui_auth_cancel(void) {
    @autoreleasepool {
        atomic_fetch_add(&asked, 1);
        atomic_store(&answer, IDLE);
        [context invalidate];
        context = nil;
    }
}

int32_t leech_gui_open_trash(void) {
    @autoreleasepool {
        NSURL *trash = [NSFileManager.defaultManager URLForDirectory:NSTrashDirectory inDomain:NSUserDomainMask
                                                   appropriateForURL:nil create:NO error:nil];
        if (trash == nil) trash = [NSURL fileURLWithPath:[@"~/.Trash" stringByExpandingTildeInPath]];
        return [NSWorkspace.sharedWorkspace openURL:trash] ? 1 : 0;
    }
}

// Shows `path` selected in a Finder window.
int32_t leech_gui_reveal(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSString *p = [[NSString alloc] initWithBytes:path length:len encoding:NSUTF8StringEncoding];
        if (p == nil) return 0;
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:p]]];
        return 1;
    }
}

// 1 when the system is in Dark Mode, 0 in Light Mode. The app's appearance follows the
// system's, Auto included; the window's own is set by the app and doesn't count.
int32_t leech_gui_dark(void) {
    @autoreleasepool {
        NSAppearanceName n = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
        return [n isEqualToString:NSAppearanceNameDarkAqua] ? 1 : 0;
    }
}

int32_t leech_gui_reduce_motion(void) {
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion ? 1 : 0;
}

// Asks for a folder to scan, in the system's own panel. Returns its path's length, or -1 if
// none was chosen.
int32_t leech_gui_can_choose(void) { return 1; }

// About Leech, first in the app menu, as every Mac app has it: the standard panel, which
// shows the icon, the version and copyright from Info.plist, and Credits.html.
void leech_gui_add_about(void) {
    NSMenu *app = NSApp.mainMenu.itemArray.firstObject.submenu;
    if (app == nil || [app indexOfItemWithTitle:@"About Leech"] >= 0) return;
    NSMenuItem *about = [[NSMenuItem alloc] initWithTitle:@"About Leech" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    about.target = NSApp;
    [app insertItem:about atIndex:0];
    [app insertItem:[NSMenuItem separatorItem] atIndex:1];
}

void leech_gui_open_site(void) {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://github.com/mineiro/leech"]];
}

// The panel runs the app's events itself while it's up, so the window goes on drawing:
// begin waits for it, and poll hands over the folder chosen.
static NSString *chosen;

int32_t leech_gui_choose_begin(void) {
    @autoreleasepool {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.allowsMultipleSelection = NO;
        panel.prompt = @"Scan";
        panel.message = @"Choose a folder to look for build folders in.";
        chosen = ([panel runModal] == NSModalResponseOK && panel.URL != nil) ? panel.URL.path : nil;
        return 1;
    }
}

int64_t leech_gui_choose_poll(uint8_t *out, size_t cap) {
    NSString *path = chosen;
    chosen = nil;
    if (path == nil) return -1;
    return copy_out(path, out, cap);
}

// The disk `path` is on: its name, as the Finder shows it, and its size and free space in
// megabytes. Free space is what the Finder calls available, purgeable space included.
static NSDictionary *leech_volume(const uint8_t *path, size_t len) {
    NSString *p = [[NSString alloc] initWithBytes:path length:len encoding:NSUTF8StringEncoding];
    if (p == nil) return nil;
    NSArray *keys = @[ NSURLVolumeLocalizedNameKey, NSURLVolumeTotalCapacityKey, NSURLVolumeAvailableCapacityForImportantUsageKey, NSURLVolumeAvailableCapacityKey ];
    return [[NSURL fileURLWithPath:p] resourceValuesForKeys:keys error:nil];
}

int64_t leech_gui_disk_name(const uint8_t *path, size_t len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSString *name = leech_volume(path, len)[NSURLVolumeLocalizedNameKey];
        const char *s = name.UTF8String;
        if (s == NULL) return -1;
        size_t n = strlen(s);
        if (n > cap) return -1;
        memcpy(out, s, n);
        return (int64_t)n;
    }
}

int64_t leech_gui_disk_total_mb(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSNumber *t = leech_volume(path, len)[NSURLVolumeTotalCapacityKey];
        return t == nil ? -1 : (int64_t)(t.longLongValue / 1000000);
    }
}

int64_t leech_gui_disk_free_mb(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSDictionary *v = leech_volume(path, len);
        NSNumber *f = v[NSURLVolumeAvailableCapacityForImportantUsageKey];
        if (f == nil || f.longLongValue <= 0) f = v[NSURLVolumeAvailableCapacityKey];
        return f == nil ? -1 : (int64_t)(f.longLongValue / 1000000);
    }
}

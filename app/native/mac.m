// What only macOS can do for Leech: Touch ID, the Finder, and the app's own resources.
// Every function here returns at once; Touch ID answers later, through leech_gui_auth_poll.
#import <AppKit/AppKit.h>
#import <LocalAuthentication/LocalAuthentication.h>
#include <stdatomic.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <sys/stat.h>
#include <unistd.h>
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

// The running Dock tile is per user. Never modify the signed bundle or Finder icon.
@interface LeechDock : NSObject
@property(nonatomic, strong) NSMenu *menu;
@property(nonatomic, strong) NSImage *rest;
@property(nonatomic) BOOL resting;
@property(nonatomic, strong) NSPanel *panel;
@property(nonatomic, strong) NSImageView *preview;
@property(nonatomic, strong) NSStackView *picker;
@property(nonatomic, strong) NSTextField *caption;
- (void)apply;
- (void)showAbout:(id)sender;
@end

static LeechDock *dock;
static NSString *const dockKey = @"LeechDockIcon";

// Only the experiment installs this target. A generic host quit, including
// termination during logout, never sets the explicit menu request.
static BOOL menuQuit;
void leech_gui_install_quit(void) {
    NSMenu *app = NSApp.mainMenu.itemArray.firstObject.submenu;
    for (NSMenuItem *item in app.itemArray) {
        if (dock && [item.keyEquivalent isEqualToString:@"q"] &&
            item.keyEquivalentModifierMask == NSEventModifierFlagCommand) {
            item.target = dock;
            item.action = @selector(quitChange:);
            break;
        }
    }
}

int32_t leech_gui_explicit_quit(void) {
    BOOL requested = menuQuit;
    menuQuit = NO;
    return requested;
}

// Worker only. Verify the directory handles that renameatx_np will actually
// use, so replacing a parent path cannot redirect an accepted Put back.
static int move_parent(const uint8_t *path, size_t n, char *buf, const char **leaf,
                       uint64_t dev, uint64_t ino) {
    if (!n || n >= PATH_MAX || path[0] != '/' || memchr(path, 0, n)) return -1;
    memcpy(buf, path, n);
    buf[n] = 0;
    char *sep = strrchr(buf, '/');
    *leaf = sep + 1;
    if (!**leaf || !strcmp(*leaf, ".") || !strcmp(*leaf, "..")) return -1;
    *sep = 0;
    int fd = open(sep == buf ? "/" : buf, O_DIRECTORY | O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) || (uint64_t)st.st_dev != dev || st.st_ino != ino) {
        close(fd);
        return -1;
    }
    return fd;
}

int32_t leech_gui_move_folder(const uint8_t *from, size_t n, const uint8_t *to, size_t m,
                              uint64_t sd, uint64_t si, uint64_t dd, uint64_t di,
                              uint64_t dev, uint64_t ino) {
    char left[PATH_MAX], right[PATH_MAX];
    const char *source, *target;
    int src = move_parent(from, n, left, &source, sd, si);
    if (src < 0) return 0;
    int dst = move_parent(to, m, right, &target, dd, di);
    struct stat st;
    int ok = dst >= 0 && !fstatat(src, source, &st, AT_SYMLINK_NOFOLLOW)
        && S_ISDIR(st.st_mode) && (uint64_t)st.st_dev == dev && st.st_ino == ino
        && !renameatx_np(src, source, dst, target, RENAME_EXCL);
    if (dst >= 0) close(dst);
    close(src);
    return ok;
}

// A missing path is not evidence that we removed anything. Open the
// checked directory relative to its verified parent and keep both open
// through rmdir. Replacing a project cannot redirect this traversal.
static int remove_checked(int parent, const char *name, uint64_t dev, uint64_t ino,
                          unsigned depth, int *changed) {
    if (depth > 256) return 0;
    int fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return 0;
    struct stat st;
    if (fstat(fd, &st) || (uint64_t)st.st_dev != dev || st.st_ino != ino) {
        close(fd);
        return 0;
    }
    DIR *dir = fdopendir(fd);
    if (!dir) { close(fd); return 0; }
    fd = dirfd(dir);
    int ok = 0;
    for (;;) {
        errno = 0;
        struct dirent *e = readdir(dir);
        if (!e) {
            ok = !errno && !fstatat(parent, name, &st, AT_SYMLINK_NOFOLLOW)
                && (uint64_t)st.st_dev == dev && st.st_ino == ino
                && !unlinkat(parent, name, AT_REMOVEDIR);
            if (ok) *changed = 1;
            break;
        }
        const char *child = e->d_name;
        if (!strcmp(child, ".") || !strcmp(child, "..")) continue;
        if (fstatat(fd, child, &st, AT_SYMLINK_NOFOLLOW) || (uint64_t)st.st_dev != dev) break;
        if (S_ISDIR(st.st_mode)) {
            if (!remove_checked(fd, child, dev, st.st_ino, depth + 1, changed)) break;
        } else {
            if (unlinkat(fd, child, 0)) break;
            *changed = 1;
        }
    }
    closedir(dir);
    return ok;
}

int32_t leech_gui_remove_folder(const uint8_t *path, size_t n, uint64_t pd, uint64_t pi,
                                uint64_t dev, uint64_t ino) {
    char buf[PATH_MAX];
    const char *leaf;
    int parent = move_parent(path, n, buf, &leaf, pd, pi);
    if (parent < 0) return 0;
    int changed = 0;
    int ok = pd == dev && remove_checked(parent, leaf, dev, ino, 0, &changed);
    close(parent);
    return ok ? 1 : changed ? -1 : 0;
}

void leech_gui_wake_change(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined
            location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0
            context:nil subtype:0 data1:0 data2:0] atStart:NO];
    });
}

@implementation LeechDock
- (void)quitChange:(NSMenuItem *)sender {
    if (sender.target == self && sender.menu == NSApp.mainMenu.itemArray.firstObject.submenu)
        menuQuit = YES;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _menu = [[NSMenu alloc] initWithTitle:@"Dock Icon"];
    NSBundle *bundle = NSBundle.mainBundle;
    _rest = [bundle imageForResource:@"leech-rest"];
    for (NSString *name in @[@"Latch", @"Stopper", @"Bulb", @"Gauge", @"Classic"]) {
        NSString *path = [bundle pathForResource:name.lowercaseString ofType:@"png" inDirectory:@"alternates"];
        NSImage *image = path ? [[NSImage alloc] initWithContentsOfFile:path] : nil;
        if (!image && ![name isEqualToString:@"Latch"]) continue;
        NSMenuItem *item = [_menu addItemWithTitle:name action:@selector(choose:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = image;
        NSImage *preview = [image ?: NSApp.applicationIconImage copy];
        preview.size = NSMakeSize(32, 32);
        item.image = preview;
    }
    return self;
}
- (void)choose:(NSMenuItem *)item {
    [NSUserDefaults.standardUserDefaults setObject:item.title forKey:dockKey];
    [self apply];
}
- (void)apply {
    NSString *name = [NSUserDefaults.standardUserDefaults stringForKey:dockKey];
    NSMenuItem *selected = (name ? [_menu itemWithTitle:name] : nil) ?: _menu.itemArray.firstObject;
    for (NSMenuItem *item in _menu.itemArray)
        item.state = item == selected ? NSControlStateValueOn : NSControlStateValueOff;
    // nil restores the bundle icon. Only Latch has a second expression.
    NSImage *tile = selected.representedObject ?: (_resting ? _rest : nil);
    NSApp.applicationIconImage = tile;
    if (_panel) {
        for (NSButton *button in _picker.arrangedSubviews) {
            BOOL active = button.tag == [_menu indexOfItem:selected];
            button.layer.borderWidth = active ? 2 : 0;
            button.layer.borderColor = NSColor.controlAccentColor.CGColor;
            button.accessibilitySelected = active;
        }
        _caption.stringValue = [@"Dock icon: " stringByAppendingString:selected.title];
        _preview.image = tile ?: [NSBundle.mainBundle imageForResource:@"mascot"] ?: NSApp.applicationIconImage;
        _preview.accessibilityLabel = selected.title;
    }
}

- (void)pickIcon:(NSButton *)sender {
    [self choose:[_menu itemAtIndex:sender.tag]];
}

- (void)openLink:(NSButton *)sender {
    NSURL *url = sender.tag == 0 ? [NSURL URLWithString:@"https://github.com/mineiro/leech"]
               : sender.tag == 1 ? [NSURL URLWithString:@"https://github.com/anomalyco/blood"]
               : [NSBundle.mainBundle URLForResource:@"Licenses" withExtension:nil];
    if (url) [NSWorkspace.sharedWorkspace openURL:url];
}

static NSTextField *aboutLabel(NSString *text, CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.alignment = NSTextAlignmentCenter;
    return label;
}

- (NSPanel *)makePanel {
    NSBundle *bundle = NSBundle.mainBundle;
    NSString *version = [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *copyright = [bundle objectForInfoDictionaryKey:@"NSHumanReadableCopyright"];
    _preview = [NSImageView imageViewWithImage:NSApp.applicationIconImage];
    _preview.imageScaling = NSImageScaleProportionallyUpOrDown;
    [_preview.widthAnchor constraintEqualToConstant:128].active = YES;
    [_preview.heightAnchor constraintEqualToConstant:128].active = YES;
    NSTextField *title = aboutLabel(@"Leech", 26, NSFontWeightBold, NSColor.labelColor);
    NSTextField *build = aboutLabel(version ? [@"Version " stringByAppendingString:version] : @"Development build",
                                    12, NSFontWeightRegular, NSColor.secondaryLabelColor);
    NSTextField *summary = aboutLabel(@"Finds build folders you can rebuild\nand gives you the space back.",
                                      14, NSFontWeightRegular, NSColor.labelColor);
    summary.usesSingleLineMode = NO;
    summary.maximumNumberOfLines = 2;
    _caption = aboutLabel(@"Dock icon", 12, NSFontWeightMedium, NSColor.secondaryLabelColor);
    _picker = [NSStackView stackViewWithViews:@[]];
    _picker.spacing = 6;
    _picker.accessibilityLabel = @"Dock icon";
    for (NSInteger i = 0; i < _menu.numberOfItems; ++i) {
        NSMenuItem *item = [_menu itemAtIndex:i];
        NSImage *image = [item.image copy];
        image.size = NSMakeSize(54, 54);
        NSButton *button = [NSButton buttonWithImage:image target:self action:@selector(pickIcon:)];
        button.tag = i;
        button.bordered = NO;
        button.toolTip = item.title;
        button.accessibilityLabel = item.title;
        button.wantsLayer = YES;
        button.layer.cornerRadius = 13;
        [button.widthAnchor constraintEqualToConstant:56].active = YES;
        [button.heightAnchor constraintEqualToConstant:56].active = YES;
        [_picker addArrangedSubview:button];
    }
    NSStackView *links = [NSStackView stackViewWithViews:@[]];
    links.spacing = 12;
    for (NSString *text in @[@"GitHub", @"Built with Blood", @"Licenses"]) {
        NSButton *link = [NSButton buttonWithTitle:text target:self action:@selector(openLink:)];
        link.tag = links.arrangedSubviews.count;
        link.bordered = NO;
        link.font = [NSFont systemFontOfSize:12];
        link.contentTintColor = NSColor.linkColor;
        [links addArrangedSubview:link];
    }
    NSTextField *credit = aboutLabel(copyright ?: @"", 11, NSFontWeightRegular, NSColor.secondaryLabelColor);
    NSStackView *stack = [NSStackView stackViewWithViews:@[_preview, title, build, summary, _caption, _picker, links, credit]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeCenterX;
    stack.spacing = 6;
    [stack setCustomSpacing:2 afterView:title];
    [stack setCustomSpacing:14 afterView:build];
    [stack setCustomSpacing:22 afterView:summary];
    [stack setCustomSpacing:20 afterView:_picker];
    stack.edgeInsets = NSEdgeInsetsMake(20, 36, 24, 36);
    NSSize size = stack.fittingSize;
    size.width = MAX(size.width, 376);
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, size.width, size.height)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    panel.title = @"About Leech";
    panel.titleVisibility = NSWindowTitleHidden;
    panel.titlebarAppearsTransparent = YES;
    panel.movableByWindowBackground = YES;
    panel.releasedWhenClosed = NO;
    panel.contentView = stack;
    [panel center];
    return panel;
}

- (void)showAbout:(id)sender {
    if (!_panel) {
        _panel = [self makePanel];
        [self apply];
    }
    [_panel makeKeyAndOrderFront:sender];
}
@end

void leech_gui_rest(int32_t resting) {
    dock.resting = resting != 0;
    [dock apply];
}

// Both entry points use the same icon selection and preference.
void leech_gui_add_about(void) {
    NSMenu *app = NSApp.mainMenu.itemArray.firstObject.submenu;
    if (app == nil || [app indexOfItemWithTitle:@"About Leech"] >= 0) return;
    dock = [LeechDock new];
    NSMenuItem *about = [[NSMenuItem alloc] initWithTitle:@"About Leech" action:@selector(showAbout:) keyEquivalent:@""];
    about.target = dock;
    [app insertItem:about atIndex:0];
    [app insertItem:[NSMenuItem separatorItem] atIndex:1];
    NSMenuItem *icons = [app insertItemWithTitle:@"Dock Icon" action:nil keyEquivalent:@"" atIndex:1];
    icons.submenu = dock.menu;
    [dock apply];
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

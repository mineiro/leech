// The window and its system menus.
#import <AppKit/AppKit.h>
#include <stdint.h>
#include <string.h>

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

// The running Dock tile is per user. Never modify the signed bundle or Finder icon.
@interface LeechDock : NSObject
@property(nonatomic, strong) NSMenu *menu;
@property(nonatomic, strong) NSMenu *finishes;
@property(nonatomic, strong) NSPopUpButton *finishPicker;
@property(nonatomic) NSInteger iconIndex, finishIndex;
@property(nonatomic) BOOL dark, resting;
@property(nonatomic, strong) NSPanel *panel;
@property(nonatomic, strong) NSImageView *preview;
@property(nonatomic, strong) NSStackView *picker;
@property(nonatomic, strong) NSTextField *caption;
- (void)apply;
- (void)showAbout:(id)sender;
@end

static LeechDock *dock;
static NSString *const dockKey = @"LeechDockIcon";
static NSString *const finishKey = @"LeechDockFinish";

// The same order as icon_names and finish_names in icons.blood. Keep stored
// values independent of display names, in particular Blood · Cherry.
static NSArray<NSString *> *icons(void) {
    return @[@"Latch", @"Stopper", @"Bulb", @"Gauge", @"Classic"];
}
static NSArray<NSString *> *finishIDs(void) {
    return @[@"automatic", @"light", @"dark", @"blood", @"rose"];
}
static NSArray<NSString *> *finishTitles(void) {
    return @[@"Automatic", @"Light", @"Dark", @"Blood · Cherry", @"Rose"];
}
static NSInteger preference(NSString *key, NSArray<NSString *> *values) {
    NSString *value = [NSUserDefaults.standardUserDefaults stringForKey:key];
    NSUInteger i = value ? [values indexOfObject:value] : NSNotFound;
    return i == NSNotFound ? 0 : (NSInteger)i;
}
static NSImage *dockImage(NSString *name, NSString *finish, BOOL resting, BOOL small) {
    NSString *file = [NSString stringWithFormat:@"%@-%@-%@", name.lowercaseString, finish,
                      resting ? @"resting" : @"awake"];
    NSSize size = small ? NSMakeSize(32, 32) : NSMakeSize(512, 512);
    NSImage *image = [[NSImage alloc] initWithSize:size];
    for (NSString *dir in (small ? @[@"dock/128"] : @[@"dock", @"dock/128", @"dock/64", @"dock/32", @"dock/16"])) {
        NSString *path = [NSBundle.mainBundle pathForResource:file ofType:@"png" inDirectory:dir];
        if (!path && ![NSBundle.mainBundle.bundlePath hasSuffix:@".app"]) {
            NSString *override = NSProcessInfo.processInfo.environment[@"LEECH_ASSETS"] ?: @"";
            for (NSString *root in @[override, @"assets/icons", @"../assets/icons"]) {
                if (!root.length) continue;
                NSString *candidate = [NSString stringWithFormat:@"%@/%@/%@.png", root, dir, file];
                if ([NSFileManager.defaultManager fileExistsAtPath:candidate]) { path = candidate; break; }
            }
        }
        NSImageRep *rep = path ? [NSBitmapImageRep imageRepWithContentsOfFile:path] : nil;
        if (!rep) return nil;
        rep.size = size;
        [image addRepresentation:rep];
    }
    return image;
}

// Termination during logout never sets the explicit menu request.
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
    _iconIndex = preference(dockKey, icons());
    _finishIndex = preference(finishKey, finishIDs());
    _dark = leech_gui_dark() == 1;
    _menu = [[NSMenu alloc] initWithTitle:@"Dock Icon"];
    for (NSString *name in icons()) {
        NSMenuItem *item = [_menu addItemWithTitle:name action:@selector(choose:) keyEquivalent:@""];
        item.target = self;
        item.tag = _menu.numberOfItems - 1;
    }
    _finishes = [[NSMenu alloc] initWithTitle:@"Finish"];
    for (NSString *title in finishTitles()) {
        NSMenuItem *item = [_finishes addItemWithTitle:title action:@selector(chooseFinish:) keyEquivalent:@""];
        item.target = self;
        item.tag = _finishes.numberOfItems - 1;
    }
    [_menu addItem:NSMenuItem.separatorItem];
    [_menu addItemWithTitle:@"Finish" action:nil keyEquivalent:@""].submenu = _finishes;
    return self;
}
- (void)choose:(NSMenuItem *)item {
    _iconIndex = item.tag;
    [NSUserDefaults.standardUserDefaults setObject:icons()[_iconIndex] forKey:dockKey];
    [self apply];
}
- (void)chooseFinish:(NSMenuItem *)item {
    _finishIndex = item.tag;
    [NSUserDefaults.standardUserDefaults setObject:finishIDs()[_finishIndex] forKey:finishKey];
    [self apply];
}
- (void)pickFinish:(NSPopUpButton *)sender {
    [self chooseFinish:[_finishes itemAtIndex:sender.indexOfSelectedItem]];
}
- (NSInteger)resolvedFinish {
    return _finishIndex ?: (_dark ? 2 : 1);
}
- (void)apply {
    NSString *name = icons()[_iconIndex];
    NSString *finish = finishIDs()[self.resolvedFinish];
    NSInteger count = icons().count;
    for (NSInteger i = 0; i < count; ++i) {
        NSMenuItem *item = [_menu itemAtIndex:i];
        item.state = i == _iconIndex ? NSControlStateValueOn : NSControlStateValueOff;
        if (![item.representedObject isEqual:finish]) {
            item.image = dockImage(item.title, finish, NO, YES);
            item.representedObject = finish;
        }
    }
    for (NSMenuItem *item in _finishes.itemArray)
        item.state = item.tag == _finishIndex ? NSControlStateValueOn : NSControlStateValueOff;
    // Leave the live system icon in charge whenever it can show this choice.
    BOOL systemAppearance = !_dark;
    if (@available(macOS 26.0, *)) systemAppearance = YES;
    BOOL useBundle = systemAppearance && !_resting && !_iconIndex && !_finishIndex;
    NSImage *tile = (!useBundle || _panel) ? dockImage(name, finish, _resting, NO) : nil;
    NSApp.applicationIconImage = useBundle ? nil : tile;
    if (_panel) {
        for (NSButton *button in _picker.arrangedSubviews) {
            BOOL active = button.tag == _iconIndex;
            NSImage *image = [[_menu itemAtIndex:button.tag].image copy];
            image.size = NSMakeSize(54, 54);
            button.image = image;
            button.layer.borderWidth = active ? 2 : 0;
            button.layer.borderColor = NSColor.controlAccentColor.CGColor;
            button.accessibilitySelected = active;
        }
        [_finishPicker selectItemAtIndex:_finishIndex];
        _caption.stringValue = [@"Dock icon: " stringByAppendingString:name];
        _preview.image = tile ?: NSApp.applicationIconImage;
        _preview.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@", name,
            finishTitles()[self.resolvedFinish], _resting ? @"resting" : @"awake"];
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
    for (NSInteger i = 0; i < (NSInteger)icons().count; ++i) {
        NSMenuItem *item = [_menu itemAtIndex:i];
        NSButton *button = [NSButton buttonWithImage:item.image ?: NSApp.applicationIconImage target:self action:@selector(pickIcon:)];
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
    _finishPicker = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [_finishPicker addItemsWithTitles:finishTitles()];
    _finishPicker.target = self;
    _finishPicker.action = @selector(pickFinish:);
    _finishPicker.accessibilityLabel = @"Finish";
    NSTextField *finishLabel = aboutLabel(@"Finish", 13, NSFontWeightRegular, NSColor.labelColor);
    NSStackView *finishRow = [NSStackView stackViewWithViews:@[finishLabel, _finishPicker]];
    finishRow.alignment = NSLayoutAttributeCenterY;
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
    NSStackView *stack = [NSStackView stackViewWithViews:@[_preview, title, build, summary, _caption, _picker, finishRow, links, credit]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeCenterX;
    stack.spacing = 6;
    [stack setCustomSpacing:2 afterView:title];
    [stack setCustomSpacing:14 afterView:build];
    [stack setCustomSpacing:22 afterView:summary];
    [stack setCustomSpacing:10 afterView:_picker];
    [stack setCustomSpacing:20 afterView:finishRow];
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

// Pass the resolved pair to the sidebar. No image work on an unchanged frame.
int32_t leech_gui_dock(int32_t resting, int32_t dark) {
    if (!dock) return -1;
    if (dock.resting != resting || dock.dark != dark) {
        @autoreleasepool {
            dock.resting = resting;
            dock.dark = dark;
            [dock apply];
        }
    }
    return (int32_t)((dock.resolvedFinish - 1) * 5 + dock.iconIndex);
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

// What the Finder calls available, purgeable space included.
int64_t leech_gui_disk_free_mb(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSString *p = [[NSString alloc] initWithBytes:path length:len encoding:NSUTF8StringEncoding];
        if (p == nil) return -1;
        NSArray *keys = @[ NSURLVolumeAvailableCapacityForImportantUsageKey, NSURLVolumeAvailableCapacityKey ];
        NSDictionary *v = [[NSURL fileURLWithPath:p] resourceValuesForKeys:keys error:nil];
        NSNumber *f = v[NSURLVolumeAvailableCapacityForImportantUsageKey];
        if (f == nil || f.longLongValue <= 0) f = v[NSURLVolumeAvailableCapacityKey];
        return f == nil ? -1 : (int64_t)(f.longLongValue / 1000000);
    }
}

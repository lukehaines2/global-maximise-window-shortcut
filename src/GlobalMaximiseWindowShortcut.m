#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>

static const OSType HotKeySignature = 'GMWS';
static const UInt32 HotKeyIdentifier = 1;
static const CGFloat FrameTolerance = 2.0;
static CFStringRef const FullScreenAttribute = CFSTR("AXFullScreen");

static void LogMessage(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

static void LogMessage(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSString *message = [[NSString alloc] initWithFormat:format
                                               arguments:arguments];
    va_end(arguments);
    NSLog(@"%@", message);

    NSString *logDirectory =
        [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs"];
    NSString *logPath = [logDirectory
        stringByAppendingPathComponent:@"GlobalMaximiseWindowShortcut.log"];
    [NSFileManager.defaultManager createDirectoryAtPath:logDirectory
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:nil];
    if (![NSFileManager.defaultManager fileExistsAtPath:logPath]) {
        [NSFileManager.defaultManager createFileAtPath:logPath
                                             contents:nil
                                           attributes:nil];
    }

    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], message];
    NSFileHandle *logFile = [NSFileHandle fileHandleForWritingAtPath:logPath];
    [logFile seekToEndOfFile];
    [logFile writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [logFile closeFile];
}

static CGFloat IntersectionArea(CGRect first, CGRect second) {
    CGRect intersection = CGRectIntersection(first, second);
    if (CGRectIsNull(intersection) || CGRectIsEmpty(intersection)) {
        return 0.0;
    }
    return intersection.size.width * intersection.size.height;
}

static NSUInteger BestScreenIndex(CGRect windowFrame,
                                  NSArray<NSValue *> *screenFrames) {
    NSUInteger bestIndex = NSNotFound;
    CGFloat bestArea = -1.0;

    for (NSUInteger index = 0; index < screenFrames.count; index++) {
        CGRect screenFrame = screenFrames[index].rectValue;
        CGFloat area = IntersectionArea(windowFrame, screenFrame);
        if (area > bestArea) {
            bestArea = area;
            bestIndex = index;
        }
    }

    if (bestArea > 0.0 || screenFrames.count == 0) {
        return bestIndex;
    }

    CGPoint centre = CGPointMake(CGRectGetMidX(windowFrame),
                                 CGRectGetMidY(windowFrame));
    CGFloat bestDistance = CGFLOAT_MAX;
    for (NSUInteger index = 0; index < screenFrames.count; index++) {
        CGRect screenFrame = screenFrames[index].rectValue;
        CGPoint screenCentre = CGPointMake(CGRectGetMidX(screenFrame),
                                           CGRectGetMidY(screenFrame));
        CGFloat deltaX = centre.x - screenCentre.x;
        CGFloat deltaY = centre.y - screenCentre.y;
        CGFloat distance = (deltaX * deltaX) + (deltaY * deltaY);
        if (distance < bestDistance) {
            bestDistance = distance;
            bestIndex = index;
        }
    }
    return bestIndex;
}

static BOOL FramesAreEqual(CGRect first, CGRect second) {
    return fabs(first.origin.x - second.origin.x) <= FrameTolerance
        && fabs(first.origin.y - second.origin.y) <= FrameTolerance
        && fabs(first.size.width - second.size.width) <= FrameTolerance
        && fabs(first.size.height - second.size.height) <= FrameTolerance;
}

static NSArray<NSValue *> *VisibleScreenFramesInAXCoordinates(void) {
    NSArray<NSScreen *> *screens = NSScreen.screens;
    if (screens.count == 0) {
        return @[];
    }

    CGFloat primaryTop = NSMaxY(screens.firstObject.frame);
    NSMutableArray<NSValue *> *frames =
        [NSMutableArray arrayWithCapacity:screens.count];
    for (NSScreen *screen in screens) {
        NSRect visibleFrame = screen.visibleFrame;
        CGRect accessibilityFrame = CGRectMake(
            NSMinX(visibleFrame),
            primaryTop - NSMaxY(visibleFrame),
            NSWidth(visibleFrame),
            NSHeight(visibleFrame)
        );
        [frames addObject:[NSValue valueWithRect:accessibilityFrame]];
    }
    return frames;
}

static BOOL CopyWindowFrame(AXUIElementRef window, CGRect *frame) {
    CFTypeRef positionValue = NULL;
    CFTypeRef sizeValue = NULL;
    AXError positionError = AXUIElementCopyAttributeValue(
        window, kAXPositionAttribute, &positionValue
    );
    AXError sizeError = AXUIElementCopyAttributeValue(
        window, kAXSizeAttribute, &sizeValue
    );

    BOOL valid = positionError == kAXErrorSuccess
        && sizeError == kAXErrorSuccess
        && positionValue != NULL
        && sizeValue != NULL
        && CFGetTypeID(positionValue) == AXValueGetTypeID()
        && CFGetTypeID(sizeValue) == AXValueGetTypeID();

    CGPoint position = CGPointZero;
    CGSize size = CGSizeZero;
    if (valid) {
        valid = AXValueGetValue(positionValue, kAXValueCGPointType, &position)
            && AXValueGetValue(sizeValue, kAXValueCGSizeType, &size);
    }

    if (positionValue != NULL) {
        CFRelease(positionValue);
    }
    if (sizeValue != NULL) {
        CFRelease(sizeValue);
    }

    if (!valid) {
        return NO;
    }
    *frame = (CGRect){position, size};
    return YES;
}

static BOOL SetWindowFrame(AXUIElementRef window, CGRect frame,
                           BOOL restoring) {
    AXValueRef position = AXValueCreate(kAXValueCGPointType, &frame.origin);
    AXValueRef size = AXValueCreate(kAXValueCGSizeType, &frame.size);
    if (position == NULL || size == NULL) {
        if (position != NULL) {
            CFRelease(position);
        }
        if (size != NULL) {
            CFRelease(size);
        }
        return NO;
    }

    AXError firstError;
    AXError secondError;
    if (restoring) {
        firstError = AXUIElementSetAttributeValue(
            window, kAXSizeAttribute, size
        );
        secondError = AXUIElementSetAttributeValue(
            window, kAXPositionAttribute, position
        );
    } else {
        firstError = AXUIElementSetAttributeValue(
            window, kAXPositionAttribute, position
        );
        secondError = AXUIElementSetAttributeValue(
            window, kAXSizeAttribute, size
        );
    }
    CFRelease(position);
    CFRelease(size);
    return firstError == kAXErrorSuccess && secondError == kAXErrorSuccess;
}

static BOOL CopyBooleanAttribute(AXUIElementRef element,
                                 CFStringRef attribute,
                                 BOOL *value) {
    CFTypeRef attributeValue = NULL;
    AXError error = AXUIElementCopyAttributeValue(
        element, attribute, &attributeValue
    );
    if (error != kAXErrorSuccess || attributeValue == NULL
        || CFGetTypeID(attributeValue) != CFBooleanGetTypeID()) {
        if (attributeValue != NULL) {
            CFRelease(attributeValue);
        }
        return NO;
    }
    *value = CFBooleanGetValue(attributeValue);
    CFRelease(attributeValue);
    return YES;
}

static BOOL WindowCanBeResized(AXUIElementRef window) {
    Boolean positionSettable = false;
    Boolean sizeSettable = false;
    return AXUIElementIsAttributeSettable(
               window, kAXPositionAttribute, &positionSettable
           ) == kAXErrorSuccess
        && AXUIElementIsAttributeSettable(
               window, kAXSizeAttribute, &sizeSettable
           ) == kAXErrorSuccess
        && positionSettable
        && sizeSettable;
}

static id CopyFocusedWindowObject(void) {
    NSRunningApplication *application =
        NSWorkspace.sharedWorkspace.frontmostApplication;
    if (application == nil
        || application.processIdentifier == NSProcessInfo.processInfo.processIdentifier) {
        return nil;
    }

    AXUIElementRef appElement =
        AXUIElementCreateApplication(application.processIdentifier);
    if (appElement == NULL) {
        return nil;
    }

    CFTypeRef window = NULL;
    AXError error = AXUIElementCopyAttributeValue(
        appElement, kAXFocusedWindowAttribute, &window
    );
    CFRelease(appElement);
    if (error != kAXErrorSuccess || window == NULL
        || CFGetTypeID(window) != AXUIElementGetTypeID()) {
        if (window != NULL) {
            CFRelease(window);
        }
        return nil;
    }
    return CFBridgingRelease(window);
}

@interface WindowState : NSObject
@property(nonatomic, strong) id windowObject;
@property(nonatomic) CGRect previousFrame;
@property(nonatomic) CGRect maximisedFrame;
@end

@implementation WindowState
@end

@interface ShortcutController : NSObject
@property(nonatomic, strong) NSMutableArray<WindowState *> *windowStates;
@property(nonatomic) EventHotKeyRef hotKey;
- (BOOL)start;
- (void)toggleFocusedWindow;
@end

static OSStatus HandleHotKey(EventHandlerCallRef nextHandler,
                             EventRef event,
                             void *userData) {
    (void)nextHandler;
    EventHotKeyID identifier;
    OSStatus status = GetEventParameter(
        event,
        kEventParamDirectObject,
        typeEventHotKeyID,
        NULL,
        sizeof(identifier),
        NULL,
        &identifier
    );
    if (status == noErr
        && identifier.signature == HotKeySignature
        && identifier.id == HotKeyIdentifier) {
        LogMessage(@"Received global shortcut Command + Section");
        ShortcutController *controller =
            (__bridge ShortcutController *)userData;
        [controller toggleFocusedWindow];
    }
    return noErr;
}

@implementation ShortcutController

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _windowStates = [NSMutableArray array];
    }
    return self;
}

- (BOOL)start {
    EventTypeSpec eventType = {
        .eventClass = kEventClassKeyboard,
        .eventKind = kEventHotKeyPressed
    };
    OSStatus handlerStatus = InstallEventHandler(
        GetApplicationEventTarget(),
        HandleHotKey,
        1,
        &eventType,
        (__bridge void *)self,
        NULL
    );
    if (handlerStatus != noErr) {
        LogMessage(@"Could not install hotkey handler: %d", handlerStatus);
        return NO;
    }

    EventHotKeyID identifier = {
        .signature = HotKeySignature,
        .id = HotKeyIdentifier
    };
    OSStatus hotKeyStatus = RegisterEventHotKey(
        kVK_ISO_Section,
        cmdKey,
        identifier,
        GetApplicationEventTarget(),
        0,
        &_hotKey
    );
    if (hotKeyStatus != noErr) {
        LogMessage(@"Could not register Command + Section hotkey: %d", hotKeyStatus);
        return NO;
    }
    LogMessage(@"Registered global shortcut Command + Section");
    return YES;
}

- (WindowState *)stateForWindow:(id)windowObject {
    for (WindowState *state in self.windowStates) {
        if (CFEqual((__bridge CFTypeRef)state.windowObject,
                    (__bridge CFTypeRef)windowObject)) {
            return state;
        }
    }
    return nil;
}

- (void)toggleFocusedWindow {
    if (!AXIsProcessTrusted()) {
        LogMessage(@"Shortcut ignored: Accessibility permission is unavailable");
        return;
    }

    id windowObject = CopyFocusedWindowObject();
    if (windowObject == nil) {
        LogMessage(@"Shortcut ignored: no focused window");
        return;
    }
    AXUIElementRef window = (__bridge AXUIElementRef)windowObject;

    BOOL minimised = NO;
    if (CopyBooleanAttribute(window, kAXMinimizedAttribute, &minimised)
        && minimised) {
        LogMessage(@"Shortcut ignored: focused window is minimised");
        return;
    }
    BOOL fullScreen = NO;
    if (CopyBooleanAttribute(window, FullScreenAttribute, &fullScreen)
        && fullScreen) {
        LogMessage(@"Shortcut ignored: focused window is immersive full screen");
        return;
    }
    if (!WindowCanBeResized(window)) {
        LogMessage(@"Shortcut ignored: focused window is not resizable");
        return;
    }

    CGRect currentFrame;
    if (!CopyWindowFrame(window, &currentFrame)) {
        LogMessage(@"Shortcut ignored: focused window frame is unavailable");
        return;
    }
    NSArray<NSValue *> *screenFrames = VisibleScreenFramesInAXCoordinates();
    NSUInteger screenIndex = BestScreenIndex(currentFrame, screenFrames);
    if (screenIndex == NSNotFound) {
        LogMessage(@"Shortcut ignored: no display is available");
        return;
    }
    CGRect maximisedFrame = screenFrames[screenIndex].rectValue;
    WindowState *state = [self stateForWindow:windowObject];

    if (FramesAreEqual(currentFrame, maximisedFrame)) {
        if (state != nil
            && SetWindowFrame(window, state.previousFrame, YES)) {
            LogMessage(@"Restored focused window");
            [self.windowStates removeObject:state];
        } else {
            LogMessage(@"Focused window is already maximised; no restore frame is available");
        }
        return;
    }

    if (state == nil) {
        state = [[WindowState alloc] init];
        state.windowObject = windowObject;
        [self.windowStates addObject:state];
    }
    state.previousFrame = currentFrame;
    state.maximisedFrame = maximisedFrame;
    if (SetWindowFrame(window, maximisedFrame, NO)) {
        LogMessage(@"Maximised focused window");
    } else {
        LogMessage(@"Could not set focused window frame");
    }
}

@end

static int RunGeometryTests(void) {
    NSArray<NSValue *> *horizontalScreens = @[
        [NSValue valueWithRect:CGRectMake(0, 0, 1440, 900)],
        [NSValue valueWithRect:CGRectMake(-1920, 0, 1920, 1080)],
        [NSValue valueWithRect:CGRectMake(1440, 0, 2560, 1440)]
    ];
    if (BestScreenIndex(CGRectMake(100, 100, 800, 600),
                        horizontalScreens) != 0
        || BestScreenIndex(CGRectMake(-1600, 100, 1000, 700),
                           horizontalScreens) != 1
        || BestScreenIndex(CGRectMake(1800, 100, 1000, 700),
                           horizontalScreens) != 2) {
        fprintf(stderr, "FAIL: horizontal display selection\n");
        return 1;
    }

    NSArray<NSValue *> *verticalScreens = @[
        [NSValue valueWithRect:CGRectMake(0, 0, 1440, 900)],
        [NSValue valueWithRect:CGRectMake(0, -1200, 1920, 1200)]
    ];
    if (BestScreenIndex(CGRectMake(100, -1000, 1000, 700),
                        verticalScreens) != 1) {
        fprintf(stderr, "FAIL: vertical display selection\n");
        return 1;
    }

    NSArray<NSValue *> *nearestScreens = @[
        [NSValue valueWithRect:CGRectMake(0, 0, 1000, 800)],
        [NSValue valueWithRect:CGRectMake(2000, 0, 1000, 800)]
    ];
    if (BestScreenIndex(CGRectMake(1500, 100, 100, 100),
                        nearestScreens) != 1) {
        fprintf(stderr, "FAIL: nearest display fallback\n");
        return 1;
    }

    if (!FramesAreEqual(CGRectMake(0, 0, 1000, 800),
                        CGRectMake(1, 2, 999, 801))
        || FramesAreEqual(CGRectMake(0, 0, 1000, 800),
                          CGRectMake(10, 0, 1000, 800))) {
        fprintf(stderr, "FAIL: frame comparison\n");
        return 1;
    }

    printf("PASS: geometry and display-selection tests\n");
    return 0;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        (void)argv;
        NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;
        if (argc > 1 && [arguments[1] isEqualToString:@"--geometry-tests"]) {
            return RunGeometryTests();
        }
        if (argc > 1
            && [arguments[1] isEqualToString:@"--check-accessibility"]) {
            BOOL trusted = AXIsProcessTrusted();
            printf("%s\n", trusted ? "trusted" : "not trusted");
            return trusted ? 0 : 1;
        }
        if (argc > 1
            && [arguments[1] isEqualToString:@"--request-accessibility"]) {
            NSDictionary *options = @{
                (__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES
            };
            BOOL trusted = AXIsProcessTrustedWithOptions(
                (__bridge CFDictionaryRef)options
            );
            printf("%s\n", trusted ? "trusted" : "approval required");
            return trusted ? 0 : 1;
        }
        if (argc > 1
            && [arguments[1] isEqualToString:@"--toggle-front-window"]) {
            [NSApplication sharedApplication];
            [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
            ShortcutController *controller = [[ShortcutController alloc] init];
            [controller toggleFocusedWindow];
            return 0;
        }

        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        NSDictionary *accessibilityOptions = @{
            (__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES
        };
        BOOL accessibilityEnabled = AXIsProcessTrustedWithOptions(
            (__bridge CFDictionaryRef)accessibilityOptions
        );
        LogMessage(@"Accessibility permission is %@",
                   accessibilityEnabled ? @"enabled" : @"required");
        if (!accessibilityEnabled) {
            [NSTimer scheduledTimerWithTimeInterval:1.0
                                           repeats:YES
                                             block:^(NSTimer *timer) {
                if (AXIsProcessTrusted()) {
                    LogMessage(@"Accessibility permission is enabled");
                    [timer invalidate];
                }
            }];
        }
        ShortcutController *controller = [[ShortcutController alloc] init];
        if (![controller start]) {
            return 2;
        }
        (void)controller;
        [NSApp run];
    }
    return 0;
}

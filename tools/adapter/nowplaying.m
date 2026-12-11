// Loaded into /usr/bin/perl by nowplaying.pl. Since macOS 15.4 MediaRemote only
// answers now-playing queries from Apple-signed processes, and perl is one.
// Prints one JSON object per change on stdout and reads commands from stdin
// (toggle, play, pause, next, previous). Exits when stdin closes.

#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <unistd.h>

enum { kPlay = 0, kPause = 1, kToggle = 2, kNext = 4, kPrevious = 5 };

static void *framework;
static void (*registerForNotifications)(dispatch_queue_t);
static void (*getInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
static void (*getIsPlaying)(dispatch_queue_t, void (^)(Boolean));
static void (*getClient)(dispatch_queue_t, void (^)(id));
static CFStringRef (*clientBundleID)(id);
static CFStringRef (*clientParentBundleID)(id);
static Boolean (*sendCommand)(int, CFDictionaryRef);

static NSDictionary *lastEvent;
static NSData *lastArtwork;
static BOOL artworkSent;
static BOOL refreshPending;

static NSString *constant(const char *name) {
    CFStringRef *value = dlsym(framework, name);
    return value ? (__bridge NSString *)*value : @(name);
}

static BOOL load(void) {
    framework = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    if (!framework) return NO;
    registerForNotifications = dlsym(framework, "MRMediaRemoteRegisterForNowPlayingNotifications");
    getInfo = dlsym(framework, "MRMediaRemoteGetNowPlayingInfo");
    getIsPlaying = dlsym(framework, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    getClient = dlsym(framework, "MRMediaRemoteGetNowPlayingClient");
    clientBundleID = dlsym(framework, "MRNowPlayingClientGetBundleIdentifier");
    clientParentBundleID = dlsym(framework, "MRNowPlayingClientGetParentAppBundleIdentifier");
    sendCommand = dlsym(framework, "MRMediaRemoteSendCommand");
    return registerForNotifications && getInfo && getIsPlaying && sendCommand;
}

static void writeLine(NSDictionary *object) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void emit(NSDictionary *info, BOOL playing, NSString *bundleID, NSString *parentBundleID) {
    NSMutableDictionary *event = [NSMutableDictionary dictionary];
    event[@"playing"] = @(playing);
    // A web app added to the Dock reports its own bundle id and Safari as its parent.
    if (bundleID.length) event[@"bundleID"] = bundleID;
    if (parentBundleID.length) event[@"parentBundleID"] = parentBundleID;

    NSDictionary *strings = @{
        @"title": constant("kMRMediaRemoteNowPlayingInfoTitle"),
        @"artist": constant("kMRMediaRemoteNowPlayingInfoArtist"),
        @"album": constant("kMRMediaRemoteNowPlayingInfoAlbum"),
    };
    for (NSString *key in strings) {
        id value = info[strings[key]];
        if ([value isKindOfClass:NSString.class] && [value length]) event[key] = value;
    }
    NSDictionary *numbers = @{
        @"duration": constant("kMRMediaRemoteNowPlayingInfoDuration"),
        @"elapsed": constant("kMRMediaRemoteNowPlayingInfoElapsedTime"),
        @"rate": constant("kMRMediaRemoteNowPlayingInfoPlaybackRate"),
    };
    for (NSString *key in numbers) {
        id value = info[numbers[key]];
        if ([value isKindOfClass:NSNumber.class]) event[key] = value;
    }
    id timestamp = info[constant("kMRMediaRemoteNowPlayingInfoTimestamp")];
    if ([timestamp isKindOfClass:NSDate.class] && event[@"elapsed"]) {
        event[@"timestamp"] = @([timestamp timeIntervalSince1970]);
    }

    // Artwork only travels when it changes: absent means "same as before", "" means none.
    id artwork = info[constant("kMRMediaRemoteNowPlayingInfoArtworkData")];
    if (![artwork isKindOfClass:NSData.class] || [artwork length] == 0) artwork = nil;
    BOOL artworkChanged = !artworkSent || !(artwork == lastArtwork || [artwork isEqualToData:lastArtwork]);
    if (!artworkChanged && [event isEqualToDictionary:lastEvent]) return;
    lastEvent = [event copy];

    if (artworkChanged) {
        lastArtwork = artwork;
        artworkSent = YES;
        event[@"artwork"] = artwork ? [artwork base64EncodedStringWithOptions:0] : @"";
        id mime = info[constant("kMRMediaRemoteNowPlayingInfoArtworkMIMEType")];
        if ([mime isKindOfClass:NSString.class]) event[@"artworkMIME"] = mime;
    }
    writeLine(event);
}

static void refresh(void) {
    refreshPending = NO;
    dispatch_queue_t main = dispatch_get_main_queue();
    dispatch_group_t group = dispatch_group_create();
    __block NSDictionary *info;
    __block BOOL playing = NO;
    __block NSString *bundleID;
    __block NSString *parentBundleID;

    dispatch_group_enter(group);
    getInfo(main, ^(CFDictionaryRef value) {
        info = value ? [(__bridge NSDictionary *)value copy] : nil;
        dispatch_group_leave(group);
    });
    dispatch_group_enter(group);
    getIsPlaying(main, ^(Boolean value) {
        playing = value;
        dispatch_group_leave(group);
    });
    if (getClient && clientBundleID) {
        dispatch_group_enter(group);
        getClient(main, ^(id client) {
            if (client) {
                CFStringRef parent = clientParentBundleID ? clientParentBundleID(client) : NULL;
                bundleID = [(__bridge NSString *)clientBundleID(client) copy];
                parentBundleID = [(__bridge NSString *)parent copy];
            }
            dispatch_group_leave(group);
        });
    }
    dispatch_group_notify(group, main, ^{
        emit(info.count ? info : nil, playing, bundleID, parentBundleID);
    });
}

static void scheduleRefresh(void) {
    if (refreshPending) return;
    refreshPending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ refresh(); });
}

static int commandNamed(NSString *name) {
    NSDictionary *commands = @{
        @"toggle": @(kToggle), @"play": @(kPlay), @"pause": @(kPause),
        @"next": @(kNext), @"previous": @(kPrevious),
    };
    NSNumber *command = commands[name];
    return command ? command.intValue : -1;
}

static void readCommands(void) {
    static NSMutableData *pending;
    pending = [NSMutableData data];
    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(source, ^{
        char buffer[512];
        ssize_t count = read(STDIN_FILENO, buffer, sizeof buffer);
        if (count <= 0) exit(0);
        [pending appendBytes:buffer length:(NSUInteger)count];
        NSData *newline = [NSData dataWithBytes:"\n" length:1];
        NSRange found;
        while ((found = [pending rangeOfData:newline options:0 range:NSMakeRange(0, pending.length)]).location != NSNotFound) {
            NSData *line = [pending subdataWithRange:NSMakeRange(0, found.location)];
            [pending replaceBytesInRange:NSMakeRange(0, found.location + 1) withBytes:NULL length:0];
            NSString *name = [[[NSString alloc] initWithData:line encoding:NSUTF8StringEncoding]
                stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            int command = commandNamed(name);
            if (command >= 0) sendCommand(command, NULL);
        }
    });
    dispatch_resume(source);
    (void)CFBridgingRetain(source);
}

void alba_nowplaying(void) {
    @autoreleasepool {
        if (!load()) {
            writeLine(@{@"error": @"MediaRemote unavailable"});
            exit(1);
        }

        const char *oneShot = getenv("ALBA_NOWPLAYING_COMMAND");
        if (oneShot) {
            int command = commandNamed(@(oneShot));
            if (command < 0) exit(2);
            exit(sendCommand(command, NULL) ? 0 : 1);
        }

        registerForNotifications(dispatch_get_main_queue());
        for (NSString *name in @[
            constant("kMRMediaRemoteNowPlayingInfoDidChangeNotification"),
            constant("kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"),
            constant("kMRMediaRemoteNowPlayingApplicationDidChangeNotification"),
            constant("kMRMediaRemoteNowPlayingPlaybackQueueChangedNotification"),
        ]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil
                usingBlock:^(__unused NSNotification *note) { scheduleRefresh(); }];
        }
        readCommands();
        refresh();
    }
    CFRunLoopRun();
    exit(0);
}

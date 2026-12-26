#pragma once
#import <Cocoa/Cocoa.h>
#import <CommonCrypto/CommonDigest.h>
#include <sys/sysctl.h>
#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>

static NSString *const releasesPage=@"https://github.com/syq0228/ClipCove/releases/latest";
static NSString *const latestAPI=@"https://api.github.com/repos/syq0228/ClipCove/releases/latest";
static NSString *localVersion(){
    return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
}
static NSString *updateArch(){
    int arm=0; size_t n=sizeof(arm);
    return sysctlbyname("hw.optional.arm64",&arm,&n,NULL,0)==0 && arm?@"arm64":@"x86_64";
}
static BOOL validVersion(NSString *s){
    if(![s isKindOfClass:NSString.class] || !s.length || s.length>26)return NO;
    NSArray *parts=[s componentsSeparatedByString:@"."];
    if(parts.count!=3)return NO;
    for(NSString *part in parts){
        if(part.length>8 || ![[NSString stringWithFormat:@"%ld",(long)part.integerValue] isEqual:part] || part.integerValue<0)return NO;
    }
    return YES;
}
static NSString *stableVersion(NSDictionary *release){
    if(![release isKindOfClass:NSDictionary.class] || ![release[@"draft"] isEqual:@NO] ||
       ![release[@"prerelease"] isEqual:@NO])return nil;
    NSString *tag=release[@"tag_name"];
    if(![tag isKindOfClass:NSString.class] || ![tag hasPrefix:@"v"])return nil;
    NSString *version=[tag substringFromIndex:1];
    return validVersion(version)?version:nil;
}
static NSDictionary *updateAsset(NSDictionary *release,NSString *arch){
    if(!stableVersion(release) || ![release[@"assets"] isKindOfClass:NSArray.class])return nil;
    NSString *name=[NSString stringWithFormat:@"ClipCove-%@.dmg",arch];
    NSString *url=[NSString stringWithFormat:@"https://github.com/syq0228/ClipCove/releases/download/%@/%@",release[@"tag_name"],name];
    for(NSDictionary *a in release[@"assets"]){
        if(![a isKindOfClass:NSDictionary.class] || ![a[@"name"] isEqual:name] ||
           ![a[@"browser_download_url"] isEqual:url] || ![a[@"state"] isEqual:@"uploaded"])continue;
        NSString *digest=a[@"digest"];
        if([digest isKindOfClass:NSString.class] && digest.length==71 && [digest hasPrefix:@"sha256:"] &&
           [a[@"size"] isKindOfClass:NSNumber.class] && [a[@"size"] longLongValue]>0 &&
           [a[@"size"] longLongValue]<=100*1024*1024)return a;
    }
    return nil;
}
static BOOL matchesAsset(NSURL *file, NSDictionary *asset){
    NSNumber *length=nil;
    if(![file getResourceValue:&length forKey:NSURLFileSizeKey error:nil] || ![length isEqual:asset[@"size"]])return NO;
    NSData *d=[NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
    if(!d.length || d.length>100*1024*1024)return NO;
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes,(CC_LONG)d.length,hash);
    NSMutableString *digest=[NSMutableString stringWithString:@"sha256:"];
    for(unsigned char b:hash)[digest appendFormat:@"%02x",b];
    return [digest isEqual:asset[@"digest"]];
}
static BOOL runUpdateTool(NSString *path, NSArray *args){
    NSTask *task=[NSTask new];
    task.executableURL=[NSURL fileURLWithPath:path];
    task.arguments=args;
    task.standardInput=NSFileHandle.fileHandleWithNullDevice;
    task.standardOutput=NSFileHandle.fileHandleWithNullDevice;
    if(![task launchAndReturnError:nil])return NO;
    [task waitUntilExit];return task.terminationStatus==0;
}
static BOOL validUpdateBundle(NSURL *app, NSString *version, NSString *arch){
    NSURL *plist=[app URLByAppendingPathComponent:@"Contents/Info.plist"];
    NSDictionary *info=[NSDictionary dictionaryWithContentsOfURL:plist];
    NSURL *binary=[app URLByAppendingPathComponent:@"Contents/MacOS/ClipCove"];
    NSNumber *link=nil;
    for(NSURL *item in @[app,[app URLByAppendingPathComponent:@"Contents"],[app URLByAppendingPathComponent:@"Contents/MacOS"],binary,plist])
        if(![item getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil] || link.boolValue)return NO;
    if(![info[@"CFBundleIdentifier"] isEqual:@"app.clipcove.mac"] ||
       ![info[@"CFBundleShortVersionString"] isEqual:version] ||
       ![info[@"CFBundleExecutable"] isEqual:@"ClipCove"] || ![info[@"CFBundlePackageType"] isEqual:@"APPL"])return NO;
    NSString *minimum=info[@"LSMinimumSystemVersion"];
    if(![minimum isKindOfClass:NSString.class])return NO;
    NSOperatingSystemVersion os=NSProcessInfo.processInfo.operatingSystemVersion;
    NSString *current=[NSString stringWithFormat:@"%ld.%ld.%ld",(long)os.majorVersion,(long)os.minorVersion,(long)os.patchVersion];
    if([current compare:minimum options:NSNumericSearch]==NSOrderedAscending)return NO;
    return [[NSBundle bundleWithURL:app].executableArchitectures containsObject:
        [arch isEqual:@"arm64"]?@(CPU_TYPE_ARM64):@(CPU_TYPE_X86_64)] &&
        runUpdateTool(@"/usr/bin/codesign",@[@"--verify",@"--strict",@"--deep",app.path]);
}
// Only called after confirmation. Keep the previous bundle on the same volume.
static NSURL *stageClipUpdate(NSURL *dmg, NSDictionary *asset, NSString *version, NSURL *installed){
    if(!validVersion(version) || !matchesAsset(dmg,asset))return nil;
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *mount=[[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    if(![fm createDirectoryAtURL:mount withIntermediateDirectories:NO attributes:@{NSFilePosixPermissions:@0700} error:nil])return nil;
    if(!runUpdateTool(@"/usr/bin/hdiutil",@[@"attach",@"-readonly",@"-nobrowse",@"-noautoopen",@"-mountpoint",mount.path,dmg.path])){
        [fm removeItemAtURL:mount error:nil];return nil;
    }
    NSURL *root=[fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:installed create:YES error:nil];
    NSURL *candidate=[root URLByAppendingPathComponent:@"ClipCove.app"];
    NSURL *source=[mount URLByAppendingPathComponent:@"ClipCove.app"];
    BOOL ok=root && [fm copyItemAtURL:source toURL:candidate error:nil] && validUpdateBundle(candidate,version,updateArch());
    if(runUpdateTool(@"/usr/bin/hdiutil",@[@"detach",mount.path]))[fm removeItemAtURL:mount error:nil];
    if(!ok){if(root)[fm removeItemAtURL:root error:nil];return nil;}
    return candidate;
}
static BOOL swapClipUpdate(NSURL *installed,NSURL *candidate){
    return renameatx_np(AT_FDCWD,installed.fileSystemRepresentation,AT_FDCWD,candidate.fileSystemRepresentation,RENAME_SWAP)==0;
}
static BOOL restartClipUpdate(NSURL *installed, NSURL *previous){
    // No downloaded scripts. Paths are positional arguments, never shell source.
    NSTask *helper=[NSTask new];helper.executableURL=[NSURL fileURLWithPath:@"/bin/sh"];
    helper.arguments=@[@"-c",@"while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; if /usr/bin/open -n \"$2\"; then exit 0; fi; /usr/bin/open -R \"$3\"",
        @"ClipCove",@(getpid()).stringValue,installed.path,previous.path];
    return [helper launchAndReturnError:nil];
}

@interface ClipUpdater : NSObject
@property(nonatomic,strong) NSURLSession *session;
@property(nonatomic,strong) NSURLSessionTask *task;
@property(nonatomic,copy) NSString *phase;
@property(nonatomic,copy) BOOL (^canPrompt)(void);
@property(nonatomic,copy) void (^markModal)(BOOL);
@property(nonatomic) BOOL manual;
@property(nonatomic) BOOL installing;
@property(nonatomic) BOOL presenting;
-(void)check:(BOOL)manual;
-(void)start;
-(void)toggleAutomatic;
@end

@implementation ClipUpdater
-(BOOL)automatic{return ![NSUserDefaults.standardUserDefaults boolForKey:@"disableAutoUpdate"];}
-(void)start{
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest=20;config.timeoutIntervalForResource=150;
    config.HTTPAdditionalHeaders=@{@"User-Agent":@"ClipCove-macOS"};
    config.HTTPCookieStorage=nil;config.URLCredentialStorage=nil;
    self.session=[NSURLSession sessionWithConfiguration:config];
    [NSTimer scheduledTimerWithTimeInterval:1800 repeats:YES block:^(NSTimer *t){[self check:NO];}];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC),dispatch_get_main_queue(),^{[self check:NO];});
}
-(void)toggleAutomatic{
    BOOL enabled=!self.automatic;
    [NSUserDefaults.standardUserDefaults setBool:!enabled forKey:@"disableAutoUpdate"];
    if(enabled)[self check:NO];
    else if(!self.manual && !self.installing && !self.presenting){
        [self.task cancel];self.task=nil;self.phase=nil;
    }
}
-(void)prompt:(NSString*)title detail:(NSString*)detail install:(void (^)(void))install{
    if(!self.phase || self.presenting)return;
    if(!self.canPrompt() || NSApp.modalWindow){
        NSString *token=self.phase;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
            if(self.phase==token)[self prompt:title detail:detail install:install];
        });
        return;
    }
    self.presenting=YES;self.markModal(YES);
    NSAlert *alert=[NSAlert new];alert.messageText=title;alert.informativeText=detail;
    [alert addButtonWithTitle:install?@"安装并重新启动":@"好"];
    if(install)[alert addButtonWithTitle:@"稍后"].keyEquivalent=@"\e";
    [alert addButtonWithTitle:@"打开 GitHub 发布页"];
    [NSApp activateIgnoringOtherApps:YES];
    NSModalResponse answer=[alert runModal];
    self.markModal(NO);self.presenting=NO;
    self.phase=nil;self.manual=NO;
    if(install && answer==NSAlertFirstButtonReturn)install();
    else if(answer==(install?NSAlertThirdButtonReturn:NSAlertSecondButtonReturn))
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:releasesPage]];
}
-(void)problem:(NSString*)message{
    self.task=nil;self.installing=NO;
    if(self.manual)[self prompt:@"未能完成更新" detail:message install:nil];
    else self.phase=nil;
}
-(void)install:(NSURL*)file asset:(NSDictionary*)asset version:(NSString*)version{
    if(!validVersion(version) || [localVersion() compare:version options:NSNumericSearch]!=NSOrderedAscending)return;
    self.manual=YES;self.installing=YES;self.phase=@"正在安装更新…";
    NSURL *installed=NSBundle.mainBundle.bundleURL;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSURL *candidate=stageClipUpdate(file,asset,version,installed);
        dispatch_async(dispatch_get_main_queue(),^{
            if(!candidate || !swapClipUpdate(installed,candidate)){
                if(candidate)[NSFileManager.defaultManager removeItemAtURL:candidate.URLByDeletingLastPathComponent error:nil];
                [self problem:@"未能验证新应用或替换旧版。请确认应用位于可写的应用程序文件夹，或从 GitHub 手动安装。"];return;
            }
            if(!restartClipUpdate(installed,candidate)){
                swapClipUpdate(installed,candidate);
                [self problem:@"未能启动重启助手，请手动打开应用。"];return;
            }
            [NSApp terminate:nil];
        });
    });
}
-(void)download:(NSDictionary*)asset version:(NSString*)version{
    self.phase=@"正在下载并校验…";
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *cache=[[fm URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"app.clipcove.mac/Updates"];
    if(![fm createDirectoryAtURL:cache withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil]){
        [self problem:@"无法创建更新缓存。"];return;
    }
    NSURL *file=[cache URLByAppendingPathComponent:asset[@"name"]];
    NSMutableURLRequest *req=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:asset[@"browser_download_url"]]];
    [req setValue:@"application/octet-stream" forHTTPHeaderField:@"Accept"];
    __block __weak NSURLSessionTask *request=nil;
    self.task=[self.session downloadTaskWithRequest:req completionHandler:^(NSURL *location,NSURLResponse *response,NSError *error){
        BOOL ok=!error && [(NSHTTPURLResponse*)response statusCode]==200 && location && matchesAsset(location,asset);
        if(ok){
            [fm removeItemAtURL:file error:nil];
            ok=[fm moveItemAtURL:location toURL:file error:nil];
        }
        dispatch_async(dispatch_get_main_queue(),^{
            if(!self.task || self.task!=request)return;
            self.task=nil;
            if(!ok){[self problem:error.localizedDescription ?: @"下载失败或 SHA-256 不匹配，未安装。"];return;}
            [NSUserDefaults.standardUserDefaults setDouble:NSDate.date.timeIntervalSince1970 forKey:@"lastReleaseCheck"];
            NSString *detail=[NSString stringWithFormat:@"当前版本 %@。已从 syq0228/ClipCove 下载 %@ 版并核对 SHA-256。安装会退出并重新打开 ClipCove，保留历史记录和设置。",localVersion(),updateArch()];
            [self prompt:[@"ClipCove " stringByAppendingFormat:@"%@ 已就绪",version] detail:detail install:^{
                [self install:file asset:asset version:version];
            }];
        });
    }];
    request=self.task;[self.task resume];
}
-(void)check:(BOOL)manual{
    if(self.phase){if(manual)self.manual=YES;return;}
    NSUserDefaults *settings=NSUserDefaults.standardUserDefaults;
    double elapsed=NSDate.date.timeIntervalSince1970-[settings doubleForKey:@"lastReleaseCheck"];
    if(!manual && (!self.automatic || (elapsed>=0 && elapsed<86400)))return;
    self.manual=manual;self.phase=@"正在检查更新…";
    __block __weak NSURLSessionTask *request=nil;
    self.task=[self.session dataTaskWithURL:[NSURL URLWithString:latestAPI] completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
        NSDictionary *release=(!error && [(NSHTTPURLResponse*)response statusCode]==200 && data.length && data.length<2000000)?
            [NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
        dispatch_async(dispatch_get_main_queue(),^{
            if(!self.task || self.task!=request)return;
            self.task=nil;
            NSString *remote=stableVersion(release), *local=localVersion();
            if(!remote || !validVersion(local)){
                [self problem:error.localizedDescription ?: @"无法读取 GitHub 正式版信息，请稍后重试。"];return;
            }
            NSComparisonResult order=[local compare:remote options:NSNumericSearch];
            if(order!=NSOrderedAscending){
                [settings setDouble:NSDate.date.timeIntervalSince1970 forKey:@"lastReleaseCheck"];
                if(self.manual)[self prompt:order==NSOrderedSame?@"已是最新版本":@"本机版本较新，不会降级"
                    detail:[NSString stringWithFormat:@"本机版本 %@，GitHub 最新正式版 %@。",local,remote] install:nil];
                else self.phase=nil;
                return;
            }
            NSDictionary *asset=updateAsset(release,updateArch());
            if(!asset){[self problem:@"未找到匹配当前芯片且提供 SHA-256 的安装包，请查看发布页。"];return;}
            [self download:asset version:remote];
        });
    }];
    request=self.task;[self.task resume];
}
@end

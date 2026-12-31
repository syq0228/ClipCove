#import <Cocoa/Cocoa.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import <Quartz/Quartz.h>
#import <ImageIO/ImageIO.h>
#import <Carbon/Carbon.h>
#import <ServiceManagement/ServiceManagement.h>
#include <sys/stat.h>
#include "Locale.hpp"
#include "Store.hpp"
#include "core/Hash.hpp"
#include "RichPreview.hpp"
#include "TextPreview.hpp"
static BOOL darkAppearance(NSAppearance *appearance){
    return [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
}
static NSString *const glassPreference=@"disablePreviewGlass";
static NSString *const glassChanged=@"ClipCovePreviewGlassChanged";
static BOOL glassEnabled(){
    return ![NSUserDefaults.standardUserDefaults boolForKey:glassPreference];
}

@interface PreviewBackdrop : NSView
-(void)applyGlass:(BOOL)enabled;
@end
@implementation PreviewBackdrop {
    NSVisualEffectView *effect;
    NSView *tint;
}
-(instancetype)initWithFrame:(NSRect)frame{
    if(!(self=[super initWithFrame:frame]))return nil;
    self.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    tint=[[NSView alloc]initWithFrame:self.bounds];
    tint.autoresizingMask=self.autoresizingMask;tint.wantsLayer=YES;
    [self addSubview:tint];
    [self applyGlass:glassEnabled()];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshGlass:) name:glassChanged object:nil];
    return self;
}
-(void)refreshGlass:(NSNotification*)note{[self applyGlass:glassEnabled()];}
-(void)applyGlass:(BOOL)enabled{
    if(enabled && !effect){
        effect=[[NSVisualEffectView alloc]initWithFrame:self.bounds];
        effect.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
        effect.material=NSVisualEffectMaterialSidebar;
        effect.blendingMode=NSVisualEffectBlendingModeBehindWindow;
        effect.state=NSVisualEffectStateActive;
        effect.autoresizingMask=self.autoresizingMask;
        [self addSubview:effect positioned:NSWindowBelow relativeTo:tint];
    }else if(!enabled){
        [effect removeFromSuperview];effect=nil;
    }
    tint.layer.backgroundColor=[NSColor colorWithWhite:1 alpha:enabled?.10:1].CGColor;
}
@end
static void addPreviewBackdrop(NSWindow *window){
    window.opaque=NO;window.backgroundColor=NSColor.clearColor;
    [window.contentView addSubview:[[PreviewBackdrop alloc]initWithFrame:window.contentView.bounds]
                       positioned:NSWindowBelow relativeTo:nil];
}
static BOOL hasChromaticText(NSAttributedString *source){
    if(!source.length)return NO;
    __block BOOL colored=NO;
    [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{
        [source enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0,source.length) options:0 usingBlock:^(id value,NSRange range,BOOL *stop){
            if(![value isKindOfClass:NSColor.class])return;
            NSColor *rgb=[value colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
            if(!rgb || rgb.alphaComponent<=.05)return;
            CGFloat high=MAX(rgb.redComponent,MAX(rgb.greenComponent,rgb.blueComponent));
            CGFloat low=MIN(rgb.redComponent,MIN(rgb.greenComponent,rgb.blueComponent));
            if(high-low>.025){colored=YES;*stop=YES;}
        }];
    }];
    return colored;
}
static NSAttributedString *readableRichText(NSAttributedString *source){
    NSMutableAttributedString *copy=source.mutableCopy;
    NSRange range=NSMakeRange(0,source.length);
    [copy removeAttribute:NSBackgroundColorAttributeName range:range];
    [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{
        [source enumerateAttribute:NSForegroundColorAttributeName inRange:range options:0 usingBlock:^(id color,NSRange run,BOOL *stop){
            NSColor *rgb=[color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
            CGFloat high=MAX(rgb.redComponent,MAX(rgb.greenComponent,rgb.blueComponent));
            CGFloat low=MIN(rgb.redComponent,MIN(rgb.greenComponent,rgb.blueComponent));
            NSColor *ink=rgb && high-low>.025 && rgb.alphaComponent>.05?rgb:NSColor.blackColor;
            [copy addAttribute:NSForegroundColorAttributeName value:ink range:run];
        }];
    }];
    return copy;
}
#include "StickerCanvas.hpp"
#include "Updates.hpp"
#include <memory>
#include <cassert>
#define prefs [NSUserDefaults standardUserDefaults]
static NSString *str(const std::string &s){return [[NSString alloc] initWithBytes:s.data() length:s.size() encoding:NSUTF8StringEncoding] ?: @"";}
static std::string bytes(NSData *d){return d.length?std::string((const char*)d.bytes,d.length):"";}
static NSImage *icon(NSString *name){return [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];}
static NSTextField *label(NSString *s,CGFloat size,BOOL bold=NO){
    NSTextField *l=[NSTextField labelWithString:s];
    l.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    l.lineBreakMode=NSLineBreakByTruncatingTail;l.maximumNumberOfLines=1;
    return l;
}
static NSButton *button(id target,SEL action,NSString *symbol,NSString *tip,NSRect rect){
    NSButton *b=[NSButton buttonWithImage:icon(symbol) target:target action:action];
    b.bordered=NO;b.frame=rect;b.toolTip=tip;b.accessibilityLabel=tip;
    return b;
}
static const UInt32 stickerDigits[]={kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9};
static const UInt32 stickerModifiers[]={optionKey,optionKey|shiftKey,optionKey|controlKey,optionKey|cmdKey};
static NSArray<NSString*> *stickerChoices(){
    static NSArray *titles;
    if(!titles){
        NSMutableArray *values=[NSMutableArray array];
        for(NSString *prefix in @[@"⌥",@"⇧ ⌥",@"⌃ ⌥",@"⌥ ⌘"])
            for(int digit=1;digit<=9;digit++)[values addObject:[NSString stringWithFormat:@"%@ %d",prefix,digit]];
        titles=values.copy;
    }
    return titles;
}
static NSUInteger stickerChoice(){
    NSUInteger index=[prefs integerForKey:@"stickerShortcut"];
    return index<stickerChoices().count?index:0;
}
#include "Guide.hpp"
// NUL prefix separates file selections from ordinary text and image hashes.
static const std::string filePrefix("\0files:",7);
static NSArray<NSString*> *pathsFor(const ClipboardEntry &e){
    if(e.kind!=ClipKind::Files||!e.content.starts_with(filePrefix))return @[];
    NSData *d=[NSData dataWithBytes:e.content.data()+filePrefix.size() length:e.content.size()-filePrefix.size()];
    id paths=[NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
    if(![paths isKindOfClass:NSArray.class])return @[];
    for(id path in paths)if(![path isKindOfClass:NSString.class]||![path hasPrefix:@"/"])return @[];
    return paths;
}
static BOOL imagePath(NSString *path){
    return [@[@"png",@"jpeg",@"jpg",@"heic",@"heif",@"gif",@"bmp",@"tif",@"tiff",@"webp",@"avif",@"svg"] containsObject:path.pathExtension.lowercaseString];
}
static NSString *localImageSource(NSPasteboard *board){
    for(NSString *type in @[NSPasteboardTypeURL,NSPasteboardTypeString]){
        NSString *value=[board stringForType:type];
        if(!value.length || value.length>4096 || [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)continue;
        NSString *path=nil;
        if([value hasPrefix:@"file://"]){
            NSURL *url=[NSURL URLWithString:value];
            if(url.isFileURL && (!url.host.length || [url.host isEqual:@"localhost"]))path=url.path;
        }else if([value hasPrefix:@"/"] && ![value hasPrefix:@"//"])path=value;
        if(path.isAbsolutePath && imagePath(path) && [path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound)return path;
    }
    return nil;
}
static bool readImage(NSPasteboard *board,ClipContent &c){
    NSArray *types=board.types;
    for(NSString *type in @[NSPasteboardTypePNG,@"public.jpeg",@"public.heic",@"public.heif",@"org.webmproject.webp",@"com.compuserve.gif",@"public.avif",NSPasteboardTypeTIFF,@"com.microsoft.bmp"]){
        if(![types containsObject:type])continue;
        NSData *data=[board dataForType:type];
        if(!data.length||data.length>160000000)continue;
        CGImageSourceRef source=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
        if(!source)continue;
        NSDictionary *info=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source,0,NULL));
        long long w=[info[(__bridge NSString*)kCGImagePropertyPixelWidth] longLongValue];
        long long h=[info[(__bridge NSString*)kCGImagePropertyPixelHeight] longLongValue];
        if(w<1||h<1||w>40000000/h){CFRelease(source);continue;}
        NSDictionary *opts=@{(__bridge NSString*)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
            (__bridge NSString*)kCGImageSourceCreateThumbnailWithTransform:@YES,
            (__bridge NSString*)kCGImageSourceThumbnailMaxPixelSize:@(MAX(w,h))};
        CGImageRef frame=CGImageSourceCreateThumbnailAtIndex(source,0,(__bridge CFDictionaryRef)opts);
        CFRelease(source);
        if(!frame)continue;
        NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithCGImage:frame];
        CGImageRelease(frame);
        NSData *png=[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if(!png.length||png.length>32000000)continue;
        auto p=(const std::byte*)png.bytes;c.image.assign(p,p+png.length);
        c.kind=ClipKind::Image;c.image_width=int(rep.pixelsWide);c.image_height=int(rep.pixelsHigh);
        return true;
    }
    return false;
}
static NSString *titleFor(const ClipboardEntry &e){
    if(e.kind==ClipKind::Image)return [NSString stringWithFormat:@"%@  %d × %d",L(@"image"),e.image_width,e.image_height];
    if(e.kind==ClipKind::Files){
        NSArray<NSString*> *paths=pathsFor(e);
        NSString *tag=paths.count>1?[NSString stringWithFormat:@"%lu %@",(unsigned long)paths.count,L(@"items")]:(imagePath(paths.firstObject)?dual(@"图片文件",L(@"image")):L(@"file"));
        return [NSString stringWithFormat:@"%@  %@",tag,[[paths valueForKey:@"lastPathComponent"] componentsJoinedByString:@"、"]];
    }
    return str(e.content);
}
static bool testing;
static NSString *const permissionIntroKey=@"didRequestInitialPermissions";
static BOOL claimFirstPermissionCheck(NSUserDefaults *settings){
    if([settings boolForKey:permissionIntroKey])return NO;
    [settings setBool:YES forKey:permissionIntroKey];
    return YES;
}
static void requestPasteAccess(){
    if(!AXIsProcessTrusted())
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString*)kAXTrustedCheckOptionPrompt:@YES});
}

static constexpr int defaultLimit=100;
static constexpr int minPreviewWidth=100, defaultPreviewWidth=342, maxPreviewWidth=1200;
static constexpr int widthSliderMax=500, minCardHeight=10, heightSliderMax=300, maxCardHeight=480;
static constexpr CGFloat sideInset=6;
static int cardLimit(BOOL image){
    int val=testing?0:(int)[prefs integerForKey:image?@"maxImage":@"maxText"];
    return val>=minCardHeight && val<=maxCardHeight?val:(image?220:200);
}
static int checkedWidth(NSInteger value){
    return value>=minPreviewWidth && value<=maxPreviewWidth ? int(value) : 0;
}
static int savedLimit(){
    NSInteger n=[prefs integerForKey:@"historyLimit"];
    return n>=1 && n<=10000 ? int(n) : defaultLimit;
}
static int parseLimit(NSString *value){
    NSString *s=[[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] stringByApplyingTransform:NSStringTransformFullwidthToHalfwidth reverse:NO];
    if([s rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location!=NSNotFound)return 0;
    NSInteger n=s.integerValue;
    return n>=1 && n<=10000 ? int(n) : 0;
}
static NSImage *downsample(CGImageSourceRef src){
    if(!src)return nil;
    NSDictionary *opts=@{(__bridge NSString*)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                         (__bridge NSString*)kCGImageSourceCreateThumbnailWithTransform:@YES,
                         (__bridge NSString*)kCGImageSourceThumbnailMaxPixelSize:@640};
    CGImageRef frame=CGImageSourceCreateThumbnailAtIndex(src,0,(__bridge CFDictionaryRef)opts);
    CFRelease(src);
    if(!frame)return nil;
    NSImage *result=[[NSImage alloc]initWithCGImage:frame size:NSZeroSize];
    CGImageRelease(frame);
    return result;
}
static NSImageView *tile(NSRect r){
    NSImageView *im=[[NSImageView alloc]initWithFrame:r];
    im.imageScaling=NSImageScaleProportionallyUpOrDown;
    im.wantsLayer=YES;im.layer.cornerRadius=5;im.layer.masksToBounds=YES;
    im.layer.backgroundColor=[NSColor colorWithWhite:0.5 alpha:0.09].CGColor;
    return im;
}
// Keep the native drag target and fade behavior; only narrow the painted thumb.
@interface ClipCoveScroller : NSScroller
@end
@implementation ClipCoveScroller
+ (BOOL)isCompatibleWithOverlayScrollers { return YES; }
- (void)drawKnobSlotInRect:(NSRect)slotRect highlight:(BOOL)flag {}
- (NSRect)thumbRect {
    NSRect knob=[self rectForPart:NSScrollerKnob];
    if(NSIsEmptyRect(knob))return NSZeroRect;
    return NSMakeRect(round(NSMaxX(self.bounds)-6),NSMinY(knob),4,NSHeight(knob));
}
- (void)drawKnob {
    NSRect thumb=[self thumbRect];
    if(NSIsEmptyRect(thumb))return;
    [[NSColor.labelColor colorWithAlphaComponent:0.35] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:thumb xRadius:2 yRadius:2] fill];
}
@end

// Mouse-driven Macs may force legacy scrollbars. Extend the list under
// the transparent hit area, leaving only a narrow visible gutter.
@interface ClipCoveScrollView : NSScrollView
@end
@implementation ClipCoveScrollView
- (void)tile {
    [super tile];
    NSScroller *bar=self.verticalScroller;
    if(self.scrollerStyle!=NSScrollerStyleLegacy || !bar || bar.hidden)return;
    NSRect frame=self.contentView.frame;
    CGFloat right=NSMaxX(self.bounds);
    if(NSMaxX(bar.frame)<right-1)return;
    frame.size.width=MAX(0,right-8-NSMinX(frame));
    self.contentView.frame=frame;
}
@end

// The grip occupies the bottom strip of each cell. Track on the table so a
// recycled cell cannot turn a drag into a click on the next clipboard item.
@interface PreferenceNumberCell : NSTextFieldCell
@end
@implementation PreferenceNumberCell
-(NSRect)drawingRectForBounds:(NSRect)bounds{
    NSRect rect=[super drawingRectForBounds:bounds];
    CGFloat height=ceil([self.font ascender]-[self.font descender]+[self.font leading])+2;
    if(NSHeight(rect)>height){
        rect.origin.y=round(NSMidY(rect)-height/2);
        rect.size.height=height;
    }
    return rect;
}
@end

@interface ClipCardBackground : NSView
@property(nonatomic,strong) NSColor *fillColor;
@property(nonatomic) CGFloat fillOpacity;
@end
@implementation ClipCardBackground
-(BOOL)wantsUpdateLayer{return YES;}
-(void)viewDidMoveToWindow{
    [super viewDidMoveToWindow];
    if(self.window)[self updateLayer];
}
-(void)updateLayer{
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor=[self.fillColor colorWithAlphaComponent:self.fillOpacity].CGColor;
    }];
}
-(void)viewDidChangeEffectiveAppearance{
    [super viewDidChangeEffectiveAppearance];
    [self setNeedsDisplay:YES];
}
@end

@interface PreviewGrip : NSView
@end
@implementation PreviewGrip
-(BOOL)acceptsFirstMouse:(NSEvent*)event{return YES;}
-(void)mouseDown:(NSEvent*)event{
    NSView *view=self.superview;
    while(view && ![view isKindOfClass:NSTableView.class])view=view.superview;
    [view mouseDown:event];
}
-(void)resetCursorRects{[self addCursorRect:self.bounds cursor:NSCursor.resizeUpDownCursor];}
-(void)drawRect:(NSRect)rect{
    [[NSColor.labelColor colorWithAlphaComponent:0.22] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(round(NSMidX(self.bounds))-13,3,26,2)
                                     xRadius:1 yRadius:1] fill];
}
@end

@interface PreviewTable : NSTableView
@property(nonatomic,copy) NSMenu *(^fileMenu)(NSEvent*);
@property(nonatomic,copy) BOOL (^selectBatch)(NSInteger);
@property(nonatomic,copy) void (^resizeItem)(NSInteger,NSInteger,BOOL);
@end
@implementation PreviewTable
-(void)viewDidChangeEffectiveAppearance{
    [super viewDidChangeEffectiveAppearance];
    if(self.window && self.dataSource)[self reloadData];
}
-(NSMenu*)menuForEvent:(NSEvent*)event{
    NSMenu *menu=self.fileMenu?self.fileMenu(event):nil;
    return menu ?: [super menuForEvent:event];
}
-(void)mouseDown:(NSEvent*)event{
    NSPoint point=[self convertPoint:event.locationInWindow fromView:nil];
    NSInteger row=[self rowAtPoint:point];
    if(row<0 || !self.resizeItem){[super mouseDown:event];return;}
    NSRect cell=[self frameOfCellAtColumn:0 row:row];
    if(point.y<NSMaxY(cell)-9 || point.y>NSMaxY(cell)){
        if(self.selectBatch && self.selectBatch(row))return;
        [super mouseDown:event];return;
    }
    if(event.clickCount>=2){self.resizeItem(row,-1,YES);return;}
    CGFloat start=event.locationInWindow.y, height=NSHeight(cell);
    [NSCursor.resizeUpDownCursor push];
    while(true){
        NSEvent *next=[self.window nextEventMatchingMask:NSEventMaskLeftMouseDragged|NSEventMaskLeftMouseUp];
        if(!next)break;
        BOOL done=next.type==NSEventTypeLeftMouseUp;
        self.resizeItem(row,lround(height+start-next.locationInWindow.y),done);
        if(done)break;
    }
    [NSCursor pop];
}
@end

@interface App:NSObject<NSApplicationDelegate,NSWindowDelegate,NSTableViewDelegate,NSTableViewDataSource,NSSearchFieldDelegate>{
    SystemClock clock_;
    std::unique_ptr<Store> store;
    std::unique_ptr<HistoryService> history;
    std::vector<ClipboardEntry> rows;
    NSWindow *win,*settingsWindow;
    GuideController *guide;
    NSArray<NSString*> *guideCards;
    NSMutableArray *auxiliaryWindows;
    NSInteger category,sequenceIndex;
    BOOL batchMode,explicitSearch;
    NSMutableArray<NSString*> *sequence;
    NSButton *batchButton;
    NSPopUpButton *categoryButton;
    NSInteger settingsPage;
    NSTextField *historyTitle;
    NSButton *gearButton,*pauseButton;
    ClipUpdater *updater;
    int previewWidth;
    NSTextField *widthInput;
    id outsideClickMonitor;
    NSSearchField *search;
    NSTableView *table;
    NSTextField *empty,*footer;
    NSStatusItem *status;
    NSRunningApplication *previous;
    NSPasteboard *pb;
    NSInteger last;
    EventHotKeyRef hot,sequenceHot,stickerHot;
    NSInteger registeredStickerKey;
    BOOL modal,paused,failed;
    NSURL *imageCache;
    NSMutableSet<NSString*> *cachedKeys;
    NSCache *thumbs,*styledClips;
    TextRenderer *renderer;
    NSOperationQueue *previewQueue;
}
-(void)toggle;
-(void)showPanel;
-(void)nextSequence:(id)sender;
-(void)pinClipboard;
@end
static OSStatus shortcut(EventHandlerCallRef,EventRef event,void *ctx){
    EventHotKeyID key={};
    if(GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,nullptr,sizeof(key),nullptr,&key)!=noErr||key.signature!='ClCv')return eventNotHandledErr;
    App *app=(__bridge App*)ctx;
    dispatch_async(dispatch_get_main_queue(),^{if(key.id==2)[app nextSequence:nil];else if(key.id==4)[app pinClipboard];else if(key.id==1)[app toggle];});
    return noErr;
}
@implementation App
-(void)fail{
    if(failed)return;
    failed=YES;
    dispatch_async(dispatch_get_main_queue(),^{
        NSAlert *a=[NSAlert new];a.messageText=dual(@"无法读写 ClipCove 历史记录",@"Cannot access ClipCove history");
        a.informativeText=dual(@"请检查应用支持目录的权限和可用磁盘空间，然后重新打开。",@"Check Application Support permissions and free disk space, then reopen the app.");
        [a runModal];[NSApp terminate:nil];
    });
}
-(void)capture{
    if(!testing && paused && [prefs doubleForKey:@"resumeAt"]>0 && NSDate.date.timeIntervalSince1970>=[prefs doubleForKey:@"resumeAt"]){
        [self pauseFor:0];return;
    }
    if(failed||last==pb.changeCount)return;
    last=pb.changeCount;
    if(paused)return;
    if(!testing){
        NSString *source=NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
        if(source && [[prefs stringArrayForKey:@"ignoredApps"] containsObject:source])return;
    }
    for(NSString *t in pb.types){
        if([@[@"org.nspasteboard.ConcealedType",@"org.nspasteboard.TransientType",@"org.nspasteboard.AutoGeneratedType",@"com.agilebits.onepassword"] containsObject:t])return;
    }
    ClipContent c;
    NSData *rtf=nil;
    if([pb.types containsObject:NSPasteboardTypeFileURL]||[pb.types containsObject:@"NSFilenamesPboardType"]){
        NSMutableArray *paths=[NSMutableArray array];
        if([pb.types containsObject:NSPasteboardTypeFileURL]){
            NSArray<NSURL*> *urls=[pb readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
            for(NSURL *url in urls){
                if(!url.isFileURL || (url.host.length&&![url.host isEqual:@"localhost"])||!url.path.isAbsolutePath)return;
                [paths addObject:url.path];
            }
        }else{
            id names=[pb propertyListForType:@"NSFilenamesPboardType"];
            if(![names isKindOfClass:NSArray.class])return;
            for(id name in names){
                if(![name isKindOfClass:NSString.class]||![name hasPrefix:@"/"])return;
                [paths addObject:name];
            }
        }
        if(!paths.count)return;
        c.kind=ClipKind::Files;
        c.text=filePrefix+bytes([NSJSONSerialization dataWithJSONObject:paths options:0 error:nil]);
    }else{
        NSString *s=[pb stringForType:NSPasteboardTypeString];
        if([pb.types containsObject:NSPasteboardTypeRTF]){
            rtf=[pb dataForType:NSPasteboardTypeRTF];
            if(rtf.length>4000000 || rtf.length<5 || memcmp(rtf.bytes,"{\\rtf",5))rtf=nil;
            if(!s.length && rtf.length)s=decodeRTF(rtf).string;
        }
        // Word may also offer a bitmap of the selected text.
        BOOL formatted=rtf.length && [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length &&
                       ![s isEqual:@"\uFFFC"];
        if(formatted || !readImage(pb,c)){
            if(!s.length)return;
            c.text=bytes([s dataUsingEncoding:NSUTF8StringEncoding]);
            if(c.text.starts_with(filePrefix) || c.text.starts_with(imageKey("")) || c.text.size()>4000000)return;
            NSData *html=[pb dataForType:NSPasteboardTypeHTML];
            if(c.text.size()+rtf.length>4000000)rtf=nil;
            if(c.text.size()+rtf.length+html.length<=4000000)c.html=bytes(html);
            if(rtf.length || !c.html.empty())c.kind=ClipKind::RichText;
        }else rtf=nil;
    }
    NSString *origin=c.kind==ClipKind::Image?localImageSource(pb):nil;
    if(last!=pb.changeCount||c.text.size()+c.html.size()>4000000)return;
    try{
        Query(store->db,"BEGIN IMMEDIATE").step();
        NSString *mode=(c.kind==ClipKind::Text||c.kind==ClipKind::RichText)?store->mode(c.text):nil;
        std::string entryKey=c.kind==ClipKind::Image?imageKey(content_hash(c.image)):c.text;
        NSString *before=store->sourceApp(entryKey);
        bool added=history->add(c);
        NSString *front=testing?nil:NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
        if([front isEqual:NSBundle.mainBundle.bundleIdentifier])front=nil;
        store->setSourceApp(entryKey,front ?: before);
        if(added && mode)store->setMode(c.text,mode);
        if(c.kind==ClipKind::Image)store->setSource(imageKey(content_hash(c.image)),origin);
        if(added && rtf.length)store->saveRTF(c.text,rtf);
        Query(store->db,"COMMIT").step();
        if(added)[self pruneImageCache];
        if(added && !c.text.empty())[styledClips removeObjectForKey:str(c.text)];
        if(added&&win.visible&&!guide)[self refreshKeepingSelection:YES];
    }catch(...){sqlite3_exec(store->db,"ROLLBACK",nullptr,nullptr,nullptr);[self fail];}
}
-(NSData*)imageData:(const ClipboardEntry&)e{
    try{auto data=history->image(e.content);return [NSData dataWithBytes:data.data() length:data.size()];}
    catch(...){[self fail];return nil;}
}
-(BOOL)restore:(const ClipboardEntry&)e{
    if(e.kind==ClipKind::Files){
        NSMutableArray *urls=[NSMutableArray array];
        for(NSString *path in pathsFor(e)){
            BOOL directory=NO;
            if(![NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&directory]){
                if(!testing){
                    modal=YES;
                    NSAlert *a=[NSAlert new];a.messageText=dual(@"找不到原文件或无权访问",@"Original file unavailable");
                    a.informativeText=[NSString stringWithFormat:dual(@"%@ 可能已移动或删除。请从访达重新复制。剪贴板未更改。",@"%@ may have moved. Copy it again in Finder. The clipboard is unchanged."),path.lastPathComponent];
                    [a runModal];modal=NO;
                }
                return NO;
            }
            [urls addObject:[NSURL fileURLWithPath:path isDirectory:directory]];
        }
        if(!urls.count)return NO;
        [pb clearContents];BOOL ok=[pb writeObjects:urls];last=pb.changeCount;return ok;
    }
    NSPasteboardItem *item=[NSPasteboardItem new];
    if(e.kind==ClipKind::Image){
        NSData *d=[self imageData:e];if(!d.length)return NO;
        [item setData:d forType:NSPasteboardTypePNG];
    }else{
        [item setString:str(e.content) forType:NSPasteboardTypeString];
        if(e.kind==ClipKind::RichText){
            try{
                NSData *rtf=store->rtf(e.content);
                if(rtf.length && ![item setData:rtf forType:NSPasteboardTypeRTF])return NO;
                if(e.html.empty()){
                    auto html=store->htmlFor(e.content);
                    if(!html.empty())[item setData:[NSData dataWithBytes:html.data() length:html.size()] forType:NSPasteboardTypeHTML];
                }
            }catch(...){[self fail];return NO;}
        }
        if(e.html.size())[item setData:[NSData dataWithBytes:e.html.data() length:e.html.size()] forType:NSPasteboardTypeHTML];
    }
    [pb clearContents];BOOL ok=[pb writeObjects:@[item]];last=pb.changeCount;return ok;
}
-(void)selectRow:(NSInteger)i{
    if(rows.empty())return;
    i=MAX(0,MIN(i,(NSInteger)rows.size()-1));
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
    [table scrollRowToVisible:i];
}
-(void)refresh{[self refreshKeepingSelection:NO];}
-(void)refreshKeepingSelection:(BOOL)keep{
    if(guideCards)return;
    NSInteger selected=table.selectedRow;
    keep=keep && selected>=0 && selected<(NSInteger)rows.size();
    ClipboardEntry old;
    CGFloat offset=0;
    if(keep){
        old=std::move(rows[selected]);
        offset=NSMinY([table rectOfRow:selected])-NSMinY(table.visibleRect);
    }
    rows.clear();
    try{
        for(auto &e:store->list(search.stringValue))
            if([self matchesCategory:e] && (e.kind==ClipKind::Text||e.kind==ClipKind::RichText||!search.stringValue.length||[titleFor(e) localizedCaseInsensitiveContainsString:search.stringValue])){
                if(e.kind==ClipKind::Files && e.previewHeight<150 && pathsFor(e).count>1)e.previewHeight=210;
                rows.push_back(std::move(e));
            }
    }catch(...){[self fail];return;}
    empty.hidden=!rows.empty();
    empty.stringValue=search.stringValue.length?L(@"noMatch"):(paused?L(@"pause"):L(@"empty"));
    footer.stringValue=paused?L(@"resume"):[NSString stringWithFormat:@"%zu %@",rows.size(),L(@"items")];
    pauseButton.image=icon(paused?@"play.circle":@"pause.circle");
    pauseButton.toolTip=L(paused?@"resume":@"pause");
    NSInteger restore=-1;
    if(keep)for(NSInteger j=0;j<(NSInteger)rows.size();j++)
        if(rows[j].content==old.content){restore=j;rows[j].gridPage=old.gridPage;break;}
    [table reloadData];
    if(batchMode){[table deselectAll:nil];return;}
    if(restore<0){[self selectRow:0];return;}
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:restore] byExtendingSelection:NO];
    [table scrollPoint:NSMakePoint(0,NSMinY([table rectOfRow:restore])-offset)];
}
-(NSInteger)numberOfRowsInTableView:(NSTableView*)t{return rows.size();}
-(void)previewFile:(NSString*)path inView:(NSImageView*)view{
    const BOOL picture=imagePath(path);
    view.image=icon(picture?@"photo":@"doc");
    __weak NSImageView *target=view;
    [previewQueue addOperationWithBlock:^{
        if(!target)return;
        NSURL *url=[NSURL fileURLWithPath:path isDirectory:NO];
        NSDictionary *attrs=[url resourceValuesForKeys:@[NSURLContentModificationDateKey,NSURLIsDirectoryKey,NSURLIsRegularFileKey,NSURLFileSizeKey,NSURLUbiquitousItemDownloadingStatusKey,NSURLIsSymbolicLinkKey] error:nil];
        if(!attrs){
            dispatch_async(dispatch_get_main_queue(),^{target.image=icon(@"questionmark.folder");});
            return;
        }
        BOOL offline=[attrs[NSURLUbiquitousItemDownloadingStatusKey] isEqual:NSURLUbiquitousItemDownloadingStatusNotDownloaded];
        NSArray *key=@[path,attrs[NSURLContentModificationDateKey]?:NSNull.null,attrs[NSURLFileSizeKey]?:@0];
        NSImage *cached=[self->thumbs objectForKey:key];
        if(cached){
            dispatch_async(dispatch_get_main_queue(),^{target.image=cached;target.tag=1;});
            return;
        }
        if(offline||![attrs[NSURLIsRegularFileKey] boolValue]||[attrs[NSURLIsSymbolicLinkKey] boolValue]){
            NSImage *fallback=[NSWorkspace.sharedWorkspace iconForFile:path];
            dispatch_async(dispatch_get_main_queue(),^{target.image=fallback;});
            return;
        }
        if(picture){
            NSImage *image=downsample(CGImageSourceCreateWithURL((__bridge CFURLRef)url,NULL));
            if(image){
                dispatch_async(dispatch_get_main_queue(),^{
                    if(target){[self->thumbs setObject:image forKey:key];target.image=image;target.tag=1;}
                });
                return;
            }
        }
        if(!target)return;
        QLThumbnailGenerationRequest *request=[[QLThumbnailGenerationRequest alloc]initWithFileAtURL:url size:CGSizeMake(320,320) scale:2 representationTypes:QLThumbnailGenerationRequestRepresentationTypeThumbnail];
        [QLThumbnailGenerator.sharedGenerator generateBestRepresentationForRequest:request completionHandler:^(QLThumbnailRepresentation *result,NSError *error){
            dispatch_async(dispatch_get_main_queue(),^{
                NSImageView *v=target;
                if(!v)return;
                NSImage *image=result.NSImage;
                if(image){[self->thumbs setObject:image forKey:key];v.image=image;v.tag=1;}
                else v.image=[NSWorkspace.sharedWorkspace iconForFile:path];
            });
        }];
    }];
}
-(NSAttributedString*)styledText:(const ClipboardEntry&)entry{
    NSString *key=str(entry.content);
    NSAttributedString *cached=[styledClips objectForKey:key];
    if(cached)return cached;
    NSData *rtf=nil;
    try{rtf=store->rtf(entry.content);}catch(...){[self fail];return nil;}
    NSAttributedString *result=decodeRTF(rtf);
    if(!result.length){
        try{
            auto html=store->htmlFor(entry.content);
            if(!html.empty())result=inlineHTML([NSData dataWithBytes:html.data() length:html.size()]);
        }catch(...){[self fail];return nil;}
    }
    if(!result)result=[[NSAttributedString alloc]initWithString:@""];
    [styledClips setObject:result forKey:key cost:rtf.length+entry.html.size()+result.length*4];
    return result;
}
-(CGFloat)naturalHeight:(const ClipboardEntry&)e width:(CGFloat)width{
    if(e.kind==ClipKind::Image){
        CGFloat ratio=(CGFloat)e.image_height/MAX(1,e.image_width);
        return 35+MIN(cardLimit(YES),MAX(68.0,ceil((width-12)*ratio)));
    }
    if(e.kind==ClipKind::Files){
        NSArray *paths=pathsFor(e);
        if(paths.count>1)return 210;
        if(imagePath(paths.firstObject))return 35+MIN(cardLimit(YES),MAX(120.0,round(width*.55)));
        return 62;
    }
    CGFloat limit=cardLimit(NO);
    if(e.content.size()>12000)return limit+33;
    NSString *value=str(e.content);
    CGFloat measure=MAX(80,width-26);
    NSFont *f=[NSFont systemFontOfSize:e.kind==ClipKind::RichText?16:14];
    if(value.length>2200)return limit+33;
    CGFloat body=ceil([value boundingRectWithSize:NSMakeSize(measure,CGFLOAT_MAX)
        options:NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingUsesFontLeading
        attributes:@{NSFontAttributeName:f}].size.height)+4;
    if(e.kind==ClipKind::RichText)body+=MAX(4.0,ceil(body/20)*2);
    if([value containsString:@"\\begin"] || [value containsString:@"\\maketitle"] || [value containsString:@"\\frac"] || [value containsString:@"$$"])body=MAX(body,80);
    return 33+MIN(limit,MAX(22.0,body));
}
-(CGFloat)tableView:(NSTableView*)t heightOfRow:(NSInteger)i{
    if(i<0 || i>=(NSInteger)rows.size())return 84;
    auto &e=rows[i];
    if(e.previewHeight!=64)return MAX(54,e.previewHeight);
    return [self naturalHeight:e width:MAX(100,NSWidth(t.enclosingScrollView.bounds)-8)];
}
-(void)resizePreview:(NSInteger)i height:(NSInteger)requested save:(BOOL)save{
    if(i<0 || i>=(NSInteger)rows.size())return;
    BOOL group=rows[i].kind==ClipKind::Files && pathsFor(rows[i]).count>1;
    int height=(int)MIN(480,MAX(group?150:54,requested));
    if(requested==-1)height=group?210:64;
    else if(height==64)height=65; // 64 is the persisted automatic height sentinel.
    if(rows[i].previewHeight!=height){
        rows[i].previewHeight=height;
        NSIndexSet *index=[NSIndexSet indexSetWithIndex:i];
        [NSAnimationContext beginGrouping];
        NSAnimationContext.currentContext.duration=0;
        [table noteHeightOfRowsWithIndexesChanged:index];
        [table reloadDataForRowIndexes:index columnIndexes:[NSIndexSet indexSetWithIndex:0]];
        [NSAnimationContext endGrouping];
    }
    if(save){
        try{store->setHeight(rows[i].content,height);}catch(...){[self fail];}
    }
}
-(void)reloadGroup:(NSInteger)i{
    [table reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:i] columnIndexes:[NSIndexSet indexSetWithIndex:0]];
}
-(void)pageFiles:(NSButton*)sender{
    NSInteger i=[table rowForView:sender];
    if(i<0 || i>=(NSInteger)rows.size())return;
    rows[i].gridPage=MAX(0,rows[i].gridPage+(int)sender.tag);
    [self reloadGroup:i];
}
-(void)configureGroup:(NSMenuItem*)sender{
    for(NSInteger i=0;i<(NSInteger)rows.size();i++){
        auto &e=rows[i];
        if(e.kind!=ClipKind::Files || ![pathsFor(e) isEqual:sender.representedObject])continue;
        int width=e.gridWidth,columns=e.gridColumns;
        if(sender.tag<0)width=(int)-sender.tag-1;
        else columns=(int)sender.tag;
        try{store->setGrid(e.content,width,columns);}catch(...){[self fail];return;}
        e.gridWidth=width;e.gridColumns=columns;e.gridPage=0;
        if(e.previewHeight<150)[self resizePreview:i height:210 save:YES];
        else [self reloadGroup:i];
        return;
    }
}
-(void)revealFiles:(NSMenuItem*)item{
    NSMutableArray<NSURL*> *urls=[NSMutableArray array];
    for(NSString *path in item.representedObject){
        if([NSFileManager.defaultManager fileExistsAtPath:path])[urls addObject:[NSURL fileURLWithPath:path]];
    }
    if(urls.count!=[item.representedObject count]){
        BOOL prior=modal;modal=YES;
        NSAlert *alert=[NSAlert new];
        alert.messageText=dual(@"找不到原文件或无法访问",@"Original file unavailable");
        alert.informativeText=dual(@"原文件可能已移动、改名或删除。请在访达中重新复制。",@"The file may have moved or been renamed. Copy it again in Finder.");
        [alert addButtonWithTitle:L(@"cancel")];
        if(urls.count)[alert addButtonWithTitle:dual(@"显示仍可访问的文件",@"Reveal available files")];
        NSModalResponse answer=[alert runModal];modal=prior;
        if(answer!=NSAlertSecondButtonReturn)return;
    }
    if(urls.count){
        [self dismissPanel];
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:urls];
    }
}
-(NSMenu*)fileMenu:(NSArray<NSString*>*)paths index:(NSInteger)index width:(int)width columns:(int)columns{
    NSMenu *menu=[NSMenu new];
    auto add=^(NSMenu *m,NSString *title,SEL action,id data,NSInteger tag,BOOL checked){
        NSMenuItem *it=[m addItemWithTitle:title action:action keyEquivalent:@""];
        it.target=self;it.representedObject=data;it.tag=tag;
        if(checked)it.state=NSControlStateValueOn;
        return it;
    };
    if(index>=0 && index<(NSInteger)paths.count){
        NSMenuItem *one=add(menu,L(@"finder"),@selector(revealFiles:),@[paths[index]],0,NO);
        one.toolTip=paths[index];
    }
    if(paths.count>1){
        add(menu,dual(@"在访达中显示全部文件",@"Show all files in Finder"),@selector(revealFiles:),paths,0,NO);
        [menu addItem:NSMenuItem.separatorItem];
        NSMenu *sizes=[NSMenu new],*cols=[NSMenu new];
        [menu addItemWithTitle:dual(@"这组预览的宽度",@"Group width") action:nil keyEquivalent:@""].submenu=sizes;
        for(int n:{0,200,260,320,400,520,680,900,1100})
            add(sizes,n?[NSString stringWithFormat:@"%d pt",n]:dual(@"铺满卡片",@"Fill card"),@selector(configureGroup:),paths,-1-n,width==n);
        [menu addItemWithTitle:dual(@"每行文件数",@"Files per row") action:nil keyEquivalent:@""].submenu=cols;
        for(int n=0;n<=12;n++)
            add(cols,n?[NSString stringWithFormat:dual(@"%d 列",@"%d columns"),n]:L(@"automatic"),@selector(configureGroup:),paths,n,columns==n);
        [menu addItemWithTitle:L(@"width") action:@selector(openWidth:) keyEquivalent:@""].target=self;
    }
    return menu;
}
-(void)openWidth:(id)sender{
    BOOL prior=modal;modal=YES;[self editPreviewWidth];modal=prior;
}
-(NSURL*)imageLocation:(NSString*)key forceCache:(BOOL)force{
    if(key.length!=16 || [key rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet]].location!=NSNotFound)return nil;
    NSFileManager *fm=NSFileManager.defaultManager;
    try{
        std::string idKey=imageKey(key.UTF8String);
        if(!force){
            NSString *path=store->sourcePath(idKey);
            BOOL directory=NO;
            if(path.length && store->sourceUnchanged(idKey,path) && [fm fileExistsAtPath:path isDirectory:&directory] && !directory && [fm isReadableFileAtPath:path])
                return [NSURL fileURLWithPath:path];
        }
        auto png=history->image(idKey);
        if(png.empty())return nil;
        if(![fm createDirectoryAtURL:imageCache withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil])return nil;
        NSURL *file=[imageCache URLByAppendingPathComponent:[NSString stringWithFormat:@"ClipCove-%@.png",key]];
        NSData *data=[NSData dataWithBytesNoCopy:png.data() length:png.size() freeWhenDone:NO];
        if(![data writeToURL:file options:NSDataWritingAtomic error:nil])return nil;
        [cachedKeys addObject:key];
        return file;
    }catch(...){return nil;}
}
-(void)pruneImageCache{
    if(!cachedKeys.count)return;
    for(NSString *key in cachedKeys.allObjects){
        try{
            Query q(store->db,"SELECT 1 FROM clips WHERE k=? AND kind=?");
            q.bind(1,imageKey(key.UTF8String));sqlite3_bind_int(q.s,2,int(ClipKind::Image));
            if(q.step())continue;
        }catch(...){return;}
        NSURL *file=[imageCache URLByAppendingPathComponent:[NSString stringWithFormat:@"ClipCove-%@.png",key]];
        if([NSFileManager.defaultManager removeItemAtURL:file error:nil] || ![NSFileManager.defaultManager fileExistsAtPath:file.path])
            [cachedKeys removeObject:key];
    }
}
-(void)revealImage:(NSMenuItem*)sender{
    NSURL *url=[self imageLocation:sender.representedObject forceCache:sender.tag==1];
    if(!url){
        BOOL prior=modal;modal=YES;
        NSAlert *alert=[NSAlert new];alert.messageText=dual(@"无法显示图片",@"Image unavailable");
        alert.informativeText=dual(@"请确认历史记录仍在，并检查本机缓存目录是否可写、磁盘空间是否充足。",@"Check the history entry, cache permissions and available disk space.");
        [alert runModal];modal=prior;return;
    }
    [self dismissPanel];
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[url]];
}
-(NSMenu*)imageMenu:(const ClipboardEntry&)entry{
    NSMenu *menu=[NSMenu new];
    NSString *key=str(entry.content.substr(5)), *source=nil;
    try{source=store->sourcePath(entry.content);}catch(...){}
    NSMenuItem *show=[menu addItemWithTitle:source.length?L(@"finder"):dual(@"在访达中显示缓存图片",@"Show cached image in Finder") action:@selector(revealImage:) keyEquivalent:@""];
    show.target=self;show.representedObject=key;
    show.toolTip=source ?: dual(@"在访达中选中已保存的 PNG 图片",@"Select saved PNG in Finder");
    if(source.length){
        NSMenuItem *cached=[menu addItemWithTitle:dual(@"在访达中显示缓存图片",@"Show cached image in Finder") action:@selector(revealImage:) keyEquivalent:@""];
        cached.target=self;cached.tag=1;cached.representedObject=key;
    }
    return menu;
}
-(void)changePreviewMode:(NSMenuItem*)item{
    NSString *text=item.representedObject;
    try{
        store->setMode(bytes([text dataUsingEncoding:NSUTF8StringEncoding]),item.tag?item.identifier:nil);
        [self refreshKeepingSelection:YES];
    }catch(...){[self fail];}
}
-(void)fullText:(NSMenuItem*)sender{
    BOOL prior=modal;modal=YES;
    NSAlert *dialog=[NSAlert new];dialog.messageText=L(@"view");
    NSScrollView *sc=[[NSScrollView alloc]initWithFrame:NSMakeRect(0,0,480,300)];
    sc.hasVerticalScroller=YES;
    NSTextView *text=[[NSTextView alloc]initWithFrame:sc.bounds];
    text.editable=NO;text.selectable=YES;text.verticallyResizable=YES;
    text.font=[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
    text.textContainerInset=NSMakeSize(6,8);text.textContainer.widthTracksTextView=YES;
    text.string=sender.representedObject;sc.documentView=text;dialog.accessoryView=sc;
    [dialog addButtonWithTitle:@"OK"];[dialog runModal];modal=prior;
}
-(NSMenu*)menuForFileEvent:(NSEvent*)event{
    NSInteger i=[table rowAtPoint:[table convertPoint:event.locationInWindow fromView:nil]];
    if(i<0 || i>=(NSInteger)rows.size())return nil;
    if(rows[i].kind==ClipKind::Image)return [self imageMenu:rows[i]];
    if(rows[i].kind!=ClipKind::Files){
        NSMenu *menu=[NSMenu new];
        NSString *source=titleFor(rows[i]);
        NSMenuItem *edit=[menu addItemWithTitle:dual(@"编辑副本…",@"Edit a copy…") action:@selector(editSelected:) keyEquivalent:@""];
        edit.target=self;edit.representedObject=source;
        NSMenuItem *plain=[menu addItemWithTitle:dual(@"复制为纯文本",@"Copy as plain text") action:@selector(plainSelected:) keyEquivalent:@""];
        plain.target=self;plain.representedObject=source;
        NSMenuItem *view=[menu addItemWithTitle:L(@"view") action:@selector(fullText:) keyEquivalent:@""];
        view.target=self;view.representedObject=source;
        NSString *selected=nil;
        try{selected=store->mode(rows[i].content);}catch(...){[self fail];return nil;}
        NSMenu *formats=[NSMenu new];
        [menu addItemWithTitle:L(@"format") action:nil keyEquivalent:@""].submenu=formats;
        for(NSString *name in @[@"自动识别",@"文本",@"LaTeX",@"Markdown",@"Python",@"JavaScript",@"TypeScript",@"Swift",@"C",@"C++",@"C#",@"Java",@"Go",@"Rust",@"PHP",@"Ruby",@"Bash",@"HTML",@"CSS",@"XML",@"JSON",@"YAML",@"SQL"]){
            NSMenuItem *choice=[formats addItemWithTitle:localizedKind(name) action:@selector(changePreviewMode:) keyEquivalent:@""];
            choice.identifier=name;choice.target=self;choice.representedObject=source;choice.tag=![name isEqual:@"自动识别"];
            choice.state=[name isEqual:(selected ?: @"自动识别")];
        }
        return menu;
    }
    auto &e=rows[i];
    NSArray *paths=pathsFor(e);
    NSView *cell=[table viewAtColumn:0 row:i makeIfNecessary:NO];
    NSPoint point=[cell convertPoint:event.locationInWindow fromView:nil];
    NSInteger index=paths.count==1?0:-1;
    for(NSView *view in cell.subviews){
        if([view isKindOfClass:NSImageView.class] && NSPointInRect(point,view.frame)){
            index=view.identifier.integerValue;break;
        }
    }
    return [self fileMenu:paths index:index width:e.gridWidth columns:e.gridColumns];
}
-(NSView*)tableView:(NSTableView*)t viewForTableColumn:(NSTableColumn*)column row:(NSInteger)i{
    auto &e=rows.at(i);
    CGFloat w=column.width,h=[self tableView:t heightOfRow:i];
    BOOL media=e.kind==ClipKind::Files || e.kind==ClipKind::Image;
    BOOL stacked=media && h>=150;
    BOOL narrow=w<270;
    CGFloat tw=stacked?w-16:MIN(170.0,round((h-8)*10/7));
    CGFloat th=stacked?h-58:h-10, ty=stacked?54:7;
    CGFloat buttons=stacked?12:round((h-30)/2);
    ClipCardBackground *cell=[[ClipCardBackground alloc]initWithFrame:NSMakeRect(0,0,w,h)];
    cell.wantsLayer=YES;cell.layer.cornerRadius=10;
    cell.fillColor=NSColor.labelColor;cell.fillOpacity=.055;
    NSString *s=titleFor(e);
    NSString *forced=nil;
    try{if(!media && !guideCards)forced=store->mode(e.content);}catch(...){[self fail];}
    if(!media && !guideCards && !testing && [prefs boolForKey:@"plainView"])forced=@"文本";
    NSString *kind=media?nil:(forced ?: detectText(s,e.kind==ClipKind::RichText));
    NSString *appID=nil;try{if(!guideCards)appID=store->sourceApp(e.content);}catch(...){}
    NSURL *sourceURL=appID.length?[NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:appID]:nil;
    NSString *sourceName=sourceURL?[[NSFileManager.defaultManager displayNameAtPath:sourceURL.path] stringByDeletingPathExtension]:nil;
    BOOL special=!media && ![@[@"链接",@"邮箱",@"富文本",@"文本"] containsObject:kind];
    NSImageView *mainPhoto=nil;
    CGFloat left=68,right=98;
    if(e.kind==ClipKind::Image){
        left=stacked?10:tw+16;
        NSImageView *im=tile(NSMakeRect(8,ty,tw,th));
        [cell addSubview:im];mainPhoto=im;
        NSString *key=str(e.content);
        im.image=guideCards?NSApp.applicationIconImage:[thumbs objectForKey:key];
        if(!im.image){
            im.image=icon(@"photo");
            NSData *data=[self imageData:e];
            __weak NSImageView *target=im;
            if(data.length)[previewQueue addOperationWithBlock:^{
                if(!target)return;
                NSImage *image=downsample(CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL));
                if(image)dispatch_async(dispatch_get_main_queue(),^{
                    if(target){[self->thumbs setObject:image forKey:key];target.image=image;}
                });
            }];
        }
    }else if(e.kind==ClipKind::Files){
        left=stacked?10:tw+16;
        NSArray<NSString*> *paths=pathsFor(e);
        cell.toolTip=[paths componentsJoinedByString:@"\n"];
        if(paths.count>1){
            CGFloat gridWidth=stacked && e.gridWidth?MIN(tw,(CGFloat)e.gridWidth):tw;
            NSInteger cols=e.gridColumns ?: MAX(2,(NSInteger)floor(gridWidth/68));
            cols=MIN((NSInteger)paths.count,MIN(cols,MAX(1,(NSInteger)floor(gridWidth/24))));
            NSInteger lines=MIN(((NSInteger)paths.count+cols-1)/cols,MIN(6,MAX(1,(NSInteger)floor(th/38))));
            NSInteger capacity=cols*lines,pages=((NSInteger)paths.count+capacity-1)/capacity;
            e.gridPage=MIN(e.gridPage,(int)pages-1);
            NSInteger start=e.gridPage*capacity;
            CGFloat gap=3,dx=(gridWidth+gap)/cols,dy=(th+gap)/lines;
            for(NSInteger k=0;k<capacity && start+k<(NSInteger)paths.count;k++){
                NSInteger idx=start+k;
                NSRect frame=NSMakeRect(8+(k%cols)*dx,ty+th-(k/cols+1)*dy+gap,dx-gap,dy-gap);
                NSImageView *im=tile(frame);im.identifier=@(idx).stringValue;
                im.toolTip=paths[idx];[cell addSubview:im];[self previewFile:paths[idx] inView:im];
            }
            if(pages>1){
                for(int step:{-1,1}){
                    NSButton *b=button(self,@selector(pageFiles:),step<0?@"chevron.left":@"chevron.right",
                        step<0?dual(@"上一页",@"Previous"):dual(@"下一页",@"Next"),narrow?NSMakeRect(w-(step<0?50:25),8,24,20):NSMakeRect(w-(step<0?146:120),buttons,24,30));
                    b.tag=step;b.enabled=step<0?e.gridPage>0:e.gridPage+1<pages;b.autoresizingMask=NSViewMinXMargin;
                    [cell addSubview:b];
                }
                s=[NSString stringWithFormat:@"%d/%ld · %@",e.gridPage+1,(long)pages,s];
                right=150;
            }
        }else if(paths.count){
            NSImageView *im=tile(NSMakeRect(8,ty,tw,th));im.identifier=@"0";im.toolTip=paths[0];mainPhoto=im;
            [cell addSubview:im];[self previewFile:paths[0] inView:im];
        }
    }
    BOOL picture=e.kind==ClipKind::Image;
    NSArray<NSString*> *files=e.kind==ClipKind::Files?pathsFor(e):nil;
    BOOL big=picture || (files.count==1 && imagePath(files.firstObject));
    const BOOL header=!media || big;
    const CGFloat numberSpace=i<9 ? 20 : 0;
    if(header){
        BOOL dark=darkAppearance(win.effectiveAppearance);
        NSAttributedString *styled=(!forced && e.kind==ClipKind::RichText && !guideCards)?[self styledText:e]:nil;
        BOOL glass=e.kind==ClipKind::RichText && (!forced || [forced isEqual:@"富文本"]) && hasChromaticText(styled);
        if(glass)special=NO;
        NSRect backgroundFrame=NSMakeRect(1,1,w-2,h-23);
        NSView *surface=nil;
        if(!dark || glass)surface=[[PreviewBackdrop alloc]initWithFrame:backgroundFrame];
        else{
            ClipCardBackground *solid=[[ClipCardBackground alloc]initWithFrame:backgroundFrame];
            solid.wantsLayer=YES;
            solid.fillColor=dark&&!media?NSColor.blackColor:NSColor.controlBackgroundColor;
            solid.fillOpacity=dark&&!media?1:.95;
            surface=solid;
        }
        surface.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
        [cell addSubview:surface positioned:NSWindowBelow relativeTo:nil];
        NSImageView *badge=[[NSImageView alloc]initWithFrame:NSMakeRect(7+numberSpace,h-18,14,14)];
        badge.image=icon(big?@"photo":[kind isEqual:@"LaTeX"]?@"function":[kind isEqual:@"链接"]?@"link":special?@"chevron.left.forwardslash.chevron.right":@"doc.text");
        if(sourceURL)badge.image=[NSWorkspace.sharedWorkspace iconForFile:sourceURL.path];
        badge.toolTip=sourceName ?: dual(@"来源未知",@"Source unknown");
        badge.contentTintColor=sourceURL?nil:NSColor.secondaryLabelColor;[cell addSubview:badge];
        NSTextField *type=label(big?L(@"image"):localizedKind(kind),12,YES);
        type.frame=NSMakeRect(25+numberSpace,h-20,MIN(91,w*.25),17);type.autoresizingMask=NSViewWidthSizable;[cell addSubview:type];
        NSDate *when=[NSDate dateWithTimeIntervalSince1970:std::chrono::duration<double>(e.created_at.time_since_epoch()).count()];
        NSTextField *clock=label([NSDateFormatter localizedStringFromDate:when dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle],11);
        clock.alignment=NSTextAlignmentRight;clock.frame=NSMakeRect(MAX(0,w-141),h-19,63,16);
        clock.hidden=narrow;badge.hidden=w<124;
        if(narrow){
            type.hidden=w<158;
            [type setFrameSize:NSMakeSize(MIN(NSWidth(type.frame),MAX(0,w-78-NSMinX(type.frame))),17)];
        }
        clock.autoresizingMask=NSViewMinXMargin;clock.toolTip=when.description;[cell addSubview:clock];
        NSString *meta=nil;
        if(big){
            meta=picture?[NSString stringWithFormat:@"%d × %d",e.image_width,e.image_height]:files.firstObject.lastPathComponent;
            NSImageView *photo=mainPhoto;
            photo.frame=NSMakeRect(5,8,w-10,h-33);
            photo.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
            photo.layer.backgroundColor=NSColor.clearColor.CGColor;
        }else{
            NSRange match=search.stringValue.length?[s rangeOfString:search.stringValue options:NSCaseInsensitiveSearch]:NSMakeRange(NSNotFound,0);
            NSUInteger start=match.location!=NSNotFound && match.location>18?match.location-18:0;
            NSRange range=[s rangeOfComposedCharacterSequencesForRange:NSMakeRange(start,MIN(12000,s.length-start))];
            NSString *part=[s substringWithRange:range];
            NSTextField *l=label(@"",14);l.identifier=@"body";
            l.frame=NSMakeRect(7,7,w-14,h-33);
            l.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
            l.cell.usesSingleLineMode=NO;l.cell.wraps=YES;l.lineBreakMode=NSLineBreakByWordWrapping;l.maximumNumberOfLines=0;
            NSMutableAttributedString *rich=[[NSMutableAttributedString alloc]initWithString:part attributes:@{NSFontAttributeName:l.font,NSForegroundColorAttributeName:NSColor.labelColor}];
            if(!forced && e.kind==ClipKind::RichText){
                if(guideCards)[rich addAttribute:NSFontAttributeName value:[NSFont boldSystemFontOfSize:14] range:NSMakeRange(0,MIN(4,rich.length))];
                else styleExcerpt(rich,styled,range);
            }
            if(glass){
                l.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
                l.attributedStringValue=readableRichText(rich);
            }else{
                if(dark)[rich addAttribute:NSForegroundColorAttributeName value:NSColor.whiteColor range:NSMakeRange(0,rich.length)];
                l.attributedStringValue=rich;
            }
            NSRange found=[part rangeOfString:search.stringValue options:NSCaseInsensitiveSearch];
            if(found.length){
                NSMutableAttributedString *highlight=l.attributedStringValue.mutableCopy;
                [highlight addAttribute:NSBackgroundColorAttributeName value:[NSColor.systemYellowColor colorWithAlphaComponent:.45] range:found];
                l.attributedStringValue=highlight;
            }
            [cell addSubview:l];
            if(special && !search.stringValue.length && s.length<=24000){
                if(!renderer)renderer=[TextRenderer new];
                [renderer render:s kind:kind label:l dark:dark];
            }
            __block NSUInteger lines=0,characters=0,words=0;
            [part enumerateLinesUsingBlock:^(NSString *line,BOOL *stop){lines++;}];
            [part enumerateSubstringsInRange:NSMakeRange(0,part.length) options:NSStringEnumerationByComposedCharacterSequences|NSStringEnumerationSubstringNotRequired usingBlock:^(NSString *x,NSRange r,NSRange enclosing,BOOL *stop){characters++;}];
            [part enumerateSubstringsInRange:NSMakeRange(0,part.length) options:NSStringEnumerationByWords|NSStringEnumerationSubstringNotRequired usingBlock:^(NSString *x,NSRange r,NSRange enclosing,BOOL *stop){words++;}];
            BOOL clipped=range.length<s.length || [rich boundingRectWithSize:NSMakeSize(w-22,CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingUsesFontLeading context:nil].size.height>NSHeight(l.frame);
            meta=[NSString stringWithFormat:@"%@%lu %@  ·  %lu %@  ·  %lu %@",clipped?@"…  ":@"",lines,L(@"lines"),words,L(@"words"),characters,L(@"chars")];
            cell.toolTip=L(@"view");
        }
        NSTextField *summary=label(meta,10);summary.alignment=NSTextAlignmentLeft;summary.textColor=NSColor.secondaryLabelColor;
        summary.toolTip=meta;
        CGFloat leading=NSMaxX(type.frame);
        CGFloat typeWidth=ceil([type.stringValue sizeWithAttributes:@{NSFontAttributeName:type.font}].width)+6;
        if(typeWidth<NSWidth(type.frame)){[type setFrameSize:NSMakeSize(typeWidth,17)];leading=NSMaxX(type.frame);}
        summary.frame=NSMakeRect(leading+4,h-19,MAX(12,NSMinX(clock.frame)-5-leading),15);summary.autoresizingMask=NSViewWidthSizable;[cell addSubview:summary];
        summary.hidden=narrow;
        NSButton *pin=button(self,@selector(pin:),e.pinned?@"star.fill":@"star",L(e.pinned?@"unpin":@"pin"),NSMakeRect(w-50,h-22,24,22));
        pin.contentTintColor=e.pinned?NSColor.systemOrangeColor:NSColor.secondaryLabelColor;
        NSButton *remove=button(self,@selector(remove:),@"xmark",L(@"delete"),NSMakeRect(w-26,h-22,24,22));
        pin.autoresizingMask=remove.autoresizingMask=NSViewMinXMargin;[cell addSubview:pin];[cell addSubview:remove];
    }else{
        left+=numberSpace;
        NSTextField *name=label(s,13,NO);name.frame=NSMakeRect(left,28,MAX(40,w-left-right),22);
        name.autoresizingMask=NSViewWidthSizable;[cell addSubview:name];
        NSDate *when=[NSDate dateWithTimeIntervalSince1970:std::chrono::duration<double>(e.created_at.time_since_epoch()).count()];
        NSTextField *sub=label([NSDateFormatter localizedStringFromDate:when dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle],11);
        sub.textColor=NSColor.secondaryLabelColor;sub.frame=NSMakeRect(left,9,MAX(40,w-left-right),17);
        sub.autoresizingMask=NSViewWidthSizable;[cell addSubview:sub];
        if(narrow){
            sub.hidden=YES;
            if(!stacked)mainPhoto.frame=NSMakeRect(4,9,24,MIN(24,h-32));
            CGFloat start=stacked?4:30;
            name.frame=NSMakeRect(start,9,w-start-(right==150?52:4),19);
        }
        NSButton *pin=button(self,@selector(pin:),e.pinned?@"star.fill":@"star",L(e.pinned?@"unpin":@"pin"),narrow?NSMakeRect(w-50,stacked?29:h-22,24,22):NSMakeRect(w-63,buttons,28,30));
        NSButton *remove=button(self,@selector(remove:),@"xmark",L(@"delete"),narrow?NSMakeRect(w-26,stacked?29:h-22,24,22):NSMakeRect(w-33,buttons,28,30));
        pin.autoresizingMask=remove.autoresizingMask=NSViewMinXMargin;[cell addSubview:pin];[cell addSubview:remove];
    }
    NSRect stickerFrame=header||narrow?NSMakeRect(w-74,!header&&stacked?29:h-22,24,22):NSMakeRect(w-92,buttons,28,30);
    NSButton *sticker=button(self,@selector(stickerFromRow:),@"pin",dual(@"置顶贴图",@"Pin as sticker"),stickerFrame);
    sticker.identifier=@"sticker";sticker.autoresizingMask=NSViewMinXMargin;
    [cell addSubview:sticker];
    if(numberSpace){
        NSTextField *number=label(@(i+1).stringValue,11,YES);
        number.identifier=@"pasteIndex";number.alignment=NSTextAlignmentCenter;
        number.frame=NSMakeRect(header?6:left-numberSpace,header?h-19:buttons+7,16,16);
        if(narrow)number.frame=NSMakeRect(2,NSMinY(stickerFrame)+3,16,16);
        number.wantsLayer=YES;number.layer.cornerRadius=4;
        number.layer.backgroundColor=[NSColor.controlAccentColor colorWithAlphaComponent:.13].CGColor;
        number.textColor=NSColor.labelColor;
        number.toolTip=[NSString stringWithFormat:dual(@"按 %@ 直接粘贴（搜索和多选时停用）",@"Press %@ to paste outside search and selection mode"),number.stringValue];
        [cell addSubview:number];
    }
    PreviewGrip *grip=[[PreviewGrip alloc]initWithFrame:NSMakeRect(0,0,w,9)];
    grip.autoresizingMask=NSViewWidthSizable;
    grip.toolTip=dual(@"上下拖动调整这条预览的高度，双击恢复默认高度",@"Drag to resize. Double-click for automatic height.");
    [cell addSubview:grip];
    return cell;
}
-(void)change:(NSInteger)i pin:(BOOL)pin{
    if(i<0||i>=rows.size())return;
    auto key=rows[i].content;
    try{if(pin){
        if(!rows[i].pinned && !history->toggle_pin(key)){
            modal=YES;NSAlert *a=[NSAlert new];
            a.messageText=dual(@"需要为新内容保留一个位置",@"One slot is reserved for new items");
            a.informativeText=dual(@"请先取消一条置顶，或在齿轮菜单中提高历史记录上限。",@"Unpin an item or raise the limit in Preferences.");
            [a runModal];modal=NO;return;
        }else if(rows[i].pinned)history->toggle_pin(key);
    }else {history->remove(key);[self pruneImageCache];[styledClips removeObjectForKey:str(key)];[renderer purge];}}
    catch(...){[self fail];return;}
    [self refresh];
    if(pin)for(int j=0;j<rows.size();j++)if(rows[j].content==key)i=j;
    [self selectRow:i];
}
-(void)pin:(id)b{[self change:[table rowForView:b] pin:YES];}
-(void)remove:(id)b{[self change:[table rowForView:b] pin:NO];}
-(void)clear:(id)sender{
    modal=YES;
    NSAlert *a=[NSAlert new];a.messageText=[L(@"clear") stringByAppendingString:@"?"];a.informativeText=dual(@"置顶内容和系统剪贴板将保留。",@"Pinned items and the current clipboard will be kept.");
    [a addButtonWithTitle:L(@"cancel")];[a addButtonWithTitle:L(@"delete")];
    if([a runModal]==NSAlertSecondButtonReturn){
        try{history->clear_unpinned();[self pruneImageCache];[thumbs removeAllObjects];[styledClips removeAllObjects];[renderer purge];[self refresh];}catch(...){[self fail];}
    }
    modal=NO;
}
-(void)dismissPanel{
    if(outsideClickMonitor){
        [NSEvent removeMonitor:outsideClickMonitor];
        outsideClickMonitor=nil;
    }
    [win orderOut:nil];
}
-(void)outsideMouseDown{
    if(guide || !win.visible || modal || failed || NSApp.modalWindow || win.attachedSheet || win.inLiveResize)return;
    // Keep focus with the click target, even when it isn't the previous app.
    [self dismissPanel];
}
-(void)watchOutsideClicks{
    if(outsideClickMonitor)return;
    __weak App *owner=self;
    // Global monitors receive only other apps' events. No key or clipboard data.
    outsideClickMonitor=[NSEvent addGlobalMonitorForEventsMatchingMask:
        (NSEventMaskLeftMouseDown|NSEventMaskRightMouseDown|NSEventMaskOtherMouseDown)
        handler:^(NSEvent *event){ [owner outsideMouseDown]; }];
}
-(void)hide{
    [self dismissPanel];
    if(previous&&!previous.terminated)[previous activateWithOptions:0];
}
-(void)choose:(NSInteger)i{[self choose:i direct:NO];}
-(void)choose:(NSInteger)i direct:(BOOL)direct{
    if(i<0||i>=rows.size())return;
    if(![self restore:rows[i]]){NSBeep();return;}
    NSRunningApplication *dest=previous;
    NSInteger generation=last;
    if(direct && !testing && !AXIsProcessTrusted()){
        NSAlert *notice=[NSAlert new];
        notice.messageText=dual(@"已复制，按 ⌘ V 粘贴",@"Copied. Press ⌘ V to paste.");
        notice.informativeText=dual(@"数字键直接粘贴需要辅助功能权限。若系统开关已打开但仍提示未授权，请在系统设置的辅助功能列表中移除 ClipCove，重新添加“应用程序”文件夹中的 ClipCove 并重启。",@"Number-key paste requires Accessibility. If it is enabled but still unavailable, remove ClipCove from the Accessibility list, add the copy in Applications again, then restart.");
        [notice addButtonWithTitle:@"OK"];modal=YES;[notice runModal];modal=NO;
    }
    [self hide];
    if(testing||!dest||dest.terminated||(!direct && ![prefs boolForKey:@"paste"])||!AXIsProcessTrusted())return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,180*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(!dest.active||self->pb.changeCount!=generation||self->win.visible)return;
        for(bool down:{true,false}){
            CGEventRef ev=CGEventCreateKeyboardEvent(NULL,kVK_ANSI_V,down);
            if(ev){CGEventSetFlags(ev,kCGEventFlagMaskCommand);CGEventPostToPid(dest.processIdentifier,ev);CFRelease(ev);}
        }
    });
}
-(void)click:(id)sender{
    if(batchMode)return;
    if(NSApp.currentEvent.modifierFlags&NSEventModifierFlagControl)[self change:table.clickedRow pin:YES];
    else [self choose:table.clickedRow];
}
#include "Features.inc"
-(void)controlTextDidChange:(NSNotification*)note{[self refresh];}
-(void)toggle{
    if(guide){[NSApp activateIgnoringOtherApps:YES];[guide.window makeKeyAndOrderFront:nil];return;}
    if(modal||failed)return;
    if(win.visible && win.keyWindow && NSApp.active && win.onActiveSpace){[self hide];return;}
    [self showPanel];
}
-(NSMenu*)statusContextMenu{
    NSMenu *menu=[[NSMenu alloc]initWithTitle:@"ClipCove"];
    NSArray *titles=@[dual(@"打开剪贴板历史",@"Open Clipboard History"),L(paused?@"resume":@"pause"),L(@"settings"),L(@"quit")];
    NSArray *actions=@[NSStringFromSelector(@selector(showPanel)),NSStringFromSelector(@selector(toggleRecording:)),NSStringFromSelector(@selector(options:)),NSStringFromSelector(@selector(terminate:))];
    for(NSUInteger i=0;i<titles.count;i++){
        if(i==3)[menu addItem:NSMenuItem.separatorItem];
        NSMenuItem *item=[[NSMenuItem alloc]initWithTitle:titles[i] action:NSSelectorFromString(actions[i]) keyEquivalent:@""];
        item.target=i==3?NSApp:self;[menu addItem:item];
    }
    return menu;
}
-(void)statusClicked:(id)sender{
    if(guide){[self showPanel];return;}
    NSEvent *event=NSApp.currentEvent;
    if(event.type==NSEventTypeRightMouseUp || (event.type==NSEventTypeLeftMouseUp && (event.modifierFlags&NSEventModifierFlagControl))){
        NSMenu *menu=[self statusContextMenu];
        [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,0) inView:status.button];return;
    }
    if(settingsWindow.visible){[settingsWindow orderOut:nil];[self showPanel];return;}
    if(win.visible && win.onActiveSpace && !modal){[self dismissPanel];return;}
    dispatch_async(dispatch_get_main_queue(),^{[self showPanel];});
}
-(void)layoutPanelControls{
    CGFloat width=NSWidth(win.contentView.bounds);
    historyTitle.hidden=width<300;
    [historyTitle setFrameSize:NSMakeSize(MIN(146,width-16),22)];
    CGFloat start=historyTitle.hidden?6:160;
    search.frame=NSMakeRect(start,NSMinY(search.frame),width-start-(historyTitle.hidden?6:12),29);
    BOOL compact=width<200;
    batchButton.image=compact?icon(batchMode?@"checkmark":@"checklist"):nil;
    batchButton.imagePosition=compact?NSImageOnly:NSNoImage;
    batchButton.toolTip=batchButton.title;
    CGFloat buttonWidth=compact?32:80;
    batchButton.frame=NSMakeRect(width-buttonWidth-5,NSMinY(batchButton.frame),buttonWidth,25);
    categoryButton.frame=NSMakeRect(sideInset,NSMinY(categoryButton.frame),width-buttonWidth-20,25);
    footer.hidden=width<150;
    footer.frame=NSMakeRect(46,6,MAX(0,width-92),21);
}
-(void)windowDidResize:(NSNotification*)note{
    if(note.object==win && table)[self layoutPanelControls];
}
-(void)placePanelOn:(NSScreen *)screen height:(CGFloat)requested{
    if(!screen)return;
    NSRect area=screen.visibleFrame;
    CGFloat maximum=NSHeight(area), minimum=MIN(280.0,maximum);
    CGFloat h=requested>0 ? MIN(maximum,MAX(minimum,requested)) : maximum;
    CGFloat width=MIN(NSWidth(area),previewWidth+2*sideInset);
    BOOL changed=NSWidth(win.frame)!=width;
    if(changed)win.minSize=NSMakeSize(0,minimum);
    win.maxSize=NSMakeSize(MIN(maxPreviewWidth+2*sideInset,NSWidth(area)),maximum);
    win.minSize=NSMakeSize(MIN(minPreviewWidth+2*sideInset,NSWidth(area)),minimum);
    [win setFrame:NSMakeRect(!testing && [prefs boolForKey:@"dockRight"]?NSMaxX(area)-width:NSMinX(area),NSMaxY(area)-h,width,h) display:YES];
    if(changed){
        [self layoutPanelControls];
        [win.contentView layoutSubtreeIfNeeded];
        [table sizeLastColumnToFit];
        [table reloadData];
    }
}
-(void)windowDidEndLiveResize:(NSNotification *)note{
    if(note.object!=win || testing)return;
    NSScreen *screen=win.screen ?: NSScreen.mainScreen;
    int width=checkedWidth(lround(NSWidth(win.frame)-2*sideInset));
    if(width && width!=previewWidth && NSWidth(win.frame)!=MIN(NSWidth(screen.visibleFrame),previewWidth+2*sideInset)){
        previewWidth=width;[prefs setInteger:width forKey:@"previewWidth"];
        [table sizeLastColumnToFit];[table reloadData];
    }
    CGFloat height=NSHeight(win.frame);
    if(height>=NSHeight(screen.visibleFrame)-0.5)[prefs removeObjectForKey:@"panelHeight"];
    else [prefs setDouble:height forKey:@"panelHeight"];
    [self placePanelOn:screen height:height];
}
-(void)applicationDidChangeScreenParameters:(NSNotification *)note{
    if(guide){[guide finish:nil];return;}
    if(win.visible && !testing)
        [self placePanelOn:win.screen ?: NSScreen.mainScreen height:[prefs doubleForKey:@"panelHeight"]];
}
-(void)showPanel{
    if(guide){[NSApp activateIgnoringOtherApps:YES];[guide.window makeKeyAndOrderFront:nil];return;}
    if(modal||failed)return;
    if(settingsWindow.visible)[settingsWindow orderOut:nil];
    NSRunningApplication *front=NSWorkspace.sharedWorkspace.frontmostApplication;
    if(front.processIdentifier!=NSProcessInfo.processInfo.processIdentifier)previous=front;
    explicitSearch=NO;[self capture];search.stringValue=@"";[self refresh];
    NSScreen *screen=NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    for(NSScreen *sc in NSScreen.screens)if(NSPointInRect(NSEvent.mouseLocation,sc.frame)){screen=sc;break;}
    [self placePanelOn:screen height:[prefs doubleForKey:@"panelHeight"]];
    if(NSApp.hidden)[NSApp unhide:nil];
    if(win.miniaturized)[win deminiaturize:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [win makeKeyAndOrderFront:nil];[win orderFrontRegardless];[win makeFirstResponder:search];
    if(sequence.count)footer.stringValue=[NSString stringWithFormat:dual(@"连续粘贴 %ld/%lu · ⌃⇧V 下一条",@"Sequence %ld/%lu · Ctrl-Shift-V next"),(long)sequenceIndex,(unsigned long)sequence.count];
    [self watchOutsideClicks];
}

-(BOOL)applicationShouldHandleReopen:(NSApplication*)app hasVisibleWindows:(BOOL)visible{[self showPanel];return YES;}
-(void)applyTheme{
    NSInteger theme=[prefs integerForKey:@"theme"];
    win.appearance=theme?[NSAppearance appearanceNamed:theme==1?NSAppearanceNameDarkAqua:NSAppearanceNameAqua]:nil;
}
-(BOOL)bindKey:(NSInteger)i{
    UInt32 mods[]={optionKey,cmdKey|shiftKey,controlKey|optionKey,cmdKey|optionKey};
    if(i<0||i>3)i=0;
    EventHotKeyRef next=nullptr;
    if(RegisterEventHotKey(kVK_ANSI_V,mods[i],{ 'ClCv',1 },GetApplicationEventTarget(),kEventHotKeyExclusive,&next)!=noErr)return NO;
    if(hot)UnregisterEventHotKey(hot);
    hot=next;[prefs setInteger:i forKey:@"key"];return YES;
}
-(BOOL)bindStickerShortcut:(NSInteger)choice{
    if(choice<0 || choice>=stickerChoices().count)return NO;
    if(stickerHot && registeredStickerKey==choice)return YES;
    EventHotKeyRef replacement=nullptr;
    if(RegisterEventHotKey(stickerDigits[choice%9],stickerModifiers[choice/9],{'ClCv',4},
                           GetApplicationEventTarget(),kEventHotKeyExclusive,&replacement)!=noErr)return NO;
    if(stickerHot && UnregisterEventHotKey(stickerHot)!=noErr){
        UnregisterEventHotKey(replacement);return NO;
    }
    stickerHot=replacement;registeredStickerKey=choice;return YES;
}
-(void)applyPreviewWidth:(int)width{
    previewWidth=width;
    [self placePanelOn:win.screen ?: NSScreen.mainScreen height:NSHeight(win.frame)];
}
-(void)widthSliderChanged:(NSSlider*)slider{
    int width=(int)round(slider.doubleValue);
    widthInput.integerValue=width;
    [self applyPreviewWidth:width];
}
-(void)editPreviewWidth{
    int original=previewWidth;
    NSAlert *dialog=[NSAlert new];
    dialog.messageText=L(@"width");
    dialog.informativeText=dual(@"滑块范围为 100–500 pt，也可手动输入至 1200 pt。",@"Slide from 100 to 500 pt or type up to 1200 pt.");
    NSView *accessory=[[NSView alloc]initWithFrame:NSMakeRect(0,0,290,34)];
    NSSlider *slider=[NSSlider sliderWithValue:MIN(original,widthSliderMax) minValue:minPreviewWidth maxValue:widthSliderMax target:self action:@selector(widthSliderChanged:)];
    slider.frame=NSMakeRect(0,5,200,24);
    slider.continuous=YES;
    slider.accessibilityLabel=L(@"width");
    [accessory addSubview:slider];
    widthInput=[[NSTextField alloc]initWithFrame:NSMakeRect(208,3,82,28)];
    widthInput.integerValue=original;
    widthInput.alignment=NSTextAlignmentCenter;
    widthInput.accessibilityLabel=L(@"width");
    [accessory addSubview:widthInput];
    dialog.accessoryView=accessory;
    [dialog addButtonWithTitle:L(@"save")];
    [dialog addButtonWithTitle:L(@"cancel")].keyEquivalent=@"\e";
    [dialog addButtonWithTitle:L(@"reset")];
    dialog.window.initialFirstResponder=widthInput;
    while(true){
        [widthInput selectText:nil];
        NSModalResponse result=[dialog runModal];
        if(result!=NSAlertFirstButtonReturn && result!=NSAlertThirdButtonReturn){
            [self applyPreviewWidth:original];break;
        }
        int width=result==NSAlertThirdButtonReturn?defaultPreviewWidth:checkedWidth(parseLimit(widthInput.stringValue));
        if(!width){dialog.messageText=dual(@"请输入 100 到 1200 之间的整数",@"Enter a whole number from 100 to 1200.");continue;}
        [self applyPreviewWidth:width];
        if(width==defaultPreviewWidth)[prefs removeObjectForKey:@"previewWidth"];
        else [prefs setInteger:width forKey:@"previewWidth"];
        break;
    }
    widthInput=nil;
}
-(void)editLimitWithPreset:(int)preset{
    NSAlert *dialog=[NSAlert new];
    dialog.messageText=L(@"limit");
    dialog.informativeText=dual(@"请输入 1 到 10000 之间的整数，默认 100 条。置顶记录占用名额，超过上限时只删除最旧的未置顶记录。",@"Enter 1 to 10000. The default is 100. Pinned entries count toward the total. The oldest unpinned items are removed first.");
    NSTextField *input=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,270,28)];
    input.font=[NSFont systemFontOfSize:15];
    input.stringValue=[NSString stringWithFormat:@"%d",savedLimit()];
    input.placeholderString=@"100";
    dialog.accessoryView=input;
    [dialog addButtonWithTitle:L(@"save")];
    [dialog addButtonWithTitle:L(@"cancel")].keyEquivalent=@"\e";
    dialog.window.initialFirstResponder=input;
    while(true){
        [input selectText:nil];
        if(!preset && [dialog runModal]!=NSAlertFirstButtonReturn)return;
        int n=preset ?: parseLimit(input.stringValue);
        preset=0;
        if(!n){dialog.messageText=dual(@"请输入 1 到 10000 之间的整数",@"Enter a whole number from 1 to 10000.");continue;}
        if(n==savedLimit() && ![prefs boolForKey:@"historyLimitDisabled"])return;
        try{
            auto all=history->entries();
            int pinned=0;
            for(auto &e:all)if(e.pinned)++pinned;
            if(n<=pinned){
                dialog.messageText=[NSString stringWithFormat:dual(@"已有 %d 条置顶记录，请至少设置为 %d 条",@"%d pinned. The minimum is %d."),pinned,pinned+1];
                continue;
            }
            int excess=int(all.size())-n;
            if(excess>0){
                NSAlert *confirm=[NSAlert new];
                confirm.messageText=[NSString stringWithFormat:dual(@"将删除最旧的 %d 条未置顶记录",@"Delete the %d oldest unpinned entries?"),excess];
                confirm.informativeText=[NSString stringWithFormat:dual(@"保存后将保留 %d 条记录，其中 %d 条已置顶。删除后无法恢复。",@"This keeps %d items including %d pins. This cannot be undone."),n,pinned];
                [confirm addButtonWithTitle:L(@"cancel")];
                [confirm addButtonWithTitle:dual(@"删除并保存",@"Delete and save")].hasDestructiveAction=YES;
                if([confirm runModal]!=NSAlertSecondButtonReturn)return;
            }
            Query(store->db,"BEGIN IMMEDIATE").step();
            history->set_limit(n);
            Query(store->db,"COMMIT").step();
            [self pruneImageCache];
            [prefs setInteger:n forKey:@"historyLimit"];
            [prefs removeObjectForKey:@"historyLimitDisabled"];
            [thumbs removeAllObjects];[styledClips removeAllObjects];[renderer purge];
        }catch(...){sqlite3_exec(store->db,"ROLLBACK",nullptr,nullptr,nullptr);[self fail];}
        return;
    }
}
// Probe only the available text representation, without recording the
// pre-launch clipboard. Empty or protected pasteboards are left untouched.
-(void)checkClipboardAccess{
    if(paused || testing || [prefs stringArrayForKey:@"ignoredApps"].count)return;
    for(NSString *type in pb.types)
        if([@[@"org.nspasteboard.ConcealedType",@"org.nspasteboard.TransientType",
             @"org.nspasteboard.AutoGeneratedType",@"com.agilebits.onepassword"] containsObject:type])return;
    if([pb.types containsObject:NSPasteboardTypeString])
        (void)[pb dataForType:NSPasteboardTypeString];
}
-(void)initialPermissions{
    if(testing || !claimFirstPermissionCheck(prefs))return;
    [self checkClipboardAccess];
    requestPasteAccess();
}
-(void)permissionSettings{
    BOOL trusted=AXIsProcessTrusted();
    NSAlert *info=[NSAlert new];
    info.messageText=L(@"permission");
    NSString *recording=paused?@"已暂停，恢复记录后才能读取新内容":@"用于保存新复制的文字、图片和文件路径";
    info.informativeText=[NSString stringWithFormat:
        @"剪贴板：%@。若系统询问，请选择允许。\n\n辅助功能：%@。数字键、自动粘贴和连续粘贴需要此权限，未授权时可按 ⌘ V 手动粘贴。\n\n在「系统设置 → 隐私与安全性 → 辅助功能」中管理 ClipCove 的授权。",
        recording,trusted?@"已授权":@"未授权"];
    if(![language hasPrefix:@"zh"])info.informativeText=[NSString stringWithFormat:@"Accessibility: %@. Enable it under System Settings → Privacy & Security → Accessibility for number keys, automatic or sequential paste. Manual paste with ⌘ V works without this permission.",trusted?@"✓":@"—"];
    [info addButtonWithTitle:@"OK"];
    [info addButtonWithTitle:dual(@"重新检查权限",@"Check permissions")];
    [info addButtonWithTitle:dual(@"打开辅助功能设置",@"Open Accessibility settings")];
    NSModalResponse answer=[info runModal];
    if(answer==NSAlertSecondButtonReturn){
        [self checkClipboardAccess];
        requestPasteAccess();
    }else if(answer==NSAlertThirdButtonReturn){
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
    }
}
-(void)pauseFor:(NSInteger)minutes{
    paused=minutes!=0;last=pb.changeCount;
    [prefs setBool:paused forKey:@"paused"];
    [prefs setDouble:minutes>0?NSDate.date.timeIntervalSince1970+minutes*60:0 forKey:@"resumeAt"];
    status.button.image=icon(paused?@"pause.circle":@"clipboard");
    [self refreshKeepingSelection:YES];
    if(settingsWindow.visible)[self drawPreferences];
}
-(void)toggleIgnoredApp:(NSMenuItem*)item{
    NSMutableArray *ids=[[prefs stringArrayForKey:@"ignoredApps"] mutableCopy] ?: [NSMutableArray array];
    NSString *key=item.representedObject;
    if([ids containsObject:key])[ids removeObject:key];else [ids addObject:key];
    [prefs setObject:ids forKey:@"ignoredApps"];last=pb.changeCount;
}
-(void)localizePanel{
    historyTitle.stringValue=L(@"history");
    historyTitle.toolTip=historyTitle.stringValue;
    historyTitle.font=[NSFont boldSystemFontOfSize:[historyTitle.stringValue sizeWithAttributes:@{NSFontAttributeName:[NSFont boldSystemFontOfSize:14]}].width>140?12:14];
    search.placeholderString=L(@"search");
    [categoryButton removeAllItems];
    [categoryButton addItemsWithTitles:@[dual(@"全部",@"All"),L(@"text"),L(@"image"),L(@"file"),dual(@"代码",@"Code"),@"LaTeX",dual(@"收藏",@"Favorites")]];
    [categoryButton selectItemAtIndex:category];
    batchButton.title=batchMode?dual(@"完成",@"Done"):dual(@"多选",@"Select");
    gearButton.toolTip=L(@"settings");gearButton.accessibilityLabel=L(@"settings");
    pauseButton.toolTip=L(paused?@"resume":@"pause");
}
-(void)toggleRecording:(id)sender{[self pauseFor:paused?0:-1];if(settingsWindow.visible)[self drawPreferences];}
-(void)finishLaunch{
    if(SMAppService.mainAppService.status!=SMAppServiceStatusEnabled)[self showPanel];
    [self initialPermissions];
}
-(void)showGuideCards{
    guideCards=@[@"text",@"rich",@"link",@"picture",@"files",@"markdown",@"code",@"math"];
    NSURL *root=NSBundle.mainBundle.resourceURL;
    NSArray *paths=@[[root URLByAppendingPathComponent:@"LICENSE"].path,[root URLByAppendingPathComponent:@"Languages.tsv"].path];
    NSArray *samples=@[dual(@"周五下午三点，图书馆见。",@"Meet at the library on Friday at 3."),
        dual(@"本周重点  整理会议笔记",@"Plan  Organize meeting notes"),
        @"https://github.com/syq0228/ClipCove",@"",@"",
        dual(@"## 读书笔记\n- **重点** 与问题",@"## Reading notes\n- **Ideas** and questions"),
        @"def add(x, y):\n    return x + y",@"$$\\frac{a}{b}+\\sqrt{x}$$"];
    rows.clear();
    for(NSUInteger position=0;position<guideCards.count;position++){
        NSString *kind=guideCards[position];
        ClipboardEntry entry;
        entry.created_at=std::chrono::system_clock::now()-std::chrono::minutes(position);
        entry.content=[samples[position] UTF8String];
        entry.previewHeight=60;
        if([kind isEqual:@"rich"])entry.kind=ClipKind::RichText;
        if([kind isEqual:@"picture"]){
            entry.kind=ClipKind::Image;entry.image_width=entry.image_height=1024;
            entry.previewHeight=144;entry.content=imageKey("guide");
        }else if([kind isEqual:@"files"]){
            entry.kind=ClipKind::Files;entry.previewHeight=154;
            entry.content=filePrefix+bytes([NSJSONSerialization dataWithJSONObject:paths options:0 error:nil]);
        }else if([kind isEqual:@"markdown"] || [kind isEqual:@"code"])entry.previewHeight=90;
        else if([kind isEqual:@"math"])entry.previewHeight=108;
        rows.push_back(std::move(entry));
    }
    empty.hidden=YES;
    footer.stringValue=dual(@"8 条导览示例",@"8 tour examples");
    [table reloadData];[table deselectAll:nil];[table scrollRowToVisible:0];
}
-(NSRect)guideTarget:(NSString*)key screen:(NSScreen*)screen{
    NSView *target=nil;
    if([@[@"limit",@"permissions",@"quickPin",@"sizes",@"replay"] containsObject:key]){
        settingsPage=[key isEqual:@"limit"]?0:([key isEqual:@"permissions"]||[key isEqual:@"quickPin"])?1:[key isEqual:@"sizes"]?2:5;
        [self preparePreferences];
        NSRect area=screen.visibleFrame;
        [settingsWindow setFrameOrigin:NSMakePoint(round(NSMidX(area)-NSWidth(settingsWindow.frame)/2),
                                                  round(NSMidY(area)-NSHeight(settingsWindow.frame)/2))];
        [settingsWindow orderFront:nil];
        NSView *root=settingsWindow.contentView;
        NSRect group;
        if(settingsPage==2){
            group=NSUnionRect([root viewWithTag:71].frame,[root viewWithTag:173].frame);
        }else if(settingsPage==0){
            group=NSUnionRect([root viewWithTag:69].frame,[root viewWithTag:70].frame);
        }else if([key isEqual:@"quickPin"]){
            group=NSUnionRect([root viewWithTag:74].frame,[root viewWithTag:75].frame);
        }else group=[root viewWithTag:settingsPage==1?7:68].frame;
        return [settingsWindow convertRectToScreen:[root convertRect:group toView:nil]];
    }
    [settingsWindow orderOut:nil];
    [win orderFront:nil];
    if([key isEqual:@"top"] || [key isEqual:@"bottom"]){
        NSRect region=[key isEqual:@"top"]?NSUnionRect(search.frame,NSUnionRect(categoryButton.frame,batchButton.frame)):
            NSUnionRect(pauseButton.frame,gearButton.frame);
        return [win convertRectToScreen:[win.contentView convertRect:region toView:nil]];
    }
    if([key isEqual:@"list"])target=table.enclosingScrollView;
    else if([key isEqual:@"search"])target=search;
    else if([key isEqual:@"filter"])target=categoryButton;
    else if([key isEqual:@"batch"])target=batchButton;
    else if([key isEqual:@"pause"])target=pauseButton;
    else if([key isEqual:@"gear"])target=gearButton;
    else if(!rows.empty()){
        NSUInteger row=[guideCards indexOfObject:key];
        if(row==NSNotFound)row=0;
        [table scrollRowToVisible:row];
        [win.contentView layoutSubtreeIfNeeded];
        NSView *cell=[table viewAtColumn:0 row:row makeIfNecessary:YES];
        if([key isEqual:@"text"]){
            NSView *second=[table viewAtColumn:0 row:1 makeIfNecessary:YES];
            return [win convertRectToScreen:NSUnionRect([cell convertRect:cell.bounds toView:nil],[second convertRect:second.bounds toView:nil])];
        }
        target=cell;
        for(NSView *child in cell.subviews)if([child.identifier isEqual:key])target=child;
    }
    if(!target){
        NSView *list=table.enclosingScrollView;
        NSRect box=[list convertRect:list.bounds toView:nil];
        CGFloat height=MIN(88,NSHeight(box));
        if(!empty.hidden)box=[empty convertRect:empty.bounds toView:nil];
        else box=NSMakeRect(NSMinX(box),NSMaxY(box)-height,NSWidth(box),height);
        return [win convertRectToScreen:box];
    }
    return [win convertRectToScreen:[target convertRect:target.bounds toView:nil]];
}
-(void)presentGuide:(GuideMode)mode automatic:(BOOL)automatic{
    if(guide){[self showPanel];return;}
    NSArray *keys=@[@"⌥ V",@"⇧ ⌘ V",@"⌃ ⌥ V",@"⌥ ⌘ V"];
    NSUInteger choice=[prefs integerForKey:@"key"];
    BOOL wasSettings=settingsWindow.visible,wasHistory=win.visible;
    NSInteger savedPage=settingsPage;
    NSRect savedSettings=settingsWindow.frame,savedPanel=win.frame;
    NSPoint savedScroll=table.visibleRect.origin;
    NSScreen *screen=wasSettings?settingsWindow.screen:win.screen;
    if(!screen)screen=NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    if(!screen){if(automatic)[self finishLaunch];return;}
    [settingsWindow orderOut:nil];
    int savedWidth=previewWidth;
    previewWidth=MIN(MAX(320,savedWidth),MAX(320,(int)NSWidth(screen.visibleFrame)-440));
    [self placePanelOn:screen height:0];
    previewWidth=savedWidth;
    NSString *savedSearch=search.stringValue;
    NSIndexSet *selection=table.selectedRowIndexes.copy;
    NSInteger savedCategory=category;
    BOOL wasBatch=batchMode;
    search.stringValue=@"";category=0;batchMode=NO;
    [self localizePanel];[self layoutPanelControls];
    [self showGuideCards];
    [win.contentView layoutSubtreeIfNeeded];[win orderFront:nil];
    guide=[[GuideController alloc] initForMode:mode shortcut:keys[choice<keys.count?choice:0] pinKey:stickerHot?stickerChoices()[registeredStickerKey]:nil screen:screen];
    guide.window.appearance=win.appearance;
    __weak App *owner=self;
    guide.target=^NSRect(NSString *key){return [owner guideTarget:key screen:screen];};
    guide.onDismiss=^{
        App *app=owner;if(!app)return;
        if(automatic)[prefs setObject:localVersion() forKey:guideVersionKey];
        [app->settingsWindow orderOut:nil];
        app->settingsPage=savedPage;
        app->guideCards=nil;
        app->search.stringValue=savedSearch;app->category=savedCategory;app->batchMode=wasBatch;
        [app localizePanel];[app refresh];
        [app layoutPanelControls];
        if(wasHistory){
            if(selection.lastIndex<app->rows.size())[app->table selectRowIndexes:selection byExtendingSelection:NO];
            [app->win setFrame:savedPanel display:YES];
            [app->table sizeLastColumnToFit];
            [app->table scrollPoint:savedScroll];
        }else [app dismissPanel];
        if(wasSettings){
            [app drawPreferences];[app->settingsWindow setFrame:savedSettings display:YES];
            [app->settingsWindow makeKeyAndOrderFront:nil];
        }else if(wasHistory)[app->win makeKeyAndOrderFront:nil];
        dispatch_async(dispatch_get_main_queue(),^{
            app->guide=nil;
            if(automatic)[app finishLaunch];
        });
    };
    [NSApp activateIgnoringOtherApps:YES];
    [guide refreshPage];[guide.window makeKeyAndOrderFront:nil];
}
#include "Settings.inc"
-(void)setting:(NSMenuItem*)it{
    NSInteger tag=it.tag;
    NSString *error=nil;
    if(tag==1){[self pauseFor:paused?0:-1];return;}
    if(tag==105||tag==115||tag==160){[self pauseFor:tag-100];return;}
    if(tag==5){
        [prefs removeObjectForKey:@"panelHeight"];
        [self placePanelOn:win.screen ?: NSScreen.mainScreen height:0];
    }
    if(tag==7){[self permissionSettings];return;}
    if(tag==6){[self editPreviewWidth];return;}
    if(tag==2){
        BOOL on=![prefs boolForKey:@"paste"];[prefs setBool:on forKey:@"paste"];
        if(on&&!AXIsProcessTrusted())[self permissionSettings];
    }
    if(tag==3){
        NSError *err=nil;
        if(it.state)[SMAppService.mainAppService unregisterAndReturnError:&err];
        else [SMAppService.mainAppService registerAndReturnError:&err];
        if(err)error=err.localizedDescription;
        else if(SMAppService.mainAppService.status==SMAppServiceStatusRequiresApproval)[SMAppService openSystemSettingsLoginItems];
    }
    if(tag>=10&&tag<14&&!it.state&&![self bindKey:tag-10])error=dual(@"快捷键已被占用，请选择其他组合。",@"Shortcut in use. Choose another one.");
    if(tag>=20&&tag<23){[prefs setInteger:tag-20 forKey:@"theme"];[self applyTheme];}
    if(tag==40){[updater toggleAutomatic];return;}
    if(tag==41){[updater check:YES];return;}
    if(tag==30)[NSApp terminate:nil];
    if(error){NSAlert *a=[NSAlert new];a.messageText=error;[a runModal];}
    [self refreshKeepingSelection:YES];
}
-(BOOL)handleNumberPaste:(NSEvent*)event{
    if(batchMode || explicitSearch || search.stringValue.length || [(id)search.currentEditor hasMarkedText] ||
       (event.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption|NSEventModifierFlagShift)))return NO;
    NSString *chars=event.charactersIgnoringModifiers;
    if(chars.length!=1)return NO;
    unichar digit=[chars characterAtIndex:0];
    if(digit<'1'||digit>'9')return NO;
    NSInteger index=digit-'1';
    if(!event.isARepeat){
        if(index<rows.size())[self choose:index direct:YES];
        else NSBeep();
    }
    return YES;
}
-(void)buildWindow{
    previewWidth=testing ? defaultPreviewWidth : checkedWidth([prefs integerForKey:@"previewWidth"]);
    if(!previewWidth)previewWidth=defaultPreviewWidth;
    win=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,354,504) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskFullSizeContentView|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    win.minSize=NSMakeSize(minPreviewWidth+2*sideInset,280);win.maxSize=NSMakeSize(maxPreviewWidth+2*sideInset,CGFLOAT_MAX);
    for(NSWindowButton control:{NSWindowZoomButton,NSWindowCloseButton,NSWindowMiniaturizeButton})
        [win standardWindowButton:control].hidden=YES;
    win.titleVisibility=NSWindowTitleHidden;win.titlebarAppearsTransparent=YES;
    win.movableByWindowBackground=YES;win.level=NSFloatingWindowLevel;
    win.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary;
    win.delegate=self;win.releasedWhenClosed=NO;win.title=@"ClipCove";
    [self applyTheme];
    NSView *v=win.contentView;
    historyTitle=label(L(@"history"),14,YES);
    historyTitle.frame=NSMakeRect(10,471,146,22);historyTitle.cell.truncatesLastVisibleLine=YES;
    historyTitle.autoresizingMask=NSViewMinYMargin;[v addSubview:historyTitle];
    const CGFloat side=sideInset, listWidth=NSWidth(v.bounds)-2*side;
    search=[[NSSearchField alloc]initWithFrame:NSMakeRect(160,467,NSWidth(v.bounds)-172,29)];
    search.controlSize=NSControlSizeRegular;search.delegate=self;
    search.autoresizingMask=NSViewMinYMargin|NSViewWidthSizable;[v addSubview:search];
    categoryButton=[[NSPopUpButton alloc]initWithFrame:NSMakeRect(side,434,listWidth-88,25) pullsDown:NO];
    categoryButton.target=self;categoryButton.action=@selector(categoryChanged:);categoryButton.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin;[v addSubview:categoryButton];
    batchButton=[NSButton buttonWithTitle:dual(@"多选",@"Select") target:self action:@selector(batchAction:)];
    batchButton.frame=NSMakeRect(NSWidth(v.bounds)-85,434,80,25);batchButton.autoresizingMask=NSViewMinXMargin|NSViewMinYMargin;[v addSubview:batchButton];
    NSScrollView *sc=[[ClipCoveScrollView alloc]initWithFrame:NSMakeRect(side,34,listWidth,394)];
    sc.autoresizingMask=NSViewHeightSizable|NSViewWidthSizable;
    sc.drawsBackground=NO;sc.autohidesScrollers=YES;
    sc.verticalScroller=[[ClipCoveScroller alloc] initWithFrame:NSMakeRect(0,0,15,366)];
    sc.hasVerticalScroller=YES;

    PreviewTable *list=[[PreviewTable alloc]initWithFrame:sc.bounds];
    __weak App *owner=self;
    list.selectBatch=^BOOL(NSInteger i){
        App *a=owner;if(!a || !a->batchMode)return NO;
        NSMutableIndexSet *set=a->table.selectedRowIndexes.mutableCopy;
        if([set containsIndex:i])[set removeIndex:i];else [set addIndex:i];
        [a->table selectRowIndexes:set byExtendingSelection:NO];return YES;
    };
    list.fileMenu=^NSMenu*(NSEvent *event){return [owner menuForFileEvent:event];};
    list.resizeItem=^(NSInteger i,NSInteger height,BOOL save){[owner resizePreview:i height:height save:save];};
    table=list;table.headerView=nil;
    table.style=NSTableViewStylePlain;table.backgroundColor=NSColor.clearColor;
    table.rowHeight=64;table.intercellSpacing=NSMakeSize(0,3);
    NSTableColumn *col=[[NSTableColumn alloc]initWithIdentifier:@"clip"];col.minWidth=80;col.width=listWidth;
    [table addTableColumn:col];table.columnAutoresizingStyle=NSTableViewUniformColumnAutoresizingStyle;
    table.dataSource=self;table.delegate=self;table.target=self;table.action=@selector(click:);
    sc.documentView=table;[v addSubview:sc];[table sizeLastColumnToFit];
    empty=label(@"",13);empty.frame=NSMakeRect(8,220,NSWidth(v.bounds)-16,30);empty.alignment=NSTextAlignmentCenter;empty.textColor=NSColor.secondaryLabelColor;[v addSubview:empty];
    empty.autoresizingMask=NSViewMinYMargin|NSViewMaxYMargin|NSViewWidthSizable;
    footer=label(@"",13,YES);footer.frame=NSMakeRect(46,6,NSWidth(v.bounds)-92,21);footer.alignment=NSTextAlignmentCenter;[v addSubview:footer];
    footer.autoresizingMask=NSViewWidthSizable;
    pauseButton=button(self,@selector(toggleRecording:),@"pause.circle",L(@"pause"),NSMakeRect(5,1,32,32));
    gearButton=button(self,@selector(options:),@"gearshape",L(@"settings"),NSMakeRect(NSWidth(v.bounds)-37,1,32,32));
    gearButton.autoresizingMask=NSViewMinXMargin;
    [v addSubview:pauseButton];[v addSubview:gearButton];[self localizePanel];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown|NSEventMaskLeftMouseDown handler:^NSEvent*(NSEvent *e){
        if(e.type==NSEventTypeLeftMouseDown){
            if(e.window==self->win)self->explicitSearch=NSPointInRect([self->search convertPoint:e.locationInWindow fromView:nil],self->search.bounds);
            return e;
        }
        if(self->guide || self->modal)return e;
        if((e.modifierFlags & NSEventModifierFlagCommand) && e.keyCode==43){[self options:nil];return nil;}
        if(self->settingsWindow.keyWindow){
            if(e.keyCode==53 || ((e.modifierFlags&NSEventModifierFlagCommand)&&e.keyCode==13)){[self->settingsWindow close];return nil;}
            if((e.modifierFlags&NSEventModifierFlagCommand)&&e.keyCode==12){[NSApp terminate:nil];return nil;}
            return e;
        }
        if(e.keyCode==kVK_ANSI_V && self->hot){
            NSEventModifierFlags flags[]={NSEventModifierFlagOption,NSEventModifierFlagCommand|NSEventModifierFlagShift,NSEventModifierFlagControl|NSEventModifierFlagOption,NSEventModifierFlagCommand|NSEventModifierFlagOption};
            NSInteger idx=[prefs integerForKey:@"key"];
            if(idx>=0 && idx<4 && (e.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption|NSEventModifierFlagShift))==flags[idx]){
                if(!e.isARepeat)[self toggle];
                return nil;
            }
        }
        if(!self->win.keyWindow || e.window!=self->win || NSApp.modalWindow || self->win.attachedSheet)return e;
        if((e.modifierFlags & NSEventModifierFlagCommand) && e.keyCode==kVK_ANSI_F){
            self->explicitSearch=YES;[self->win makeFirstResponder:self->search];[self->search selectText:nil];return nil;
        }
        if([self handleNumberPaste:e])return nil;
        if((e.modifierFlags&NSEventModifierFlagCommand) && (e.modifierFlags&NSEventModifierFlagShift) && e.keyCode==9 && self->sequence.count){[self nextSequence:nil];return nil;}
        if(e.keyCode==49 && !self->search.stringValue.length && !self->batchMode){[self showLargePreview:self->table.selectedRow];return nil;}
        if((e.modifierFlags&NSEventModifierFlagCommand) && (e.modifierFlags&NSEventModifierFlagShift) && e.keyCode==35){[self restorePlain:self->table.selectedRow];return nil;}
        id editor=self->search.currentEditor;
        if([editor hasMarkedText])return e;
        NSInteger i=self->table.selectedRow;
        if(e.modifierFlags&NSEventModifierFlagCommand){
            NSDictionary *actions=@{@"v":@"paste:",@"c":@"copy:",@"x":@"cut:",@"a":@"selectAll:",@"z":@"undo:"};
            NSString *sel=actions[e.charactersIgnoringModifiers.lowercaseString];
            if(sel&&[NSApp sendAction:NSSelectorFromString(sel) to:nil from:nil])return nil;
            if(e.keyCode==51){[self change:i pin:NO];return nil;}
            if(e.keyCode==12){[NSApp terminate:nil];return nil;}
        }
        switch(e.keyCode){
            case 53:if(self->search.stringValue.length || self->explicitSearch){self->explicitSearch=NO;self->search.stringValue=@"";[self refresh];}else [self hide];return nil;
            case 125:case 126:[self selectRow:i+(e.keyCode==125?1:-1)];return nil;
            case 36:case 76:if(e.modifierFlags&NSEventModifierFlagControl)[self change:i pin:YES];else [self choose:i];return nil;
            case 117:case 51:if(!self->search.stringValue.length){[self change:i pin:NO];return nil;}break;
        }
        if(!editor&&e.characters.length&&!(e.modifierFlags&NSEventModifierFlagCommand))[self->win makeFirstResponder:self->search];
        return e;
    }];
}
-(void)applicationDidFinishLaunching:(NSNotification*)note{
    setLanguage(testing?@"zh-Hans":[prefs stringForKey:@"uiLanguage"]);
    styledClips=[NSCache new];styledClips.countLimit=30;styledClips.totalCostLimit=8000000;
    thumbs=[NSCache new];thumbs.countLimit=32;
    previewQueue=[NSOperationQueue new];previewQueue.maxConcurrentOperationCount=2;
    previewQueue.qualityOfService=NSQualityOfServiceUserInitiated;
    cachedKeys=[NSMutableSet set];
    if(testing){
        imageCache=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        [self test];return;
    }
    imageCache=[[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"app.clipcove.mac/Images"];
    for(NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:imageCache.path error:nil]){
        if([name rangeOfString:@"^ClipCove-[0-9a-f]{16}[.]png$" options:NSRegularExpressionSearch].location!=NSNotFound)
            [cachedKeys addObject:[name substringWithRange:NSMakeRange(9,16)]];
    }
    NSString *folder=[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/ClipCove"];
    BOOL returning=[prefs boolForKey:permissionIntroKey] ||
        [NSFileManager.defaultManager fileExistsAtPath:[folder stringByAppendingPathComponent:@"history.db"]];
    if(![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil]){[self fail];return;}
    try{
        store=std::make_unique<Store>([folder stringByAppendingPathComponent:@"history.db"].fileSystemRepresentation);
        history=std::make_unique<HistoryService>(*store,clock_,[prefs boolForKey:@"historyLimitDisabled"]?INT_MAX:savedLimit());
    }catch(...){[self fail];return;}
    [self pruneImageCache];
    paused=[prefs boolForKey:@"paused"];
    pb=NSPasteboard.generalPasteboard;last=pb.changeCount;
    [self buildWindow];
    status=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    status.button.image=icon(paused?@"pause.circle":@"clipboard");status.button.target=self;status.button.action=@selector(statusClicked:);
    [status.button sendActionOn:NSEventMaskLeftMouseUp|NSEventMaskRightMouseUp];
    status.button.toolTip=@"ClipCove";
    updater=[ClipUpdater new];
    __weak App *app=self;
    updater.canPrompt=^BOOL{App *a=app;return a && !a->guide && !a->modal && !a->failed && !a->win.inLiveResize;};
    updater.markModal=^(BOOL active){App *a=app;if(a)a->modal=active;};
    [NSNotificationCenter.defaultCenter addObserverForName:@"ClipUpdateFinished" object:updater queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
        App *a=app;if(a && a->settingsWindow.visible && a->settingsPage==5)[a drawPreferences];
    }];
    [updater start];
    if([[NSString stringWithContentsOfFile:updateFlag() encoding:NSUTF8StringEncoding error:nil] isEqual:localVersion()])
        [NSFileManager.defaultManager removeItemAtPath:updateFlag() error:nil];
    EventTypeSpec spec={kEventClassKeyboard,kEventHotKeyPressed};
    OSStatus handler=InstallEventHandler(GetApplicationEventTarget(),shortcut,1,&spec,(__bridge void*)self,nullptr);
    if(handler!=noErr||![self bindKey:[prefs integerForKey:@"key"]]){
        NSAlert *a=[NSAlert new];a.messageText=dual(@"快捷键不可用，请点面板齿轮更换快捷键。",@"Shortcut unavailable. Choose another in Preferences.");[a runModal];
    }
    RegisterEventHotKey(kVK_ANSI_V,controlKey|shiftKey,{'ClCv',2},GetApplicationEventTarget(),kEventHotKeyExclusive,&sequenceHot);
    if(handler==noErr && ![prefs boolForKey:@"stickerShortcutOff"])
        [self bindStickerShortcut:stickerChoice()];
    [NSTimer scheduledTimerWithTimeInterval:0.45 repeats:YES block:^(NSTimer*){[self capture];}];
    dispatch_async(dispatch_get_main_queue(),^{
        GuideMode mode=launchGuide(prefs,localVersion(),returning);
        if(mode==GuideMode::none)[self finishLaunch];
        else [self presentGuide:mode automatic:YES];
    });
}
-(void)test{
    NSArray *samples=@[@[@"$$\\frac{1}{2} + \\sqrt{x}$$",@"LaTeX"],@[@"# 一级标题\n- **列表**",@"Markdown"],@[@"def add(x):\n    return x + 1",@"Python"],@[@"const x = 1;",@"JavaScript"],@[@"普通文本",@"文本"],@[@"https://github.com",@"链接"],@[@"SELECT id FROM clips",@"SQL"],@[@"{\"a\":1}",@"JSON"],@[@"#include <iostream>",@"C++"]];
    NSString *tableSample=NSProcessInfo.processInfo.environment[@"CLIPCOVE_TEST_TABLE"] ?: @"\\begin{tabular}{|l|c|r|}\n\\hline\nA & B & C \\\\\n\\hline\nD & E & F \\\\\n\\hline\n\\end{tabular}";
    samples=[samples arrayByAddingObject:@[tableSample,@"LaTeX"]];
    for(NSArray *pair in samples)assert([detectText(pair[0],NO) isEqual:pair[1]]);
    renderer=[TextRenderer new];
    NSView *cards=[[NSView alloc]initWithFrame:NSMakeRect(0,0,300,320)];
    for(int i=0;i<4;i++){
        NSTextField *field=label(@"",14);
        field.frame=NSMakeRect(0,i*90,285,i==3?51:80);[cards addSubview:field];
        [renderer render:samples[i==3?samples.count-1:i][0] kind:samples[i==3?samples.count-1:i][1] label:field dark:i==1];
    }
    NSDate *timeout=[NSDate dateWithTimeIntervalSinceNow:12];
    while((renderer.busy||renderer.jobs.count) && timeout.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    for(int i=0;i<4;i++){
        NSImageView *snapshot=(NSImageView*)cards.subviews[2*i+1];
        printf("Rendered %d: %.0f x %.0f\n",i,snapshot.image.size.width,snapshot.image.size.height);
        assert(snapshot.image && cards.subviews[2*i].hidden);
        NSBitmapImageRep *pixels=[NSBitmapImageRep imageRepWithData:snapshot.image.TIFFRepresentation];
        NSUInteger ink=0,clear=0,colored=0;
        for(int y=0;y<pixels.pixelsHigh;y+=2)for(int x=0;x<pixels.pixelsWide;x+=2){
            NSColor *c=[[pixels colorAtX:x y:y] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
            if(c.alphaComponent<0.05)clear++;
            else if(c.alphaComponent>0.3){ink++;if(fabs(c.redComponent-c.blueComponent)>0.1)colored++;}
        }
        printf("Ink %lu clear %lu colored %lu\n",ink,clear,colored);
        assert(ink>15 && clear>100 && (i!=2 || colored>5));
    }
    __block BOOL tableOK=NO;
    [renderer.web evaluateJavaScript:@"(()=>{const t=document.querySelector('table');return t.rows.length===2 && t.offsetHeight<=51 && [...t.rows].every(r=>r.cells.length===3 && [...r.cells].map(c=>c.style.textAlign).join()==='left,center,right' && r.cells[0].style.borderBottomWidth==='1px' && r.cells[2].style.borderRightWidth==='1px')})()" completionHandler:^(id result,NSError *error){tableOK=[result boolValue];}];
    while(!tableOK && timeout.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
    assert(tableOK);puts("PASS: 2x3 tabular, borders, l/c/r alignment, compact height");
    NSString *titleSource=@"\\title{我的第一个 \\LaTeX 文档}\\\n\\author{张三}\\\n\\date{\\today}\\\n\\maketitle";
    assert([detectText(titleSource,NO) isEqual:@"LaTeX"]);
    samples=[samples arrayByAddingObject:@[titleSource,@"LaTeX"]];
    NSTextField *titleLabel=label(@"",14);
    titleLabel.frame=NSMakeRect(0,0,285,51);[cards addSubview:titleLabel];
    [renderer render:titleSource kind:@"LaTeX" label:titleLabel dark:NO];
    while((renderer.busy||renderer.jobs.count) && timeout.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
    assert(titleLabel.hidden);
    __block BOOL titleOK=NO;
    [renderer.web evaluateJavaScript:@"(()=>{const t=document.querySelector('section');return t && t.offsetHeight<=51 && t.querySelector('.title .katex')!==null && t.querySelector('.author').textContent==='张三' && t.querySelector('.date').textContent.includes('年')})()" completionHandler:^(id value,NSError *error){titleOK=[value boolValue];}];
    while(!titleOK && timeout.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
    assert(titleOK);puts("PASS: compact title, LaTeX logo, author and local date");
    NSString *mixedDoc=[NSString stringWithUTF8String:R"latex(\documentclass{ctexart}
\usepackage{amsmath}
\newcommand{\RR}{\mathbb{R}}
\title{测试标题}\author{作者}\date{}\begin{document}\maketitle
\begin{abstract}摘要正文\end{abstract}
\section{计算}\textbf{加粗} 与 \emph{强调}，向量 $x\in\RR$，以及 \(y^2\)。
\begin{enumerate}\item 一\begin{itemize}\item 二\end{itemize}\item 三\end{enumerate}
\begin{align*}a&=b+c\\d&=e\end{align*}
\begin{equation}\begin{pmatrix}1&2\\3&4\end{pmatrix}\end{equation}
\begin{cases}x&x>0\\0&x\le0\end{cases}
\begin{theorem}命题\end{theorem}\begin{proof}证明正文\end{proof}
\begin{table}\centering\caption{表格}\begin{tabular}{lcr}
\toprule\multicolumn{2}{c}{合并列}&值\\\midrule
\textbf{甲}&乙&$x^2$\\\bottomrule
\end{tabular}\end{table}
\begin{figure}\includegraphics[width=4cm]{plot.png}\caption{示意图}\end{figure}
\begin{lstlisting}[language=python]
print(1)
\end{lstlisting}
\unknown{原样保留}\end{document})latex"];
    assert([detectText(mixedDoc,NO) isEqual:@"LaTeX"]);
    samples=[samples arrayByAddingObject:@[mixedDoc,@"LaTeX"]];
    __block BOOL checked=NO;
    NSString *inspection=@"await render(src,'LaTeX',450,430,true);"
        "const root=document.querySelector('main'), n=s=>root.querySelectorAll(s).length;"
        "return [n('h2'),n('ol>li'),n('ul>li'),n('.katex'),n('.rawTeX'),n('td[colspan]'),n('figcaption'),n('pre'),n('img'),n('em'),n('.date'),root.textContent.includes('原样保留'),root.textContent.includes('证明正文')];";
    [renderer.web callAsyncJavaScript:inspection arguments:@{@"src":mixedDoc} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id result,NSError *error){
        NSArray *expected=@[@1,@2,@1,@6,@0,@1,@2,@1,@0,@1,@0,@YES,@YES];
        if(![result isEqual:expected])NSLog(@"mixed document: %@ %@",result,error);
        assert([result isEqual:expected]);checked=YES;
    }];
    while(!checked && timeout.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
    assert(checked);puts("PASS: mixed Chinese document, macros, headings, nested lists, equations, matrix, cases, theorem, table, figure and code");
    NSString *suiteName=NSUUID.UUID.UUIDString;
    NSUserDefaults *permissions=[[NSUserDefaults alloc]initWithSuiteName:suiteName];
    assert(claimFirstPermissionCheck(permissions));
    assert(!claimFirstPermissionCheck(permissions));
    NSUserDefaults *reopened=[[NSUserDefaults alloc]initWithSuiteName:suiteName];
    assert(!claimFirstPermissionCheck(reopened));
    assert(![permissions boolForKey:@"paste"]);
    assert(launchGuide(permissions,@"1.3.0",NO)==GuideMode::welcome);
    assert(launchGuide(permissions,@"1.3.0",YES)==GuideMode::update);
    [permissions setObject:@"1.3.0" forKey:guideVersionKey];
    assert(launchGuide(reopened,@"1.3.0",YES)==GuideMode::none);
    assert(launchGuide(reopened,@"1.2.2",YES)==GuideMode::none);
    assert(launchGuide(reopened,@"1.10.0",YES)==GuideMode::update);
    [permissions removePersistentDomainForName:suiteName];
    assert([stickerChoices().firstObject isEqual:@"⌥ 1"]);
    assert([NSSet setWithArray:stickerChoices()].count==36);
    assert(![self bindStickerShortcut:-1] && ![self bindStickerShortcut:36]);
    NSMenu *statusMenu=[self statusContextMenu];
    assert(statusMenu.numberOfItems==5 && [statusMenu.itemArray[0] action]==@selector(showPanel));
    assert([statusMenu.itemArray[1] action]==@selector(toggleRecording:) && [statusMenu.itemArray[2] action]==@selector(options:));
    assert(statusMenu.itemArray[3].separatorItem && [statusMenu.itemArray[4] action]==@selector(terminate:) && statusMenu.itemArray[4].target==NSApp);
    paused=YES;assert([[[self statusContextMenu] itemAtIndex:1].title isEqual:L(@"resume")]);paused=NO;
    puts("PASS: status menu actions and pause state");
    puts("PASS: initial permission requests run once, independent of auto-paste");
    assert(validVersion(localVersion()) && !validVersion(@"1.0.9-beta") && !validVersion(@"1.0"));
    assert([@"1.0.10" compare:@"1.0.9" options:NSNumericSearch]==NSOrderedDescending);
    assert([localVersion() compare:@"1.0.4" options:NSNumericSearch]==NSOrderedDescending);
    assert(!stableVersion(@{@"tag_name":@"v1.0.10",@"draft":@NO,@"prerelease":@YES}));
    assert(!stableVersion(@{@"tag_name":@"v1.0.10",@"draft":@YES,@"prerelease":@NO}));
    pb=[NSPasteboard pasteboardWithUniqueName];
    NSString *testDB=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    store=std::make_unique<Store>(testDB.fileSystemRepresentation);
    history=std::make_unique<HistoryService>(*store,clock_,defaultLimit);
    auto copy=^(NSString *s){[self->pb clearContents];[self->pb setString:s forType:NSPasteboardTypeString];[self capture];};
    for(int count:{1,3,100}){
        Store test(":memory:");HistoryService model(test,clock_,count);
        for(int n=0;n<count;n++){
            auto key=std::to_string(n);model.add(key);assert(model.toggle_pin(key)==(n<count-1));
        }
        assert(model.add("fresh") && test.lookup("fresh"));
        test.set_pinned("fresh",true);
        assert(model.add("legacy-full") && test.lookup("legacy-full"));
        assert(test.pinnedCount()==count);
    }
    {
        ClipboardEntry legacy;legacy.kind=ClipKind::Image;legacy.image={std::byte{3},std::byte{4}};
        legacy.content=content_hash(legacy.image);legacy.pinned=true;legacy.previewHeight=184;
        legacy.created_at=clock_.now();store->add(legacy);store->setSource(legacy.content,@"/tmp/image.png");
        history.reset();store.reset();
        store=std::make_unique<Store>(testDB.fileSystemRepresentation);
        history=std::make_unique<HistoryService>(*store,clock_,defaultLimit);
        assert(history->add(legacy.content));
        auto k=imageKey(legacy.content);
        assert(history->entries().size()==2 && history->image(k)==legacy.image && store->lookup(k)->pinned);
        assert(store->lookup(k)->previewHeight==184 && [store->sourcePath(k) isEqual:@"/tmp/image.png"]);
        assert(!store->lookup(legacy.content)->pinned && history->image(legacy.content).empty());
        history->remove(k);history->remove(legacy.content);
    }
    puts("PASS: pin reserve, legacy full capacity, image/text isolation and migration");
    for(NSArray *pair in @[@[@"import SwiftUI",@"Swift"],@[@"package main\nfunc main() {}",@"Go"],@[@"# calculate\ndef run():\n    return 1",@"Python"],@[@"const url = \x60/abc\x60;",@"JavaScript"],@[@"#!/bin/bash\n# check\ngit status",@"Bash"],@[@"public class Test { Console.WriteLine(1); }",@"C#"],@[@"user_1",@"文本"],@[@"总价 $10，优惠 $2",@"文本"],@[@"items:\n  - apple",@"YAML"]]){
        assert([detectText(pair[0],NO) isEqual:pair[1]]);
    }
    auto previewCheck=^(NSString *text,NSString *kind,NSString *check){
        __block BOOL done=NO;
        NSString *js=[@"await render(src,kind,380,300,false);const r=document.querySelector('main');return " stringByAppendingString:check];
        [self->renderer.web callAsyncJavaScript:js arguments:@{@"src":text,@"kind":kind} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id val,NSError *err){assert(!err && [val boolValue]);done=YES;}];
        NSDate *end=[NSDate dateWithTimeIntervalSinceNow:5];
        while(!done && end.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
        assert(done);
    };
    previewCheck(@"| x | y |\n|---|---|\n|1|2|\n\n- [x] ~~test~~",@"Markdown",@"r.querySelectorAll('td').length===2 && !!r.querySelector('del') && r.innerText.includes('☑')");
    previewCheck(@"\\frac{1}{2}+\\begin{pmatrix}1\\\\2\\end{pmatrix}",@"LaTeX",@"!!r.querySelector('.mfrac') && !!r.querySelector('.mtable')");
    previewCheck(@"\\begin{tabular}{cc}a&b&c\\\\d&e&f\\end{tabular}",@"LaTeX",@"r.innerText.includes('a&b&c') && r.innerText.includes('d&e&f')");
    puts("PASS: language conflicts, GFM table/tasks, fraction with matrix and malformed table fallback");
    copy(@"override example");
    store->setMode("override example",@"Python");
    assert([store->mode("override example") isEqual:@"Python"]);
    history->clear_unpinned();assert(!store->mode("override example"));
    for(NSArray *pair in samples){
        copy(pair[0]);assert([self restore:history->entries().front()]);
        assert([[pb stringForType:NSPasteboardTypeString] isEqual:pair[0]]);
    }
    history->clear_unpinned();
    copy(@"  ");assert(history->entries().empty());
    copy(@"Hello 中文");copy(@"Hello 中文");assert(history->entries().size()==1);
    history->toggle_pin("Hello 中文");
    for(int j=0;j<120;j++)copy([NSString stringWithFormat:@"test%d",j]);
    assert(history->entries().size()==100&&history->entries()[0].pinned);
    assert(parseLimit(@"５００")==500 && !parseLimit(@"0") && !parseLimit(@"1.5") && !parseLimit(@"10001"));
    history->set_limit(3);
    assert(history->entries().size()==3&&history->entries()[0].pinned&&history->entries()[2].content=="test118");
    history->set_limit(150);
    copy(@"expanded");assert(history->entries().size()==4);
    history->set_limit(INT_MAX);
    for(int index=0;index<155;index++)copy([NSString stringWithFormat:@"without limit %d",index]);
    assert(history->entries().size()==159);
    history->set_limit(defaultLimit);
    assert(history->entries().size()==100 && history->entries().front().pinned);
    history->clear_unpinned();assert(history->entries().size()==1);
    // New features use an isolated pasteboard and database.
    auto baseHistory=std::move(history);auto baseStore=std::move(store);
    NSString *featureDB=[testDB stringByAppendingString:@".features"];
    store=std::make_unique<Store>(featureDB.fileSystemRepresentation);history=std::make_unique<HistoryService>(*store,clock_,100);
    [self buildWindow];
    for(GuideMode mode:{GuideMode::welcome,GuideMode::update}){
        if(mode==GuideMode::update){copy(@"Guide example");[self refresh];}
        [self presentGuide:mode automatic:NO];
        GuideController *tour=guide;
        assert(tour && tour.window.visible && NSEqualRects(tour.window.frame,tour.window.screen.frame));
        [self refreshKeepingSelection:YES];
        assert(rows.size()==8 && rows[1].kind==ClipKind::RichText && rows[3].kind==ClipKind::Image && rows[4].kind==ClipKind::Files);
        assert(history->entries().size()==(mode==GuideMode::welcome?0:1));
        [tour advance:nil];[tour previous:nil];
        for(NSUInteger step=0;step<tour.stepCount;step++){
            assert(tour.window.visible && !NSIsEmptyRect(tour.overlay.focusRect));
            assert(NSContainsRect(tour.overlay.bounds,tour.overlay.bubbleRect));
            assert(!NSIntersectsRect(tour.overlay.focusRect,tour.overlay.bubbleRect));
            [tour advance:nil];
        }
        NSDate *guideDeadline=[NSDate dateWithTimeIntervalSinceNow:3];
        while(guide && guideDeadline.timeIntervalSinceNow>0)
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
        assert(!guide && !win.visible && !settingsWindow.visible);
        if(mode==GuideMode::welcome)assert(rows.empty() && history->entries().empty());
        if(mode==GuideMode::update)history->remove("Guide example");
    }
    settingsPage=5;[self options:nil];
    NSRect initialSettings=settingsWindow.frame;
    [self presentGuide:GuideMode::welcome automatic:NO];
    NSSegmentedControl *navigation=nil;
    for(NSView *control in guide.overlay.subviews.firstObject.subviews)
        if([control isKindOfClass:NSSegmentedControl.class])navigation=(NSSegmentedControl*)control;
    assert(navigation.segmentCount==4 && rows.size()==8);
    navigation.selectedSegment=2;
    [navigation sendAction:navigation.action to:navigation.target];
    assert(navigation.selectedSegment==2 && !settingsWindow.visible);
    [guide advance:nil];[guide advance:nil];[guide advance:nil];
    assert(settingsWindow.visible && settingsPage==2);
    [guide previous:nil];assert(settingsPage==1);
    guide.overlay.navigate(0);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
    assert(!guide && settingsWindow.visible && settingsPage==5 && NSEqualRects(initialSettings,settingsWindow.frame));
    [settingsWindow orderOut:nil];
    puts("PASS: full-screen guide, empty and populated history, real anchors and restoration");
    copy(@"first sample");copy(@"second sample");
    assert(history->toggle_pin("first sample"));
    category=6;[self refresh];assert(rows.size()==1 && rows[0].pinned);
    category=1;[self refresh];assert(rows.size()==2);
    category=2;[self refresh];assert(rows.empty());
    category=0;[self refresh];
    store->setSourceApp(rows[0].content,@"com.example.Source");
    assert([store->sourceApp(rows[0].content) isEqual:@"com.example.Source"]);
    auto oldKey=rows[0].content;
    history.reset();store.reset();
    store=std::make_unique<Store>(featureDB.fileSystemRepresentation);
    history=std::make_unique<HistoryService>(*store,clock_,defaultLimit);
    assert([store->sourceApp(oldKey) isEqual:@"com.example.Source"]);
    [self refresh];
    [self restorePlain:0];assert([pb stringForType:NSPasteboardTypeString].length);
    [win orderFrontRegardless];
    [self batchAction:batchButton];assert(batchMode);
    NSPoint click0=[table convertPoint:NSMakePoint(100,NSMidY([table rectOfRow:0])) toView:nil];
    NSPoint click1=[table convertPoint:NSMakePoint(100,NSMidY([table rectOfRow:1])) toView:nil];
    for(NSValue *pos in @[[NSValue valueWithPoint:click0],[NSValue valueWithPoint:click1]]){
        NSEvent *event=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:pos.pointValue modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:win.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
        [table mouseDown:event];
    }
    assert(table.selectedRowIndexes.count==2);
    [NSRunLoop.currentRunLoop addTimer:[NSTimer timerWithTimeInterval:.15 repeats:NO block:^(NSTimer *t){
        assert(NSApp.modalWindow);[NSApp stopModalWithCode:NSAlertFirstButtonReturn];
    }] forMode:NSModalPanelRunLoopMode];
    [self batchAction:batchButton];
    assert(!batchMode && [[pb stringForType:NSPasteboardTypeString] containsString:@"first sample"] && [[pb stringForType:NSPasteboardTypeString] containsString:@"second sample"]);
    [NSRunLoop.currentRunLoop addTimer:[NSTimer timerWithTimeInterval:.15 repeats:NO block:^(NSTimer *t){
        assert(NSApp.modalWindow);
        NSScrollView *sc=(NSScrollView*)NSApp.modalWindow.contentView.subviews.lastObject;
        (void)sc;[NSApp stopModalWithCode:NSAlertSecondButtonReturn];
    }] forMode:NSModalPanelRunLoopMode];
    [self editClip:0];
    assert(history->entries().size()==2);
    [NSRunLoop.currentRunLoop addTimer:[NSTimer timerWithTimeInterval:.15 repeats:NO block:^(NSTimer *t){
        NSAlert *ignore=nil;(void)ignore;
        NSTextView *found=nil;
        for(NSView *v in NSApp.modalWindow.contentView.subviews)if([v isKindOfClass:NSScrollView.class])found=(NSTextView*)((NSScrollView*)v).documentView;
        if(!found){
            for(NSView *v in NSApp.modalWindow.contentView.subviews)
                for(NSView *u in v.subviews)if([u isKindOfClass:NSScrollView.class])found=(NSTextView*)((NSScrollView*)u).documentView;
        }
        assert(found);found.string=@"edited copy";[NSApp stopModalWithCode:NSAlertFirstButtonReturn];
    }] forMode:NSModalPanelRunLoopMode];
    [self editClip:0];assert(history->entries().size()==3 && history->entries()[1].content=="edited copy");
    history->remove("edited copy");
    copy(@"# preview test");
    [self refresh];
    [self showLargePreview:0];
    assert(auxiliaryWindows.count);
    NSWindow *previewWindow=[auxiliaryWindows.lastObject window];
    assert(previewWindow.styleMask==NSWindowStyleMaskBorderless && previewWindow.visible);
    NSEvent *previewSpace=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:previewWindow.windowNumber context:nil characters:@" " charactersIgnoringModifiers:@" " isARepeat:NO keyCode:49];
    [previewWindow sendEvent:previewSpace];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.4]];
    assert(!previewWindow.visible);
    [self showLargePreview:0];
    StickerWindow *pinWindow=(StickerWindow*)[auxiliaryWindows.lastObject window];
    StickerPinButton *previewPin=nil;for(NSView *v in pinWindow.contentView.subviews)if([v isKindOfClass:StickerPinButton.class])previewPin=(StickerPinButton*)v;
    assert(previewPin);[self stickerFromPreview:previewPin];
    assert(pinWindow.visible && pinWindow.level==NSFloatingWindowLevel && [pinWindow.windowController isKindOfClass:StickerController.class]);
    assert(![pinWindow.contentView.subviews containsObject:previewPin]);[pinWindow close];
    // Clipboard-to-sticker conversion uses the isolated test pasteboard.
    auto verifySticker=[&](){
        NSDate *until=[NSDate dateWithTimeIntervalSinceNow:5];
        while(![auxiliaryWindows.lastObject window].visible && until.timeIntervalSinceNow>0)
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];
        NSWindow *floating=[auxiliaryWindows.lastObject window];
        assert(floating.visible && [floating.windowController isKindOfClass:StickerController.class]);
        NSRect available=floating.screen.visibleFrame;
        assert(fabs(NSMidX(floating.frame)-NSMidX(available))<=1);
        assert(fabs(NSMidY(floating.frame)-NSMidY(available))<=1);
        StickerCanvas *surface=(StickerCanvas*)floating.contentView.subviews.lastObject;
        assert(surface.image.isValid && surface.image.size.width>0);
        [floating close];
    };
    auto pinCard=[&](NSInteger index){
        [table scrollRowToVisible:index];[win.contentView layoutSubtreeIfNeeded];
        NSView *cell=[table viewAtColumn:0 row:index makeIfNecessary:YES];
        NSButton *pin=nil;
        for(NSView *child in cell.subviews)if([child.identifier isEqual:@"sticker"])pin=(NSButton*)child;
        assert(pin && [table rowForView:pin]==index);
        NSInteger before=pb.changeCount;
        [pin performClick:nil];verifySticker();assert(pb.changeCount==before);
    };
    NSAppearance *matrixAppearance=win.appearance;
    win.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    for(NSArray *sample in @[
        @[@"普通黑色文字",NSColor.blackColor,@NO],
        @[@"红色文字",NSColor.redColor,@YES],
        @[@"蓝色文字",NSColor.blueColor,@YES],
        @[@"灰色文字",NSColor.grayColor,@NO],
        @[@"黑色和红色混合",NSColor.redColor,@YES,@YES],
        @[@"$$x^2+1$$",NSColor.blueColor,@YES],
        @[@"def example(): return 1",NSColor.redColor,@YES],
        @[@"https://example.org/test",NSColor.blackColor,@NO]
    ]){
        NSString *value=sample[0];
        NSMutableAttributedString *original=[[NSMutableAttributedString alloc]initWithString:value attributes:@{
            NSFontAttributeName:[NSFont boldSystemFontOfSize:16],NSForegroundColorAttributeName:sample[1]}];
        if(sample.count>3)[original addAttribute:NSForegroundColorAttributeName value:NSColor.blackColor range:NSMakeRange(0,2)];
        NSData *rtf=[original RTFFromRange:NSMakeRange(0,original.length) documentAttributes:@{}];
        [pb clearContents];[pb setString:value forType:NSPasteboardTypeString];[pb setData:rtf forType:NSPasteboardTypeRTF];[self capture];[self refresh];
        NSInteger row=-1;
        for(NSInteger index=0;index<rows.size();index++)if(rows[index].content==bytes([value dataUsingEncoding:NSUTF8StringEncoding]))row=index;
        assert(row>=0);
        [win orderFrontRegardless];[table scrollRowToVisible:row];[win.contentView layoutSubtreeIfNeeded];
        NSView *card=[table viewAtColumn:0 row:row makeIfNecessary:YES];
        BOOL expected=[sample[2] boolValue];
        assert([card.subviews.firstObject isKindOfClass:PreviewBackdrop.class]==expected);
        [self showLargePreview:row];
        NSWindow *preview=[auxiliaryWindows.lastObject window];
        assert([preview.contentView.subviews.firstObject isKindOfClass:PreviewBackdrop.class]==expected);
        StickerPinButton *previewPin=nil;
        for(NSView *view in preview.contentView.subviews)if([view isKindOfClass:StickerPinButton.class])previewPin=(StickerPinButton*)view;
        assert(previewPin);[self stickerFromPreview:previewPin];
        assert([preview.windowController isKindOfClass:StickerController.class]);
        assert([preview.contentView.subviews.firstObject isKindOfClass:PreviewBackdrop.class]==expected);
        [preview close];
        [self pinText:value rich:original kind:detectText(value,YES)];
        NSWindow *sticker=[auxiliaryWindows.lastObject window];
        assert([sticker.contentView.subviews.firstObject isKindOfClass:PreviewBackdrop.class]==expected);
        [sticker close];
        history->remove(bytes([value dataUsingEncoding:NSUTF8StringEncoding]));
    }
    win.appearance=matrixAppearance;[self refresh];
    puts("PASS: real dark cards, previews, pinned previews and clipboard stickers for monochrome, colored text, code and links");
    [pb clearContents];[pb setString:@"ClipCove sticker sample" forType:NSPasteboardTypeString];
    [self pinClipboard];verifySticker();
    NSAppearance *savedAppearance=win.appearance;
    win.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    NSImage *darkText=[self textSticker:@"Dark text" rich:nil];
    NSBitmapImageRep *background=[NSBitmapImageRep imageRepWithData:darkText.TIFFRepresentation];
    assert([[background colorAtX:2 y:2] colorUsingColorSpace:NSColorSpace.sRGBColorSpace].redComponent<.1);
    NSAttributedString *whiteText=[[NSAttributedString alloc]initWithString:@"Rich" attributes:@{NSForegroundColorAttributeName:NSColor.blackColor}];
    NSAttributedString *coloredText=[[NSAttributedString alloc]initWithString:@"Rich" attributes:@{NSForegroundColorAttributeName:NSColor.redColor}];
    assert(!hasChromaticText(whiteText) && hasChromaticText(coloredText));
    assert(![[self textSticker:nil rich:whiteText] isKindOfClass:PaperStickerImage.class]);
    assert([[self textSticker:nil rich:coloredText] isKindOfClass:PaperStickerImage.class]);
    assert([[readableRichText(coloredText) attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:nil] redComponent]>.9);
    [self pinText:@"def test(): return 1" rich:nil kind:@"Python"];verifySticker();
    [self pinText:@"$$x^2$$" rich:nil kind:@"LaTeX"];verifySticker();
    for(NSString *theme in @[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]){
        win.appearance=[NSAppearance appearanceNamed:theme];
        NSImage *paper=[self textSticker:@"Rich" rich:coloredText];
        NSBitmapImageRep *pixels=[NSBitmapImageRep imageRepWithData:paper.TIFFRepresentation];
        assert([pixels colorAtX:2 y:2].alphaComponent<.01);
        [self openStickerImage:paper];
        NSWindow *panel=[auxiliaryWindows.lastObject window];
        PreviewBackdrop *backdrop=(PreviewBackdrop*)panel.contentView.subviews.firstObject;
        assert([backdrop isKindOfClass:PreviewBackdrop.class]);
        [backdrop applyGlass:NO];
        assert(backdrop.subviews.count==1 && CGColorGetAlpha(backdrop.subviews.lastObject.layer.backgroundColor)==1);
        [backdrop applyGlass:YES];
        NSVisualEffectView *effect=(NSVisualEffectView*)backdrop.subviews.firstObject;
        assert([effect isKindOfClass:NSVisualEffectView.class] && effect.blendingMode==NSVisualEffectBlendingModeBehindWindow);
        [panel setFrameOrigin:NSMakePoint(160,160)];
        StickerCanvas *canvas=(StickerCanvas*)panel.contentView.subviews.lastObject;
        NSBitmapImageRep *output=[NSBitmapImageRep imageRepWithData:canvas.renderedImage.TIFFRepresentation];
        NSColor *corner=[[output colorAtX:2 y:2] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        assert(corner.alphaComponent>.99 && corner.redComponent>.99);
        [panel close];
    }
    puts("PASS: live backdrop, solid toggle, transparent sticker ink and white export");
    win.appearance=savedAppearance;
    puts("PASS: dark text, rich contrast, code and formula stickers, shortcut choices");
    [win orderFrontRegardless];pinCard(0);
    for(int j=0;j<10;j++)copy([NSString stringWithFormat:@"Number %d",j]);
    [self refresh];pinCard(1);
    auto numberKey=[&](NSString *n,NSEventModifierFlags flags){
        return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:flags timestamp:0 windowNumber:win.windowNumber context:nil characters:n charactersIgnoringModifiers:n isARepeat:NO keyCode:kVK_ANSI_1];
    };
    assert(![self handleNumberPaste:numberKey(@"1",NSEventModifierFlagOption)]);
    assert(![self handleNumberPaste:numberKey(@"0",0)]);
    explicitSearch=YES;assert(![self handleNumberPaste:numberKey(@"2",0)]);explicitSearch=NO;
    search.stringValue=@"a";assert(![self handleNumberPaste:numberKey(@"3",0)]);search.stringValue=@"";
    batchMode=YES;assert(![self handleNumberPaste:numberKey(@"9",0)]);batchMode=NO;
    for(int i=1;i<=9;i++){
        assert([self handleNumberPaste:numberKey(@(i).stringValue,0)]);
        assert([[pb stringForType:NSPasteboardTypeString] isEqual:str(rows[i-1].content)]);
    }
    for(int j=0;j<10;j++)history->remove("Number "+std::to_string(j));
    [self refresh];
    puts("PASS: 1–9 in display order, search and modifier guards, Markdown and text pins");
    // Exercise sticker drawing and export on an isolated image, without touching the system pasteboard.
    NSImage *stickerSample=[[NSImage alloc]initWithSize:NSMakeSize(200,150)];
    [stickerSample lockFocus];[NSColor.whiteColor setFill];NSRectFill(NSMakeRect(0,0,200,150));[stickerSample unlockFocus];
    StickerController *sticker=[[StickerController alloc]initWithImage:stickerSample];
    [sticker showWindow:nil];
    StickerCanvas *canvas=nil;
    for(NSView *v in sticker.window.contentView.subviews)if([v isKindOfClass:StickerCanvas.class])canvas=(StickerCanvas*)v;
    assert(canvas && sticker.window.level==NSFloatingWindowLevel);
    assert(sticker.window.styleMask==NSWindowStyleMaskBorderless && sticker.window.hasShadow && !canvas.editing);
    NSEvent *stickerSpace=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:sticker.window.windowNumber context:nil characters:@" " charactersIgnoringModifiers:@" " isARepeat:NO keyCode:49];
    [sticker.window sendEvent:stickerSpace];assert(canvas.editing && sticker.window.childWindows.count==1);
    [sticker beginEditing:nil];assert(canvas.editing && sticker.window.childWindows.count==1);
    NSMenuItem *editEntry=[canvas.menu itemWithTitle:@"编辑 / Edit"];
    assert(editEntry.action==@selector(beginEditing:) && editEntry.target==sticker);
    NSMenuItem *opacityEntry=[canvas.menu itemWithTitle:@"透明度 / Opacity"];
    assert(opacityEntry.action==@selector(showOpacity:) && opacityEntry.target==sticker);
    [NSApp sendAction:opacityEntry.action to:opacityEntry.target from:opacityEntry];
    assert(canvas.editing && sticker.window.childWindows.count==1 && !canvas.toolSelected);
    [sticker setOpacityValue:.42];assert(fabs(sticker.window.alphaValue-.42)<.001);
    [sticker changeOpacity:1];assert(fabs(sticker.window.alphaValue-.47)<.001);
    [sticker setOpacityValue:1];assert(sticker.window.alphaValue==1);
    [sticker.window sendEvent:stickerSpace];assert(!canvas.editing && sticker.window.childWindows.count==0);
    [sticker.window sendEvent:stickerSpace];assert(canvas.editing && !canvas.toolSelected);
    NSButton *drawTool=[NSButton new];drawTool.tag=4;[sticker selectTool:drawTool];assert(canvas.toolSelected);
    NSPoint start=[canvas convertPoint:NSMakePoint(20,20) toView:nil],end=[canvas convertPoint:NSMakePoint(120,100) toView:nil];
    for(NSNumber *type in @[@(NSEventTypeLeftMouseDown),@(NSEventTypeLeftMouseDragged),@(NSEventTypeLeftMouseUp)]){
        NSEvent *ev=[NSEvent mouseEventWithType:(NSEventType)type.integerValue location:type.integerValue==NSEventTypeLeftMouseDown?start:end modifierFlags:0 timestamp:0 windowNumber:sticker.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
        if(type.integerValue==NSEventTypeLeftMouseDown)[canvas mouseDown:ev];else if(type.integerValue==NSEventTypeLeftMouseDragged)[canvas mouseDragged:ev];else [canvas mouseUp:ev];
    }
    assert(canvas.marks.count==1);
    [sticker undo:nil];assert(canvas.marks.count==0);[sticker redo:nil];assert(canvas.marks.count==1);
    for(NSString *tool in @[@"mosaic",@"erase"]){
        canvas.tool=tool;
        for(NSNumber *type in @[@(NSEventTypeLeftMouseDown),@(NSEventTypeLeftMouseDragged),@(NSEventTypeLeftMouseUp)]){
            NSEvent *ev=[NSEvent mouseEventWithType:(NSEventType)type.integerValue location:type.integerValue==NSEventTypeLeftMouseDown?start:end modifierFlags:0 timestamp:0 windowNumber:sticker.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
            if(type.integerValue==NSEventTypeLeftMouseDown)[canvas mouseDown:ev];else if(type.integerValue==NSEventTypeLeftMouseDragged)[canvas mouseDragged:ev];else [canvas mouseUp:ev];
        }
    }
    assert(canvas.marks.count==3);
    CGFloat oldOpacity=sticker.window.alphaValue;
    NSEvent *down=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:sticker.window.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:125];
    [sticker.window sendEvent:down];assert(sticker.window.alphaValue<oldOpacity);
    NSSize oldSize=sticker.window.frame.size;[sticker zoomSticker:1.1];assert(sticker.window.frame.size.width>oldSize.width);
    NSBitmapImageRep *exported=[[NSBitmapImageRep alloc]initWithData:canvas.renderedImage.TIFFRepresentation];
    assert(exported.pixelsWide>0 && [exported representationUsingType:NSBitmapImageFileTypePNG properties:@{}].length>0);
    [sticker.window close];
    puts("PASS: floating sticker, pointer annotation and PNG export");
    history->remove("# preview test");
    category=0;history.reset();store.reset();[NSFileManager.defaultManager removeItemAtPath:featureDB error:nil];store=std::move(baseStore);history=std::move(baseHistory);
    [self refresh];
    puts("PASS: categories, favorites, source persistence, plain text, multi-select merge and edit cancel");
    [pb clearContents];[pb setString:@"secret" forType:NSPasteboardTypeString];[pb setString:@"1" forType:@"org.nspasteboard.ConcealedType"];[self capture];assert(history->entries().size()==1);
    [pb clearContents];[pb setString:@"ClipCove for Mac" forType:NSPasteboardTypeString];[pb setString:@"<b>ClipCove for Mac</b>" forType:NSPasteboardTypeHTML];[self capture];
    assert(history->entries()[1].kind==ClipKind::RichText);
    assert([self restore:history->entries()[1]]&&[[pb stringForType:NSPasteboardTypeHTML]hasPrefix:@"<b>"]);
    NSAttributedString *htmlPreview=[self styledText:history->entries()[1]];
    assert([htmlPreview.string isEqual:@"ClipCove for Mac"]);
    assert([NSFontManager.sharedFontManager traitsOfFont:[htmlPreview attribute:NSFontAttributeName atIndex:0 effectiveRange:nil]] & NSBoldFontMask);
    NSString *sample=@"ClipCove 中文标题";
    NSFont *headline=[NSFont fontWithName:@"TimesNewRomanPS-BoldItalicMT" size:28];
    assert(headline);
    NSMutableAttributedString *mixed=[[NSMutableAttributedString alloc] initWithString:sample attributes:@{
        NSFontAttributeName:headline,NSForegroundColorAttributeName:NSColor.systemRedColor,NSUnderlineStyleAttributeName:@1}];
    [mixed addAttribute:NSFontAttributeName value:[NSFont fontWithName:@"PingFangSC-Regular" size:13] range:NSMakeRange(9,4)];
    NSData *original=[mixed RTFFromRange:NSMakeRange(0,mixed.length) documentAttributes:@{}];
    auto putRich=^(NSData *data){
        [self->pb clearContents];
        [self->pb setString:sample forType:NSPasteboardTypeString];
        [self->pb setData:data forType:NSPasteboardTypeRTF];
        [self->pb setString:@"<b>ClipCove 中文标题</b>" forType:NSPasteboardTypeHTML];
        [self capture];
    };
    putRich(original);
    history.reset();store.reset();
    store=std::make_unique<Store>(testDB.fileSystemRepresentation);
    history=std::make_unique<HistoryService>(*store,clock_,defaultLimit);
    auto formatted=history->entries()[1];
    [self refresh];pinCard(1);
    assert(formatted.kind==ClipKind::RichText && [self restore:formatted]);
    assert([[pb dataForType:NSPasteboardTypeRTF] isEqual:original]);
    assert([[pb stringForType:NSPasteboardTypeString] isEqual:sample] && [pb dataForType:NSPasteboardTypeHTML].length);
    NSMutableAttributedString *line=[[NSMutableAttributedString alloc]initWithString:sample];
    styleExcerpt(line,[self styledText:formatted],NSMakeRange(0,sample.length));
    NSFont *display=[line attribute:NSFontAttributeName atIndex:0 effectiveRange:nil];
    assert([display.familyName isEqual:headline.familyName] && display.pointSize==18);
    assert(([NSFontManager.sharedFontManager traitsOfFont:display]&(NSBoldFontMask|NSItalicFontMask))==(NSBoldFontMask|NSItalicFontMask));
    assert([line attribute:NSUnderlineStyleAttributeName atIndex:0 effectiveRange:nil] && [line attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:nil]);
    assert([[line attribute:NSFontAttributeName atIndex:9 effectiveRange:nil] pointSize]==13);
    [mixed addAttribute:NSFontAttributeName value:[NSFont fontWithName:@"Menlo" size:12] range:NSMakeRange(0,8)];
    NSData *changed=[mixed RTFFromRange:NSMakeRange(0,mixed.length) documentAttributes:@{}];
    putRich(changed);
    assert(history->entries().size()==3 && [self restore:history->entries()[1]]);
    assert([[pb dataForType:NSPasteboardTypeRTF] isEqual:changed]);
    assert([[[[self styledText:history->entries()[1]] attribute:NSFontAttributeName atIndex:0 effectiveRange:nil] familyName] isEqual:@"Menlo"]);
    copy(sample);
    assert(!store->rtf(formatted.content) && history->entries()[1].kind==ClipKind::Text);
    [pb clearContents];[pb setData:original forType:NSPasteboardTypeRTF];[self capture];
    assert(history->entries()[1].kind==ClipKind::RichText);
    history->remove(history->entries()[1].content);
    assert(!store->rtf(formatted.content));
    puts("PASS: mixed fonts, size, bold italic, underline, color, HTML preview, exact RTF round trip, reopen and reformat");
    NSImage *im=[NSImage imageNamed:@"AppIcon"];assert(im);
    [pb clearContents];[pb setData:im.TIFFRepresentation forType:NSPasteboardTypeTIFF];[self capture];
    assert(history->entries()[1].kind==ClipKind::Image);
    assert([self restore:history->entries()[1]]&&[pb dataForType:NSPasteboardTypePNG].length);
    NSBitmapImageRep *bmp=[NSBitmapImageRep imageRepWithData:im.TIFFRepresentation];
    NSData *jpeg=[bmp representationUsingType:NSBitmapImageFileTypeJPEG properties:@{}];
    [pb clearContents];[pb setString:@"image caption" forType:NSPasteboardTypeString];[pb setData:jpeg forType:@"public.jpeg"];[self capture];
    assert(history->entries()[1].kind==ClipKind::Image && history->entries().size()==4);
    auto captured=history->entries()[1];
    NSString *key=str(captured.content.substr(5));
    NSInteger generation=pb.changeCount;
    NSMenuItem *show=[self imageMenu:captured].itemArray.firstObject;
    assert(show.action==@selector(revealImage:) && [show.representedObject isEqual:key]);
    NSURL *cache=[self imageLocation:key forceCache:NO];
    assert(cache && [[NSData dataWithContentsOfURL:cache] isEqual:[self imageData:captured]]);
    assert(generation==pb.changeCount);
    NSString *local=[testDB stringByAppendingString:@" 本地原图.jpg"];
    assert([jpeg writeToFile:local atomically:YES]);
    [pb clearContents];[pb setData:jpeg forType:@"public.jpeg"];
    [pb setString:[NSURL fileURLWithPath:local].absoluteString forType:NSPasteboardTypeURL];[self capture];
    assert([[[self imageLocation:key forceCache:NO] path] isEqual:local]);
    assert([[self imageLocation:key forceCache:YES] isEqual:cache]);
    assert([@"different" writeToFile:local atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    assert([[self imageLocation:key forceCache:NO] isEqual:cache]);
    [NSFileManager.defaultManager removeItemAtPath:local error:nil];
    [NSFileManager.defaultManager removeItemAtURL:cache error:nil];
    assert([[self imageLocation:key forceCache:NO] isEqual:cache] && [NSFileManager.defaultManager fileExistsAtPath:cache.path]);
    [pb clearContents];[pb setData:jpeg forType:@"public.jpeg"];[pb setString:@"https://example.org/a.jpg" forType:NSPasteboardTypeURL];[self capture];
    assert(!store->sourcePath(captured.content));
    history->remove(captured.content);[self pruneImageCache];
    assert(![NSFileManager.defaultManager fileExistsAtPath:cache.path]);
    [NSFileManager.defaultManager removeItemAtURL:imageCache error:nil];
    puts("PASS: local image URL, pixel-only cache, missing source fallback, cache recreation, cleanup");
    NSString *pic=[testDB stringByAppendingString:@" 测试.jpg"];
    assert([jpeg writeToFile:pic atomically:YES]);
    NSURL *picURL=[NSURL fileURLWithPath:pic];
    [pb clearContents];assert([pb writeObjects:@[picURL]]);[self capture];
    auto file=history->entries()[1];
    assert(file.kind==ClipKind::Files && [titleFor(file) containsString:@"图片文件"] && [pathsFor(file).firstObject isEqual:pic]);
    assert(history->image(file.content).empty()&&file.html.empty());
    [pb clearContents];assert(([pb writeObjects:@[picURL,[NSURL fileURLWithPath:testDB]]]));[self capture];
    history.reset();store.reset();
    store=std::make_unique<Store>(testDB.fileSystemRepresentation);
    history=std::make_unique<HistoryService>(*store,clock_,defaultLimit);
    auto group=history->entries()[1];
    assert(group.kind==ClipKind::Files && pathsFor(group).count==2 && [self restore:group]);
    NSArray *output=[pb readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    assert(output.count==2 && [[output[0] path] isEqual:pic] && [[output[1] path] isEqual:testDB]);
    assert([self restore:file]);
    [self buildWindow];
    assert(locales.count==21);
    settingsWindow=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,404,320) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    settingsWindow.releasedWhenClosed=NO;
    for(NSString *lang in locales){
        setLanguage(lang);
        assert([language isEqual:lang] && [catalog[lang] count]==59);
        for(settingsPage=0;settingsPage<6;settingsPage++){
            @autoreleasepool{
                [self drawPreferences];
                NSView *settingsBody=settingsWindow.contentView;
                if(settingsPage==0 || settingsPage==2){
                    NSView *upper=nil;
                    for(NSView *control in settingsBody.subviews)
                        if(control.tag==(settingsPage==0?64:5) && NSMinY(control.frame)<262)upper=control;
                    NSView *lower=[settingsBody viewWithTag:settingsPage==0?30:66];
                    assert(fabs(NSMidX(upper.frame)-NSMidX(settingsBody.bounds))<=.5);
                    assert(NSMinY(upper.frame)-NSMaxY(lower.frame)==8);
                    assert(NSMinX(upper.frame)==NSMinX(lower.frame));
                }
                if(settingsPage==0){
                    NSPopUpButton *limit=(NSPopUpButton*)[settingsBody viewWithTag:69];
                    assert(limit.titleOfSelectedItem.intValue==savedLimit());
                    assert(NSMaxX([settingsBody viewWithTag:70].frame)<=NSMinX(limit.frame));
                }
                if(settingsPage==4){
                    for(int tag:{80,81,82})assert(NSMaxX([settingsBody viewWithTag:tag].frame)==NSWidth(settingsBody.bounds)-20);
                }
                if(settingsPage==2){
                    for(NSInteger tag:{71,72,73}){
                        NSSlider *slider=(NSSlider*)[settingsWindow.contentView viewWithTag:tag];
                        NSTextField *field=(NSTextField*)[settingsWindow.contentView viewWithTag:tag+100];
                        assert(slider.minValue==(tag==71?100:10) && slider.maxValue==(tag==71?500:300));
                        assert(NSWidth(field.frame)>=90 && NSMinX(field.frame)>NSMaxX(slider.frame));
                        NSRect textRect=[field.cell drawingRectForBounds:field.bounds];
                        assert(fabs(NSMidY(textRect)-NSMidY(field.bounds))<=1 && field.alignment==NSTextAlignmentCenter);
                    }
                }
                for(NSView *item in settingsWindow.contentView.subviews){
                    assert(NSMinX(item.frame)>=0 && NSMaxX(item.frame)<=NSWidth(settingsWindow.contentView.bounds) && NSMinY(item.frame)>=0 && NSMaxY(item.frame)<=320);
                    if([item isKindOfClass:NSButton.class] && NSMinY(item.frame)>265){
                        NSButton *tab=(NSButton*)item;
                        CGFloat size=[tab.title sizeWithAttributes:@{NSFontAttributeName:tab.font}].width;
                        assert(size<=NSWidth(tab.frame)-4);
                    }
                }
            }
        }
    }
    settingsPage=0;setLanguage(@"zh-Hans");[self drawPreferences];
    assert([settingsWindow.title isEqual:@"偏好设置"]);
    assert(NSWidth(settingsWindow.contentView.bounds)==404);
    ClipboardEntry probe;probe.content="Hello";
    CGFloat small=[self naturalHeight:probe width:342];assert(small>=54 && small<=60);
    probe.content="A line of text that should wrap across multiple lines when the panel is narrow. Here comes a second sentence with more words.";
    assert([self naturalHeight:probe width:320]>small);
    assert([self naturalHeight:probe width:320]>[self naturalHeight:probe width:780]);
    probe.content=std::string(5000,'a');assert([self naturalHeight:probe width:320]==233);
    probe.kind=ClipKind::Image;probe.image_width=1000;probe.image_height=860;
    assert([self naturalHeight:probe width:342]==255);
    puts("PASS: 21 languages x 6 pages, automatic text wrap, maximum height and large images");
    [self refresh];[self selectRow:2];
    std::string chosen=rows[2].content;
    [win orderFrontRegardless];copy(@"background item");
    assert(table.selectedRow>=0 && rows[table.selectedRow].content==chosen);
    [win orderOut:nil];history->remove("background item");
    puts("PASS: selection survives incoming copy");
    NSString *document=[testDB stringByAppendingString:@".pdf"];
    NSView *page=[[NSView alloc]initWithFrame:NSMakeRect(0,0,220,300)];
    NSTextField *heading=label(@"ClipCove PDF",24,YES);heading.frame=NSMakeRect(10,160,200,50);[page addSubview:heading];
    assert([[page dataWithPDFInsideRect:page.bounds] writeToFile:document atomically:YES]);
    [pb clearContents];assert([pb writeObjects:@[[NSURL fileURLWithPath:document]]]);[self capture];
    auto pdf=history->entries()[1];
    [self refresh];
    NSImageView *photoView=tile(NSMakeRect(0,0,80,56)),*pdfView=tile(NSMakeRect(0,0,80,56));
    [self previewFile:pic inView:photoView];[self previewFile:document inView:pdfView];
    [table scrollRowToVisible:4];
    [win.contentView layoutSubtreeIfNeeded];
    NSView * __attribute__((objc_precise_lifetime)) imageCard=[table viewAtColumn:0 row:4 makeIfNecessary:YES];
    assert(imageCard && rows[4].kind==ClipKind::Image);
    pinCard(4);pinCard(1);
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:6];
    while((!photoView.tag||!pdfView.tag||![thumbs objectForKey:str(rows[4].content)])&&deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    assert(photoView.tag && photoView.image && pdfView.image && [thumbs objectForKey:str(rows[4].content)]);
    printf("JPEG preview %ld, PDF preview %ld, clipboard thumbnail %d\n",(long)photoView.tag,(long)pdfView.tag,[thumbs objectForKey:str(rows[4].content)]!=nil);
    for(NSInteger index : {1,4}){
        [self resizePreview:index height:220 save:YES];
        NSView *expanded=[table viewAtColumn:0 row:index makeIfNecessary:YES];
        assert(NSHeight([table frameOfCellAtColumn:0 row:index])==220);
        NSView *preview=expanded.subviews[index==4?1:0];assert([preview isKindOfClass:NSImageView.class]);
        assert(NSWidth(preview.frame)>290 && NSHeight(preview.frame)>150);
        [self resizePreview:index height:64 save:YES];
    }
    // Exercise actual Finder-style file URLs without opening windows in Finder.
    NSMutableArray<NSURL*> *many=[NSMutableArray array];
    for(int j=0;j<17;j++){
        NSString *path=[testDB stringByAppendingFormat:@"-%d.jpg",j];
        assert([jpeg writeToFile:path atomically:YES]);
        [many addObject:[NSURL fileURLWithPath:path]];
    }
    [pb clearContents];assert([pb writeObjects:many]);[self capture];[self refresh];
    assert(rows[1].previewHeight==210 && pathsFor(rows[1]).count==17);
    [win orderFrontRegardless];[table scrollRowToVisible:1];[win.contentView layoutSubtreeIfNeeded];
    auto currentCell=[&](){return [table viewAtColumn:0 row:1 makeIfNecessary:YES];};
    auto thumbnail=[&](int index)->NSImageView*{
        for(NSView *view in currentCell().subviews)
            if([view isKindOfClass:NSImageView.class] && view.identifier.integerValue==index)return (NSImageView*)view;
        return nil;
    };
    auto context=[&](int index){
        NSImageView *tileView=thumbnail(index);assert(tileView);
        NSPoint point=[tileView convertPoint:NSMakePoint(5,5) toView:nil];
        NSEvent *event=[NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:point modifierFlags:0
            timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:win.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
        NSMenu *menu=[table menuForEvent:event];
        assert([menu.itemArray.firstObject.representedObject isEqual:@[many[index].path]]);
        assert([menu.itemArray[1].representedObject count]==17);
        return menu;
    };
    assert(thumbnail(3));
    pinCard(1);[self pinClipboard];verifySticker();
    puts("PASS: rich text, image, PDF and file group stickers");
    NSMenu *menu=context(3);
    NSInteger originalCount=pb.changeCount;
    assert([menu.itemArray.firstObject action]==@selector(revealFiles:));
    assert([menu.itemArray.firstObject target]==self);
    assert(originalCount==pb.changeCount);
    [self configureGroup:[[menu itemWithTitle:dual(@"每行文件数",@"Files per row")].submenu itemWithTitle:@"3 列"]];
    [self configureGroup:[[menu itemWithTitle:dual(@"这组预览的宽度",@"Group width")].submenu itemWithTitle:@"260 pt"]];
    [win.contentView layoutSubtreeIfNeeded];
    assert(rows[1].gridWidth==260 && rows[1].gridColumns==3);
    assert(thumbnail(11) && !thumbnail(12));
    NSButton *forward=nil;
    for(NSView *v in currentCell().subviews)if([v isKindOfClass:NSButton.class] && v.tag==1)forward=(NSButton*)v;
    assert(forward);[self pageFiles:forward];[win.contentView layoutSubtreeIfNeeded];
    assert(!thumbnail(0) && thumbnail(16));context(16);
    [self refresh];assert(rows[1].gridWidth==260 && rows[1].gridColumns==3);
    assert([self restore:rows[1]]);
    assert([pb readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}].count==17);
    history->remove(rows[1].content);
    for(NSURL *url in many)[NSFileManager.defaultManager removeItemAtURL:url error:nil];
    [win orderOut:nil];
    puts("PASS: 17 files, individual Finder targets, group reveal, saved width/columns, paging, restore all");
    [NSFileManager.defaultManager removeItemAtPath:document error:nil];
    history->remove(pdf.content);
    [NSFileManager.defaultManager removeItemAtPath:pic error:nil];
    NSInteger oldCount=pb.changeCount;
    assert(![self restore:group] && pb.changeCount==oldCount);
    history->remove(file.content);history->remove(group.content);
    assert(history->entries().size()==3 && history->entries()[0].pinned);
    search.stringValue=@"中文";[self refresh];assert(rows.size()==1);
    search.stringValue=@"";[self refresh];assert(rows.size()==3);
    NSView *v=win.contentView;[v layoutSubtreeIfNeeded];
    NSScreen *screen=NSScreen.mainScreen;
    NSRect area=screen.visibleFrame;
    for(CGFloat h : {0.0, 380.0, 1.0, 10000.0, 504.0}){
        [self placePanelOn:screen height:h];
        [v layoutSubtreeIfNeeded];
        CGFloat expected=h==0?NSHeight(area):MIN(NSHeight(area),MAX(280.0,h));
        assert(NSMinX(win.frame)==NSMinX(area) && NSMaxY(win.frame)==NSMaxY(area));
        assert(NSHeight(win.frame)==expected && NSWidth(win.frame)==354);
        assert(NSHeight(v.bounds)-NSMaxY(search.frame)==8);
        assert(NSMinY(footer.frame)==6 && NSMinY(table.enclosingScrollView.frame)==34);
        assert(NSMaxY(table.enclosingScrollView.frame)==NSMinY(search.frame)-39);
        NSRect row=[table convertRect:[table frameOfCellAtColumn:0 row:0] toView:v];
        assert(NSMinX(search.frame)==160 && NSMaxX(search.frame)==NSWidth(v.bounds)-12);
        printf("Row margins: %.0f / %.0f\n",NSMinX(row),NSWidth(v.bounds)-NSMaxX(row));
        assert(NSMinX(row)==6 && NSMaxX(row)>=NSWidth(v.bounds)-14 && NSMaxX(row)<=NSWidth(v.bounds)-6);
        if(h==1.0){
            NSScrollView *scroll=table.enclosingScrollView;
            ClipCoveScroller *bar=(ClipCoveScroller *)scroll.verticalScroller;
            assert([bar isKindOfClass:ClipCoveScroller.class]);
            assert(NSWidth(scroll.contentView.frame)>=NSWidth(scroll.bounds)-8);
            // Compact rows can all fit. Expand the middle one to exercise overflow.
            [self resizePreview:1 height:155 save:NO];
            [v layoutSubtreeIfNeeded];
            [table scrollRowToVisible:2];
            assert(NSMinY(table.visibleRect)>0);
            [table scrollRowToVisible:0];
            assert(NSMinY(table.visibleRect)<=0);
            printf("Scroller: thumb %.0f, target %.0f, viewport %.0f\n",NSWidth(bar.thumbRect),NSWidth(bar.bounds),NSWidth(scroll.contentView.frame));
            assert(NSWidth(bar.thumbRect)==4 && NSWidth(bar.bounds)>4);
            [self resizePreview:1 height:-1 save:NO];
        }
        printf("Layout: %.0f x %.0f, list %.0f, origin %.0f %.0f\n",NSWidth(win.frame),expected,NSHeight(table.enclosingScrollView.frame),NSMinX(win.frame),NSMinY(win.frame));
    }
    NSBitmapImageRep *rep=[v bitmapImageRepForCachingDisplayInRect:v.bounds];
    [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
    [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]writeToFile:@"test.png" atomically:YES];
    [self change:1 pin:NO];assert(rows.size()==2);
    putRich(original);
    [pb clearContents];
    [pb setString:@"项目进度  Weekly Report" forType:NSPasteboardTypeString];
    [pb setString:@"<span style='font-family: Helvetica; color:#2184d0; font-size:16pt'><strong>项目进度</strong>  <i>Weekly Report</i></span>" forType:NSPasteboardTypeHTML];
    [self capture];
    [self refresh];
    NSAttributedString *inlineSample=[self styledText:rows[1]];
    NSMutableAttributedString *htmlLine=[[NSMutableAttributedString alloc]initWithString:titleFor(rows[1])];
    styleExcerpt(htmlLine,inlineSample,NSMakeRange(0,htmlLine.length));
    assert([NSFontManager.sharedFontManager traitsOfFont:[htmlLine attribute:NSFontAttributeName atIndex:6 effectiveRange:nil]] & NSItalicFontMask);
    assert([inlineSample attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:nil]);
    [win makeKeyAndOrderFront:nil];[win orderFrontRegardless];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    // Drive the same hit testing and mouse tracking as a drag on the card grip.
    auto dragPreview=[&](NSInteger row, CGFloat delta, NSInteger clicks){
        NSRect r=[table frameOfCellAtColumn:0 row:row];
        NSPoint p=[table convertPoint:NSMakePoint(NSMidX(r),NSMaxY(r)-4) toView:nil];
        auto mouse=[&](NSEventType type,CGFloat offset){
            return [NSEvent mouseEventWithType:type location:NSMakePoint(p.x,p.y-offset)
                modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:win.windowNumber
                context:nil eventNumber:0 clickCount:clicks pressure:1.0];
        };
        if(clicks==1){
            [NSApp postEvent:mouse(NSEventTypeLeftMouseUp,delta) atStart:YES];
            [NSApp postEvent:mouse(NSEventTypeLeftMouseDragged,delta) atStart:YES];
        }
        [win sendEvent:mouse(NSEventTypeLeftMouseDown,0)];
        [win.contentView layoutSubtreeIfNeeded];
    };
    NSInteger beforeDrag=pb.changeCount;
    NSAppearance *originalAppearance=win.appearance;
    for(NSString *themeName in @[NSAppearanceNameDarkAqua,NSAppearanceNameAqua]){
        BOOL darkTheme=[themeName isEqual:NSAppearanceNameDarkAqua];
        win.appearance=[NSAppearance appearanceNamed:themeName];
        NSAppearance *opposite=[NSAppearance appearanceNamed:darkTheme?NSAppearanceNameAqua:NSAppearanceNameDarkAqua];
        [opposite performAsCurrentDrawingAppearance:^{
            dragPreview(1,22,1);
        }];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.08]];
        [win displayIfNeeded];
        NSView *resized=[table viewAtColumn:0 row:1 makeIfNecessary:YES];
        NSView *surface=resized.subviews.firstObject;
        assert([surface isKindOfClass:PreviewBackdrop.class]);
        if(darkTheme){
            NSView *plain=[table viewAtColumn:0 row:0 makeIfNecessary:YES];
            assert(CGColorEqualToColor(plain.subviews.firstObject.layer.backgroundColor,NSColor.blackColor.CGColor));
            for(NSTextField *field in resized.subviews)if([field.identifier isEqual:@"body"]){
                NSColor *ink=[field.attributedStringValue attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:nil];
                assert([ink colorUsingColorSpace:NSColorSpace.sRGBColorSpace].redComponent<.6);
            }
        }else{
            NSView *plain=[table viewAtColumn:0 row:0 makeIfNecessary:YES];
            assert([plain.subviews.firstObject isKindOfClass:PreviewBackdrop.class]);
        }
        dragPreview(1,0,2);
    }
    win.appearance=originalAppearance;
    puts("PASS: resized card follows the window appearance under opposite drawing contexts");
    dragPreview(1,168-NSHeight([table frameOfCellAtColumn:0 row:1]),1);
    printf("Drag: %d, cell: %.0f\n",rows[1].previewHeight,NSHeight([table frameOfCellAtColumn:0 row:1]));
    assert(rows[1].previewHeight==168 && rows[0].previewHeight==64 && win.visible && beforeDrag==pb.changeCount);
    assert(NSHeight([table frameOfCellAtColumn:0 row:1])==168);
    NSView *expandedRow=[table viewAtColumn:0 row:1 makeIfNecessary:YES];
    NSTextField *expandedText=nil;for(NSView *view in expandedRow.subviews)if([view.identifier isEqual:@"body"])expandedText=(NSTextField*)view;
    assert(expandedText.maximumNumberOfLines==0 && NSHeight(expandedText.frame)>100);
    assert(!checkedWidth(99) && !checkedWidth(1201) && checkedWidth(parseLimit(@"６００"))==600);
    for(int width:{100,160,240,320,500,600,1200,defaultPreviewWidth}){
        CGFloat oldHeight=NSHeight(win.frame);
        [self applyPreviewWidth:width];
        [v layoutSubtreeIfNeeded];
        CGFloat expected=MIN(width+2*sideInset,NSWidth(win.screen.visibleFrame));
        NSRect cell=[table convertRect:[table frameOfCellAtColumn:0 row:1] toView:v];
        printf("Width %d: panel %.0f, row %.0f, height %.0f\n",width,NSWidth(win.frame),NSWidth(cell),NSHeight(cell));
        assert(NSWidth(win.frame)==expected && NSHeight(win.frame)==oldHeight);
        assert(NSWidth(search.frame)==expected-(expected<300?12:172) && NSWidth(footer.frame)==expected-92);
        assert(NSWidth(categoryButton.frame)>0 && NSMaxX(categoryButton.frame)<=NSMinX(batchButton.frame));
        assert(NSMinX(cell)==6 && NSMaxX(cell)>=expected-14 && NSMaxX(cell)<=expected-6);
        assert(NSHeight(cell)==168 && rows[0].previewHeight==64);
        for(NSView *item in v.subviews)assert(NSMaxX(item.frame)<=expected+0.5);
    }
    [self change:1 pin:YES];
    search.stringValue=@"项目进度";[self refresh];
    assert(rows.size()==1 && rows[0].previewHeight==168);
    history.reset();store.reset();
    store=std::make_unique<Store>(testDB.fileSystemRepresentation);
    history=std::make_unique<HistoryService>(*store,clock_,defaultLimit);
    [self refresh];assert(rows[0].previewHeight==168);
    assert([self restore:rows[0]] && [pb dataForType:NSPasteboardTypeHTML].length);
    dragPreview(0,0,2);
    assert(rows[0].previewHeight==64);
    [self resizePreview:0 height:3 save:YES];assert(rows[0].previewHeight==54);
    [self resizePreview:0 height:999 save:YES];assert(rows[0].previewHeight==480);
    [self resizePreview:0 height:64 save:YES];
    search.stringValue=@"";[self refresh];
    puts("PASS: event drag, independent heights, pin, search, reopen, double-click and bounds");
    [win display];
    NSView *panel=v.superview;
    NSBitmapImageRep *snapshot=[panel bitmapImageRepForCachingDisplayInRect:panel.bounds];
    [panel cacheDisplayInRect:panel.bounds toBitmapImageRep:snapshot];
    [[snapshot representationUsingType:NSBitmapImageFileTypePNG properties:@{}]writeToFile:@"formatted.png" atomically:YES];
    [self watchOutsideClicks];assert(outsideClickMonitor && win.visible);
    id observer=outsideClickMonitor;
    [self watchOutsideClicks];assert(observer==outsideClickMonitor);
    modal=YES;[self outsideMouseDown];assert(win.visible && outsideClickMonitor);
    modal=NO;[self outsideMouseDown];assert(!win.visible && !outsideClickMonitor);
    [win orderFrontRegardless];[self watchOutsideClicks];
    [self hide];assert(!win.visible && !outsideClickMonitor);
    puts("PASS: outside click dismissal, modal protection, monitor cleanup and reopen");
    history.reset();store.reset();
    [NSFileManager.defaultManager removeItemAtPath:testDB error:nil];
    [pb releaseGlobally];
    puts("PASS: private pasteboard, SQLite reopen, 100 default, custom limits, duplicates, pin/clear, privacy, HTML, TIFF, JPEG+text, files, multiple paths, missing file, search, render, delete");exit(0);
}
@end
int main(int argc,const char **argv){
    @autoreleasepool{
        umask(0077);
        if(argc>1&&!strcmp(argv[1],"--supervise-update"))return superviseUpdate(NSProcessInfo.processInfo.arguments);
        testing=argc>1&&!strcmp(argv[1],"--self-test");
        [NSApplication sharedApplication];static App *delegate;delegate=[App new];NSApp.delegate=delegate;[NSApp run];
    }
}

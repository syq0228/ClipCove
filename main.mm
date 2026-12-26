#import <Cocoa/Cocoa.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import <ImageIO/ImageIO.h>
#import <Carbon/Carbon.h>
#import <ServiceManagement/ServiceManagement.h>
#include <sys/stat.h>
#include "Store.hpp"
#include "core/Hash.hpp"
#include "RichPreview.hpp"
#include "TextPreview.hpp"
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
    if(e.kind==ClipKind::Image)return [NSString stringWithFormat:@"图片  %d × %d",e.image_width,e.image_height];
    if(e.kind==ClipKind::Files){
        NSArray<NSString*> *paths=pathsFor(e);
        NSString *tag=paths.count>1?[NSString stringWithFormat:@"%lu 个文件",(unsigned long)paths.count]:(imagePath(paths.firstObject)?@"图片文件":@"文件");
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
static constexpr int minPreviewWidth=320, defaultPreviewWidth=442, maxPreviewWidth=1200;
static constexpr CGFloat sideInset=6;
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
@property(nonatomic,copy) void (^resizeItem)(NSInteger,NSInteger,BOOL);
@end
@implementation PreviewTable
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
    NSWindow *win;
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
    EventHotKeyRef hot;
    BOOL modal,paused,failed;
    NSURL *imageCache;
    NSMutableSet<NSString*> *cachedKeys;
    NSCache *thumbs,*styledClips;
    TextRenderer *renderer;
    NSOperationQueue *previewQueue;
}
-(void)toggle;
-(void)showPanel;
@end
static OSStatus shortcut(EventHandlerCallRef,EventRef event,void *ctx){
    EventHotKeyID key={};
    if(GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,nullptr,sizeof(key),nullptr,&key)!=noErr||key.signature!='ClCv')return eventNotHandledErr;
    App *app=(__bridge App*)ctx;
    dispatch_async(dispatch_get_main_queue(),^{[app toggle];});
    return noErr;
}
@implementation App
-(void)fail{
    if(failed)return;
    failed=YES;
    dispatch_async(dispatch_get_main_queue(),^{
        NSAlert *a=[NSAlert new];a.messageText=@"无法读写 ClipCove 历史记录";
        a.informativeText=@"请检查应用支持目录的权限和可用磁盘空间，然后重新打开。";
        [a runModal];[NSApp terminate:nil];
    });
}
-(void)capture{
    if(failed||last==pb.changeCount)return;
    last=pb.changeCount;
    if(paused)return;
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
            if(c.text.starts_with(filePrefix) || c.text.size()>4000000)return;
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
        bool added=history->add(c);
        if(c.kind==ClipKind::Image)store->setSource(content_hash(c.image),origin);
        if(added && rtf.length)store->saveRTF(c.text,rtf);
        Query(store->db,"COMMIT").step();
        if(added)[self pruneImageCache];
        if(added && !c.text.empty())[styledClips removeObjectForKey:str(c.text)];
        if(added&&win.visible)[self refresh];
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
                    NSAlert *a=[NSAlert new];a.messageText=@"找不到原文件或无权访问";
                    a.informativeText=[NSString stringWithFormat:@"%@ 可能已移动或删除。请从访达重新复制。剪贴板未更改。",path.lastPathComponent];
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
-(void)refresh{
    rows.clear();
    try{
        for(auto &e:history->entries())
            if(!search.stringValue.length||[titleFor(e) localizedCaseInsensitiveContainsString:search.stringValue]){
                if(e.kind==ClipKind::Files && e.previewHeight<150 && pathsFor(e).count>1)e.previewHeight=210;
                rows.push_back(std::move(e));
            }
    }catch(...){[self fail];return;}
    empty.hidden=!rows.empty();
    empty.stringValue=search.stringValue.length?@"没有匹配的记录":(paused?@"已暂停记录":@"复制文字、图片或文件后，记录会显示在这里");
    footer.stringValue=[NSString stringWithFormat:@"%@    ↑ ↓ 选择     ↩ %@     ⌃↩ 置顶     esc 关闭",paused?@"已暂停":[NSString stringWithFormat:@"%zu 条",rows.size()],[prefs boolForKey:@"paste"]&&AXIsProcessTrusted()?@"粘贴":@"复制"];
    [table reloadData];[self selectRow:0];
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
    if(!result.length && !entry.html.empty())
        result=inlineHTML([NSData dataWithBytes:entry.html.data() length:entry.html.size()]);
    if(!result)result=[[NSAttributedString alloc]initWithString:@""];
    [styledClips setObject:result forKey:key cost:rtf.length+entry.html.size()+result.length*4];
    return result;
}
-(CGFloat)tableView:(NSTableView*)t heightOfRow:(NSInteger)i{
    return i>=0 && i<(NSInteger)rows.size()?rows[i].previewHeight:64;
}
-(void)resizePreview:(NSInteger)i height:(NSInteger)requested save:(BOOL)save{
    if(i<0 || i>=(NSInteger)rows.size())return;
    BOOL group=rows[i].kind==ClipKind::Files && pathsFor(rows[i]).count>1;
    int height=(int)MIN(480,MAX(group?150:48,requested));
    if(requested==-1)height=group?210:64;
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
        alert.messageText=@"找不到原文件或无法访问";
        alert.informativeText=@"原文件可能已移动、改名或删除。请在访达中重新复制。";
        [alert addButtonWithTitle:@"取消"];
        if(urls.count)[alert addButtonWithTitle:@"显示仍可访问的文件"];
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
        NSMenuItem *one=add(menu,@"在访达中显示",@selector(revealFiles:),@[paths[index]],0,NO);
        one.toolTip=paths[index];
    }
    if(paths.count>1){
        add(menu,@"在访达中显示全部文件",@selector(revealFiles:),paths,0,NO);
        [menu addItem:NSMenuItem.separatorItem];
        NSMenu *sizes=[NSMenu new],*cols=[NSMenu new];
        [menu addItemWithTitle:@"这组预览的宽度" action:nil keyEquivalent:@""].submenu=sizes;
        for(int n:{0,200,260,320,400,520,680,900,1100})
            add(sizes,n?[NSString stringWithFormat:@"%d pt",n]:@"铺满卡片",@selector(configureGroup:),paths,-1-n,width==n);
        [menu addItemWithTitle:@"每行文件数" action:nil keyEquivalent:@""].submenu=cols;
        for(int n=0;n<=12;n++)
            add(cols,n?[NSString stringWithFormat:@"%d 列",n]:@"自动",@selector(configureGroup:),paths,n,columns==n);
        [menu addItemWithTitle:@"调整整个面板宽度…" action:@selector(openWidth:) keyEquivalent:@""].target=self;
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
        std::string idKey=key.UTF8String;
        if(!force){
            NSString *path=store->sourcePath(idKey);
            BOOL directory=NO;
            if(path.length && [fm fileExistsAtPath:path isDirectory:&directory] && !directory && [fm isReadableFileAtPath:path])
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
            q.bind(1,key.UTF8String);sqlite3_bind_int(q.s,2,int(ClipKind::Image));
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
        NSAlert *alert=[NSAlert new];alert.messageText=@"无法显示图片";
        alert.informativeText=@"请确认历史记录仍在，并检查本机缓存目录是否可写、磁盘空间是否充足。";
        [alert runModal];modal=prior;return;
    }
    [self dismissPanel];
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[url]];
}
-(NSMenu*)imageMenu:(const ClipboardEntry&)entry{
    NSMenu *menu=[NSMenu new];
    NSString *key=str(entry.content), *source=nil;
    try{source=store->sourcePath(entry.content);}catch(...){}
    NSMenuItem *show=[menu addItemWithTitle:@"在访达中显示" action:@selector(revealImage:) keyEquivalent:@""];
    show.target=self;show.representedObject=key;
    show.toolTip=source ?: @"在访达中选中已保存的 PNG 图片";
    if(source.length){
        NSMenuItem *cached=[menu addItemWithTitle:@"在访达中显示缓存图片" action:@selector(revealImage:) keyEquivalent:@""];
        cached.target=self;cached.tag=1;cached.representedObject=key;
    }
    return menu;
}
-(NSMenu*)menuForFileEvent:(NSEvent*)event{
    NSInteger i=[table rowAtPoint:[table convertPoint:event.locationInWindow fromView:nil]];
    if(i<0 || i>=(NSInteger)rows.size())return nil;
    if(rows[i].kind==ClipKind::Image)return [self imageMenu:rows[i]];
    if(rows[i].kind!=ClipKind::Files)return nil;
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
    CGFloat w=column.width,h=e.previewHeight;
    BOOL media=e.kind==ClipKind::Files || e.kind==ClipKind::Image;
    BOOL stacked=media && h>=150;
    CGFloat tw=stacked?w-16:MIN(170.0,round((h-8)*10/7));
    CGFloat th=stacked?h-58:h-10, ty=stacked?54:7;
    CGFloat buttons=stacked?12:round((h-30)/2);
    CGFloat textBottom=h<60?10:27;
    NSView *cell=[[NSView alloc]initWithFrame:NSMakeRect(0,0,w,h)];
    cell.wantsLayer=YES;cell.layer.cornerRadius=10;
    cell.layer.backgroundColor=[NSColor.labelColor colorWithAlphaComponent:0.055].CGColor;
    NSString *s=titleFor(e);
    NSString *kind=media?nil:detectText(s,e.kind==ClipKind::RichText);
    BOOL special=!media && ![@[@"链接",@"邮箱",@"富文本",@"文本"] containsObject:kind];
    CGFloat left=68,right=69;
    if(e.kind==ClipKind::Image){
        left=stacked?10:tw+16;
        NSImageView *im=tile(NSMakeRect(8,ty,tw,th));
        [cell addSubview:im];
        NSString *key=str(e.content);
        im.image=[thumbs objectForKey:key];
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
                        step<0?@"上一页":@"下一页",NSMakeRect(w-(step<0?117:91),buttons,24,30));
                    b.tag=step;b.enabled=step<0?e.gridPage>0:e.gridPage+1<pages;b.autoresizingMask=NSViewMinXMargin;
                    [cell addSubview:b];
                }
                s=[NSString stringWithFormat:@"%d/%ld 页 · %@",e.gridPage+1,(long)pages,s];
                right=120;
            }
        }else if(paths.count){
            NSImageView *im=tile(NSMakeRect(8,ty,tw,th));im.identifier=@"0";im.toolTip=paths[0];
            [cell addSubview:im];[self previewFile:paths[0] inView:im];
        }
    }else{
        NSImageView *im=[[NSImageView alloc]initWithFrame:NSMakeRect(18,h-MIN(35,h-20),28,MIN(28,h-25))];
        NSString *symbol=@{@"LaTeX":@"function",@"Markdown":@"text.alignleft",@"链接":@"link",@"邮箱":@"envelope",@"富文本":@"doc.richtext"}[kind];
        im.image=icon(symbol ?: (special?@"chevron.left.forwardslash.chevron.right":@"doc.text"));
        im.contentTintColor=NSColor.secondaryLabelColor;
        [cell addSubview:im];
    }
    NSRange match=search.stringValue.length?[s rangeOfString:search.stringValue options:NSCaseInsensitiveSearch]:NSMakeRange(NSNotFound,0);
    NSUInteger start=match.location!=NSNotFound&&match.location>18?match.location-18:0;
    NSRange range=[s rangeOfComposedCharacterSequencesForRange:NSMakeRange(start,MIN(1600,s.length-start))];
    NSString *part=[s substringWithRange:range];
    part=[[part componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]componentsJoinedByString:@" "];
    BOOL isBlock=[kind isEqual:@"LaTeX"];
    if(isBlock && h<84)textBottom=8;
    CGFloat available=(stacked?55:h)-textBottom-5;
    NSTextField *l=label(@"",14);
    l.frame=NSMakeRect(left,textBottom,w-left-right,available);
    if(h>=76 && !stacked){
        l.cell.wraps=YES;l.cell.usesSingleLineMode=NO;
        l.lineBreakMode=NSLineBreakByWordWrapping;
        l.maximumNumberOfLines=0;
    }
    NSMutableAttributedString *rich=[[NSMutableAttributedString alloc]initWithString:part attributes:@{NSFontAttributeName:l.font}];
    if(e.kind==ClipKind::RichText){

        styleExcerpt(rich,[self styledText:e],range);
    }
    NSRange found=[part rangeOfString:search.stringValue options:NSCaseInsensitiveSearch];
    if(found.length)[rich addAttribute:NSBackgroundColorAttributeName value:[NSColor.systemYellowColor colorWithAlphaComponent:0.45] range:found];
    l.attributedStringValue=rich;[cell addSubview:l];
    if(!media){
        NSTextField *type=label(kind,10,YES);
        type.frame=NSMakeRect(1,MAX(7,h-51),62,14);
        type.alignment=NSTextAlignmentCenter;
        type.textColor=special?NSColor.systemBlueColor:NSColor.secondaryLabelColor;
        type.toolTip=kind;[cell addSubview:type];
        if(special && !search.stringValue.length && s.length<=24000){
            if(!renderer)renderer=[TextRenderer new];
            BOOL dark=[[win.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
            [renderer render:s kind:kind label:l dark:dark];
        }
    }
    double tm=std::chrono::duration<double>(e.created_at.time_since_epoch()).count();
    NSString *date=[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:tm] dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
    NSTextField *sub=label(e.pinned?[@"已置顶  ·  " stringByAppendingString:date]:date,11);
    sub.textColor=e.pinned?NSColor.systemPinkColor:NSColor.secondaryLabelColor;
    sub.hidden=h<60 || (isBlock && h<84);sub.frame=NSMakeRect(left,9,w-left-right,17);[cell addSubview:sub];
    NSButton *pin=button(self,@selector(pin:),e.pinned?@"pin.fill":@"pin",e.pinned?@"取消置顶":@"置顶",NSMakeRect(w-63,buttons,28,30));
    pin.contentTintColor=e.pinned?NSColor.systemPinkColor:NSColor.secondaryLabelColor;
    pin.autoresizingMask=NSViewMinXMargin;
    l.autoresizingMask=sub.autoresizingMask=NSViewWidthSizable;
    [cell addSubview:pin];
    NSButton *remove=button(self,@selector(remove:),@"xmark",@"删除",NSMakeRect(w-33,buttons,28,30));
    remove.autoresizingMask=NSViewMinXMargin;
    [cell addSubview:remove];
    PreviewGrip *grip=[[PreviewGrip alloc]initWithFrame:NSMakeRect(0,0,w,9)];
    grip.autoresizingMask=NSViewWidthSizable;
    grip.toolTip=@"上下拖动调整这条预览的高度，双击恢复默认高度";
    [cell addSubview:grip];
    return cell;
}
-(void)change:(NSInteger)i pin:(BOOL)pin{
    if(i<0||i>=rows.size())return;
    auto key=rows[i].content;
    try{if(pin)history->toggle_pin(key);else {history->remove(key);[self pruneImageCache];[styledClips removeObjectForKey:str(key)];}}
    catch(...){[self fail];return;}
    [self refresh];
    if(pin)for(int j=0;j<rows.size();j++)if(rows[j].content==key)i=j;
    [self selectRow:i];
}
-(void)pin:(id)b{[self change:[table rowForView:b] pin:YES];}
-(void)remove:(id)b{[self change:[table rowForView:b] pin:NO];}
-(void)clear:(id)sender{
    modal=YES;
    NSAlert *a=[NSAlert new];a.messageText=@"清空未置顶的记录？";a.informativeText=@"置顶内容和系统剪贴板将保留。";
    [a addButtonWithTitle:@"取消"];[a addButtonWithTitle:@"清空"];
    if([a runModal]==NSAlertSecondButtonReturn){
        try{history->clear_unpinned();[self pruneImageCache];[thumbs removeAllObjects];[styledClips removeAllObjects];[self refresh];}catch(...){[self fail];}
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
    if(!win.visible || modal || failed || NSApp.modalWindow || win.attachedSheet || win.inLiveResize)return;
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
-(void)choose:(NSInteger)i{
    if(i<0||i>=rows.size())return;
    if(![self restore:rows[i]]){NSBeep();return;}
    NSRunningApplication *dest=previous;
    NSInteger generation=last;
    [self hide];
    if(!dest||![prefs boolForKey:@"paste"]||!AXIsProcessTrusted())return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,180*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(!dest.active||self->pb.changeCount!=generation||self->win.visible)return;
        for(bool down:{true,false}){
            CGEventRef ev=CGEventCreateKeyboardEvent(NULL,kVK_ANSI_V,down);
            if(ev){CGEventSetFlags(ev,kCGEventFlagMaskCommand);CGEventPostToPid(dest.processIdentifier,ev);CFRelease(ev);}
        }
    });
}
-(void)click:(id)sender{
    if(NSApp.currentEvent.modifierFlags&NSEventModifierFlagControl)[self change:table.clickedRow pin:YES];
    else [self choose:table.clickedRow];
}
-(void)controlTextDidChange:(NSNotification*)note{[self refresh];}
-(void)toggle{
    if(modal||failed)return;
    if(win.visible && win.keyWindow && NSApp.active && win.onActiveSpace){[self hide];return;}
    [self showPanel];
}
-(void)statusClicked:(id)sender{
    if(win.visible && win.onActiveSpace && !modal){[self dismissPanel];return;}
    dispatch_async(dispatch_get_main_queue(),^{[self showPanel];});
}
// Store the requested height in points. Zero follows the screen's usable height.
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
    [win setFrame:NSMakeRect(NSMinX(area),NSMaxY(area)-h,width,h) display:YES];
    if(changed){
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
    if(win.visible && !testing)
        [self placePanelOn:win.screen ?: NSScreen.mainScreen height:[prefs doubleForKey:@"panelHeight"]];
}
-(void)showPanel{
    if(modal||failed)return;
    NSRunningApplication *front=NSWorkspace.sharedWorkspace.frontmostApplication;
    if(front.processIdentifier!=NSProcessInfo.processInfo.processIdentifier)previous=front;
    [self capture];search.stringValue=@"";[self refresh];
    NSScreen *screen=NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    for(NSScreen *sc in NSScreen.screens)if(NSPointInRect(NSEvent.mouseLocation,sc.frame)){screen=sc;break;}
    [self placePanelOn:screen height:[prefs doubleForKey:@"panelHeight"]];
    if(NSApp.hidden)[NSApp unhide:nil];
    if(win.miniaturized)[win deminiaturize:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [win makeKeyAndOrderFront:nil];[win orderFrontRegardless];[win makeFirstResponder:search];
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
    dialog.messageText=@"默认预览宽度";
    dialog.informativeText=@"拖动滑块预览，或输入 320–1200 pt。所有记录共用这个宽度，各自的高度保持不变。屏幕较窄时会自动适配。";
    NSView *accessory=[[NSView alloc]initWithFrame:NSMakeRect(0,0,290,34)];
    NSSlider *slider=[NSSlider sliderWithValue:original minValue:minPreviewWidth maxValue:maxPreviewWidth target:self action:@selector(widthSliderChanged:)];
    slider.frame=NSMakeRect(0,5,200,24);
    slider.continuous=YES;
    slider.accessibilityLabel=@"预览宽度";
    [accessory addSubview:slider];
    widthInput=[[NSTextField alloc]initWithFrame:NSMakeRect(208,3,82,28)];
    widthInput.integerValue=original;
    widthInput.alignment=NSTextAlignmentCenter;
    widthInput.accessibilityLabel=@"预览宽度（pt）";
    [accessory addSubview:widthInput];
    dialog.accessoryView=accessory;
    [dialog addButtonWithTitle:@"保存"];
    [dialog addButtonWithTitle:@"取消"].keyEquivalent=@"\e";
    [dialog addButtonWithTitle:@"恢复默认"];
    dialog.window.initialFirstResponder=widthInput;
    while(true){
        [widthInput selectText:nil];
        NSModalResponse result=[dialog runModal];
        if(result!=NSAlertFirstButtonReturn && result!=NSAlertThirdButtonReturn){
            [self applyPreviewWidth:original];break;
        }
        int width=result==NSAlertThirdButtonReturn?defaultPreviewWidth:checkedWidth(parseLimit(widthInput.stringValue));
        if(!width){dialog.messageText=@"请输入 320 到 1200 之间的整数";continue;}
        [self applyPreviewWidth:width];
        if(width==defaultPreviewWidth)[prefs removeObjectForKey:@"previewWidth"];
        else [prefs setInteger:width forKey:@"previewWidth"];
        break;
    }
    widthInput=nil;
}
-(void)editLimit{
    NSAlert *dialog=[NSAlert new];
    dialog.messageText=@"历史记录上限";
    dialog.informativeText=@"请输入 1 到 10000 之间的整数，默认 100 条。置顶记录占用名额，超过上限时只删除最旧的未置顶记录。";
    NSTextField *input=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,270,28)];
    input.font=[NSFont systemFontOfSize:15];
    input.stringValue=[NSString stringWithFormat:@"%d",savedLimit()];
    input.placeholderString=@"100";
    dialog.accessoryView=input;
    [dialog addButtonWithTitle:@"保存"];
    [dialog addButtonWithTitle:@"取消"].keyEquivalent=@"\e";
    dialog.window.initialFirstResponder=input;
    while(true){
        [input selectText:nil];
        if([dialog runModal]!=NSAlertFirstButtonReturn)return;
        int n=parseLimit(input.stringValue);
        if(!n){dialog.messageText=@"请输入 1 到 10000 之间的整数";continue;}
        if(n==savedLimit())return;
        try{
            auto all=history->entries();
            int pinned=0;
            for(auto &e:all)if(e.pinned)++pinned;
            if(n<=pinned){
                dialog.messageText=[NSString stringWithFormat:@"已有 %d 条置顶记录，请至少设置为 %d 条",pinned,pinned+1];
                continue;
            }
            int excess=int(all.size())-n;
            if(excess>0){
                NSAlert *confirm=[NSAlert new];
                confirm.messageText=[NSString stringWithFormat:@"将删除最旧的 %d 条未置顶记录",excess];
                confirm.informativeText=[NSString stringWithFormat:@"保存后将保留 %d 条记录，其中 %d 条已置顶。删除后无法恢复。",n,pinned];
                [confirm addButtonWithTitle:@"取消"];
                [confirm addButtonWithTitle:@"删除并保存"].hasDestructiveAction=YES;
                if([confirm runModal]!=NSAlertSecondButtonReturn)return;
            }
            Query(store->db,"BEGIN IMMEDIATE").step();
            history->set_limit(n);
            Query(store->db,"COMMIT").step();
            [self pruneImageCache];
            [prefs setInteger:n forKey:@"historyLimit"];
            [thumbs removeAllObjects];[styledClips removeAllObjects];
        }catch(...){sqlite3_exec(store->db,"ROLLBACK",nullptr,nullptr,nullptr);[self fail];}
        return;
    }
}
// Probe only the available text representation, without recording the
// pre-launch clipboard. Empty or protected pasteboards are left untouched.
-(void)checkClipboardAccess{
    if(paused || testing)return;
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
    info.messageText=@"ClipCove 权限管理";
    NSString *recording=paused?@"已暂停，恢复记录后才能读取新内容":@"用于保存新复制的文字、图片和文件路径";
    info.informativeText=[NSString stringWithFormat:
        @"剪贴板：%@。若系统询问，请选择允许。\n\n辅助功能：%@。仅「选中后自动粘贴」需要此权限，未授权时可按 ⌘ V 手动粘贴。\n\n在「系统设置 → 隐私与安全性 → 辅助功能」中管理 ClipCove 的授权。",
        recording,trusted?@"已授权":@"未授权"];
    [info addButtonWithTitle:@"完成"];
    [info addButtonWithTitle:@"重新检查权限"];
    [info addButtonWithTitle:@"打开辅助功能设置"];
    NSModalResponse answer=[info runModal];
    if(answer==NSAlertSecondButtonReturn){
        [self checkClipboardAccess];
        requestPasteAccess();
    }else if(answer==NSAlertThirdButtonReturn){
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
    }
}
-(void)options:(id)sender{
    NSMenu *m=[NSMenu new];m.autoenablesItems=NO;
    auto add=^(NSString *name,int tag,BOOL check){
        NSMenuItem *it=[m addItemWithTitle:name action:@selector(setting:) keyEquivalent:@""];
        it.tag=tag;it.target=self;it.state=check?NSControlStateValueOn:NSControlStateValueOff;
    };
    add(paused?@"继续记录":@"暂停记录",1,NO);
    add([NSString stringWithFormat:@"历史记录上限（%d 条）…",savedLimit()],4,NO);
    add([NSString stringWithFormat:@"默认预览宽度（%d pt）…",previewWidth],6,NO);
    add(@"窗口高度：铺满左侧",5,[prefs doubleForKey:@"panelHeight"]<=0);
    add(@"选中后自动粘贴",2,[prefs boolForKey:@"paste"]);
    add(AXIsProcessTrusted()?@"权限管理（辅助功能已授权）…":@"权限管理（辅助功能未授权）…",7,NO);
    add(@"登录时启动",3,SMAppService.mainAppService.status==SMAppServiceStatusEnabled);
    [m addItem:NSMenuItem.separatorItem];
    int j=0;
    for(NSString *key in @[@"⌥ V",@"⇧ ⌘ V",@"⌃ ⌥ V",@"⌥ ⌘ V"]){
        add([@"打开面板      " stringByAppendingString:key],10+j,hot&&j==[prefs integerForKey:@"key"]);j++;
    }
    [m addItem:NSMenuItem.separatorItem];j=0;
    for(NSString *theme in @[@"跟随系统",@"深色",@"浅色"]){add(theme,20+j,j==[prefs integerForKey:@"theme"]);j++;}
    [m addItem:NSMenuItem.separatorItem];
    add(@"自动检查并下载更新",40,updater.automatic);
    add(updater.phase ?: [NSString stringWithFormat:@"检查更新…（当前 %@）",localVersion()],41,NO);
    if(updater.installing)m.itemArray.lastObject.enabled=NO;
    [m addItem:NSMenuItem.separatorItem];add(@"退出 ClipCove",30,NO);
    if(updater.installing)m.itemArray.lastObject.enabled=NO;
    modal=YES;[m popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,0) inView:sender];modal=NO;

}
-(void)setting:(NSMenuItem*)it{
    NSInteger tag=it.tag;
    NSString *error=nil;
    if(tag==1){paused=!paused;last=pb.changeCount;status.button.image=icon(paused?@"pause.circle":@"clipboard");[prefs setBool:paused forKey:@"paused"];}
    if(tag==5){
        [prefs removeObjectForKey:@"panelHeight"];
        [self placePanelOn:win.screen ?: NSScreen.mainScreen height:0];
    }
    if(tag==7){[self permissionSettings];return;}
    if(tag==6){[self editPreviewWidth];return;}
    if(tag==4){[self editLimit];}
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
    if(tag>=10&&tag<14&&!it.state&&![self bindKey:tag-10])error=@"快捷键已被占用，请选择其他组合。";
    if(tag>=20&&tag<23){[prefs setInteger:tag-20 forKey:@"theme"];[self applyTheme];}
    if(tag==40){[updater toggleAutomatic];return;}
    if(tag==41){[updater check:YES];return;}
    if(tag==30)[NSApp terminate:nil];
    if(error){NSAlert *a=[NSAlert new];a.messageText=error;[a runModal];}
    [self refresh];
}
-(void)buildWindow{
    previewWidth=testing ? defaultPreviewWidth : checkedWidth([prefs integerForKey:@"previewWidth"]);
    if(!previewWidth)previewWidth=defaultPreviewWidth;
    win=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,454,504) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskFullSizeContentView|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    win.minSize=NSMakeSize(454,280);win.maxSize=NSMakeSize(454,CGFLOAT_MAX);
    [win standardWindowButton:NSWindowZoomButton].hidden=YES;
    win.titleVisibility=NSWindowTitleHidden;win.titlebarAppearsTransparent=YES;
    win.movableByWindowBackground=YES;win.level=NSFloatingWindowLevel;
    win.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary;
    win.delegate=self;win.releasedWhenClosed=NO;win.title=@"ClipCove";
    [self applyTheme];
    NSView *v=win.contentView;
    NSTextField *title=label(@"ClipCove",16,YES);title.frame=NSMakeRect(120,463,214,23);title.alignment=NSTextAlignmentCenter;[v addSubview:title];
    [v addSubview:button(self,@selector(options:),@"gearshape",@"设置",NSMakeRect(3,459,32,32))];
    [v addSubview:button(self,@selector(clear:),@"trash",@"清空未置顶记录",NSMakeRect(385,459,32,32))];
    [v addSubview:button(self,@selector(hide),@"xmark.circle",@"隐藏",NSMakeRect(419,459,32,32))];
    const CGFloat side=sideInset, listWidth=NSWidth(v.bounds)-2*side;
    search=[[NSSearchField alloc]initWithFrame:NSMakeRect(side,414,listWidth,35)];
    search.controlSize=NSControlSizeLarge;search.placeholderString=@"搜索剪贴板历史";search.delegate=self;[v addSubview:search];
    // Header and search stay at the top, while the list absorbs the height change.
    for(NSView *item in v.subviews){
        item.autoresizingMask=NSViewMinYMargin;
        if(item==search)item.autoresizingMask|=NSViewWidthSizable;
        else if(item==title)item.autoresizingMask|=NSViewMinXMargin|NSViewMaxXMargin;
        else if(NSMinX(item.frame)>NSMidX(v.bounds))item.autoresizingMask|=NSViewMinXMargin;
    }
    NSScrollView *sc=[[ClipCoveScrollView alloc]initWithFrame:NSMakeRect(side,38,listWidth,366)];
    sc.autoresizingMask=NSViewHeightSizable|NSViewWidthSizable;
    sc.drawsBackground=NO;sc.autohidesScrollers=YES;
    sc.verticalScroller=[[ClipCoveScroller alloc] initWithFrame:NSMakeRect(0,0,15,366)];
    sc.hasVerticalScroller=YES;

    PreviewTable *list=[[PreviewTable alloc]initWithFrame:sc.bounds];
    __weak App *owner=self;
    list.fileMenu=^NSMenu*(NSEvent *event){return [owner menuForFileEvent:event];};
    list.resizeItem=^(NSInteger i,NSInteger height,BOOL save){[owner resizePreview:i height:height save:save];};
    table=list;table.headerView=nil;
    table.style=NSTableViewStylePlain;table.backgroundColor=NSColor.clearColor;
    table.rowHeight=64;table.intercellSpacing=NSMakeSize(0,5);
    NSTableColumn *col=[[NSTableColumn alloc]initWithIdentifier:@"clip"];col.width=listWidth;
    [table addTableColumn:col];table.columnAutoresizingStyle=NSTableViewUniformColumnAutoresizingStyle;
    table.dataSource=self;table.delegate=self;table.target=self;table.action=@selector(click:);
    sc.documentView=table;[v addSubview:sc];[table sizeLastColumnToFit];
    empty=label(@"",14);empty.frame=NSMakeRect(10,220,434,28);empty.alignment=NSTextAlignmentCenter;empty.textColor=NSColor.secondaryLabelColor;[v addSubview:empty];
    empty.autoresizingMask=NSViewMinYMargin|NSViewMaxYMargin|NSViewWidthSizable;
    footer=label(@"",12);footer.frame=NSMakeRect(10,11,434,19);footer.alignment=NSTextAlignmentCenter;footer.textColor=NSColor.secondaryLabelColor;[v addSubview:footer];
    footer.autoresizingMask=NSViewWidthSizable;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent*(NSEvent *e){
        if(self->modal)return e;
        if(e.keyCode==kVK_ANSI_V && self->hot){
            NSEventModifierFlags flags[]={NSEventModifierFlagOption,NSEventModifierFlagCommand|NSEventModifierFlagShift,NSEventModifierFlagControl|NSEventModifierFlagOption,NSEventModifierFlagCommand|NSEventModifierFlagOption};
            NSInteger idx=[prefs integerForKey:@"key"];
            if(idx>=0 && idx<4 && (e.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption|NSEventModifierFlagShift))==flags[idx]){
                if(!e.isARepeat)[self toggle];
                return nil;
            }
        }
        if(!self->win.keyWindow)return e;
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
            case 53:if(self->search.stringValue.length){self->search.stringValue=@"";[self refresh];}else [self hide];return nil;
            case 125:case 126:[self selectRow:i+(e.keyCode==125?1:-1)];return nil;
            case 36:case 76:if(e.modifierFlags&NSEventModifierFlagControl)[self change:i pin:YES];else [self choose:i];return nil;
            case 117:case 51:if(!self->search.stringValue.length){[self change:i pin:NO];return nil;}break;
        }
        if(!editor&&e.characters.length&&!(e.modifierFlags&NSEventModifierFlagCommand))[self->win makeFirstResponder:self->search];
        return e;
    }];
}
-(void)applicationDidFinishLaunching:(NSNotification*)note{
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
    if(![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil]){[self fail];return;}
    try{
        store=std::make_unique<Store>([folder stringByAppendingPathComponent:@"history.db"].fileSystemRepresentation);
        history=std::make_unique<HistoryService>(*store,clock_,savedLimit());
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
    updater.canPrompt=^BOOL{App *a=app;return a && !a->modal && !a->failed && !a->win.inLiveResize;};
    updater.markModal=^(BOOL active){App *a=app;if(a)a->modal=active;};
    [updater start];
    EventTypeSpec spec={kEventClassKeyboard,kEventHotKeyPressed};
    OSStatus handler=InstallEventHandler(GetApplicationEventTarget(),shortcut,1,&spec,(__bridge void*)self,nullptr);
    if(handler!=noErr||![self bindKey:[prefs integerForKey:@"key"]]){
        NSAlert *a=[NSAlert new];a.messageText=@"快捷键不可用，请点面板齿轮更换快捷键。";[a runModal];
    }
    [NSTimer scheduledTimerWithTimeInterval:0.45 repeats:YES block:^(NSTimer*){[self capture];}];
    dispatch_async(dispatch_get_main_queue(),^{
        if(SMAppService.mainAppService.status!=SMAppServiceStatusEnabled)[self showPanel];
        [self initialPermissions];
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
    [permissions removePersistentDomainForName:suiteName];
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
    history->set_limit(defaultLimit);
    history->clear_unpinned();assert(history->entries().size()==1);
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
    NSString *key=str(captured.content);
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
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:6];
    while((!photoView.tag||!pdfView.tag||![thumbs objectForKey:str(rows[4].content)])&&deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    assert(photoView.tag && photoView.image && pdfView.image && [thumbs objectForKey:str(rows[4].content)]);
    printf("JPEG preview %ld, PDF preview %ld, clipboard thumbnail %d\n",(long)photoView.tag,(long)pdfView.tag,[thumbs objectForKey:str(rows[4].content)]!=nil);
    for(NSInteger index : {1,4}){
        [self resizePreview:index height:220 save:YES];
        NSView *expanded=[table viewAtColumn:0 row:index makeIfNecessary:YES];
        assert(NSHeight([table frameOfCellAtColumn:0 row:index])==220);
        assert([expanded.subviews.firstObject isKindOfClass:NSImageView.class]);
        assert(NSWidth(expanded.subviews.firstObject.frame)>350 && NSHeight(expanded.subviews.firstObject.frame)>150);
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
    assert(thumbnail(5));
    NSMenu *menu=context(5);
    NSInteger originalCount=pb.changeCount;
    assert([menu.itemArray.firstObject action]==@selector(revealFiles:));
    assert([menu.itemArray.firstObject target]==self);
    assert(originalCount==pb.changeCount);
    [self configureGroup:[[menu itemWithTitle:@"每行文件数"].submenu itemWithTitle:@"3 列"]];
    [self configureGroup:[[menu itemWithTitle:@"这组预览的宽度"].submenu itemWithTitle:@"260 pt"]];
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
        assert(NSHeight(win.frame)==expected && NSWidth(win.frame)==454);
        assert(NSHeight(v.bounds)-NSMaxY(search.frame)==55);
        assert(NSMinY(footer.frame)==11 && NSMinY(table.enclosingScrollView.frame)==38);
        assert(NSMaxY(table.enclosingScrollView.frame)==NSMinY(search.frame)-10);
        NSRect row=[table convertRect:[table frameOfCellAtColumn:0 row:0] toView:v];
        assert(NSMinX(search.frame)==6 && NSMaxX(search.frame)==NSWidth(v.bounds)-6);
        printf("Row margins: %.0f / %.0f\n",NSMinX(row),NSWidth(v.bounds)-NSMaxX(row));
        assert(NSMinX(row)==6 && NSMaxX(row)>=NSWidth(v.bounds)-14 && NSMaxX(row)<=NSWidth(v.bounds)-6);
        if(h==1.0){
            NSScrollView *scroll=table.enclosingScrollView;
            ClipCoveScroller *bar=(ClipCoveScroller *)scroll.verticalScroller;
            assert([bar isKindOfClass:ClipCoveScroller.class]);
            assert(NSWidth(scroll.contentView.frame)>=NSWidth(scroll.bounds)-8);
            [table scrollRowToVisible:2];
            assert(NSMinY(table.visibleRect)>0);
            [table scrollRowToVisible:0];
            assert(NSMinY(table.visibleRect)<=0);
            printf("Scroller: thumb %.0f, target %.0f, viewport %.0f\n",NSWidth(bar.thumbRect),NSWidth(bar.bounds),NSWidth(scroll.contentView.frame));
            assert(NSWidth(bar.thumbRect)==4 && NSWidth(bar.bounds)>4);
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
    dragPreview(1,104,1);
    printf("Drag: %d, cell: %.0f\n",rows[1].previewHeight,NSHeight([table frameOfCellAtColumn:0 row:1]));
    assert(rows[1].previewHeight==168 && rows[0].previewHeight==64 && win.visible && beforeDrag==pb.changeCount);
    assert(NSHeight([table frameOfCellAtColumn:0 row:1])==168);
    NSView *expandedRow=[table viewAtColumn:0 row:1 makeIfNecessary:YES];
    NSTextField *expandedText=(NSTextField*)expandedRow.subviews[1];
    assert(expandedText.maximumNumberOfLines==0 && NSHeight(expandedText.frame)>100);
    assert(!checkedWidth(319) && !checkedWidth(1201) && checkedWidth(parseLimit(@"６００"))==600);
    for(int width:{320,600,1200,defaultPreviewWidth}){
        CGFloat oldHeight=NSHeight(win.frame);
        [self applyPreviewWidth:width];
        [v layoutSubtreeIfNeeded];
        CGFloat expected=MIN(width+2*sideInset,NSWidth(win.screen.visibleFrame));
        NSRect cell=[table convertRect:[table frameOfCellAtColumn:0 row:1] toView:v];
        printf("Width %d: panel %.0f, row %.0f, height %.0f\n",width,NSWidth(win.frame),NSWidth(cell),NSHeight(cell));
        assert(NSWidth(win.frame)==expected && NSHeight(win.frame)==oldHeight);
        assert(NSWidth(search.frame)==expected-12 && NSWidth(footer.frame)==expected-20);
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
    dragPreview(0,0,2);
    assert(rows[0].previewHeight==64);
    [self resizePreview:0 height:3 save:YES];assert(rows[0].previewHeight==48);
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
        testing=argc>1&&!strcmp(argv[1],"--self-test");
        [NSApplication sharedApplication];static App *delegate;delegate=[App new];NSApp.delegate=delegate;[NSApp run];
    }
}

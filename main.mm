#import <Cocoa/Cocoa.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import <ImageIO/ImageIO.h>
#import <Carbon/Carbon.h>
#import <ServiceManagement/ServiceManagement.h>
#include <sys/stat.h>
#include "Store.hpp"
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
static constexpr int defaultLimit=100;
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
                         (__bridge NSString*)kCGImageSourceThumbnailMaxPixelSize:@180};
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

@interface App:NSObject<NSApplicationDelegate,NSWindowDelegate,NSTableViewDelegate,NSTableViewDataSource,NSSearchFieldDelegate>{
    SystemClock clock_;
    std::unique_ptr<Store> store;
    std::unique_ptr<HistoryService> history;
    std::vector<ClipboardEntry> rows;
    NSWindow *win;
    NSSearchField *search;
    NSTableView *table;
    NSTextField *empty,*footer;
    NSStatusItem *status;
    NSRunningApplication *previous;
    NSPasteboard *pb;
    NSInteger last;
    EventHotKeyRef hot;
    BOOL modal,paused,failed;
    NSCache *thumbs;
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
    }else if(!readImage(pb,c)){
        NSString *s=[pb stringForType:NSPasteboardTypeString];
        if(!s.length)return;
        NSData *html=[pb dataForType:NSPasteboardTypeHTML];
        c.text=bytes([s dataUsingEncoding:NSUTF8StringEncoding]);
        if(c.text.starts_with(filePrefix))return;
        if(html.length){c.kind=ClipKind::RichText;c.html=bytes(html);}
    }
    if(last!=pb.changeCount||c.text.size()+c.html.size()>4000000)return;
    try{
        Query(store->db,"BEGIN IMMEDIATE").step();
        bool added=history->add(c);
        Query(store->db,"COMMIT").step();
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
            if(!search.stringValue.length||[titleFor(e) localizedCaseInsensitiveContainsString:search.stringValue])rows.push_back(std::move(e));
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
        QLThumbnailGenerationRequest *request=[[QLThumbnailGenerationRequest alloc]initWithFileAtURL:url size:CGSizeMake(88,88) scale:2 representationTypes:QLThumbnailGenerationRequestRepresentationTypeThumbnail];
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
-(NSView*)tableView:(NSTableView*)t viewForTableColumn:(NSTableColumn*)column row:(NSInteger)i{
    auto &e=rows.at(i);
    CGFloat w=column.width;
    NSView *cell=[[NSView alloc]initWithFrame:NSMakeRect(0,0,w,64)];
    cell.wantsLayer=YES;cell.layer.cornerRadius=10;
    cell.layer.backgroundColor=[NSColor.labelColor colorWithAlphaComponent:0.055].CGColor;
    CGFloat left=51;
    if(e.kind==ClipKind::Image){
        left=96;
        NSImageView *im=tile(NSMakeRect(8,4,80,56));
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
        left=96;
        NSArray<NSString*> *paths=pathsFor(e);
        cell.toolTip=[paths componentsJoinedByString:@"\n"];
        for(NSUInteger k=0;k<MIN(paths.count,4);k++){
            NSRect frame=NSMakeRect(8,4,80,56);
            if(paths.count==2)frame=NSMakeRect(8+41*k,4,39,56);
            else if(paths.count>2)frame=NSMakeRect(8+41*(k%2),33-29*(k/2),39,27);
            NSImageView *im=tile(frame);[cell addSubview:im];
            [self previewFile:paths[k] inView:im];
        }
    }else{
        NSImageView *im=[[NSImageView alloc]initWithFrame:NSMakeRect(10,16,32,32)];
        im.image=icon(e.kind==ClipKind::RichText?@"doc.richtext":@"doc.text");
        im.contentTintColor=NSColor.secondaryLabelColor;
        [cell addSubview:im];
    }
    NSString *s=titleFor(e);
    NSRange match=search.stringValue.length?[s rangeOfString:search.stringValue options:NSCaseInsensitiveSearch]:NSMakeRange(NSNotFound,0);
    NSUInteger start=match.location!=NSNotFound&&match.location>18?match.location-18:0;
    NSRange range=[s rangeOfComposedCharacterSequencesForRange:NSMakeRange(start,MIN(400,s.length-start))];
    NSString *part=[s substringWithRange:range];
    part=[[part componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]componentsJoinedByString:@" "];
    NSTextField *l=label(@"",14);l.frame=NSMakeRect(left,32,w-left-69,21);
    NSMutableAttributedString *rich=[[NSMutableAttributedString alloc]initWithString:part attributes:@{NSFontAttributeName:l.font}];
    NSRange found=[part rangeOfString:search.stringValue options:NSCaseInsensitiveSearch];
    if(found.length)[rich addAttribute:NSBackgroundColorAttributeName value:[NSColor.systemYellowColor colorWithAlphaComponent:0.45] range:found];
    l.attributedStringValue=rich;[cell addSubview:l];
    double tm=std::chrono::duration<double>(e.created_at.time_since_epoch()).count();
    NSString *date=[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:tm] dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
    NSTextField *sub=label(e.pinned?[@"已置顶  ·  " stringByAppendingString:date]:date,11);
    sub.textColor=e.pinned?NSColor.systemPinkColor:NSColor.secondaryLabelColor;
    sub.frame=NSMakeRect(left,11,w-left-69,17);[cell addSubview:sub];
    NSButton *pin=button(self,@selector(pin:),e.pinned?@"pin.fill":@"pin",e.pinned?@"取消置顶":@"置顶",NSMakeRect(w-63,17,28,30));
    pin.contentTintColor=e.pinned?NSColor.systemPinkColor:NSColor.secondaryLabelColor;
    pin.autoresizingMask=NSViewMinXMargin;
    l.autoresizingMask=sub.autoresizingMask=NSViewWidthSizable;
    [cell addSubview:pin];
    NSButton *remove=button(self,@selector(remove:),@"xmark",@"删除",NSMakeRect(w-33,17,28,30));
    remove.autoresizingMask=NSViewMinXMargin;
    [cell addSubview:remove];
    return cell;
}
-(void)change:(NSInteger)i pin:(BOOL)pin{
    if(i<0||i>=rows.size())return;
    auto key=rows[i].content;
    try{if(pin)history->toggle_pin(key);else history->remove(key);}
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
        try{history->clear_unpinned();[thumbs removeAllObjects];[self refresh];}catch(...){[self fail];}
    }
    modal=NO;
}
-(void)hide{
    [win orderOut:nil];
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
    dispatch_async(dispatch_get_main_queue(),^{[self showPanel];});
}
// Store the requested height in points. Zero follows the screen's usable height.
-(void)placePanelOn:(NSScreen *)screen height:(CGFloat)requested{
    if(!screen)return;
    NSRect area=screen.visibleFrame;
    CGFloat maximum=NSHeight(area), minimum=MIN(280.0,maximum);
    CGFloat h=requested>0 ? MIN(maximum,MAX(minimum,requested)) : maximum;
    win.minSize=NSMakeSize(454,minimum);
    win.maxSize=NSMakeSize(454,maximum);
    [win setFrame:NSMakeRect(NSMinX(area),NSMaxY(area)-h,454,h) display:YES];
}
-(void)windowDidEndLiveResize:(NSNotification *)note{
    if(note.object!=win || testing)return;
    NSScreen *screen=win.screen ?: NSScreen.mainScreen;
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
            [prefs setInteger:n forKey:@"historyLimit"];
            [thumbs removeAllObjects];
        }catch(...){sqlite3_exec(store->db,"ROLLBACK",nullptr,nullptr,nullptr);[self fail];}
        return;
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
    add(@"窗口高度：铺满左侧",5,[prefs doubleForKey:@"panelHeight"]<=0);
    add(@"选中后自动粘贴",2,[prefs boolForKey:@"paste"]);
    add(@"登录时启动",3,SMAppService.mainAppService.status==SMAppServiceStatusEnabled);
    [m addItem:NSMenuItem.separatorItem];
    int j=0;
    for(NSString *key in @[@"⌥ V",@"⇧ ⌘ V",@"⌃ ⌥ V",@"⌥ ⌘ V"]){
        add([@"打开面板      " stringByAppendingString:key],10+j,hot&&j==[prefs integerForKey:@"key"]);j++;
    }
    [m addItem:NSMenuItem.separatorItem];j=0;
    for(NSString *theme in @[@"跟随系统",@"深色",@"浅色"]){add(theme,20+j,j==[prefs integerForKey:@"theme"]);j++;}
    [m addItem:NSMenuItem.separatorItem];add(@"退出 ClipCove",30,NO);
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
    if(tag==4){[self editLimit];}
    if(tag==2){
        BOOL on=![prefs boolForKey:@"paste"];[prefs setBool:on forKey:@"paste"];
        if(on&&!AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString*)kAXTrustedCheckOptionPrompt:@YES}))
            error=@"请在「系统设置 → 隐私与安全性 → 辅助功能」允许 ClipCove。授权前只会复制，请手动按 ⌘V。";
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
    if(tag==30)[NSApp terminate:nil];
    if(error){NSAlert *a=[NSAlert new];a.messageText=error;[a runModal];}
    [self refresh];
}
-(void)buildWindow{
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
    const CGFloat side=6, listWidth=NSWidth(v.bounds)-2*side;
    search=[[NSSearchField alloc]initWithFrame:NSMakeRect(side,414,listWidth,35)];
    search.controlSize=NSControlSizeLarge;search.placeholderString=@"搜索剪贴板历史";search.delegate=self;[v addSubview:search];
    // Header and search stay at the top, while the list absorbs the height change.
    for(NSView *item in v.subviews)item.autoresizingMask=NSViewMinYMargin;
    NSScrollView *sc=[[ClipCoveScrollView alloc]initWithFrame:NSMakeRect(side,38,listWidth,366)];
    sc.autoresizingMask=NSViewHeightSizable;
    sc.drawsBackground=NO;sc.autohidesScrollers=YES;
    sc.verticalScroller=[[ClipCoveScroller alloc] initWithFrame:NSMakeRect(0,0,15,366)];
    sc.hasVerticalScroller=YES;

    table=[[NSTableView alloc]initWithFrame:sc.bounds];table.headerView=nil;
    table.style=NSTableViewStylePlain;table.backgroundColor=NSColor.clearColor;
    table.rowHeight=64;table.intercellSpacing=NSMakeSize(0,5);
    NSTableColumn *col=[[NSTableColumn alloc]initWithIdentifier:@"clip"];col.width=listWidth;
    [table addTableColumn:col];table.columnAutoresizingStyle=NSTableViewUniformColumnAutoresizingStyle;
    table.dataSource=self;table.delegate=self;table.target=self;table.action=@selector(click:);
    sc.documentView=table;[v addSubview:sc];[table sizeLastColumnToFit];
    empty=label(@"",14);empty.frame=NSMakeRect(10,220,434,28);empty.alignment=NSTextAlignmentCenter;empty.textColor=NSColor.secondaryLabelColor;[v addSubview:empty];
    empty.autoresizingMask=NSViewMinYMargin|NSViewMaxYMargin;
    footer=label(@"",12);footer.frame=NSMakeRect(10,11,434,19);footer.alignment=NSTextAlignmentCenter;footer.textColor=NSColor.secondaryLabelColor;[v addSubview:footer];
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
    thumbs=[NSCache new];thumbs.countLimit=64;
    previewQueue=[NSOperationQueue new];previewQueue.maxConcurrentOperationCount=2;
    previewQueue.qualityOfService=NSQualityOfServiceUserInitiated;
    if(testing){[self test];return;}
    NSString *folder=[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/ClipCove"];
    if(![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil]){[self fail];return;}
    try{
        store=std::make_unique<Store>([folder stringByAppendingPathComponent:@"history.db"].fileSystemRepresentation);
        history=std::make_unique<HistoryService>(*store,clock_,savedLimit());
    }catch(...){[self fail];return;}
    paused=[prefs boolForKey:@"paused"];
    pb=NSPasteboard.generalPasteboard;last=pb.changeCount;
    [self buildWindow];
    status=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    status.button.image=icon(paused?@"pause.circle":@"clipboard");status.button.target=self;status.button.action=@selector(statusClicked:);
    [status.button sendActionOn:NSEventMaskLeftMouseUp|NSEventMaskRightMouseUp];
    status.button.toolTip=@"ClipCove";
    EventTypeSpec spec={kEventClassKeyboard,kEventHotKeyPressed};
    OSStatus handler=InstallEventHandler(GetApplicationEventTarget(),shortcut,1,&spec,(__bridge void*)self,nullptr);
    if(handler!=noErr||![self bindKey:[prefs integerForKey:@"key"]]){
        NSAlert *a=[NSAlert new];a.messageText=@"快捷键不可用，请点面板齿轮更换快捷键。";[a runModal];
    }
    [NSTimer scheduledTimerWithTimeInterval:0.45 repeats:YES block:^(NSTimer*){[self capture];}];
    if(SMAppService.mainAppService.status!=SMAppServiceStatusEnabled)dispatch_async(dispatch_get_main_queue(),^{[self showPanel];});
}
-(void)test{
    pb=[NSPasteboard pasteboardWithUniqueName];
    NSString *testDB=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    store=std::make_unique<Store>(testDB.fileSystemRepresentation);
    history=std::make_unique<HistoryService>(*store,clock_,defaultLimit);
    auto copy=^(NSString *s){[self->pb clearContents];[self->pb setString:s forType:NSPasteboardTypeString];[self capture];};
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
    NSImage *im=[NSImage imageNamed:@"AppIcon"];assert(im);
    [pb clearContents];[pb setData:im.TIFFRepresentation forType:NSPasteboardTypeTIFF];[self capture];
    assert(history->entries()[1].kind==ClipKind::Image);
    assert([self restore:history->entries()[1]]&&[pb dataForType:NSPasteboardTypePNG].length);
    NSBitmapImageRep *bmp=[NSBitmapImageRep imageRepWithData:im.TIFFRepresentation];
    NSData *jpeg=[bmp representationUsingType:NSBitmapImageFileTypeJPEG properties:@{}];
    [pb clearContents];[pb setString:@"image caption" forType:NSPasteboardTypeString];[pb setData:jpeg forType:@"public.jpeg"];[self capture];
    assert(history->entries()[1].kind==ClipKind::Image && history->entries().size()==4);
    history->remove(history->entries()[1].content);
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
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:6];
    while((!photoView.tag||!pdfView.tag||![thumbs objectForKey:str(rows[4].content)])&&deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    assert(photoView.tag && photoView.image && pdfView.image);
    printf("JPEG preview %ld, PDF preview %ld, clipboard thumbnail %d\n",(long)photoView.tag,(long)pdfView.tag,[thumbs objectForKey:str(rows[4].content)]!=nil);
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

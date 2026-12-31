#pragma once
#import <Cocoa/Cocoa.h>

@interface StickerPinButton : NSButton
@property(nonatomic,strong) NSImage *stickerImage;
@end
@implementation StickerPinButton
@end

// A sticker owns its source image and vector annotations independently of history.
@interface StickerWindow : NSWindow
@property(nonatomic,copy) void (^spaceAction)(void);
@property(nonatomic,copy) void (^arrowAction)(NSInteger);
@property(nonatomic,copy) void (^escapeAction)(void);
@end
@implementation StickerWindow
-(BOOL)canBecomeKeyWindow{return YES;}
-(BOOL)canBecomeMainWindow{return YES;}
-(void)sendEvent:(NSEvent*)event {
    if(event.type==NSEventTypeKeyDown && event.keyCode==49 && !(event.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption)) && self.spaceAction){self.spaceAction();return;}
    if(event.type==NSEventTypeKeyDown && (event.keyCode==126 || event.keyCode==125) && self.arrowAction){self.arrowAction(event.keyCode==126?1:-1);return;}
    if(event.type==NSEventTypeKeyDown && event.keyCode==53){if(self.escapeAction)self.escapeAction();else [self close];return;}
    [super sendEvent:event];
}
@end

@interface StickerToolbar : NSPanel
@property(nonatomic,copy) void (^spaceAction)(void);
@end
@implementation StickerToolbar
-(BOOL)canBecomeKeyWindow{return YES;}
-(void)sendEvent:(NSEvent*)event {
    if(event.type==NSEventTypeKeyDown && event.keyCode==49 && !(event.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption)) && self.spaceAction){self.spaceAction();return;}
    [super sendEvent:event];
}
@end

@interface StickerCanvas : NSView
@property(nonatomic,strong) NSImage *image;
@property(nonatomic,strong) NSMutableArray *marks;
@property(nonatomic,copy) NSString *tool;
@property(nonatomic,strong) NSColor *color;
@property(nonatomic,strong) NSFont *font;
@property(nonatomic) CGFloat width;
@property(nonatomic) BOOL editing;
@property(nonatomic) BOOL toolSelected;
@property(nonatomic,copy) void (^scrollAction)(NSEvent*);
@property(nonatomic,copy) void (^willAddMark)(void);
@property(nonatomic,copy) void (^magnifyAction)(CGFloat);
-(NSImage *)renderedImage;
@end
@implementation StickerCanvas {
    NSMutableDictionary *active;
    NSImage *pixelated;
}
-(instancetype)initWithFrame:(NSRect)frame { if((self=[super initWithFrame:frame])){_marks=[NSMutableArray array];_tool=@"pen";_color=NSColor.systemRedColor;_font=[NSFont systemFontOfSize:24];_width=3;} return self; }
-(NSPoint)normalized:(NSEvent*)event { NSPoint p=[self convertPoint:event.locationInWindow fromView:nil]; return NSMakePoint(MAX(0,MIN(1,p.x/MAX(1,self.bounds.size.width))),MAX(0,MIN(1,p.y/MAX(1,self.bounds.size.height)))); }
-(BOOL)acceptsFirstResponder{return YES;}
-(void)scrollWheel:(NSEvent*)event {if(self.scrollAction)self.scrollAction(event);}
-(void)magnifyWithEvent:(NSEvent*)event {if(self.magnifyAction)self.magnifyAction(event.magnification); }
-(void)mouseDown:(NSEvent*)event {
    if(!self.editing){[self.window performWindowDragWithEvent:event];return;}
    if(!self.toolSelected)return;
    NSPoint p=[self normalized:event];
    if(self.willAddMark)self.willAddMark();
    if([_tool isEqual:@"text"]){
        NSAlert *alert=[NSAlert new]; alert.messageText=@"文字批注 / Text annotation";
        NSTextField *field=[[NSTextField alloc]initWithFrame:NSMakeRect(0,0,300,25)];alert.accessoryView=field;
        [alert addButtonWithTitle:@"添加 / Add"];[alert addButtonWithTitle:@"取消 / Cancel"];
        if([alert runModal]==NSAlertFirstButtonReturn && field.stringValue.length) { [_marks addObject:[@{@"tool":@"text",@"x":@(p.x),@"y":@(p.y),@"text":field.stringValue,@"color":_color,@"font":_font} mutableCopy]];[self setNeedsDisplay:YES]; } return;
    }
    active=[@{@"tool":_tool,@"x":@(p.x),@"y":@(p.y),@"x2":@(p.x),@"y2":@(p.y),@"points":[NSMutableArray arrayWithObject:@[@(p.x),@(p.y)]],@"color":([_tool isEqual:@"marker"]?[_color colorWithAlphaComponent:.35]:_color),@"width":@([_tool isEqual:@"marker"]?_width*4:_width)} mutableCopy];
    [_marks addObject:active];
}
-(void)mouseDragged:(NSEvent*)event { if(!active)return; NSPoint p=[self normalized:event];active[@"x2"]=@(p.x);active[@"y2"]=@(p.y);if([@[@"pen",@"marker",@"mosaic",@"erase"] containsObject:_tool])[active[@"points"] addObject:@[@(p.x),@(p.y)]];[self setNeedsDisplay:YES]; }
-(void)mouseUp:(NSEvent*)event { if(!active)return;[self mouseDragged:event];active=nil; }
-(void)drawRect:(NSRect)dirty {
    [_image drawInRect:self.bounds fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    [NSGraphicsContext saveGraphicsState];
    CGContextRef context=NSGraphicsContext.currentContext.CGContext;CGContextBeginTransparencyLayer(context,NULL);
    for(NSDictionary *m in _marks){
        NSColor *color=m[@"color"];[color set];NSString *tool=m[@"tool"];
        CGFloat x=[m[@"x"] doubleValue]*w,y=[m[@"y"] doubleValue]*h,x2=[m[@"x2"] doubleValue]*w,y2=[m[@"y2"] doubleValue]*h;
        if([tool isEqual:@"text"]){[m[@"text"] drawAtPoint:NSMakePoint(x,y) withAttributes:@{NSFontAttributeName:m[@"font"],NSForegroundColorAttributeName:color}];continue;}
        NSBezierPath *path=[NSBezierPath bezierPath];path.lineWidth=[m[@"width"] doubleValue];path.lineCapStyle=NSLineCapStyleRound;path.lineJoinStyle=NSLineJoinStyleRound;
        NSRect r=NSMakeRect(MIN(x,x2),MIN(y,y2),fabs(x2-x),fabs(y2-y));
        if([tool isEqual:@"rect"]) [path appendBezierPathWithRect:r];
        else if([tool isEqual:@"ellipse"]) [path appendBezierPathWithOvalInRect:r];
        else if([@[@"pen",@"marker",@"mosaic",@"erase"] containsObject:tool]){BOOL first=YES;for(NSArray *p in m[@"points"]){NSPoint pt=NSMakePoint([p[0] doubleValue]*w,[p[1] doubleValue]*h);if(first){[path moveToPoint:pt];first=NO;}else [path lineToPoint:pt];}}
        else { [path moveToPoint:NSMakePoint(x,y)];[path lineToPoint:NSMakePoint(x2,y2)];if([tool isEqual:@"arrow"]){CGFloat a=atan2(y2-y,x2-x),len=MAX(10,path.lineWidth*4);[path moveToPoint:NSMakePoint(x2-len*cos(a-.5),y2-len*sin(a-.5))];[path lineToPoint:NSMakePoint(x2,y2)];[path lineToPoint:NSMakePoint(x2-len*cos(a+.5),y2-len*sin(a+.5))];} }
        if([tool isEqual:@"erase"]){CGContextSetBlendMode(context,kCGBlendModeClear);path.lineWidth=MAX(14,path.lineWidth*5);[path stroke];CGContextSetBlendMode(context,kCGBlendModeNormal);}
        else if([tool isEqual:@"mosaic"]){
            if(!pixelated){NSSize sz=_image.size;NSSize tiny=NSMakeSize(MAX(1,ceil(sz.width/12)),MAX(1,ceil(sz.height/12)));pixelated=[[NSImage alloc]initWithSize:tiny];[pixelated lockFocus];[_image drawInRect:NSMakeRect(0,0,tiny.width,tiny.height) fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1];[pixelated unlockFocus];}
            CGContextSaveGState(context);CGContextSetLineWidth(context,MAX(18,path.lineWidth*6));CGContextSetLineCap(context,kCGLineCapRound);CGContextBeginPath(context);
            NSArray *pts=m[@"points"];if(pts.count){NSArray *p=pts[0];CGContextMoveToPoint(context,[p[0] doubleValue]*w,[p[1] doubleValue]*h);for(NSArray *q in pts)CGContextAddLineToPoint(context,[q[0] doubleValue]*w,[q[1] doubleValue]*h);}
            CGContextReplacePathWithStrokedPath(context);CGContextClip(context);NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationNone;[pixelated drawInRect:self.bounds fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1];CGContextRestoreGState(context);
        }else [path stroke];
    }
    CGContextEndTransparencyLayer(context);[NSGraphicsContext restoreGraphicsState];
}
-(NSImage*)renderedImage { NSBitmapImageRep *rep=[self bitmapImageRepForCachingDisplayInRect:self.bounds];[self cacheDisplayInRect:self.bounds toBitmapImageRep:rep];NSImage *image=[[NSImage alloc]initWithSize:self.bounds.size];[image addRepresentation:rep];return image; }
@end

@interface StickerController : NSWindowController <NSWindowDelegate>
-(instancetype)initWithImage:(NSImage*)image;
-(instancetype)initWithImage:(NSImage*)image window:(StickerWindow*)window;
@end
@implementation StickerController { StickerCanvas *canvas; NSColorWell *color; StickerToolbar *toolbar; BOOL editing; NSMutableArray *redoMarks; NSMutableArray<NSButton*> *toolButtons; NSView *detailRow; NSMutableArray<NSView*> *colorControls; NSMutableArray<NSView*> *widthControls; NSButton *fontButton; }
-(instancetype)initWithImage:(NSImage*)image {
    NSSize original=image.size;CGFloat ratio=MAX(1,original.width)/MAX(1,original.height);
    CGFloat scale=MIN(1,MIN(700/MAX(1,original.width),550/MAX(1,original.height)));
    NSSize s=NSMakeSize(MAX(100,original.width*scale),MAX(100,original.height*scale));
    if(ratio>1)s.height=s.width/ratio;else s.width=s.height*ratio;
    StickerWindow *w=[[StickerWindow alloc]initWithContentRect:NSMakeRect(200,200,s.width,s.height) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    return [self initWithImage:image window:w];
}
-(instancetype)initWithImage:(NSImage*)image window:(StickerWindow*)w {
    NSSize s=w.contentView.bounds.size;
    if((self=[super initWithWindow:w])){
        for(NSView *view in [w.contentView.subviews copy])[view removeFromSuperview];
        w.title=@"置顶贴图 / Sticker";w.level=NSFloatingWindowLevel;w.hasShadow=YES;w.opaque=NO;w.backgroundColor=NSColor.clearColor;w.delegate=self;w.releasedWhenClosed=NO;
        canvas=[[StickerCanvas alloc]initWithFrame:NSMakeRect(0,0,s.width,s.height)];canvas.image=image;canvas.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;[w.contentView addSubview:canvas];
        __weak StickerController *weakSelf=self;
        w.spaceAction=^{[weakSelf toggleEditing:nil];};w.arrowAction=^(NSInteger direction){[weakSelf changeOpacity:direction];};
        canvas.magnifyAction=^(CGFloat amount){[weakSelf zoomSticker:1+amount];};
        canvas.scrollAction=^(NSEvent *e){[weakSelf scrollSticker:e];};
        redoMarks=[NSMutableArray array];toolButtons=[NSMutableArray array];colorControls=[NSMutableArray array];widthControls=[NSMutableArray array];canvas.willAddMark=^{[weakSelf clearRedo];};
        NSMenu *menu=[[NSMenu alloc]initWithTitle:@"Sticker"];
        for(NSArray *item in @[@[@"编辑 / Edit",NSStringFromSelector(@selector(toggleEditing:))],@[@"复制 / Copy",NSStringFromSelector(@selector(copyImage:))],@[@"另存为 / Save",NSStringFromSelector(@selector(saveImage:))],@[@"关闭 / Close",NSStringFromSelector(@selector(closeSticker:))]]){NSMenuItem *m=[[NSMenuItem alloc]initWithTitle:item[0] action:NSSelectorFromString(item[1]) keyEquivalent:@""];m.target=self;[menu addItem:m];}canvas.menu=menu;
        toolbar=[[StickerToolbar alloc]initWithContentRect:NSMakeRect(0,0,390,27) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        toolbar.spaceAction=^{[weakSelf toggleEditing:nil];};toolbar.releasedWhenClosed=NO;toolbar.hasShadow=YES;toolbar.level=NSFloatingWindowLevel;toolbar.backgroundColor=NSColor.windowBackgroundColor;
        NSView *bar=toolbar.contentView;
        NSArray *symbols=@[@"rectangle",@"oval",@"line.diagonal",@"arrow.up.right",@"pencil.tip",@"highlighter",@"square.grid.3x3.fill",@"textformat",@"eraser"];
        NSArray *tips=@[@"矩形",@"椭圆",@"直线",@"箭头",@"画笔",@"马克笔",@"马赛克",@"文字",@"橡皮擦"];
        for(NSUInteger i=0;i<symbols.count;i++){
            NSButton *button=[NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:symbols[i] accessibilityDescription:tips[i]] target:self action:@selector(selectTool:)];
            button.frame=NSMakeRect(2+i*27,1,27,25);button.autoresizingMask=NSViewMinYMargin;button.bordered=NO;button.tag=i;button.toolTip=tips[i];button.accessibilityLabel=tips[i];button.wantsLayer=YES;button.layer.cornerRadius=4;[bar addSubview:button];[toolButtons addObject:button];
        }
        NSArray *actionSymbols=@[@"arrow.uturn.backward",@"arrow.uturn.forward",@"square.and.arrow.down",@"doc.on.doc",@"checkmark"];
        NSArray *actionTips=@[@"撤销",@"重做",@"另存为",@"复制",@"完成"];
        NSArray *actions=@[NSStringFromSelector(@selector(undo:)),NSStringFromSelector(@selector(redo:)),NSStringFromSelector(@selector(saveImage:)),NSStringFromSelector(@selector(copyImage:)),NSStringFromSelector(@selector(toggleEditing:))];
        for(NSUInteger i=0;i<actions.count;i++){NSButton *b=[NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:actionSymbols[i] accessibilityDescription:actionTips[i]] target:self action:NSSelectorFromString(actions[i])];b.frame=NSMakeRect(249+i*28,1,27,25);b.autoresizingMask=NSViewMinYMargin;b.bordered=NO;b.toolTip=actionTips[i];b.accessibilityLabel=actionTips[i];[bar addSubview:b];}
        detailRow=[[NSView alloc]initWithFrame:NSMakeRect(0,0,390,27)];detailRow.hidden=YES;[bar addSubview:detailRow];
        NSArray *widthTips=@[@"细线",@"中等线宽",@"粗线"];
        for(NSUInteger i=0;i<3;i++){NSButton *b=[NSButton buttonWithTitle:@[@"·",@"•",@"●"][i] target:self action:@selector(selectWidth:)];b.frame=NSMakeRect(3+i*24,2,23,23);b.bordered=NO;b.tag=i;b.toolTip=widthTips[i];b.accessibilityLabel=widthTips[i];[detailRow addSubview:b];[widthControls addObject:b];}
        color=[[NSColorWell alloc]initWithFrame:NSMakeRect(76,2,27,23)];color.bordered=NO;color.color=canvas.color;color.target=self;color.action=@selector(colorChanged:);color.toolTip=@"自定义颜色";color.accessibilityLabel=@"自定义颜色";[detailRow addSubview:color];[colorControls addObject:color];
        NSArray *palette=@[NSColor.blackColor,NSColor.darkGrayColor,NSColor.redColor,NSColor.systemOrangeColor,NSColor.systemYellowColor,NSColor.systemGreenColor,NSColor.systemBlueColor,NSColor.systemPurpleColor,NSColor.whiteColor];
        NSArray *colorNames=@[@"黑色",@"深灰",@"红色",@"橙色",@"黄色",@"绿色",@"蓝色",@"紫色",@"白色"];
        for(NSUInteger i=0;i<palette.count;i++){NSButton *b=[NSButton buttonWithTitle:@"" target:self action:@selector(selectColor:)];b.frame=NSMakeRect(109+i*20,5,18,18);b.bordered=NO;b.tag=i;b.wantsLayer=YES;b.layer.backgroundColor=[palette[i] CGColor];b.layer.borderWidth=1;b.layer.borderColor=NSColor.grayColor.CGColor;b.toolTip=colorNames[i];b.accessibilityLabel=colorNames[i];[detailRow addSubview:b];[colorControls addObject:b];}
        fontButton=[NSButton buttonWithTitle:@"字体" target:self action:@selector(fontChanged:)];fontButton.frame=NSMakeRect(293,2,48,23);fontButton.bordered=NO;fontButton.toolTip=@"选择文字字体和字号";fontButton.accessibilityLabel=fontButton.toolTip;[detailRow addSubview:fontButton];
    }return self;
}
-(void)positionToolbar {NSRect f=self.window.frame;NSScreen *screen=self.window.screen ?: NSScreen.mainScreen;NSRect visible=screen.visibleFrame;CGFloat x=MAX(NSMinX(visible),MIN(NSMinX(f),NSMaxX(visible)-NSWidth(toolbar.frame)));CGFloat y=NSMaxY(f)+8;if(y+NSHeight(toolbar.frame)>NSMaxY(visible))y=NSMinY(f)-NSHeight(toolbar.frame)-8;[toolbar setFrameOrigin:NSMakePoint(x,y)];}
-(void)showToolDetails:(BOOL)show {NSRect frame=toolbar.frame;frame.size.height=show?54:27;[toolbar setFrame:frame display:YES];detailRow.hidden=!show;if(editing)[self positionToolbar];}
-(void)toggleEditing:(id)sender {
    editing=!editing;canvas.editing=editing;
    if(editing){canvas.toolSelected=NO;for(NSButton *b in toolButtons){b.contentTintColor=NSColor.labelColor;b.layer.backgroundColor=NSColor.clearColor.CGColor;}[self showToolDetails:NO];[self positionToolbar];[self.window addChildWindow:toolbar ordered:NSWindowAbove];[toolbar orderFront:nil];}else{[self.window removeChildWindow:toolbar];[toolbar orderOut:nil];}
    [self.window makeKeyWindow];[self.window makeFirstResponder:canvas];
}
-(void)windowDidMove:(NSNotification*)note {if(editing)[self positionToolbar];}
-(void)windowWillClose:(NSNotification*)note {[toolbar orderOut:nil];[self.window removeChildWindow:toolbar];}
-(void)closeSticker:(id)sender {[self.window close];}
-(void)scrollSticker:(NSEvent*)e {
    CGFloat dy=e.scrollingDeltaY;if(fabs(dy)<.01)return;
    if(e.modifierFlags & NSEventModifierFlagControl){self.window.alphaValue=MAX(.15,MIN(1,self.window.alphaValue+(dy>0?.05:-.05)));return;}
    [self zoomSticker:dy>0?1.08:1/1.08];
}
-(void)changeOpacity:(NSInteger)direction {self.window.alphaValue=MAX(.15,MIN(1,self.window.alphaValue+direction*.05));}
-(void)zoomSticker:(CGFloat)factor {
    NSRect frame=self.window.frame;CGFloat width=NSWidth(frame)*factor,height=NSHeight(frame)*factor;
    if(width<40||height<40||width>4000||height>4000)return;
    frame.origin.x-=(width-NSWidth(frame))/2;frame.origin.y-=(height-NSHeight(frame))/2;frame.size=NSMakeSize(width,height);[self.window setFrame:frame display:YES];if(editing)[self positionToolbar];
}
-(void)clearRedo {[redoMarks removeAllObjects];}
-(void)selectTool:(NSButton*)sender {
    canvas.tool=@[@"rect",@"ellipse",@"line",@"arrow",@"pen",@"marker",@"mosaic",@"text",@"erase"][sender.tag];canvas.toolSelected=YES;
    for(NSButton *b in toolButtons){BOOL selected=b==sender;b.contentTintColor=selected?NSColor.controlAccentColor:NSColor.labelColor;b.layer.backgroundColor=selected?[NSColor.controlAccentColor colorWithAlphaComponent:.18].CGColor:NSColor.clearColor.CGColor;}
    BOOL showColors=sender.tag!=6 && sender.tag!=8;
    for(NSView *control in colorControls)control.hidden=!showColors;
    for(NSView *control in widthControls)control.hidden=sender.tag==7;
    fontButton.hidden=sender.tag!=7;
    [self showToolDetails:YES];
}
-(void)selectWidth:(NSButton*)sender {canvas.width=[@[@2,@4,@8][sender.tag] doubleValue];}
-(void)selectColor:(NSButton*)sender {NSArray *palette=@[NSColor.blackColor,NSColor.darkGrayColor,NSColor.redColor,NSColor.systemOrangeColor,NSColor.systemYellowColor,NSColor.systemGreenColor,NSColor.systemBlueColor,NSColor.systemPurpleColor,NSColor.whiteColor];canvas.color=palette[sender.tag];color.color=canvas.color;}
-(void)colorChanged:(id)sender { canvas.color=color.color; }
-(void)fontChanged:(id)sender { [NSFontManager.sharedFontManager setSelectedFont:canvas.font isMultiple:NO];[NSFontManager.sharedFontManager orderFrontFontPanel:self]; }
-(void)changeFont:(id)sender { canvas.font=[sender convertFont:canvas.font]; }
-(void)undo:(id)sender { if(canvas.marks.count){[redoMarks addObject:canvas.marks.lastObject];[canvas.marks removeLastObject];[canvas setNeedsDisplay:YES];} }
-(void)redo:(id)sender {if(redoMarks.count){[canvas.marks addObject:redoMarks.lastObject];[redoMarks removeLastObject];[canvas setNeedsDisplay:YES];}}
-(void)copyImage:(id)sender { NSImage *image=[canvas renderedImage];[NSPasteboard.generalPasteboard clearContents];[NSPasteboard.generalPasteboard writeObjects:@[image]]; }
-(void)saveImage:(id)sender { NSSavePanel *panel=[NSSavePanel savePanel];panel.nameFieldStringValue=@"Sticker.png";[panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){if(response!=NSModalResponseOK)return;NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithData:[self->canvas renderedImage].TIFFRepresentation];NSData *png=[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];NSError *error=nil;if(![png writeToURL:panel.URL options:NSDataWritingAtomic error:&error])[[NSAlert alertWithError:error] runModal];}]; }
@end

@interface PreviewWebController : NSWindowController <WKNavigationDelegate>
-(instancetype)initWithWindow:(NSWindow*)window source:(NSString*)source kind:(NSString*)kind;
@end
@implementation PreviewWebController { WKWebView *web; NSString *sourceText,*sourceKind; }
-(instancetype)initWithWindow:(NSWindow*)window source:(NSString*)source kind:(NSString*)kind {
    if((self=[super initWithWindow:window])){
        sourceText=[source copy];sourceKind=[kind copy];WKWebViewConfiguration *config=[WKWebViewConfiguration new];config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
        web=[[WKWebView alloc]initWithFrame:window.contentView.bounds configuration:config];web.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;web.navigationDelegate=self;[window.contentView addSubview:web];
        NSURL *base=[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"Preview"];[web loadFileURL:[base URLByAppendingPathComponent:@"index.html"] allowingReadAccessToURL:base];
    }return self;
}
-(void)webView:(WKWebView*)view didFinishNavigation:(WKNavigation*)navigation {
    [view callAsyncJavaScript:@"return await render(src,kind,w,h,dark)" arguments:@{@"src":sourceText,@"kind":sourceKind,@"w":@(MAX(1,view.bounds.size.width-24)),@"h":@(MAX(1,view.bounds.size.height-24)),@"dark":@NO} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
}
@end

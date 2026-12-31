#pragma once
#import <Cocoa/Cocoa.h>

// Coordinates of the selection are in the display's AppKit point space.
@interface CaptureSelectionView : NSView
@property(nonatomic,strong) NSImage *screenImage;
@property(nonatomic) NSRect selection;
@property(nonatomic,copy) void (^selectionChanged)(NSRect);
-(NSImage*)selectedImage;
@end
@implementation CaptureSelectionView {
    NSPoint dragStart;
    NSRect dragRect;
    NSInteger dragMode;
}
-(BOOL)acceptsFirstResponder{return YES;}
-(NSPoint)clampPoint:(NSPoint)p {return NSMakePoint(MAX(0,MIN(self.bounds.size.width,p.x)),MAX(0,MIN(self.bounds.size.height,p.y)));}
-(void)mouseDown:(NSEvent*)event {
    dragStart=[self clampPoint:[self convertPoint:event.locationInWindow fromView:nil]];dragRect=self.selection;dragMode=0;
    if(!NSIsEmptyRect(dragRect)){
        NSPoint points[]={NSMakePoint(NSMinX(dragRect),NSMinY(dragRect)),NSMakePoint(NSMaxX(dragRect),NSMinY(dragRect)),NSMakePoint(NSMinX(dragRect),NSMaxY(dragRect)),NSMakePoint(NSMaxX(dragRect),NSMaxY(dragRect))};
        for(int i=0;i<4;i++)if(hypot(dragStart.x-points[i].x,dragStart.y-points[i].y)<12){dragMode=2+i;break;}
        if(!dragMode && NSPointInRect(dragStart,dragRect))dragMode=1;
    }
    if(!dragMode){self.selection=NSMakeRect(dragStart.x,dragStart.y,0,0);if(self.selectionChanged)self.selectionChanged(self.selection);}
}
-(void)mouseDragged:(NSEvent*)event {
    NSPoint p=[self clampPoint:[self convertPoint:event.locationInWindow fromView:nil]];
    if(dragMode==1){NSRect r=dragRect;r.origin.x=MAX(0,MIN(self.bounds.size.width-r.size.width,r.origin.x+p.x-dragStart.x));r.origin.y=MAX(0,MIN(self.bounds.size.height-r.size.height,r.origin.y+p.y-dragStart.y));self.selection=r;}
    else {NSPoint anchor=dragStart;if(dragMode>=2){BOOL right=(dragMode-2)%2;BOOL top=(dragMode-2)/2;anchor=NSMakePoint(right?NSMinX(dragRect):NSMaxX(dragRect),top?NSMinY(dragRect):NSMaxY(dragRect));}self.selection=NSMakeRect(MIN(anchor.x,p.x),MIN(anchor.y,p.y),fabs(anchor.x-p.x),fabs(anchor.y-p.y));}
    if(self.selectionChanged)self.selectionChanged(self.selection);[self setNeedsDisplay:YES];
}
-(void)mouseUp:(NSEvent*)event {[self mouseDragged:event];}
-(void)drawRect:(NSRect)dirty {
    [self.screenImage drawInRect:self.bounds fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1];
    [[NSColor colorWithWhite:0 alpha:.38] setFill];NSRectFillUsingOperation(self.bounds,NSCompositingOperationSourceOver);
    if(NSWidth(self.selection)<2 || NSHeight(self.selection)<2)return;
    [NSGraphicsContext saveGraphicsState];NSRectClip(self.selection);[self.screenImage drawInRect:self.bounds fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1];[NSGraphicsContext restoreGraphicsState];
    [NSColor.controlAccentColor setStroke];NSBezierPath *outline=[NSBezierPath bezierPathWithRect:self.selection];outline.lineWidth=2;[outline stroke];
    [NSColor.whiteColor setFill];NSRect r=self.selection;for(NSValue *v in @[[NSValue valueWithPoint:NSMakePoint(NSMinX(r),NSMinY(r))],[NSValue valueWithPoint:NSMakePoint(NSMaxX(r),NSMinY(r))],[NSValue valueWithPoint:NSMakePoint(NSMinX(r),NSMaxY(r))],[NSValue valueWithPoint:NSMakePoint(NSMaxX(r),NSMaxY(r))]]){NSPoint p=v.pointValue;NSRectFill(NSMakeRect(p.x-3,p.y-3,6,6));}
}
-(NSImage*)selectedImage {
    NSRect r=NSIntersectionRect(self.selection,self.bounds);if(r.size.width<2||r.size.height<2)return nil;
    CGImageRef original=[self.screenImage CGImageForProposedRect:NULL context:nil hints:nil];if(!original)return nil;
    CGFloat sx=CGImageGetWidth(original)/self.bounds.size.width,sy=CGImageGetHeight(original)/self.bounds.size.height;
    CGRect crop=CGRectMake(floor(r.origin.x*sx),floor((self.bounds.size.height-NSMaxY(r))*sy),ceil(r.size.width*sx),ceil(r.size.height*sy));
    CGImageRef part=CGImageCreateWithImageInRect(original,crop);if(!part)return nil;
    NSImage *image=[[NSImage alloc]initWithCGImage:part size:r.size];CGImageRelease(part);return image;
}
@end

@interface CaptureOverlayController : NSWindowController
@property(nonatomic,copy) void (^completion)(NSImage*,NSRect,NSInteger);
-(instancetype)initWithScreen:(NSScreen*)screen image:(NSImage*)image;
@end
@implementation CaptureOverlayController {CaptureSelectionView *selectionView;NSView *actions;}
-(instancetype)initWithScreen:(NSScreen*)screen image:(NSImage*)image {
    StickerWindow *window=[[StickerWindow alloc]initWithContentRect:screen.frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    if((self=[super initWithWindow:window])){
        window.level=NSScreenSaverWindowLevel;window.releasedWhenClosed=NO;window.hasShadow=NO;window.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary;
        selectionView=[[CaptureSelectionView alloc]initWithFrame:window.contentView.bounds];selectionView.screenImage=image;[window.contentView addSubview:selectionView];
        actions=[[NSView alloc]initWithFrame:NSMakeRect(0,0,278,30)];actions.wantsLayer=YES;actions.layer.backgroundColor=NSColor.windowBackgroundColor.CGColor;actions.layer.cornerRadius=5;actions.hidden=YES;[window.contentView addSubview:actions];
        NSArray *titles=@[@"编辑",@"贴图",@"复制",@"另存为",@"取消"];
        for(NSUInteger i=0;i<titles.count;i++){NSButton *b=[NSButton buttonWithTitle:titles[i] target:self action:@selector(performAction:)];b.bordered=NO;b.tag=i;b.toolTip=titles[i];b.accessibilityLabel=titles[i];b.frame=NSMakeRect(i*55,2,54,26);[actions addSubview:b];}
        __weak CaptureOverlayController *weakSelf=self;
        selectionView.selectionChanged=^(NSRect r){[weakSelf placeActions:r];};
        window.escapeAction=^{[weakSelf cancelOperation:nil];};
    }return self;
}
-(void)placeActions:(NSRect)rect {
    actions.hidden=rect.size.width<2||rect.size.height<2;if(actions.hidden)return;
    CGFloat x=MAX(0,MIN(NSMinX(rect),NSWidth(selectionView.bounds)-NSWidth(actions.frame)));CGFloat y=NSMinY(rect)-34;if(y<0)y=MIN(NSHeight(selectionView.bounds)-30,NSMaxY(rect)+4);
    [actions setFrameOrigin:NSMakePoint(x,y)];
}
-(void)performAction:(NSButton*)sender {
    if(sender.tag==4){[self close];if(self.completion)self.completion(nil,NSZeroRect,4);return;}
    NSImage *image=[selectionView selectedImage];if(!image){NSBeep();return;}
    NSRect r=selectionView.selection;r.origin.x+=NSMinX(self.window.frame);r.origin.y+=NSMinY(self.window.frame);
    [self close];if(self.completion)self.completion(image,r,sender.tag);
}
-(void)cancelOperation:(id)sender {[self close];if(self.completion)self.completion(nil,NSZeroRect,4);}
@end

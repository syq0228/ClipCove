#pragma once
#import <Cocoa/Cocoa.h>

// Record an explicit dismissal, not just a launch. A crash or interrupted
// installation must not consume the tour. Older builds only had a permission flag.
enum class GuideMode { none, welcome, update };
static NSString *const guideVersionKey=@"lastChapterGuideVersion";
static GuideMode launchGuide(NSUserDefaults *defaults,NSString *version,BOOL existing){
    NSString *seen=[defaults stringForKey:guideVersionKey];
    if(!seen.length)return existing?GuideMode::update:GuideMode::welcome;
    return [version compare:seen options:NSNumericSearch]==NSOrderedDescending?GuideMode::update:GuideMode::none;
}

@interface GuideWindow : NSWindow
@end
@implementation GuideWindow
-(BOOL)canBecomeKeyWindow{return YES;}
-(void)cancelOperation:(id)sender{[self close];}
@end

@interface GuideOverlay : NSView
@property NSRect focusRect;
@property NSRect bubbleRect;
@property NSRect usable;
@property(nonatomic,copy) void (^navigate)(NSInteger);
@end
@implementation GuideOverlay
-(BOOL)acceptsFirstResponder{return YES;}
-(void)keyDown:(NSEvent*)event{
    if(event.isARepeat)return;
    switch(event.keyCode){
        case 53:self.navigate(0);break;
        case 123:self.navigate(-1);break;
        case 124:case 49:case 36:case 76:self.navigate(1);break;
        default:[super keyDown:event];
    }
}
-(void)drawRect:(NSRect)dirty{
    NSBezierPath *shade=[NSBezierPath bezierPathWithRect:self.bounds];
    NSBezierPath *ring=[NSBezierPath bezierPathWithRoundedRect:_focusRect xRadius:9 yRadius:9];
    [shade appendBezierPath:ring];shade.windingRule=NSWindingRuleEvenOdd;
    [[NSColor colorWithWhite:0 alpha:.64] setFill];[shade fill];
    [NSColor.systemBlueColor setStroke];ring.lineWidth=3;[ring stroke];
    NSRect box=_bubbleRect;
    BOOL horizontal=NSMaxX(box)<=NSMinX(_focusRect) || NSMinX(box)>=NSMaxX(_focusRect);
    BOOL positive=horizontal ? NSMidX(box)>NSMidX(_focusRect) : NSMidY(box)>NSMidY(_focusRect);
    CGFloat sign=positive?1:-1;
    CGFloat position=horizontal?MIN(NSMaxY(box)-23,MAX(NSMinY(box)+23,NSMidY(_focusRect))):
        MIN(NSMaxX(box)-23,MAX(NSMinX(box)+23,NSMidX(_focusRect)));
    CGFloat edge=horizontal?(positive?NSMinX(box):NSMaxX(box)):(positive?NSMinY(box):NSMaxY(box));
    CGFloat tip=horizontal?(positive?NSMaxX(_focusRect):NSMinX(_focusRect)):(positive?NSMaxY(_focusRect):NSMinY(_focusRect));
    NSBezierPath *pointer=[NSBezierPath bezierPath];
    [pointer moveToPoint:horizontal?NSMakePoint(edge+sign,position-10):NSMakePoint(position-10,edge+sign)];
    [pointer lineToPoint:horizontal?NSMakePoint(tip+sign*4,NSMidY(_focusRect)):NSMakePoint(NSMidX(_focusRect),tip+sign*4)];
    [pointer lineToPoint:horizontal?NSMakePoint(edge+sign,position+10):NSMakePoint(position+10,edge+sign)];
    [pointer closePath];
    [NSColor.windowBackgroundColor setFill];[pointer fill];
    [[NSBezierPath bezierPathWithRoundedRect:box xRadius:16 yRadius:16] fill];
}
@end

@interface GuideController : NSWindowController <NSWindowDelegate>
@property(nonatomic,copy) void (^onDismiss)(void);
@property(nonatomic,copy) NSRect (^target)(NSString*);
@property(nonatomic,readonly) NSUInteger stepCount;
@property(nonatomic,readonly) GuideOverlay *overlay;
-(instancetype)initForMode:(GuideMode)mode shortcut:(NSString*)shortcut pinKey:(NSString*)pinKey screen:(NSScreen*)screen;
-(void)refreshPage;
@end

@implementation GuideController {
    NSArray<NSArray<NSString*>*> *steps;
    NSInteger index;
    NSView *bubble;
    NSTextField *heading,*body,*progress;
    NSButton *back,*next;
    NSArray<NSString*> *chapterNames;
    NSArray<NSNumber*> *chapterStarts;
    NSSegmentedControl *chapters;
}
-(instancetype)initForMode:(GuideMode)mode shortcut:(NSString*)shortcut pinKey:(NSString*)pinKey screen:(NSScreen*)screen {
    GuideWindow *panel=[[GuideWindow alloc] initWithContentRect:screen.frame
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    if(!(self=[super initWithWindow:panel]))return nil;
    panel.opaque=NO;panel.backgroundColor=NSColor.clearColor;panel.hasShadow=NO;
    panel.level=NSStatusWindowLevel+1;panel.delegate=self;panel.releasedWhenClosed=NO;
    panel.collectionBehavior=NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorMoveToActiveSpace;
    panel.hidesOnDeactivate=YES;panel.title=dual(@"功能导览",@"ClipCove tour");
    BOOL upgrade=mode==GuideMode::update;
    chapterNames=@[dual(@"界面分区",@"Layout"),dual(@"认识卡片",@"Cards"),dual(@"偏好设置",@"Settings"),dual(@"常用操作",@"Actions")];
    NSMutableArray *pages=[NSMutableArray array],*starts=[NSMutableArray array];
    auto chapter=^{[starts addObject:@(pages.count)];};
    auto step=^(NSString *key,NSString *title,NSString *detail){[pages addObject:@[key,title,detail]];};

    chapter();
    step(@"top",dual(@"顶部 · 搜索与筛选",@"Search and filter"),
        [NSString stringWithFormat:dual(@"按 %@ 打开侧栏。顶部可以输入关键词、切换分类或开启多选。导览用示例卡片介绍功能，不会改动历史记录。",@"Press %@ to open history. Search, filter or select multiple items at the top. The tour uses examples and leaves your history intact."),shortcut]);
    if(!upgrade){
        step(@"list",dual(@"中间 · 历史列表",@"Your history list"),
            dual(@"每张卡片代表一次复制。星标记录排在前面，其他记录按时间倒序排列。卡片顶部显示类型和复制时间。",@"Each card represents a copy. Starred clips come first, followed by the most recent items. The header shows the type and time."));
        step(@"bottom",dual(@"底部 · 记录与设置",@"History controls"),
            dual(@"左边可以暂停或恢复记录，中间显示当前列表的条数，右边的齿轮打开偏好设置。",@"Pause or resume on the left, see the item count in the middle and open Preferences with the gear on the right."));
    }

    chapter();
    step(@"text",dual(@"文字与富文本",@"Plain and rich text"),
        dual(@"普通文字保留原文。富文本还能保留粗体、颜色等样式。右键可以复制纯文本，或编辑一份副本。",@"Plain text keeps the original words. Rich text can also keep bold and color. Right-click to copy plain text or edit a copy."));
    if(!upgrade)step(@"link",dual(@"链接卡片",@"Links"),
        dual(@"单独复制网址时，卡片会标成链接。取回会复制地址，不会自动打开网页。邮箱地址也会单独识别。",@"A copied URL gets a Link label. Restoring it copies the address without opening the page. Email addresses are recognized too."));
    step(@"picture",dual(@"图片卡片",@"Images"),
        dual(@"顶部是图片的像素尺寸，下方是等比例缩略图。按空格看大图，点图钉让图片留在桌面上。",@"The header shows pixel dimensions above a scaled preview. Press Space to enlarge it or use the pin to keep it on your desktop."));
    if(!upgrade){
        step(@"files",dual(@"文件与文件组",@"Files and groups"),
            dual(@"从访达复制多个文件后，缩略图会排在同一张卡片里。右键可定位原文件。这里保存的是路径，原文件移动后需重新复制。",@"Files copied together share a grid. Right-click to reveal them in Finder. ClipCove stores paths, so copy the files again if they move."));
        step(@"markdown",dual(@"Markdown 卡片",@"Markdown"),
            dual(@"标题、列表和加粗会直接排版。取回时仍保留井号、星号等原始标记。",@"Headings, lists and emphasis are formatted here. Restoring the clip preserves the original Markdown syntax."));
        step(@"code",dual(@"代码卡片",@"Code"),
            dual(@"代码按语言高亮，保留换行和缩进。识别有误时，右键打开「预览格式」手动选择语言。",@"Code is highlighted with its indentation intact. Right-click and choose Preview format to correct the detected language."));
    }
    step(@"math",dual(@"LaTeX 公式卡片",@"LaTeX equations"),
        dual(@"这里显示排版后的公式。按回车取回的是可以继续编辑的 LaTeX 源码。",@"This card shows the typeset equation. Return restores its editable LaTeX source."));

    chapter();
    step(@"gear",dual(@"从齿轮进入设置",@"Find Preferences"),
        dual(@"点击右下角的齿轮或按 ⌘ , 打开偏好设置。也可以右键点菜单栏里的 ClipCove 图标。",@"Open Preferences with the gear, press ⌘ , or right-click the ClipCove menu bar icon."));
    if(!upgrade){
        step(@"limit",dual(@"通用 · 历史记录上限",@"General · History limit"),
            dual(@"勾选后可选择保留条数或自定义上限。取消勾选会停止按条数清理。通用页还可设置语言、停靠方向和登录启动。",@"Select a preset or custom limit. Uncheck it to stop trimming by count. This page also controls language, panel side and launch at login."));
        step(@"permissions",dual(@"操作 · 粘贴权限",@"Actions · Permissions"),
            dual(@"在这里检查辅助功能权限。数字键、自动粘贴和连续粘贴都需要授权。手动按 ⌘ V 粘贴无需授权。",@"Check Accessibility here for number keys, automatic paste and sequential paste. Manual paste with ⌘ V works without it."));
        step(@"sizes",dual(@"预览 · 宽度与高度",@"Preview · Card sizes"),
            dual(@"拖动滑块或直接输入数值，调整侧栏宽度、文字和图片最大高度。单张卡片也可以拖动底部短线调整。",@"Drag or type to set panel width and maximum text and image heights. Drag the line under a card to resize just that item."));
    }
    step(@"replay",dual(@"更新 · 重看导览",@"Updates · Replay the tour"),
        dual(@"在这里可以重看完整导览和检查更新。下一章回到侧栏，介绍日常使用的快捷操作。",@"Replay the full tour or check for updates here. The next chapter returns to the panel for everyday shortcuts."));

    chapter();
    if(!upgrade)step(@"search",dual(@"查找并取回",@"Find and restore"),
        dual(@"输入关键词筛选，用 ↑ ↓ 选中记录，再按回车取回。按 ⌘ V 粘贴。想搜索数字，先按 ⌘ F。",@"Type a keyword, select with ↑ ↓ and press Return to restore. Paste with ⌘ V. To search for numbers, start with ⌘ F."));
    step(@"filter",dual(@"分类与收藏",@"Filters and favorites"),
        dual(@"在这里筛选图片、文件、代码或公式。想让常用内容保持在顶部，点星标或按 ⌃ 回车，再从「收藏」中找回。",@"Filter by image, file, code or formula. Click the star or press ⌃ Return to keep a clip at the top and in Favorites."));
    step(@"pasteIndex",dual(@"按数字直接粘贴",@"Paste by number"),
        dual(@"打开侧栏后，按 1–9 直接粘贴对应记录到原应用。搜索和多选时停用，需要辅助功能权限。",@"Press 1–9 to paste the numbered clip into the previous app. This needs Accessibility and is disabled during search or batch selection."));
    step(@"card",dual(@"用空格打开预览",@"Preview with Space"),
        dual(@"清空搜索框，选中记录后按空格查看大图、文件或排版。再按一次空格返回列表。",@"Clear the search, select an item and press Space to preview images, files or formatted text. Press Space again to return."));
    step(@"sticker",dual(@"从历史记录贴图",@"Pin a saved clip"),
        dual(@"找到要对照的记录，点卡片上的图钉。也可以先按空格预览，再点右上角的图钉原地贴住。",@"Click the pin on a card to keep a saved clip on screen. Or press Space and pin the preview in place."));
    step(@"sticker",dual(@"按空格编辑贴图",@"Press Space to edit a sticker"),
        dual(@"点击桌面上的贴图，让它获得焦点，然后按空格打开编辑工具栏。选择画笔、文字或形状后开始标注；再次按空格收起工具栏。关闭前可复制或另存。",@"Click a desktop sticker to focus it, then press Space to open its editing toolbar. Choose a pen, text or shape to annotate. Press Space again to hide the toolbar. Copy or save before closing."));
    step(@"quickPin",dual(@"直接贴出当前剪贴板",@"Pin the current clipboard"),
        pinKey?[NSString stringWithFormat:dual(@"复制内容后按 %@，无需打开历史就能贴出。默认是 ⌥ 1，可在这里关闭或更换。贴图上按空格开始标注。",@"After copying, press %@ to pin directly. The default is ⌥ 1. Change or disable it here. Press Space on a sticker to annotate."),pinKey]:
        dual(@"直接贴图快捷键当前未启用或已被占用。在这里开启并选择组合键，默认是 ⌥ 1。历史卡片上的图钉仍然可用。",@"The shortcut is off or unavailable. Enable it here and choose a combination. The default is ⌥ 1. Card pins still work."));
    step(@"batch",dual(@"多选与连续粘贴",@"Select several clips"),
        dual(@"点「多选」选择几段文字，点「完成」合并复制。也可以连续粘贴，第一条立即粘贴，之后按 ⌃ ⇧ V 继续。",@"Click Select, choose text clips and click Done. Join them or paste the first immediately and use ⌃ ⇧ V for the rest."));
    if(!upgrade)step(@"pause",dual(@"暂停记录，保护隐私",@"Pause history"),
        dual(@"复制敏感内容前点这里暂停，再点一次恢复。暂停期间不会补录。也可以在「忽略」页排除指定应用。",@"Pause before copying sensitive content. Click again to resume. Skipped items stay out of history. Exclude apps under Ignored."));
    steps=pages.copy;chapterStarts=starts.copy;_stepCount=steps.count;
    _overlay=[[GuideOverlay alloc]initWithFrame:panel.contentView.bounds];
    panel.contentView=_overlay;
    _overlay.usable=NSInsetRect([panel convertRectFromScreen:screen.visibleFrame],14,14);
    __weak GuideController *owner=self;
    _overlay.navigate=^(NSInteger direction){
        if(direction==0)[owner finish:nil];else if(direction<0)[owner previous:nil];else [owner advance:nil];
    };
    bubble=[NSView new];[_overlay addSubview:bubble];
    chapters=[NSSegmentedControl segmentedControlWithLabels:chapterNames trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(jump:)];
    chapters.segmentStyle=NSSegmentStyleRounded;chapters.controlSize=NSControlSizeSmall;
    chapters.accessibilityLabel=dual(@"导览章节",@"Tour chapters");
    [bubble addSubview:chapters];
    progress=label(@"",12,YES);
    progress.textColor=NSColor.controlAccentColor;[bubble addSubview:progress];
    heading=label(@"",20,YES);[bubble addSubview:heading];
    body=[NSTextField wrappingLabelWithString:@""];body.font=[NSFont systemFontOfSize:14];[bubble addSubview:body];
    NSButton *skip=[NSButton buttonWithTitle:dual(@"跳过",@"Skip") target:self action:@selector(finish:)];
    skip.bordered=NO;skip.frame=NSMakeRect(10,13,58,32);skip.keyEquivalent=@"\e";[bubble addSubview:skip];
    back=[NSButton buttonWithTitle:dual(@"上一步",@"Back") target:self action:@selector(previous:)];
    next=[NSButton buttonWithTitle:@"" target:self action:@selector(advance:)];next.keyEquivalent=@"\r";
    [bubble addSubview:back];[bubble addSubview:next];
    return self;
}
-(void)jump:(NSSegmentedControl*)sender{
    if(sender.selectedSegment<0)return;
    index=chapterStarts[sender.selectedSegment].integerValue;
    [self refreshPage];
}
-(void)refreshPage{
    NSArray *step=steps[index];
    NSRect area=_overlay.usable;
    NSRect focus=NSIntersectionRect(NSInsetRect([self.window convertRectFromScreen:self.target(step[0])],-4,-4),NSInsetRect(_overlay.bounds,2,2));
    CGFloat width=MIN(356,NSWidth(area));
    body.stringValue=step[2];
    CGFloat textHeight=ceil([body.cell cellSizeForBounds:NSMakeRect(0,0,width-40,1000)].height)+4;
    CGFloat height=176+textHeight;
    CGFloat left=NSMinX(focus)-NSMinX(area),right=NSMaxX(area)-NSMaxX(focus);
    CGFloat x=NSMidX(focus)-width/2,y=NSMidY(focus)-height/2;
    if(MAX(left,right)>=width+20)x=right>=left?NSMaxX(focus)+20:NSMinX(focus)-width-20;
    else y=NSMidY(focus)>NSMidY(area)?NSMinY(focus)-height-20:NSMaxY(focus)+20;
    x=MAX(NSMinX(area),MIN(x,NSMaxX(area)-width));
    y=MAX(NSMinY(area),MIN(y,NSMaxY(area)-height));
    _overlay.focusRect=focus;
    bubble.frame=_overlay.bubbleRect=NSMakeRect(round(x),round(y),width,height);
    NSInteger chapter=0;
    while(chapter+1<chapterStarts.count && index>=chapterStarts[chapter+1].integerValue)chapter++;
    NSInteger start=chapterStarts[chapter].integerValue;
    NSInteger end=chapter+1<chapterStarts.count?chapterStarts[chapter+1].integerValue:steps.count;
    chapters.selectedSegment=chapter;
    chapters.frame=NSMakeRect(16,height-42,width-32,25);
    progress.stringValue=[NSString stringWithFormat:dual(@"第 %ld 章 · %@    %ld / %ld",@"Chapter %ld · %@    %ld / %ld"),(long)chapter+1,chapterNames[chapter],(long)(index-start+1),(long)(end-start)];
    progress.frame=NSMakeRect(20,height-69,width-40,18);
    heading.stringValue=step[1];heading.frame=NSMakeRect(20,height-103,width-40,28);
    body.frame=NSMakeRect(20,58,width-40,textHeight);
    back.frame=NSMakeRect(width-200,13,86,32);next.frame=NSMakeRect(width-112,13,98,32);
    back.hidden=index==0;
    next.title=index+1==steps.count?dual(@"完成",@"Done"):index+1==end?dual(@"下一章",@"Next chapter"):dual(@"下一步",@"Next");
    [_overlay setNeedsDisplay:YES];
    [self.window makeFirstResponder:_overlay];
    if(!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){
        bubble.alphaValue=.5;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context){context.duration=.16;bubble.animator.alphaValue=1;} completionHandler:nil];
    }
    NSAccessibilityPostNotification(heading,NSAccessibilityValueChangedNotification);
}
-(void)previous:(id)sender{if(index>0){index--;[self refreshPage];}}
-(void)advance:(id)sender{if(index+1==steps.count)[self finish:sender];else{index++;[self refreshPage];}}
-(void)finish:(id)sender{[self.window close];}
-(void)windowWillClose:(NSNotification*)note{
    void (^done)(void)=self.onDismiss;self.onDismiss=nil;
    if(done)done();
}
@end

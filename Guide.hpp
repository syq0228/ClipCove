#pragma once
#import <Cocoa/Cocoa.h>

// Record an explicit dismissal, not just a launch. A crash or interrupted
// installation must not consume the tour. Older builds only had a permission flag.
enum class GuideMode { none, welcome, update };
static NSString *const guideVersionKey=@"lastGuideVersion";
static GuideMode launchGuide(NSUserDefaults *defaults,NSString *version,BOOL existing){
    NSString *seen=[defaults stringForKey:guideVersionKey];
    if(!seen.length)return existing?GuideMode::update:GuideMode::welcome;
    return [version compare:seen options:NSNumericSearch]==NSOrderedDescending?GuideMode::update:GuideMode::none;
}

@interface GuideController : NSWindowController <NSWindowDelegate>
@property(nonatomic,copy) void (^onDismiss)(void);
-(instancetype)initForMode:(GuideMode)mode shortcut:(NSString*)shortcut;
@end

@implementation GuideController {
    NSArray<NSArray<NSString*>*> *steps;
    NSInteger index;
    NSImageView *symbol;
    NSTextField *heading,*descriptionField,*hint,*progress;
    NSButton *back,*next,*skip;
}
-(instancetype)initForMode:(GuideMode)mode shortcut:(NSString*)shortcut {
    NSWindow *panel=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,466,308)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    if(!(self=[super initWithWindow:panel]))return nil;
    BOOL upgrade=mode==GuideMode::update;
    panel.title=upgrade?[NSString stringWithFormat:dual(@"ClipCove %@ 的新功能",@"What’s new in ClipCove %@"),localVersion()]:
        dual(@"欢迎使用 ClipCove",@"Welcome to ClipCove");
    panel.delegate=self;panel.releasedWhenClosed=NO;panel.level=NSFloatingWindowLevel;
    [panel center];
    NSMutableArray *pages=[NSMutableArray array];
    if(!upgrade)[pages addObject:@[@"clipboard",
        dual(@"找回刚才复制的内容",@"Find something you copied"),
        [NSString stringWithFormat:dual(@"复制两段文字，按 %@ 打开历史。用 ↑ ↓ 选中第一段，按回车取回，再用 ⌘ V 粘贴到原来的应用。",@"Copy two snippets. Press %@ to open history, use ↑ ↓ to select the first one and press Return. Paste it with ⌘ V in the original app."),shortcut],
        dual(@"也可以点击菜单栏里的剪贴板图标",@"You can also click the clipboard in the menu bar")]];
    [pages addObject:@[@"line.3.horizontal.decrease.circle",
        dual(@"按类型找，给常用内容加星",@"Filter your history and star favorites"),
        [NSString stringWithFormat:dual(@"按 %@ 打开历史，从「全部」切换到图片、文件、代码或 LaTeX。点星标把常用记录留在顶部，再从「收藏」找回。",@"Press %@ and switch All to images, files, code or LaTeX. Star an item to keep it at the top and find it again in Favorites."),shortcut],
        dual(@"按 1–9 直接粘贴对应项，按 ⌘ F 搜索数字",@"Press 1–9 to paste a clip or ⌘ F to search for digits")]];
    [pages addObject:@[@"rectangle.on.rectangle",
        dual(@"按空格看大图和排版",@"Press Space for a closer look"),
        dual(@"清空搜索框，选中一条记录后按空格。可以查看图片、富文本、Markdown 和公式。再按空格关闭预览。",@"Clear the search field and press Space on a selected item to preview images, rich text, Markdown or math. Press Space again to close it."),
        dual(@"右键点文字卡片，可以编辑副本或复制纯文本",@"Right-click text to edit a copy or copy plain text")]];
    [pages addObject:@[@"pin",
        dual(@"把参考资料贴在桌面上",@"Keep a reference on top"),
        dual(@"点任意卡片的图钉，或在预览中点图钉原地贴住。拖动贴图移动，捏合缩放，用 ↑ ↓ 调整透明度。按空格标注，完成后可复制或另存。",@"Pin any card or keep a preview in place with its pin. Drag to move, pinch to zoom, and use ↑ ↓ for opacity. Press Space to annotate, then copy or save."),
        dual(@"⌥ 2 直接贴出剪贴板中的文字、图片或文件",@"⌥ 2 pins text, images or files from the clipboard")]];
    [pages addObject:@[@"text.append",
        dual(@"一次取回多段文字",@"Reuse several snippets together"),
        dual(@"点「多选」，逐条选择文字，再点「完成」。合并复制会按列表顺序换行拼接。连续粘贴会先粘贴第一条，之后每按一次 ⌃ ⇧ V 粘贴下一条。",@"Click Select, choose text items and click Done. Copy together joins them in list order. Sequential paste inserts the first one immediately. Press ⌃ ⇧ V for each remaining item."),
        dual(@"连续粘贴需要辅助功能权限",@"Sequential paste needs Accessibility access")]];
    if(!upgrade)[pages addObject:@[@"hand.raised",
        dual(@"决定哪些内容留在本机",@"Choose what stays on this Mac"),
        dual(@"历史保存在本机，数据库未加密。复制敏感内容前可点左下角暂停，或在「偏好设置 → 忽略」中选择需要暂停记录的应用。",@"History is stored locally in an unencrypted database. Pause before copying sensitive items or choose apps in Preferences → Ignored."),
        dual(@"手动粘贴无需辅助功能权限",@"Manual paste works without Accessibility access")]];
    steps=pages.copy;
    NSView *root=panel.contentView;
    symbol=[[NSImageView alloc] initWithFrame:NSMakeRect(28,227,48,48)];
    symbol.symbolConfiguration=[NSImageSymbolConfiguration configurationWithPointSize:36 weight:NSFontWeightMedium];
    symbol.contentTintColor=NSColor.controlAccentColor;
    [root addSubview:symbol];
    progress=label(@"",12,YES);progress.frame=NSMakeRect(320,244,112,18);
    progress.alignment=NSTextAlignmentRight;progress.textColor=NSColor.secondaryLabelColor;
    [root addSubview:progress];
    heading=label(@"",22,YES);heading.frame=NSMakeRect(32,183,404,32);[root addSubview:heading];
    descriptionField=[NSTextField wrappingLabelWithString:@""];
    descriptionField.font=[NSFont systemFontOfSize:14];descriptionField.frame=NSMakeRect(32,100,402,76);
    [root addSubview:descriptionField];
    hint=[NSTextField wrappingLabelWithString:@""];
    hint.font=[NSFont systemFontOfSize:12];hint.textColor=NSColor.secondaryLabelColor;
    hint.frame=NSMakeRect(32,62,402,35);[root addSubview:hint];
    NSBox *rule=[NSBox new];rule.boxType=NSBoxSeparator;rule.frame=NSMakeRect(0,60,466,1);[root addSubview:rule];
    skip=[NSButton buttonWithTitle:dual(@"跳过",@"Skip") target:self action:@selector(finish:)];
    skip.bordered=NO;skip.frame=NSMakeRect(20,15,60,30);skip.keyEquivalent=@"\e";[root addSubview:skip];
    back=[NSButton buttonWithTitle:dual(@"上一步",@"Back") target:self action:@selector(previous:)];
    back.frame=NSMakeRect(240,14,90,32);[root addSubview:back];
    next=[NSButton buttonWithTitle:@"" target:self action:@selector(advance:)];
    next.frame=NSMakeRect(332,14,110,32);next.keyEquivalent=@"\r";[root addSubview:next];
    [self refreshPage];return self;
}
-(void)refreshPage{
    NSArray *step=steps[index];
    symbol.image=icon(step[0]) ?: NSApp.applicationIconImage;
    heading.stringValue=step[1];descriptionField.stringValue=step[2];hint.stringValue=step[3];
    progress.stringValue=[NSString stringWithFormat:@"%ld / %ld",(long)index+1,(long)steps.count];
    back.hidden=index==0;
    next.title=index+1==steps.count?dual(@"完成",@"Done"):dual(@"下一步",@"Next");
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

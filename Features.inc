// Categories and batch operations retain the original clipboard data.
-(BOOL)matchesCategory:(const ClipboardEntry&)e{
    if(category==0)return YES;
    if(category==1)return e.kind==ClipKind::Text || e.kind==ClipKind::RichText;
    if(category==2)return e.kind==ClipKind::Image;
    if(category==3)return e.kind==ClipKind::Files;
    if(category==4){if(e.kind!=ClipKind::Text && e.kind!=ClipKind::RichText)return NO;NSString *k=detectText(str(e.content),NO);return ![@[@"文本",@"富文本",@"链接",@"邮箱",@"Markdown",@"LaTeX"] containsObject:k];}
    if(category==5){if(e.kind!=ClipKind::Text && e.kind!=ClipKind::RichText)return NO;return [detectText(str(e.content),NO) isEqual:@"LaTeX"];}
    return e.pinned;
}
-(void)categoryChanged:(NSPopUpButton*)sender{category=sender.indexOfSelectedItem;[self refresh];}
-(void)restorePlain:(NSInteger)i{
    if(i<0||i>=rows.size()||(rows[i].kind!=ClipKind::Text&&rows[i].kind!=ClipKind::RichText)){NSBeep();return;}
    [pb clearContents];[pb setString:str(rows[i].content) forType:NSPasteboardTypeString];last=pb.changeCount;[self hide];
}
-(void)editSelected:(NSMenuItem*)sender{
    for(NSInteger i=0;i<(NSInteger)rows.size();i++)if([str(rows[i].content) isEqual:sender.representedObject]){[self editClip:i];return;}
}
-(void)plainSelected:(NSMenuItem*)sender{
    for(NSInteger i=0;i<(NSInteger)rows.size();i++)if([str(rows[i].content) isEqual:sender.representedObject]){[self restorePlain:i];return;}
}
-(void)editClip:(NSInteger)i{
    if(i<0||i>=rows.size()||(rows[i].kind!=ClipKind::Text&&rows[i].kind!=ClipKind::RichText)){NSBeep();return;}
    auto original=rows[i];
    NSAlert *a=[NSAlert new];a.messageText=dual(@"编辑副本",@"Edit a copy");
    a.informativeText=dual(@"保存为新的纯文本记录。原记录不会改变。",@"Save a new plain-text item. The original remains.");
    NSScrollView *sc=[[NSScrollView alloc]initWithFrame:NSMakeRect(0,0,480,260)];
    sc.hasVerticalScroller=YES;NSTextView *text=[[NSTextView alloc]initWithFrame:sc.bounds];
    text.string=str(original.content);text.font=[NSFont systemFontOfSize:14];text.verticallyResizable=YES;
    text.textContainer.widthTracksTextView=YES;sc.documentView=text;a.accessoryView=sc;
    [a addButtonWithTitle:L(@"save")];[a addButtonWithTitle:L(@"cancel")];
    BOOL prior=modal;modal=YES;NSModalResponse result=[a runModal];modal=prior;
    if(result!=NSAlertFirstButtonReturn || !text.string.length)return;
    try{history->add(bytes([text.string dataUsingEncoding:NSUTF8StringEncoding]));[self refresh];}
    catch(...){[self fail];}
}
-(void)openStickerImage:(NSImage*)image{
    if(!image){NSBeep();return;}
    if(!auxiliaryWindows)auxiliaryWindows=[NSMutableArray array];
    NSIndexSet *closed=[auxiliaryWindows indexesOfObjectsPassingTest:^BOOL(NSWindowController *c,NSUInteger i,BOOL *stop){return !c.window.visible;}];
    [auxiliaryWindows removeObjectsAtIndexes:closed];
    StickerController *controller=[[StickerController alloc]initWithImage:image];[auxiliaryWindows addObject:controller];[controller showWindow:nil];[NSApp activateIgnoringOtherApps:YES];
}
-(NSImage*)textSticker:(NSString*)text rich:(NSAttributedString*)rich{
    if(!rich.length && !text.length)return nil;
    NSAttributedString *content=rich.length?rich:[[NSAttributedString alloc]initWithString:text attributes:@{
        NSFontAttributeName:[NSFont systemFontOfSize:16],NSForegroundColorAttributeName:NSColor.labelColor}];
    if(content.length>12000)content=[content attributedSubstringFromRange:[content.string rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,12000)]];
    NSStringDrawingOptions opts=NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingUsesFontLeading|NSStringDrawingTruncatesLastVisibleLine;
    NSRect measure=[content boundingRectWithSize:NSMakeSize(620,2000) options:opts];
    NSSize size=NSMakeSize(MIN(652,MAX(100,ceil(NSWidth(measure))+34)),MIN(2032,MAX(48,ceil(NSHeight(measure))+32)));
    NSImage *image=[[NSImage alloc]initWithSize:size];[image lockFocus];
    [NSColor.textBackgroundColor setFill];NSRectFill(NSMakeRect(0,0,size.width,size.height));
    [content drawWithRect:NSMakeRect(16,16,size.width-32,size.height-32) options:opts];[image unlockFocus];
    return image;
}
-(void)pinText:(NSString*)text rich:(NSAttributedString*)rich kind:(NSString*)kind{
    if(text.length>24000 || [@[@"文本",@"富文本",@"链接",@"邮箱"] containsObject:kind]){
        [self openStickerImage:[self textSticker:text rich:rich]];return;
    }
    if(!renderer)renderer=[TextRenderer new];
    __weak App *owner=self;
    [renderer renderSticker:text kind:kind completion:^(NSImage *rendered){
        if(!rendered){[owner openStickerImage:[owner textSticker:text rich:rich]];return;}
        NSSize size=NSMakeSize(rendered.size.width+28,rendered.size.height+24);
        NSImage *image=[[NSImage alloc]initWithSize:size];[image lockFocus];
        [NSColor.whiteColor setFill];NSRectFill(NSMakeRect(0,0,size.width,size.height));
        [rendered drawAtPoint:NSMakePoint(14,12) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
        [image unlockFocus];[owner openStickerImage:image];
    }];
}
-(void)pinFiles:(NSArray<NSString*>*)paths{
    if(!paths.count){NSBeep();return;}
    NSString *names=[[paths valueForKey:@"lastPathComponent"] componentsJoinedByString:@"\n"];
    if(paths.count>1){
        [self openStickerImage:[self textSticker:names rich:nil]];return;
    }
    NSURL *url=[NSURL fileURLWithPath:paths.firstObject];
    NSNumber *regular=nil;[url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    if(!regular.boolValue){[self openStickerImage:[self textSticker:names rich:nil]];return;}
    if(imagePath(url.path)){
        NSImage *image=[[NSImage alloc]initWithContentsOfURL:url];
        if(image.isValid){[self openStickerImage:image];return;}
    }
    QLThumbnailGenerationRequest *request=[[QLThumbnailGenerationRequest alloc]initWithFileAtURL:url size:CGSizeMake(650,650) scale:2 representationTypes:QLThumbnailGenerationRequestRepresentationTypeThumbnail];
    [QLThumbnailGenerator.sharedGenerator generateBestRepresentationForRequest:request completionHandler:^(QLThumbnailRepresentation *rep,NSError *error){
        dispatch_async(dispatch_get_main_queue(),^{[self openStickerImage:rep.NSImage ?: [self textSticker:names rich:nil]];});
    }];
}
-(void)pinClipboard{
    NSPasteboard *board=pb ?: NSPasteboard.generalPasteboard;
    NSArray *urls=[board readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    if(urls.count){[self pinFiles:[urls valueForKey:@"path"]];return;}
    NSData *rtf=[board dataForType:NSPasteboardTypeRTF];
    NSData *html=[board dataForType:NSPasteboardTypeHTML];
    NSAttributedString *rich=rtf.length && rtf.length<=4000000?decodeRTF(rtf):nil;
    if(!rich.length && html.length && html.length<=4000000)rich=inlineHTML(html);
    NSString *text=[board stringForType:NSPasteboardTypeString];
    if(!rich.length || !text.length){
        NSImage *image=[board readObjectsForClasses:@[NSImage.class] options:@{}].firstObject;
        if(image){[self openStickerImage:image];return;}
    }
    if(!text.length)text=rich.string;
    if(text.length){[self pinText:text rich:rich kind:detectText(text,rich.length>0)];return;}
    NSAlert *a=[NSAlert new];a.messageText=dual(@"剪贴板没有可贴图的内容",@"Nothing to pin");
    a.informativeText=dual(@"请先复制文字、图片或文件。",@"Copy text, an image or files first.");[a runModal];
}
-(void)startScreenCapture{
    if(capturingScreen)return;
    if(!CGPreflightScreenCaptureAccess()){
        CGRequestScreenCaptureAccess();
        NSAlert *notice=[NSAlert new];notice.messageText=dual(@"需要屏幕录制权限",@"Screen recording permission required");notice.informativeText=dual(@"请在系统设置中允许 ClipCove 录制屏幕，然后重新启动应用并按 ⌥1。",@"Allow ClipCove in Screen Recording settings, restart the app, then press Option-1.");[notice runModal];return;
    }
    NSScreen *screen=NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    for(NSScreen *candidate in NSScreen.screens)if(NSPointInRect(NSEvent.mouseLocation,candidate.frame)){screen=candidate;break;}
    if(!screen){NSBeep();return;}capturingScreen=YES;if(win.visible)[self dismissPanel];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,200*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        NSNumber *number=screen.deviceDescription[@"NSScreenNumber"];CGImageRef capture=CGDisplayCreateImage((CGDirectDisplayID)number.unsignedIntValue);
        if(!capture){self->capturingScreen=NO;NSAlert *a=[NSAlert new];a.messageText=dual(@"无法读取屏幕",@"Screen capture failed");a.informativeText=dual(@"请检查屏幕录制权限并重试。",@"Check screen recording permission and try again.");[a runModal];return;}
        NSImage *image=[[NSImage alloc]initWithCGImage:capture size:screen.frame.size];CGImageRelease(capture);
        CaptureOverlayController *overlay=[[CaptureOverlayController alloc]initWithScreen:screen image:image];
        if(!self->auxiliaryWindows)self->auxiliaryWindows=[NSMutableArray array];[self->auxiliaryWindows addObject:overlay];
        __weak CaptureOverlayController *weakOverlay=overlay;
        overlay.completion=^(NSImage *result,NSRect frame,NSInteger action){
            self->capturingScreen=NO;CaptureOverlayController *old=weakOverlay;if(old)[self->auxiliaryWindows removeObject:old];if(!result)return;
            if(action==0 || action==1){
                StickerWindow *window=[[StickerWindow alloc]initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
                StickerController *sticker=[[StickerController alloc]initWithImage:result window:window];[self->auxiliaryWindows addObject:sticker];[sticker showWindow:nil];[window makeKeyAndOrderFront:nil];
                if(action==0)[sticker toggleEditing:nil];return;
            }
            if(action==2){[self->pb clearContents];[self->pb writeObjects:@[result]];self->last=self->pb.changeCount;return;}
            if(action==3){NSSavePanel *panel=[NSSavePanel savePanel];panel.nameFieldStringValue=@"ClipCove.png";if([panel runModal]!=NSModalResponseOK)return;
                NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithData:result.TIFFRepresentation];NSData *data=[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];NSError *error=nil;
                if(!data || ![data writeToURL:panel.URL options:NSDataWritingAtomic error:&error]){if(error)[NSApp presentError:error];else NSBeep();}}
        };
        [overlay showWindow:nil];[NSApp activateIgnoringOtherApps:YES];[overlay.window makeKeyAndOrderFront:nil];[overlay.window makeFirstResponder:overlay.window.contentView.subviews.firstObject];
    });
}
-(void)stickerFromRow:(NSView*)sender{
    NSInteger i=[table rowForView:sender];if(i<0 || i>=rows.size())return;
    const auto &entry=rows[i];
    if(entry.kind==ClipKind::Image){[self openStickerImage:[[NSImage alloc]initWithData:[self imageData:entry]]];return;}
    if(entry.kind==ClipKind::Files){[self pinFiles:pathsFor(entry)];return;}
    NSString *source=titleFor(entry),*mode=nil;
    try{mode=store->mode(entry.content);}catch(...){[self fail];return;}
    if(!testing && [prefs boolForKey:@"plainView"])mode=@"文本";
    BOOL formatted=entry.kind==ClipKind::RichText;
    [self pinText:source rich:formatted&&!mode?[self styledText:entry]:nil kind:mode ?: detectText(source,formatted)];
}
-(void)finishPinPreview:(StickerPinButton*)sender image:(NSImage*)image{
    StickerWindow *window=(StickerWindow*)sender.window;
    if(!window || !image){sender.hidden=NO;NSBeep();return;}
    NSWindowController *old=window.windowController;
    StickerController *controller=[[StickerController alloc]initWithImage:image window:window];
    [auxiliaryWindows removeObject:old];[auxiliaryWindows addObject:controller];
    [window makeKeyAndOrderFront:nil];[window makeFirstResponder:window.contentView.subviews.firstObject];
}
-(void)stickerFromPreview:(StickerPinButton*)sender{
    StickerWindow *window=(StickerWindow*)sender.window;if(!window)return;
    if(sender.stickerImage){[self finishPinPreview:sender image:sender.stickerImage];return;}
    NSView *box=window.contentView;sender.hidden=YES;
    WKWebView *web=nil;for(NSView *v in box.subviews)if([v isKindOfClass:WKWebView.class])web=(WKWebView*)v;
    if(web){
        if(web.loading){sender.hidden=NO;NSBeep();return;}
        [web takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image,NSError *error){
            if(!image){sender.hidden=NO;NSBeep();return;}[self finishPinPreview:sender image:image];
        }];return;
    }
    NSBitmapImageRep *rep=[box bitmapImageRepForCachingDisplayInRect:box.bounds];
    if(rep)[box cacheDisplayInRect:box.bounds toBitmapImageRep:rep];
    NSImage *image=rep?[[NSImage alloc]initWithSize:box.bounds.size]:nil;if(rep)[image addRepresentation:rep];
    [self finishPinPreview:sender image:image];
}
-(void)showLargePreview:(NSInteger)i{
    if(i<0||i>=rows.size())return;
    auto e=rows[i];NSString *title=titleFor(e);
    NSRect screen=(NSScreen.mainScreen ?: NSScreen.screens.firstObject).visibleFrame;
    CGFloat maxW=MIN(1000,screen.size.width*.85),maxH=MIN(760,screen.size.height*.82);
    NSSize previewSize=NSMakeSize(MIN(820,maxW),MIN(620,maxH));
    if(e.kind==ClipKind::Image){
        NSImage *image=[[NSImage alloc]initWithData:[self imageData:e]];
        NSSize size=image.size;CGFloat scale=MIN(maxW/MAX(1,size.width),maxH/MAX(1,size.height));
        previewSize=NSMakeSize(MAX(1,size.width*scale),MAX(1,size.height*scale));
    }else if(e.kind==ClipKind::Text || e.kind==ClipKind::RichText){
        NSAttributedString *rich=e.kind==ClipKind::RichText?[self styledText:e]:nil;
        NSAttributedString *text=rich.length?rich:[[NSAttributedString alloc]initWithString:title attributes:@{NSFontAttributeName:[NSFont systemFontOfSize:15]}];
        NSRect line=[text boundingRectWithSize:NSMakeSize(maxW-36,CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingUsesFontLeading];
        previewSize=NSMakeSize(MIN(maxW,MAX(180,ceil(line.size.width)+40)),MIN(maxH,MAX(65,ceil(line.size.height)+40)));
    }
    StickerWindow *window=[[StickerWindow alloc]initWithContentRect:NSMakeRect(0,0,previewSize.width,previewSize.height) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.title=dual(@"预览",@"Preview");window.releasedWhenClosed=NO;window.hasShadow=YES;[window center];
    __weak NSWindow *weakWindow=window;
    window.spaceAction=^{NSWindow *target=weakWindow;if(!target)return;NSRect f=target.frame;NSRect small=NSInsetRect(f,f.size.width*.04,f.size.height*.04);[NSAnimationContext runAnimationGroup:^(NSAnimationContext *context){context.duration=.18;context.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];[target.animator setFrame:small display:YES];target.animator.alphaValue=0;} completionHandler:^{[target close];}];};
    NSWindowController *controller=[[NSWindowController alloc]initWithWindow:window];
    if(!auxiliaryWindows)auxiliaryWindows=[NSMutableArray array];
    NSIndexSet *closed=[auxiliaryWindows indexesOfObjectsPassingTest:^BOOL(NSWindowController *c,NSUInteger idx,BOOL *stop){return !c.window.visible;}];[auxiliaryWindows removeObjectsAtIndexes:closed];[auxiliaryWindows addObject:controller];
    NSView *box=window.contentView;
    if(e.kind==ClipKind::Image){
        NSImage *image=[[NSImage alloc]initWithData:[self imageData:e]];
        NSImageView *v=[[NSImageView alloc]initWithFrame:box.bounds];v.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;v.image=image;v.imageScaling=NSImageScaleProportionallyUpOrDown;[box addSubview:v];

    }else if(e.kind==ClipKind::Files){
        NSURL *file=[NSURL fileURLWithPath:pathsFor(e).firstObject ?: @"/"];
        QLPreviewView *v=[[QLPreviewView alloc]initWithFrame:box.bounds style:QLPreviewViewStyleNormal];v.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;v.previewItem=(id<QLPreviewItem>)file;[box addSubview:v];[v refreshPreviewItem];
    }else{
        NSString *kind=detectText(title,e.kind==ClipKind::RichText);
        BOOL renderable=![@[@"文本",@"富文本",@"链接",@"邮箱"] containsObject:kind];
        if(renderable){
            PreviewWebController *webController=[[PreviewWebController alloc]initWithWindow:window source:title kind:syntaxName(kind)];
            [auxiliaryWindows removeLastObject];[auxiliaryWindows addObject:webController];controller=webController;
        }else{
            NSScrollView *sc=[[NSScrollView alloc]initWithFrame:box.bounds];sc.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;sc.hasVerticalScroller=YES;
            NSTextView *v=[[NSTextView alloc]initWithFrame:sc.bounds];v.editable=NO;v.selectable=YES;v.verticallyResizable=YES;v.textContainer.widthTracksTextView=YES;v.textContainerInset=NSMakeSize(16,16);
            NSAttributedString *rich=e.kind==ClipKind::RichText?[self styledText:e]:nil;
            if(rich.length)[v.textStorage setAttributedString:rich];else {v.font=[NSFont systemFontOfSize:15];v.string=title;}
            sc.documentView=v;[box addSubview:sc];
        }
    }
    StickerPinButton *pin=[[StickerPinButton alloc]initWithFrame:NSMakeRect(NSWidth(box.bounds)-36,NSHeight(box.bounds)-36,28,28)];pin.image=icon(@"pin");pin.bordered=NO;pin.target=self;pin.action=@selector(stickerFromPreview:);pin.toolTip=dual(@"置顶贴图",@"Pin as sticker");pin.autoresizingMask=NSViewMinXMargin|NSViewMinYMargin;
    if(e.kind==ClipKind::Image)pin.stickerImage=[[NSImage alloc]initWithData:[self imageData:e]];
    [box addSubview:pin];
    NSRect finalFrame=window.frame;NSRect initialFrame=NSInsetRect(finalFrame,finalFrame.size.width*.04,finalFrame.size.height*.04);
    [window setFrame:initialFrame display:NO];window.alphaValue=0;[controller showWindow:nil];[window makeKeyWindow];[NSApp activateIgnoringOtherApps:YES];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context){context.duration=.18;context.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];[window.animator setFrame:finalFrame display:YES];window.animator.alphaValue=1;} completionHandler:nil];
}
-(void)batchAction:(NSButton*)sender{
    if(!batchMode){batchMode=YES;table.allowsMultipleSelection=YES;[table deselectAll:nil];sender.title=dual(@"完成",@"Done");return;}
    NSIndexSet *indexes=table.selectedRowIndexes;
    if(!indexes.count){batchMode=NO;table.allowsMultipleSelection=NO;sender.title=dual(@"多选",@"Select");return;}
    NSMutableArray *items=[NSMutableArray array];
    [indexes enumerateIndexesUsingBlock:^(NSUInteger i,BOOL *stop){
        if(i<self->rows.size()){
            auto &e=self->rows[i];
            if(e.kind==ClipKind::Text||e.kind==ClipKind::RichText)[items addObject:str(e.content)];
        }
    }];
    if(items.count!=indexes.count){
        NSAlert *a=[NSAlert new];a.messageText=dual(@"请选择文字记录",@"Select text items");
        a.informativeText=dual(@"合并复制与连续粘贴仅支持文字。",@"Batch copy and sequential paste currently support text.");[a runModal];return;
    }
    NSAlert *a=[NSAlert new];a.messageText=dual(@"复制所选文字",@"Copy selected text");
    a.informativeText=dual(@"按列表从上到下依次处理。连续粘贴需要辅助功能权限，并使用 ⌃⇧V 粘贴下一条。",@"Items follow list order. Sequential paste uses Ctrl-Shift-V and requires Accessibility permission.");
    [a addButtonWithTitle:dual(@"合并复制",@"Copy together")];
    [a addButtonWithTitle:dual(@"连续粘贴",@"Sequential paste")];
    [a addButtonWithTitle:L(@"cancel")];
    BOOL was=modal;modal=YES;NSModalResponse choice=[a runModal];modal=was;
    if(choice==NSAlertFirstButtonReturn){
        [pb clearContents];[pb setString:[items componentsJoinedByString:@"\n"] forType:NSPasteboardTypeString];last=pb.changeCount;
        batchMode=NO;table.allowsMultipleSelection=NO;sender.title=dual(@"多选",@"Select");[self hide];
    }else if(choice==NSAlertSecondButtonReturn){
        if(!sequenceHot || !AXIsProcessTrusted()){
            if(!AXIsProcessTrusted())requestPasteAccess();
            NSAlert *notice=[NSAlert new];notice.messageText=dual(@"需要辅助功能权限和可用快捷键 ⌃⇧V",@"Accessibility and Ctrl-Shift-V required");
            notice.informativeText=dual(@"授权后请重新选择，或使用合并复制。",@"Grant permission and retry, or copy together.");[notice runModal];return;
        }
        sequence=items.mutableCopy;sequenceIndex=0;
        batchMode=NO;table.allowsMultipleSelection=NO;sender.title=dual(@"多选",@"Select");
        [self nextSequence:nil];
    }
}
-(void)nextSequence:(id)sender{
    if(sequenceIndex>=sequence.count){sequence=nil;sequenceIndex=0;NSBeep();return;}
    NSString *item=sequence[sequenceIndex++];
    [pb clearContents];[pb setString:item forType:NSPasteboardTypeString];last=pb.changeCount;
    NSRunningApplication *dest=NSWorkspace.sharedWorkspace.frontmostApplication;
    if(!dest || dest.processIdentifier==NSProcessInfo.processInfo.processIdentifier)dest=previous;
    if(!dest || dest.terminated){sequence=nil;NSBeep();return;}
    NSInteger generation=last;
    if(win.visible)[self dismissPanel];
    [dest activateWithOptions:0];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,250*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(!dest.active || self->pb.changeCount!=generation){self->sequence=nil;NSBeep();return;}
        for(bool down:{true,false}){
            CGEventRef ev=CGEventCreateKeyboardEvent(NULL,kVK_ANSI_V,down);
            if(ev){CGEventSetFlags(ev,kCGEventFlagMaskCommand);CGEventPostToPid(dest.processIdentifier,ev);CFRelease(ev);}
        }
    });
}

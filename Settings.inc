// Independent preferences window. Control identifiers are stable across languages.
-(void)preparePreferences{
    BOOL first=!settingsWindow;
    if(first){
        settingsWindow=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,404,320)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable
            backing:NSBackingStoreBuffered defer:NO];
        settingsWindow.releasedWhenClosed=NO;
        settingsWindow.level=NSFloatingWindowLevel;
        [settingsWindow center];
    }
    [self drawPreferences];
    if(first)[settingsWindow center];
}
-(void)options:(id)sender{
    if(guide){[self showPanel];return;}
    [self preparePreferences];
    [NSApp activateIgnoringOtherApps:YES];
    [settingsWindow makeKeyAndOrderFront:nil];
}
-(void)selectPage:(NSButton*)b{settingsPage=b.tag;[self drawPreferences];}
-(void)drawPreferences{
    settingsWindow.title=L(@"settings");
    settingsWindow.appearance=win.appearance;

    NSArray *icons=@[@"switch.2",@"command",@"rectangle.on.rectangle",@"minus.circle",@"folder",@"arrow.down.circle"];
    NSArray *names=@[@"general",@"actions",@"preview",@"ignored",@"folders",@"updates"];
    // Keep the toolbar centered. Measure translated titles before sizing the window.
    CGFloat pitch=60;
    for(NSString *key in names){
        CGFloat measured=[L(key) sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:12]}].width;
        pitch=MAX(pitch,ceil(measured)+12);
    }
    BOOL compact=[language hasPrefix:@"zh"];
    CGFloat width=MAX(compact?404:490,6*pitch+12);
    CGFloat x=compact?136:round(width*.39);
    CGFloat controlWidth=compact?184:MIN(240,width-x-20);
    NSFont *bodyFont=[NSFont systemFontOfSize:13];
    CGFloat buttonWidth=MIN(width-40,compact?200:280);
    CGFloat buttonLeft=round((width-buttonWidth)/2);
    if(NSWidth(settingsWindow.contentView.bounds)!=width){
        CGFloat center=NSMidX(settingsWindow.frame);
        [settingsWindow setContentSize:NSMakeSize(width,320)];
        NSRect bounds=settingsWindow.frame;
        bounds.origin.x=round(center-width/2);
        [settingsWindow setFrame:[settingsWindow constrainFrameRect:bounds toScreen:settingsWindow.screen] display:NO];
    }
    NSView *container=[[NSView alloc]initWithFrame:NSMakeRect(0,0,width,320)];
    settingsWindow.contentView=container;
    for(int i=0;i<6;i++){
        NSButton *b=[NSButton buttonWithTitle:@"" target:self action:@selector(selectPage:)];
        b.bordered=NO;b.tag=i;b.frame=NSMakeRect((width-6*pitch)/2+pitch*i+2,267,pitch-4,48);
        b.wantsLayer=YES;b.layer.cornerRadius=7;
        if(i==settingsPage)b.layer.backgroundColor=[NSColor.controlAccentColor colorWithAlphaComponent:.10].CGColor;
        NSColor *tint=i==settingsPage?NSColor.controlAccentColor:NSColor.secondaryLabelColor;
        NSImageView *image=[[NSImageView alloc]initWithFrame:NSMakeRect((pitch-4-20)/2,3,20,20)];
        image.image=[icon(icons[i]) imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:17 weight:NSFontWeightRegular]];image.contentTintColor=tint;[b addSubview:image];
        NSTextField *caption=label(L(names[i]),12);caption.alignment=NSTextAlignmentCenter;caption.textColor=tint;caption.frame=NSMakeRect(0,26,pitch-4,18);[b addSubview:caption];
        b.toolTip=L(names[i]);b.accessibilityLabel=L(names[i]);
        [container addSubview:b];
    }
    NSBox *divider=[NSBox new];divider.boxType=NSBoxSeparator;divider.frame=NSMakeRect(0,262,width,1);[container addSubview:divider];
    auto field=^(NSString *key,CGFloat y){
        NSTextField *l=label(L(key),13);l.toolTip=l.stringValue;l.alignment=NSTextAlignmentRight;l.frame=NSMakeRect(6,y+6,x-14,18);[container addSubview:l];
    };
    auto action=^(NSString *title,int tag,CGFloat y,BOOL check,BOOL state){
        NSButton *b=check?[NSButton checkboxWithTitle:title target:self action:@selector(preferenceChanged:)]:[NSButton buttonWithTitle:title target:self action:@selector(preferenceChanged:)];
        b.tag=tag;b.state=state;b.frame=NSMakeRect(x,y,width-x-8,30);b.font=bodyFont;
        if(!check){b.bordered=NO;b.alignment=NSTextAlignmentCenter;b.contentTintColor=NSColor.labelColor;b.wantsLayer=YES;b.layer.cornerRadius=5;b.layer.backgroundColor=[NSColor.labelColor colorWithAlphaComponent:.06].CGColor;}
        [container addSubview:b];return b;
    };
    auto centeredAction=^(NSString *title,int tag,CGFloat y){
        action(title,tag,y,NO,NO).frame=NSMakeRect(buttonLeft,y,buttonWidth,30);
    };
    auto popup=^(NSString *key,NSArray *values,NSInteger idx,int tag,CGFloat y){
        field(key,y);NSPopUpButton *b=[[NSPopUpButton alloc]initWithFrame:NSMakeRect(x,y,controlWidth,30) pullsDown:NO];
        b.bordered=YES;b.font=bodyFont;b.alignment=NSTextAlignmentCenter;[b addItemsWithTitles:values];[b selectItemAtIndex:idx];b.tag=tag;b.target=self;b.action=@selector(preferenceChanged:);
        [container addSubview:b];return b;
    };
    auto slider=^(NSString *key,int tag,CGFloat y,int min,int max,int val){
        field(key,y);
        CGFloat span=width-x-24;
        NSSlider *b=[NSSlider sliderWithValue:MIN(val,max) minValue:min maxValue:max target:self action:@selector(preferenceSlider:)];
        b.tag=tag;b.frame=NSMakeRect(x+2,y+1,span-104,28);b.continuous=YES;b.accessibilityLabel=L(key);[container addSubview:b];
        NSTextField *n=[[NSTextField alloc]initWithFrame:NSMakeRect(x+span-90,y,90,30)];
        n.cell=[[PreferenceNumberCell alloc]initTextCell:@""];n.bezeled=YES;n.editable=YES;n.selectable=YES;n.drawsBackground=YES;
        n.font=[NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];n.integerValue=val;n.tag=tag+100;
        n.toolTip=[NSString stringWithFormat:@"%d–%d pt",min,tag==71?maxPreviewWidth:maxCardHeight];
        b.toolTip=[NSString stringWithFormat:@"%d–%d pt",min,max];
        [(NSTextFieldCell*)n.cell setSendsActionOnEndEditing:YES];n.alignment=NSTextAlignmentCenter;n.target=self;n.action=@selector(preferenceNumber:);n.accessibilityLabel=L(key);[container addSubview:n];
    };
    if(settingsPage==0){
        NSMutableArray *choices=[NSMutableArray arrayWithObject:L(@"system")];
        for(NSString *code in locales)[choices addObject:catalog[code][@"native"]];
        NSString *choice=[prefs stringForKey:@"uiLanguage"];
        popup(@"language",choices,choice.length&&[locales containsObject:choice]?[locales indexOfObject:choice]+1:0,60,221);
        popup(@"theme",@[L(@"system"),L(@"dark"),L(@"light")],[prefs integerForKey:@"theme"],61,187);
        field(@"side",153);
        NSSegmentedControl *side=[NSSegmentedControl segmentedControlWithLabels:@[L(@"left"),L(@"right")] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(preferenceChanged:)];
        side.font=bodyFont;side.segmentStyle=NSSegmentStyleTexturedRounded;side.frame=NSMakeRect(x,153,controlWidth,29);side.tag=62;side.selectedSegment=[prefs boolForKey:@"dockRight"];[container addSubview:side];
        action(L(@"login"),3,121,YES,SMAppService.mainAppService.status==SMAppServiceStatusEnabled);
        BOOL limited=![prefs boolForKey:@"historyLimitDisabled"];
        NSMutableArray *limits=[@[@"50",@"100",@"200",@"500",@"1000",@"5000",@"10000"] mutableCopy];
        NSString *current=@(savedLimit()).stringValue;
        if(![limits containsObject:current])[limits addObject:current];
        [limits addObject:dual(@"自定义…",@"Custom…")];
        NSPopUpButton *limit=popup(@"limit",limits,[limits indexOfObject:current],69,89);
        limit.frame=NSMakeRect(x+24,89,controlWidth-24,30);limit.enabled=limited;
        limit.accessibilityLabel=L(@"limit");
        NSButton *enable=action(@"",70,89,YES,limited);
        enable.frame=NSMakeRect(x,89,22,30);enable.accessibilityLabel=L(@"limit");
        enable.toolTip=dual(@"取消勾选后，不再按条数清理历史",@"Uncheck to keep history without a count limit");
        centeredAction(L(@"clear"),64,51);
        centeredAction(L(@"quit"),30,13);
    }else if(settingsPage==1){
        popup(@"shortcut",@[@"⌥ V",@"⇧ ⌘ V",@"⌃ ⌥ V",@"⌥ ⌘ V"],[prefs integerForKey:@"key"],63,222);
        BOOL enabled=![prefs boolForKey:@"stickerShortcutOff"];
        NSString *title=dual(@"快捷贴图",@"Quick pin");
        NSButton *toggle=action(title,74,187,YES,enabled);
        toggle.frame=NSMakeRect(10,187,x-18,30);
        [toggle sizeToFit];
        toggle.frame=NSMakeRect(x-10-NSWidth(toggle.frame),187,NSWidth(toggle.frame),30);
        NSPopUpButton *choice=[[NSPopUpButton alloc]initWithFrame:NSMakeRect(x,187,controlWidth,30) pullsDown:NO];
        [choice addItemsWithTitles:stickerChoices()];[choice selectItemAtIndex:stickerChoice()];
        choice.tag=75;choice.font=bodyFont;choice.accessibilityLabel=title;
        choice.target=self;choice.action=@selector(preferenceChanged:);[container addSubview:choice];
        if(enabled && !stickerHot && !testing){
            choice.selectedItem.title=[choice.title stringByAppendingString:dual(@"（已占用）",@" (in use)")];
        }
        action(L(@"paste"),2,152,YES,[prefs boolForKey:@"paste"]);
        centeredAction(L(@"permission"),7,114);
        centeredAction(L(paused?@"resume":@"pause"),1,76);
        field(@"timed",38);
        CGFloat timeWidth=(controlWidth-12)/3;
        int k=0;for(int n:{5,15,60}){
            NSButton *b=action([NSString stringWithFormat:@"%d min",n],100+n,38,NO,NO);b.frame=NSMakeRect(x+(timeWidth+6)*k++,38,timeWidth,30);
        }
    }else if(settingsPage==2){
        slider(@"width",71,222,minPreviewWidth,widthSliderMax,previewWidth);
        slider(@"height",72,187,minCardHeight,heightSliderMax,cardLimit(NO));
        slider(@"imageHeight",73,152,minCardHeight,heightSliderMax,cardLimit(YES));
        action(L(@"plain"),65,119,YES,[prefs boolForKey:@"plainView"]);
        NSButton *glass=action(dual(@"毛玻璃背景",@"Frosted backgrounds"),76,89,YES,glassEnabled());
        glass.toolTip=dual(@"关闭后，预览和贴图的浅色背景使用纯白色。",@"Turn off to use solid white for light preview and sticker backgrounds.");
        centeredAction(L(@"full"),5,51);
        centeredAction(L(@"reset"),66,13);
    }else if(settingsPage==3){
        NSTextField *hint=label(L(@"ignoreHint"),13,YES);hint.frame=NSMakeRect(18,223,width-36,26);[container addSubview:hint];
        NSArray *saved=[prefs stringArrayForKey:@"ignoredApps"] ?: @[];
        NSMutableOrderedSet *ids=[NSMutableOrderedSet orderedSetWithArray:saved];
        for(NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications)
            if(app.activationPolicy==NSApplicationActivationPolicyRegular && app.bundleIdentifier.length)[ids addObject:app.bundleIdentifier];
        NSScrollView *sc=[[NSScrollView alloc]initWithFrame:NSMakeRect(18,16,width-36,202)];
        sc.borderType=NSBezelBorder;sc.hasVerticalScroller=YES;
        NSView *doc=[[NSView alloc]initWithFrame:NSMakeRect(0,0,width-60,MAX(200,ids.count*27+12))];int i=0;
        for(NSString *key in ids){
            NSURL *url=[NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:key];
            NSString *name=url?[[NSFileManager.defaultManager displayNameAtPath:url.path] stringByDeletingPathExtension]:key;
            NSButton *b=[NSButton checkboxWithTitle:name target:self action:@selector(ignoredChanged:)];
            b.identifier=key;b.toolTip=key;b.state=[saved containsObject:key];b.frame=NSMakeRect(12,NSHeight(doc.frame)-29-27*i++,width-78,25);
            [doc addSubview:b];
        }
        sc.documentView=doc;[container addSubview:sc];[doc scrollPoint:NSMakePoint(0,NSHeight(doc.frame))];
    }else if(settingsPage==4){
        NSArray *labels=@[L(@"history"),L(@"image"),L(@"updates")];
        NSArray *paths=@[@"Application Support/ClipCove",@"Caches/app.clipcove.mac/Images",@"Caches/app.clipcove.mac/Updates"];
        for(int i=0;i<3;i++){
            CGFloat y=210-80*i;
            CGFloat rightWidth=MIN(width*.5,MAX(120,ceil([L(@"finder") sizeWithAttributes:@{NSFontAttributeName:bodyFont}].width)+28));
            NSImageView *folder=[[NSImageView alloc]initWithFrame:NSMakeRect(20,y+6,18,18)];
            folder.image=icon(@"folder");folder.contentTintColor=NSColor.secondaryLabelColor;[container addSubview:folder];
            NSTextField *l=label(labels[i],13,YES);l.frame=NSMakeRect(44,y+6,width-rightWidth-74,18);[container addSubview:l];
            NSTextField *path=label([@"~/Library/" stringByAppendingString:paths[i]],13,NO);path.textColor=NSColor.secondaryLabelColor;
            path.frame=NSMakeRect(20,y-24,width-40,18);path.lineBreakMode=NSLineBreakByTruncatingMiddle;path.toolTip=path.stringValue;[container addSubview:path];
            NSButton *b=action(L(@"finder"),80+i,y,NO,NO);b.frame=NSMakeRect(width-20-rightWidth,y,rightWidth,30);
            if(i<2){
                NSBox *line=[NSBox new];line.boxType=NSBoxSeparator;line.frame=NSMakeRect(20,y-38,width-40,1);[container addSubview:line];
            }
        }
    }else{
        NSImageView *logo=tile(NSMakeRect(width/2-30,189,60,60));logo.image=NSApp.applicationIconImage;[container addSubview:logo];
        NSTextField *version=label([@"ClipCove  " stringByAppendingString:localVersion()],18,YES);
        version.alignment=NSTextAlignmentCenter;version.frame=NSMakeRect(15,158,width-30,27);[container addSubview:version];
        NSButton *automatic=action(L(@"autoUpdate"),40,115,YES,updater.automatic);
        [automatic sizeToFit];
        CGFloat aw=MIN(width-24,NSWidth(automatic.frame)+6);
        automatic.frame=NSMakeRect(round((width-aw)/2),115,aw,30);
        NSButton *check=action(updater.phase ?: L(@"check"),41,72,NO,NO);
        check.frame=NSMakeRect(width/2-130,72,260,30);check.enabled=!updater.installing;
        action(@"GitHub · Releases",67,34,NO,NO).frame=NSMakeRect(width/2-130,34,142,30);
        action(dual(@"功能导览",@"Take a tour"),68,34,NO,NO).frame=NSMakeRect(width/2+20,34,110,30);
    }
}
-(void)ignoredChanged:(NSButton*)sender{
    NSMenuItem *it=[NSMenuItem new];it.representedObject=sender.identifier;[self toggleIgnoredApp:it];
}
-(void)preferenceNumber:(NSTextField*)number{
    NSSlider *slider=(NSSlider*)[settingsWindow.contentView viewWithTag:number.tag-100];
    int n=parseLimit(number.stringValue);
    if(n<slider.minValue||n>(slider.tag==71?maxPreviewWidth:maxCardHeight)){
        NSBeep();number.integerValue=slider.tag==71?previewWidth:cardLimit(slider.tag==73);return;
    }
    [self applyPreviewValue:n slider:slider];
}
-(void)preferenceSlider:(NSSlider*)sender{
    [self applyPreviewValue:(int)round(sender.doubleValue) slider:sender];
}
-(void)applyPreviewValue:(int)n slider:(NSSlider*)sender{
    sender.integerValue=MIN(n,sender.maxValue);
    [(NSTextField*)[settingsWindow.contentView viewWithTag:sender.tag+100] setIntegerValue:n];
    if(sender.tag==71){[prefs setInteger:n forKey:@"previewWidth"];[self applyPreviewWidth:n];}
    else [prefs setInteger:n forKey:sender.tag==72?@"maxText":@"maxImage"];
    [self refreshKeepingSelection:YES];
}
-(void)preferenceChanged:(NSControl*)sender{
    NSInteger tag=sender.tag;
    if(tag==74 || tag==75){
        BOOL enable=tag==75 || sender.integerValue;
        NSInteger choice=tag==75?[(NSPopUpButton*)sender indexOfSelectedItem]:stickerChoice();
        if(tag==75 && [prefs boolForKey:@"stickerShortcutOff"]){
            [prefs setInteger:choice forKey:@"stickerShortcut"];
        }else if(!enable && (!stickerHot || UnregisterEventHotKey(stickerHot)==noErr)){
            stickerHot=nullptr;[prefs setBool:YES forKey:@"stickerShortcutOff"];
        }else if(enable && [self bindStickerShortcut:choice]){
            [prefs setInteger:choice forKey:@"stickerShortcut"];[prefs removeObjectForKey:@"stickerShortcutOff"];
        }else{
            NSAlert *notice=[NSAlert new];notice.messageText=dual(@"快捷键不可用，请换一个组合。",@"Shortcut unavailable. Choose another combination.");
            [notice runModal];
        }
        [self drawPreferences];return;
    }
    if(tag==68){[self presentGuide:GuideMode::welcome automatic:NO];return;}
    if(tag>=80 && tag<=82){
        NSString *path=@[@"Application Support/ClipCove",@"Caches/app.clipcove.mac/Images",@"Caches/app.clipcove.mac/Updates"][tag-80];
        NSURL *url=[NSURL fileURLWithPath:[[NSHomeDirectory() stringByAppendingPathComponent:@"Library"] stringByAppendingPathComponent:path] isDirectory:YES];
        NSError *err=nil;
        if([NSFileManager.defaultManager createDirectoryAtURL:url withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:&err])[NSWorkspace.sharedWorkspace openURL:url];
        else [NSApp presentError:err];
        return;
    }
    if(tag==69 || tag==70){
        if(tag==70 && !sender.integerValue){
            history->set_limit(INT_MAX);
            [prefs setBool:YES forKey:@"historyLimitDisabled"];
        }else{
            int preset=tag==70?savedLimit():parseLimit([(NSPopUpButton*)sender titleOfSelectedItem]);
            modal=YES;[self editLimitWithPreset:preset];modal=NO;
        }
    }else if(tag==60){
        NSInteger i=[(NSPopUpButton*)sender indexOfSelectedItem];
        NSString *code=i?locales[i-1]:@"";
        [prefs setObject:code forKey:@"uiLanguage"];setLanguage(code);
        [self localizePanel];
    }else if(tag==62)[prefs setBool:[(NSSegmentedControl*)sender selectedSegment]==1 forKey:@"dockRight"];
    else if(tag==64)[self clear:sender];
    else if(tag==65)[prefs setBool:sender.integerValue forKey:@"plainView"];
    else if(tag==76)[prefs setBool:!sender.integerValue forKey:glassPreference];
    else if(tag==66){
        for(NSString *key in @[@"previewWidth",@"maxText",@"maxImage",@"plainView",glassPreference])[prefs removeObjectForKey:key];
        [self applyPreviewWidth:defaultPreviewWidth];
    }else if(tag==67){[NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:releasesPage]];return;}
    else{
        NSMenuItem *item=[NSMenuItem new];
        item.tag=tag==61?20+[(NSPopUpButton*)sender indexOfSelectedItem]:(tag==63?10+[(NSPopUpButton*)sender indexOfSelectedItem]:tag);
        if(tag==3)item.state=!sender.integerValue;
        modal=YES;[self setting:item];modal=NO;
    }
    if(tag==76 || tag==66)[NSNotificationCenter.defaultCenter postNotificationName:glassChanged object:nil];
    if(tag==62)[self placePanelOn:win.screen ?: NSScreen.mainScreen height:NSHeight(win.frame)];
    [self refreshKeepingSelection:YES];[self drawPreferences];
    if(tag==41){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
            if(self->settingsWindow.visible && self->settingsPage==5)[self drawPreferences];
        });
    }
}

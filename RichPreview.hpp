#pragma once
#import <Cocoa/Cocoa.h>

// Only render text attributes. Do not load web content, attachments or linked resources.
static NSAttributedString *decodeRTF(NSData *data){
    if(!data.length || data.length>4000000)return nil;
    @try {
        return [[NSAttributedString alloc] initWithRTF:data documentAttributes:nil];
    } @catch(NSException *) { return nil; }
}

static NSColor *inlineColor(NSString *value){
    if([value hasPrefix:@"#"]){
        NSString *hex=[value substringFromIndex:1];
        if(hex.length==3)hex=[NSString stringWithFormat:@"%C%C%C%C%C%C",
            [hex characterAtIndex:0],[hex characterAtIndex:0],[hex characterAtIndex:1],
            [hex characterAtIndex:1],[hex characterAtIndex:2],[hex characterAtIndex:2]];
        unsigned rgb=0;
        NSScanner *scanner=[NSScanner scannerWithString:hex];
        if(hex.length==6 && [scanner scanHexInt:&rgb] && scanner.isAtEnd)
            return [NSColor colorWithSRGBRed:(rgb>>16)/255.0 green:((rgb>>8)&255)/255.0 blue:(rgb&255)/255.0 alpha:1];
    }
    if([value hasPrefix:@"rgb("]){
        int r,g,b;
        if(sscanf(value.UTF8String,"rgb( %d , %d , %d )",&r,&g,&b)==3 &&
           r>=0 && r<=255 && g>=0 && g<=255 && b>=0 && b<=255)
            return [NSColor colorWithSRGBRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:1];
    }
    return @{@"red":NSColor.redColor,@"blue":NSColor.blueColor,@"green":NSColor.greenColor,
             @"purple":NSColor.purpleColor,@"orange":NSColor.orangeColor}[value.lowercaseString];
}

static void appendInline(NSXMLNode *node, NSDictionary *parent, NSMutableAttributedString *out, int depth){
    if(depth>48 || out.length>=65536)return;
    if(node.kind==NSXMLTextKind){
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:node.stringValue ?: @"" attributes:parent]];
        return;
    }
    if(node.kind!=NSXMLElementKind)return;
    NSXMLElement *el=(NSXMLElement *)node;
    NSString *tag=el.name.lowercaseString;
    if([@[@"head",@"script",@"style",@"object",@"iframe",@"svg",@"noscript"] containsObject:tag])return;
    if([tag isEqual:@"br"] || (out.length && [@[@"p",@"div",@"li",@"tr"] containsObject:tag]))
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
    NSMutableDictionary *attr=[parent mutableCopy];
    NSMutableDictionary *css=[NSMutableDictionary dictionary];
    NSCharacterSet *space=NSCharacterSet.whitespaceAndNewlineCharacterSet;
    for(NSString *rule in [[el attributeForName:@"style"].stringValue componentsSeparatedByString:@";"]){
        NSRange sep=[rule rangeOfString:@":"];
        if(sep.location==NSNotFound)continue;
        NSString *key=[[rule substringToIndex:sep.location] stringByTrimmingCharactersInSet:space];
        css[key.lowercaseString]=[[rule substringFromIndex:NSMaxRange(sep)] stringByTrimmingCharactersInSet:space];
    }
    NSFont *font=parent[NSFontAttributeName];
    NSFontManager *manager=NSFontManager.sharedFontManager;
    NSFontTraitMask traits=[manager traitsOfFont:font] & (NSBoldFontMask|NSItalicFontMask);
    NSString *family=css[@"font-family"] ?: [el attributeForName:@"face"].stringValue;
    for(NSString *name in [family componentsSeparatedByString:@","]){
        NSString *clean=[name stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" '\""]];
        NSFont *candidate=[NSFont fontWithName:clean size:font.pointSize] ?: [manager fontWithFamily:clean traits:0 weight:5 size:font.pointSize];
        if(candidate){font=candidate;break;}
    }
    NSString *size=css[@"font-size"];
    if([size hasSuffix:@"pt"]||[size hasSuffix:@"px"]){
        CGFloat points=size.doubleValue*([size hasSuffix:@"px"]?0.75:1);
        if(points>0 && points<1000)font=[manager convertFont:font toSize:points];
    }
    if([tag isEqual:@"strong"] || [tag isEqual:@"b"] || [css[@"font-weight"] isEqual:@"bold"] || [css[@"font-weight"] intValue]>=600)traits|=NSBoldFontMask;
    if([tag isEqual:@"i"] || [tag isEqual:@"em"] || [css[@"font-style"] isEqual:@"italic"])traits|=NSItalicFontMask;
    attr[NSFontAttributeName]=traits?[manager convertFont:font toHaveTrait:traits]:font;
    if([tag isEqual:@"u"] || [css[@"text-decoration"] containsString:@"underline"])attr[NSUnderlineStyleAttributeName]=@1;
    if([tag isEqual:@"s"] || [css[@"text-decoration"] containsString:@"line-through"])attr[NSStrikethroughStyleAttributeName]=@1;
    NSColor *color=inlineColor(css[@"color"] ?: [el attributeForName:@"color"].stringValue);
    if(color)attr[NSForegroundColorAttributeName]=color;
    for(NSXMLNode *child in el.children)appendInline(child,attr,out,depth+1);
}

static NSAttributedString *inlineHTML(NSData *data){
    if(!data.length || data.length>1000000)return nil;
    @try {
        NSString *html=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if(!html || [html localizedCaseInsensitiveContainsString:@"<!ENTITY"])return nil;
        NSXMLDocument *doc=[[NSXMLDocument alloc] initWithXMLString:html
            options:NSXMLDocumentTidyHTML|NSXMLNodeLoadExternalEntitiesNever error:nil];
        if(!doc.rootElement)return nil;
        NSMutableAttributedString *result=[NSMutableAttributedString new];
        appendInline(doc.rootElement,@{NSFontAttributeName:[NSFont systemFontOfSize:14]},result,0);
        return result;
    } @catch(NSException *) { return nil; }
}

// Apply a bounded set of attributes to the searchable plain-text excerpt.
static void styleExcerpt(NSMutableAttributedString *line, NSAttributedString *source, NSRange excerpt){
    if(!source.length || !line.length)return;
    NSString *flat=[[source.string componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
    NSRange region=excerpt;
    if(NSMaxRange(region)>flat.length || ![[flat substringWithRange:region] isEqual:line.string])
        region=[flat rangeOfString:line.string options:NSLiteralSearch];
    if(region.location==NSNotFound){
        // HTML may collapse whitespace. Map non-space runs back to the plain text.
        NSCharacterSet *spaces=NSCharacterSet.whitespaceAndNewlineCharacterSet;
        NSMutableAttributedString *aligned=[NSMutableAttributedString new];
        NSUInteger pos=0;
        for(NSUInteger i=0;i<line.length;){
            BOOL blank=[spaces characterIsMember:[line.string characterAtIndex:i]];
            NSUInteger end=i+1;
            while(end<line.length && [spaces characterIsMember:[line.string characterAtIndex:end]]==blank)end++;
            NSString *piece=[line.string substringWithRange:NSMakeRange(i,end-i)];
            if(blank)[aligned appendAttributedString:[[NSAttributedString alloc]initWithString:piece]];
            else{
                NSRange hit=[flat rangeOfString:piece options:NSLiteralSearch range:NSMakeRange(pos,flat.length-pos)];
                if(hit.location==NSNotFound)return;
                [aligned appendAttributedString:[source attributedSubstringFromRange:hit]];
                pos=NSMaxRange(hit);
            }
            i=end;
        }
        source=aligned;
        region=NSMakeRange(0,aligned.length);
    }
    if(region.length!=line.length)return;
    [source enumerateAttributesInRange:region options:0 usingBlock:^(NSDictionary *attrs,NSRange run,BOOL *stop){
        run.location-=region.location;
        NSFont *f=attrs[NSFontAttributeName];
        if(f){
            CGFloat size=MIN(18.0,MAX(11.0,f.pointSize));
            NSFont *preview=[NSFontManager.sharedFontManager convertFont:f toSize:size];
            if(preview)[line addAttribute:NSFontAttributeName value:preview range:run];
        }
        for(NSString *key in @[NSUnderlineStyleAttributeName,NSStrikethroughStyleAttributeName,NSObliquenessAttributeName]){
            if(attrs[key])[line addAttribute:key value:attrs[key] range:run];
        }
        NSColor *color=[attrs[NSForegroundColorAttributeName] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        if(color && color.alphaComponent>0.4){
            CGFloat y=0.213*color.redComponent+0.715*color.greenComponent+0.072*color.blueComponent;
            if(y>0.08 && y<0.93)[line addAttribute:NSForegroundColorAttributeName value:color range:run];
        }
    }];
}

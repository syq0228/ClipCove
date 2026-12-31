#pragma once
#import <WebKit/WebKit.h>

static NSString *detectText(NSString *text,BOOL rich){
    NSString *s=[[text substringToIndex:MIN(text.length,4096)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    auto has=^(NSString *pattern){return [s rangeOfString:pattern options:NSRegularExpressionSearch].location!=NSNotFound;};
    if(has(@"(?i)^(?:\x60\x60\x60|~~~)(?:latex|tex|math)\\s*\\n"))return @"LaTeX";
    if(has(@"^(?:\x60\x60\x60|~~~)"))return @"Markdown";
    // Prefer distinctive declarations over overlapping comment and markup syntax.
    if(has(@"(?m)^#!.*\\b(?:bash|zsh|sh)\\b"))return @"Bash";
    if(has(@"(?m)^\\s*(?:import (?:SwiftUI|UIKit|AppKit|Foundation)\\b|struct \\w+\\s*:\\s*View\\b)"))return @"Swift";
    if(has(@"(?m)^package \\w+\\s*$|\\bfmt\\.Print|\\bfunc main\\(\\)\\s*\\{"))return @"Go";
    if(has(@"\\busing System[.;]|\\bConsole\\.Write|\\bpublic static void Main\\("))return @"C#";
    if(has(@"(?m)^\\s*(?:async )?def \\w+\\s*\\([^\\n]*\\)\\s*(?:->[^:]+)?:"))return @"Python";
    if(has(@"(?m)^\\s*(?:const|let|var)\\s+\\w+\\s*=\\s*\x60"))return @"JavaScript";
    if(has(@"(?m)^[\\w-]+:\\s*\\n[ \\t]+-\\s+\\S"))return @"YAML";
    if(has(@"^\\w{2,}_\\d+$") || has(@"\\$\\d+(?:\\.\\d+)?[^$]+\\$\\d+"))return rich?@"富文本":@"文本";
    if(![s hasPrefix:@"\x60\x60\x60"] && ![s hasPrefix:@"~~~"] &&
       (has(@"\\\\(?:documentclass|usepackage|title|author|date|maketitle|today|begin|part|chapter|section|subsection|subsubsection|paragraph|subparagraph|item|caption|includegraphics|textsuperscript|textsubscript|textsc|sout|uline|fbox|citep|citet|autoref|verb|frametitle|newcommand|renewcommand|providecommand|label|bibitem|footnote|textbf|textit|emph|texttt|textsf|textsc|textrm|textcolor|colorbox|href|url|path|cite|ref|eqref|LaTeX|TeX)\\b") ||
        has(@"\\\\[\\[(].+\\\\[\\])]") ||
        has(@"^\\\\(?:[A-Za-z]+)(?:\\{|\\s|\\^|_|$)") ||
        has(@"^[a-zA-Z0-9(){} +*/=.-]+[_^](?:\\{[^}]+\\}|[0-9a-zA-Z])(?:\\s*[+=-].*)?$")))return @"LaTeX";
    if(has(@"(?i)^(https?://|mailto:|www\\.)\\S+$"))return @"链接";
    if(has(@"^([\\w.+-]+)@[\\w.-]+\\.[A-Za-z]{2,}$"))return @"邮箱";
    if(has(@"^(?:\\$\\$[\\s\\S]+\\$\\$|\\$[^$]+\\$|\\\\\\[[\\s\\S]+\\\\\\]|\\\\\\([\\s\\S]+\\\\\\))$") ||
       has(@"^\\\\(?:begin\\{|displaystyle|left\\b|mathbf|mathrm|mathbb|text\\{|vec\\b|lim\\b)") ||
       (has(@"\\\\(?:d?frac|tfrac|sqrt|sum|int|prod|infty|alpha|beta|gamma|theta|pi|cdot|times|partial|nabla|leq|geq|pm|hat|bar|binom)\\b") && !has(@"[\\p{Han}]|^# |\\$|;\\s*$|^\\w+\\s+(?:is|the)\\b")) ||
       has(@"^[A-Za-z0-9]+\\s*=\\s*[A-Za-z0-9]+[\\^_]\\{?\\d+\\}?$"))return @"LaTeX";
    if(has(@"(?m)^ {0,3}(?:#{1,6}\\s|~~~|\\x60{3}|>\\s|[-*+]\\s+\\S|\\d+\\.\\s+\\S|\\|[^\\n]+\\|)") ||
       has(@"\\*\\*[^*\\n]+\\*\\*|\\[[^\\]]+\\]\\([^)]+\\)|\\x60[^\\x60\\n]+\\x60|\\$[^$\\n]+\\$"))return @"Markdown";
    if(([s hasPrefix:@"{"]||[s hasPrefix:@"["]) && text.length<=100000 && [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil])return @"JSON";
    static NSArray *rules=@[
        @[@"HTML",@"(?i)^<(?:!doctype|html|div|span|body|script|p|section|a|h[1-6]|table|style|ul|button)\\b"],
        @[@"XML",@"^<\\?xml|^<[\\w:-]+[^>]*>[\\s\\S]*</[\\w:-]+>$"],
        @[@"SQL",@"(?is)^(?:select\\s+.+\\s+from\\b|insert\\s+into\\b|update\\s+\\S+\\s+set\\b|delete\\s+from\\b|create\\s+(table|index)\\b|with\\s+\\w+\\s+as\\s*\\()"],
        @[@"Python",@"(?m)^\\s*(?:def\\s+\\w+\\s*\\(|async def |from [\\w.]+ import |import [\\w.]+(?: as \\w+)?\\s*$|class \\w+.*:\\s*$|print\\s*\\(|if __name__|for .+ in .+:)"],
        @[@"C++",@"#include\\s*<\\s*(?:iostream|vector|string|bits/)|\\bstd::|using namespace std|\\bcout\\s*<<"],
        @[@"C",@"#include\\s*[<\"]|\\b(?:printf|scanf)\\s*\\(|\\bint main\\s*\\("],
        @[@"Swift",@"\\bimport (?:SwiftUI|AppKit|UIKit|Foundation)\\b|\\b(?:struct \\w+ *: *View|func \\w+\\([^)]*\\) *(?:->|\\{))"],
        @[@"Go",@"(?m)^package \\w+\\s*$|\\bfmt\\.Print|\\w+\\s*:=\\s*\\w+"],
        @[@"Rust",@"\\bfn \\w+\\s*\\(|\\b(?:println|vec)!\\(|\\blet mut "],
        @[@"Java",@"\\bpublic (?:static |final )*(?:class|void|interface) |System\\.out\\.print|import java\\."],
        @[@"C#",@"using System[.;]|Console\\.Write|\\bnamespace \\w+\\s*\\{"],
        @[@"TypeScript",@"\\b(?:interface|type)\\s+\\w+\\s*[={]|:\\s*(?:string|boolean|number|unknown|void)\\b"],
        @[@"JavaScript",@"\\b(?:const|let|var)\\s+\\w+\\s*=|\\bfunction\\s*\\w*\\s*\\(|console\\.\\w+\\(|=>|\\bimport .+ from ['\"]"],
        @[@"PHP",@"<\\?php|\\$\\w+\\s*->"],
        @[@"Bash",@"(?m)^(?:#!.*(?:ba|z)?sh|\\$?\\s*(?:sudo|git|curl|npm|brew|pip3?|cd|ls|echo|export|chmod|docker|bash|python3?)\\s+\\S)"],
        @[@"CSS",@"[.#\\w-]+\\s*\\{\\s*[\\w-]+\\s*:\\s*[^}]+\\}"],
        @[@"YAML",@"(?m)^[\\w-]+:\\s*[^\\n]*\\n\\s*[\\w-]+:\\s"],
        @[@"Ruby",@"(?m)^\\s*(?:require ['\"]|puts |def \\w+\\s*$)"]
    ];
    for(NSArray *rule in rules)if(has(rule[1]))return rule[0];
    return rich?@"富文本":@"文本";
}
static NSString *syntaxName(NSString *name){
    if([name isEqual:@"C++"])return @"cpp";
    if([name isEqual:@"C#"])return @"csharp";
    if([name isEqual:@"HTML"])return @"xml";
    return name;
}

@interface TextRenderJob:NSObject
@property(nonatomic) NSUInteger generation;
@property(nonatomic,weak) NSTextField *label;
@property(nonatomic,weak) NSImageView *target;
@property(nonatomic,copy) NSArray *key;
@property(nonatomic,copy) void (^completion)(NSImage*);
@end
@implementation TextRenderJob
@end

// One offline renderer serves the visible cards. The panel itself contains
// native, noninteractive snapshots, so row selection and dragging stay native.
@interface TextRenderer:NSObject<WKNavigationDelegate>
@property(nonatomic,strong) WKWebView *web;
@property(nonatomic,strong) NSMutableArray<TextRenderJob*> *jobs;
@property(nonatomic,strong) NSCache *images;
@property(nonatomic) BOOL busy,ready;
@property(nonatomic) NSUInteger generation;
@end
@implementation TextRenderer
-(instancetype)init{
    if((self=[super init])){
        _jobs=[NSMutableArray array];_images=[NSCache new];_images.countLimit=48;_images.totalCostLimit=24000000;
        WKWebViewConfiguration *config=[WKWebViewConfiguration new];
        config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
        _web=[[WKWebView alloc]initWithFrame:NSMakeRect(0,0,1200,480) configuration:config];
        _web.navigationDelegate=self;
        _web.underPageBackgroundColor=NSColor.clearColor;
        if([_web respondsToSelector:NSSelectorFromString(@"_setDrawsBackground:")])[_web setValue:@NO forKey:@"drawsBackground"];
        NSURL *base=[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"Preview"];
        [_web loadFileURL:[base URLByAppendingPathComponent:@"index.html"] allowingReadAccessToURL:base];
    }
    return self;
}
-(void)webView:(WKWebView*)view didFinishNavigation:(WKNavigation*)navigation{self.ready=YES;[self pump];}
-(void)webViewWebContentProcessDidTerminate:(WKWebView*)view{self.ready=NO;[view reload];}
-(void)purge{
    self.generation++;
    [self.jobs removeAllObjects];[self.images removeAllObjects];
    [self.web evaluateJavaScript:@"document.querySelector('main')?.replaceChildren()" completionHandler:nil];
}
-(void)finish:(TextRenderJob*)job image:(NSImage*)img{
    if(img && job.target && job.generation==self.generation){
        [self.images setObject:img forKey:job.key cost:img.size.width*img.size.height*16];
        job.target.image=img;job.label.hidden=YES;
    }
    if(job.completion && job.generation==self.generation)job.completion(img);
    self.busy=NO;[self pump];
}
-(void)pump{
    if(!self.ready || self.busy)return;
    while(self.jobs.count && !self.jobs.firstObject.target && !self.jobs.firstObject.completion)[self.jobs removeObjectAtIndex:0];
    if(!self.jobs.count)return;
    TextRenderJob *job=self.jobs.firstObject;[self.jobs removeObjectAtIndex:0];self.busy=YES;
    NSArray *k=job.key;
    NSDictionary *args=@{@"src":k[0],@"kind":k[1],@"w":k[2],@"h":k[3],@"dark":k[4]};
    NSString *script=job.completion?
        @"if(!await render(src,kind,w,h,dark))return false;"
         "const r=document.createRange();r.selectNodeContents(document.querySelector('main'));"
         "const b=r.getBoundingClientRect();return [Math.ceil(b.right)+4,Math.ceil(b.bottom)+4]":
        @"return await render(src,kind,w,h,dark)";
    [self.web callAsyncJavaScript:script arguments:args inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id ok,NSError *err){
        NSRect rect=NSMakeRect(0,0,[k[2] doubleValue],[k[3] doubleValue]);
        if(job.completion){
            if(err || ![ok isKindOfClass:NSArray.class] || [ok count]!=2 || [ok[1] doubleValue]>NSHeight(rect)+4){
                [self finish:job image:nil];return;
            }
            rect.size.width=MIN(NSWidth(rect),MAX(64,[ok[0] doubleValue]));
            rect.size.height=MIN(NSHeight(rect),MAX(20,[ok[1] doubleValue]));
        }else if(err || ![ok boolValue] || !job.target){[self finish:job image:nil];return;}
        WKSnapshotConfiguration *cfg=[WKSnapshotConfiguration new];
        cfg.rect=rect;
        [self.web takeSnapshotWithConfiguration:cfg completionHandler:^(NSImage *img,NSError *error){
            [self finish:job image:img];
        }];
    }];
}
-(void)renderSticker:(NSString*)src kind:(NSString*)kind dark:(BOOL)dark completion:(void (^)(NSImage*))completion{
    TextRenderJob *job=[TextRenderJob new];job.generation=self.generation;
    job.key=@[src,syntaxName(kind),@620,@480,@(dark)];job.completion=completion;
    [self.jobs insertObject:job atIndex:0];[self pump];
}
-(void)render:(NSString*)src kind:(NSString*)kind label:(NSTextField*)label dark:(BOOL)dark{
    NSImageView *target=[[NSImageView alloc]initWithFrame:label.frame];
    target.imageScaling=NSImageScaleProportionallyUpOrDown;
    target.autoresizingMask=NSViewWidthSizable;
    [label.superview addSubview:target];
    NSArray *key=@[src,syntaxName(kind),@(floor(NSWidth(label.frame))),@(floor(NSHeight(label.frame))),@(dark)];
    if([src containsString:@"\\maketitle"] || [src containsString:@"\\today"])key=[key arrayByAddingObject:[NSCalendar.currentCalendar startOfDayForDate:NSDate.date]];
    NSImage *img=[self.images objectForKey:key];
    if(img){target.image=img;label.hidden=YES;return;}
    TextRenderJob *job=[TextRenderJob new];job.generation=self.generation;job.label=label;job.target=target;job.key=key;
    if(self.jobs.count>=64)return;
    [self.jobs addObject:job];[self pump];
}
@end

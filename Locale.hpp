#pragma once
#import <Cocoa/Cocoa.h>
static NSMutableDictionary *catalog;
static NSMutableArray<NSString*> *locales;
static NSString *language;
static void setLanguage(NSString *code){
    if(!catalog){
        catalog=[NSMutableDictionary dictionary];locales=[NSMutableArray array];
        NSString *data=[NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"Languages" withExtension:@"tsv"] encoding:NSUTF8StringEncoding error:nil];
        NSArray *keys=nil;
        for(NSString *line in [data componentsSeparatedByString:@"\n"]){
            NSArray *fields=[line componentsSeparatedByString:@"|"];
            if(!keys){keys=fields;continue;}
            if(keys.count!=fields.count)continue;
            catalog[fields[0]]=[NSDictionary dictionaryWithObjects:fields forKeys:keys];
            [locales addObject:fields[0]];
        }
    }
    if(!code.length){
        NSString *sys=NSLocale.preferredLanguages.firstObject;
        code=[sys componentsSeparatedByString:@"-"].firstObject;
        if([code isEqual:@"zh"])code=([sys containsString:@"Hant"]||[sys containsString:@"TW"]||[sys containsString:@"HK"]||[sys containsString:@"MO"])?@"zh-Hant":@"zh-Hans";
    }
    language=catalog[code]?code:@"en";
}
static NSString *L(NSString *key){return catalog[language][key] ?: catalog[@"en"][key] ?: key;}
static NSString *dual(NSString *cn,NSString *en){return [language hasPrefix:@"zh"]?cn:en;}
static NSString *localizedKind(NSString *kind){
    NSString *key=@{@"文本":@"text",@"富文本":@"rich",@"链接":@"link",@"邮箱":@"email",@"自动识别":@"automatic"}[kind];
    return key?L(key):kind;
}

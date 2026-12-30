#import <Cocoa/Cocoa.h>
#include "Store.hpp"
#include "TextPreview.hpp"
#include "Updates.hpp"
#include <cassert>
using namespace std::chrono;
template<typename F>double ms(F f){auto start=steady_clock::now(); f();return duration<double,std::milli>(steady_clock::now()-start).count();}
int main(){@autoreleasepool{
    SystemClock clock;
    for(int count:{1,3,100}){
        Store store(":memory:");HistoryService svc(store,clock,count);
        for(int i=0;i<count;i++){auto k=std::to_string(i);svc.add(k);svc.toggle_pin(k);}
        bool added=svc.add("new");bool present=false;
        for(auto &item:svc.entries())present|=item.content=="new";
        assert(added && present);
        printf("cap=%d added=%d present=%d size=%zu\n",count,added,present,svc.entries().size());
    }
    for(int len:{128,4096})for(int count:{100,1000,10000}){
        Store store(":memory:");HistoryService svc(store,clock,count);
        Query(store.db,"BEGIN").step();
        for(int i=0;i<count;i++){ClipboardEntry e;e.content=std::string(len,'x')+std::to_string(i);e.created_at=clock.now();store.add(e);}
        Query(store.db,"COMMIT").step();
        double write=0,search=0;
        for(int i=0;i<5;i++){
            write+=ms([&]{svc.add("new"+std::to_string(i));});
            search+=ms([&]{@autoreleasepool{assert(store.list(@"missing").empty());}});
        }
        printf("BENCH %d bytes=%d add=%.2fms search=%.2fms\n",count,len,write/5,search/5);
    }
    NSArray *cases=@[
      @[@"Python",@"def run():\n    print(1)"],@[@"JavaScript",@"const x = 5;"],@[@"TypeScript",@"interface A { name: string }"],@[@"Ruby",@"puts 'ok'"],@[@"PHP",@"<?php echo 1; ?>"],@[@"Rust",@"fn main() {}"],@[@"C",@"#include <stdio.h>"],@[@"C++",@"std::vector<int> nums;"],@[@"C#",@"using System;"],@[@"Java",@"public class Foo {}"],@[@"Swift",@"import SwiftUI\nstruct MyView: View {}"],@[@"Swift",@"func sum(a:Int) -> Int {return a}"],@[@"Go",@"package main\nfunc main() {}"],@[@"Bash",@"git status"],@[@"SQL",@"SELECT id FROM users;"],@[@"JSON",@"{\"a\":4}"],@[@"YAML",@"name: test\ncount: 42"],@[@"XML",@"<?xml version=\"1.0\"?>"],@[@"HTML",@"<div>Hello</div>"],@[@"CSS",@".box { color:red; }"],@[@"LaTeX",@"\\section{正文}"],@[@"Markdown",@"## 计划"],@[@"链接",@"https://example.org"],@[@"邮箱",@"demo@example.org"],@[@"文本",@"普通文本"],
      @[@"Python",@"# calculate\ndef run():\n    return 1"],@[@"Java",@"package com.example;\nimport java.util.List;"],@[@"Go",@"func hello() { fmt.Println(1) }"],@[@"JavaScript",@"const url = \x60/abc\x60;"],@[@"Bash",@"#!/bin/bash\n# check\ngit status"],@[@"C#",@"public class Test { public static void Main() { Console.WriteLine(1); }}"],@[@"文本",@"user_1"],@[@"文本",@"2026 年度工作总结"],@[@"文本",@"总价 $10，优惠 $2"],@[@"LaTeX",@"\\begin{align}x&=a\\end{align}"],@[@"LaTeX",@"$$x^2$$"],@[@"YAML",@"items:\n  - apple\n  - pear"],@[@"Markdown",@"# hello\n- item"],@[@"LaTeX",@"\\title{标题}\\maketitle"]];
    int i=0,ok=0;
    for(NSArray *c in cases){
        i++;NSString *actual=detectText(c[1],NO);if([actual isEqual:c[0]]){ok++;continue;}
        printf("MISMATCH #%d %s -> %s (%s)\n",i,[c[0] UTF8String],actual.UTF8String,[c[1] UTF8String]);
    }
    assert(ok==i);
    printf("detect %d / %d\n",ok,i);
    for(NSString *ver in @[@"1.1.7",@"1.10.0",@"1.1.6",@"1.1.6-rc",@"1.01.7",@"bad",@"2.0.0"]){
       printf("ver %s valid=%d newer=%d\n",ver.UTF8String,validVersion(ver),validVersion(ver)&&[@"1.1.6" compare:ver options:NSNumericSearch]==NSOrderedAscending);
    }
}}

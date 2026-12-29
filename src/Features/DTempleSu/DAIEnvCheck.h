//
//  DAIEnvCheck.h
//  DYxs — DTempleSu（TempleLab/DTempleSu 1.0.3，d550fe2，MIT）团购通行
//  环境准备入口。上游无此头文件（Tweak.m 里 extern 声明），合并时补齐并
//  带 FOUNDATION_EXPORT，避免 .xm/.mm 包含时 C++ 符号改名与 .m 定义对不上。
//

#import <Foundation/Foundation.h>

/// 团购通行开启时、主界面出现后调用：把 dyld 镜像表里非白名单条目的
/// imageFilePath 改写为系统库路径（不删条目、不改计数）。
FOUNDATION_EXPORT void DAIEnvPrepare(void);

#import <Foundation/Foundation.h>

// 小旺数码 · 监管开关专用 root helper
// 提权方式与 TrollStore 一致：persona override 把自身再拉起一次(uid 0)做文件操作。
// 只保留监管开关所需的最小能力，不碰描述文件 / MobileAsset / 下载目录。

typedef void (^XWLogBlock)(NSString *line);

@interface XWRootHelper : NSObject

+ (BOOL)isRootCapable;
+ (NSString *)probeText;
+ (NSString *)workDir;

// 开 / 关监管，ok 返回最终复查结果，log 输出逐步日志
+ (NSString *)enableSupervision:(BOOL *)ok log:(XWLogBlock)log;
+ (NSString *)disableSupervision:(BOOL *)ok log:(XWLogBlock)log;

// 当前是否监管：YES 已开 / NO 未开或读取失败后再确认
+ (BOOL)isSupervised;

// root helper 入口（main.m 传 --root-helper 进来调用）
+ (int)runRootHelperMain:(NSArray *)argv;

@end

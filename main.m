#import <UIKit/UIKit.h>
#import <string.h>
#import "XWAppDelegate.h"
#import "XWRootHelper.h"

int main(int argc, char * argv[]) {
    @autoreleasepool {
        // root helper 模式：本进程被 persona override 以 uid 0 重新拉起，
        // 只执行一次文件操作然后退出，不进入 UI。
        // 布局与 spawnRootArgs 一致：[0]自身路径 [1]--root-helper [2]操作名 [3...]参数
        for (int i = 1; i < argc; i++) {
            if (strcmp(argv[i], "--root-helper") == 0) {
                NSMutableArray *args = [NSMutableArray array];
                [args addObject:[NSString stringWithUTF8String:argv[0]]];
                [args addObject:@"--root-helper"];
                for (int j = i + 1; j < argc; j++) {
                    [args addObject:[NSString stringWithUTF8String:argv[j]]];
                }
                return [XWRootHelper runRootHelperMain:args];
            }
        }
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([XWAppDelegate class]));
    }
}

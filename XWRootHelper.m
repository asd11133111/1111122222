#import "XWRootHelper.h"
#import <UIKit/UIKit.h>
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>
#import <string.h>
#import <stdlib.h>
#import <errno.h>
#import <signal.h>
#import <sys/stat.h>
#import <sys/sysctl.h>
#import <stdio.h>

// TrollStore 提权：persona override 到 uid 0
#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1
extern int posix_spawnattr_set_persona_np(const posix_spawnattr_t * __restrict, uid_t, uint32_t);
extern int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t * __restrict, uid_t);
extern int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t * __restrict, gid_t);

#define kCPDir      @"/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles"
#define kCloudPlist @"/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles/CloudConfigurationDetails.plist"

static NSString *errnoName(int e) {
    switch (e) {
        case 0:   return @"OK";
        case 1:   return @"EPERM 操作不允许";
        case 2:   return @"ENOENT 路径不存在";
        case 13:  return @"EACCES 权限不足";
        case 30:  return @"EROFS 只读文件系统";
        default:  return [NSString stringWithFormat:@"errno %d", e];
    }
}

static int killProcessesNamed(const char *name) {
    int killed = 0;
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t len = 0;
    if (sysctl(mib, 4, NULL, &len, NULL, 0) != 0 || len == 0) return 0;
    struct kinfo_proc *procs = (struct kinfo_proc *)malloc(len);
    if (!procs) return 0;
    if (sysctl(mib, 4, procs, &len, NULL, 0) == 0) {
        int count = (int)(len / sizeof(struct kinfo_proc));
        for (int i = 0; i < count; i++) {
            if (strcmp(procs[i].kp_proc.p_comm, name) == 0) {
                if (kill(procs[i].kp_proc.p_pid, SIGKILL) == 0) killed++;
            }
        }
    }
    free(procs);
    return killed;
}

static BOOL ensureDir(const char *path, mode_t mode) {
    struct stat st;
    if (stat(path, &st) == 0) {
        if (S_ISDIR(st.st_mode)) return YES;
        return NO;
    }
    NSString *p = [NSString stringWithUTF8String:path];
    NSArray *comps = [p pathComponents];
    NSString *cur = @"";
    for (NSString *c in comps) {
        if ([c isEqualToString:@"/"]) { cur = @"/"; continue; }
        cur = [cur stringByAppendingPathComponent:c];
        if (![[NSFileManager defaultManager] fileExistsAtPath:cur]) {
            mkdir([cur fileSystemRepresentation], mode);
        }
    }
    return stat(path, &st) == 0 && S_ISDIR(st.st_mode);
}

@implementation XWRootHelper

#pragma mark - 提权通道

// 拉起自身（uid 0），返回 stdout；spawn 失败返回 nil
+ (NSString *)spawnRootArgs:(NSArray *)args exitCode:(int *)code error:(NSString **)error {
    NSString *exe = [[NSBundle mainBundle] executablePath];
    if (exe.length == 0) {
        if (error) *error = @"ERR:找不到自身可执行路径";
        return nil;
    }

    NSMutableArray *all = [NSMutableArray arrayWithObject:exe];
    [all addObject:@"--root-helper"];
    [all addObjectsFromArray:args];

    NSUInteger n = all.count;
    char **argv = (char **)calloc(n + 1, sizeof(char *));
    for (NSUInteger i = 0; i < n; i++) {
        argv[i] = strdup([[all objectAtIndex:i] UTF8String]);
    }
    argv[n] = NULL;

    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);

    posix_spawn_file_actions_t action;
    posix_spawn_file_actions_init(&action);
    int outPipe[2];
    if (pipe(outPipe) != 0) {
        posix_spawnattr_destroy(&attr);
        posix_spawn_file_actions_destroy(&action);
        for (NSUInteger i = 0; i < n; i++) free(argv[i]);
        free(argv);
        if (error) *error = @"ERR:pipe 创建失败";
        return nil;
    }
    posix_spawn_file_actions_adddup2(&action, outPipe[1], STDOUT_FILENO);
    posix_spawn_file_actions_adddup2(&action, outPipe[1], STDERR_FILENO);
    posix_spawn_file_actions_addclose(&action, outPipe[0]);

    pid_t pid = -1;
    int rc = posix_spawn(&pid, [exe fileSystemRepresentation], &action, &attr,
                         (char *const *)argv, NULL);
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&action);
    for (NSUInteger i = 0; i < n; i++) free(argv[i]);
    free(argv);

    if (rc != 0) {
        close(outPipe[0]);
        close(outPipe[1]);
        if (error) {
            *error = [NSString stringWithFormat:@"ERR:提权失败 %d(%@)。请用 TrollStore 安装本 App。",
                      rc, errnoName(rc)];
        }
        return nil;
    }

    close(outPipe[1]);
    NSMutableData *buf = [NSMutableData data];
    char tmp[4096];
    ssize_t got;
    while ((got = read(outPipe[0], tmp, sizeof(tmp))) > 0) {
        [buf appendBytes:tmp length:got];
    }
    close(outPipe[0]);

    int status = 0;
    waitpid(pid, &status, 0);
    if (code) *code = WIFEXITED(status) ? WEXITSTATUS(status) : -1;
    return [[NSString alloc] initWithData:buf encoding:NSUTF8StringEncoding] ?: @"";
}

+ (NSString *)op:(NSArray *)args {
    int code = -1;
    NSString *err = nil;
    NSString *out = [self spawnRootArgs:args exitCode:&code error:&err];
    if (!out) return err ?: @"ERR:未知";
    NSString *trim = [out stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (code == 0 && [trim hasPrefix:@"OK"]) return @"OK";
    return [NSString stringWithFormat:@"ERR:%d %@", code, trim];
}

+ (BOOL)isOK:(NSString *)r {
    return [r hasPrefix:@"OK"];
}

+ (NSString *)workDir {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *dir = paths.firstObject ?: NSTemporaryDirectory();
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

+ (BOOL)isRootCapable {
    static int cached = -1;
    if (cached >= 0) return cached == 1;
    int code = -1;
    NSString *err = nil;
    NSString *out = [self spawnRootArgs:@[@"whoami"] exitCode:&code error:&err];
    BOOL ok = (out != nil && [out containsString:@"uid=0"]);
    cached = ok ? 1 : 0;
    return ok;
}

+ (NSString *)probeText {
    int code = -1;
    NSString *err = nil;
    NSString *out = [self spawnRootArgs:@[@"whoami"] exitCode:&code error:&err];
    if (!out) return err ?: @"ERR:未知";
    return [out stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (NSString *)pull:(NSString *)src to:(NSString *)dst {
    [[NSFileManager defaultManager] removeItemAtPath:dst error:nil];
    return [self op:@[@"pull", src, dst]];
}

+ (NSString *)push:(NSString *)dst from:(NSString *)src {
    return [self op:@[@"write", src, dst]];
}

#pragma mark - 开关监管

+ (BOOL)isSupervised {
    NSString *tmp = [[self workDir] stringByAppendingPathComponent:@"ccd_read.plist"];
    [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
    [self pull:kCloudPlist to:tmp];
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:tmp];
    id v = [d objectForKey:@"IsSupervised"];
    if ([v isKindOfClass:[NSNumber class]]) return [v boolValue];
    if ([v isKindOfClass:[NSString class]]) return [(NSString *)v boolValue];
    return NO;
}

+ (NSString *)enableSupervision:(BOOL *)ok log:(XWLogBlock)log {
    NSMutableString *r = [NSMutableString string];

    NSString *mk = [self op:@[@"mkdir", kCPDir]];
    [r appendFormat:@"创建配置目录: %@\n", [self isOK:mk] ? @"OK" : mk];

    NSString *tmp = [[self workDir] stringByAppendingPathComponent:@"ccd_write.plist"];
    [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
    NSString *pull = [self pull:kCloudPlist to:tmp];
    [r appendFormat:@"读取原有配置: %@\n", [self isOK:pull] ? @"OK" : @"不存在（将新建）"];

    NSDictionary *old = [NSDictionary dictionaryWithContentsOfFile:tmp];
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:(old ?: @{})];
    [d setObject:@YES forKey:@"IsSupervised"];

    BOOL wrote = [d writeToFile:tmp atomically:YES];
    [r appendFormat:@"写入 IsSupervised=true: %@\n", wrote ? @"OK" : @"失败"];
    if (!wrote) {
        if (ok) *ok = NO;
        if (log) log([r copy]);
        return r;
    }

    NSString *push = [self push:kCloudPlist from:tmp];
    [r appendFormat:@"回写系统: %@\n", [self isOK:push] ? @"OK" : push];

    for (NSString *p in @[@"profiled", @"Preferences", @"cfprefsd"]) {
        NSString *k = [self op:@[@"kill", p]];
        [r appendFormat:@"刷新 %@: %@\n", p, [self isOK:k] ? @"OK" : k];
    }

    BOOL sup = [self isSupervised];
    [r appendFormat:@"复查: %@\n", sup ? @"已开启监管 ✔" : @"未生效（建议重启手机后再试）"];
    if (ok) *ok = sup;
    if (log) log([r copy]);
    return r;
}

+ (NSString *)disableSupervision:(BOOL *)ok log:(XWLogBlock)log {
    NSMutableString *r = [NSMutableString string];

    NSString *tmp = [[self workDir] stringByAppendingPathComponent:@"ccd_write.plist"];
    [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
    NSString *pull = [self pull:kCloudPlist to:tmp];
    [r appendFormat:@"读取原有配置: %@\n", [self isOK:pull] ? @"OK" : @"读取失败"];

    NSDictionary *old = [NSDictionary dictionaryWithContentsOfFile:tmp];
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:(old ?: @{})];
    [d setObject:@NO forKey:@"IsSupervised"];

    BOOL wrote = [d writeToFile:tmp atomically:YES];
    [r appendFormat:@"写入 IsSupervised=false: %@\n", wrote ? @"OK" : @"失败"];
    if (!wrote) {
        if (ok) *ok = NO;
        if (log) log([r copy]);
        return r;
    }

    NSString *push = [self push:kCloudPlist from:tmp];
    [r appendFormat:@"回写系统: %@\n", [self isOK:push] ? @"OK" : push];

    for (NSString *p in @[@"profiled", @"Preferences", @"cfprefsd"]) {
        NSString *k = [self op:@[@"kill", p]];
        [r appendFormat:@"刷新 %@: %@\n", p, [self isOK:k] ? @"OK" : k];
    }

    BOOL sup = [self isSupervised];
    [r appendFormat:@"复查: %@\n", sup ? @"仍显示监管（可再点一次或重启后复查）" : @"已解除监管 ✔"];
    if (ok) *ok = !sup;
    if (log) log([r copy]);
    return r;
}

#pragma mark - root helper 模式（uid 0 下执行）

+ (int)runRootHelperMain:(NSArray *)argv {
    if (argv.count < 3) return 2;
    NSString *op = [argv objectAtIndex:2];
    NSFileManager *fm = [NSFileManager defaultManager];

    if ([op isEqualToString:@"whoami"]) {
        printf("uid=%d gid=%d\n", getuid(), getgid());
        return 0;
    }

    if ([op isEqualToString:@"pull"] && argv.count >= 5) {
        NSString *src = [argv objectAtIndex:3];
        NSString *dst = [argv objectAtIndex:4];
        [fm removeItemAtPath:dst error:nil];
        if (![fm copyItemAtPath:src toPath:dst error:nil]) {
            printf("copy %s -> %s 失败(%s)\n", [src UTF8String], [dst UTF8String], strerror(errno));
            return 3;
        }
        chmod([dst fileSystemRepresentation], 0666);
        printf("OK\n");
        return 0;
    }

    if ([op isEqualToString:@"write"] && argv.count >= 5) {
        NSString *src = [argv objectAtIndex:3];
        NSString *dst = [argv objectAtIndex:4];
        NSData *data = [NSData dataWithContentsOfFile:src];
        if (!data) {
            printf("read %s 失败(%s)\n", [src UTF8String], strerror(errno));
            return 5;
        }
        if (![data writeToFile:dst atomically:YES]) {
            printf("write %s 失败(%s)\n", [dst UTF8String], strerror(errno));
            return 5;
        }
        chown([dst fileSystemRepresentation], 0, 0);
        chmod([dst fileSystemRepresentation], 0644);
        printf("OK\n");
        return 0;
    }

    if ([op isEqualToString:@"mkdir"] && argv.count >= 4) {
        NSString *p = [argv objectAtIndex:3];
        if (!ensureDir([p fileSystemRepresentation], 0755)) {
            printf("mkdir %s 失败(%s)\n", [p UTF8String], strerror(errno));
            return 4;
        }
        printf("OK\n");
        return 0;
    }

    if ([op isEqualToString:@"kill"] && argv.count >= 4) {
        NSString *name = [argv objectAtIndex:3];
        int killed = killProcessesNamed([name UTF8String]);
        printf("OK killed=%d\n", killed);
        return 0;
    }

    printf("未知操作 %s\n", [op UTF8String]);
    return 6;
}

@end

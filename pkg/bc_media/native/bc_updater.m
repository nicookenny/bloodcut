#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <CommonCrypto/CommonDigest.h>
#include <stdatomic.h>
#include <string.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>
#include "bc_updater.h"

static NSLock *g_upd_lock = nil;
static dispatch_once_t g_upd_once;
static dispatch_queue_t g_upd_q = nil;
static volatile int32_t g_upd_dirty = 0;

static BcUpdateSnapshot g_snap = { 0 };
static NSString *g_cur_ver = @"1.0.0";
static uint32_t g_cur_build = 1u;
static NSString *g_feed_url = @"";
static NSString *g_skipped_ver = @"";
static BOOL g_auto_check = YES;

static NSString *g_rem_ver = @"";
static NSString *g_rem_title = @"";
static NSString *g_rem_notes = @"";
static NSString *g_rem_sha256 = @"";
static NSString *g_rem_pub_at = @"";
static NSString *g_rem_dl_url = @"";
static NSString *g_err_msg = @"";

static void upd_mark_dirty(void) {
    __sync_lock_test_and_set(&g_upd_dirty, 1);
}

static NSString *upd_config_path(void) {
    const char *home = getenv("HOME");
    if (!home) home = "/tmp";
    return [NSString stringWithFormat:@"%s/.bloodcut/updater.json", home];
}

static NSString *upd_default_local_feed(void) {
    const char *home = getenv("HOME");
    if (!home) home = "/tmp";
    return [NSString stringWithFormat:@"file://%s/.bloodcut/releases/latest.json", home];
}

static void parse_semver(NSString *s, int *maj, int *min, int *pat) {
    *maj = 0; *min = 0; *pat = 0;
    if (!s || s.length == 0) return;
    NSString *clean = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([clean hasPrefix:@"v"] || [clean hasPrefix:@"V"]) clean = [clean substringFromIndex:1];
    NSArray<NSString *> *parts = [clean componentsSeparatedByString:@"."];
    if (parts.count >= 1) *maj = [parts[0] intValue];
    if (parts.count >= 2) *min = [parts[1] intValue];
    if (parts.count >= 3) *pat = [parts[2] intValue];
}

static int compare_versions(NSString *remVer, uint32_t remBuild, NSString *curVer, uint32_t curBuild) {
    int r1, r2, r3, c1, c2, c3;
    parse_semver(remVer, &r1, &r2, &r3);
    parse_semver(curVer, &c1, &c2, &c3);
    if (r1 != c1) return (r1 > c1) ? 1 : -1;
    if (r2 != c2) return (r2 > c2) ? 1 : -1;
    if (r3 != c3) return (r3 > c3) ? 1 : -1;
    if (remBuild != curBuild) return (remBuild > curBuild) ? 1 : -1;
    return 0;
}

static NSString *compute_file_sha256(NSString *path) {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!fh) return nil;
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    @autoreleasepool {
        while (YES) {
            NSData *chunk = [fh readDataOfLength:65536];
            if (!chunk || chunk.length == 0) break;
            CC_SHA256_Update(&ctx, chunk.bytes, (CC_LONG)chunk.length);
        }
    }
    [fh closeFile];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &ctx);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static void upd_load_config_locked(void) {
    // 1. Installed app version from Info.plist
    NSBundle *mb = [NSBundle mainBundle];
    NSString *sv = [mb objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *bv = [mb objectForInfoDictionaryKey:@"CFBundleVersion"];
    if (sv && sv.length > 0) g_cur_ver = [sv copy];
    if (bv && [bv intValue] > 0) g_cur_build = (uint32_t)[bv intValue];
    g_snap.current_build = g_cur_build;

    // 2. Default feed priority: env > updater.json > Info.plist BCUpdateFeedURL > local ~/.bloodcut/releases/latest.json
    NSString *plistFeed = [mb objectForInfoDictionaryKey:@"BCUpdateFeedURL"];
    NSString *defFeed = (plistFeed && plistFeed.length > 0) ? plistFeed : upd_default_local_feed();
    g_feed_url = [defFeed copy];
    g_auto_check = YES;
    g_skipped_ver = @"";

    NSData *raw = [NSData dataWithContentsOfFile:upd_config_path()];
    if (raw) {
        id obj = [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];
        if ([obj isKindOfClass:[NSDictionary class]]) {
            NSDictionary *d = (NSDictionary *)obj;
            NSString *fu = d[@"feed_url"];
            if ([fu isKindOfClass:[NSString class]] && fu.length > 0) g_feed_url = [fu copy];
            NSNumber *ac = d[@"auto_check"];
            if ([ac isKindOfClass:[NSNumber class]]) g_auto_check = [ac boolValue];
            NSString *sk = d[@"skipped_version"];
            if ([sk isKindOfClass:[NSString class]]) g_skipped_ver = [sk copy];
        }
    }

    const char *envUrl = getenv("BLOODCUT_UPDATE_URL");
    if (envUrl && envUrl[0] != '\0') {
        g_feed_url = [NSString stringWithUTF8String:envUrl];
    }
    g_snap.auto_check = g_auto_check ? 1u : 0u;
}

static void upd_ensure_init(void) {
    dispatch_once(&g_upd_once, ^{
        g_upd_lock = [[NSLock alloc] init];
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0);
        g_upd_q = dispatch_queue_create("com.bloodcut.updater", attr);
        [g_upd_lock lock];
        upd_load_config_locked();
        [g_upd_lock unlock];
    });
}

void bc_upd_init(void) {
    upd_ensure_init();
}

static uint32_t copy_nsstring_to_buf(NSString *s, uint8_t *out_buf, size_t out_len) {
    if (!out_buf || out_len == 0 || !s) return 0u;
    const char *utf8 = [s UTF8String];
    if (!utf8) return 0u;
    size_t n = strlen(utf8);
    if (n > out_len) n = out_len;
    memcpy(out_buf, utf8, n);
    return (uint32_t)n;
}

uint32_t bc_upd_current_version(uint8_t *out_buf, size_t out_len) {
    upd_ensure_init();
    [g_upd_lock lock];
    NSString *v = g_cur_ver;
    [g_upd_lock unlock];
    return copy_nsstring_to_buf(v, out_buf, out_len);
}

uint32_t bc_upd_get_feed_url(uint8_t *out_buf, size_t out_len) {
    upd_ensure_init();
    [g_upd_lock lock];
    NSString *u = g_feed_url;
    [g_upd_lock unlock];
    return copy_nsstring_to_buf(u, out_buf, out_len);
}

uint32_t bc_upd_get_skipped_version(uint8_t *out_buf, size_t out_len) {
    upd_ensure_init();
    [g_upd_lock lock];
    NSString *s = g_skipped_ver;
    [g_upd_lock unlock];
    return copy_nsstring_to_buf(s, out_buf, out_len);
}

void bc_upd_save_config(
    const uint8_t *feed_url, size_t feed_len,
    uint32_t auto_check,
    const uint8_t *skipped_ver, size_t skip_len
) {
    upd_ensure_init();
    @autoreleasepool {
        NSString *fu = (feed_url && feed_len > 0)
            ? [[NSString alloc] initWithBytes:feed_url length:feed_len encoding:NSUTF8StringEncoding]
            : nil;
        NSString *sk = (skipped_ver && skip_len > 0)
            ? [[NSString alloc] initWithBytes:skipped_ver length:skip_len encoding:NSUTF8StringEncoding]
            : @"";

        [g_upd_lock lock];
        if (fu && fu.length > 0) g_feed_url = [fu copy];
        g_auto_check = (auto_check != 0u);
        g_skipped_ver = [sk copy];
        g_snap.auto_check = g_auto_check ? 1u : 0u;
        NSDictionary *dict = @{
            @"feed_url": g_feed_url ?: @"",
            @"auto_check": @(g_auto_check),
            @"skipped_version": g_skipped_ver ?: @"",
        };
        [g_upd_lock unlock];

        NSString *cfgPath = upd_config_path();
        NSString *dir = [cfgPath stringByDeletingLastPathComponent];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSData *json = [NSJSONSerialization dataWithJSONObject:dict options:NSJSONWritingPrettyPrinted error:nil];
        if (json) [json writeToFile:cfgPath atomically:YES];
        upd_mark_dirty();
    }
}

static NSURL *resolve_url_string(NSString *raw) {
    NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return nil;
    if ([trimmed hasPrefix:@"~/"]) {
        const char *home = getenv("HOME");
        if (home) trimmed = [[NSString stringWithUTF8String:home] stringByAppendingString:[trimmed substringFromIndex:1]];
    }
    if ([trimmed hasPrefix:@"/"]) {
        return [NSURL fileURLWithPath:trimmed];
    }
    return [NSURL URLWithString:trimmed];
}

void bc_upd_check_async(const uint8_t *feed_url, size_t feed_len, uint32_t ignore_skipped) {
    upd_ensure_init();
    NSString *overrideFeed = (feed_url && feed_len > 0)
        ? [[NSString alloc] initWithBytes:feed_url length:feed_len encoding:NSUTF8StringEncoding]
        : nil;

    [g_upd_lock lock];
    if (g_snap.status == 4u || g_snap.status == 5u || g_snap.status == 6u) {
        [g_upd_lock unlock];
        return; // never interrupt an active download/install!
    }
    NSString *targetFeed = (overrideFeed && overrideFeed.length > 0) ? overrideFeed : g_feed_url;
    NSString *curVer = g_cur_ver;
    uint32_t curBuild = g_cur_build;
    NSString *skipped = g_skipped_ver;
    g_snap.status = 1u; // Checking
    g_err_msg = @"";
    [g_upd_lock unlock];
    upd_mark_dirty();

    dispatch_async(g_upd_q, ^{
        @autoreleasepool {
            NSURL *url = resolve_url_string(targetFeed);
            if (!url) {
                [g_upd_lock lock];
                g_snap.status = 8u;
                g_err_msg = @"La dirección del feed no es válida.";
                [g_upd_lock unlock];
                upd_mark_dirty();
                return;
            }

            __block NSData *data = nil;
            __block NSError *fetchErr = nil;
            if (url.isFileURL) {
                if (![[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
                    // Local feed not published yet -> treat quietly as UpToDate when auto-checking!
                    [g_upd_lock lock];
                    g_snap.status = ignore_skipped ? 8u : 3u;
                    g_err_msg = ignore_skipped ? @"Todavía no hay ninguna versión publicada en esa carpeta." : @"";
                    [g_upd_lock unlock];
                    upd_mark_dirty();
                    return;
                }
                data = [NSData dataWithContentsOfURL:url options:0 error:&fetchErr];
            } else {
                NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
                cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
                cfg.timeoutIntervalForRequest = 10.0;
                cfg.timeoutIntervalForResource = 15.0;
                NSURLSession *sess = [NSURLSession sessionWithConfiguration:cfg];
                dispatch_semaphore_t sem = dispatch_semaphore_create(0);
                NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
                [req setValue:@"BloodCut-Updater/1.0" forHTTPHeaderField:@"User-Agent"];
                __block NSInteger httpCode = 200;
                NSURLSessionDataTask *task = [sess dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
                    if ([resp isKindOfClass:[NSHTTPURLResponse class]]) {
                        httpCode = [(NSHTTPURLResponse *)resp statusCode];
                    }
                    data = d;
                    fetchErr = e;
                    dispatch_semaphore_signal(sem);
                }];
                [task resume];
                dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(16 * NSEC_PER_SEC)));
                [sess invalidateAndCancel];
                if (!fetchErr && (httpCode < 200 || httpCode >= 300)) {
                    [g_upd_lock lock];
                    g_snap.status = 8u;
                    g_err_msg = [NSString stringWithFormat:@"El servidor respondió HTTP %ld.", (long)httpCode];
                    [g_upd_lock unlock];
                    upd_mark_dirty();
                    return;
                }
            }

            if (fetchErr || !data || data.length == 0) {
                [g_upd_lock lock];
                g_snap.status = 8u;
                g_err_msg = @"No se pudo conectar al servidor de actualizaciones.";
                [g_upd_lock unlock];
                upd_mark_dirty();
                return;
            }

            id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if (![parsed isKindOfClass:[NSDictionary class]]) {
                [g_upd_lock lock];
                g_snap.status = 8u;
                g_err_msg = @"El manifiesto latest.json está dañado.";
                [g_upd_lock unlock];
                upd_mark_dirty();
                return;
            }
            NSDictionary *m = (NSDictionary *)parsed;
            NSString *ver = [m[@"version"] isKindOfClass:[NSString class]] ? m[@"version"] : @"";
            uint32_t build = [m[@"build"] isKindOfClass:[NSNumber class]] ? [m[@"build"] unsignedIntValue] : 1u;
            NSString *title = [m[@"title"] isKindOfClass:[NSString class]] ? m[@"title"] : @"";
            NSString *sha = [m[@"sha256"] isKindOfClass:[NSString class]] ? [m[@"sha256"] lowercaseString] : @"";
            NSString *pubAt = [m[@"published_at"] isKindOfClass:[NSString class]] ? m[@"published_at"] : @"";
            NSString *dlUrl = [m[@"download_url"] isKindOfClass:[NSString class]] ? m[@"download_url"] : @"";
            int64_t szBytes = [m[@"size_bytes"] isKindOfClass:[NSNumber class]] ? [m[@"size_bytes"] longLongValue] : 0LL;

            // Resolve relative download_url against manifest base URL (works for both LAN & file://!)
            if (dlUrl.length > 0 && ![dlUrl containsString:@"://"] && ![dlUrl hasPrefix:@"/"]) {
                NSURL *rel = [NSURL URLWithString:dlUrl relativeToURL:url];
                if (rel) dlUrl = [rel absoluteString];
            }

            NSMutableArray<NSString *> *noteLines = [NSMutableArray array];
            id notesObj = m[@"notes"];
            if ([notesObj isKindOfClass:[NSArray class]]) {
                for (id item in (NSArray *)notesObj) {
                    if ([item isKindOfClass:[NSString class]] && [(NSString *)item length] > 0) {
                        [noteLines addObject:(NSString *)item];
                    }
                }
            } else if ([notesObj isKindOfClass:[NSString class]]) {
                [noteLines addObject:(NSString *)notesObj];
            }
            NSString *joinedNotes = [noteLines componentsJoinedByString:@"\n"];

            if (ver.length == 0 || dlUrl.length == 0) {
                [g_upd_lock lock];
                g_snap.status = 8u;
                g_err_msg = @"Al manifiesto le falta versión o enlace de descarga.";
                [g_upd_lock unlock];
                upd_mark_dirty();
                return;
            }

            int cmp = compare_versions(ver, build, curVer, curBuild);
            BOOL isSkipped = (!ignore_skipped && skipped.length > 0 && [skipped isEqualToString:ver]);

            [g_upd_lock lock];
            g_rem_ver = [ver copy];
            g_rem_title = [title copy];
            g_rem_notes = [joinedNotes copy];
            g_rem_sha256 = [sha copy];
            g_rem_pub_at = [pubAt copy];
            g_rem_dl_url = [dlUrl copy];
            g_snap.remote_build = build;
            g_snap.size_bytes = szBytes;
            g_snap.progress = 0.0f;
            g_snap.bytes_done = 0;
            g_snap.bytes_total = szBytes;
            if (cmp > 0 && !isSkipped) {
                g_snap.status = 2u; // Available!
            } else {
                g_snap.status = 3u; // UpToDate
            }
            g_err_msg = @"";
            [g_upd_lock unlock];
            upd_mark_dirty();
        }
    });
}

@interface BcUpdDownloadDelegate : NSObject <NSURLSessionDownloadDelegate>
@property (nonatomic, copy) NSString *destZipPath;
@property (nonatomic, strong) dispatch_semaphore_t sem;
@property (nonatomic, strong) NSError *dlError;
@property (nonatomic, assign) BOOL finishedOk;
@end

@implementation BcUpdDownloadDelegate
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    (void)session; (void)downloadTask; (void)bytesWritten;
    [g_upd_lock lock];
    g_snap.bytes_done = totalBytesWritten;
    int64_t tot = (totalBytesExpectedToWrite > 0) ? totalBytesExpectedToWrite : g_snap.size_bytes;
    g_snap.bytes_total = tot;
    g_snap.progress = (tot > 0) ? fminf(1.0f, fmaxf(0.0f, (float)((double)totalBytesWritten / (double)tot))) : 0.0f;
    [g_upd_lock unlock];
    upd_mark_dirty();
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    (void)session;
    NSHTTPURLResponse *http = [downloadTask.response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)downloadTask.response : nil;
    if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
        self.dlError = [NSError errorWithDomain:@"BloodCutUpdater" code:http.statusCode userInfo:nil];
        return;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:self.destZipPath error:nil];
    NSError *mvErr = nil;
    if ([fm moveItemAtURL:location toURL:[NSURL fileURLWithPath:self.destZipPath] error:&mvErr]) {
        self.finishedOk = YES;
    } else {
        self.dlError = mvErr;
    }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session; (void)task;
    if (error) self.dlError = error;
    dispatch_semaphore_signal(self.sem);
}
@end

void bc_upd_download_and_install_async(void) {
    upd_ensure_init();
    [g_upd_lock lock];
    if (g_snap.status == 4u || g_snap.status == 5u || g_snap.status == 6u || g_rem_dl_url.length == 0) {
        [g_upd_lock unlock];
        return;
    }
    NSString *dlUrlStr = [g_rem_dl_url copy];
    NSString *expectedSha = [g_rem_sha256 copy];
    int64_t expectedBytes = g_snap.size_bytes;
    g_snap.status = 4u; // Downloading
    g_snap.progress = 0.0f;
    g_snap.bytes_done = 0;
    g_snap.bytes_total = expectedBytes;
    g_err_msg = @"";
    [g_upd_lock unlock];
    upd_mark_dirty();

    dispatch_async(g_upd_q, ^{
        @autoreleasepool {
            NSURL *url = resolve_url_string(dlUrlStr);
            if (!url) {
                [g_upd_lock lock]; g_snap.status = 8u; g_err_msg = @"Enlace de descarga inválido."; [g_upd_lock unlock];
                upd_mark_dirty(); return;
            }

            pid_t myPid = getpid();
            NSString *stageDir = [NSString stringWithFormat:@"/tmp/bloodcut-update-%d", (int)myPid];
            NSString *zipPath = [stageDir stringByAppendingPathComponent:@"update.zip"];
            NSString *extractDir = [stageDir stringByAppendingPathComponent:@"extracted"];
            NSFileManager *fm = [NSFileManager defaultManager];
            [fm removeItemAtPath:stageDir error:nil];
            [fm createDirectoryAtPath:extractDir withIntermediateDirectories:YES attributes:nil error:nil];

            // 1. Download (or local chunked copy with live progress!)
            BOOL dlOk = NO;
            if (url.isFileURL) {
                NSString *srcPath = url.path;
                NSDictionary *attrs = [fm attributesOfItemAtPath:srcPath error:nil];
                int64_t totalSz = [attrs[NSFileSize] longLongValue];
                NSFileHandle *inH = [NSFileHandle fileHandleForReadingAtPath:srcPath];
                [fm createFileAtPath:zipPath contents:nil attributes:nil];
                NSFileHandle *outH = [NSFileHandle fileHandleForWritingAtPath:zipPath];
                if (inH && outH && totalSz > 0) {
                    int64_t copied = 0;
                    while (YES) {
                        NSData *chunk = [inH readDataOfLength:262144];
                        if (!chunk || chunk.length == 0) break;
                        [outH writeData:chunk];
                        copied += (int64_t)chunk.length;
                        [g_upd_lock lock];
                        g_snap.bytes_done = copied;
                        g_snap.bytes_total = totalSz;
                        g_snap.progress = fminf(1.0f, (float)((double)copied / (double)totalSz));
                        [g_upd_lock unlock];
                        upd_mark_dirty();
                    }
                    [inH closeFile];
                    [outH closeFile];
                    dlOk = (copied == totalSz);
                }
            } else {
                BcUpdDownloadDelegate *del = [[BcUpdDownloadDelegate alloc] init];
                del.destZipPath = zipPath;
                del.sem = dispatch_semaphore_create(0);
                NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
                cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
                cfg.timeoutIntervalForResource = 300.0;
                NSURLSession *sess = [NSURLSession sessionWithConfiguration:cfg delegate:del delegateQueue:nil];
                NSURLSessionDownloadTask *task = [sess downloadTaskWithURL:url];
                [task resume];
                dispatch_semaphore_wait(del.sem, DISPATCH_TIME_FOREVER);
                [sess finishTasksAndInvalidate];
                dlOk = del.finishedOk && (del.dlError == nil);
            }

            if (!dlOk || ![fm fileExistsAtPath:zipPath]) {
                [fm removeItemAtPath:stageDir error:nil];
                [g_upd_lock lock];
                g_snap.status = 8u;
                g_err_msg = @"No se pudo descargar el paquete de actualización.";
                [g_upd_lock unlock];
                upd_mark_dirty();
                return;
            }

            // 2. Cryptographic SHA-256 verification
            [g_upd_lock lock];
            g_snap.status = 5u; // Verifying
            g_snap.progress = 1.0f;
            [g_upd_lock unlock];
            upd_mark_dirty();

            if (expectedSha.length == 64) {
                NSString *actualSha = compute_file_sha256(zipPath);
                if (!actualSha || ![actualSha isEqualToString:expectedSha]) {
                    [fm removeItemAtPath:stageDir error:nil];
                    [g_upd_lock lock];
                    g_snap.status = 8u;
                    g_err_msg = @"La verificación SHA-256 no coincide. Instalación cancelada.";
                    [g_upd_lock unlock];
                    upd_mark_dirty();
                    return;
                }
            }

            // 3. Extract via macOS native `ditto -x -k` (preserves codesign, symlinks & extended attrs!)
            [g_upd_lock lock];
            g_snap.status = 6u; // Installing
            [g_upd_lock unlock];
            upd_mark_dirty();

            NSTask *unzip = [[NSTask alloc] init];
            unzip.executableURL = [NSURL fileURLWithPath:@"/usr/bin/ditto"];
            unzip.arguments = @[@"-x", @"-k", zipPath, extractDir];
            unzip.standardOutput = [NSFileHandle fileHandleWithNullDevice];
            unzip.standardError = [NSFileHandle fileHandleWithNullDevice];
            NSError *uzErr = nil;
            if (![unzip launchAndReturnError:&uzErr]) {
                [fm removeItemAtPath:stageDir error:nil];
                [g_upd_lock lock]; g_snap.status = 8u; g_err_msg = @"No se pudo descomprimir la actualización."; [g_upd_lock unlock];
                upd_mark_dirty(); return;
            }
            [unzip waitUntilExit];

            NSString *newApp = [extractDir stringByAppendingPathComponent:@"BloodCut.app"];
            NSString *newBin = [newApp stringByAppendingPathComponent:@"Contents/MacOS/BloodCut"];
            if (unzip.terminationStatus != 0 || ![fm isExecutableFileAtPath:newBin]) {
                [fm removeItemAtPath:stageDir error:nil];
                [g_upd_lock lock]; g_snap.status = 8u; g_err_msg = @"El paquete descargado no contiene un BloodCut.app válido."; [g_upd_lock unlock];
                upd_mark_dirty(); return;
            }

            // 4. Target bundle path: running .app bundle, or /Applications/BloodCut.app fallback
            NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
            NSString *targetApp = [bundlePath hasSuffix:@".app"] ? bundlePath : @"/Applications/BloodCut.app";
            NSString *swapScript = [NSString stringWithFormat:@"/tmp/bloodcut-swap-%d.sh", (int)myPid];
            NSString *scriptBody = [NSString stringWithFormat:
                @"#!/bin/sh\n"
                @"PID=%d\n"
                @"TARGET=\"%@\"\n"
                @"NEWAPP=\"%@\"\n"
                @"STAGE=\"%@\"\n"
                @"BACKUP=\"${TARGET}.prev\"\n"
                @"i=0\n"
                @"while kill -0 \"$PID\" 2>/dev/null && [ $i -lt 80 ]; do\n"
                @"  sleep 0.1\n"
                @"  i=$((i + 1))\n"
                @"done\n"
                @"rm -rf \"$BACKUP\"\n"
                @"if [ -d \"$TARGET\" ]; then mv \"$TARGET\" \"$BACKUP\" || exit 1; fi\n"
                @"if mv \"$NEWAPP\" \"$TARGET\"; then\n"
                @"  xattr -dr com.apple.quarantine \"$TARGET\" 2>/dev/null || true\n"
                @"  rm -rf \"$BACKUP\" \"$STAGE\"\n"
                @"  open -n -a \"$TARGET\"\n"
                @"else\n"
                @"  if [ -d \"$BACKUP\" ]; then mv \"$BACKUP\" \"$TARGET\"; fi\n"
                @"  rm -rf \"$STAGE\"\n"
                @"  exit 1\n"
                @"fi\n"
                @"rm -f \"$0\"\n",
                (int)myPid, targetApp, newApp, stageDir
            ];

            if (![scriptBody writeToFile:swapScript atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
                [fm removeItemAtPath:stageDir error:nil];
                [g_upd_lock lock]; g_snap.status = 8u; g_err_msg = @"No se pudo preparar el instalador de reinicio."; [g_upd_lock unlock];
                upd_mark_dirty(); return;
            }
            chmod([swapScript UTF8String], 0755);

            // Launch detached helper process so it survives our clean exit!
            NSTask *helper = [[NSTask alloc] init];
            helper.executableURL = [NSURL fileURLWithPath:@"/bin/sh"];
            helper.arguments = @[@"-c", [NSString stringWithFormat:@"nohup \"%@\" >/dev/null 2>&1 &", swapScript]];
            helper.standardOutput = [NSFileHandle fileHandleWithNullDevice];
            helper.standardError = [NSFileHandle fileHandleWithNullDevice];
            NSError *hErr = nil;
            if (![helper launchAndReturnError:&hErr]) {
                [fm removeItemAtPath:stageDir error:nil];
                [g_upd_lock lock]; g_snap.status = 8u; g_err_msg = @"No se pudo iniciar el reinicio automático."; [g_upd_lock unlock];
                upd_mark_dirty(); return;
            }

            [g_upd_lock lock];
            g_snap.status = 7u; // ReadyToRelaunch
            [g_upd_lock unlock];
            upd_mark_dirty();

            // Give the UI 350ms to show "Reiniciando BloodCut" then exit cleanly so swapScript replaces & opens!
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(350 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                if (NSApp) {
                    [NSApp terminate:nil];
                } else {
                    exit(0);
                }
            });
        }
    });
}

uint32_t bc_upd_take_dirty(void) {
    return (uint32_t)__sync_lock_test_and_set(&g_upd_dirty, 0);
}

void bc_upd_get_snapshot(BcUpdateSnapshot *out_snap) {
    if (!out_snap) return;
    upd_ensure_init();
    [g_upd_lock lock];
    *out_snap = g_snap;
    [g_upd_lock unlock];
}

uint32_t bc_upd_get_field(uint32_t field, uint8_t *out_buf, size_t out_len) {
    upd_ensure_init();
    [g_upd_lock lock];
    NSString *val = @"";
    switch (field) {
        case 0u: val = g_rem_ver; break;
        case 1u: val = g_rem_title; break;
        case 2u: val = g_rem_notes; break;
        case 3u: val = g_rem_sha256; break;
        case 4u: val = g_rem_pub_at; break;
        case 5u: val = g_err_msg; break;
        case 6u: val = g_rem_dl_url; break;
        default: val = @""; break;
    }
    [g_upd_lock unlock];
    return copy_nsstring_to_buf(val, out_buf, out_len);
}

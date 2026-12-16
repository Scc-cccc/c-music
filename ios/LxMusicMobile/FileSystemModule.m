#import <React/RCTBridgeModule.h>
#import <CommonCrypto/CommonDigest.h>
#import <zlib.h>

@interface FileSystemModule : NSObject <RCTBridgeModule>
@end

@implementation FileSystemModule

RCT_EXPORT_MODULE(FileSystemModule);

+ (BOOL)requiresMainQueueSetup { return NO; }
- (dispatch_queue_t)methodQueue { return dispatch_queue_create("com.az.cmusic.filesystem", DISPATCH_QUEUE_SERIAL); }

static NSString *stripScheme(NSString *p) {
  if ([p hasPrefix:@"file://"]) return [[NSURL URLWithString:p] path] ?: [p substringFromIndex:7];
  return p;
}
static NSDictionary *fileType(NSString *path) {
  NSFileManager *fm = [NSFileManager defaultManager];
  BOOL isDir = NO;
  BOOL exists = [fm fileExistsAtPath:path isDirectory:&isDir];
  NSDictionary *attrs = exists ? [fm attributesOfItemAtPath:path error:nil] : nil;
  NSDate *mod = attrs[NSFileModificationDate];
  NSString *ext = path.pathExtension.lowercaseString;
  NSDictionary *mimes = @{@"mp3":@"audio/mpeg",@"flac":@"audio/flac",@"wav":@"audio/wav",@"m4a":@"audio/mp4",@"ogg":@"audio/ogg",@"json":@"application/json",@"txt":@"text/plain",@"jpg":@"image/jpeg",@"jpeg":@"image/jpeg",@"png":@"image/png",@"lrc":@"text/plain"};
  return @{
    @"name": path.lastPathComponent ?: @"",
    @"path": path ?: @"",
    @"isDirectory": @(isDir),
    @"isFile": @(exists && !isDir),
    @"lastModified": @(mod ? (long long)(mod.timeIntervalSince1970 * 1000) : 0),
    @"canRead": @([fm isReadableFileAtPath:path]),
    @"data": @"",
    @"mimeType": mimes[ext] ?: @"application/octet-stream",
    @"size": @(attrs ? [attrs[NSFileSize] longLongValue] : 0),
  };
}
static NSData *gzipData(NSData *in, BOOL compress) {
  z_stream s; memset(&s, 0, sizeof(s));
  int window = 15 + 16;
  if (compress ? deflateInit2(&s, Z_DEFAULT_COMPRESSION, Z_DEFLATED, window, 8, Z_DEFAULT_STRATEGY) != Z_OK
               : inflateInit2(&s, window) != Z_OK) return nil;
  NSMutableData *out = [NSMutableData dataWithLength:in.length + 1024];
  s.next_in = (Bytef *)in.bytes; s.avail_in = (uInt)in.length;
  int ret;
  do {
    if (s.total_out >= out.length) out.length = out.length * 2 + 1024;
    s.next_out = out.mutableBytes + s.total_out;
    s.avail_out = (uInt)(out.length - s.total_out);
    ret = compress ? deflate(&s, Z_FINISH) : inflate(&s, Z_NO_FLUSH);
  } while (ret == Z_OK || ret == Z_BUF_ERROR);
  compress ? deflateEnd(&s) : inflateEnd(&s);
  if (ret != Z_STREAM_END) return nil;
  out.length = s.total_out;
  return out;
}
static NSData *decode(NSString *data, NSString *enc) {
  if ([enc isEqualToString:@"base64"]) return [[NSData alloc] initWithBase64EncodedString:data options:0];
  return [data dataUsingEncoding:NSUTF8StringEncoding];
}
static NSString *encode(NSData *data, NSString *enc) {
  if ([enc isEqualToString:@"base64"]) return [data base64EncodedStringWithOptions:0];
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
}

// JS getConstants() is provided by RN from constantsToExport (synchronous).
- (NSDictionary *)constantsToExport {
  NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
  NSString *cache = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
  return @{@"CacheDir": cache ?: @"", @"DocumentDir": docs ?: @"",
           @"MainBundleDir": [NSBundle mainBundle].bundlePath ?: @"", @"SDCardDir": docs ?: @""};
}

RCT_EXPORT_METHOD(cp:(NSString *)src target:(NSString *)dst resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSError *e; NSFileManager *fm = [NSFileManager defaultManager];
  NSString *s = stripScheme(src), *d = stripScheme(dst);
  [fm createDirectoryAtPath:d.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
  if ([fm fileExistsAtPath:d]) [fm removeItemAtPath:d error:nil];
  if ([fm copyItemAtPath:s toPath:d error:&e]) resolve(nil);
  else reject(@"cp", e.localizedDescription, e);
}
RCT_EXPORT_METHOD(exists:(NSString *)path resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(@([[NSFileManager defaultManager] fileExistsAtPath:stripScheme(path)]));
}
RCT_EXPORT_METHOD(ls:(NSString *)path resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *p = stripScheme(path); NSError *e;
  NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:p error:&e];
  if (!names) { reject(@"ls", e.localizedDescription, e); return; }
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *n in names) [out addObject:fileType([p stringByAppendingPathComponent:n])];
  resolve(out);
}
RCT_EXPORT_METHOD(mkdir:(NSString *)path resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *p = stripScheme(path); NSError *e;
  if ([[NSFileManager defaultManager] createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:&e])
    resolve(fileType(p));
  else reject(@"mkdir", e.localizedDescription, e);
}
RCT_EXPORT_METHOD(mv:(NSString *)src target:(NSString *)dst resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSError *e; NSFileManager *fm = [NSFileManager defaultManager];
  NSString *s = stripScheme(src), *d = stripScheme(dst);
  [fm createDirectoryAtPath:d.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
  if ([fm fileExistsAtPath:d]) [fm removeItemAtPath:d error:nil];
  if ([fm moveItemAtPath:s toPath:d error:&e]) resolve(@YES);
  else reject(@"mv", e.localizedDescription, e);
}
RCT_EXPORT_METHOD(rename:(NSString *)src name:(NSString *)name resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *s = stripScheme(src);
  NSString *d = [s.stringByDeletingLastPathComponent stringByAppendingPathComponent:name];
  NSError *e;
  if ([[NSFileManager defaultManager] moveItemAtPath:s toPath:d error:&e]) resolve(@YES);
  else reject(@"rename", e.localizedDescription, e);
}
RCT_EXPORT_METHOD(readFile:(NSString *)path encoding:(NSString *)enc resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSData *d = [NSData dataWithContentsOfFile:stripScheme(path)];
  if (d) resolve(encode(d, enc ?: @"utf8"));
  else reject(@"readFile", @"file not found", nil);
}
RCT_EXPORT_METHOD(stat:(NSString *)path resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *p = stripScheme(path);
  if ([[NSFileManager defaultManager] fileExistsAtPath:p]) resolve(fileType(p));
  else reject(@"stat", @"file not found", nil);
}
RCT_EXPORT_METHOD(unlink:(NSString *)path resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSError *e;
  if ([[NSFileManager defaultManager] removeItemAtPath:stripScheme(path) error:&e]) resolve(@YES);
  else reject(@"unlink", e.localizedDescription, e);
}
RCT_EXPORT_METHOD(writeFile:(NSString *)path data:(NSString *)data encoding:(NSString *)enc resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *p = stripScheme(path);
  [[NSFileManager defaultManager] createDirectoryAtPath:p.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
  NSError *e;
  if ([decode(data, enc ?: @"utf8") writeToFile:p options:NSDataWritingAtomic error:&e]) resolve(nil);
  else reject(@"writeFile", e.localizedDescription, e);
}
RCT_EXPORT_METHOD(appendFile:(NSString *)path data:(NSString *)data encoding:(NSString *)enc resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *p = stripScheme(path);
  NSFileManager *fm = [NSFileManager defaultManager];
  if (![fm fileExistsAtPath:p]) { [self writeFile:path data:data encoding:enc resolve:resolve rejecter:reject]; return; }
  NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:p];
  if (!h) { reject(@"appendFile", @"cannot open", nil); return; }
  [h seekToEndOfFile]; [h writeData:decode(data, enc ?: @"utf8")]; [h closeFile];
  resolve(nil);
}
RCT_EXPORT_METHOD(gzipFile:(NSString *)src target:(NSString *)dst resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSData *in = [NSData dataWithContentsOfFile:stripScheme(src)];
  NSData *out = in ? gzipData(in, YES) : nil;
  if (out && [out writeToFile:stripScheme(dst) atomically:YES]) resolve(nil);
  else reject(@"gzipFile", @"gzip failed", nil);
}
RCT_EXPORT_METHOD(unGzipFile:(NSString *)src target:(NSString *)dst resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSData *in = [NSData dataWithContentsOfFile:stripScheme(src)];
  NSData *out = in ? gzipData(in, NO) : nil;
  if (out && [out writeToFile:stripScheme(dst) atomically:YES]) resolve(nil);
  else reject(@"unGzipFile", @"ungzip failed", nil);
}
RCT_EXPORT_METHOD(gzipString:(NSString *)data encoding:(NSString *)enc resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSData *out = gzipData(decode(data, enc ?: @"utf8"), YES);
  if (out) resolve([out base64EncodedStringWithOptions:0]);
  else reject(@"gzipString", @"gzip failed", nil);
}
RCT_EXPORT_METHOD(unGzipString:(NSString *)data encoding:(NSString *)enc resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSData *in = [[NSData alloc] initWithBase64EncodedString:data options:0];
  NSData *out = in ? gzipData(in, NO) : nil;
  if (out) resolve(encode(out, enc ?: @"utf8"));
  else reject(@"unGzipString", @"ungzip failed", nil);
}
RCT_EXPORT_METHOD(hash:(NSString *)path algorithm:(NSString *)algo resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSData *d = [NSData dataWithContentsOfFile:stripScheme(path)];
  if (!d) { reject(@"hash", @"file not found", nil); return; }
  unsigned char digest[CC_SHA512_DIGEST_LENGTH]; int len;
  NSString *a = algo.lowercaseString ?: @"md5";
  if ([a isEqualToString:@"sha1"]) { CC_SHA1(d.bytes, (CC_LONG)d.length, digest); len = CC_SHA1_DIGEST_LENGTH; }
  else if ([a isEqualToString:@"sha224"]) { CC_SHA224(d.bytes, (CC_LONG)d.length, digest); len = CC_SHA224_DIGEST_LENGTH; }
  else if ([a isEqualToString:@"sha256"]) { CC_SHA256(d.bytes, (CC_LONG)d.length, digest); len = CC_SHA256_DIGEST_LENGTH; }
  else if ([a isEqualToString:@"sha384"]) { CC_SHA384(d.bytes, (CC_LONG)d.length, digest); len = CC_SHA384_DIGEST_LENGTH; }
  else if ([a isEqualToString:@"sha512"]) { CC_SHA512(d.bytes, (CC_LONG)d.length, digest); len = CC_SHA512_DIGEST_LENGTH; }
  else { CC_MD5(d.bytes, (CC_LONG)d.length, digest); len = CC_MD5_DIGEST_LENGTH; }
  NSMutableString *hex = [NSMutableString string];
  for (int i = 0; i < len; i++) [hex appendFormat:@"%02x", digest[i]];
  resolve(hex);
}
RCT_EXPORT_METHOD(getAllExternalStoragePaths:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(@[]); }
RCT_EXPORT_METHOD(getExternalStoragePaths:(BOOL)removable resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(@[]); }
RCT_EXPORT_METHOD(getPersistedUriPermissions:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(@[]); }
RCT_EXPORT_METHOD(releasePersistableUriPermission:(NSString *)path resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(nil); }
RCT_EXPORT_METHOD(openDocumentTree:(BOOL)persist resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  reject(@"openDocumentTree", @"not supported on iOS", nil);
}
RCT_EXPORT_METHOD(openDocument:(NSDictionary *)options resolve:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  reject(@"openDocument", @"not supported on iOS", nil);
}
@end

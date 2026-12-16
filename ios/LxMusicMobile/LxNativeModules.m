// C Music: iOS implementations of LX Music's Android native modules
// (UtilsModule / CacheModule / CryptoModule / LyricModule / UserApiModule).
#import <React/RCTBridgeModule.h>
#import <React/RCTEventEmitter.h>
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <CommonCrypto/CommonCryptor.h>
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#import <ifaddrs.h>
#import <arpa/inet.h>
#import <net/if.h>

static UIViewController *lxTopVC(void) {
  UIWindow *win = nil;
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if ([scene isKindOfClass:UIWindowScene.class]) {
      for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow) win = w;
    }
  }
  if (!win) win = UIApplication.sharedApplication.windows.firstObject;
  UIViewController *vc = win.rootViewController;
  while (vc.presentedViewController) vc = vc.presentedViewController;
  return vc;
}

#pragma mark - UtilsModule

@interface UtilsModule : RCTEventEmitter <RCTBridgeModule>
@end

@implementation UtilsModule {
  BOOL _observing;
}
RCT_EXPORT_MODULE(UtilsModule);
+ (BOOL)requiresMainQueueSetup { return YES; }
- (dispatch_queue_t)methodQueue { return dispatch_get_main_queue(); }
- (NSArray<NSString *> *)supportedEvents { return @[@"screen-state", @"screen-size-changed"]; }

- (void)startObserving {
  _observing = YES;
  NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
  [nc addObserver:self selector:@selector(lxScreenOn) name:UIApplicationDidBecomeActiveNotification object:nil];
  [nc addObserver:self selector:@selector(lxScreenOff) name:UIApplicationWillResignActiveNotification object:nil];
  [nc addObserver:self selector:@selector(lxSizeChanged) name:UIDeviceOrientationDidChangeNotification object:nil];
}
- (void)stopObserving {
  _observing = NO;
  [NSNotificationCenter.defaultCenter removeObserver:self];
}
- (void)lxScreenOn { if (_observing) [self sendEventWithName:@"screen-state" body:@{@"state": @"ON"}]; }
- (void)lxScreenOff { if (_observing) [self sendEventWithName:@"screen-state" body:@{@"state": @"OFF"}]; }
- (void)lxSizeChanged {
  if (!_observing) return;
  CGSize s = UIScreen.mainScreen.bounds.size;
  CGFloat scale = UIScreen.mainScreen.scale;
  [self sendEventWithName:@"screen-size-changed" body:@{@"width": @(s.width * scale), @"height": @(s.height * scale)}];
}

RCT_EXPORT_METHOD(exitApp) { exit(0); }
RCT_EXPORT_METHOD(getSupportedAbis:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(@[@"arm64"]);
}
RCT_EXPORT_METHOD(installApk:(NSString *)filePath authority:(NSString *)authority
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(nil); // Android only
}
RCT_EXPORT_METHOD(screenkeepAwake) { UIApplication.sharedApplication.idleTimerDisabled = YES; }
RCT_EXPORT_METHOD(screenUnkeepAwake) { UIApplication.sharedApplication.idleTimerDisabled = NO; }

RCT_EXPORT_METHOD(getWIFIIPV4Address:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *ip = @"";
  struct ifaddrs *addrs = NULL;
  if (getifaddrs(&addrs) == 0) {
    for (struct ifaddrs *p = addrs; p; p = p->ifa_next) {
      if (!p->ifa_addr || p->ifa_addr->sa_family != AF_INET) continue;
      if (!(p->ifa_flags & IFF_UP) || (p->ifa_flags & IFF_LOOPBACK)) continue;
      if (strcmp(p->ifa_name, "en0") != 0) continue;
      char buf[INET_ADDRSTRLEN];
      inet_ntop(AF_INET, &((struct sockaddr_in *)p->ifa_addr)->sin_addr, buf, sizeof(buf));
      ip = [NSString stringWithUTF8String:buf];
      break;
    }
    freeifaddrs(addrs);
  }
  resolve(ip);
}
RCT_EXPORT_METHOD(getDeviceName:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(UIDevice.currentDevice.name ?: @"Unknown");
}
RCT_EXPORT_METHOD(isNotificationsEnabled:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  [UNUserNotificationCenter.currentNotificationCenter getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *s) {
    resolve(@(s.authorizationStatus == UNAuthorizationStatusAuthorized ||
              s.authorizationStatus == UNAuthorizationStatusProvisional));
  }];
}
RCT_EXPORT_METHOD(openNotificationPermissionActivity:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
  [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL ok) { resolve(@(ok)); }];
}
RCT_EXPORT_METHOD(shareText:(NSString *)shareTitle title:(NSString *)title text:(NSString *)text) {
  dispatch_async(dispatch_get_main_queue(), ^{
    UIActivityViewController *vc = [[UIActivityViewController alloc]
      initWithActivityItems:@[text ?: @""] applicationActivities:nil];
    UIViewController *top = lxTopVC();
    vc.popoverPresentationController.sourceView = top.view;
    [top presentViewController:vc animated:YES completion:nil];
  });
}
RCT_EXPORT_METHOD(getSystemLocales:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  // JS expects a locale string like "zh-CN" (substring(0,5) in tools.ts)
  NSString *lang = NSLocale.preferredLanguages.firstObject ?: @"en";
  resolve(lang);
}
RCT_EXPORT_METHOD(getWindowSize:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  CGSize s = UIScreen.mainScreen.bounds.size;
  CGFloat scale = UIScreen.mainScreen.scale;
  resolve(@{@"width": @(s.width * scale), @"height": @(s.height * scale)});
}
RCT_EXPORT_METHOD(listenWindowSizeChanged) { /* events wired in startObserving */ }
RCT_EXPORT_METHOD(isIgnoringBatteryOptimization:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(@YES);
}
RCT_EXPORT_METHOD(requestIgnoreBatteryOptimization:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(@NO);
}
@end

#pragma mark - CacheModule

@interface CacheModule : NSObject <RCTBridgeModule>
@end

@implementation CacheModule
RCT_EXPORT_MODULE(CacheModule);
+ (BOOL)requiresMainQueueSetup { return NO; }

static unsigned long long lxDirSize(NSString *path) {
  NSFileManager *fm = NSFileManager.defaultManager;
  unsigned long long total = 0;
  for (NSString *f in [fm enumeratorAtPath:path]) {
    NSDictionary *attrs = [fm attributesOfItemAtPath:[path stringByAppendingPathComponent:f] error:nil];
    if ([attrs[NSFileType] isEqual:NSFileTypeRegular]) total += [attrs[NSFileSize] unsignedLongLongValue];
  }
  return total;
}
RCT_EXPORT_METHOD(getAppCacheSize:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
  resolve(@(lxDirSize(caches)));
}
RCT_EXPORT_METHOD(clearAppCache:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSFileManager *fm = NSFileManager.defaultManager;
  NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
  for (NSString *f in [fm contentsOfDirectoryAtPath:caches error:nil]) {
    [fm removeItemAtPath:[caches stringByAppendingPathComponent:f] error:nil];
  }
  resolve(nil);
}
@end

#pragma mark - CryptoModule

static NSData *lxB64Decode(NSString *s) {
  if (!s) return nil;
  NSString *clean = [[s componentsSeparatedByCharactersInSet:
    [NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@""];
  return [[NSData alloc] initWithBase64EncodedString:clean options:0];
}
static NSString *lxB64Encode(NSData *d) {
  return [d base64EncodedStringWithOptions:0] ?: @"";
}

// AES: text/key/iv are base64 (see sync/utils.ts, cryptoTest.ts).
// Encrypt returns base64 ciphertext; decrypt returns the plain string.
static NSString *lxAES(NSString *text, NSString *key, NSString *iv, NSString *mode, BOOL encrypt) {
  NSData *keyData = lxB64Decode(key);
  NSData *input = lxB64Decode(text);
  if (!keyData || !input) return @"";
  BOOL isECB = ![mode containsString:@"CBC"];
  NSData *ivData = isECB ? nil : lxB64Decode(iv);
  CCOptions opts = isECB ? kCCOptionECBMode : 0;
  if (!isECB) opts |= kCCOptionPKCS7Padding; // CBC_128_PKCS7Padding; ECB mode is NoPadding
  size_t outLen = input.length + kCCBlockSizeAES128;
  NSMutableData *out = [NSMutableData dataWithLength:outLen];
  size_t moved = 0;
  CCCryptorStatus st = CCCrypt(encrypt ? kCCEncrypt : kCCDecrypt, kCCAlgorithmAES, opts,
    keyData.bytes, keyData.length, ivData.bytes,
    input.bytes, input.length, out.mutableBytes, outLen, &moved);
  if (st != kCCSuccess) return @"";
  out.length = moved;
  if (encrypt) return lxB64Encode(out);
  return [[NSString alloc] initWithData:out encoding:NSUTF8StringEncoding] ?: @"";
}

static SecKeyRef lxRSAKey(NSString *b64, BOOL isPrivate) {
  NSData *der = lxB64Decode(b64);
  if (!der) return NULL;
  // Strip PKCS#8 / SPKI wrapper to raw PKCS#1 for SecKeyCreateWithData
  const uint8_t *bytes = der.bytes;
  NSUInteger len = der.length;
  // Find the inner BIT STRING (public) or OCTET STRING (private) containing PKCS#1
  NSData *raw = der;
  if (len > 30) {
    // SPKI: SEQ{ SEQ{oid}, BITSTRING{0x00, PKCS1} } ; PKCS8: SEQ{int, SEQ{oid}, OCTET{PKCS1}}
    // Scan for the last occurrence of a SEQUENCE that parses as the key: use simple offset search
    for (NSUInteger i = 0; i + 4 < len; i++) {
      if (bytes[i] == 0x03 && !isPrivate) { // BIT STRING
        NSUInteger j = i + 1;
        NSUInteger l = bytes[j++];
        if (l & 0x80) { int n = l & 0x7f; l = 0; while (n--) l = (l << 8) | bytes[j++]; }
        if (j < len && bytes[j] == 0x00) { raw = [der subdataWithRange:NSMakeRange(j + 1, len - j - 1)]; break; }
      }
      if (bytes[i] == 0x04 && isPrivate && i > 10) { // OCTET STRING after alg id
        NSUInteger j = i + 1;
        NSUInteger l = bytes[j++];
        if (l & 0x80) { int n = l & 0x7f; l = 0; while (n--) l = (l << 8) | bytes[j++]; }
        if (j + l <= len && l > 100) { raw = [der subdataWithRange:NSMakeRange(j, l)]; break; }
      }
    }
  }
  NSDictionary *attrs = @{
    (id)kSecAttrKeyType: (id)kSecAttrKeyTypeRSA,
    (id)kSecAttrKeyClass: isPrivate ? (id)kSecAttrKeyClassPrivate : (id)kSecAttrKeyClassPublic,
  };
  return SecKeyCreateWithData((__bridge CFDataRef)raw, (__bridge CFDictionaryRef)attrs, NULL);
}

static NSString *lxRSA(NSString *text, NSString *key, NSString *padding, BOOL encrypt) {
  SecKeyRef k = lxRSAKey(key, !encrypt);
  if (!k) return @"";
  SecKeyAlgorithm alg = [padding containsString:@"OAEP"]
    ? (encrypt ? kSecKeyAlgorithmRSAEncryptionOAEPSHA1 : kSecKeyAlgorithmRSAEncryptionOAEPSHA1)
    : kSecKeyAlgorithmRSAEncryptionRaw;
  NSData *input = lxB64Decode(text);
  if (!input) { CFRelease(k); return @""; }
  CFErrorRef err = NULL;
  CFDataRef out = encrypt
    ? SecKeyCreateEncryptedData(k, alg, (__bridge CFDataRef)input, &err)
    : SecKeyCreateDecryptedData(k, alg, (__bridge CFDataRef)input, &err);
  CFRelease(k);
  if (!out) { if (err) CFRelease(err); return @""; }
  NSData *data = CFBridgingRelease(out);
  if (encrypt) return lxB64Encode(data);
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: lxB64Encode(data);
}

static NSData *lxWrapSPKI(NSData *pkcs1);
static NSData *lxWrapPKCS8(NSData *pkcs1);

@interface CryptoModule : NSObject <RCTBridgeModule>
@end

@implementation CryptoModule
RCT_EXPORT_MODULE(CryptoModule);
+ (BOOL)requiresMainQueueSetup { return NO; }

RCT_EXPORT_METHOD(generateRsaKey:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSDictionary *attrs = @{
    (id)kSecAttrKeyType: (id)kSecAttrKeyTypeRSA,
    (id)kSecAttrKeySizeInBits: @2048,
  };
  SecKeyRef priv = SecKeyCreateRandomKey((__bridge CFDictionaryRef)attrs, NULL);
  if (!priv) { resolve(@{@"publicKey": @"", @"privateKey": @""}); return; }
  SecKeyRef pub = SecKeyCopyPublicKey(priv);
  NSData *pubData = CFBridgingRelease(SecKeyCopyExternalRepresentation(pub, NULL));
  NSData *privData = CFBridgingRelease(SecKeyCopyExternalRepresentation(priv, NULL));
  // Wrap PKCS#1 into SPKI / PKCS#8 so JS PEM headers match Android output
  NSData *spki = lxWrapSPKI(pubData);
  NSData *pkcs8 = lxWrapPKCS8(privData);
  resolve(@{
    @"publicKey": [lxB64Encode(spki) stringByAppendingString:@"\n"],
    @"privateKey": [lxB64Encode(pkcs8) stringByAppendingString:@"\n"],
  });
  CFRelease(pub); CFRelease(priv);
}
static NSData *lxDERLen(NSUInteger len) {
  NSMutableData *d = [NSMutableData data];
  if (len < 128) { uint8_t b = len; [d appendBytes:&b length:1]; }
  else {
    uint8_t tmp[4]; int n = 0;
    while (len) { tmp[n++] = len & 0xff; len >>= 8; }
    uint8_t head = 0x80 | n; [d appendBytes:&head length:1];
    for (int i = n - 1; i >= 0; i--) [d appendBytes:&tmp[i] length:1];
  }
  return d;
}
static NSData *lxWrapSPKI(NSData *pkcs1) {
  // SEQ { SEQ { OID rsaEncryption, NULL }, BITSTRING { 0x00, pkcs1 } }
  static const uint8_t algId[] = {0x30,0x0d,0x06,0x09,0x2a,0x86,0x48,0x86,0xf7,0x0d,0x01,0x01,0x01,0x05,0x00};
  NSMutableData *bit = [NSMutableData dataWithBytes:"\x03" length:1];
  [bit appendData:lxDERLen(pkcs1.length + 1)];
  [bit appendBytes:"\x00" length:1];
  [bit appendData:pkcs1];
  NSMutableData *out = [NSMutableData dataWithBytes:"\x30" length:1];
  [out appendData:lxDERLen(sizeof(algId) + bit.length)];
  [out appendBytes:algId length:sizeof(algId)];
  [out appendData:bit];
  return out;
}
static NSData *lxWrapPKCS8(NSData *pkcs1) {
  // SEQ { INTEGER 0, SEQ { OID rsaEncryption, NULL }, OCTETSTRING { pkcs1 } }
  static const uint8_t head[] = {0x02,0x01,0x00,0x30,0x0d,0x06,0x09,0x2a,0x86,0x48,0x86,0xf7,0x0d,0x01,0x01,0x01,0x05,0x00};
  NSMutableData *oct = [NSMutableData dataWithBytes:"\x04" length:1];
  [oct appendData:lxDERLen(pkcs1.length)];
  [oct appendData:pkcs1];
  NSMutableData *out = [NSMutableData dataWithBytes:"\x30" length:1];
  [out appendData:lxDERLen(sizeof(head) + oct.length)];
  [out appendBytes:head length:sizeof(head)];
  [out appendData:oct];
  return out;
}

RCT_EXPORT_METHOD(rsaEncrypt:(NSString *)text key:(NSString *)key padding:(NSString *)padding
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(lxRSA(text, key, padding, YES));
}
RCT_EXPORT_METHOD(rsaDecrypt:(NSString *)text key:(NSString *)key padding:(NSString *)padding
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(lxRSA(text, key, padding, NO));
}
RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(rsaEncryptSync:(NSString *)text key:(NSString *)key padding:(NSString *)padding) {
  return lxRSA(text, key, padding, YES);
}
RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(rsaDecryptSync:(NSString *)text key:(NSString *)key padding:(NSString *)padding) {
  return lxRSA(text, key, padding, NO);
}
RCT_EXPORT_METHOD(aesEncrypt:(NSString *)text key:(NSString *)key iv:(NSString *)iv mode:(NSString *)mode
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(lxAES(text, key, iv, mode, YES));
}
RCT_EXPORT_METHOD(aesDecrypt:(NSString *)text key:(NSString *)key iv:(NSString *)iv mode:(NSString *)mode
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(lxAES(text, key, iv, mode, NO));
}
RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(aesEncryptSync:(NSString *)text key:(NSString *)key iv:(NSString *)iv mode:(NSString *)mode) {
  return lxAES(text, key, iv, mode, YES);
}
RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(aesDecryptSync:(NSString *)text key:(NSString *)key iv:(NSString *)iv mode:(NSString *)mode) {
  return lxAES(text, key, iv, mode, NO);
}
RCT_EXPORT_METHOD(sha1:(NSString *)text resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) {
  NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
  uint8_t digest[CC_SHA1_DIGEST_LENGTH];
  CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
  NSMutableString *hex = [NSMutableString string];
  for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
  resolve(hex);
}
@end

#pragma mark - LyricModule (desktop lyric: no iOS equivalent, no-op + emitter)

@interface LyricModule : RCTEventEmitter <RCTBridgeModule>
@end

@implementation LyricModule
RCT_EXPORT_MODULE(LyricModule);
+ (BOOL)requiresMainQueueSetup { return NO; }
- (NSArray<NSString *> *)supportedEvents { return @[@"set-position", @"lyric-line-play"]; }

#define LX_NOOP_PROMISE(name) \
  RCT_EXPORT_METHOD(name:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(nil); }
#define LX_NOOP_PROMISE_ARG(name, type) \
  RCT_EXPORT_METHOD(name:(type)arg resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(nil); }

LX_NOOP_PROMISE_ARG(setSendLyricTextEvent, BOOL)
LX_NOOP_PROMISE_ARG(showDesktopLyric, NSDictionary *)
LX_NOOP_PROMISE(hideDesktopLyric)
LX_NOOP_PROMISE_ARG(play, double)
LX_NOOP_PROMISE(pause)
RCT_EXPORT_METHOD(setLyric:(NSString *)lyric translation:(NSString *)t roma:(NSString *)r
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(nil); }
LX_NOOP_PROMISE_ARG(setPlaybackRate, double)
LX_NOOP_PROMISE_ARG(toggleTranslation, BOOL)
LX_NOOP_PROMISE_ARG(toggleRoma, BOOL)
LX_NOOP_PROMISE_ARG(toggleLock, BOOL)
RCT_EXPORT_METHOD(setColor:(NSString *)a b:(NSString *)b c:(NSString *)c
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(nil); }
LX_NOOP_PROMISE_ARG(setAlpha, double)
LX_NOOP_PROMISE_ARG(setTextSize, double)
LX_NOOP_PROMISE_ARG(setShowToggleAnima, BOOL)
LX_NOOP_PROMISE_ARG(setSingleLine, BOOL)
RCT_EXPORT_METHOD(setPosition:(double)x y:(double)y
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(nil); }
LX_NOOP_PROMISE_ARG(setMaxLineNum, double)
LX_NOOP_PROMISE_ARG(setWidth, double)
RCT_EXPORT_METHOD(setLyricTextPosition:(NSString *)x y:(NSString *)y
                  resolver:(RCTPromiseResolveBlock)resolve rejecter:(RCTPromiseRejectBlock)reject) { resolve(nil); }
LX_NOOP_PROMISE(checkOverlayPermission)
LX_NOOP_PROMISE(openOverlayPermissionActivity)
@end

#pragma mark - UserApiModule (custom source JS engine: stub, reports init failure)

@interface UserApiModule : RCTEventEmitter <RCTBridgeModule>
@end

@implementation UserApiModule {
  BOOL _observing;
}
RCT_EXPORT_MODULE(UserApiModule);
+ (BOOL)requiresMainQueueSetup { return NO; }
- (NSArray<NSString *> *)supportedEvents { return @[@"api-action"]; }
- (void)startObserving { _observing = YES; }
- (void)stopObserving { _observing = NO; }

RCT_EXPORT_METHOD(loadScript:(NSDictionary *)info) {
  // No JS engine port yet: report init failure so JS shows a clean error
  // instead of hanging. data must be a JSON string (JS JSON.parse's it).
  NSDictionary *data = @{
    @"status": @NO,
    @"errorMessage": @"iOS 暂不支持自定义音源脚本",
    @"info": info ?: @{},
  };
  NSData *json = [NSJSONSerialization dataWithJSONObject:data options:0 error:nil];
  NSString *jsonStr = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] ?: @"{}";
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_observing) {
      [self sendEventWithName:@"api-action" body:@{@"action": @"init", @"data": jsonStr}];
    }
  });
}
RCT_EXPORT_METHOD(sendAction:(NSString *)action data:(NSString *)data) { /* no-op */ }
RCT_EXPORT_METHOD(destroy) { /* no-op */ }
@end

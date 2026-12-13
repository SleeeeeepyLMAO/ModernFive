#import <Foundation/Foundation.h>

#define MF_PREFS_DOMAIN   @"com.sleeeeeepylmao.modernfive"
#define MF_PREFS_CHANGED  "com.sleeeeeepylmao.modernfive/prefs"
#define MF_PREFS_PATH     @"/var/mobile/Library/Preferences/com.sleeeeeepylmao.modernfive.plist"

// Reads a BOOL setting. Tries cfprefsd first, then the plist file directly
// (sandboxed apps often can't use cfprefsd for another app's domain).
static inline BOOL MFPrefBool(NSString *key, BOOL fallback) {
    CFStringRef domain = (__bridge CFStringRef)MF_PREFS_DOMAIN;
    CFPreferencesAppSynchronize(domain);
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key, domain);
    if (value) {
        BOOL result = fallback;
        if (CFGetTypeID(value) == CFBooleanGetTypeID()) {
            result = CFBooleanGetValue((CFBooleanRef)value);
        } else if (CFGetTypeID(value) == CFNumberGetTypeID()) {
            int i = 0;
            CFNumberGetValue((CFNumberRef)value, kCFNumberIntType, &i);
            result = (i != 0);
        }
        CFRelease(value);
        return result;
    }
    NSDictionary *file = [NSDictionary dictionaryWithContentsOfFile:MF_PREFS_PATH];
    id obj = file[key];
    if ([obj respondsToSelector:@selector(boolValue)]) return [obj boolValue];
    return fallback;
}

#import <Foundation/Foundation.h>

// Keeps the 5s connected to Wi-Fi (e.g. the iPhone 17 hotspot) while locked:
//  - holds a "don't idle-sleep" power assertion so the Wi-Fi chip isn't put to sleep
//  - sends a tiny DNS packet every 20s so the link always looks active
//  - if the connection drops (and Wi-Fi is still on), toggles Wi-Fi to rejoin
void MFKeepAliveConfigure(BOOL enabled, BOOL autoReconnect);

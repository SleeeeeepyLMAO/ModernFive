#import "FGTheme.h"

NSString *const FGThemeChangedNotification = @"FGThemeChangedNotification";

static UIColor *FGHex(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}

@implementation FGTheme

+ (BOOL)dark { return [[NSUserDefaults standardUserDefaults] boolForKey:@"darkMode"]; }
+ (void)setDark:(BOOL)dark {
    [[NSUserDefaults standardUserDefaults] setBool:dark forKey:@"darkMode"];
    [[NSNotificationCenter defaultCenter] postNotificationName:FGThemeChangedNotification object:nil];
}

+ (UIColor *)background         { return [self dark] ? FGHex(0x212121) : FGHex(0xFFFFFF); }
+ (UIColor *)text               { return [self dark] ? FGHex(0xECECEC) : FGHex(0x0D0D0D); }
+ (UIColor *)secondaryText      { return [self dark] ? FGHex(0x9B9B9B) : FGHex(0x8E8E93); }
+ (UIColor *)userBubble         { return [self dark] ? FGHex(0x303030) : FGHex(0xF2F2F2); }
+ (UIColor *)composerBackground { return [self dark] ? FGHex(0x303030) : FGHex(0xFFFFFF); }
+ (UIColor *)border             { return [self dark] ? FGHex(0x3F3F3F) : FGHex(0xE3E3E3); }
+ (UIColor *)codeBackground     { return [self dark] ? FGHex(0x2B2B2B) : FGHex(0xF3F3F3); }
+ (UIColor *)sidebarBackground  { return [self dark] ? FGHex(0x171717) : FGHex(0xF9F9F9); }
+ (UIColor *)accent             { return [self dark] ? FGHex(0xFFFFFF) : FGHex(0x0D0D0D); }
+ (UIColor *)accentContent      { return [self dark] ? FGHex(0x0D0D0D) : FGHex(0xFFFFFF); }
+ (UIColor *)errorText          { return FGHex(0xE5484D); }

typedef void (^FGDraw)(CGContextRef ctx, CGSize size);

static UIImage *FGIcon(CGSize size, FGDraw draw) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *c) { draw(c.CGContext, size); }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

+ (UIImage *)iconMenu {
    return FGIcon(CGSizeMake(22, 22), ^(CGContextRef ctx, CGSize s) {
        CGContextSetLineWidth(ctx, 2); CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextMoveToPoint(ctx, 3, 7);  CGContextAddLineToPoint(ctx, 19, 7);
        CGContextMoveToPoint(ctx, 3, 15); CGContextAddLineToPoint(ctx, 13, 15);
        CGContextStrokePath(ctx);
    });
}
+ (UIImage *)iconPlus {
    return FGIcon(CGSizeMake(20, 20), ^(CGContextRef ctx, CGSize s) {
        CGContextSetLineWidth(ctx, 2); CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextMoveToPoint(ctx, 10, 3); CGContextAddLineToPoint(ctx, 10, 17);
        CGContextMoveToPoint(ctx, 3, 10); CGContextAddLineToPoint(ctx, 17, 10);
        CGContextStrokePath(ctx);
    });
}
+ (UIImage *)iconArrowUp {
    return FGIcon(CGSizeMake(16, 16), ^(CGContextRef ctx, CGSize s) {
        CGContextSetLineWidth(ctx, 2.2); CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextMoveToPoint(ctx, 8, 14); CGContextAddLineToPoint(ctx, 8, 2.5);
        CGContextMoveToPoint(ctx, 3, 7.5); CGContextAddLineToPoint(ctx, 8, 2.5); CGContextAddLineToPoint(ctx, 13, 7.5);
        CGContextStrokePath(ctx);
    });
}
+ (UIImage *)iconStop {
    return FGIcon(CGSizeMake(12, 12), ^(CGContextRef ctx, CGSize s) {
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 1, 10, 10) cornerRadius:2];
        [p fill];
    });
}
+ (UIImage *)iconNewChat {
    return FGIcon(CGSizeMake(22, 22), ^(CGContextRef ctx, CGSize s) {
        CGContextSetLineWidth(ctx, 1.8); CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        UIBezierPath *box = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.5, 4.5, 15, 15) cornerRadius:4];
        box.lineWidth = 1.8; [box stroke];
        CGContextMoveToPoint(ctx, 9, 13); CGContextAddLineToPoint(ctx, 19.5, 2.5);
        CGContextStrokePath(ctx);
    });
}
+ (UIImage *)iconClose {
    return FGIcon(CGSizeMake(10, 10), ^(CGContextRef ctx, CGSize s) {
        CGContextSetLineWidth(ctx, 1.8); CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextMoveToPoint(ctx, 1.5, 1.5); CGContextAddLineToPoint(ctx, 8.5, 8.5);
        CGContextMoveToPoint(ctx, 8.5, 1.5); CGContextAddLineToPoint(ctx, 1.5, 8.5);
        CGContextStrokePath(ctx);
    });
}

// The 5sGPT mark: a rounded speech bubble with a 4-point sparkle (original design).
+ (UIImage *)logoOfSize:(CGFloat)size {
    return FGIcon(CGSizeMake(size, size), ^(CGContextRef ctx, CGSize s) {
        CGFloat u = s.width / 24.0;
        UIBezierPath *bubble = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2*u, 3*u, 20*u, 15*u) cornerRadius:6*u];
        [bubble moveToPoint:CGPointMake(7*u, 17*u)];
        [bubble addLineToPoint:CGPointMake(6*u, 22*u)];
        [bubble addLineToPoint:CGPointMake(11.5*u, 17.5*u)];
        bubble.lineWidth = 1.7*u; bubble.lineJoinStyle = kCGLineJoinRound;
        [bubble stroke];
        CGPoint c = CGPointMake(12*u, 10.5*u);
        UIBezierPath *spark = [UIBezierPath bezierPath];
        [spark moveToPoint:CGPointMake(c.x, c.y - 4.5*u)];
        [spark addQuadCurveToPoint:CGPointMake(c.x + 4.5*u, c.y) controlPoint:CGPointMake(c.x + 0.6*u, c.y - 0.6*u)];
        [spark addQuadCurveToPoint:CGPointMake(c.x, c.y + 4.5*u) controlPoint:CGPointMake(c.x + 0.6*u, c.y + 0.6*u)];
        [spark addQuadCurveToPoint:CGPointMake(c.x - 4.5*u, c.y) controlPoint:CGPointMake(c.x - 0.6*u, c.y + 0.6*u)];
        [spark addQuadCurveToPoint:CGPointMake(c.x, c.y - 4.5*u) controlPoint:CGPointMake(c.x - 0.6*u, c.y - 0.6*u)];
        [spark fill];
    });
}
@end

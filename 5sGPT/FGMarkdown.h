#import <UIKit/UIKit.h>

// Small Markdown renderer: headings, bold, italic, inline code, code blocks,
// bullet and numbered lists, quotes. Good enough for chat answers.
NSAttributedString *FGRenderMarkdown(NSString *markdown, UIColor *textColor, UIColor *codeBackground, CGFloat fontSize);

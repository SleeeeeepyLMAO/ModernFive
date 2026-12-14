#import "FGMarkdown.h"

static void FGApplyInline(NSMutableAttributedString *line, UIFont *base, UIColor *codeBg) {
    // `code`
    NSRegularExpression *code = [NSRegularExpression regularExpressionWithPattern:@"`([^`\\n]+)`" options:0 error:nil];
    UIFont *mono = [UIFont fontWithName:@"Menlo-Regular" size:base.pointSize - 1] ?: [UIFont systemFontOfSize:base.pointSize - 1];
    NSArray *matches = [code matchesInString:line.string options:0 range:NSMakeRange(0, line.length)];
    for (NSTextCheckingResult *m in [matches reverseObjectEnumerator]) {
        NSString *inner = [line.string substringWithRange:[m rangeAtIndex:1]];
        NSDictionary *attrs = [line attributesAtIndex:m.range.location effectiveRange:NULL];
        NSMutableDictionary *a = [attrs mutableCopy];
        a[NSFontAttributeName] = mono;
        a[NSBackgroundColorAttributeName] = codeBg;
        a[@"FGCode"] = @YES;
        [line replaceCharactersInRange:m.range withAttributedString:[[NSAttributedString alloc] initWithString:inner attributes:a]];
    }
    // **bold** and __bold__, then *italic* and _italic_ (outside code)
    NSArray *patterns = @[ @[@"\\*\\*(.+?)\\*\\*", @"b"], @[@"__(.+?)__", @"b"],
                           @[@"(?<![\\*\\w])\\*(?!\\s)(.+?)(?<!\\s)\\*(?![\\*\\w])", @"i"],
                           @[@"(?<![_\\w])_(?!\\s)(.+?)(?<!\\s)_(?![_\\w])", @"i"] ];
    for (NSArray *p in patterns) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:p[0] options:0 error:nil];
        NSArray *ms = [re matchesInString:line.string options:0 range:NSMakeRange(0, line.length)];
        for (NSTextCheckingResult *m in [ms reverseObjectEnumerator]) {
            if ([line attribute:@"FGCode" atIndex:m.range.location effectiveRange:NULL]) continue;
            NSMutableAttributedString *inner = [[line attributedSubstringFromRange:[m rangeAtIndex:1]] mutableCopy];
            [inner enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, inner.length) options:0 usingBlock:^(id value, NSRange r, BOOL *stop) {
                UIFont *f = value;
                if (!f || [inner attribute:@"FGCode" atIndex:r.location effectiveRange:NULL]) return;
                UIFontDescriptorSymbolicTraits t = f.fontDescriptor.symbolicTraits | ([p[1] isEqualToString:@"b"] ? UIFontDescriptorTraitBold : UIFontDescriptorTraitItalic);
                UIFontDescriptor *d = [f.fontDescriptor fontDescriptorWithSymbolicTraits:t];
                if (d) [inner addAttribute:NSFontAttributeName value:[UIFont fontWithDescriptor:d size:f.pointSize] range:r];
            }];
            [line replaceCharactersInRange:m.range withAttributedString:inner];
        }
    }
}

NSAttributedString *FGRenderMarkdown(NSString *markdown, UIColor *textColor, UIColor *codeBg, CGFloat fontSize) {
    NSMutableAttributedString *out = [NSMutableAttributedString new];
    UIFont *body = [UIFont systemFontOfSize:fontSize];
    UIFont *mono = [UIFont fontWithName:@"Menlo-Regular" size:fontSize - 2] ?: [UIFont systemFontOfSize:fontSize - 2];
    NSArray<NSString *> *lines = [markdown ?: @"" componentsSeparatedByString:@"\n"];
    BOOL inCode = NO;
    NSRegularExpression *numbered = [NSRegularExpression regularExpressionWithPattern:@"^(\\s*)(\\d+)[\\.\\)]\\s+(.*)$" options:0 error:nil];
    NSRegularExpression *bullet = [NSRegularExpression regularExpressionWithPattern:@"^(\\s*)[-\\*•+]\\s+(.*)$" options:0 error:nil];
    NSRegularExpression *heading = [NSRegularExpression regularExpressionWithPattern:@"^(#{1,6})\\s+(.*)$" options:0 error:nil];

    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *raw = lines[i];
        NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
        ps.lineSpacing = 2; ps.paragraphSpacing = 6;
        NSDictionary *baseAttrs = @{ NSFontAttributeName: body, NSForegroundColorAttributeName: textColor, NSParagraphStyleAttributeName: ps };

        if ([trimmed hasPrefix:@"```"]) { inCode = !inCode; continue; }
        if (inCode) {
            NSMutableParagraphStyle *cps = [NSMutableParagraphStyle new];
            cps.paragraphSpacing = 0; cps.firstLineHeadIndent = 6; cps.headIndent = 6;
            [out appendAttributedString:[[NSAttributedString alloc] initWithString:[raw stringByAppendingString:@"\n"] attributes:@{
                NSFontAttributeName: mono, NSForegroundColorAttributeName: textColor,
                NSBackgroundColorAttributeName: codeBg, NSParagraphStyleAttributeName: cps }]];
            continue;
        }
        if (trimmed.length == 0) { continue; }

        NSMutableAttributedString *line = nil;
        NSTextCheckingResult *m;
        if ((m = [heading firstMatchInString:raw options:0 range:NSMakeRange(0, raw.length)])) {
            NSUInteger level = [m rangeAtIndex:1].length;
            CGFloat size = level == 1 ? fontSize + 5 : level == 2 ? fontSize + 3 : fontSize + 1;
            ps.paragraphSpacingBefore = 6;
            line = [[NSMutableAttributedString alloc] initWithString:[raw substringWithRange:[m rangeAtIndex:2]] attributes:@{
                NSFontAttributeName: [UIFont boldSystemFontOfSize:size], NSForegroundColorAttributeName: textColor, NSParagraphStyleAttributeName: ps }];
        } else if ((m = [bullet firstMatchInString:raw options:0 range:NSMakeRange(0, raw.length)])) {
            CGFloat indent = 6 + 14 * MIN(3, [m rangeAtIndex:1].length / 2);
            ps.firstLineHeadIndent = indent; ps.headIndent = indent + 14; ps.paragraphSpacing = 3;
            ps.tabStops = @[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:indent + 14 options:@{}]];
            line = [[NSMutableAttributedString alloc] initWithString:[@"•\t" stringByAppendingString:[raw substringWithRange:[m rangeAtIndex:2]]] attributes:baseAttrs];
            [line addAttribute:NSParagraphStyleAttributeName value:ps range:NSMakeRange(0, line.length)];
        } else if ((m = [numbered firstMatchInString:raw options:0 range:NSMakeRange(0, raw.length)])) {
            CGFloat indent = 6 + 14 * MIN(3, [m rangeAtIndex:1].length / 2);
            ps.firstLineHeadIndent = indent; ps.headIndent = indent + 20; ps.paragraphSpacing = 3;
            ps.tabStops = @[[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:indent + 20 options:@{}]];
            NSString *s = [NSString stringWithFormat:@"%@.\t%@", [raw substringWithRange:[m rangeAtIndex:2]], [raw substringWithRange:[m rangeAtIndex:3]]];
            line = [[NSMutableAttributedString alloc] initWithString:s attributes:baseAttrs];
            [line addAttribute:NSParagraphStyleAttributeName value:ps range:NSMakeRange(0, line.length)];
        } else if ([trimmed hasPrefix:@">"]) {
            ps.firstLineHeadIndent = 12; ps.headIndent = 12;
            NSString *q = [[trimmed substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            line = [[NSMutableAttributedString alloc] initWithString:q attributes:@{
                NSFontAttributeName: [UIFont italicSystemFontOfSize:fontSize], NSForegroundColorAttributeName: [textColor colorWithAlphaComponent:0.75],
                NSParagraphStyleAttributeName: ps }];
        } else if ([trimmed isEqualToString:@"---"] || [trimmed isEqualToString:@"***"]) {
            line = [[NSMutableAttributedString alloc] initWithString:@"────────────" attributes:@{
                NSFontAttributeName: body, NSForegroundColorAttributeName: [textColor colorWithAlphaComponent:0.3], NSParagraphStyleAttributeName: ps }];
        } else {
            line = [[NSMutableAttributedString alloc] initWithString:raw attributes:baseAttrs];
        }
        FGApplyInline(line, body, codeBg);
        [line appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:baseAttrs]];
        [out appendAttributedString:line];
    }
    // drop the final newline
    while (out.length && [[out.string substringFromIndex:out.length - 1] isEqualToString:@"\n"])
        [out deleteCharactersInRange:NSMakeRange(out.length - 1, 1)];
    return out;
}

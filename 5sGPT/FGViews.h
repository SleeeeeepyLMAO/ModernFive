#import <UIKit/UIKit.h>
#import "FGModels.h"

@interface FGUserCell : UITableViewCell
- (void)showMessage:(FGMessage *)m;
@end

@interface FGAssistantCell : UITableViewCell
@property (nonatomic, readonly) UITextView *textView;
- (void)showMessage:(FGMessage *)m thinking:(BOOL)thinking;
@end

@class FGComposerView;
@protocol FGComposerDelegate <NSObject>
- (void)composerTappedPlus:(FGComposerView *)composer;
- (void)composerTappedSend:(FGComposerView *)composer;
- (void)composerTappedStop:(FGComposerView *)composer;
- (void)composerHeightChanged:(FGComposerView *)composer;
@end

@interface FGComposerView : UIView <UITextViewDelegate>
@property (nonatomic, weak) id<FGComposerDelegate> delegate;
@property (nonatomic, readonly) UITextView *textView;
@property (nonatomic, readonly) NSArray<UIImage *> *attachments;
@property (nonatomic) BOOL generating;
- (void)addAttachment:(UIImage *)image;
- (void)clear;
- (void)applyTheme;
@end

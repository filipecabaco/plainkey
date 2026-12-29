#import <UIKit/UIKit.h>

/// Whether the text field can be asked about yet. While a keyboard opens, iOS
/// sometimes isn't connected to it and throws, which Swift can't catch.
BOOL ProxyIsReady(id<UITextDocumentProxy> _Nonnull proxy);

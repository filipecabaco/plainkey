#import "ProxyCheck.h"

BOOL ProxyIsReady(id<UITextDocumentProxy> proxy) {
    @try {
        (void)proxy.keyboardType;
        (void)proxy.documentContextBeforeInput;
        return YES;
    } @catch (NSException *exception) {
        return NO;
    }
}

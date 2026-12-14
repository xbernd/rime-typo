#import "TryCatch.h"

BOOL RPBTryBlock(void (NS_NOESCAPE ^block)(void)) {
    @try {
        block();
        return YES;
    } @catch (NSException *e) {
        NSLog(@"[RimePanelBar] NSException caught: %@ - %@", e.name, e.reason);
        return NO;
    }
}

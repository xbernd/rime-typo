#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 在 ObjC 层捕获 NSException —— Swift 的 do/catch 抓不住 ObjC 异常，
/// 一旦 AppKit 抛出 NSInternalInconsistencyException 就是直接 crash 或静默失效。
/// 用法：BOOL ok = RPBTryBlock(^{ ... });
BOOL RPBTryBlock(void (NS_NOESCAPE ^block)(void));

NS_ASSUME_NONNULL_END

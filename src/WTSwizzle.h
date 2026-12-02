#ifndef WT_SWIZZLE_H
#define WT_SWIZZLE_H

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Safely swizzles an instance method on a target class.
 * Checks signatures and changes only the target class's implementations.
 *
 * @param cls The target Objective-C Class
 * @param origSEL The original method selector
 * @param newSEL The new method selector to exchange implementations with
 * @return YES if swizzle was successful, NO otherwise.
 */
BOOL WTSwizzleInstanceMethod(Class cls, SEL origSEL, SEL newSEL);

/** Checks whether a class has both selectors with matching method signatures. */
BOOL WTCanSwizzleInstanceMethod(Class cls, SEL origSEL, SEL newSEL);

/**
 * Safely swizzles a class method on a target class.
 *
 * @param cls The target Objective-C Class
 * @param origSEL The original class method selector
 * @param newSEL The new class method selector
 * @return YES if swizzle was successful, NO otherwise.
 */
BOOL WTSwizzleClassMethod(Class cls, SEL origSEL, SEL newSEL);

#ifdef __cplusplus
}
#endif

#endif /* WT_SWIZZLE_H */

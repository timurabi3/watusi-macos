#import "WTSwizzle.h"
#import "../include/Watusi.h"
#include <stdlib.h>
#include <string.h>

static BOOL WTSameType(char *original, char *replacement) {
    BOOL matches = original && replacement && strcmp(original, replacement) == 0;
    free(original);
    free(replacement);
    return matches;
}

static BOOL WTCompatibleMethods(Method original, Method replacement) {
    unsigned int argumentCount = method_getNumberOfArguments(original);
    if (argumentCount != method_getNumberOfArguments(replacement) ||
        !WTSameType(method_copyReturnType(original), method_copyReturnType(replacement))) {
        return NO;
    }

    for (unsigned int index = 0; index < argumentCount; index++) {
        if (!WTSameType(method_copyArgumentType(original, index),
                        method_copyArgumentType(replacement, index))) {
            return NO;
        }
    }
    return YES;
}

BOOL WTCanSwizzleInstanceMethod(Class cls, SEL origSEL, SEL newSEL) {
    if (!cls || !origSEL || !newSEL || origSEL == newSEL) {
        return NO;
    }

    Method original = class_getInstanceMethod(cls, origSEL);
    Method replacement = class_getInstanceMethod(cls, newSEL);
    return original && replacement && WTCompatibleMethods(original, replacement);
}

BOOL WTSwizzleInstanceMethod(Class cls, SEL origSEL, SEL newSEL) {
    if (!cls) {
        WTERROR("Cannot swizzle: Target class is nil");
        return NO;
    }

    Method origMethod = class_getInstanceMethod(cls, origSEL);
    if (!origMethod) {
        WTLOG("Notice: Selector -[%{public}s %{public}s] not found (may differ in this build). Skipping gracefully.",
              class_getName(cls), sel_getName(origSEL));
        return NO;
    }

    Method newMethod = class_getInstanceMethod(cls, newSEL);
    if (!newMethod) {
        WTERROR("Error: Replacement selector -[%{public}s %{public}s] not found.",
                class_getName(cls), sel_getName(newSEL));
        return NO;
    }

    if (origSEL == newSEL || !WTCompatibleMethods(origMethod, newMethod)) {
        WTERROR("Incompatible signatures for -[%{public}s %{public}s] and %{public}s.",
                class_getName(cls), sel_getName(origSEL), sel_getName(newSEL));
        return NO;
    }

    IMP original = method_getImplementation(origMethod);
    IMP replacement = method_getImplementation(newMethod);
    // Both selectors must be written on cls so category methods inherited
    // from NSObject and methods inherited by sibling classes keep their IMPs.
    class_replaceMethod(cls, newSEL, original, method_getTypeEncoding(newMethod));
    class_replaceMethod(cls, origSEL, replacement, method_getTypeEncoding(origMethod));

    WTLOG("Swizzled -[%{public}s %{public}s] <-> -[%{public}s %{public}s]",
          class_getName(cls), sel_getName(origSEL),
          class_getName(cls), sel_getName(newSEL));
    return YES;
}

BOOL WTSwizzleClassMethod(Class cls, SEL origSEL, SEL newSEL) {
    if (!cls) return NO;
    Class metaCls = object_getClass((id)cls);
    return WTSwizzleInstanceMethod(metaCls, origSEL, newSEL);
}

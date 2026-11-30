// DisplayShift — instant display arrangement for macOS.
// Copyright (C) 2026 Christos Bouronikos
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.

#import "DisplayRotationBridge.h"
#include <string.h>

// MonitorPanel is private. Resolve it at runtime and reject unavailable
// methods rather than linking the application to a private framework.
@interface NSObject (DisplayShiftRotation)
- (instancetype)initWithCGSDisplayID:(int)displayID;
- (BOOL)canChangeOrientation;
- (void)setOrientation:(int)degrees;
@end

BOOL DSRotationClassIsCompatible(Class displayClass) {
    if (!displayClass) return NO;
    NSMethodSignature *initializer = [displayClass instanceMethodSignatureForSelector:@selector(initWithCGSDisplayID:)];
    NSMethodSignature *capability = [displayClass instanceMethodSignatureForSelector:@selector(canChangeOrientation)];
    NSMethodSignature *setter = [displayClass instanceMethodSignatureForSelector:@selector(setOrientation:)];
    return initializer.numberOfArguments == 3 &&
        strcmp(initializer.methodReturnType, @encode(id)) == 0 &&
        strcmp([initializer getArgumentTypeAtIndex:2], @encode(int)) == 0 &&
        capability.numberOfArguments == 2 &&
        strcmp(capability.methodReturnType, @encode(BOOL)) == 0 &&
        setter.numberOfArguments == 3 &&
        strcmp(setter.methodReturnType, @encode(void)) == 0 &&
        strcmp([setter getArgumentTypeAtIndex:2], @encode(int)) == 0;
}

static id DSRotationDisplay(CGDirectDisplayID displayID) {
    if (!CGDisplayIsOnline(displayID) || CGDisplayIsBuiltin(displayID)) return nil;
    NSBundle *bundle = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/MonitorPanel.framework"];
    if (![bundle load]) return nil;
    Class displayClass = NSClassFromString(@"MPDisplay");
    if (!DSRotationClassIsCompatible(displayClass)) return nil;
    return [[displayClass alloc] initWithCGSDisplayID:(int)displayID];
}

BOOL DSCanRotateDisplay(CGDirectDisplayID displayID) {
    @try {
        id display = DSRotationDisplay(displayID);
        return display && [display canChangeOrientation];
    } @catch (NSException *exception) {
        return NO;
    }
}

BOOL DSRotateDisplay(CGDirectDisplayID displayID, int degrees) {
    if (degrees != 0 && degrees != 90 && degrees != 180 && degrees != 270) return NO;
    @try {
        id display = DSRotationDisplay(displayID);
        if (!display || ![display canChangeOrientation]) return NO;
        [display setOrientation:degrees];
        return YES;
    } @catch (NSException *exception) {
        return NO;
    }
}

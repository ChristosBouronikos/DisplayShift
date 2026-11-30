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

#import <XCTest/XCTest.h>
#import "../Services/DisplayRotationBridge.h"

@interface DSCompatibleRotationMock : NSObject
- (id)initWithCGSDisplayID:(int)displayID;
- (BOOL)canChangeOrientation;
- (void)setOrientation:(int)degrees;
@end
@implementation DSCompatibleRotationMock
- (id)initWithCGSDisplayID:(int)displayID { return [super init]; }
- (BOOL)canChangeOrientation { return YES; }
- (void)setOrientation:(int)degrees {}
@end

@interface DSWrongCapabilityMock : NSObject
- (id)initWithCGSDisplayID:(int)displayID;
- (int)canChangeOrientation;
- (void)setOrientation:(int)degrees;
@end
@implementation DSWrongCapabilityMock
- (id)initWithCGSDisplayID:(int)displayID { return [super init]; }
- (int)canChangeOrientation { return 1; }
- (void)setOrientation:(int)degrees {}
@end

@interface DSWrongInitializerMock : NSObject
- (id)initWithCGSDisplayID:(double)displayID;
- (BOOL)canChangeOrientation;
- (void)setOrientation:(int)degrees;
@end
@implementation DSWrongInitializerMock
- (id)initWithCGSDisplayID:(double)displayID { return [super init]; }
- (BOOL)canChangeOrientation { return YES; }
- (void)setOrientation:(int)degrees {}
@end

@interface DSWrongSetterMock : NSObject
- (id)initWithCGSDisplayID:(int)displayID;
- (BOOL)canChangeOrientation;
- (int)setOrientation:(double)degrees;
@end
@implementation DSWrongSetterMock
- (id)initWithCGSDisplayID:(int)displayID { return [super init]; }
- (BOOL)canChangeOrientation { return YES; }
- (int)setOrientation:(double)degrees { return 0; }
@end

@interface DisplayRotationBridgeTests : XCTestCase
@end
@implementation DisplayRotationBridgeTests
- (void)testCompatibleScalarSignaturesAreAccepted {
    XCTAssertTrue(DSRotationClassIsCompatible(DSCompatibleRotationMock.class));
}
- (void)testMissingMethodsAreRejected {
    XCTAssertFalse(DSRotationClassIsCompatible(NSObject.class));
    XCTAssertFalse(DSRotationClassIsCompatible(Nil));
}
- (void)testWrongCapabilityReturnIsRejected {
    XCTAssertFalse(DSRotationClassIsCompatible(DSWrongCapabilityMock.class));
}
- (void)testWrongInitializerArgumentIsRejected {
    XCTAssertFalse(DSRotationClassIsCompatible(DSWrongInitializerMock.class));
}
- (void)testWrongSetterSignatureIsRejected {
    XCTAssertFalse(DSRotationClassIsCompatible(DSWrongSetterMock.class));
}
@end

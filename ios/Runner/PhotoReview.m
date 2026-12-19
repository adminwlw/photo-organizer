#import "PhotoReview.h"
#import <Photos/Photos.h>

static void reply(FlutterResult result, NSString *status) {
    dispatch_async(dispatch_get_main_queue(), ^{ result(status); });
}

// Keep "could not query" distinct from "no matching asset". PhotoKit may
// raise an Objective-C exception for an invalid or unavailable identifier.
static void review(NSArray<NSString *> *ids, BOOL deleting, FlutterResult result) {
    @try {
        PHAuthorizationStatus access =
            [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite];
        if (access != PHAuthorizationStatusAuthorized && access != PHAuthorizationStatusLimited) {
            reply(result, @"unknown");
            return;
        }
        PHFetchOptions *options = [PHFetchOptions new];
        options.includeHiddenAssets = YES;
        options.includeAllBurstAssets = YES;
        PHFetchResult<PHAsset *> *assets =
            [PHAsset fetchAssetsWithLocalIdentifiers:ids options:options];
        if (!assets) {
            reply(result, @"unknown");
            return;
        }
        if (!deleting) {
            reply(result, assets.count == 0 ? @"absent" : @"present");
            return;
        }
        // Never submit a subset of the reviewed selection as a successful batch.
        NSMutableSet<NSString *> *actual = [NSMutableSet set];
        for (PHAsset *asset in assets) [actual addObject:asset.localIdentifier];
        if (actual.count != ids.count || ![actual isEqualToSet:[NSSet setWithArray:ids]]) {
            reply(result, @"unknown");
            return;
        }
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            [PHAssetChangeRequest deleteAssets:assets];
        } completionHandler:^(BOOL success, NSError *error) {
            BOOL cancelled =
                ([error.domain isEqualToString:PHPhotosErrorDomain] &&
                 error.code == PHPhotosErrorUserCancelled) ||
                ([error.domain isEqualToString:NSCocoaErrorDomain] &&
                 error.code == NSUserCancelledError);
            reply(result, success ? @"completed" :
                  cancelled ? @"cancelled" : error ? @"failed" : @"unknown");
        }];
    } @catch (NSException *exception) {
        reply(result, @"unknown");
    }
}

void LYRegisterPhotoReview(NSObject<FlutterBinaryMessenger> *messenger) {
    FlutterMethodChannel *channel = [FlutterMethodChannel
        methodChannelWithName:@"com.sim360.albumcleaner/photo_review"
              binaryMessenger:messenger];
    [channel setMethodCallHandler:^(FlutterMethodCall *call, FlutterResult result) {
        BOOL deleting = [call.method isEqualToString:@"delete"];
        if (!deleting && ![call.method isEqualToString:@"lookup"]) {
            result(FlutterMethodNotImplemented);
            return;
        }
        NSArray *ids = deleting ? call.arguments : @[call.arguments ?: NSNull.null];
        if (![ids isKindOfClass:NSArray.class] || ids.count == 0) {
            result(@"unknown");
            return;
        }
        for (id item in ids) {
            if (![item isKindOfClass:NSString.class] || [item length] == 0) {
                result(@"unknown");
                return;
            }
        }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            review(ids, deleting, result);
        });
    }];
}

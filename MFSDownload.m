#import "MFSDownload.h"
#import <dlfcn.h>
#import <objc/message.h>

static void MFSLoadStoreKitUI(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen("/System/Library/PrivateFrameworks/StoreKitUI.framework/StoreKitUI", RTLD_NOW);
    });
}

void MFSSubmitAppStoreDownload(long long appId, long long versionId, MFSDownloadCompletion completion) {
    MFSLoadStoreKitUI();

    Class offerCls = NSClassFromString(@"SKUIItemOffer");
    Class itemCls = NSClassFromString(@"SKUIItem");
    Class ctxCls = NSClassFromString(@"SKUIClientContext");
    Class centerCls = NSClassFromString(@"SKUIItemStateCenter");

    if (!offerCls || !itemCls || !centerCls) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(NO, @"StoreKitUI private classes không khả dụng trên hệ thống này.");
            });
        }
        return;
    }

    NSString *adamId = [NSString stringWithFormat:@"%lld", appId];
    NSString *pricingParameters = @"pricingParameter";
    NSString *offerString = nil;
    if (versionId == 0) {
        offerString = [NSString stringWithFormat:
            @"productType=C&price=0&salableAdamId=%@&pricingParameters=%@&clientBuyId=1&installed=0&trolled=1",
            adamId, pricingParameters];
    } else {
        offerString = [NSString stringWithFormat:
            @"productType=C&price=0&salableAdamId=%@&pricingParameters=%@&appExtVrsId=%lld&clientBuyId=1&installed=0&trolled=1",
            adamId, pricingParameters, versionId];
    }

    SEL initLookupSel = @selector(initWithLookupDictionary:);
    if (![offerCls instancesRespondToSelector:initLookupSel] || ![itemCls instancesRespondToSelector:initLookupSel]) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(NO, @"Thiếu selector initWithLookupDictionary: trên SKUIItem/SKUIItemOffer.");
            });
        }
        return;
    }

    id offer = ((id (*)(id, SEL, id))objc_msgSend)([offerCls alloc], initLookupSel, @{@"buyParams": offerString});
    id item = ((id (*)(id, SEL, id))objc_msgSend)([itemCls alloc], initLookupSel, @{@"_itemOffer": adamId});
    @try {
        [item setValue:offer forKey:@"_itemOffer"];
        [item setValue:@"iosSoftware" forKey:@"_itemKindString"];
        if (versionId != 0) {
            [item setValue:@(versionId) forKey:@"_versionIdentifier"];
        }
    } @catch (NSException *ex) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(NO, ex.reason ?: @"Không thể gán tham số tải cho SKUIItem.");
            });
        }
        return;
    }

    SEL defaultCenterSel = @selector(defaultCenter);
    id center = [centerCls respondsToSelector:defaultCenterSel]
        ? ((id (*)(Class, SEL))objc_msgSend)(centerCls, defaultCenterSel)
        : nil;

    id clientContext = nil;
    SEL defaultCtxSel = @selector(defaultContext);
    if (ctxCls && [ctxCls respondsToSelector:defaultCtxSel]) {
        clientContext = ((id (*)(Class, SEL))objc_msgSend)(ctxCls, defaultCtxSel);
    }
    if (!clientContext && ctxCls) {
        clientContext = [[ctxCls alloc] init];
    }

    if (!center) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(NO, @"Không lấy được SKUIItemStateCenter.defaultCenter.");
            });
        }
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        void (^doneBlock)(id) = ^(id response) {
            (void)response;
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(YES, nil);
                });
            }
        };

        SEL newPurchasesSel = @selector(_newPurchasesWithItems:);
        SEL performHasBundleSel = @selector(_performPurchases:hasBundlePurchase:withClientContext:completionBlock:);
        SEL newPurchaseSingleSel = @selector(_newPurchaseWithItem:offer:);
        SEL performLegacySel = @selector(_performPurchases:withClientContext:completionBlock:);
        SEL purchaseItemSel = @selector(purchaseItem:offer:clientContext:completionBlock:);

        if ([center respondsToSelector:newPurchasesSel] && [center respondsToSelector:performHasBundleSel]) {
            id purchases = ((id (*)(id, SEL, id))objc_msgSend)(center, newPurchasesSel, @[item]);
            ((void (*)(id, SEL, id, BOOL, id, id))objc_msgSend)(
                center, performHasBundleSel, purchases, NO, clientContext, doneBlock);
            return;
        }

        if ([center respondsToSelector:newPurchaseSingleSel] && [center respondsToSelector:performLegacySel]) {
            id purchase = ((id (*)(id, SEL, id, id))objc_msgSend)(center, newPurchaseSingleSel, item, offer);
            NSArray *purchases = purchase ? @[purchase] : @[];
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(
                center, performLegacySel, purchases, clientContext, doneBlock);
            return;
        }

        if ([center respondsToSelector:purchaseItemSel]) {
            ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(
                center, purchaseItemSel, item, offer, clientContext, doneBlock);
            return;
        }

        if (completion) {
            completion(NO, @"Không tìm thấy selector tải tương thích trên phiên bản iOS này.");
        }
    });
}

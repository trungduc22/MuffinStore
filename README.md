# MuffinStore++ (iOS 10.0+ Rootful & Multi-Server Edition)

Fork mã nguồn mở từ [mineek/MuffinStore](https://github.com/mineek/MuffinStore) để thay thế AppStore++ khi gặp lỗi không kéo được Version ID.

## Điểm nâng cấp ở bản fork (`v1.4.0`)
- **Tương thích iOS 10.0+ đến iOS 16+ (Rootful `.deb` & `.tipa`):**
  - Biên dịch bằng `iPhoneOS13.7.sdk` (`-miphoneos-version-min=10.0`, `-Wl,-no_fixup_chains`, không dùng chained fixups của iOS 15+) để chạy trên iPhone 6 / iPhone 6s Plus (iOS 10.3.3) và iPhone 7 (iOS 12.4.1).
  - Loại bỏ phụ thuộc `Preferences.framework`, dùng UI thuần `UIKit` tương thích iOS 10+.
  - Tải động `StoreKitUI` (`dlopen` + `NSClassFromString`) và hỗ trợ cả 3 chữ ký selector của `SKUIItemStateCenter` trên iOS 10–12 (`_newPurchaseWithItem:offer:` + `_performPurchases:withClientContext:completionBlock:`) lẫn iOS 13–14+ (`_newPurchasesWithItems:` + `_performPurchases:hasBundlePurchase:withClientContext:completionBlock:`).
- **Kéo Version ID từ 4 máy chủ dự phòng (quét song song & gộp kết quả):**
  1. `https://apis.bilin.eu.org/history/{id}`
  2. `https://iosdump.apdoilaan.work/history/{id}`
  3. `https://app.agzy.cn/searchVersion?appid={id}`
  4. `https://api.timbrd.com/apple/app-version/index.php?id={id}`
- **Đóng gói tự động qua GitHub Actions (`RepoDrop` sync trực tiếp):**
  - Sinh `MuffinStore-<version>-rootful.deb` (`dev.trungduc22.muffinstore`) và `MuffinStore-<version>.tipa`.

## Ghi công
- Nguyên tác: [Mineek](https://github.com/mineek/MuffinStore)
- Biểu tượng ứng dụng: [Carmen](https://github.com/2x6k)

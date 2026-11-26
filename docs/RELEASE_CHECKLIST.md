# Checklist trước khi cho cả lớp cài

Bản debug hiện tại dùng Firebase Emulator (`127.0.0.1` nếu không truyền `EMULATOR_HOST`), **không phải APK phát cho lớp**. Không đưa file cấu hình/khóa ký vào Git.

1. Chọn rõ phương án: Spark + VPS theo `docs/VPS_ONLINE.md` (hoặc nhóm nhỏ qua Tailscale theo `docs/ONLINE_GROUP.md`), hoặc Functions production cần Blaze/billing. Xác nhận project `ad2-8abfa540`, Email/Password, Firestore, indexes/rules và hạn mức. Không tự nâng gói.
2. Cài rules/indexes; Spark thì chạy backend host có credential, Blaze thì mới deploy Functions từ commit đã kiểm thử. Cấp custom claim admin bằng công cụ server-side chỉ cho UID nhóm được phép. Không dùng script seed demo hoặc tài khoản/mật khẩu demo trong production. Kiểm tra lại project/region trên điện thoại.
3. Với Spark, đặt `BACKEND_URL=https://...` tới VPS HTTPS có chứng chỉ hợp lệ hoặc Tailscale Serve; với Blaze, có thể để trống URL để gọi Cloud Functions đã deploy. Không phát APK khi chưa xác minh backend tương ứng hoạt động. Kiểm tra `google-services.json` và FirebaseOptions Android đã merge cho project `ad2-8abfa540`; đặt `EMULATORS=false` chỉ sau khi backend thật đã triển khai. Các `FIREBASE_*` dart-defines có thể ghi đè cấu hình. App ID trong `android/app/build.gradle.kts` phải trùng cấu hình đã đăng ký. Không dùng `demo-key` hoặc `demo-tai-xiu` làm production. Mọi cấu hình release phải được nhóm kiểm tra trên thiết bị thật.
4. Bật App Check và kiểm tra API thực tế trước khi enforce; giới hạn đăng ký và theo dõi chi phí. Firestore rules hiện cấm ghi client, nhưng chủ Firebase project/Admin SDK vẫn có toàn quyền; giữ credential riêng, phân quyền tối thiểu, bật cảnh báo chi phí.
5. Chuẩn bị keystore ký release ngoài repo; ký APK/AAB, thử cài bản release lên ít nhất hai thiết bị Android khác nhau. Sau khi build, xác nhận bản release không gọi Emulator, kiểm đăng nhập, 5 trò, hai vai trò, lượt timeout, mất/reconnect và điểm/ledger.
6. Kiểm thử nhiều người đồng thời và toàn bộ nhánh chốt/hủy/race trên Firebase thử nghiệm. Chỉ công bố cho lớp khi không còn lỗi quyền, rò bài riêng, phát điểm trùng hoặc chi phí vượt dự kiến. Không quảng bá kết quả admin/bot là trò ngẫu nhiên công bằng; giải thích cơ chế trong buổi demo. Không có tiền thật, nạp/rút, quà hay quy đổi.
7. Nếu muốn sử dụng lại hình/âm thanh/logo từ bản tải ngoài, xác minh quyền sử dụng trước. Repo hiện không kèm các asset đó.

## Lệnh kiểm tra local

```powershell
flutter analyze
flutter test
npm.cmd --prefix functions test
npm.cmd --prefix functions run check
node functions/node_modules/firebase-tools/lib/bin/firebase.js emulators:exec --project demo-tai-xiu --only auth,firestore,functions "node --test --test-concurrency=1 functions/integration/emulator.test.js functions/integration/card_tables.test.js functions/integration/online_backend.test.js functions/integration/idempotency.test.js"
flutter build apk --debug
```

Backend live qua VPS và APK release v1.0.6 đã được triển khai/kiểm thử ở phạm vi nhóm nhỏ (xem `docs/VPS_ONLINE.md`), nhưng **chưa xác nhận đủ các bước 4–6 cho bản phát hành mới**. Chỉ dùng Firebase CLI với project thật khi cố ý cập nhật rules/indexes; Functions production cần Blaze/billing, không phải đường triển khai Spark + VPS. Không đưa credential, keystore hay service account vào Git. Debug mặc định dùng Emulator local; để chơi online phải build với `EMULATORS=false` và `BACKEND_URL` trỏ tới VPS HTTPS.

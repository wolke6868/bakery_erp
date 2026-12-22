[![CI](https://github.com/wolke6868/bakery_erp/actions/workflows/ci.yml/badge.svg)](https://github.com/wolke6868/bakery_erp/actions/workflows/ci.yml)

# Bakery ERP

**Hệ thống quản lý đơn đặt trước và sản xuất theo đợt: gom đơn, tính nguyên liệu theo công thức, ghi chi phí đi chợ, theo dõi giao hàng – thu tiền và lời / lỗ thực tế.** Nhiều cửa hàng, nhiều nhân viên, dùng được khi mất mạng.

Thực hiện: 2026 · Tác giả: VanVo

> Demo: https://bakery-erp-test.netlify.app (gói miễn phí, có thể cần vài phút để khởi động lại)
> Tài khoản dùng thử: (sẽ bổ sung)

## Vai trò của tôi

- Viết đặc tả và quy tắc nghiệp vụ.
- Thiết kế database (21 bảng) và chính sách bảo mật Row Level Security (RLS).
- Ra các quyết định kiến trúc.
- Chia việc thành từng bước nhỏ và giao cho Claude Code viết code. Đặc tả và quyết định nằm trong [CLAUDE.md](CLAUDE.md) và [docs/database.md](docs/database.md).
- Kiểm thử trên thiết bị thật (Android, iPad), nhiều máy cùng lúc và khi mất mạng.

**Số liệu:** 21 bảng · 10 file migration · 281 test tự động · 44 commit · khoảng 10 tuần (12/10 – 22/12/2026).

## Bài toán

Nhiều cơ sở làm đồ ăn không bán hàng có sẵn mà làm theo đơn đặt trước, sản xuất cả loạt một lần. Quy trình chung:

1. Nhận đơn đặt trước từ nhiều khách.
2. Gom đơn thành **đợt sản xuất**.
3. Tính nguyên liệu cần mua theo công thức, kể cả **bán thành phẩm** (nhân, nếp xào, thịt ướp…).
4. **Đi chợ**: giá nguyên liệu mỗi lần mua một khác, phải ghi lại giá thực tế.
5. Sản xuất theo từng lượt.
6. **Giao hàng và thu tiền nhiều lần** (cọc, trả thêm, trả đủ).
7. Tính **lời / lỗ thực tế** theo đợt và theo tháng.

Sổ tay và Excel khó theo kịp: đơn đến liên tục, đơn thêm sau khi đã bắt đầu nấu, tiền chợ chia cho nhiều đợt, và nhân viên thường làm việc ở nơi sóng yếu.

## Phù hợp với ai

| Mô hình | Ví dụ |
|---|---|
| Tiệm bánh ngọt | Bánh sinh nhật, bánh kem đặt trước, topping tùy chọn |
| Bánh tét / bánh chưng mùa Tết | Gom đơn theo đợt, nấu 2–3 ngày mỗi đợt |
| Giò chả, đồ nguội | Làm theo mẻ, đặt trước theo cây / đòn |
| Chè, xôi, món đặt trước | Nấu theo mẻ lớn, giao theo giờ hẹn |

**Điểm chung:** đặt trước, làm theo đợt, nguyên liệu có công thức, giá chợ biến động, thu tiền nhiều lần.

## Ví dụ thực tế: bánh tét mùa Tết

Đây là trường hợp dùng để thiết kế và kiểm thử, không phải giới hạn của app.

- **Nếp xào** là bán thành phẩm, nấu theo mẻ (ví dụ 5 kg nếp + 2 lít nước cốt dừa cho mỗi mẻ). Khi tính nguyên liệu, app tự quy ra số mẻ cần nấu và bung ra nguyên liệu thô.
- **Lá chuối, dây buộc** là vật tư. Chúng nằm trong công thức nhưng được tách nhóm riêng trong danh sách đi chợ.
- **Đơn đến sau khi đã bắt đầu nấu** được tách thành "đơn đặt thêm". Nhờ vậy biết riêng đợt này đơn chính lời bao nhiêu, đơn đặt thêm lời hay lỗ bao nhiêu.

## Tính năng chính

Trong README dùng từ chung "sản phẩm" và "đợt sản xuất". Giao diện hiện gọi sản phẩm là "Bánh" và đợt là "Đợt bánh".

**Đơn hàng**
- Đơn nhiều dòng sản phẩm, có topping, ghi chú riêng, giá riêng, ngày giờ hẹn.
- Giao tận nơi hoặc khách tới lấy. Trạng thái: Mới, Chờ giao, Đã giao, Treo, Hủy.
- Thanh toán nhiều lần (tiền mặt, chuyển khoản), tự tính còn thiếu hoặc trả dư.
- Gợi ý "thêm vào đơn cũ" khi khách đã có đơn chưa giao.

**Đợt sản xuất**
- Gom đơn vào đợt: Lên đơn, Nấu, Giao, Hoàn thành. Mỗi đợt có màu riêng.
- Bảng tổng sản phẩm cần làm và nguyên liệu dự kiến, bung bán thành phẩm theo số mẻ.
- Ghi số đã làm theo từng lượt.
- Chế độ giao hàng theo khách: thẻ giao, gọi hoặc nhắn Zalo, mở bản đồ, thu tiền, đánh dấu đã giao.

**Đi chợ và lời / lỗ**
- Danh sách "Cần mua" theo đợt, tính theo đơn vị mua và làm tròn lên.
- Phiếu đi chợ ghi số lượng và tổng tiền thật, tự ra đơn giá. Một phiếu chia được cho nhiều đợt.
- Chi phí khác (gas, củi, công nấu…) và lời / lỗ từng đợt, tách đơn chính và đơn đặt thêm.
- Hao hụt / dư so với giá vốn theo công thức.

**Báo cáo**
- Báo cáo tháng: doanh thu, lời / lỗ, so với tháng trước, sản phẩm bán chạy.
- Gửi tổng kết đợt và báo cáo tháng dạng chữ vào nhóm Zalo qua menu chia sẻ của máy.

**Nhiều cửa hàng và nhân viên**
- Mỗi người một tài khoản, có thể thuộc nhiều cửa hàng.
- Nhân viên nhập mã cửa hàng để xin vào, chủ quán duyệt. Người bị cho nghỉ mất quyền ngay.

## Ảnh chụp màn hình

| Đơn hàng | Đợt sản xuất | Giao hàng |
|---|---|---|
| ![Đơn hàng](docs/screenshots/orders.png) | ![Đợt](docs/screenshots/batch.png) | ![Giao hàng](docs/screenshots/delivery.png) |
| **Đi chợ** | **Lời / lỗ** | **Báo cáo tháng** |
| ![Đi chợ](docs/screenshots/shopping.png) | ![Lời lỗ](docs/screenshots/profit.png) | ![Báo cáo](docs/screenshots/report.png) |

## Công nghệ

- **Flutter Web** dạng PWA (cài lên màn hình chính điện thoại)
- **Supabase**: Postgres, Auth, Row Level Security
- **PowerSync**: offline-first, đồng bộ hai chiều
- **Netlify**: phục vụ giao diện app

## Kiến trúc

```mermaid
flowchart LR
  Phone["Điện thoại / trình duyệt<br/>(SQLite cục bộ)"] <--> PS["PowerSync"]
  PS <--> DB[("Supabase Postgres<br/>Auth + RLS")]
  Netlify["Netlify"] -- "phục vụ giao diện app" --> Phone
```

App đọc và ghi vào cơ sở dữ liệu trên máy nên chạy bình thường khi mất mạng. Khi có mạng, PowerSync tự đồng bộ với máy chủ. Xung đột: bản ghi sau cùng thắng.

## Điểm kỹ thuật đáng chú ý

- Offline-first: thay đổi bị máy chủ từ chối không bị bỏ qua im lặng, mà được lưu lại và báo cho người dùng biết vì sao.
- Row Level Security tách dữ liệu theo cửa hàng, có script kiểm thử ([supabase/tests/rls_test.sql](supabase/tests/rls_test.sql)).
- Service worker tự viết để mở lại app khi mất mạng, build không phụ thuộc CDN ([tool/build_web.dart](tool/build_web.dart)).
- Xử lý lỗi bộ gõ tiếng Việt (Unikey, EVKey, Telex) trên Flutter Web khi nhập số và tiền.
- Bộ tính giá vốn, lời / lỗ, chia chi phí và chia tiền phiếu đi chợ là hàm thuần có unit test. Hiện có **281 test** đạt.

## Quyết định kỹ thuật

- **PWA thay vì app native:** nhân viên dùng lẫn Android và iPhone, không có máy Mac để build iOS, và PWA cập nhật tức thì mà không cần qua cửa hàng ứng dụng.
- **Làm bản thử offline trước khi xây app:** đây là rủi ro lớn nhất của dự án. Bản thử phát hiện sớm Flutter Web không tự cache để mở lại khi mất mạng, nên dự án tự sinh service worker riêng để mở lại app khi mất mạng.
- **Offline-first với PowerSync:** mọi thao tác ghi vào cơ sở dữ liệu trên máy rồi mới đồng bộ, nên dùng được ở nơi sóng yếu. Xung đột xử lý theo quy tắc "bản ghi sau cùng thắng" vì đơn giản và đủ dùng cho tiệm nhỏ.
- **Ô số chỉ định dạng khi rời ô:** định dạng tự động lúc đang gõ xung đột với bộ gõ tiếng Việt (Unikey, EVKey) và làm lặp số, ví dụ "335.000". Nên chỉ chèn dấu chấm khi người dùng rời ô.
- **Không lưu số liệu tính được:** tổng tiền đơn, trạng thái thanh toán, còn thiếu, lời / lỗ đều tự tính từ dữ liệu gốc. Nhờ đó không bao giờ bị lệch giữa các máy và sửa một đơn không để lại số cũ.

## Bảo mật

- Publishable key và các URL trong [app_config.dart](lib/core/config/app_config.dart) là giá trị công khai theo thiết kế của app chạy trên trình duyệt.
- Dữ liệu được bảo vệ bằng Row Level Security: chỉ thành viên đã được duyệt của cửa hàng mới đọc và ghi được.
- Không có khóa bí mật nào (service_role, mật khẩu, token) trong repo.

## Hướng mở rộng (chưa làm)

- Đổi tên gọi "sản phẩm" và "đợt" theo từng loại hình kinh doanh.
- Hỗ trợ đơn vị tiền và ngôn ngữ khác (hiện chỉ có tiếng Việt và VND).
- Bán theo cân (kg, lạng) với số lượng lẻ.
- Bot nhận đơn từ tin nhắn Zalo.

## Chạy trên máy

Cần Flutter SDK. Để chạy với dự án Supabase / PowerSync của riêng bạn: tạo dự án, chạy các file trong [supabase/migrations/](supabase/migrations/), triển khai [powersync/sync-streams.yaml](powersync/sync-streams.yaml), rồi thay các giá trị trong [app_config.dart](lib/core/config/app_config.dart) bằng của dự án bạn.

```bash
flutter pub get
flutter test                        # chạy unit test và widget test
dart run tool/build_web.dart        # build web release (kèm service worker)
dart run tool/serve_web.dart        # chạy thử tại http://localhost:8080
```

---

# English summary

**Bakery ERP** is an offline-first, multi-store system for managing **pre-orders and batch production**: grouping orders, computing ingredient needs from recipes, logging market-trip costs, tracking delivery and payments, and reporting real profit/loss. Multiple stores and staff; works offline. Built in 2026 by VanVo.

**The workflow it covers:** take pre-orders → group them into production batches → compute ingredient needs from recipes (including semi-finished goods) → record market trips at real, fluctuating prices → track production rounds → deliver and collect payments in several installments → get real profit/loss per batch and per month.

**Case study:** during Tết, a rice-cake maker takes orders into batches. Stir-fried sticky rice is a semi-finished good cooked per pot (5 kg rice + 2 L coconut milk); banana leaves and string are packaging supplies; orders arriving after cooking has started are flagged as "late additions" so their profit is tracked separately.

**Stack:** Flutter Web (PWA), Supabase (Postgres, Auth, Row Level Security), PowerSync (offline-first sync), Netlify. The app writes to a local SQLite database and syncs when online; rejected changes are surfaced to the user rather than dropped.

**Highlights:** per-store data isolation via RLS with a test script, a hand-written service worker for offline start-up, Vietnamese IME workarounds on Flutter Web, and pure, unit-tested cost / profit / expense-splitting logic (281 tests passing).

**Security:** the publishable key and URLs in `app_config.dart` are public by design for a browser app; data is protected by RLS. No secret keys are in the repo.

**Not done yet:** configurable terminology per business type, other currencies / languages, selling by weight (kg, fractional quantities), and a Zalo order-taking bot.

**My role:** I wrote the specs and business rules, designed the database (21 tables) and the RLS security policy, made the architecture decisions, split the work into small steps for Claude Code to implement, and tested on real devices (Android, iPad, several devices at once, offline). Specs and decisions live in [CLAUDE.md](CLAUDE.md) and [docs/database.md](docs/database.md).

**Numbers:** 21 tables · 10 migrations · 281 automated tests · 44 commits · about 10 weeks (12 Oct – 22 Dec 2026).

**Key decisions:** PWA instead of native apps (mixed Android/iPhone staff, no Mac, instant updates); an offline prototype built first as the biggest risk; offline-first sync with "last write wins"; number fields formatted only on blur to avoid Vietnamese IME bugs; no stored derived values (totals and payment status are computed).

**Demo:** https://bakery-erp-test.netlify.app (free tier – may need a few minutes to wake up).

# bakery_erp – Hướng dẫn cho Claude Code

## 1. Luật làm việc (BẮT BUỘC)
- Người dùng không rành code. Luôn trả lời bằng tiếng Việt, ngắn gọn, dễ hiểu.
- Chỉ làm ĐÚNG phạm vi bước được yêu cầu. Không tự làm thêm tính năng, không tự sửa file ngoài phạm vi.
- Cuối mỗi bước luôn báo: (1) các file đã tạo/sửa, (2) cách kiểm tra kết quả bằng thao tác bấm.
- Trước khi cài package mới hoặc thay đổi cấu trúc database: nêu lý do và hỏi trước.
- KHÔNG BAO GIỜ đưa secret (service_role key, mật khẩu, token) vào code hoặc commit. Phía app chỉ dùng anon/publishable key.
- Không tự chạy git push, không chạy lệnh xóa dữ liệu khi chưa được đồng ý.
- Khi một bước chạy được, đề nghị commit với message tiếng Anh ngắn gọn.

## 2. Sản phẩm
App quản lý tiệm bánh cho NHIỀU cửa hàng. Mỗi cửa hàng có nhiều nhân viên. Luồng chính:
Khách → Đơn hàng → gom vào Đợt bánh → tính nguyên liệu cần mua → nhập phiếu đi chợ + chi phí khác → lời/lỗ theo Đợt và theo tháng.

## 3. Công nghệ
- Flutter Web, dùng dạng PWA (Android Chrome + iPhone/iPad Safari "Thêm vào MH chính"). Giao diện ưu tiên điện thoại.
- Supabase: Postgres, Auth (email + mật khẩu), RLS bật cho mọi bảng.
- PowerSync: offline-first (dữ liệu lưu cục bộ, tự đồng bộ khi có mạng). Xung đột: bản ghi sau cùng thắng.
- go_router (StatefulShellRoute.indexedStack), provider, intl (vi_VN, tiền VND).
- Font: Inter đóng gói sẵn trong assets/fonts/inter (có tiếng Việt), là font mặc định của theme. KHÔNG dùng package google_fonts (để chạy offline).
- Build web: `dart run tool/build_web.dart` (build release không dùng CDN + sinh service worker sw.js để mở lại app khi mất mạng). Chạy thử: `dart run tool/serve_web.dart` → http://localhost:8080.
- Worker database PowerSync (web/powersync_db.worker.js) do tool/build_web.dart TỰ BIÊN DỊCH từ thư viện trên máy (tool/powersync_worker.dart) để luôn khớp phiên bản với app. KHÔNG tải worker bằng `dart run powersync:setup_web` nữa (file tải sẵn có thể lệch phiên bản sqlite_async → lỗi worker "No enum value with that name" → kẹt đồng bộ). Nâng cấp powersync / sqlite_async xong thì build lại.
- Kiến trúc feature-first: lib/core/..., lib/features/<tên>/{data, models, screens, widgets}.
- Khóa chính dạng UUID tạo phía app (cần cho offline).
- Mọi bảng nghiệp vụ có store_id. RLS: chỉ thành viên ĐÃ DUYỆT của cửa hàng mới đọc/ghi được.
- Mọi bảng có created_at, updated_at. Đơn hàng lưu người tạo (created_by).

### 3.1 Quy ước database (chi tiết: docs/database.md, SQL: supabase/migrations/)
- Mỗi bảng 1 khóa chính `id uuid` (default gen_random_uuid(), app tự tạo khi offline). Không dùng khóa chính ghép (PowerSync yêu cầu 1 cột id).
- created_at, updated_at (trigger tự cập nhật updated_at).
- MỌI bảng nghiệp vụ, kể cả bảng con, có store_id. Bảng con tham chiếu cha bằng khóa ngoại ghép (parent_id, store_id).
- Trạng thái: text + CHECK (không dùng enum).
- Tiền: bigint (VND). Số lượng nguyên liệu, hệ số quy đổi: numeric(12,3) trên server, CAST sang REAL trong Sync Streams.
- Danh mục (khách, bánh, nguyên liệu, topping) không xóa cứng: cột is_active. Danh mục đang được dùng thì không xóa được.
- Dòng đơn lưu "ảnh chụp" tên + giá lúc tạo đơn.
- Xóa đơn/phiếu đi chợ/lượt nấu thì xóa theo dòng con (cascade).
- Không lưu số tính được (tổng tiền đơn, trạng thái thanh toán, còn thiếu, cần mua, lời/lỗ): app tự tính.
- RLS qua hàm private.is_approved_member(store_id). Tạo cửa hàng / xin tham gia chỉ qua RPC create_store, request_join_store (cần mạng).
- Sync Streams (powersync/sync-streams.yaml): người dùng nhận dòng thành viên của mình + toàn bộ dữ liệu các cửa hàng đã được duyệt.
- Publication "powersync" đã tạo FOR ALL TABLES: bảng mới tự được đồng bộ, không cần lệnh publication trong migration.

### 3.2 Đồng bộ & lỗi (BẮT BUỘC)
- Thay đổi bị server từ chối khi đồng bộ KHÔNG được bỏ qua im lặng: phải ghi vào bảng chỉ lưu trên máy (local-only) và hiện cảnh báo cho người dùng biết thay đổi nào bị từ chối và vì sao. (Làm ở bước kết nối app.)
- Giao diện phải chặn trước các thao tác server chắc chắn từ chối (ví dụ xóa danh mục đang được dùng → gợi ý "Ngừng dùng").
- Máy CÒN mạng nhưng không nối được máy chủ đồng bộ quá 10 phút (lib/core/data/sync_health.dart) → thanh trạng thái hiện "Không kết nối được máy chủ đồng bộ từ {thời điểm} – dữ liệu mới từ máy khác sẽ không hiện. Hãy báo người quản lý." Phân biệt với mất mạng thật (navigator.onLine). App vẫn dùng bình thường (ghi cục bộ, gửi sau).

### 3.3 Quy ước giao diện
- GIAO DIỆN KHÔNG DÙNG EMOJI, CHỈ DÙNG BIỂU TƯỢNG MATERIAL (đơn sắc, cùng kiểu với phần còn lại của app) – ở tiêu đề, nút, nhãn, bảng, cảnh báo. Ghim: Icons.push_pin (bảng: StripedTable.rowIcons); cảnh báo: WarningBox (lib/core/widgets/warning_box.dart, Icons.warning_amber_rounded). Ký hiệu chữ như "→", "✓", "▲ / ▼" không phải emoji, được dùng. Tin nhắn chia sẻ cũng không dùng emoji.
- Theme dùng chung ở lib/core/theme/app_theme.dart (nâu ấm, font Inter, nút cao 52).
- Không ép nút rộng vô hạn trong theme (không dùng Size.fromHeight / double.infinity cho minimumSize), vì nút nằm trong Row hoặc hộp thoại sẽ lỗi bố cục. Màn nào cần nút rộng hết màn thì tự bọc SizedBox(width: double.infinity).
- Màn chi tiết / form mở trên navigator gốc (parentNavigatorKey: _rootNavigatorKey) để che thanh tab, có nút quay lại.

#### Mẫu chuẩn màn danh mục (theo lib/features/customers/ – làm y hệt cho Bánh, Nguyên liệu, Topping…)
- Cấu trúc: models/<x>.dart (fromRow) · data/<x>_repository.dart (watchAll(storeId), watchOne(id), watch<Usage>Count, insert, update, setActive, delete) · screens/<x>_tab|list, <x>_detail_screen, <x>_form_screen.
- Danh sách: dùng CatalogList<T> (lib/core/widgets/catalog/catalog_list.dart) – đã gồm SearchFilterBar luôn ở trên (ô tìm + lọc Đang dùng / Đã ngừng), tìm KHÔNG cần dấu (matchesSearch), sắp xếp tên tiếng Việt (compareVietnamese), CatalogEmptyState khi trống, nút "+" nổi (chừa padding dưới 96). Mỗi dòng dùng CatalogTile (chữ cái đầu, tên + InactiveChip nếu đã ngừng, dòng phụ). Truyền vào: stream (tạo 1 lần ở widget cha, tạo lại khi đổi cửa hàng), nameOf, isActiveOf, searchTextsOf (+ searchPhonesOf nếu có SĐT), itemBuilder, entityLabel. Lọc / tìm / sắp xếp làm trong Dart trên luồng appDb.watch của cả cửa hàng.
- Danh mục nằm trong tab (Khách hàng) thì là màn của tab; danh mục trong Menu & Cài đặt (Nguyên liệu, Bánh, Topping) mở toàn màn hình qua route /settings/<x> (parentNavigatorKey gốc).
- Form thêm/sửa: FormPage (nút Lưu to dưới cùng) + TextFormField có validator; khoảng cách formGap. Cảnh báo (ví dụ trùng SĐT) chỉ cảnh báo, không chặn lưu, trừ khi nghiệp vụ yêu cầu. FormPage tự bỏ chọn ô đang gõ trước khi gọi onSave (chốt chữ còn gõ dở của bộ gõ tiếng Việt) – không tự gắn nút Lưu riêng ngoài FormPage.
- Ô SỐ (tiền, số lượng, hệ số): LUÔN dùng VnNumberField (lib/core/widgets/vn_number_field.dart, kind: money | decimal). KHI ĐANG GÕ ô chỉ chứa số thuần ("35000", "0,5") – TUYỆT ĐỐI không dùng TextInputFormatter tự chèn dấu chấm / dời con trỏ khi đang gõ (xung đột bộ gõ tiếng Việt Unikey/EVKey/Telex trên web → lặp số kiểu "335.000"). KHI RỜI Ô mới định dạng "35.000"; dưới ô luôn có dòng "= 35.000 đ". Hàm số: lib/core/utils/vn_number.dart – parseVnd / parseVnNumber (nhận cả "0,5" và "0.5"; "25.000" = hai mươi lăm nghìn), formatVnNumber (25.000; 0,5; tối đa 3 số lẻ), formatVnNumberRaw (số thuần), formatVnd ("150.000 đ"), validateVnd, validatePositiveNumber. Test: test/core/widgets/vn_number_field_test.dart.
- Ô CÓ GỢI Ý CHỌN NHANH LUÔN PHẢI HIỆN Ô GÕ TAY RÕ RÀNG: dùng QuickPickField (lib/core/widgets/quick_pick_field.dart) – ô gõ ở TRÊN CÙNG (gợi ý mờ luôn hiện khi trống, tự focus khi thêm mới nếu hợp lý), nút chọn nhanh ở DƯỚI ô: bấm → điền vào ô (vẫn sửa tiếp được), nút khớp chữ trong ô sáng lên; nút "Khác…" xóa ô + đưa con trỏ vào gõ (sáng khi chữ không có trong danh sách). KHÔNG làm danh sách nút chọn mà thiếu ô gõ tay. Đang dùng: UnitField, tên chi phí khác.
- Ô ĐƠN VỊ: UnitField (lib/features/ingredients/widgets/unit_field.dart, dựng trên QuickPickField) – gõ trực tiếp hoặc chọn nhanh; danh sách chọn nhanh = mặc định + đơn vị cửa hàng đã dùng (mergeUnits); nút "Khác…" xóa ô và đưa con trỏ vào gõ; khóa kèm lý do bằng lockedReason (ví dụ đơn vị gốc đang dùng trong công thức).
- KHÔNG TRÙNG TÊN (customers, products, ingredients, toppings; trong cùng cửa hàng, tính cả dòng đã ngừng): so sau khi bỏ khoảng trắng đầu/cuối, gộp nhiều khoảng trắng, không phân biệt hoa thường, CÓ phân biệt dấu ("An" ≠ "Ân").
  - App: lưu tên qua cleanName(); khi bấm Lưu gọi findDuplicateName() (lib/core/data/catalog_ops.dart, so bằng nameKey()) → trùng thì CHẶN lưu và hiện DuplicateNameBox (nút mở dòng trùng, gợi ý "Dùng lại" nếu dòng đó đã ngừng, gợi ý đặt tên phân biệt).
  - Server: unique index (store_id, lower(btrim(regexp_replace(name,'\s+',' ','g')) collate "und-x-icu")) – migration 0004. Hai máy offline cùng thêm tên trùng → máy gửi sau bị từ chối (23505), hiện trong "Thay đổi không lưu được".
- Chi tiết: InfoRow, SectionTitle; cuối màn là ActiveDeleteSection: "Ngừng dùng / Dùng lại" luôn có; nút Xóa CHỈ hiện khi số nơi đang dùng = 0, nếu đang dùng thì ẩn Xóa và hiện gợi ý "Ngừng dùng" (quy tắc 3.2). Xóa luôn qua showConfirmDialog(destructive: true).
- LUỒNG DỮ LIỆU GIỮ SẴN (late final / cache, ví dụ watchCalcData, onChange().asyncMap) chỉ nghe được 1 LẦN. KHÔNG đặt luồng giữ sẵn vào StreamBuilder nằm GIỮA một danh sách có mục ẩn / hiện (vị trí dời → Flutter dựng lại StreamBuilder → nghe lại → lỗi "Stream has already been listened to" → thân màn trắng trên web; lỗi 3.6c ở chi tiết đợt khi số đơn từ 0 lên 1). Cách đúng: StreamBuilder ở GỐC build của State giữ luồng, hoặc nghe 1 lần trong State (StreamSubscription, cancel ở dispose) rồi setState. Test tái hiện: test/features/batches/batch_detail_first_order_test.dart, test/features/orders/payment_section_test.dart.
- THEO DÕI DỮ LIỆU (appDb.watch): truy vấn có JOIN hoặc truy vấn con PHẢI khai báo triggerOnTables (liệt kê đủ mọi bảng được đọc), ví dụ `triggerOnTables: const ['toppings', 'topping_ingredients']`. Lý do: nếu không khai báo, PowerSync tự đoán bảng bằng EXPLAIN – có thể sót trên web → danh sách không tự cập nhật. Truy vấn 1 bảng thì không cần.
- Ghi dữ liệu: chỉ qua appDb (PowerSync) → chạy offline, tự đồng bộ; id tạo bằng newId(); is_active lưu 0/1; KHÔNG tự set created_at/updated_at (server lo). Helper chung: lib/core/data/catalog_ops.dart (newId, setActiveRow, deleteById).
- CÔNG THỨC (bánh, bán thành phẩm, sau này topping): dùng RecipeSection (lib/features/products/widgets/recipe_section.dart) + một RecipeEditor riêng (ProductRecipeEditor, SemiRecipeEditor…) mô tả bảng dữ liệu, loại nguyên liệu được chọn, "cho 1 …", cách Thử tính. Bảng chọn nguyên liệu nhóm theo loại (showPickerSheet groupOf). Nhãn loại: KindChip.
- BỘ TÍNH TIỀN ĐƠN: lib/core/calc/order_calc.dart (lineTotal, orderTotal, toppingAmountPerItem; thanh toán: totalPaid, amountRemaining, paymentStatusOf, depositAmount, maxPayment, validatePaymentAmount) – MỌI chỗ tính tiền dòng / tổng đơn / thanh toán (form, danh sách, chi tiết, doanh thu, lời lỗ sau này) PHẢI dùng bộ này. Test: test/core/calc/order_calc_test.dart.
- THANH TOÁN TRONG DỮ LIỆU ĐƠN: Order.paidAmount (truy vấn con SUM(payments) trong OrderRepository, watchedTables có 'payments'), Order.paymentStatus, Order.remaining (âm nếu trả dư), Order.amountDue (còn PHẢI THU: đơn Treo / Hủy và tiền trả dư = 0). Nhãn: PaymentChip (lib/features/orders/widgets/payment_chip.dart – đỏ nhạt Chưa trả / vàng nhạt Đã cọc / xanh lá nhạt Đã trả đủ / đỏ Trả dư). Ghi / sửa / xóa lần trả: PaymentRepository + PaymentFormScreen; mục "Thanh toán" trong chi tiết đơn: PaymentSection. Thời điểm trả lưu UTC (paid_at), hiển thị giờ Việt Nam (vnToUtc / parseTimestamp / formatVnDateTime trong vn_date.dart).
- BẢNG SỐ LIỆU (Thử tính, Đợt bánh, Đi chợ, Lời/lỗ, Báo cáo): dùng StripedTable (lib/core/widgets/striped_table.dart) – kẻ hàng ngang, tiêu đề đậm, dòng sọc 2 màu, cột số căn phải, tên dài xuống dòng. Không tràn ở 390px chữ 130% (test: test/core/widgets/striped_table_test.dart). RequirementsView (Thử tính Bánh / Topping / Bán thành phẩm, Nguyên liệu dự kiến) luôn dùng bảng này.
- BẢNG TỔNG NGUYÊN LIỆU (RequirementsView, bước 3.3d): 1 bảng sọc duy nhất – Nguyên liệu trước, Vật tư nối tiếp trong CÙNG bảng (dòng phân cách mảnh "Vật tư"); bán thành phẩm = mục "Cần chuẩn bị (bán thành phẩm)" THU GỌN mặc định bên dưới; cảnh báo thiếu dữ liệu ở trên.
- MỤC THU GỌN – BẮT BUỘC dùng widget chung lib/core/widgets/collapsible_section.dart (test: test/core/widgets/collapsible_section_test.dart): tiêu đề dạng NÚT KHUNG – viền bo góc, nền nhạt, cao ≥ 48px, biểu tượng bên trái, tiêu đề + số lượng (ô tròn nhỏ), mũi tên ▼ bên phải xoay khi mở / đóng, CẢ KHUNG bấm được, có hiệu ứng khi bấm. KHÔNG dùng ExpansionTile hay InkWell + mũi tên tự chế.
  - CollapsibleSection: tự giữ trạng thái mở / đóng, nội dung chỉ dựng khi mở (đặt key cố định nếu nằm giữa danh sách có mục ẩn hiện).
  - CollapsibleHeader: chỉ phần tiêu đề, màn cha giữ trạng thái và tự dựng nội dung (danh sách dài dựng lười, ví dụ nhóm ở tab Đơn hàng); có titleWidget (tiêu đề phức tạp) và background (ví dụ màu đợt).
  - Đang dùng ở: Cần chuẩn bị (bán thành phẩm), Topping, Nguyên liệu dự kiến, Xem đơn hàng, Xem thông tin nấu, Đã giao (N) và Đơn Treo / Hủy trong chế độ giao (Đơn Treo / Hủy mở ra danh sách ngay bên dưới), nhóm Hoàn thành ở tab Đợt bánh, các nhóm ở tab Đơn hàng (nền = màu đợt).
  - Ngoại lệ: dòng nhóm theo khách trong chi tiết đợt là THẺ DỮ LIỆU (nền màu thanh toán + vạch cam), không phải tiêu đề mục.
- QUY TẮC SẮP XẾP DÙNG CHUNG cho mọi bảng tổng nguyên liệu (Đợt, Thử tính, sau này Đi chợ / Báo cáo): sortPinnedThenName (lib/core/widgets/striped_table.dart) – nguyên liệu GHIM (ingredients.is_pinned, "Nguyên liệu chính" – biểu tượng ghim Icons.push_pin, migration 0007, chỉ cho Nguyên liệu / Vật tư) đứng ĐẦU và IN ĐẬM cả dòng (StripedTable.boldRows); còn lại theo tên tiếng Việt. Không tự sắp lại ở màn khác.
- Bảng "Bánh cần nấu" / topping: cột Chính / Thêm / Tổng căn GIỮA; nút "Theo tên A→Z" (mặc định) / "Theo số lượng nhiều → ít" (sortCounts, CountSort trong batch_calc), lựa chọn nhớ trên máy (lib/core/platform/local_prefs.dart – localStorage, chỉ cho lựa chọn hiển thị).
- NHÃN DÒNG ĐƠN: dùng OrderLabels (lib/features/orders/widgets/order_labels.dart) ở MỌI nơi hiện dòng đơn: đã gán đợt → nhãn MÀU CỦA ĐỢT ghi TÊN ĐỢT (thay nhãn "Mới"); chưa gán → nhãn xám "Chưa gán đợt"; đơn đặt thêm → nhãn cam; trạng thái khác "Mới" → thêm nhãn trạng thái.
- DÒNG ĐƠN DÙNG CHUNG: OrderListTile (lib/features/orders/widgets/order_list_tile.dart) – khách, ngày giờ hẹn (ĐỎ nếu quá hẹn mà chưa giao: isOverdue), Giao tận nơi / Khách tới lấy, số bánh, tổng tiền, OrderLabels, người tạo. KHÔNG hiện mã đơn trên dòng đơn (cả dòng đơn trong chi tiết đợt); mã đơn chỉ hiện trong chi tiết đơn và vẫn tìm được theo mã. Dùng ở tab Đơn hàng (showBatch: false trong nhóm đợt) và lịch sử đơn của khách (có tên đợt).
- CHI TIẾT ĐỢT – MÀU DÒNG THEO TRẠNG THÁI THANH TOÁN (bước 3.6c; tab Đơn hàng GIỮ màu theo đợt): bảng màu dùng chung lib/core/theme/payment_palette.dart (paymentRowColor / paymentInkColor; tương phản ≥ 4.5:1 với màu chữ thật của theme, test test/core/theme/payment_palette_test.dart). Nền cả dòng + số tiền bên phải:
  - Chưa trả: xám nhạt – hiện tổng đơn.
  - Đã cọc: vàng nhạt – "Còn X đ" (đậm) + dòng nhỏ "đã cọc Y đ".
  - Đã trả đủ: xanh lá nhạt – "✓ Đã trả đủ", không hiện số tiền.
  - Trả dư: đỏ nhạt – "Dư X đ".
  - Trạng thái ĐƠN chỉ hiện bằng nhãn nhỏ (OrderLabels; Mới không nhãn). Đơn Hủy: chữ mờ + gạch ngang. Đơn đặt thêm: vạch cam dọc bên trái + nhãn cam (không nền cam). Dòng nhóm theo khách: màu + số tiền theo thanh toán CỘNG DỒN các đơn (hợp lệ) trong nhóm. Màu / số tiền tự đổi ngay khi ghi nhận / sửa / xóa lần trả (OrderRepository.watchedTables có 'payments').
- CHI TIẾT ĐỢT – LỌC NHANH (bước 3.6c): hàng chip Tất cả / Mới / Chờ giao / Đã giao / Treo / Hủy (BatchOrderFilter, countBatchOrderFilters trong batch_calc), mỗi chip có số đơn, chip 0 đơn hiện mờ. Lọc CHỈ ảnh hưởng danh sách đơn, KHÔNG ảnh hưởng các bảng tổng. Lựa chọn nhớ trên máy (local_prefs).
- ĐI CHỢ – PHIẾU ĐI CHỢ (bước 5.1): bảng purchases / purchase_items / purchase_batches có sẵn (không migration). Bộ tính thuần: lib/core/calc/purchase_calc.dart (splitPurchaseLine, allocatePurchases, remainingToBuy, suggestPurchaseQuantity, unitPrice) – MỌI chỗ chia tiền / lượng phiếu cho đợt, còn cần mua, gợi ý số lượng PHẢI dùng bộ này. Danh sách Cần mua: lib/features/purchases/models/shopping.dart (BatchNeeds – lượng cần theo đợt bằng recipe_calc, chỉ đơn hợp lệ, bán thành phẩm đã bung; buildShoppingList; buildBatchShopping). Dữ liệu: lib/features/purchases/data/purchase_repository.dart (mỗi thao tác 1 transaction; mỗi nguyên liệu 1 dòng / phiếu; lưu purchase_factor LÚC MUA). Test: test/core/calc/purchase_calc_test.dart (có ví dụ bánh tét), test/features/purchases/purchase_repository_test.dart, shopping_screen_test.dart (390px, chữ 130%).
  - Bắt đầu: nút "Đi chợ" trong chi tiết đợt (đợt chưa Hoàn thành, mọi chế độ) → chọn đợt gắn phiếu (mặc định đợt đang mở, thêm được đợt chưa Hoàn thành khác – chip màu đợt) → tạo phiếu (ngày = bây giờ) → màn đi chợ (route /purchases/<id>).
  - Màn đi chợ (lib/features/purchases/screens/shopping_screen.dart): chip các đợt, "Đã mua X/Y món · Z đ"; Cần mua nhóm Nguyên liệu (ghim đứng đầu, in đậm) rồi Vật tư, KHÔNG có bán thành phẩm; mỗi dòng "còn cần {gợi ý} {đơn vị mua}" / "Đủ" / "✓ Đã mua 60 kg · 1.000.000 đ (≈ 16.667 đ/kg)". Bấm dòng → bảng nhập (lib/features/purchases/widgets/purchase_item_sheet.dart): số lượng điền sẵn gợi ý, tổng tiền (VnNumberField), "≈ đơn giá/đơn vị". Bấm lại dòng đã mua → sửa (thay số) / Mua thêm (cộng dồn) / Xóa. "+ Thêm món ngoài danh sách" (Nguyên liệu / Vật tư đang dùng): món đã có dòng → hỏi "Cộng thêm" / "Thay số cũ". Đổi ngày / ghi chú phiếu. Chữ to, nút ≥ 48px.
  - Danh sách phiếu: nút "Phiếu đi chợ" đầu tab Đợt bánh → /purchases (mới nhất trước: ngày, chip đợt, số món, tổng tiền); menu sửa các đợt của phiếu (không gắn MỚI được đợt Hoàn thành; phiếu ≥ 1 đợt) / xóa phiếu (xóa dòng mua + liên kết đợt trong 1 transaction).
  - Chi tiết đợt: mục thu gọn "Đi chợ (N)" liệt kê phiếu gắn đợt + tiền đã chia cho đợt này; đã có phiếu mà còn món chưa đủ (ví dụ đơn đặt thêm sau khi đi chợ) → hộp nhắc "Còn thiếu N món nguyên liệu" + nút "Đi chợ bổ sung" (phiếu mới chỉ gắn đợt này). Dữ liệu nghe 1 lần trong State.
- CHI PHÍ KHÁC CỦA ĐỢT (bước 5.2): bảng batch_expenses có sẵn (không migration). Hàm thuần: lib/core/calc/expense_calc.dart (splitExpenseByItems, splitExpenseName, mergeExpenseNames, defaultExpenseNames); dữ liệu + model: lib/features/batches/data/expense_repository.dart (BatchExpense, watchByBatch – NGHE 1 LẦN trong State, quickNames, insert / update / delete, insertSplit 1 transaction); bảng nhập: lib/features/batches/widgets/expense_sheets.dart (showExpenseSheet, showSplitExpenseSheet). Test: test/core/calc/expense_calc_test.dart, test/features/batches/expense_repository_test.dart, expense_section_test.dart (390px, chữ 130%).
  - Chi tiết đợt: mục thu gọn "Chi phí khác (N) · tổng X đ" ở MỌI trạng thái đợt (kể cả Hoàn thành, chế độ nấu / giao). Bấm dòng → sửa / xóa (có xác nhận). Nút "Thêm chi phí" / "Chia cho nhiều đợt".
  - Thêm / sửa: tên + số tiền (VnNumberField, > 0). Nút tên chọn nhanh: Gas, Củi, Công nấu, Túi/hộp đựng, Xe chở, Điện nước + tên cửa hàng đã dùng (bỏ trùng không phân biệt hoa thường, bỏ hậu tố "(chia N đợt)") + "Khác…" để gõ tên mới – ô "Tên chi phí" (QuickPickField) ở trên cùng, gợi ý mờ "Gõ tên chi phí, hoặc chọn nhanh bên dưới", tự focus khi thêm mới (cả bảng Chia cho nhiều đợt).
  - Chia cho nhiều đợt: tên + tổng tiền, chọn đợt (chip màu đợt; mặc định đợt đang mở; chọn được đợt Hoàn thành), chia theo SỐ BÁNH đơn hợp lệ mỗi đợt (mọi đợt 0 bánh → chia đều), xem trước từng đợt. Lưu = 1 dòng MỖI đợt tên "Gas (chia 2 đợt)" trong 1 transaction (phần 0 đ không tạo dòng). Tổng các phần KHỚP ĐÚNG: mỗi phần làm tròn xuống, phần lẻ dồn vào đợt nhiều bánh nhất (bằng nhau → đợt đứng trước).
- GIÁ VỐN & LỜI / LỖ (bước 5.3, không migration): hàm thuần lib/core/calc/profit_calc.dart (calculateBatchProfit, BatchProfit, ProfitColumn, IngredientCost, UnitCostRow, latestUnitPrices, estimateUnitCost, costOf, splitMainLate, PriceSource) – MỌI chỗ tính giá vốn / lời lỗ / hao hụt PHẢI dùng bộ này (dùng recipe_calc + purchase_calc + order_calc). Nạp dữ liệu: lib/features/batches/data/profit_repository.dart (watchBatchProfit, watchCompletedProfits, watchCostBasis – NGHE 1 LẦN trong State; watchedTables = phiếu đi chợ + đơn + thanh toán + công thức + batch_expenses). Test: test/core/calc/profit_calc_test.dart (ví dụ bánh tét), test/features/batches/profit_section_test.dart (390px, chữ 130%).
  - Chi tiết đợt: mục thu gọn "Lời / lỗ · Lời X đ" (biểu tượng Icons.savings_outlined) (ProfitSection, lib/features/batches/widgets/profit_section.dart) ở MỌI trạng thái; đợt Hoàn thành → MỞ SẴN + đặt TRÊN CÙNG (ngay dưới thẻ đợt); chưa Hoàn thành → nhãn "Tạm tính". Bảng sọc Đơn chính / Đặt thêm / Tổng (không có đơn đặt thêm → chỉ cột Tổng): Doanh thu, Tiền đi chợ, Chi phí khác, Lời / lỗ (in đậm, xanh lá lời / đỏ lỗ); Đã thu / Còn phải thu; Giá vốn theo công thức + "Hao hụt / dư" kèm giải thích; mục "Hao hụt từng nguyên liệu" (Nguyên liệu · đơn giá / Cần / Đã mua / Chênh – ghim đứng đầu in đậm, lượng theo đơn vị mua); mục "Giá vốn mỗi bánh" (Bánh / Giá bán / Vốn NL / Lãi gộp (%); topping: Giá cộng thêm / Vốn NL/phần). Hộp cảnh báo: Chưa có giá, giá tạm (kèm ngày phiếu), bánh chưa có công thức, lỗi bán thành phẩm.
  - Chi tiết Bánh / Topping: dòng "Giá vốn ước tính ≈ X đ/bánh (đ/phần) · lãi gộp Y đ (Z%)" theo đơn giá lần mua GẦN NHẤT (UnitCostLine, lib/features/products/widgets/unit_cost_line.dart); thiếu giá → "thiếu giá N nguyên liệu (tên…)"; bánh chưa có công thức → ghi rõ; topping không công thức = chỉ cộng tiền (vốn 0).
  - Tab Đợt bánh: thẻ đợt Hoàn thành hiện "Lời X đ" (xanh) / "Lỗ X đ" (đỏ).
- BÁO CÁO THÁNG (bước 6.1, migration 0011 – batches.completed_at): hàm thuần lib/core/calc/report_calc.dart (ReportMonth, monthOfBatch, ReportBatch, buildMonthReport, MonthReport, changePercent, recentMonths, undatedBatches) – CỘNG kết quả profit_calc của từng đợt, KHÔNG tính lại. Dữ liệu: ProfitRepository.loadReport / watchReport (NGHE 1 LẦN trong State). Màn: lib/features/reports/screens/report_screen.dart (ReportScreen → ReportView), route /settings/reports (toàn màn hình), mở từ Menu & Cài đặt → nhóm "Báo cáo" → "Báo cáo tháng". Test: test/core/calc/report_calc_test.dart, test/features/reports/report_screen_test.dart (390px, chữ 130%).
  - BatchRepository.setStatus ghi completed_at = bây giờ khi VÀO Hoàn thành (đã Hoàn thành thì giữ), trạng thái khác → null.
  - Màn: chọn tháng ‹ Tháng M/YYYY › (mặc định tháng hiện tại giờ VN; bấm giữa → hộp chọn năm + 12 tháng); thẻ tổng (Doanh thu, Lời / lỗ chữ to xanh / đỏ, "▲/▼ X% so với tháng trước" – ẩn khi tháng trước không có đợt hoặc bằng 0; số đợt · đơn hợp lệ · bánh; Đã thu / Còn phải thu; nhãn "Tạm tính: N đợt chưa hoàn thành"); bảng các đợt (chip màu + trạng thái, doanh thu, lời / lỗ – bấm mở chi tiết đợt); Bánh bán chạy + Topping (số nhiều → ít; doanh thu bánh không kể topping); Chi phí (đi chợ, chi phí khác, giá vốn công thức, hao hụt / dư); cảnh báo gộp Chưa có giá / giá tạm; mục thu gọn "12 tháng gần nhất" (bấm 1 tháng → chuyển tháng); nhóm "Chưa xác định tháng" (bấm → sửa đợt để đặt ngày giao).
  - Bảng bấm được từng dòng (_TapTable trong report_screen) giữ kiểu StripedTable (StripedTable không có ô widget / bấm dòng).
- GỬI TỔNG KẾT NỘI BỘ (bước 6.2, không migration): hàm thuần lib/core/share/summary_texts.dart (SummaryPart, defaultSummaryParts, encode / decodeSummaryParts, BatchSummaryData, batchSummaryText, monthReportText) – CHỈ ghép chữ từ kết quả batch_calc / cooking_calc / purchase_calc / profit_calc / report_calc, KHÔNG tính lại. Bảng dùng chung lib/core/widgets/share_preview_sheet.dart (showSharePreviewSheet: ô tick → xem trước tự cập nhật → "Chia sẻ" (shareOrCopy, lib/core/platform/share_text.dart) / "Sao chép"; không hỗ trợ chia sẻ → sao chép + "Đã sao chép – dán vào Zalo"). Test: test/core/share/summary_texts_test.dart (so khớp nguyên văn), profit_section_test, report_screen_test.
  - Chi tiết đợt (mọi trạng thái): nút "Gửi tổng kết đợt" → 6 phần chọn được (1 Đơn hàng & số bánh, 2 Nấu bánh, 3 Còn cần mua, 4 Tiến độ giao, 5 Tiền, 6 Lời / lỗ); tick sẵn: Lên đơn 1,3,5 · Nấu bánh 1,2,3,5 · Đang giao 1,4,5 · Hoàn thành 1,5,6; lựa chọn nhớ trên máy theo trạng thái (local_prefs "batch_summary_parts_<trạng thái>"). Món còn cần mua lấy từ BatchShopping.toBuy (số lượng theo đơn vị mua, làm tròn lên).
  - Màn Báo cáo tháng: nút "Gửi báo cáo tháng" → xem trước + Chia sẻ / Sao chép (top 5 bánh bán chạy).
- CHI TIẾT ĐỢT – CHẾ ĐỘ NẤU BÁNH (bước 4.1): đợt "Nấu bánh" ĐỔI BỐ CỤC (giống cách chế độ giao bánh làm); "Lên đơn" giữ bố cục cũ, không có phần lượt nấu. Bảng cooking_rounds / cooking_round_items có sẵn (không migration). Logic thuần: lib/core/calc/cooking_calc.dart (cookedByProduct, cookingRows, CookingRow.missing / isSurplus, CookingProgress, sortCookingRows, nextRoundNo, validateCookedQuantities); dữ liệu: lib/features/batches/data/cooking_repository.dart (watchByBatch – NGHE 1 LẦN trong State; save thêm / sửa lượt trong 1 transaction, round_no tự tăng, dòng 0 không lưu; delete kèm dòng); form: lib/features/batches/screens/cooking_round_form_screen.dart. Test: test/core/calc/cooking_calc_test.dart, test/features/batches/cooking_repository_test.dart, cooking_mode_test.dart (390px, chữ 130%).
  - Bảng "Bánh cần nấu" (chỉ đơn hợp lệ, Chính / Thêm / Tổng) thêm cột "Đã nấu" và "Còn thiếu" (= Tổng − Đã nấu; âm → "Dư N" màu xanh); cột số chia theo tỷ lệ để không tràn. Chưa có lượt nấu → ẩn 2 cột, hiện dòng nhỏ "Chưa ghi số đã nấu (không bắt buộc)". Sắp xếp theo tên / số lượng như cũ.
  - Tiến độ ước chừng "Đã nấu ~X/Y bánh" + thanh tiến độ (chỉ khi đã có lượt): X = Σ min(đã nấu, cần nấu) từng loại – nấu dư 1 loại không bù loại khác.
  - Topping và "Nguyên liệu dự kiến" THU GỌN mặc định. Ẩn thanh toán / giao hàng. Danh sách đơn (có chip lọc) thu vào "Xem đơn hàng (N)". Gom đơn / Tạo đơn trong đợt = 2 nút nhỏ. Nút đổi trạng thái đợt giữ nguyên.
  - "+ Ghi số đã nấu": 1 ô số nguyên cho MỖI loại bánh đang có trong đợt (VnNumberField, ô trống = 0, gợi ý mờ = còn thiếu), ngày giờ (mặc định bây giờ), ghi chú; phải có ít nhất 1 ô > 0 → 1 lượt nấu. Danh sách lượt mới nhất trước "Lượt N – giờ ngày: 50 Bánh tét nhân đậu, …"; bấm → sửa / xóa (có xác nhận).
  - Đợt "Đang giao" / "Hoàn thành": "Xem thông tin nấu" cũng có cột Đã nấu / Còn thiếu + danh sách lượt (Hoàn thành: chỉ xem).
- CHI TIẾT ĐỢT – CHẾ ĐỘ GIAO BÁNH (bước 3.6d): đợt "Đang giao" ĐỔI BỐ CỤC; đợt "Hoàn thành" dùng cùng bố cục ở chế độ CHỈ XEM (không Đã giao / Hoàn tác, vẫn Thu tiền); trạng thái khác giữ bố cục cũ. Widget: lib/features/batches/widgets/delivery_board_view.dart (DeliveryBoardView, khóa cố định ValueKey để giữ ô tìm / tab / thu-mở). Logic thuần: lib/features/batches/models/delivery_board.dart (DeliveryProgress, DeliveryCard, buildDeliveryBoard, itemSummary); test: test/features/batches/delivery_board_test.dart, delivery_mode_test.dart.
  - Trên cùng: tiến độ "Đã giao X/Y đơn · Đã thu A / B đ" (CHỈ đơn hợp lệ, không phụ thuộc ô tìm) + thanh tiến độ. Ô tìm tên khách (không dấu) / SĐT. 2 tab "Giao tận nơi (n)" / "Khách tới lấy (n)" – n = số thẻ (khách).
  - Mỗi tab: thẻ "Chờ giao" ở trên; phần "Đã giao" thu gọn ở dưới. Đơn Treo / Hủy không có thẻ, chỉ 1 dòng "N đơn Treo/Hủy – xem".
  - "Bánh cần nấu" + "Nguyên liệu dự kiến" thu gọn trong "Xem thông tin nấu". Nút đổi trạng thái đợt, Gom đơn / Tạo đơn trong đợt (khi còn nhận đơn) vẫn có.
  - THẺ GIAO = các đơn HỢP LỆ của 1 khách cùng hình thức nhận (khách có cả giao + tới lấy → 2 thẻ ở 2 tab). Sắp theo ngày giờ hẹn sớm nhất rồi tên. Nội dung: tên khách chữ to + nút Gọi / Zalo; địa chỉ bấm mở Google Maps (googleMapsUrl trong lib/core/platform/open_url.dart, mã hoá URL); hẹn; người giao; tóm tắt bánh "10 Bánh tét (+ trứng muối ×2), 5 …"; ghi chú đơn + ghi chú dòng bánh nổi bật (nền vàng); nền theo payment palette (thanh toán CỘNG DỒN); tiền chữ TO "Còn X đ" / "✓ Đã trả đủ" / "Dư X đ"; nhãn cam + vạch cam nếu có đơn đặt thêm. Bấm thẻ → chi tiết đơn (nhiều đơn → danh sách chọn). Nút ≥ 48px.
  - "Thu tiền": 1 đơn → màn thanh toán tự điền Trả đủ; nhiều đơn → bảng từng đơn còn bao nhiêu (bấm 1 đơn để thu riêng) + chọn hình thức (mặc định Tiền mặt) + "Thu đủ tất cả" = 1 lần trả cho MỖI đơn còn nợ, đúng số còn lại, 1 transaction (PaymentRepository.payAllRemaining; bỏ qua đơn Treo / Hủy / đã đủ; ghi chú "Thu đủ khi giao").
  - "Đã giao": còn nợ → hỏi "Còn X đ chưa thu" (Ghi nhận thanh toán → luồng Thu tiền ở trên, lưu xong mới hỏi giao / Vẫn giao); 1 hộp xác nhận chung có ngày giờ giao; giao MỌI đơn Chờ giao của thẻ trong 1 transaction (OrderRepository.deliverMany – chỉ đơn Chờ giao).
  - Thẻ đã giao (thu gọn): giờ giao, tiền, "Thu tiền" nếu còn nợ, "Hoàn tác giao" (OrderRepository.undoDeliveryMany, 1 transaction).
- MÀU ĐỢT (batches.color_index, migration 0008): bảng màu PASTEL dùng chung lib/core/theme/batch_palette.dart (10 màu, mỗi màu: header = tông tiêu đề / thẻ / nhãn, row = tông dòng, ink = chữ nhãn; tương phản ≥ 4.5:1, test test/core/theme/batch_palette_test.dart). Không dùng cam (dành cho Đơn đặt thêm), đỏ (lỗi / quá hẹn), xám ("Chưa gán đợt" = unassignedColor CỐ ĐỊNH).
  - NGƯỜI DÙNG KHÔNG CHỌN MÀU (form đợt không có ô chọn màu). Tạo đợt mới: repository tự chọn NGẪU NHIÊN 1 màu chưa được dùng bởi các đợt chưa Hoàn thành; hết màu trống thì ngẫu nhiên trong các màu ít dùng nhất (pickBatchColor; test truyền Random có hạt giống qua BatchRepository(random: …)).
  - Đợt cũ color_index null: màu suy ra ỔN ĐỊNH từ id (fallbackColorIndex – băm FNV-1a 32-bit, KHÔNG dùng String.hashCode vì khác nhau giữa web / máy ảo). Sửa đợt KHÔNG tự ghi màu (giữ null). Màu suy ra trùng với đợt đang chạy khác thì chấp nhận. Luôn lấy màu qua Batch.color / Order.batchColor.
  - Áp dụng: tab Đơn hàng (tiêu đề nhóm = header, dòng đơn trong nhóm = row); thẻ đợt ở tab Đợt bánh và đầu màn chi tiết đợt = header; nhãn tên đợt (OrderLabels, mọi nơi) = header + ink.
  - Đơn đặt thêm trong DANH SÁCH ĐƠN (OrderListTile): nền theo màu đợt, nhãn cam + VẠCH CAM dọc bên trái. Trong chi tiết đợt giữ nền cam như cũ.
- TAB ĐƠN HÀNG (bước 3.4): MẶC ĐỊNH NHÓM THEO ĐỢT, không có chế độ xem theo ngày. Logic thuần: lib/features/orders/models/order_list.dart (buildOrderList, compareGroups, compareOrdersByDue, isOverdue, matchesOrderSearch, OrderFilter, OrderTotals); test: test/features/orders/order_list_test.dart, order_list_data_test.dart (500 đơn / 10 đợt).
  - Nhóm: "Chưa gán đợt" đầu tiên (nền xám) → đợt Lên đơn / Nấu bánh / Đang giao theo ngày giao dự kiến gần nhất (không ngày xếp sau, rồi giờ tạo đợt) → đợt Hoàn thành cuối, thu gọn mặc định. Nhóm hết đơn sau khi lọc thì ẩn. Bấm tên đợt → chi tiết đợt; bấm tiêu đề → thu / mở.
  - Trong nhóm: theo ngày giờ hẹn (không giờ → cuối ngày đó; không ngày → cuối), rồi giờ tạo.
  - Lọc (chip có số đơn): Đang xử lý (Mới + Chờ giao, mặc định) / Treo / Đã giao / Đã hủy / Tất cả. Tìm: mã đơn một phần, tên khách không dấu, SĐT – trong bộ lọc đang chọn; đang tìm thì tự mở mọi nhóm có kết quả. Dòng tóm tắt "X đơn · Y bánh · Z đ" theo lọc + tìm.
  - Bộ lọc, chữ tìm, nhóm thu / mở, vị trí cuộn nằm trong State của tab (StatefulShellRoute.indexedStack giữ lại khi chuyển tab).
- NGÀY GIỜ: lib/core/utils/vn_date.dart (giờ Việt Nam UTC+7, dateKey "yyyy-MM-dd", formatDueDate "Thứ Bảy, 24/10 – 14:30"). Lịch / chọn giờ: showVnDatePicker / showVnTimePicker (lib/core/l10n/vi_picker_localizations.dart – tuần bắt đầu Thứ Hai, giờ 24h, không cần package).
- BỘ TÍNH CÔNG THỨC: lib/core/calc/recipe_calc.dart (hàm thuần calculateRequirements, expandSemi) – MỌI chỗ tính tổng nguyên liệu (Thử tính, Cần mua, giá vốn) PHẢI dùng bộ này, không tự tính lại. Không làm tròn khi tính, chỉ làm tròn khi hiển thị (lib/core/calc/calc_format.dart). Thiếu dữ liệu → CalcResult.issues (hiện cảnh báo, không bỏ qua im lặng). Nạp dữ liệu: lib/core/data/calc_data_repository.dart (loadCalcData / watchCalcData). Hiển thị 3 nhóm: RequirementsView (lib/core/widgets/requirements_view.dart). Unit test: test/core/calc/recipe_calc_test.dart – sửa bộ tính thì phải chạy `flutter test`.
- Số điện thoại VN: lib/core/utils/phone.dart (normalizeVnPhone, validateVnPhone, formatVnPhone). Gọi điện / Zalo: lib/core/platform/open_url.dart (không cần package).

## 4. Nghiệp vụ
### 4.1 Cửa hàng & người dùng
- Mỗi người có tài khoản riêng. Một người có thể thuộc nhiều cửa hàng (chọn cửa hàng đang làm việc).
- Người tạo cửa hàng là chủ quán. Cửa hàng có mã cửa hàng; nhân viên nhập mã để xin tham gia, chủ quán bấm duyệt.
- Thành viên đã duyệt không bị giới hạn quyền.
- Trạng thái thành viên: pending → approved / rejected; approved → removed (chủ quán cho nghỉ). Người bị removed mất quyền đọc/ghi và mất đồng bộ ngay. Người bị rejected/removed được nhập mã xin vào lại. Chủ quán không tự removed chính mình. Chuyển quyền chủ quán: chưa làm.
- store_members lưu sẵn store_name lúc gửi yêu cầu để người đang chờ duyệt vẫn thấy tên cửa hàng.

### 4.2 Danh mục
- Khách hàng: tên, SĐT, địa chỉ. Mọi đơn bắt buộc có khách.
- Bánh: tên, giá bán, mô tả. Nguyên liệu: tên, đơn vị gốc (dùng trong công thức: g, ml, quả…), đơn vị mua (kg, hộp…) và hệ số quy đổi (1 đơn vị mua = bao nhiêu đơn vị gốc). Phiếu đi chợ nhập theo đơn vị mua và lưu lại hệ số lúc mua.
- Công thức (BOM): lượng nguyên liệu cho 1 bánh.
- QUYẾT ĐỊNH ĐÃ CHỐT: công thức nhập định lượng nguyên liệu cho 1 CÁI BÁNH, theo ĐƠN VỊ GỐC của nguyên liệu. App tự nhân theo số lượng bánh khi tính (Cần mua, Thử tính, giá vốn...). Topping cũng vậy: định lượng cho 1 PHẦN topping.
- Một nguyên liệu chỉ xuất hiện 1 lần trong 1 công thức (thêm trùng → mở dòng cũ để sửa). Nguyên liệu đã có trong công thức thì khóa đơn vị gốc.
- Xóa bánh chỉ khi chưa có trong đơn / lượt nấu nào; xóa bánh thì xóa luôn công thức của bánh (1 transaction).
- Topping: tên, giá cộng thêm, kèm lượng nguyên liệu tiêu hao (topping cũng có BOM).
- QUYẾT ĐỊNH ĐÃ CHỐT – TOPPING: dùng được cho MỌI loại bánh (không giới hạn theo bánh). Công thức topping = định lượng cho 1 PHẦN (chọn được cả Nguyên liệu, Vật tư, Bán thành phẩm). Tổng nguyên liệu của topping = công thức × số phần mỗi bánh × số bánh (bộ tính: CalcLine + CalcToppingPortion). Topping KHÔNG có công thức là bình thường = "chỉ cộng tiền" (ghi chú xám, không cảnh báo). Xóa topping chỉ khi chưa có trong đơn nào; xóa kèm công thức (1 transaction).
- QUYẾT ĐỊNH ĐÃ CHỐT – 3 LOẠI NGUYÊN LIỆU (ingredients.kind, migration 0005):
  - Nguyên liệu (raw) và Vật tư (packaging: lá chuối, giấy gói, dây buộc…): có đơn vị mua + hệ số. Vật tư nằm CHUNG trong công thức bánh (tính số lượng cần mua + giá vốn) nhưng danh sách đi chợ và báo cáo TÁCH nhóm Nguyên liệu / Vật tư.
  - Bán thành phẩm (semi: nếp xào, nhân đậu, thịt ướp…): KHÔNG mua ngoài chợ (không có đơn vị mua / hệ số, không vào phiếu đi chợ). Có công thức riêng theo MẺ (bảng semi_components) + "1 mẻ ra bao nhiêu" (batch_yield, theo đơn vị gốc của nó).
  - Chỉ 1 cấp: thành phần của bán thành phẩm chỉ là Nguyên liệu hoặc Vật tư, không lồng bán thành phẩm, không tự chứa chính nó (trigger BK001/BK002 trên server).
  - Bánh dùng bán thành phẩm như nguyên liệu bình thường (định lượng cho 1 bánh). Khi tính tổng, app tự BUNG bán thành phẩm ra nguyên liệu thô theo tỷ lệ lượng cần / "1 mẻ ra", và liệt kê "Bán thành phẩm cần làm" kèm số mẻ.
  - Khóa đổi Loại khi nguyên liệu đã được dùng (công thức, thành phần, phiếu đi chợ, hoặc bán thành phẩm đã có công thức mẻ).

### 4.3 Đơn hàng
- Đơn gồm nhiều dòng bánh. Mỗi dòng: bánh gốc, số lượng, giá (sửa được cho bánh đặt riêng), ghi chú riêng, danh sách topping.
- Đơn có ngày hẹn (không bắt buộc). Mã đơn DH-YYMMDD-XXX tạo trên máy (XXX ngẫu nhiên), server tự đổi nếu trùng.
- Hình thức nhận: giao tận nơi / khách tới lấy. Địa chỉ giao lấy từ khách. Tên người giao (không bắt buộc). Không có phí ship.
- Trạng thái đơn: Mới → Chờ giao → Đã giao; ngoài ra có Treo và Hủy. Đơn Treo vẫn sửa/xóa được (tiền cọc xử lý ngoài app).
- "Đơn hợp lệ" = đơn KHÔNG ở trạng thái on_hold (Treo) hoặc cancelled (Hủy). Chỉ đơn hợp lệ được tính vào Cần mua, Còn thiếu, doanh thu, lời/lỗ.
- Tiền topping của 1 dòng = giá topping × số phần × số bánh.
- Đơn có thể gán Đợt ngay khi tạo, hoặc tạo trước rồi gom vào Đợt sau. Một đơn chỉ thuộc 1 Đợt.
- QUYẾT ĐỊNH ĐÃ CHỐT – ĐƠN HÀNG (bước 3.2):
  - KHÔNG có giảm giá cả đơn, KHÔNG có phụ thu.
  - Tổng đơn = Σ dòng [số lượng × (giá bánh + Σ giá topping × số phần mỗi bánh)].
  - Ngày hẹn = ngày + giờ, cả hai không bắt buộc (có giờ thì phải có ngày). Giờ lưu orders.due_time dạng "HH:mm" giờ Việt Nam (migration 0006). Hiển thị "Thứ Bảy, 24/10 – 14:30".
  - Tạo nhanh khách ngay trong form đơn (tên + SĐT, vẫn theo luật không trùng tên), tạo xong tự chọn.
  - Giá dòng sửa được; khác bảng giá → nhãn "Giá riêng". Số lượng là số nguyên ≥ 1. Chỉ chọn bánh / topping đang dùng.
  - Lưu đơn: order + dòng + topping trong 1 transaction; ảnh chụp tên + giá; bắt buộc có khách và ≥ 1 dòng; lưu created_by + created_by_name.
  - Sửa đơn khi trạng thái Mới / Chờ giao / Treo; Đã giao / Hủy chỉ xem. Dòng cũ giữ giá đã lưu, dòng mới lấy giá hiện tại; bánh / topping đã ngừng vẫn hiện trong dòng cũ.
  - Tiền thanh toán không được vượt tổng đơn (bước 3.5 – xem 4.4).
- QUYẾT ĐỊNH ĐÃ CHỐT – TRẠNG THÁI ĐƠN (bước 3.6, migration 0010: orders.delivered_at, orders.status_note):
  - Bảng chuyển trạng thái (hàm thuần lib/core/calc/order_status_flow.dart – allowedActions / canApply / applyAction; test test/core/calc/order_status_flow_test.dart). Giao diện CHỈ hiện nút hợp lệ; OrderRepository.changeStatus kiểm tra lại trong transaction (trạng thái có thể vừa đổi ở máy khác). Mỗi nút có xác nhận:
    - Mới → Chờ giao / Treo / Hủy
    - Chờ giao → Đã giao / Treo / Hủy / Về Mới
    - Đã giao → Hoàn tác (về Chờ giao, xóa delivered_at)
    - Treo → Mở lại (về Mới) / Hủy
    - Đã hủy → Khôi phục (về Mới)
  - "Đã giao": ghi delivered_at (mặc định bây giờ, sửa được ngày giờ trong hộp xác nhận). Còn tiền chưa thu → hộp "Còn X đ chưa thu": "Ghi nhận thanh toán" (mở màn thanh toán, tự điền Trả đủ; lưu xong mới hỏi giao) / "Vẫn giao".
  - Treo / Hủy: hộp xác nhận có ô lý do (không bắt buộc) → status_note; hiện lý do ở chi tiết đơn và (rút gọn) ở dòng đơn. Mọi trạng thái khác xóa status_note. Dòng đơn Đã giao hiện ngày giao.
  - Đơn Treo / Hủy KHÔNG tính vào mọi tổng (số bánh, tiền, còn phải thu – OrderTotals đếm riêng invalidCount, ghi rõ "N đơn Treo / Hủy không tính vào tổng"); "Đã thu" vẫn tính mọi đơn (tiền thật đã nhận). Trong đợt vẫn giữ gán đợt, hiện mờ ở cuối. Đổi trạng thái KHÔNG đổi cờ Đơn đặt thêm, không đổi gán đợt.
  - Sửa đơn: Mới / Chờ giao / Treo; Đã giao / Đã hủy chỉ xem.
  - Xóa đơn (mọi trạng thái): CHỈ khi chưa có lần trả nào (kiểm tra lại trong transaction); có thanh toán → ẩn Xóa, ghi "Đơn đã có thanh toán – hãy Hủy thay vì xóa". Xóa kèm dòng bánh + topping trong 1 transaction.
- QUYẾT ĐỊNH ĐÃ CHỐT – TRẠNG THÁI ĐƠN ĐI THEO TRẠNG THÁI ĐỢT (bước 3.6b). Chỉ đụng tới đơn Mới / Chờ giao; đơn Treo / Hủy / Đã giao LUÔN giữ nguyên. Cờ Đơn đặt thêm vẫn theo quy tắc riêng. Hàm thuần trong lib/core/calc/batch_calc.dart (promotesNewOrders, offersDemoteAwaiting, statusWhenAssigned, statusWhenRemoved, statusWhenBatchChanged, isUndeliveredValid, listCodesShort); test: batch_calc_test, batch_repository_test.
  - Đợt Nấu bánh → "Bắt đầu giao": hộp xác nhận ghi "X đơn sẽ chuyển sang Chờ giao"; đồng ý → 1 transaction: đổi trạng thái đợt + mọi đơn MỚI của đợt → Chờ giao.
  - Đơn tạo mới / gom / chọn đợt trong form vào đợt đang "Đang giao" → đơn Mới thành Chờ giao. Form đơn hiện nhãn "Đơn sẽ chuyển …".
  - Lùi đợt Đang giao → Nấu bánh: hộp xác nhận có ô "Chuyển X đơn Chờ giao về Mới" (mặc định chọn). Đơn Đã giao giữ nguyên.
  - Bỏ đơn Chờ giao ra khỏi đợt → đơn về Mới. Đổi đợt trong form = rời đợt cũ rồi gán đợt mới (statusWhenBatchChanged). Sửa đơn KHÔNG đổi đợt thì không đụng cờ / trạng thái (kể cả đợt đã Hoàn thành).
  - Đợt → "Hoàn thành" khi còn đơn hợp lệ chưa Đã giao: hộp cảnh báo liệt kê mã đơn (tối đa 5 + "và N đơn khác"), nút "Vẫn hoàn thành". KHÔNG tự đổi đơn sang Đã giao.

### 4.4 Thanh toán
- Lưu từng lần trả: ngày giờ, số tiền, hình thức (tiền mặt / chuyển khoản), ghi chú, NGƯỜI THU (payments.created_by + created_by_name, migration 0009).
- QUYẾT ĐỊNH ĐÃ CHỐT – THANH TOÁN (bước 3.5):
  - Trạng thái tự tính từ tổng đã trả so với tổng đơn: Chưa trả (0) / Đã cọc (0 < đã trả < tổng) / Đã trả đủ (= tổng) / Trả dư (> tổng – cảnh báo, không chặn). Đơn 0 đ chưa trả gì = Đã trả đủ.
  - KHÔNG cho ghi tiền vượt số còn lại (khi sửa: số còn lại + chính số tiền đang sửa); số tiền phải > 0. KHÔNG ghi tiền MỚI vào đơn Đã hủy (sửa / xóa lần trả cũ vẫn được). Hoàn tiền là nghiệp vụ ngoài app. App chặn trước, repository kiểm tra lại trong transaction.
  - Cọc nhanh 30% / 50%: làm tròn LÊN tới 1.000 đ, không vượt số còn lại.
  - Hình thức mặc định = Tiền mặt (chọn sẵn), đổi sang Chuyển khoản bằng 2 nút to (nút đang chọn tô đậm). Biểu tượng riêng: paymentMethodIcon / paymentMethodColor.
  - Chi tiết đơn: Tổng / Đã trả / Còn lại + nhãn; trả dư → hộp đỏ "Đã trả dư X đ – hoàn tiền ngoài app rồi sửa lại lần trả"; đơn hủy còn tiền đã thu → nhắc "xử lý ngoài app". Nút "Ghi nhận thanh toán" ẩn khi đơn Đã hủy hoặc đã trả đủ. Bấm 1 lần trả → sửa / xóa (có xác nhận).
  - Sửa đơn làm tổng mới thấp hơn số đã trả → cảnh báo khi Lưu (vẫn cho lưu).
  - Hiển thị: dòng đơn có PaymentChip + "Còn X đ"; tab Đơn hàng có hàng chip lọc "Thanh toán: Tất cả / Chưa trả / Đã cọc / Đã trả đủ / Trả dư" (chip Trả dư chỉ hiện khi có ít nhất 1 đơn trả dư; Đã trả đủ KHÔNG gồm trả dư) kết hợp lọc trạng thái + tìm, dòng tóm tắt thêm "· Đã thu Y đ · Còn Z đ", tiêu đề nhóm thêm "còn Z đ"; chi tiết đợt: Đã thu / Còn phải thu (đơn hợp lệ); chi tiết khách: còn phải thu của khách.

### 4.5 Đợt bánh
- Trạng thái: Lên đơn → Nấu bánh → Đang giao → Hoàn thành. Mỗi Đợt có ngày giao dự kiến.
- Đơn thêm vào khi Đợt đã từ "Nấu bánh" trở đi được tự gắn cờ "Đơn đặt thêm" (hiển thị màu cam).
- Bớt đơn: chuyển Treo/Hủy, không xóa cứng.
- Lượt nấu: mỗi Đợt có nhiều lượt nấu, mỗi lượt ghi số lượng từng loại bánh. "Còn thiếu" = tổng đặt (đơn hợp lệ) − tổng đã nấu, theo loại bánh.
- QUYẾT ĐỊNH ĐÃ CHỐT – NẤU BÁNH (bước 4.1): ghi số đã nấu là TÙY CHỌN, chỉ để ước chừng tiến độ; KHÔNG đếm theo biến thể topping; KHÔNG ghi bánh hỏng. Giao diện: xem quy ước "CHI TIẾT ĐỢT – CHẾ ĐỘ NẤU BÁNH".
- Khi Đợt chuyển "Đang giao": chi tiết Đợt chuyển sang CHẾ ĐỘ GIAO BÁNH (thẻ giao theo khách, 2 tab Giao tận nơi / Khách tới lấy, Thu tiền / Đã giao ngay trên thẻ – xem quy ước "CHI TIẾT ĐỢT – CHẾ ĐỘ GIAO BÁNH", bước 3.6d).
- ĐỢT LÀ TRUNG TÂM (bánh tét gom đơn theo Đợt, nấu 2–3 ngày/đợt): danh sách đơn mặc định nhóm theo Đợt.
- QUYẾT ĐỊNH ĐÃ CHỐT – ĐỢT BÁNH (bước 3.3):
  - Đợt CHỈ có: tên, trạng thái, ngày giao dự kiến (không bắt buộc), ghi chú. Không thêm trường khác. Giữ tên gọi "Đơn đặt thêm".
  - Trùng tên đợt chỉ cảnh báo, vẫn cho lưu.
  - Đổi trạng thái bằng nút bước tiếp ("Bắt đầu nấu", "Bắt đầu giao", "Hoàn thành") có xác nhận; được lùi 1 bước (bấm nhầm), có xác nhận.
  - Cờ is_late_addition tính LÚC GÁN: đợt Lên đơn → false; Nấu bánh / Đang giao → true; bỏ khỏi đợt → false; chuyển đợt → tính lại theo đợt mới; sửa đơn không đổi đợt → giữ cờ. Đợt Hoàn thành không nhận đơn (ẩn khỏi danh sách chọn).
  - Lùi Nấu bánh → Lên đơn: hộp xác nhận ghi "Có X đơn đặt thêm sẽ chuyển thành đơn chính"; đồng ý → is_late_addition = false cho MỌI đơn của đợt (1 transaction). Bấm "Bắt đầu nấu" lại: đơn đang có giữ là đơn chính, chỉ đơn gán SAU đó mới là đặt thêm.
  - Lùi Đang giao → Nấu bánh, Hoàn thành → Đang giao, và mọi bước đi tới: giữ nguyên nhãn.
  - Menu ⋮ của mỗi đơn trong chi tiết đợt: "Đổi thành đơn chính" / "Đổi thành đơn đặt thêm" (có xác nhận), "Bỏ khỏi đợt".
  - Gán đơn: "Gom đơn" trong chi tiết đợt (chỉ đơn chưa gán, Mới / Chờ giao) hoặc ô "Đợt bánh" trong form đơn. "Bỏ khỏi đợt": đơn về Chưa gán đợt.
  - Tổng bánh / tiền / nguyên liệu dự kiến của đợt chỉ tính đơn hợp lệ; đơn Treo / Hủy hiện mờ ở cuối.
  - Xóa đợt chỉ khi không còn đơn nào (kể cả Treo / Hủy).
- QUYẾT ĐỊNH ĐÃ CHỐT – KHÁCH CÓ NHIỀU ĐƠN (bước 3.3b): KHÔNG gộp dữ liệu đơn; chỉ gợi ý và nhóm khi hiển thị.
  - Tạo đơn mới (không áp dụng khi sửa): chọn khách đang có đơn chưa giao (Mới / Chờ giao / Treo) → hộp gợi ý liệt kê các đơn đó (mã, đợt, số bánh, trạng thái), 2 nút "Thêm vào đơn cũ" (mở màn SỬA đơn đã chọn) / "Tạo đơn mới". Gợi ý chính = "Thêm vào đơn cũ" nếu có đơn cũ chưa gán đợt hoặc thuộc đợt Lên đơn; ngược lại "Tạo đơn mới" kèm giải thích "Đợt đã bắt đầu nấu – tạo đơn mới để số bánh này được tính là Đơn đặt thêm". Luôn chọn được cả 2.
  - Chi tiết đợt: khách có ≥ 2 đơn hợp lệ trong đợt → 1 dòng nhóm "Tên khách – X đơn · Y bánh · Z đ", bấm để mở / thu; đơn đặt thêm trong nhóm giữ nhãn cam.
  - Màn Gom đơn: đơn cùng khách đứng cạnh nhau, nhãn "Khách có X đơn".
  - Logic: adviseForExistingOrders, canAddToExistingOrder, isPendingOrderStatus, groupKeepingOrder (lib/core/calc/batch_calc.dart).
- QUYẾT ĐỊNH ĐÃ CHỐT – TẠO ĐƠN NGAY TRONG ĐỢT (bước 3.3c):
  - Chi tiết đợt (chưa Hoàn thành): nút "Tạo đơn trong đợt" cạnh "Gom đơn". Màn Gom đơn (route /batches/<id>/assign): nút "Tạo đơn mới" ở trên cùng, kể cả khi danh sách trống.
  - Đường dẫn CHUNG: orderFormLocation() (lib/features/orders/data/order_routes.dart) → /orders/new?batch=<id> hoặc /orders/<id>/edit?batch=<id>. Form mở bằng ?batch= chọn sẵn đợt (vẫn đổi được), lưu xong pop(id) về đúng màn đã mở.
  - Chọn sẵn đợt chỉ cho đơn CHƯA gán đợt và đợt chưa Hoàn thành (resolvePresetBatch); đơn cũ đã thuộc đợt khác giữ nguyên. Cờ Đơn đặt thêm tính lại khi lưu theo trạng thái đợt; form hiện sẵn "Sẽ là Đơn đặt thêm" nếu đợt đang Nấu bánh / Đang giao.
  - Hộp gợi ý đơn cũ khi tạo từ đợt: "Thêm vào đơn cũ" mở màn sửa đơn cũ kèm ?batch= của đợt đang mở.
  - Bộ tính: lib/core/calc/batch_calc.dart (BatchStatus, lateAdditionFor, isValidOrderStatus, summarizeBatch). Test: test/core/calc/batch_calc_test.dart, test/features/batches/batch_repository_test.dart.

### 4.6 Đi chợ & lời lỗ
- Bảng "Cần mua": tổng nguyên liệu theo BOM (bánh + topping) của các đơn hợp lệ trong Đợt.
- Phiếu đi chợ: các dòng nguyên liệu với số lượng mua thực tế + tổng tiền → đơn giá thực tế. Một phiếu gắn được nhiều Đợt; tiền chia cho từng Đợt theo tỷ lệ lượng nguyên liệu cần. Một Đợt có thể có nhiều phiếu (mua bổ sung khi có đơn đặt thêm).
- Không theo dõi tồn kho. Mua dư vẫn tính hết vào chi phí Đợt, hiển thị riêng dòng "Hao hụt / dư" = tiền mua − giá vốn theo công thức.
- Chi phí khác của Đợt: người dùng tự nhập tên + số tiền.
- Lời/lỗ Đợt = doanh thu đơn hợp lệ − tiền đi chợ − chi phí khác. Tách 3 dòng: Đơn chính / Đơn đặt thêm / Tổng (chi phí chia theo giá vốn công thức của từng nhóm).
- QUYẾT ĐỊNH ĐÃ CHỐT – GIAI ĐOẠN 5 (đi chợ & lời lỗ):
  - Doanh thu đợt = tổng giá trị đơn HỢP LỆ (kể cả chưa thu), hiện kèm Đã thu / Còn phải thu.
  - Đi chợ: mở danh sách Cần mua, mua món nào bấm món đó nhập số lượng (ĐƠN VỊ MUA) + tổng tiền. Chạy được offline.
  - Số lượng gợi ý = lượng còn cần quy ra đơn vị mua, LÀM TRÒN LÊN (50,2 kg → 51 kg; 7,3 bó → 8 bó), sửa được.
  - Phiếu gắn nhiều đợt: lượng và tiền của MỖI nguyên liệu chia cho các đợt theo tỷ lệ lượng nguyên liệu đó mỗi đợt cần (theo công thức, chỉ đơn hợp lệ); không đợt nào cần → chia đều. Tiền chia theo phần dư lớn nhất để tổng khớp đúng.
  - Mua dư tính hết vào chi phí (không theo dõi tồn kho). "Còn cần mua" của 1 nhóm đợt = cần − đã mua đã chia cho các đợt đó (mọi phiếu); ≤ 0 → "Đủ".
- QUYẾT ĐỊNH ĐÃ CHỐT – GIÁ VỐN & LỜI / LỖ (bước 5.3):
  - Doanh thu đợt = tổng giá trị đơn HỢP LỆ (tách Đơn chính / Đơn đặt thêm), hiện kèm Đã thu / Còn phải thu.
  - Lời / lỗ đợt = Doanh thu − Tiền đi chợ đã chia cho đợt − Chi phí khác của đợt.
  - Giá vốn công thức (GVCT) của đợt = Σ lượng nguyên liệu cần theo công thức (bánh + topping, bung bán thành phẩm, chỉ đơn hợp lệ) × đơn giá thực tế.
  - Đơn giá thực tế của 1 nguyên liệu cho 1 đợt = tiền đi chợ đã chia cho đợt ÷ lượng đã chia cho đợt (theo đơn vị gốc). Chưa mua cho đợt này → đơn giá lần mua gần nhất của cửa hàng ("giá tạm từ phiếu ngày …"). Chưa từng mua → "Chưa có giá" (liệt kê, KHÔNG tính bằng 0 im lặng).
  - Hao hụt / dư = Tiền đi chợ đã chia − GVCT (dương = mua dư; âm = mua thiếu so với công thức).
  - Tiền đi chợ + Chi phí khác chia cho Đơn chính / Đặt thêm theo tỷ lệ GVCT từng nhóm (tổng khớp đúng, phần lẻ dồn vào Đơn chính); GVCT = 0 → chia theo doanh thu.
  - "Tạm tính" cho tới khi đợt Hoàn thành.

### 4.7 Báo cáo & chia sẻ
- Báo cáo tháng: doanh thu, lợi nhuận, bánh bán chạy.
- Gửi tổng kết nội bộ (đợt, báo cáo tháng) vào nhóm Zalo của chủ quán, dạng chữ, qua menu chia sẻ của máy (xem bước 6.2).
- QUYẾT ĐỊNH ĐÃ CHỐT – GIAI ĐOẠN 6:
  - KHÔNG làm Sổ thu tiền.
  - Chia sẻ DẠNG CHỮ qua menu chia sẻ của máy (miễn phí, KHÔNG dùng API Zalo) – nội dung theo bước 6.2 (chỉ tổng kết nội bộ).
- QUYẾT ĐỊNH ĐÃ CHỐT – GỬI TỔNG KẾT (bước 6.2): KHÔNG gửi gì cho khách. Chỉ gửi bản TỔNG KẾT NỘI BỘ vào nhóm Zalo của chủ quán, dạng chữ, qua menu chia sẻ của máy (không hỗ trợ thì sao chép + báo "Đã sao chép – dán vào Zalo"). Tin nhắn KHÔNG dùng emoji, tiền dạng "1.500.000 đ", ngày tiếng Việt (vn_date). Đầu tin "TỔNG KẾT ĐỢT: {tên} ({trạng thái})" + ngày giao dự kiến (nếu có); cuối tin "Tạo lúc: …". Lời / lỗ đợt chưa Hoàn thành ghi "(tạm tính)".
- QUYẾT ĐỊNH ĐÃ CHỐT – BÁO CÁO THÁNG (bước 6.1):
  - Doanh thu và lời / lỗ tính THEO ĐỢT (cộng kết quả lời / lỗ từng đợt, cùng cách tính 4.6).
  - Đợt thuộc tháng của NGÀY GIAO DỰ KIẾN; không có thì theo NGÀY HOÀN THÀNH (batches.completed_at, giờ Việt Nam); chưa có cả hai → nhóm "Chưa xác định tháng".
  - Đợt chưa Hoàn thành vẫn vào báo cáo tháng, ghi "Tạm tính".

## 5. Giao diện chính (4 tab)
Đơn hàng | Đợt bánh | Khách hàng | Menu & Cài đặt (bánh, nguyên liệu, công thức, topping, cửa hàng, thành viên).

## 6. Lộ trình
0. Chuẩn bị (Git, GitHub, file này) ✅ XONG
1. Nền móng: Supabase + PowerSync, đăng nhập, cửa hàng, duyệt thành viên. Làm bản thử offline trên Safari & Chrome trước.
   ✅ HOÀN THÀNH (khung 4 tab, đã dọn bản thử, đã chạy 0003, đã test điện thoại thật).
2. Danh mục ✅ XONG PHẦN CODE (2.1 Khách hàng, 2.2 Nguyên liệu, 2.3 Bánh + công thức, 2.3b Vật tư + bán thành phẩm + bộ tính công thức, 2.4 Topping, ô số VnNumberField).
   ← ĐANG LÀM bước 2.5: test tổng Giai đoạn 2 trên điện thoại.
3. Đơn hàng + Đợt bánh + thanh toán (đổi lộ trình: Đợt là trung tâm) ✅ HOÀN THÀNH (migration 0006–0010 đã chạy, đã test tổng).
   - 3.2 Tạo / sửa đơn ✅ XONG (đã test, đã chạy 0006).
   - 3.3 Đợt bánh cơ bản ✅ XONG. 3.3b Khách có nhiều đơn ✅ XONG. 3.3c Tạo đơn ngay trong Đợt ✅ XONG. 3.3d Gọn bảng + Nguyên liệu chính (ghim) ✅ XONG (đã chạy 0007).
   - 3.4 Danh sách đơn (mặc định nhóm theo Đợt + nhóm "Chưa gán đợt") + màu đợt ✅ XONG (đã chạy 0008).
   - 3.5 Thanh toán ✅ XONG (đã chạy 0009).
   - 3.6 Trạng thái đơn (Treo / Hủy / Đã giao, xóa đơn) ✅ XONG (đã chạy 0010). 3.6b Trạng thái đơn đi theo đợt ✅ XONG. 3.6c Sửa trang trắng chi tiết đợt + lọc nhanh + màu dòng theo thanh toán + bỏ mã đơn trên dòng ✅ XONG. 3.6d Chế độ giao bánh ✅ XONG.
   - 3.7 Test tổng Giai đoạn 3 ✅ XONG.
4. Nấu bánh ✅ HOÀN THÀNH
   - 4.1 Chế độ nấu bánh trong chi tiết đợt (Bánh cần nấu + Đã nấu / Còn thiếu, lượt nấu tùy chọn) ✅ XONG (đã test; nút khung thu gọn dùng chung).
   - 4.2 Test tổng Giai đoạn 4 ✅ XONG.
5. Đi chợ + lời lỗ ✅ HOÀN THÀNH
   - 5.1 Phiếu đi chợ ✅ XONG (đã test).
   - 5.2 Chi phí khác ✅ XONG (đã test).
   - 5.3 Giá vốn & Lời/lỗ ✅ XONG (đã test).
   - 5.4 Test tổng Giai đoạn 5 ✅ XONG.
6. Báo cáo + chia sẻ Zalo ← ĐANG LÀM
   - 6.1 Báo cáo tháng ✅ XONG (đã test, đã chạy 0011).
   - 6.2 Gửi tổng kết nội bộ vào nhóm Zalo của chủ quán (tổng kết đợt, báo cáo tháng; dạng chữ, không gửi cho khách) ✅ XONG (đã test trên điện thoại).
   - 6.3 Test tổng Giai đoạn 6 ← ĐANG LÀM.
7. Kiểm thử + đưa web lên mạng
8. (Tùy chọn) Lên đơn từ tin nhắn Zalo

## 7. Việc phải làm trước khi dùng thật (Giai đoạn 7)
1. Xem lại gói PowerSync: gói Free tự TẮT instance nếu lâu không dùng → cân nhắc gói trả phí hoặc cách giữ instance hoạt động.
2. Hướng dẫn nhân viên dùng bộ gõ Unikey / EVKey trên Windows (bộ gõ khác dễ lỗi khi gõ tiếng Việt trên web).
3. Khi thanh trạng thái báo "Mất kết nối" / "Không kết nối được máy chủ đồng bộ" kéo dài: vào PowerSync Dashboard → Health → Redeploy.

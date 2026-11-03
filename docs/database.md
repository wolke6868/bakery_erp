# Database của Bakery ERP

Tài liệu này giải thích database chính, viết cho người không chuyên code.
- File tạo database: `supabase/migrations/0001_init_schema.sql`, các thay đổi sau đó: `0002` … `0010` (cùng thư mục, chạy theo thứ tự số).
- File đồng bộ PowerSync: `powersync/sync-streams.yaml` (dùng `SELECT *` nên cột mới tự đồng bộ, không cần deploy lại khi chỉ thêm cột).
- Schema trên máy (PowerSync): `lib/core/data/app_schema.dart` – thêm cột trên server thì phải thêm ở đây.

| Migration | Thay đổi |
|---|---|
| 0006 | `orders.due_time` – giờ hẹn |
| 0007 | `ingredients.is_pinned` – Nguyên liệu chính (ghim) |
| 0008 | `batches.color_index` – màu đợt |
| 0009 | `payments.created_by`, `payments.created_by_name` – người thu tiền |
| 0010 | `orders.delivered_at` – thời điểm giao; `orders.status_note` – lý do Treo / Hủy |

## 1. Quy ước chung

| Quy ước | Nghĩa là |
|---|---|
| Mỗi bảng có 1 cột `id` kiểu UUID | Mã định danh ngẫu nhiên, app tự tạo được ngay trên máy khi mất mạng. PowerSync bắt buộc mỗi bảng có đúng 1 cột khóa tên `id`. |
| `created_at`, `updated_at` | Thời điểm tạo và sửa lần cuối. `updated_at` do server tự cập nhật. |
| Mọi bảng nghiệp vụ có `store_id` | Biết ngay dòng đó thuộc cửa hàng nào, nên việc phân quyền và đồng bộ rất đơn giản. Kể cả bảng con (ví dụ dòng bánh trong đơn) cũng có. |
| Trạng thái là chữ (`'new'`, `'cooking'`…) + kiểm tra danh sách hợp lệ | Dễ thêm trạng thái mới sau này, PowerSync xử lý dễ hơn kiểu enum. |
| Tiền là số nguyên (`bigint`) | VND không có số lẻ. Không bao giờ bị sai số làm tròn. |
| Số lượng nguyên liệu là `numeric(12,3)` | Xem mục 4.1. |
| Danh mục có `is_active` | Khách, bánh, nguyên liệu, topping không xóa hẳn mà "ngừng dùng". |
| Lưu "ảnh chụp" tên + giá | Dòng đơn lưu lại tên và giá lúc đặt. Sau này đổi bảng giá thì đơn cũ vẫn đúng. |

## 2. Các bảng

### Người dùng & cửa hàng
- **profiles** – Hồ sơ người dùng (tên hiển thị). Tự tạo khi có người đăng ký.
- **stores** – Cửa hàng: tên + mã 6 ký tự (chữ hoa + số) để nhân viên xin vào.
- **store_members** – Ai thuộc cửa hàng nào, vai trò (chủ quán / nhân viên), trạng thái (chờ duyệt / đã duyệt / từ chối / đã cho nghỉ). Lưu sẵn tên cửa hàng (`store_name`) lúc gửi yêu cầu để người đang chờ duyệt vẫn thấy tên. Một người có thể ở nhiều cửa hàng.

### Danh mục
- **customers** – Khách hàng: tên, SĐT, địa chỉ, ghi chú.
- **ingredients** – Nguyên liệu, gồm 3 loại (cột `kind`): **Nguyên liệu** (`raw`), **Vật tư** (`packaging`: lá chuối, dây buộc, hộp…), **Bán thành phẩm** (`semi`: nếp xào, nhân đậu…). Nguyên liệu / Vật tư có 2 đơn vị: đơn vị gốc dùng trong công thức (g, ml, quả) và đơn vị khi mua (kg, hộp), kèm hệ số quy đổi (1 kg = 1000 g). Bán thành phẩm không mua ngoài chợ nên không có đơn vị mua / hệ số, thay vào đó có `batch_yield` = 1 mẻ ra bao nhiêu (theo đơn vị gốc). `is_pinned` = Nguyên liệu chính (xem 4.15).
- **semi_components** – Công thức 1 MẺ của bán thành phẩm: cần bao nhiêu nguyên liệu / vật tư (theo đơn vị gốc của từng thứ). Chỉ 1 cấp: thành phần không được là bán thành phẩm, không được là chính nó.
- **products** – Bánh: tên, giá bán, mô tả.
- **product_ingredients** – Công thức: 1 cái bánh cần bao nhiêu nguyên liệu (tính theo đơn vị gốc).
- **toppings** – Topping: tên, giá cộng thêm.
- **topping_ingredients** – Công thức của topping: 1 phần topping tốn bao nhiêu nguyên liệu.

### Đơn hàng
- **orders** – Đơn hàng: mã đơn `DH-YYMMDD-XXX`, khách, Đợt (có thể chưa có), trạng thái, giao/tự lấy, địa chỉ giao, người giao, ngày hẹn (`due_date`) + giờ hẹn (`due_time`, "HH:mm" giờ Việt Nam), ghi chú, cờ "đơn đặt thêm", người tạo (`created_by` + `created_by_name`), thời điểm giao (`delivered_at`), lý do Treo / Hủy (`status_note`).
- **order_items** – Các dòng bánh trong đơn: bánh gốc, tên + giá lúc đặt (giá sửa được), số lượng, ghi chú.
- **order_item_toppings** – Topping của từng dòng bánh: tên + giá lúc đặt, số phần cho mỗi bánh.
- **payments** – Từng lần khách trả tiền: thời điểm trả (`paid_at`), số tiền (luôn > 0, hoàn tiền xử lý ngoài app), tiền mặt/chuyển khoản, ghi chú, người thu (`created_by` + `created_by_name`). Xem 4.14.

### Đợt bánh & nấu
- **batches** – Đợt bánh: tên, trạng thái (Lên đơn → Nấu bánh → Đang giao → Hoàn thành), ngày giao dự kiến, ghi chú, màu (`color_index`, xem 4.16), thời điểm Hoàn thành (`completed_at`, xem 4.19).
- **cooking_rounds** – Các lượt nấu của một Đợt (lượt số mấy, lúc nào).
- **cooking_round_items** – Mỗi lượt nấu ra bao nhiêu cái của từng loại bánh.

### Đi chợ & chi phí
- **purchases** – Phiếu đi chợ: ngày mua, ghi chú.
- **purchase_items** – Từng dòng trong phiếu: nguyên liệu, số lượng (theo đơn vị mua), hệ số quy đổi lúc mua, tổng tiền.
- **purchase_batches** – Phiếu đi chợ này dùng cho những Đợt nào (1 phiếu có thể gắn nhiều Đợt).
- **batch_expenses** – Chi phí khác của Đợt (gas, hộp, ship nguyên liệu…): tên + số tiền.

## 3. Sơ đồ quan hệ

`||--o{` nghĩa là "một … có nhiều …". Để sơ đồ gọn, không vẽ `store_id` (bảng nào cũng có).

```mermaid
erDiagram
  profiles ||--o{ store_members : "là thành viên"
  stores ||--o{ store_members : "có"

  customers ||--o{ orders : "đặt"
  batches ||--o{ orders : "gom"
  orders ||--o{ order_items : "gồm"
  order_items ||--o{ order_item_toppings : "kèm"
  orders ||--o{ payments : "được trả"

  products ||--o{ order_items : "là bánh gốc"
  toppings ||--o{ order_item_toppings : "là topping"

  products ||--o{ product_ingredients : "công thức"
  ingredients ||--o{ product_ingredients : "dùng trong"
  toppings ||--o{ topping_ingredients : "công thức"
  ingredients ||--o{ topping_ingredients : "dùng trong"
  ingredients ||--o{ semi_components : "là bán thành phẩm (semi_id)"
  ingredients ||--o{ semi_components : "là thành phần (component_id)"

  batches ||--o{ cooking_rounds : "có lượt nấu"
  cooking_rounds ||--o{ cooking_round_items : "nấu ra"
  products ||--o{ cooking_round_items : "loại bánh"

  purchases ||--o{ purchase_items : "gồm"
  ingredients ||--o{ purchase_items : "mua"
  purchases ||--o{ purchase_batches : "chia cho"
  batches ||--o{ purchase_batches : "nhận"
  batches ||--o{ batch_expenses : "chi phí khác"
```

## 4. Các quyết định thiết kế và lý do

### 4.1 Số lượng nguyên liệu: `numeric(12,3)` trên server, đổi sang số thực khi đồng bộ
- Trên server dùng `numeric(12,3)`: lưu chính xác tuyệt đối, tối đa 3 số lẻ (0,001 kg = 1 g là đủ cho tiệm bánh).
- PowerSync chuyển `numeric` thành **chữ** trên máy, vì SQLite không có kiểu số thập phân chính xác. Nếu để vậy, app khó cộng trừ.
- Vì vậy file đồng bộ đổi các cột này sang **số thực** (`CAST(... AS REAL)`). App cộng trừ trực tiếp được. Sai số chỉ ở khoảng chữ số thứ 15, không ảnh hưởng vì khi hiển thị sẽ làm tròn 3 số lẻ.
- Khi app gửi lên, server tự làm tròn về 3 số lẻ.
- Tiền KHÔNG dùng cách này mà dùng số nguyên, để luôn đúng tuyệt đối.

### 4.2 Đơn vị mua và quy đổi
- Công thức tính theo **đơn vị gốc** (g, ml, quả). Đi chợ nhập theo **đơn vị mua** (kg, hộp).
- `purchase_factor` = 1 đơn vị mua bằng bao nhiêu đơn vị gốc.
- Phiếu đi chợ lưu lại hệ số lúc mua. Sau này sửa hệ số của nguyên liệu thì phiếu cũ vẫn đúng.
- Lượng gốc đã mua = `quantity × purchase_factor`. Đơn giá thực tế cho 1 đơn vị gốc = `total_price ÷ lượng gốc`.

### 4.3 Mã đơn tạo được khi offline
- App tự tạo mã `DH-YYMMDD-XXX`, với XXX là 3 ký tự ngẫu nhiên (bỏ các ký tự dễ nhầm như 0/O, 1/I).
- Hai máy offline có thể vô tình tạo trùng mã. Khi đó server **tự đổi** 3 ký tự cuối thay vì báo lỗi, rồi đồng bộ mã mới về máy. Nhờ vậy không mất đơn.
- Không dùng số thứ tự (001, 002…), vì hai máy offline sẽ luôn trùng số.

### 4.4 Dòng con luôn cùng cửa hàng với dòng cha
- Bảng con tham chiếu cha bằng cặp (mã cha, `store_id`). Database tự chặn trường hợp lỗi như "dòng bánh của cửa hàng A nằm trong đơn của cửa hàng B".

### 4.5 Xóa
- **Xóa đơn** thì tự xóa theo dòng bánh, topping và các lần trả tiền (server cascade). Nhưng **app chỉ cho xóa đơn chưa có lần trả nào** (kiểm tra lại trong transaction); đơn đã có thanh toán thì phải **Hủy** thay vì xóa. App xóa dòng bánh + topping + đơn trong 1 transaction.
- **Xóa phiếu đi chợ** thì tự xóa các dòng mua và liên kết Đợt.
- **Xóa Đợt** thì tự xóa lượt nấu, chi phí khác và liên kết phiếu. Nhưng nếu Đợt **còn đơn** thì không cho xóa: phải chuyển đơn ra trước.
- **Danh mục đang được dùng** (bánh đã có trong đơn, nguyên liệu đã có trong công thức hoặc phiếu mua, khách đã có đơn) thì không cho xóa. Hãy dùng "ngừng dùng" (`is_active = false`).
- Lưu ý offline: nếu trên máy lỡ xóa một danh mục đang dùng, server từ chối. Lần đồng bộ sau, dòng đó tự hiện lại trên máy, và app báo cho người dùng (xem 4.11).

### 4.6 Không lưu những gì tính được
- **Tổng tiền đơn** = Σ dòng bánh × (giá bánh + Σ giá topping × số phần) — app tự tính. Ví dụ: dòng 3 bánh, mỗi bánh 2 phần topping X → tiền topping = giá X × 2 × 3.
- **Đơn hợp lệ** = đơn KHÔNG ở trạng thái Treo (`on_hold`) hoặc Hủy (`cancelled`). Chỉ đơn hợp lệ được tính vào Cần mua, Còn thiếu, doanh thu, lời/lỗ.
- **Trạng thái thanh toán** (Chưa trả / Đã cọc / Đã trả đủ / Trả dư): app so tổng đã trả với tổng tiền đơn (xem 4.14).
- **Bảng "Còn thiếu", "Cần mua", lời/lỗ, chia tiền phiếu theo Đợt**: app tự tính từ dữ liệu.
- Lý do: lưu sẵn những con số này rất dễ bị lệch khi nhiều máy sửa offline cùng lúc.

### 4.7 Cờ "Đơn đặt thêm" (`orders.is_late_addition`)
- App tính cờ **lúc gán** đơn vào Đợt, trên máy (chạy được khi offline):
  - gán vào Đợt đang **Lên đơn** → `false` (đơn chính);
  - gán vào Đợt đang **Nấu bánh / Đang giao** → `true` (đơn đặt thêm);
  - Đợt **Hoàn thành** không nhận đơn;
  - bỏ đơn khỏi Đợt → `false`; chuyển sang Đợt khác → tính lại theo Đợt mới; sửa đơn mà không đổi Đợt → giữ cờ cũ.
- Đổi trạng thái Đợt KHÔNG đổi cờ, **trừ một trường hợp**: lùi Nấu bánh → Lên đơn thì MỌI đơn của Đợt thành đơn chính (1 transaction). Bấm "Bắt đầu nấu" lại thì chỉ đơn gán sau đó mới là đặt thêm.
- Người dùng đổi tay được từng đơn (Đổi thành đơn chính / đơn đặt thêm) trong chi tiết Đợt.
- Đổi trạng thái ĐƠN (Treo / Hủy / Khôi phục…) không đổi cờ và không đổi gán Đợt.
- Bộ tính: `lib/core/calc/batch_calc.dart` (`lateAdditionFor`, `clearsLateFlags`).

### 4.8 Bảo mật (RLS)
- Hàm `is_approved_member(store_id)` trả lời câu hỏi "người đang đăng nhập có phải thành viên **đã duyệt** của cửa hàng này không".
- Bảng nghiệp vụ: thành viên đã duyệt được đọc, thêm, sửa, xóa.
- `stores`: thành viên đã duyệt được xem; chỉ chủ quán đổi được tên.
- `store_members`:
  - Ai cũng xem được dòng của chính mình, kể cả khi đang chờ duyệt hoặc đã bị cho nghỉ.
  - Thành viên đã duyệt xem được toàn bộ thành viên của cửa hàng.
  - Chỉ chủ quán được đổi trạng thái (duyệt / từ chối / cho nghỉ), và không đổi được dòng của chủ quán. Vì vậy chủ quán không tự cho nghỉ chính mình.
- `profiles`: chỉ xem và sửa tên của chính mình.
- Tạo cửa hàng và xin tham gia **chỉ qua hàm** (`create_store`, `request_join_store`), và **cần có mạng**.

### 4.9 Trạng thái thành viên

```mermaid
stateDiagram-v2
  [*] --> pending: nhập mã xin vào
  pending --> approved: chủ quán duyệt
  pending --> rejected: chủ quán từ chối
  approved --> removed: chủ quán cho nghỉ
  rejected --> pending: nhập mã xin vào lại
  removed --> pending: nhập mã xin vào lại
```

- Database tự chặn mọi bước đổi trạng thái khác (ví dụ không thể đổi thẳng từ "từ chối" sang "đã duyệt").
- Người bị cho nghỉ (`removed`) **mất quyền ngay**: không đọc/ghi được nữa, và PowerSync tự xóa dữ liệu cửa hàng đó khỏi máy họ. Họ chỉ còn thấy dòng thành viên của chính mình (để app hiện "Đã nghỉ").
- Chủ quán tạo cửa hàng là `approved` ngay. Chuyển quyền chủ quán: chưa làm.

### 4.10 Đồng bộ (PowerSync)
- Mỗi người nhận được:
  - (1) hồ sơ và các dòng thành viên của mình;
  - (2) toàn bộ dữ liệu của các cửa hàng mình đã được duyệt.
- Mọi bảng của một cửa hàng gom chung 1 luồng đồng bộ. Mỗi cửa hàng chỉ tốn 1 "bucket", PowerSync có giới hạn số bucket cho mỗi người.
- Xung đột: bản ghi sửa sau cùng thắng (mặc định của PowerSync).
- Publication `powersync` đã tạo kiểu FOR ALL TABLES, nên bảng mới tự được đồng bộ, không cần lệnh thêm.

### 4.11 Thay đổi bị server từ chối
- Khi đồng bộ, nếu server từ chối một thay đổi (sai dữ liệu, xóa danh mục đang dùng, không có quyền…), app **không được bỏ qua im lặng**.
- App phải ghi thay đổi đó vào một bảng chỉ lưu trên máy (local-only), và hiện cảnh báo cho người dùng biết thay đổi nào bị từ chối và vì sao. Đã làm: bảng chỉ lưu trên máy `sync_rejections`, hiện trong mục "Thay đổi không lưu được".
- Giao diện phải chặn trước các thao tác chắc chắn bị từ chối, ví dụ xóa danh mục đang được dùng thì gợi ý "Ngừng dùng".

### 4.12 Loại nguyên liệu và bán thành phẩm (migration 0005)
- `ingredients.kind`: `raw` (Nguyên liệu) / `packaging` (Vật tư) / `semi` (Bán thành phẩm), mặc định `raw`.
- **Vật tư** nằm chung trong công thức bánh (tính số lượng cần mua + giá vốn), nhưng danh sách đi chợ và báo cáo tách nhóm Nguyên liệu / Vật tư.
- **Bán thành phẩm**:
  - không có `purchase_unit` / `purchase_factor` (để trống), bắt buộc `batch_yield` > 0;
  - công thức theo MẺ nằm ở bảng `semi_components` (`semi_id`, `component_id`, `quantity` cho 1 mẻ);
  - bánh dùng bán thành phẩm như nguyên liệu bình thường (định lượng cho 1 bánh); khi tính, app bung ra nguyên liệu thô theo tỷ lệ lượng cần ÷ `batch_yield` (bộ tính `lib/core/calc/`).
- **Database tự chặn** (trigger, mã lỗi riêng để app giải thích bằng tiếng Việt):
  - `BK001` – công thức mẻ gắn cho thứ không phải bán thành phẩm;
  - `BK002` – thành phần là bán thành phẩm (không cho lồng) – kể cả tự chứa chính nó;
  - `BK003` – bán thành phẩm trong phiếu đi chợ;
  - `BK004` – đổi loại nguyên liệu làm sai dữ liệu đang có (ví dụ đang là thành phần của bán thành phẩm khác mà đổi thành bán thành phẩm).
- **Xóa bán thành phẩm** thì xóa luôn công thức mẻ của nó (cascade). Thành phần đang nằm trong công thức mẻ thì không xóa được.
- `quantity` và `batch_yield` là `numeric(12,3)` trên server, đổi sang số thực khi đồng bộ (như 4.1).

### 4.13 Trạng thái đơn và giờ hẹn (migration 0006, 0010)
- **Giờ hẹn** `due_time`: chữ "HH:mm" theo giờ Việt Nam (00:00 – 23:59, database kiểm tra dạng). Không bắt buộc; có giờ thì phải có ngày hẹn.
- **Chuyển trạng thái** chỉ theo bảng dưới (app chỉ hiện nút hợp lệ, kiểm tra lại trong transaction vì trạng thái có thể vừa đổi ở máy khác). Bảng nằm trong hàm thuần `lib/core/calc/order_status_flow.dart`.

```mermaid
stateDiagram-v2
  [*] --> new: tạo đơn
  new --> awaiting_delivery: Chuyển Chờ giao
  new --> on_hold: Treo
  new --> cancelled: Hủy
  awaiting_delivery --> delivered: Đã giao
  awaiting_delivery --> on_hold: Treo
  awaiting_delivery --> cancelled: Hủy
  awaiting_delivery --> new: Về Mới
  delivered --> awaiting_delivery: Hoàn tác
  on_hold --> new: Mở lại
  on_hold --> cancelled: Hủy
  cancelled --> new: Khôi phục
```

- `delivered_at`: ghi khi chuyển "Đã giao" (mặc định bây giờ, sửa được), xóa khi Hoàn tác. Lưu UTC, hiển thị giờ Việt Nam.
- `status_note`: lý do Treo / Hủy (không bắt buộc); trạng thái khác thì xóa.
- **Đơn hợp lệ** = không Treo / Hủy. Đơn Treo / Hủy KHÔNG tính vào mọi tổng (số bánh, tiền, còn phải thu, nguyên liệu); trong Đợt vẫn giữ gán Đợt, hiện mờ ở cuối.
- **Sửa đơn**: Mới / Chờ giao / Treo. Đã giao / Đã hủy chỉ xem.
- **Trạng thái đơn đi theo trạng thái Đợt** (bước 3.6b) – chỉ đụng tới đơn Mới / Chờ giao, đơn Treo / Hủy / Đã giao luôn giữ nguyên:
  - Đợt Nấu bánh → Đang giao: mọi đơn Mới của Đợt → Chờ giao (cùng 1 transaction với đổi trạng thái Đợt).
  - Đơn tạo mới / gom / chọn vào Đợt đang Đang giao: Mới → Chờ giao.
  - Lùi Đợt Đang giao → Nấu bánh: hỏi có chuyển các đơn Chờ giao về Mới không (mặc định có).
  - Bỏ đơn Chờ giao ra khỏi Đợt: về Mới. Đổi Đợt = rời Đợt cũ rồi vào Đợt mới.
  - Đợt → Hoàn thành khi còn đơn Mới / Chờ giao: chỉ cảnh báo (liệt kê mã đơn), KHÔNG tự đổi đơn sang Đã giao.

### 4.14 Thanh toán (migration 0009)
- Mỗi lần trả lưu **người thu** (`created_by` mặc định `auth.uid()`, `created_by_name` lưu sẵn tên để hiện khi offline). Sửa lần trả không đổi người thu ban đầu.
- **Trạng thái thanh toán** (app tự tính, không lưu): Chưa trả (đã trả = 0) / Đã cọc (0 < đã trả < tổng) / Đã trả đủ (= tổng) / Trả dư (> tổng – cảnh báo, không chặn). Đơn 0 đ chưa trả gì = Đã trả đủ.
- **Chặn**: số tiền phải > 0 và không vượt số còn lại (khi sửa: số còn lại + chính số tiền đang sửa); không ghi tiền MỚI vào đơn Đã hủy (sửa / xóa lần trả cũ vẫn được). App chặn trước, rồi kiểm tra lại trong transaction. Hoàn tiền là nghiệp vụ ngoài app.
- Trả dư vẫn có thể xảy ra (2 máy offline cùng thu, hoặc sửa đơn làm tổng giảm) → app hiện cảnh báo đỏ, người dùng hoàn tiền ngoài app rồi sửa lại lần trả.
- **Còn phải thu** của đơn = tổng − đã trả, nhưng = 0 với đơn Treo / Hủy và khi trả dư. "Đã thu" thì tính mọi đơn (tiền thật đã nhận).
- Bộ tính: `lib/core/calc/order_calc.dart` (`paymentStatusOf`, `depositAmount` – cọc theo %, làm tròn lên 1.000 đ, `maxPayment`, `validatePaymentAmount`).
- **Thu đủ tất cả** (chế độ giao bánh, 1 khách nhiều đơn): tạo 1 lần trả cho MỖI đơn còn nợ, đúng số còn lại, trong 1 transaction; bỏ qua đơn Treo / Hủy / đã đủ; ghi chú "Thu đủ khi giao".
- **Hiển thị**: trong chi tiết Đợt, nền cả dòng đơn / thẻ giao theo trạng thái thanh toán (Chưa trả xám nhạt · Đã cọc vàng nhạt · Đã trả đủ xanh lá nhạt · Trả dư đỏ nhạt); tab Đơn hàng giữ màu theo Đợt.

### 4.15 Nguyên liệu chính – ghim (migration 0007)
- `ingredients.is_pinned` (mặc định `false`): chỉ có ý nghĩa với Nguyên liệu / Vật tư (app để `false` cho Bán thành phẩm).
- Chỉ ảnh hưởng hiển thị: trong mọi bảng tổng nguyên liệu (Nguyên liệu dự kiến của Đợt, Thử tính, sau này Đi chợ / Báo cáo) nguyên liệu ghim đứng đầu và in đậm, còn lại theo tên tiếng Việt.

### 4.16 Màu đợt (migration 0008)
- `batches.color_index`: số thứ tự màu trong bảng màu pastel của app (`lib/core/theme/batch_palette.dart`), null được.
- Người dùng KHÔNG chọn màu. Tạo đợt mới: app chọn ngẫu nhiên 1 màu chưa được dùng bởi các Đợt chưa Hoàn thành; hết màu trống thì ngẫu nhiên trong các màu ít dùng nhất.
- Đợt cũ `color_index` null: app hiện màu suy ra ổn định từ `id` (không ghi vào database, kể cả khi sửa Đợt).

### 4.17 Chế độ giao bánh (bước 3.6d – không đổi cấu trúc database)
- Khi Đợt **Đang giao**, chi tiết Đợt chuyển sang bố cục giao bánh; Đợt **Hoàn thành** dùng cùng bố cục ở chế độ chỉ xem (vẫn thu tiền được).
- **Thẻ giao** = các đơn hợp lệ của 1 khách cùng hình thức nhận (gom khi hiển thị, KHÔNG gộp dữ liệu đơn). Tiến độ "Đã giao X/Y đơn · Đã thu A / B đ" chỉ tính đơn hợp lệ.
- **Đã giao** cả thẻ: mọi đơn **Chờ giao** của thẻ → Đã giao, ghi cùng `delivered_at`, trong 1 transaction (đơn ở trạng thái khác bỏ qua). **Hoàn tác giao** cả thẻ: các đơn Đã giao → Chờ giao, xóa `delivered_at`, 1 transaction. Đều đi qua bảng chuyển trạng thái ở 4.13.
- Còn nợ khi bấm Đã giao → app hỏi trước (ghi nhận thanh toán / vẫn giao); KHÔNG tự ghi tiền.

### 4.18 Giá vốn & lời / lỗ (bước 5.3 – không đổi cấu trúc database)
- KHÔNG lưu giá vốn, hao hụt hay lời / lỗ (theo 4.6): app tự tính từ đơn hàng, công thức, `purchase_items` / `purchase_batches` và `batch_expenses` (hàm thuần `lib/core/calc/profit_calc.dart`).
- **Doanh thu đợt** = tổng giá trị đơn hợp lệ (tách Đơn chính / Đơn đặt thêm theo `orders.is_late_addition`), kèm Đã thu / Còn phải thu.
- **Lời / lỗ đợt** = Doanh thu − Tiền đi chợ đã chia cho đợt − Chi phí khác của đợt.
- **Đơn giá thực tế** (cho 1 đơn vị gốc) của 1 nguyên liệu cho 1 đợt = tiền đi chợ đã chia cho đợt ÷ lượng gốc đã chia cho đợt (phiếu chung nhiều đợt chia theo lượng cần – xem 4.2 và quy tắc đi chợ). Chưa mua cho đợt → đơn giá lần mua gần nhất của cửa hàng (`purchases.purchased_at` mới nhất, "giá tạm"). Chưa từng mua → "Chưa có giá": liệt kê cảnh báo, không tính bằng 0 im lặng.
- **Giá vốn công thức (GVCT)** = Σ lượng cần theo công thức (bánh + topping, bung bán thành phẩm, chỉ đơn hợp lệ) × đơn giá thực tế.
- **Hao hụt / dư** = Tiền đi chợ đã chia − GVCT (dương = mua dư, âm = mua thiếu so với công thức). Không theo dõi tồn kho.
- Tiền đi chợ + chi phí khác chia cho Đơn chính / Đặt thêm theo tỷ lệ GVCT từng nhóm (tổng khớp đúng, phần lẻ vào Đơn chính); GVCT = 0 → theo doanh thu.
- Số liệu là "Tạm tính" cho tới khi đợt Hoàn thành.
- Giá vốn ước tính ở chi tiết Bánh / Topping dùng đơn giá lần mua gần nhất.

### 4.19 Báo cáo tháng – `batches.completed_at` (migration 0011)
- `completed_at timestamptz` (null được): app ghi thời điểm khi đợt chuyển sang **Hoàn thành** (bấm lại khi đã Hoàn thành thì giữ), xóa (null) khi lùi khỏi Hoàn thành. Migration điền sẵn cho các đợt đang Hoàn thành bằng `updated_at`.
- Báo cáo tháng tính doanh thu và lời / lỗ **theo đợt** (cộng kết quả 4.18 của từng đợt). Đợt thuộc tháng của **ngày giao dự kiến**; không có thì theo **ngày Hoàn thành** (đổi sang giờ Việt Nam, UTC+7); chưa có cả hai → nhóm "Chưa xác định tháng".
- Đợt chưa Hoàn thành vẫn vào báo cáo, ghi "Tạm tính". Không lưu số liệu báo cáo (tính trên máy).

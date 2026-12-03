# AHL — Rà soát yêu cầu đối chiếu Giá AHL / Giá ANCO

**Ngày:** 2026-11-23  
**Trạng thái:** REVIEW COMPLETE — chưa sửa nghiệp vụ production  
**Nguồn kiểm tra:** Azure DevOps `AnHiepLuc/master` SHA `611b03943449c0396e75c830e9ac3e137cf5adda`; AHL SQL read-only (biến DB hiện trỏ đến bản sao, không khẳng định đồng nhất production); ANCO Trading `ngocnhanvo/ancotrading/master`.

## 1. Yêu cầu nghiệp vụ (theo email và xác nhận khách)

1. Cột **Giá AHL** trở lại nguồn bảng giá bán AHL dành cho khách ANCO Trading.
2. Bổ sung cột **Giá ANCO** lấy giá được chuyển sang cùng đơn hàng ANCO, không thay thế nguyên dữ liệu giá lịch sử.
3. Đối chiếu hai giá theo từng dòng hàng; không có giá hoặc chênh lệch phải cảnh báo màu đỏ.
4. Chặn tiếp nhận/triển khai nếu mã hàng không có đơn giá hoặc đơn giá bằng 0 (cần xác nhận chặn một hay cả hai nguồn giá).
5. **Chênh lệch giá** chỉ cảnh báo; nội dung email không yêu cầu chặn vì giá khác nhau.

## 2. Những gì đã xác nhận trực tiếp từ source / metadata SQL

- AHL có `md_banggia`, `md_giasanpham`, và bảng đồng bộ riêng `md_banggia_ancotrading`, `md_phienbangia_ancotrading`, `md_giasanpham_ancotrading`.
- Bảng `c_dongdsdh` **đã có** `gianhap`, `giachuan`, `giadoichieu`, `chenhlechgia`; chưa được phép kết luận cần ALTER TABLE.
- `eman_ver3/Controller/PublicFunction/API_GuiNhanDonHang.ashx`, method `NhanDonHang` (khoảng dòng 134): tạo dữ liệu `c_dongdsdh`, gán `gianhap` (dòng 223) và `giachuan` (224) từ dữ liệu đầu vào.
- `eman_ver3/Controller/JQGridModify/JQGridMD_00_TatCaDonHangModify.ashx`, `CA01DSAncotradingMD00DSDHJQGS_MD00TatCaDonHang` (dòng 320): mở kết nối `connectString_Anco` (331) và lấy `dddsh.gianhap` (347) trong truy vấn đọc dòng đơn.
- `eman_ver3/Controller/JQGridModify/JQGridMD_01_DDSDHTNJQGSModify.ashx`: ở nhánh tạo dòng, có `pub.getGiaBanSP` với mã sản phẩm/khách hàng (122); gán `giadoichieu` (131), tính `gianhap` từ `giadoichieu` và phí (135); nhánh cập nhật cũng có các phép gán liên quan (223, 227).
- `eman_ver3/Controller/JQGridModify/JQGridMD_00_DSDHJQGSModify.ashx`: truy vấn và gán `giadoichieu` (726–727), kiểm tra giá đối chiếu không dương (728), và tính `chenhlechgia = gianhap - giadoichieu` (746).
- `gianhap` được sử dụng trong các báo cáo doanh thu, công nợ, phiếu in và báo cáo kế hoạch. Tuyệt đối không đổi ý nghĩa dữ liệu hoặc ghi đè hàng loạt mà chưa phân tích hiệu ứng dây chuyền.
- Hai entry points cần rà soát kiểm tra giá trước ghi dữ liệu/hiệu lực: `API_GuiNhanDonHang.ashx` và `JQGridMD_00_TatCaDonHangModify.ashx` (cộng các thao tác tạo/hiệu lực liên quan). Bộ quét chưa tìm được điều kiện chặn đơn giá thiếu/0 trong các method trên; đây **không phải** xác nhận mọi đường đi đều chưa chặn.

## 3. Phương án đề xuất

1. Bảo tồn `c_dongdsdh.gianhap` là giá được nhận từ đơn ANCO (nếu kiểm tra payload thực tế xác nhận); dùng tên hiển thị **Giá ANCO**.
2. Dùng `giadoichieu` từ giá bán AHL theo đúng đối tác, mặt hàng, thời điểm hiệu lực làm **Giá AHL**, nhưng cần kiểm tra truy vấn gốc trước khi cố định ánh xạ. Không lấy bảng giá ANCO đồng bộ làm giá AHL.
3. Tận dụng `chenhlechgia` hiện có; xử lý rõ null, 0, rounding, mã hàng không tồn tại, cùng tiền tệ và đơn vị tính. Tô đỏ ở jqGrid chi tiết nếu giá thiếu hoặc hai giá không bằng nhau.
4. Trong backend, kiểm tra **toàn bộ** dòng trước khi thay đổi trạng thái/nhận: nếu giá bắt buộc null hoặc <=0, trả về danh sách mã hàng và thông điệp; không chấp nhận nhận một phần. Thao tác cần transaction/rollback khi lỗi.
5. Không tự chặn đơn giá chênh lệch nếu khách chỉ yêu cầu cảnh báo.
6. Giữ công thức đang phục vụ báo cáo/kế toán, nếu phát sinh đổi nguồn giá tính tiền phải có yêu cầu xác nhận riêng.

## 4. Việc cần xác thực trước khi triển khai

- DB production có cùng schema với DB clone đang cấu hình secrets hay không.
- Payload của ANCO Trading gửi `gianhap` / `giachuan` có phản ánh giá **ngay lúc chuyển đơn** hay không; đối chiếu với 1 phiếu thực tế.
- `giadoichieu` là bảng giá bán AHL của khách ANCO Trading và lựa chọn phiên giá/hiệu lực đúng.
- Cột `Giá AHL` ở màn hình hiện tại liên kết trường database hoặc module metadata nào; xác định cần đổi alias hay bổ sung jqGrid column.
- Điều kiện chặn áp dụng cho ANCO, AHL, hay đồng thời cả hai giá.
- Các phép tính tổng tiền dùng `gianhap` hay `giadoichieu` và các báo cáo chịu ảnh hưởng.

## 5. Ước tính sơ bộ (chưa phải báo giá chốt)

| Công việc | Giờ |
| --- | ---: |
| Đối chiếu dữ liệu thật, xác nhận mapping và ngày hiệu lực giá | 2–3 |
| Sửa/giữ snapshot giá và nguồn đối chiếu phía backend | 2–4 |
| Chặn giá 0/thiếu trước nhận/triển khai, thông báo theo dòng | 3–4 |
| UI jqGrid, thêm cột và cảnh báo lệch giá | 2–3 |
| Kiểm thử phiếu mẫu, hồi quy tính tiền và báo cáo | 3–5 |
| **Tổng** | **12–19** |

Giá tham chiếu bảo trì **250.000 VND/giờ** → **3–4,75 triệu VND**, trước dự phòng phát sinh do dữ liệu production khác bản sao. Nếu cần bổ sung giao tiếp ANCO / schema mới, đánh giá lại.

## 6. Phạm vi thao tác đã thực hiện

- Đã đọc source ANCO qua GitHub và source Azure qua Actions chỉ đọc.
- Đã SELECT metadata schema SQL bản sao, không sửa bản ghi dữ liệu.
- Chỉ bổ sung workflow chẩn đoán và tài liệu vào repo GitHub Actions `ngocnhanvo/anhiepluc/main`, **không push sửa mã nghiệp vụ Azure production**, không chỉnh trực tiếp database.

### Chú ý bảo mật độc lập

Trong repo `ngocnhanvo/ancotrading` public, file `App_Code/Public.cs` đang có chuỗi xác thực dịch vụ được hard-code. Không sao chép giá trị vào báo cáo; cần chuyển sang secret và thu hồi/đổi token cũ.

## 7. Xác minh lại UI + Source + DB theo knowledgeAnco — 2026-12-03

### UI trực tiếp trên máy người dùng

Đã thao tác lại trong chính lượt kiểm tra hiện tại qua Windows AI Bridge với site `http://localhost/anhiepluc/`, không dùng snapshot cũ làm bằng chứng.

- Đường đi giao diện thực tế: **Quản lý kinh doanh → Đơn hàng (Anco + Nexx)**.
- Nhãn UI hiện tại **khác metadata source**: Azure source `ad_menu.json` tại SHA hiện hành vẫn ghi **Đơn hàng (Ancotrading)** cho `MN_01_DSDHJQGS`, nhưng DOM đang chạy hiển thị **Đơn hàng (Anco + Nexx)**.
- Màn hình mở thành công và xác nhận các grid:
  - master: `gridMD_00_DSDHJQGS` — 50 dòng, multiselect;
  - detail: `gridMD_01_DDSDHJQGS` — 23 dòng.
- Schema trực tiếp của grid detail hiện có:
  - `giadoichieu` → **Giá AHL**;
  - `phi` → **Phí**;
  - `phiAHL` → **Phí AHL**;
  - `chenhlechphi` → **Chênh lệch phí**;
  - `phidg` → **CPĐG**;
  - `chenhlechgia` → **Giá + Phí + CPĐG**.
- **Không có cột Giá ANCO riêng trong schema UI hiện tại.**
- Dòng detail đang được chọn tại thời điểm đọc có: Giá AHL = `887,000`, Phí = 0, Phí AHL = 0, Chênh lệch phí = 0, CPĐG = 0, Giá + Phí + CPĐG = `887,000`.
- Không bấm Nhận hàng, Hiệu lực, Lưu, Xóa hoặc thao tác làm thay đổi dữ liệu.

### Source hiện hành

Đã clone/read lại Azure DevOps `AnHiepLuc/master`; SHA hiện tại vẫn là `611b03943449c0396e75c830e9ac3e137cf5adda`, đúng SHA của audit ngày 2026-11-23, nên mapping source ở các mục trên vẫn còn hiệu lực.

Source hiện hành xác nhận:
- `MN_01_DSDHJQGS` / `MD_00_DSDHJQGS` là module đơn hàng ANCO; metadata source ghi nhãn **Đơn hàng (Ancotrading)**.
- Case `CA01DSAncotrading_MD00DSDHJQGS` có tên **Nhận hàng**.
- Luồng nhận đơn và dữ liệu dòng đơn vẫn liên quan `API_GuiNhanDonHang.ashx`, `JQGridMD_00_TatCaDonHangModify.ashx`, `JQGridMD_00_DSDHJQGSModify.ashx` và `c_dongdsdh`.
- Chưa thấy validation rõ ràng tại hai entry point chính để chặn nhận đơn khi đơn giá thiếu/0.

### DB read-only hiện tại

Đã chạy lại audit SQL read-only. Secrets hiện trỏ đến DB clone `emanAnHiepLuc.31.10.26`, **không phải production**.

DB clone hiện xác nhận:
- AHL native: `md_banggia`, `md_giasanpham`;
- dữ liệu đồng bộ ANCO riêng: `md_banggia_ancotrading`, `md_phienbangia_ancotrading`, `md_giasanpham_ancotrading`;
- `c_dongdsdh` đã có `gianhap`, `giachuan`, `giadoichieu`, `chenhlechgia`.

### Kết luận chéo UI ↔ Source ↔ DB

Yêu cầu mới **không cần mặc định tạo thêm cột vật lý DB** để bắt đầu triển khai vì các trường giá nền đã tồn tại. Khoảng trống hiện tại nằm ở semantics/nguồn giá, UI và validation:

1. `giadoichieu` đang được UI dùng làm **Giá AHL**; cần đảm bảo backend lấy nó từ bảng giá bán AHL dành cho ANCO Trading.
2. Giá đơn hàng ANCO chuyển sang cần được giữ riêng làm snapshot **Giá ANCO**; mapping mạnh nhất hiện tại là `c_dongdsdh.gianhap`, nhưng trước khi sửa production phải xác nhận bằng một payload/đơn thật.
3. UI hiện chưa có **Giá ANCO** riêng và `chenhlechgia` đang mang nhãn **Giá + Phí + CPĐG**, do đó chưa đáp ứng màn hình đối chiếu hai giá.
4. Thiếu/0 giá phải được kiểm tra backend trước bước **Nhận hàng/triển khai**; chênh lệch hai giá chỉ cảnh báo, không chặn theo mô tả nghiệp vụ.
5. Vì DB đang kiểm tra là clone, chưa được phép khẳng định bảng giá/record production hiện tại giống hoàn toàn clone.


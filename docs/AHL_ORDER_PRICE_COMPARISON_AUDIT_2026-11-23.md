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


## 8. Stage 1 — Chốt nguồn giá theo dữ liệu clone (2026-12-03)

**Trạng thái:** Giai đoạn 1 đã kiểm tra read-only trên UI, Azure master và DB clone. Không thay đổi chứng từ hoặc production.

### UI mới xác minh

Windows AI Bridge mở lại **Quản lý kinh doanh → Đơn hàng (Anco + Nexx)**, xác nhận \`gridMD_00_DSDHJQGS\` và \`gridMD_01_DDSDHJQGS\`. Schema detail vẫn là \`giadoichieu\` = Giá AHL, không có cột Giá ANCO; \`chenhlechgia\` hiển thị nhãn "Giá + Phí + CPĐG". Không sử dụng controlId/pageToken cũ.

### DB clone và hàm SQL

- DB cấu hình vẫn là clone \`emanAnHiepLuc.31.10.26\`; workflow từ chối chạy nếu chuyển sang DB khác clone.
- Tổng số dòng \`c_dongdsdh\`: **11.728**; \`gianhap\` bằng 0/NULL: **0**; \`giadoichieu\` bằng 0: **2**; cả hai giá dương khác nhau: **2.234**; bằng nhau: **9.492**. Đây là phân bố toàn bộ dòng, không phải xác nhận nguồn giá đã đúng.
- \`md_doitackinhdoanh.ma_dtkd = 'ANCOTRADING'\` đúng 1 khách hàng hoạt động. \`md_banggia.lienket_bg = 'ANCOTRADING'\` có đúng **1** bảng bán thành phẩm AHL (\`tuychon='BANTP'\`, \`banggiaban=1\`, \`hoatdong=1\`), gồm **3** phiên bảng giá đang hoạt động và **40.462** dòng giá đang hoạt động tại thời điểm kiểm tra.
- Không suy diễn từ tên có chữ ANCO: đối tác \`ANNAM\` cũng có bảng giá BANTP riêng, và \`NCC002\` có bảng BANVT; phải dùng **mã chính xác \`ANCOTRADING\`**.
- UDF \`dbo.GET_GiaBanSPtheoNgay(@sp,@kh,@ngay)\` đọc \`md_giasanpham\` → \`md_phienbangia\` → \`md_banggia\` AHL, điều kiện \`bg.lienket_bg=@kh\`, \`pb.ngay_hieuluc<=@ngay\`, \`pb.hoatdong=1\`; nếu mã SP có độ dài dưới 32, UDF quy đổi mã thành ID. Không dùng các bảng \`*_ancotrading\` để tính Giá AHL.

### Source Azure master hiện hành

Master SHA \`611b03943449c0396e75c830e9ac3e137cf5adda\`.

- \`API_GuiNhanDonHang.ashx\`, \`NhanDonHang\`, dòng 223–226: tiếp nhận và lưu giá nguồn \`gianhap\`, \`giachuan\`, \`phi\`, \`phidg\` từ payload ANCO.
- \`JQGridMD_00_TatCaDonHangModify.ashx\`, dòng 347 và 373–400: lấy \`dddsh.gianhap\` từ SQL ANCO và chèn dữ liệu sang AHL.
- \`JQGridMD_00_DSDHJQGSModify.ashx\`, \`CA01DSAncotrading_MD00DSDHJQGS\`, dòng 696: lấy \`ma_dtkd\` từ **đối tác trên đơn**; dòng 726–727: gọi \`GET_GiaBanSPtheoNgay\` để điền \`giadoichieu\` theo mã này, không phải mã \`ANCOTRADING\`. Dòng 728–734 phát hiện giá AHL <=0 và tạo cảnh báo; dòng 746 tính \`chenhlechgia = gianhap - giadoichieu\`.
- \`JQGridMD_01_DDSDHTNJQGSModify.ashx\`: đơn **tự nhập** dùng \`getGiaBanSP\`, tính \`gianhap = giadoichieu + phi\`; đây là luồng khác, không được thay đổi hàng loạt.
- Gốc sai phạm vi của Giá AHL: luồng nhận đơn ANCO đang tra theo mã đối tác đơn hàng thay vì bảng bán AHL cho chính đối tác \`ANCOTRADING\`.

### Cổng kiểm soát triển khai

- **Giai đoạn 2:** chỉ sửa lookup \`giadoichieu\` của luồng đơn ANCO sang mã \`ANCOTRADING\` ở nhánh Azure feature; giữ \`gianhap\`, \`giachuan\` và cách tính tiền. Xác nhận UDF trả được giá dương ở clone trước commit.
- **Giai đoạn 3:** trước khi nhận đơn/hiệu lực, kiểm tra toàn bộ dòng thiếu/0 ở hai giá; nếu phát hiện lỗi phải rollback toàn bộ; giá lệch chỉ cảnh báo.
- **Giai đoạn 4:** thêm Giá ANCO dựa trên \`gianhap\` ở grid detail và cột chênh lệch riêng, không đổi ý nghĩa "Giá + Phí + CPĐG".
- **Giai đoạn 5:** kiểm thử clone, UI thật, trường hợp lỗi và báo cáo doanh thu/công nợ; chỉ deploy/merge production khi đạt nghiệm thu.

**Chưa thực hiện:** thay đổi dữ liệu clone, kiểm thử hành vi Nhận hàng trên clone, thử trực tiếp một phiếu cụ thể có dữ liệu từ ANCO sang. Giá nguồn nhập từ ANCO đã được xác nhận bằng code tiếp nhận + copy, nhưng cần kiểm chứng round-trip bằng dữ liệu phiếu trước nghiệm thu cuối cùng.

## 9. Stage 2–3 implementation checkpoint — 2026-12-03

**Azure feature branch** `feature/ahl-anco-price-compare-20261203`; không merge master, không deploy production.

- Stage 2 commit `8f9b302123908ba1e5747fd07dd795991a5eb08b`: trong `JQGridMD_00_DSDHJQGSModify.ashx` — case `CA01DSAncotrading_MD00DSDHJQGS` — UDF tra `giadoichieu` gọi `GET_GiaBanSPtheoNgay` với khách `ANCOTRADING` thay vì mã khách hàng cuối. Snapshot `gianhap` được giữ. SQL read-only clone chứng minh UDF trả giá dương cho một mặt hàng đang có trong bảng BANTP AHL của ANCOTRADING.
- Stage 3 commit `14743fef3c4fd26905a7e854e442c1c63dc813d4`: thêm kiểm tra `dh.gianhap.GetValueOrDefault(0) <= 0` cùng vị trí điều kiện thiếu Giá AHL trong case triển khai, bổ sung thông báo lỗi theo mã hàng. Bộ kiểm tra tĩnh xác nhận nhánh `transaction.Rollback()` được giữ nguyên. **Chưa có kiểm thử chạy thật thao tác Nhận/Hiệu lực trên clone**, không xem static check thay thế nghiệm thu.
- Phân biệt hai đường nghiệp vụ: `API_GuiNhanDonHang.ashx` nhập đơn qua JSON payload và EF transaction; `JQGridMD_00_TatCaDonHangModify.ashx` có luồng đọc từ ANCO bằng SQL rồi chèn dòng bằng SQL trực tiếp, bật/tắt hai trigger; chưa có preflight chung đối chiếu hai giá trước mọi lệnh ghi. **Cần xử lý trước khi coi giai đoạn 3 hoàn tất**.
- Không tự sửa `gianhap` cho đơn tự nhập vì nhánh `JQGridMD_01_DDSDHTNJQGSModify.ashx` có công thức riêng `gianhap = giadoichieu + phi`; tránh làm sai báo cáo tính tiền.
- Stage 4: xác nhận grid là metadata-driven theo table `ad_column`. Cần thiết kế migration có điều kiện trong DB clone và kiểm tra source handler `JQGridMD_01_DDSDHJQGSLoad.ashx`; hiện chưa thêm cột sản phẩm mới lên UI/production.

**Mốc nghiệm thu chưa đạt**: bước Nhận hàng trực tiếp, chặn toàn bộ thiếu/0 trước ghi dữ liệu, cột Giá ANCO và chênh lệch mới, các test regression. Chỉ chuyển sang master khi toàn bộ pass trên môi trường test.


## 10. Stage 3 preflight / Stage 4 grid migration checkpoint — 2026-12-03

**Azure feature HEAD:** `520d04b8cb3ed166fbe98414a6e95963a398c7c6` trên nhánh `feature/ahl-anco-price-compare-20261203` (chưa merge/deploy production).

### Stage 3 — trước Nhận hàng

- Azure commit `520d04b8cb3ed166fbe98414a6e95963a398c7c6` bổ sung `ANCO_PRICE_PREFLIGHT_V1` ngay trước vòng `foreach` xử lý các đơn được chọn trong `JQGridMD_00_TatCaDonHangModify.ashx`.
- Preflight đọc trực tiếp SQL nguồn ANCO bằng tham số `@orderId` và duyệt tất cả các dòng còn số lượng. Bắt lỗi `gianhap <=0`, mã hàng AHL không ánh xạ được, ngày tạo đơn thiếu, bảng giá AHL `ANCOTRADING` không có giá dương, hoặc đơn không có dòng hàng nhận. Preflight hoàn thành trên toàn bộ các đơn được chọn **trước** bất kỳ INSERT / UPDATE / DISABLE TRIGGER nào; nếu lỗi thì trả thông báo và `return`.
- Nhánh triển khai `JQGridMD_00_DSDHJQGSModify.ashx` tiếp tục kiểm tra cả hai nguồn giá, có transaction rollback nếu lỗi; chỉ cảnh báo nếu hai giá dương không khớp.
- **Giới hạn:** mới qua static assertion/kiểm tra diff, chưa biên dịch toàn bộ WebForms legacy hoặc kiểm thử thực hiện Nhận hàng trên UI test. SQL raw của luồng cũ có thao tác bật/tắt trigger, phải chạy test hồi quy trước triển khai.

### Stage 4 — cột giá mới

- Metadata chuẩn `ad_column` của module `MD_01_DDSDHJQGS`, menu `MN_01_DSDHJQGS`: `giadoichieu` = Giá AHL, formatter `vnn_number`; `chenhlechgia` vẫn hiển thị `Giá + Phí + CPĐG`.
- Migration `scripts/migrations/ahl-anco-price-grid-columns.sql` đã đưa lên Azure feature ở commit `ead976b221e88af2557e8a036817ded34fefba5a`:
  - `giaanco`, `index_cot=dsdh.gianhap`, nhãn `Giá ANCO`.
  - `lechgiaancoahl`, biểu thức `ISNULL(dsdh.gianhap,0)-ISNULL(dsdh.giadoichieu,0)`, nhãn `Chênh lệch ANCO - AHL`.
  - Hai cột chỉ đọc, số có formatter `vnn_number`; giữ cột `chenhlechgia` cũ nguyên vẹn.
- CI SQL clone run `47107519067`: chạy migration hai lần trong transaction thành công, xác minh đúng hai cột / nguồn `index_cot`; rollback xong số cột mới trở về 0. `CLONE_ROLLBACK_VERIFIED=PASS`; không ghi DB lâu dài.
- **Giới hạn:** chưa áp migration lên clone để mở màn hình thật và chưa hoàn thành cơ chế tô đỏ UI; không coi Stage 4 hoàn tất cho tới khi kiểm thử bản triển khai trên môi trường test. Javascript `MD_00_DSDHJQGS.js` không có handler rõ ràng cho detail grid, cần dò cơ chế tạo jqGrid chung để gắn màu.

### Vòng kiểm thử còn thiếu

1. Chạy build/test C# trên source feature, đối chiếu diff đúng phạm vi.
2. Clone DB + deployment trên AHL test tách biệt production, thử trường hợp giá ANCO/AHL thiếu hoặc 0 tại cả hai điểm Nhận hàng và Triển khai; kiểm chứng không có ghi một phần.
3. Tô đỏ chênh lệch/thiếu giá ở jqGrid detail; đảm bảo khác giá dương vẫn nhận được.
4. Regression báo cáo/công nợ/giá nhập và các đơn tự nhập; kế hoạch rollback.
5. Tuyệt đối không merge Azure `master` hoặc ghi DB production trước khi nghiệm thu.


## 11. Stage 3–4 corrected implementation and stage 5 test status — 2026-12-03

**Azure feature HEAD:** `5caebcbb8f3925cd2fd971b11ec4d91fe6e179b7`, branch `feature/ahl-anco-price-compare-20261203`; Azure `master` unchanged and **production not deployed**.

### Correction to incoming product lookup

- Clone has **11.429** imported ANCO rows with 32-character `c_dongdsdh.md_sanpham_id`; **11.429/11.429** match AHL `md_sanpham.md_sanpham_id`, **0** match `ma_sanphamcu` and **0** match `ma_sanpham` directly because these are stored as IDs.
- Existing import `JQGridMD_00_TatCaDonHangModify.ashx` (original source lines near 388 and 463) reads ANCO `md_sanpham.ma_sanpham` then resolves it to AHL ID by `WHERE ma_sanpham = N'...'` when importing.
- **Important correction:** Earlier preflight on feature initially used `s.ma_sanphamcu == sourceCode` and was wrong. Azure commit `5caebcbb8f3925cd2fd971b11ec4d91fe6e179b7` changes to `s.ma_sanpham == sourceCode`, matching the original import logic. Static test validates this correction. Never use the earlier feature commit as deployment target.
- The preflight evaluates all selected ANCO rows **before any order insert/trigger operation**, checks source `gianhap > 0` and AHL selling-price UDF `ANCOTRADING > 0`, and returns the offending product codes if invalid.

### New comparison-column warnings

- Azure commit `522b1145e02baeef1806fe9cff19343f0697d742`: `MD_00_DSDHJQGS.js` adds `AHL_ANCO_PriceAlertFormatter`, preserving UTF-16 source encoding.
- `scripts/migrations/ahl-anco-price-grid-columns.sql` now configures this formatter only for **Giá ANCO** (`giaanco`) and **Chênh lệch ANCO - AHL** (`lechgiaancoahl`). The existing `chenhlechgia`/Giá + Phí + CPĐG field is not modified.
- Node JavaScript syntax check and six formatter cases (equal, nonzero mismatch, source price 0, AHL price 0, nonzero computed diff, zero diff) **PASS**; only newly introduced grid cells are affected.
- SQL clone idempotency test run `47109331095` **PASS**, applying metadata twice in a transaction then rolling back; no persistent change to clone.

### Release gate

- C# grammar/diff check for previous feature revision passed (GHA `47108317305`); final SHA `5caebcb...` has a separate review workflow.
- **Still not runtime-verified:** loading the formatter through AHL's metadata-driven jqGrid on test UI; server-side receive and deploy end-to-end on clone/test; regression of ANCO source SQL, currency, BOM, reports, and rollback.
- Production rollout only after these checks pass, with deploy/rollback scripts. This checkpoint is not an authorization to merge to Azure master or write production DB.


## 12. UAT trực tiếp trên AHL local dev — 2026-12-03

**Trạng thái: PARTIAL / CHƯA NGHIỆM THU ĐƯỢC.** Không merge Azure master, không triển khai production, không thực hiện Nhận hàng/Hiệu lực.

### UI Chrome trực tiếp (lần kiểm tra mới trong lượt này)
- Site theo context: `http://localhost/anhiepluc/`, Chrome extension ghim và Windows Agent hoạt động (`BROWSER_RELAY_RUNNING`).
- Điều hướng **Quản lý kinh doanh → Đơn hàng (Anco + Nexx)**; grid master `gridMD_00_DSDHJQGS` 50 dòng, grid detail `gridMD_01_DDSDHJQGS` 12 dòng.
- Đơn đang chọn: `DSDH/2972/26`, `so_po=234/POTTERYPOT-26`; một dòng detail có `giadoichieu=3.257.000`, `chenhlechgia=3.257.000`, `phi=0`.
- Schema detail ban đầu **chưa có** `giaanco` và `lechgiaancoahl`; vẫn có `Giá AHL` (`giadoichieu`) và `Giá + Phí + CPĐG` (`chenhlechgia`).
- Sau khi áp migration DB clone và chuyển qua menu **Đơn hàng (Tự nhập)** rồi mở lại **Đơn hàng (Anco + Nexx)**, đọc lại `browser.grid.schema`: hai cột mới **vẫn chưa xuất hiện**. Không xem `MENU_OPENED` là xác nhận feature đã hiện.
- Thời điểm đọc trực tiếp: 03/12/2026, khoảng 20:53–21:05 giờ Việt Nam. Mọi controlId/pageToken trong command relay chỉ có giá trị tại thời điểm snapshot.

### Source thực tế trên máy (đọc qua Windows self-hosted runner, read-only)
- Thư mục `D:\HeThongs\anhiepluc`, nhánh Git **`dev`**, HEAD **`5caebcbb`**.
- Có đủ code mới trong hai handler `JQGridMD_00_DSDHJQGSModify.ashx`, `JQGridMD_00_TatCaDonHangModify.ashx`, JS `MD_00_DSDHJQGS.js` và migration `scripts/migrations/ahl-anco-price-grid-columns.sql`.
- HTTP GET `http://localhost/anhiepluc/js/Module_script/MD_00_DSDHJQGS.js` trả 200; SHA256 **khớp hoàn toàn** với bytes của JS trong thư mục dev; do đó IIS đang phục vụ file JS mới.
- IIS administrative metadata không đọc được từ runner thường (không có quyền elevated). **Không mở/đọc/ghi `web.config`**, không restart IIS hoặc đổi app pool.

### DB clone và migration
- Dùng biến `ANHIEPLUC_SQL_DATABASE`, workflow xác nhận chính xác DB clone **`emanAnHiepLuc.31.10.26`**, tuyệt đối từ chối DB khác.
- Trước migration, `ad_column` đối với hai cột mới có **0** dòng.
- Đối chiếu đơn `DSDH/2972/26` trên clone: đúng 1 đơn, 12 dòng detail, có một dòng giá AHL `3.257.000`, khớp snapshot UI; tuy nhiên điều này **không đủ chứng minh** IIS đang kết nối clone.
- GitHub Actions run `47122420257`: migration chỉ thêm hai dòng metadata `giaanco` và `lechgiaancoahl` tại `MD_01_DDSDHJQGS/MN_01_DSDHJQGS`; kiểm tra biểu thức, formatter `AHL_ANCO_PriceAlertFormatter`, transaction commit **PASS**; hiện có **2 dòng** ở clone.
- Không sửa chứng từ, đơn giá hoặc transaction nghiệp vụ. Không ghi production.

### Kết luận và điều kiện để tiếp tục UAT
1. **Source dev đúng, HTTP JS đúng; DB clone đã có metadata**, nhưng **UI chưa có hai cột** sau điều hướng lại.
2. Cần xác minh bằng cách an toàn, không sửa `web.config`, rằng ứng dụng IIS lấy metadata từ **đúng DB clone**, hoặc kiểm tra cache `ad_column` của runtime hiện hành; không suy đoán nguyên nhân khi chưa có bằng chứng.
3. Chỉ sau khi browser grid.schema thấy `giaanco`, `lechgiaancoahl` và format đúng, mới tiếp tục ca Nhận hàng/Hiệu lực thiếu giá/chênh lệch **trong môi trường test đã chứng minh cô lập production**.
4. Không merge `dev` → `master`, không deploy production; luôn giữ `web.config` của dev và production bất biến.


## 13. Nghiệm thu lại Agent / AHL 058 — 2026-12-04 (test, chưa nhận đơn)

**Nguồn UI mới trong lượt:** Windows AI Bridge Issue #1, session `ahl-uat-lock-20261204`; GitHub Actions Windows runner `47272400831`.

- Bridge `main` đã áp bản vá stale lock, Windows installer chạy thành công: 20/20 test Node.js PASS, PID Agent sau khởi động `22272`, TCP relay 17761 LISTEN, xác nhận Chrome đang kết nối. Lệnh `browser.bridge.status` mới trả `BROWSER_RELAY_RUNNING`; `agent.status` mới trả `ok`.
- Trên tab **http://localhost/anhiepluc/MainPage.aspx**, thao tác đọc mới `browser.active` → `browser.controls` → `browser.grid.schema` → `browser.grid.read` (không dùng snapshot cũ): master `gridMD_00_DSDHJQGS`, detail `gridMD_01_DDSDHJQGS`. Hai cột `giaanco`, `lechgiaancoahl` đều có mặt trong schema.
- Đơn `DSDH/3043/26` / `058/NY/PP-USA-26` còn trạng thái **Chưa nhận**, chi tiết STT 10, SL 12, Giá AHL UI = 0, Giá ANCO UI = 2.717.900, chênh lệch UI = 2.717.900, CPĐG = 21.900.
- Đối chiếu với kiểm tra DB clone **trước lượt này** (GHA `47268181894`, `47268122264` lúc 04:39 UTC cùng ngày): `c_dongdsdh.giadoichieu IS NULL`, `gianhap=2717900`, `giachuan=2696000`; UDF `GET_GiaBanSPtheoNgay(md_sanpham_id,'ANCOTRADING',ngaylap)` trả **2.696.000**, tra theo đối tác cuối trả NULL. Giá chênh lệch đúng khi có Giá AHL là **21.900**; giá chênh lệch đang hiển thị trên UI là do `ISNULL(giadoichieu,0)` trước khi nhận hàng. Không được đánh đồng giá hiển thị 0 với việc UDF thiếu giá.
- Web.config local source `D:\HeThongs\anhiepluc\eman_ver3\web.config` đã được workflow đọc *read-only* (GHA `47267329345`) và cấu hình database `emanAnHiepLuc.31.10.26`; chưa chứng minh độc lập ứng dụng IIS đang dùng chính file đó tại thời điểm nghiệm thu.
- **Chưa bấm Nhận hàng/Hiệu lực**, chưa kiểm tra màu thực tế của ô, chưa kiểm tra lỗi giá 0/NULL và hồi quy sau nhận. Grid master là multiselect và khi đọc controls đang có **hai hàng được chọn**, nên tuyệt đối không kích hoạt chức năng nhận khi chưa bỏ chọn những đơn khác và xác minh DB runtime. Không thay đổi SQL / web.config / trạng thái chứng từ.
- **Kết luận:** UAT Agent + Chrome + đọc grid PASS; UAT nghiệp vụ giá/nhận đơn chỉ PARTIAL. Cần xác minh màu DOM, nguồn DB runtime, hành vi cập nhật `giadoichieu` sau nhận, và guard giá thiếu/0 trước khi xét nghiệm thu toàn bộ.


## 14. Xác minh tiếp trên localhost — 2026-12-04 (read-only, chưa Nhận hàng)

**Môi trường, tại thời điểm chạy các workflow GHA trong lượt này:**

- GitHub self-hosted Windows Runner đọc IIS bằng `appcmd list vdir`, `Get-WebApplication`, và `applicationHost.config`: app `Default Web Site/anhiepluc` ánh xạ đúng `D:\HeThongs\anhiepluc\eman_ver3`, pool `DefaultAppPool`. Trên máy hiện source branch `dev`, commit rút gọn `5caebcbb`; cần lưu ý quy tắc dự án mới của người dùng là phát triển trên source local rồi đồng bộ `master`, không lập branch dev mới.
- `web.config` tại đúng thư mục app có SQL catalog `emanAnHiepLuc.31.10.26` (test clone), kết nối SQL bằng cấu hình đó thành công, đơn `058/NY/PP-USA-26` xuất hiện đúng 1 lần. Không in, sửa hoặc đồng bộ secrets/web.config.
- HTTP tải file JS `js/Module_script/MD_00_DSDHJQGS.js` và `js/VNN_script/User_GridFormatter.js` có SHA-256 khớp nguồn local. Probe file .txt đặt tạm trong root bị HTTP redirect về `/anhiepluc/Login.aspx` vì runner không có session đăng nhập; không phải bằng chứng sai root. Probe đã xóa. Log: workflow `47273610855`, `47274817689`.

**UI thật (lượt này):**

- Windows Agent trả `BROWSER_RELAY_RUNNING`, tab Chrome đang đăng nhập tại `http://localhost/anhiepluc/MainPage.aspx`.
- Lúc đầu master `gridMD_00_DSDHJQGS` có **2 hàng selected**. `browser.click` vào một dòng không bỏ chọn hàng cũ (chỉ đổi detail). Đã điều hướng an toàn **Đơn hàng (Tự nhập) → Đơn hàng (Anco + Nexx)** bằng `browser.menu.open`, rồi đọc `browser.controls`: còn **1** master selected. `browser.grid.read` selected xác nhận chính xác `DSDH/3043/26`, `058/NY/PP-USA-26`, `Chưa nhận` và dòng chi tiết STT 10/SL 12/Giá AHL 0/Giá ANCO 2.717.900/chênh lệch hiển thị 2.717.900.
- Không khẳng định màu đỏ DOM đã được đo trực quan. Source `User_GridFormatter.js` dòng 196–218 có `AHL_ANCO_PriceAlertFormatter`, thêm span `style="color:#d00;font-weight:bold"` khi giá thiếu/0 hoặc khác nhau; riêng file này đã chứng minh IIS phục vụ byte đúng. Mức này là **source + HTTP**, không phải screenshot/DOM style.
- Không bấm `Nhận hàng`; Bridge hiện tại chưa liệt kê được action footer nhận hàng AHL trong giới hạn control, và đây là hành vi ghi dữ liệu. Sau bước điều hướng an toàn chỉ chọn một đơn 058.

**DB + source trực tiếp mới (SQL clone, read-only):**

- `c_dongdsdh` cho đơn 058: một dòng, `md_sanpham_id=52-32400-S1-01`, `sl_dathang=12`, `gianhap=2717900`, `giadoichieu=NULL`, `giachuan=2696000`.
- Mã hàng `52-32400-S1-01` khớp **1** sản phẩm ở cả `md_sanpham.ma_sanpham` và `ma_sanphamcu`, **0** ở `md_sanpham_id`; do đó nhánh lookup cũ `ma_sanphamcu` trong handler tiếp nhận hiện tại vẫn match, **không có lỗi map sản phẩm trên đơn 058**.
- `GET_GiaBanSPtheoNgay(...,'ANCOTRADING',h.ngaylap)` và cùng hàm với `h.ngaytao` đều trả **2.696.000**; `GET_PhiBanSPtheoNgay(...,h.so_po,h.ngaytao)` trả **7.500**. Giá chênh lệch kỳ vọng sau nhận là **21.900**. Header `trangthai=DAGUI`, `md_trangthai_id=SOANTHAO` tại thời điểm SELECT.
- Helper BOM `App_Code/ClassCalling/Public.cs:getBOMHieuLuc` lựa `md_sanpham_bom` có đúng `md_sanpham_id`, `md_phanxuong_id` rỗng, `md_to_id` rỗng, `bom_donggoi` null/false, lấy `ngay_hieuluc` mới nhất. DB có **26** BOM liên quan sản phẩm, **7** BOM hợp điều kiện; bản được chọn theo SQL có `ngay_hieuluc=2025-07-22`, `hoatdong=True`. Điều này xác minh **BOM không rỗng** theo selector của handler.
- Handler `JQGridMD_00_DSDHJQGSModify.ashx`, case `CA01DSAncotrading_MD00DSDHJQGS`: dòng 727–728 gán `giadoichieu` từ UDF theo `ANCOTRADING`; dòng 729–740 cảnh báo giá AHL/ANCO <=0; dòng 752 tính chênh; 768–770 đổi trạng thái và lưu, 789/792 commit/rollback. Đây là **kiểm tra source, chưa thực thi case**. Giá AHL UI = 0 trước Nhận hàng vì bản ghi `giadoichieu=NULL`; không thể kết luận lookup lỗi do trạng thái chưa nhận.
- Logs read-only quan trọng: `47273999795`, `47274497323`, `47274583735`, `47274722811`, `47274817689`, `47274979405`, `47275085798`.

**Kết luận/cổng nghiệm thu:**

1. Đã PASS điều kiện môi trường test, định tuyến IIS → source, cấu hình DB clone, dữ liệu dòng đơn, mã sản phẩm, ngày hiệu lực bảng giá, phí và tồn tại BOM đủ điều kiện.
2. Chưa PASS nghiệm thu nghiệp vụ *Nhận hàng* vì chưa kích hoạt handler qua UI, chưa xác minh transaction thực và giá sau nhận/hiệu lực hoặc nhận lỗi 0. Hiện tại vẫn `Chưa nhận`; không thay đổi DB, `web.config`, trạng thái chứng từ, production.
3. Cần cơ chế thao tác footer AHL có guard an toàn trên Bridge, hoặc thao tác qua UI kiểm soát được chính xác đơn `DSDH/3043/26`, rồi SELECT và đọc lại UI ngay sau nhận. Không khẳng định hoàn tất trước bước này.


## 15. Live UI receipt UAT completed for order 058 — 2026-12-04 (AHL TEST ONLY)

**System and scope:** IIS `http://localhost/anhiepluc/MainPage.aspx` bound to `D:\HeThongs\anhiepluc\eman_ver3`, clone SQL database `emanAnHiepLuc.31.10.26`. User expressly authorized receipt. No edits to `web.config`, no changes to local AHL branch, Azure DevOps production, or production SQL. The bridge extension was enhanced narrowly for this specific test-order UI action (GitHub `ngocnhanvo/windows-ai-bridge`, extension 0.10.5), with fresh pageToken, exact selected order, exact case handler, scope checks and guarded confirmation. Browser UI tests for the rollout: 25/25 PASS; installation run `47277186625`. A separate unrelated existing `scoped-reload` suite assertion expects `BAD_TARGET_SITE` but currently receives `BAD_SITE_PATTERN` (121/122 overall tests, not part of receipt UI); do not describe the full repo suite as all PASS.

**Verified real UI transaction** (Issue #1 at `ngocnhanvo/windows-ai-bridge`, session `ahl-058-accept-20261204`):

1. `browser.controls` returned exactly one selected master row. `browser.grid.read` before receipt returned `DSDH/3043/26` / `058/NY/PP-USA-26` / *Chưa nhận*.
2. Actual `browser.click` on the strictly reviewed `Nhận hàng [AHL test 058]` icon opened the legacy jQuery confirmation dialog. The original modal heading had extra text beyond the exact case label, so the bridge was corrected to match a heading *containing* `Nhận hàng` rather than requiring string equality; other safeguards remained mandatory. The checked modal `Đồng ý [open]` was then clicked. These `CONTROL_CLICKED` results alone are not proof of business success.
3. Independent post-transaction **read-only SQL query** of clone (GitHub Actions [run 47277441493](https://github.com/ngocnhanvo/windows-ai-bridge/actions/runs/47277441493)) returned exactly one line: `sochungtu=DSDH/3043/26`, `so_po=058/NY/PP-USA-26`, `trangthai=DANHAN`, `md_trangthai_id=HIEULUC`, `sothutu=10`, `sl_dathang=12`, `gianhap=2717900.00`, `giadoichieu=2696000.00`, `giachuan=2696000.00`, `chenhlechgia=21900.00`; UDF expected AHL price also `2696000.00`. Before receipt `trangthai=DAGUI`, `giadoichieu=NULL` (read-only source/DB run `47275857298`).
4. **Fresh browser grid.read after receipt** returned selected master `DSDH/3043/26`, `058/NY/PP-USA-26`, **Đã nhận**; detail `gridMD_01_DDSDHJQGS` selected row STT 10, **Đang hoạt động**, quantity **12**, Giá AHL **2,696,000**, Giá ANCO **2,717,900**, **Chênh lệch ANCO - AHL 21,900**. The UI values match independently queried clone SQL values.

**Acceptance result:** Real *Nhận hàng* end-to-end for the single valid-price order 058: **PASS** (UI click + DB mutation + UI re-read). ANCO incoming price remained unchanged, AHL price populated, computed difference correct. No unintended additional order was selected. This result does **not** prove rejection/rollback for orders with missing or zero prices, visual computed CSS red color (not read from DOM), other cases of receipt/import, or downstream production/stock/shipment workflows. These remain separate UAT items. Do not deploy or merge into Azure `master` merely on the basis of the single successful test.


## 16. Implemented early AHL-price snapshot on IIS clone — 2026-12-04 (pending new-order UAT)

**Scope:** Windows local source `D:\HeThongs\anhiepluc\eman_ver3`, existing local checkout `dev` HEAD `5caebcbb`, SQL catalog `emanAnHiepLuc.31.10.26`. No Azure production/master push, no local `web.config` edit, no existing order rewrite. The local working tree contains the implementation; no claim of production deployment.

**Changed local source files:**
- `Controller/PublicFunction/API_GuiNhanDonHang.ashx`: `NhanDonHang` now snapshots `c_dongdsdh.giadoichieu` immediately during transfer import from the AHL `GET_GiaBanSPtheoNgay` UDF, matching imported code against `md_sanpham.ma_sanphamcu`, using customer `ANCOTRADING` and AHL order creation day (`ngaytao`). Retains imported `gianhap` and sets `chenhlechgia = gianhap - giadoichieu` within the existing EF transaction. If product or AHL price is missing, stores snapshot 0 for warning; missing incoming ANCO price is also treated as 0, without discarding the incoming order.
- `Controller/JQGridModify/JQGridMD_00_DSDHJQGSModify.ashx`: `Nhận hàng` now preserves non-null snapshots, only evaluates original price UDF when `giadoichieu IS NULL` for legacy imports. Existing guards block AHL or ANCO price <= 0, existing rollback remains in place. Snapshot differences are warning-only.
- Backup location outside site: `D:\HeThongs\local-agent\backups\ahl-early-price-20261204`.
- Lessons recorded locally in `docs/AGENT_EXPERIMENTAL_LESSONS.md`, marker `AHL_EARLY_PRICE_SNAPSHOT_20261204`.

**Fresh verification evidence:** private Windows self-hosted GitHub Actions run [47280462276](https://github.com/ngocnhanvo/windows-ai-bridge/actions/runs/47280462276) succeeded:
- Two-file source patch static guards + `git -c core.whitespace=cr-at-eol diff --check`: PASS.
- `GET /anhiepluc/Controller/PublicFunction/API_GuiNhanDonHang.ashx?oper=__ahl_compile_probe`: HTTP 200 without sending order data, verifying WebForms handler compiled and loaded.
- Independent read-only SQL clone: known product `52-32400-S1-01` snapshot UDF yields `2696000` on `2026-12-04`; nonexistent product produces no row and thus new-code fallback 0; previously received PO 058 remains `DANHAN` with ANCO `2717900`, AHL `2696000`, delta `21900`.
- Fresh Chrome UI grid on the existing received PO 058 still shows AHL 2,696,000, ANCO 2,717,900, difference 21,900. This is not a new-order import test.
- One-off bridge audit/patch workflows were removed after verification; test logs and this checkpoint remain.

**UAT not yet done:** a completely NEW order must be transferred from local/test ANCO to local/test AHL, then `Nhận hàng` tested with both valid and zero/missing prices, and CSS red warning computed from DOM. Do not claim end-to-end early-snapshot PASS or merge Azure `master` until this is completed.


## 17. Live UI + SQL acceptance of freshly resent PO 058 — 2026-12-04 (AHL CLONE ONLY)

**Result:** early price snapshot, both zero-price receipt blocks, and valid-price receipt were verified end-to-end against **the newly resent** `058/NY/PP-USA-26` / `DSDH/3043/26`. No Azure production change, no `web.config` synchronization, no new branch created.

**Before receipt:** AHL Chrome `http://localhost/anhiepluc/MainPage.aspx`, menu **Đơn hàng (Anco + Nexx)**, with exactly one selected master row. Read from master/detail `gridMD_00_DSDHJQGS` / `gridMD_01_DDSDHJQGS`: *Chưa nhận*, detail line 10, quantity 12, AHL 2,696,000, ANCO 2,717,900, delta 21,900. Independent local SQL clone `emanAnHiepLuc.31.10.26`: one PO/header/detail, `DAGUI/SOANTHAO`, `gianhap=2717900`, `giadoichieu=2696000`, `chenhlechgia=21900`. This proves the price was persisted **before** clicking Nhận hàng after ANCO resent the order. Read-only checkpoint: [run 47281768275](https://github.com/ngocnhanvo/windows-ai-bridge/actions/runs/47281768275).

**Zero-price rejection tests (real UI modal and backend, test clone only):**
1. Temporarily set `c_dongdsdh.giadoichieu=0` for precisely the single guarded row (recorded snapshot before mutation). UI read 0/2,717,900; click footer `Nhận hàng [AHL test 058]` and guarded `Nhận hàng 058 — Đồng ý`. Independent SQL check after click confirmed `DAGUI/SOANTHAO`, AHL price still 0 during the test (business transaction refused). Finally automatically restored AHL price 2,696,000. **PASS**, [run 47283291671](https://github.com/ngocnhanvo/windows-ai-bridge/actions/runs/47283291671).
2. Temporarily set `c_dongdsdh.gianhap=0` for the same guarded row. UI read 2,696,000/0, delta -2,696,000; click identical guarded UI confirmation. Independent SQL check confirmed `DAGUI/SOANTHAO` (refused). Finally restored ANCO price 2,717,900. **PASS**, [run 47284038375](https://github.com/ngocnhanvo/windows-ai-bridge/actions/runs/47284038375).

**Safety and test-harness lesson:** `c_dongdsdh` has `update_selectoption_c_dongdsdh` AFTER UPDATE trigger, which calls `admin_updateSelection`. It updates `md_dbbiendong` and potentially `ad_selectop_save`; hence ADO.NET `ExecuteNonQuery` returned aggregate affected rows rather than 1 for an exact one-row UPDATE. An initial trial aborted on that incorrect test assertion; the affected test price was **recovered immediately** and verified before retesting ([recovery run 47282557669](https://github.com/ngocnhanvo/windows-ai-bridge/actions/runs/47282557669)). The corrected test uses SQL `SET NOCOUNT ON; UPDATE ...; SELECT @@ROWCOUNT` plus a `finally` restore. Both final zero-price runs succeeded and restored original values. Do not re-use `ExecuteNonQuery() == 1` for this triggered table.

**Valid-price receipt:** After both restores, fresh Chrome UI read `Chưa nhận` with both original prices/delta, with exactly one master row selected. Clicked guarded `Nhận hàng` and `Đồng ý` on PO 058. Fresh UI read **Đã nhận**, detail AHL 2,696,000, ANCO 2,717,900, delta 21,900. Independent SQL post-receipt confirmed one header/line, `DANHAN/HIEULUC`, `gianhap=2717900`, `giadoichieu=2696000`, `chenhlechgia=21900`, quantity 12. Therefore the early AHL snapshot was **preserved on receipt** and differing prices did **not** block it. **PASS**, [run 47285216914](https://github.com/ngocnhanvo/windows-ai-bridge/actions/runs/47285216914).

**Not proven in this UAT:** computed red CSS color inspected from the actual browser DOM (the formatter source declares `#d00`; grid reads only cell text, not computed style), other order variants, production workflow, manufacturing/stock/shipping downstream. Do not equate price/receipt PASS with downstream production UAT.

# Kế hoạch tích hợp Cost Guard cho notebook 11 — Basalt

**Tiến độ: 4/13.** Đã chuẩn bị Google Drive. Bước 5: tích hợp và kiểm thử Cost Guard trên máy local trước khi bật GPU. Notebook hiện chưa có cơ chế này.

Chỉ dùng [11_serve_qwen4_basalt.ipynb](notebooks/11_serve_qwen4_basalt.ipynb): Qwen4 35B NVFP4 + DFlash2, Basalt trên G4 (Blackwell), giữ nguyên context 1M (`CTX = 1048576`) và toàn bộ cấu hình model, engine, inference của notebook gốc. Không tải model dự phòng, không chuyển engine khi lỗi. Client dự kiến là 9Router qua API tương thích OpenAI. Xem [báo cáo chi phí](COST_REPORT.md).

## 1. Ngân sách và ngưỡng bảo vệ

Dùng số dư Google AI Ultra đã ghi nhận là **2.500 CU** làm ngân sách gốc, cho phép dùng tối đa 2.400 CU theo ước tính và giữ lại 100 CU. Không giả định Google cấp lại 2.500 CU mỗi tháng. Không đặt lại ngân sách khi chạy cell hoặc mở phiên mới.

| Đã dùng | Số dư ước tính (CU) | Trạng thái | Hành động |
| --- | ---: | --- | --- |
| Dưới 85% | > 375 | NORMAL | Nhận request bình thường. |
| Từ 85% | ≤ 375 | WARNING_85 | Cảnh báo lần đầu. |
| Từ 90% | ≤ 250 | WARNING_90 | Cảnh báo ngân sách thấp. |
| Từ 94% | ≤ 150 | CRITICAL | Chỉ nhận inference có giới hạn output rõ ràng, tối đa 4.096 token. |
| Từ 95% | ≤ 125 | DRAINING | HTTP 403 cho inference mới, cấm khởi động dịch vụ. Tắt ngay nếu không còn tác vụ; chờ tối đa 120 giây nếu còn. |
| Từ 96% | ≤ 100 | SHUTDOWN | Ngắt cả stream đang chạy và yêu cầu giải phóng GPU. |

Áp dụng mức nghiêm ngặt nhất, kể cả khi khởi động. Mỗi cảnh báo phát một lần mỗi phiên. Mốc 96% là giới hạn trên theo ước tính, không phải mục tiêu tiêu hết CU. Không chờ hết thời gian drain nếu đã chạm 96%, hết 4 giờ hoặc có lỗi an toàn. Khi dịch vụ đã tắt, client có thể mất kết nối thay vì nhận HTTP 403.

## 2. Cách tính CU và vòng đời phiên (03, 07, 13)

Chỉ dùng một GPU runtime. Khi bắt đầu phiên mới, đọc `Available compute units` và `Usage rate` từ **Runtime → View resources**. Chưa xác minh được API công khai để đọc số dư trực tiếp. Không dùng tốc độ mặc định.

- Số dư phải hữu hạn, không âm; tốc độ phải hữu hạn và dương. Thiếu dữ liệu, giá trị không hợp lệ hoặc số dư trên 2.500 CU: không mở dịch vụ. Nếu được cấp thêm CU, yêu cầu xác nhận ngân sách và tính lại ngưỡng trước khi dùng. Nếu không lấy được số liệu, chọn **Runtime → Disconnect and delete runtime**.
- Tính từ lúc đọc số dư bằng `time.monotonic()`. Tốc độ an toàn = tốc độ nhập × 1,15 (biên 15%). Số dư ước tính = số dư đầu phiên − tổng (số giây từng khoảng × tốc độ an toàn của khoảng / 3.600). Chỉ làm tròn khi hiển thị. Ví dụ 1.650 CU, 11 CU/giờ, 4 giờ → còn 1.599,40 CU theo ước tính.
- Nếu quan sát thấy tốc độ tăng, cập nhật ngay và áp dụng mức cao hơn cho cả khoảng chưa đối chiếu từ lần đọc trước. Không tự giảm tốc độ trong phiên. Nếu có số dư mới, lấy số nhỏ hơn giữa số đọc và ước tính tại cùng thời điểm làm mốc tiếp theo, không trừ lại thời gian cũ. Sai số nhập liệu, thay đổi tốc độ chưa báo và độ trễ thu hồi GPU có thể làm số dư thực tế dưới 100 CU.
- Khởi tạo Guard trước khi mount Drive. Giới hạn phiên 4 giờ tính từ lần khởi tạo đầu tiên, gồm cài đặt và tải model. Chạy lại cell hoặc restart kernel trên cùng runtime phải giữ `session_id`, mốc thời gian, số dư, cảnh báo và khóa; không tạo thêm monitor. Chỉ tạo phiên mới khi xác định được runtime mới. Nếu không thể xác minh trạng thái cũ, chặn API và yêu cầu ngắt runtime.

## 3. Kế hoạch tích hợp theo cell gốc

### Cell mới trước cell 1: điều phối và giám sát (01, 04, 07, 11)

- [ ] Tách quyết định ngân sách khỏi thao tác Colab, Drive và mạng để có thể dùng đồng hồ giả khi kiểm thử. Lưu trạng thái dùng chung giữa kernel, proxy và monitor tại `/content/cost_guard/state.sqlite`, không phụ thuộc Drive. Gồm định danh runtime và phiên, các mốc monotonic, dữ liệu CU, trạng thái, heartbeat, hoạt động cuối, request đang xử lý, khóa và lý do shutdown.
- [ ] Guard cập nhật heartbeat và tính lại giới hạn mỗi 15 giây, độc lập với cell 9. Proxy tự kiểm tra mỗi lần nhận request. Watchdog chạy ở process riêng, theo dõi cả khi kernel dừng. Khi tuổi heartbeat đạt 45 giây, chặn ngay request mới và kích hoạt shutdown. Trạng thái mất, hỏng hoặc không đọc được: không chuyển request, không restart. Nếu không thể gọi API Colab từ watchdog, dừng dịch vụ, ghi cảnh báo và yêu cầu ngắt runtime thủ công; không coi đây là đã thu hồi GPU.
- [ ] Trong cùng transaction, kiểm tra trạng thái mới nhất và đăng ký request trước khi chuyển upstream. Quản lý request theo ID và process sở hữu; giải phóng đúng một lần khi hoàn tất, lỗi, timeout hoặc client ngắt. Khi proxy chết, hủy tác vụ còn sót hoặc dừng dịch vụ nếu không xác định được trạng thái. Không để bộ đếm treo hoặc âm.

### Cell 1–4: môi trường và Basalt (10)

- [ ] Kiểm tra khóa trước mỗi bước. Dừng trước khi tải nếu thiếu G4 Blackwell, driver R580+, glibc 2.38+, CUDA 13, thư viện hoặc dung lượng cần thiết. Không chuyển sang notebook khác. Nếu không thể tiếp tục, kích hoạt shutdown.
- [ ] Chỉ lấy `LLM_API_KEY`, `CF_TUNNEL_TOKEN`, `CF_HOSTNAME` từ Colab Secrets. Thiếu, rỗng hoặc không có quyền đọc: không mở dịch vụ. Không tự sinh key, không đọc `secrets.json`. Giữ nguyên `BASALT_CMD` và các tham số inference. Cost Guard chỉ kiểm soát việc nhận request và vòng đời dịch vụ, không sửa payload hay cấu hình model.

### Cell 5–6: proxy và tunnel (04–06, 08–10)

- [ ] Chỉ mở tunnel cố định tới proxy `127.0.0.1:8000` sau khi Basalt sẵn sàng và Guard hợp lệ. Không dùng Quick Tunnel. Không in key hoặc token ra output, log hay lỗi. Kiểm tra Bearer key trước khi đọc body inference. Kiểm tra lại ngân sách trước khi chuyển upstream, không gửi HTTP 200 keepalive cho request bị chặn.
- [ ] Chỉ tính hoạt động của inference hợp lệ: `POST /v1/chat/completions` và `POST /v1/completions` nếu hỗ trợ. Bắt đầu tính idle khi server sẵn sàng. Tắt khi không có inference đang chạy và đã đủ 15 phút kể từ lần hoàn tất hợp lệ gần nhất hoặc lúc sẵn sàng nếu chưa có lượt nào. `/health`, `/v1/models`, `OPTIONS`, keepalive, sai key và request bị từ chối không reset idle.
- [ ] Khi CRITICAL, yêu cầu đúng một trong `max_tokens`, `max_completion_tokens`, là số nguyên từ 1 đến 4.096. Thiếu, trùng, sai kiểu hoặc vượt hạn mức: HTTP 400, không tự sửa payload. Khi DRAINING, quy tắc 403 được ưu tiên cho inference đã xác thực.
- [ ] Giới hạn body 32 MiB (HTTP 413), tối đa 4 inference đồng thời (lượt thứ 5 nhận HTTP 429), giới hạn kết nối upstream và queue tối đa 16 chunk × 64 KiB mỗi stream; áp dụng backpressure khi đầy. Không giữ body chờ vô hạn.
- [ ] Timeout toàn request 900 giây kể từ lúc nhận, tối đa 180 giây liên tục không có dữ liệu từ upstream, kể cả chờ header. Keepalive do proxy tạo không reset timeout. Hủy upstream, trả 504 nếu chưa gửi header, nếu đã stream thì kết thúc với lỗi và giải phóng lượt. Hạn drain và giới hạn cứng luôn được ưu tiên nếu đến sớm hơn.

### Cell 7–9: shutdown và báo cáo (01, 02, 11, 14)

- [ ] Thử chat, hiển thị trạng thái và cho phép shutdown thủ công qua cùng quy trình. Cell 9 giữ kiểm tra sức khỏe mỗi 5 phút; mọi lần start/restart phải đồng bộ với khóa shutdown, kể cả khi tiến trình đang được tạo. Không restart trong DRAINING hoặc sau khi khóa.
- [ ] Chỉ một bên thực hiện shutdown cho mỗi phiên. Khóa nhận request và restart trước, dừng tunnel, proxy và Basalt do phiên sở hữu. Chờ tối đa 5 giây mỗi process rồi buộc dừng nếu còn chạy. Gọi lại shutdown không tạo thêm chuỗi cleanup; lỗi một bước không được bỏ qua bước giải phóng runtime.
- [ ] Giới hạn ghi lịch sử Drive 3 giây, không chờ vô hạn khi mount bị treo. Luôn thử `runtime.unassign()` nếu môi trường hỗ trợ, kể cả khi cleanup hoặc ghi log thất bại. Nếu trả lỗi rõ ràng, thử lại tối đa 2 lần cách nhau 5 giây. Nếu sau 15 giây chưa có kết quả, báo chưa xác nhận, không gọi chồng. Khi lỗi hoặc chưa xác nhận, hướng dẫn **Runtime → Disconnect and delete runtime**. Chỉ xác nhận đã trả GPU sau khi kiểm tra Colab không còn phiên hoạt động.
- [ ] Ghi `MyDrive/models/cost_guard/sessions.jsonl` khi mount thành công, đổi mức cảnh báo và yêu cầu shutdown, không ghi mỗi heartbeat. Báo cáo gồm thời điểm UTC, `session_id`, trạng thái, lý do, CU đầu phiên, CU đã dùng và còn lại **ước tính**, tốc độ nhập, biên an toàn, thời lượng, tổng request đã nhận và số đang xử lý. Không lưu prompt, body, header, key hay token. Không dùng log Drive để cấp quyền hoặc mở khóa phiên.

## 4. Tiêu chí kiểm thử bước 5 (12)

Chưa chạy. Dùng đồng hồ giả, proxy local, upstream giả và mô phỏng thao tác process, Drive, Colab. Không cần GPU hoặc Secrets thật. Chỉ đánh dấu bước 5 khi ghi nhận kết quả từng nhóm; việc thu hồi GPU thực tế thuộc bước 13.

| ID | Tình huống | Kết quả bắt buộc |
| --- | --- | --- |
| B01 | Với từng mốc 375, 250, 150, 125, 100 CU: thử cao hơn 0,01, đúng mốc và thấp hơn 0,01 | Đúng mức theo bảng, không làm tròn trước khi so sánh, cảnh báo không lặp |
| B02 | Khởi động với 2.500, 125, 100, 50 hoặc 0 CU | Chỉ 2.500 cho chạy; các trường hợp còn lại không mở API, yêu cầu shutdown |
| B03 | Thiếu số liệu, số âm, NaN, vô cực, tốc độ 0; cập nhật tốc độ tăng | Chặn cấu hình sai; tính đúng biên 15%, không tính trùng hoặc gia hạn phiên |
| B04 | Đủ 4 giờ lúc tải model hoặc streaming; idle đủ 15 phút | Tắt đúng hạn; idle không ngắt inference hợp lệ đang chạy |
| B05 | CRITICAL: 4.096, 4.097, thiếu hoặc trùng trường token; body quá lớn; 5 lượt đồng thời | Áp dụng đúng giới hạn, không chuyển request bị từ chối đến Basalt |
| B06 | Thiếu từng Secret, thiếu GPU hoặc thư viện | Không mở tunnel tạm, không lộ Secrets, không chạy engine khác |
| T01 | Heartbeat ở 44,99 và 45 giây | Từ 45 giây không nhận request, watchdog yêu cầu shutdown |
| T02 | Monitor restart đồng thời với shutdown | Không còn dịch vụ được khởi động lại sau khóa |
| T03 | Nhiều request cùng lúc tại 95% | Không nhận lượt mới sau khóa; hết lượt cũ thì tắt ngay, tối đa 120 giây |
| T04 | Stream đang chạy chạm 96% | Ngắt ngay, không đợi hết drain |
| T05 | Drive không mount, ghi lỗi hoặc treo | Không phụ thuộc Drive để khóa API; vẫn thử giải phóng runtime |
| T06 | `runtime.unassign()` lỗi hoặc treo | Retry đúng giới hạn khi lỗi, không gọi chồng, không báo thành công giả |
| T07 | Proxy crash hoặc client ngắt giữa stream | Không giữ lượt ảo; không xác minh được thì tắt an toàn |
| T08 | Rerun cell, restart kernel cùng runtime, runtime mới | Không reset phiên cũ hoặc nhân đôi monitor; phiên mới yêu cầu số dư mới |
| T09 | `/v1/models` mỗi 5 phút, `/health`, `OPTIONS`, keepalive | Vẫn tắt sau 15 phút không có inference |
| T10 | Sai key hoặc request bị từ chối liên tục | Không reset idle, không chuyển upstream |
| T11 | Upstream im lặng 180 giây hoặc request đủ 900 giây | Hủy request, giải phóng lượt, không nhầm keepalive với dữ liệu |
| T12 | State mất, hỏng hoặc không đọc được | Chặn request và restart, không tạo lại phiên để bỏ khóa |
| T13 | Gọi shutdown nhiều lần, process không chịu dừng | Chỉ một chuỗi cleanup, buộc dừng sau timeout |
| T14 | Đồng hồ hệ thống tiến hoặc lùi | Thời lượng và CU dựa trên monotonic không thay đổi theo đồng hồ hệ thống |
| T15 | Số dư trên 2.500 CU | Chặn khởi động đến khi xác nhận lại ngân sách |

## 5. Checklist setup từng bước

- [x] 1. Ghi nhận số dư ban đầu và gói Google AI Ultra.
- [x] 2. Chỉ dùng notebook 11 (Basalt), ngưỡng shutdown 96%.
- [x] 3. Lập kế hoạch Cost Guard.
- [x] 4. Đã tạo `models/cost_guard/` trên Drive để lưu lịch sử CU và lý do shutdown. Basalt không cần `models/bin/`; cứ giữ thư mục này trống.
- [ ] 5. Tích hợp Cost Guard và chạy các kiểm thử mô phỏng ở mục 4 trước khi bật GPU.
- [ ] 6. Đối chiếu [chính sách Colab](https://research.google.com/colaboratory/faq.html) với mục đích sử dụng. Chỉ cấu hình Cloudflare Tunnel cố định nếu phù hợp; xem [README](README.md), mục 2.
- [ ] 7. Chuẩn bị `CF_TUNNEL_TOKEN`, `CF_HOSTNAME`, `LLM_API_KEY`. Dùng Colab Secrets, không ghi giá trị vào repo, output hoặc log.
- [ ] 8. Upload notebook đã tích hợp lên Colab, cấp quyền đọc các Secrets cần thiết cho notebook.
- [ ] 9. Chọn **Runtime → Change runtime type → G4**. Nếu không có G4 thì dừng. Sau khi kết nối, đọc số dư và tốc độ thực tế, chạy cell Cost Guard trước các cell khác. Không dùng **Run all** trong lần đầu.
- [ ] 10. Mount Drive, kiểm tra môi trường, cài Basalt và tải gói `.basalt` (~44 GB) vào `/content/models/basalt` trên ổ tạm. Nếu không tương thích hoặc không đủ dung lượng, chọn **Runtime → Disconnect and delete runtime**.
- [ ] 11. Khởi động server, proxy và tunnel. Kiểm tra chat và giám sát.
- [ ] 12. Cấu hình 9Router với model `qwen4-35b`, URL `https://<CF_HOSTNAME>/v1` và API key tương ứng.
- [ ] 13. Thử shutdown với giới hạn phiên ngắn, không đợi tiêu hết CU. Xác nhận client không gửi được request mới và Colab hiển thị `0 active sessions`. Nếu runtime vẫn còn, chọn **Runtime → Disconnect and delete runtime**.

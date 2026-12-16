# Báo cáo chi phí ngoài dự kiến: colab-llm

Phạm vi: các khoản tốn kém dễ bị bỏ sót khi dùng các notebook trong `notebooks/`, kèm cách giảm. Giá và chính sách được kiểm tra ngày 2026-12-14 và có thể thay đổi. Mọi phép tính bên dưới là **giả định minh họa**. Số liệu thực tế phải đọc trong Colab (Runtime → View resources) và trên hóa đơn.

## 1. Compute unit (CU) và số tiền thực trả

| Dữ kiện | Nguồn |
| --- | --- |
| Pay As You Go: $9.99/100 CU, $49.99/500 CU. Pro: $9.99/tháng (100 CU). Pro+: $49.99/tháng (600 CU). CU **hết hạn sau 90 ngày**. | [Colab pricing](https://colab.research.google.com/signup/pricing) (bản [fr](https://colab.research.google.com/signup?hl=fr) có ghi rõ thời hạn 90 ngày) |
| Hết CU thì tài khoản quay về chính sách của gói miễn phí. Máy có thể bị thu hồi ngay. | [Colab FAQ](https://research.google.com/colaboratory/faq.html#usage-limits) |
| Repo ước tính "G4 bật mỗi giờ tốn khoảng 11 CU". **Đây là số của repo, không phải số Google công bố.** | `README.md` mục 3 |

Chi phí bị tính theo **thời gian runtime được cấp phát**, không theo token. Máy rảnh vẫn mất tiền như máy đang chạy hết công suất.

Quy đổi giả định với giá 11 CU/giờ:
- Pay As You Go: 11 × $0.0999 ≈ **$1.10/giờ G4**
- Pro+: 11 × ($49.99/600) ≈ **$0.92/giờ**
- Pro: 100 CU ≈ **9 giờ G4/tháng**

## 2. Những chỗ tốn tiền ngoài dự kiến, riêng cho repo này

### 2.1 Cell giám sát chạy mãi (khoản lớn nhất)
- Cell cuối của các notebook từ 02 đến 11 là vòng `while True` kiểm tra mỗi 5 phút. Cell này cố ý giữ cho code luôn đang chạy để Colab không coi máy là rảnh (`08_serve_qwen4.ipynb`, bước 8). FAQ xác nhận: *"Idle timeouts only apply if code execution terminates"*.
- Hệ quả: quên tắt máy thì runtime chạy đến giới hạn tối đa (Pro+ khoảng 24 giờ) hoặc đến khi hết CU.
- Bấm dừng cell giám sát **không** giải phóng GPU, vì server và tunnel vẫn chạy (comment trong notebook ghi rõ điều này).
- Ví dụ giả định: để máy chạy qua đêm 10 giờ = 110 CU ≈ $11. Con số này **lớn hơn toàn bộ 100 CU/tháng của Pro**. Bỏ quên trọn 24 giờ = 264 CU ≈ $26.
- Cách giảm:
  - Dùng xong thì chọn Runtime → **Disconnect and delete runtime**, hoặc bỏ comment `runtime.unassign()` (có sẵn ở cell 7 của mỗi notebook).
  - Nên thêm giới hạn thời gian vào vòng giám sát, ví dụ thoát và gọi `runtime.unassign()` sau N giờ hoặc khi không có request trong M phút. Repo hiện **chưa có** cơ chế này.

### 2.2 Chi phí khởi động lặp lại mỗi phiên
- Mỗi phiên tải lại model từ Hugging Face về ổ của VM: khoảng 60 GB (08/09), 97 GB (07), 106 GB (05). Repo cho biết lần chạy đầu mất **15–20 phút** (`README.md` mục 3).
- Bản build lỗi thời bị xóa và build lại: khoảng 6 phút với llama-server, khoảng 25 phút với engine GLM của notebook 04.
- Ví dụ giả định: một lần khởi động lạnh 20 phút ≈ 3.7 CU. Bật tắt 3 lần/ngày tốn khoảng 11 CU, tức một giờ G4 không dùng được việc gì.
- Cách giảm:
  - Gom việc vào một phiên dài thay vì bật tắt nhiều lần.
  - Giữ nguyên cache `MyDrive/models/bin` để không phải build lại.
  - Đừng xóa file `.built` đi kèm bản build.

### 2.3 Hết CU thì máy có thể bị thu hồi ngay
FAQ: *"You can expect to experience backend termination if you exhaust your available compute units"*. Khi đó công sức khởi động ở mục 2.2 bị mất trắng. Nên kiểm tra số dư trước khi Run all, và đặt nhắc nhở mua thêm trước khi số dư về 0.

### 2.4 Giới hạn sử dụng của Colab
- Không có GPU nào được bảo đảm. Giới hạn sử dụng, thời gian chờ khi rảnh và thời gian sống tối đa đều thay đổi theo thời điểm và không được công bố ([FAQ](https://research.google.com/colaboratory/faq.html#resource-limits)). README cũng ghi nhận G4 thường xuyên báo "Service Unavailable".
- **Thời gian chạy:** chỉ Pro+ được chạy liên tục tới 24 giờ. Các gói khác *"at most 12 hours"*. README ghi "tối đa khoảng 24 giờ" và nói Pro hay Pro+ đều được. Người dùng Pro nên tính theo mốc 12 giờ và để tab trình duyệt luôn mở.
- **Rủi ro chính sách** `[INFERENCE]`: FAQ cấm trên mọi runtime *"web service offerings not related to interactive compute"* và *"connecting to remote proxies"*. Repo phơi API ra Internet qua Cloudflare Tunnel cho client bên ngoài, và notebook 03 phục vụ 4 người dùng cùng lúc. Cách dùng này có thể bị hệ thống chống lạm dụng chấm điểm. Bị thu hồi thì mất CU đã tiêu và có thể ảnh hưởng tài khoản. Nên giữ ở mức dùng cá nhân, có tương tác, và không chia sẻ endpoint rộng rãi.
- **Không lách giới hạn bằng nhiều tài khoản.** FAQ cấm rõ việc này.

### 2.5 Lưu trữ (Drive và ổ đĩa VM)
- Các notebook hiện tại chỉ lưu bản build (cỡ trăm MB, riêng GLM khoảng 670 MB) và `secrets.json` lên Drive. Model nằm trên ổ VM và mất khi tắt máy.
- **Ngoại lệ:** `01_download_to_drive.ipynb` ghi 29 GB lên Drive, vượt mức 15 GB miễn phí dùng chung cho Gmail, Drive và Photos ([Google storage](https://support.google.com/accounts/answer/9312312)). Muốn dùng notebook này phải mua Google One. Notebook 01 hiện không còn cần nữa (README mục 6), đừng chạy nó.
- Mua thêm dung lượng Drive **không** làm ổ đĩa VM lớn hơn ([FAQ](https://research.google.com/colaboratory/faq.html)). File trong thùng rác vẫn chiếm quota cho đến khi dọn thùng rác.
- Ảnh tạo ra nằm ở `/content/ComfyUI/output` và **mất khi tắt máy**. Nếu sau đó phải vẽ lại thì mất thêm giờ GPU. Lệnh `rsync` sang Drive có sẵn trong notebook 10, hãy chạy nó trước khi tắt máy. Ảnh 16MP khá nặng, nên dọn định kỳ để không vượt 15 GB.

### 2.6 Cloudflare và tên miền
- Cloudflare Tunnel: *"Available on all plans"*, tức gói miễn phí cũng dùng được ([docs](https://developers.cloudflare.com/tunnel/)).
- Chi phí thực sự là **tên miền phải gia hạn hằng năm**. Cloudflare Registrar bán theo giá gốc, không cộng thêm ([docs](https://developers.cloudflare.com/registrar/)). Ví dụ giả định khoảng $10–12/năm cho `.com`, tương đương 1 tháng Pro.
- **Cách A (`trycloudflare.com`) có giới hạn gây lãng phí.** Theo [Quick Tunnels](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/):
  - *"do not support Server-Sent Events (SSE)"*
  - tối đa 200 request đồng thời, vượt mức trả 429
  - không bảo đảm uptime
  - đổi hostname mỗi lần tạo

  README lại khuyên bật stream (tức SSE), và proxy keepalive của repo dựa vào SSE. Kết quả có thể là stream lỗi, client gửi lại, GPU tính lại từ đầu. Nếu dùng nhiều thì nên chuyển sang Cách B/C.
- Comment trong repo nói timeout của Cloudflare là 100 giây. Tài liệu hiện tại ghi **125 giây** ([Error 524](https://developers.cloudflare.com/support/troubleshooting/http-status-codes/cloudflare-5xx-errors/error-524/)). Proxy gửi keepalive sau 20 giây nên vẫn an toàn. Chỉ cần sửa comment.

### 2.7 Key
- Nếu không đặt `LLM_API_KEY`, mỗi phiên sinh key ngẫu nhiên và **in ra output của cell**. Output này được lưu vào `.ipynb` trên Drive và lộ ra nếu chia sẻ notebook. Cách giảm: Edit → Notebook settings → *Omit code cell output* ([FAQ](https://research.google.com/colaboratory/faq.html)).
- Cách B/C dùng domain cố định cùng key cố định, nên một key bị lộ vẫn dùng được qua mọi phiên.
  - Key được lưu dạng văn bản thường ở `~/.colab-llm-secrets.txt` (do `scripts/setup_tunnel.sh` tạo), trong `.env` và trong `MyDrive/models/secrets.json`. `.env` và `secrets.json` đã có trong `.gitignore`.
  - Người lạ không làm tăng CU theo giờ, nhưng chiếm slot và VRAM, khiến bạn phải giữ máy lâu hơn. Ảnh của họ còn tạo ra rủi ro chính sách ở mục 2.4.
  - Cách xử lý khi nghi lộ: đổi `LLM_API_KEY` và chạy lại notebook. Nếu token tunnel cũng lộ thì xóa tunnel rồi tạo lại.

### 2.8 Retry và các request bị lặp
- Proxy keepalive trả `200` trước khi upstream trả lời, nên lỗi upstream nằm trong body thay vì HTTP status. Khi client ngắt kết nối, proxy hủy luôn request upstream (`task.cancel()` trong `PROXY_CODE`). Điểm này tốt.
- Rủi ro: nhiều client tự gửi lại khi gặp lỗi kết nối, 408, 429 hoặc lỗi 5xx. Ví dụ OpenAI Python SDK *"retried 2 times by default"* ([README SDK](https://github.com/openai/openai-python#retries)). Với prompt dài, mỗi lần gửi lại là phải đọc lại input từ đầu.
  - Ví dụ giả định: prompt 1M token với llama.cpp mất khoảng 5 phút trước khi ra token đầu (notebook 08 ghi "mất vài phút"). Bị gửi lại 2 lần thì thành 15 phút ≈ 2.75 CU, và 1 trong 4 slot bị chiếm suốt thời gian đó.
  - Cách giảm: đặt `max_retries=0` hoặc 1 cho client gửi prompt dài. Trong khi chờ token đầu thì đừng bấm "regenerate". `chat.py` không tự gửi lại và có timeout 600 giây.
- Cell giám sát chỉ khởi động lại llama-server sau 3 lần health check thất bại liên tiếp, cách nhau 5 phút. Một lần đọc input rất dài vượt quá khoảng thời gian này sẽ bị kill, và phải tính lại từ đầu sau khi nạp lại model.

### 2.9 Context dài
- Mặc định của repo là context 1M (03, 08, 09, 11), 512K (02, 07) và 128K (06).
- Input dài tốn thời gian GPU theo giờ:
  - Basalt đọc khoảng 25–34 nghìn tok/s, nên 1M token mất khoảng 30–40 giây.
  - llama.cpp mất vài phút.
  - GLM (04) đọc input dài chậm.
- Prefix cache trúng 97–99.7% thì token đầu chỉ mất 0.5–0.6 giây (README, notebook 08). Đổi system prompt hoặc chèn thời gian ở đầu prompt sẽ làm cache trượt.
- Cách giảm:
  - Giữ phần đầu prompt cố định.
  - Không dán lại toàn bộ tài liệu mỗi lượt.
  - Không cần 1M thì chuyển `LONG_CONTEXT=False`: Qwen3.8 về 256K gốc, tránh được YaRN và tiết kiệm VRAM.

### 2.10 Tạo ảnh (06, 07, 10)
- Notebook 07 ghi mỗi ảnh 16MP mất khoảng 20–40 giây. README nói khoảng 15 giây khi đo với notebook 06.
- Chi phí là giờ G4 bị giữ trong lúc chỉnh prompt bằng tay trên ComfyUI. Ví dụ giả định: 2 giờ thử prompt = 22 CU, dù thời gian GPU thực sự vẽ chỉ khoảng 100 ảnh × 30 giây ≈ 50 phút.
- Cách giảm:
  - Thử ở 2.4MP (`W, H = 2048, 1152` có sẵn trong notebook 07), chỉ chuyển lên 16MP ở lần cuối.
  - Soạn prompt trước khi bật máy.
  - Nếu chỉ cần vẽ ảnh thì dùng notebook 10, vì nó không tải thêm LLM.

## 3. Ví dụ ngân sách tháng (giả định, 11 CU/giờ G4)

| Kịch bản | CU | Gói rẻ nhất có thể | Ghi chú |
| --- | --- | --- | --- |
| 4 phiên × 2 giờ + 4 lần khởi động lạnh × 0.33 giờ | 4×(2+0.33)×11 ≈ 103 | Pro $9.99 + 1 gói 100 CU = $19.98 | Khởi động lạnh đủ để đẩy việc dùng vượt 100 CU |
| 22 ngày × 2 giờ (+ khởi động 0.2 giờ) | 22×2.2×11 ≈ 532 | Pro+ $49.99 (600 CU) | Pro + 5 gói Pay As You Go 100 CU = $59.94, đắt hơn |
| Như trên + 2 lần quên máy qua đêm (10 giờ) | 532 + 220 = 752 | Pro+ + 2 gói 100 CU ≈ $70 | Hai lần quên làm chi phí tăng khoảng 40% |
| Mua gói 500 CU ($49.99) nhưng chỉ dùng 100 CU/tháng | 300 dùng / 500 | — | Khoảng 200 CU (~$20) hết hạn sau 90 ngày |
| Tên miền cho Cách B/C | — | ~$10–12/năm | Cloudflare Tunnel miễn phí |

Công thức: `Chi phí ≈ (giờ dùng + giờ khởi động + giờ bỏ quên) × CU/giờ × giá mỗi CU`. Phần "giờ bỏ quên" là phần nên đưa về 0 trước tiên.

## 4. Checklist hành động
1. Trước khi chạy: kiểm tra số dư CU, ghi lại tốc độ CU/giờ hiện tại trong Colab, đặt hẹn giờ nhắc tắt máy.
2. Sau khi dùng: chọn Disconnect and delete runtime, hoặc chạy `runtime.unassign()`. Chỉ dừng cell giám sát là **chưa đủ**.
3. Gom việc vào ít phiên dài, giữ cache build trên Drive.
4. Dùng streaming thì chọn Cách B/C thay vì `trycloudflare.com`.
5. Đặt `max_retries` thấp cho client gửi prompt dài, giữ phần đầu prompt cố định.
6. Bật *Omit code cell output*, đổi key ngay khi nghi lộ.
7. Không chạy notebook `01`. Đồng bộ ảnh sang Drive trước khi tắt máy và dọn định kỳ.
8. Chọn gói theo mức dùng: dưới khoảng 9 giờ G4/tháng thì Pro. Pro + Pay As You Go hòa vốn với Pro+ ở khoảng 500 CU (≈45 giờ). Chỉ chọn Pro+ sớm hơn mức này nếu cần chạy liên tục 24 giờ. Đừng mua dư Pay As You Go vì CU hết hạn sau 90 ngày.

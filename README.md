# colab-llm

Chạy mô hình lớn trên GPU của Google Colab, nhận về một **địa chỉ tương thích OpenAI + API key**, dùng trực tiếp trong mọi ứng dụng chat (Cherry Studio, Chatbox, Open WebUI, Magpie…).
Có thể cấu hình **tên miền cố định của riêng bạn**, mỗi lần bật máy địa chỉ và key đều không đổi.

---

## 1. Chọn một notebook

| Tôi muốn | Dùng notebook này | Tên model (điền vào client) |
| --- | --- | --- |
| **Nhanh nhất** (chỉ dùng được G4) | `11_serve_qwen4_basalt.ipynb` | `qwen4-35b` |
| **Chất lượng tốt nhất** (G4 / H100 đều được) | `09_serve_qwen4_dflash2.ipynb` | `qwen4-35b` |
| Chat + **tạo ảnh** | `07_serve_qwen4_h3image.ipynb` | `qwen4-35b` (tạo ảnh xem mục 5) |
| Nhiều người dùng cùng lúc | `03_serve_flash_next.ipynb` | `qwen3.8-flash-next` |
| Tổ hợp khác | Xem mục 6 «Tất cả notebook» | |

Tất cả đều cần **Colab Pro / Pro+**, runtime chọn **G4** (96GB VRAM).

---

## 2. Trước lần dùng đầu tiên (chỉ làm một lần)

### Cách A: không cấu hình tên miền (đơn giản nhất, không cần chuẩn bị gì)

Chuyển thẳng tới mục 3. Mỗi lần bật máy sẽ nhận được một **địa chỉ tạm thời** (`xxx.trycloudflare.com`) và một key ngẫu nhiên, notebook sẽ in ra; mỗi lần đều khác nhau nên phải điền lại vào client.

### Cách B: cấu hình tên miền và key cố định — một lệnh duy nhất (Mac / Linux, khuyên dùng)

Cần: một **tên miền đã được quản lý trên Cloudflare** (thêm website trên Cloudflare, làm theo hướng dẫn để đổi DNS server của tên miền sang Cloudflare là xong).

Mở «Terminal», dán dòng dưới đây rồi nhấn Enter, nhập địa chỉ mong muốn theo hướng dẫn (ví dụ `llm.example.com`):

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/crhywun/colab-llm/main/scripts/setup_tunnel.sh)
```

Script sẽ tự cài công cụ của Cloudflare, mở trình duyệt để bạn đăng nhập Cloudflare (chọn tên miền của bạn rồi bấm Authorize), sau đó tạo tunnel, sinh key,
cuối cùng in ra ba giá trị — điền chúng vào Secrets của Colab (xem bước 3 của cách C bên dưới) là xong.
Ba giá trị này cũng được lưu một bản ở `~/.colab-llm-secrets.txt`, sau này quên có thể xem lại.

### Cách C: cấu hình tên miền và key cố định — thao tác hoàn toàn trên web (dùng được cả trên Windows)

Cũng cần một tên miền được quản lý trên Cloudflare.

**Bước 1: Tạo một tunnel trên Cloudflare**

1. Đăng nhập [bảng điều khiển Cloudflare](https://dash.cloudflare.com) → bên trái chọn **Zero Trust** (lần đầu vào sẽ được yêu cầu chọn gói miễn phí).
2. Bên trái chọn **Networks → Tunnels → Create a tunnel**.
3. Loại chọn **Cloudflared**, đặt tên tùy ý (ví dụ `colab-llm`), lưu lại.
4. Trang tiếp theo «Choose your environment» sẽ hiện một lệnh cài đặt, **không cần chạy lệnh đó**, chỉ cần sao chép chuỗi ký tự rất dài bắt đầu bằng `eyJ` bên trong — đây chính là **tunnel token**, tạm ghi vào Notepad.
5. Bấm Next, thêm **Public hostname** (giao diện mới gọi là Published application routes):
   - Subdomain: ví dụ `llm`
   - Domain: chọn tên miền của bạn
   - Service type: **HTTP**
   - URL: **`localhost:8000`**
6. Lưu lại. Địa chỉ cố định của bạn là `https://llm.tên-miền-của-bạn`.

**Bước 2: Nghĩ ra một API key**

Một chuỗi ký tự đủ dài bất kỳ là được (ví dụ dùng trình quản lý mật khẩu để sinh 32 ký tự ngẫu nhiên). Đây là key bạn sẽ điền trong client sau này, đồng thời là mật khẩu đăng nhập trang web tạo ảnh.

**Bước 3: Điền vào Secrets của Colab**

1. Mở [Colab](https://colab.research.google.com), mở một notebook bất kỳ, bấm vào **biểu tượng chìa khóa (Secrets)** ở bên trái.
2. Bấm «Add new secret», thêm ba mục sau (tên phải giống hệt):

   | Tên | Giá trị |
   | --- | --- |
   | `CF_TUNNEL_TOKEN` | Chuỗi `eyJ...` đã sao chép ở bước 1 |
   | `CF_HOSTNAME` | Địa chỉ của bạn, không có `https://`, ví dụ `llm.example.com` |
   | `LLM_API_KEY` | Key đã nghĩ ra ở bước 2 |

3. Secrets gắn với tài khoản Google của bạn, mọi notebook đều dùng được. **Mỗi notebook khi chạy lần đầu sẽ hiện hộp thoại hỏi có cho phép truy cập Secrets không, hãy bấm «Grant access»** (hoặc bật «Notebook access» cho từng mục tương ứng trong bảng chìa khóa).

Làm xong, mỗi lần bật máy địa chỉ và key đều không đổi, chỉ cần cài đặt client một lần.

---

## 3. Mỗi lần sử dụng (3 bước)

1. **Mở notebook**: trong Colab chọn «File → Upload notebook», chọn file trong thư mục `notebooks/` của repo này (đã tải lên một lần thì sau này tìm thấy trong mục «Recent»).
2. **Chọn GPU và chạy tất cả**: menu «Runtime → Change runtime type» chọn **G4** → rồi bấm «Runtime → **Run all**».
   - Giữa chừng sẽ hiện hai hộp thoại: cho phép truy cập Google Drive, cho phép truy cập Secrets, đều bấm đồng ý.
   - Lần chạy đầu tiên phải tải model, biên dịch chương trình, mất khoảng **15–20 phút**; kết quả biên dịch được lưu trên Drive, lần sau nhanh hơn nhiều.
3. **Sao chép địa chỉ**: khi chạy tới bước tunnel, notebook sẽ in ra địa chỉ (hiện dòng `✅` báo địa chỉ cố định + key cố định nghĩa là cách B/C đã cấu hình xong). Điền địa chỉ đó vào client (xem mục 4).

Lưu ý:
- **Cell cuối cùng (giám sát) sẽ chạy liên tục, đừng dừng nó**, cũng đừng đóng tab trình duyệt này — nó có nhiệm vụ ngăn Colab thu hồi máy vì «không hoạt động».
- **Dùng xong nhớ tắt máy**: trước tiên bấm nút dừng bên trái cell cuối cùng, rồi chọn menu «Runtime → **Disconnect and delete runtime**». G4 bật mỗi giờ tốn khoảng 11 compute unit.

---

## 4. Sử dụng trong ứng dụng chat

Trong client, tạo một nhà cung cấp kiểu «**OpenAI compatible**»:

| Điền gì | Giá trị |
| --- | --- |
| API address (Base URL) | `https://địa-chỉ-của-bạn/v1` |
| API Key | Key của bạn (cách A dùng key do notebook in ra) |
| Tên model | Tên model tương ứng trong bảng ở mục 1 |

Nên bật «stream output» (phát trực tuyến).

---

## 5. Tạo ảnh (06 / 07)

06, 07 đồng thời bật tạo ảnh MiniMax H3 Image, dùng **cùng địa chỉ, cùng key** với chat:

- **Vẽ ảnh trên web**: mở `https://địa-chỉ-của-bạn` trên trình duyệt, tên người dùng điền `h3`, mật khẩu điền key của bạn, sẽ thấy giao diện ComfyUI.
- **Gọi bằng chương trình**: dùng API của ComfyUI (`/prompt`, `/history`, `/view`, `/upload/image`), header của request kèm `Authorization: Bearer key-của-bạn`.
- 16MP (ví dụ 3072×5472) mỗi ảnh khoảng 15 giây, chat không bị ảnh hưởng khi đang vẽ ảnh (đã đo thực tế với 06).

---

## 6. Tất cả notebook

| Notebook | Nội dung | Tên model | Context | Đo thực tế |
| --- | --- | --- | --- | --- |
| `08_serve_qwen4` | [Qwen4 35B bản không kiểm duyệt](https://huggingface.co/OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF) Q8, xem được ảnh | `qwen4-35b` | 1M | ✅ 175–235 tok/s; hội thoại 50 nghìn token, token đầu tiên khoảng 0,6 giây |
| `09_serve_qwen4_dflash2` | [Qwen4 bản không kiểm duyệt của dealignai](https://huggingface.co/dealignai/Qwen4-35B-A3B-UNCENSORED-GGUF) Q8 + **tăng tốc DFlash2** (không ảnh hưởng chất lượng, viết code/toán nhanh hơn), xem được ảnh | `qwen4-35b` | 1M | Chưa đo |
| `11_serve_qwen4_basalt` | **Nhanh nhất**: Qwen4 bản không kiểm duyệt ([Shockem/kitaniai NVFP4](https://huggingface.co/Shockem/Qwen4-35B-A3B-Uncensored-NVFP4-Basalt)) + engine [Basalt](https://github.com/jesdga95/basalt) + DFlash2; lượng tử hóa 4 bit, chất lượng tiếng Trung hơi thấp hơn Q8; **chỉ dùng được G4** | `qwen4-35b` | 1M | ✅ Prompt ngắn: code 670–717, toán 600–725, tiếng Trung 270–280 tok/s; dùng thực tế với OpenCode (context 10–50 nghìn) 400–550, gần 1M thì 200–280; đọc văn bản dài 25–34 nghìn tok/s |
| `07_serve_qwen4_h3image` | Qwen4 35B + tạo ảnh H3 Image | `qwen4-35b` | 512K | Chưa đo |
| `06_serve_27b_h3image` | Qwen 3.8 27B + tạo ảnh H3 Image | `qwen3.8-27b` | 128K | ✅ Chat 75 tok/s, ảnh 16MP mất 15 giây |
| `05_serve_dual` | Hai model Flash-Next và 27B, tự chuyển theo tên model (mỗi lúc chỉ tải một model) | Dùng được cả hai | 1M / 512K | ✅ Chuyển đổi 6–9 giây |
| `03_serve_flash_next` | [Qwen 3.8 Flash-Next bản không kiểm duyệt](https://huggingface.co/SC117/Qwen3.8-Flash-Next-GSQ-RCO-abliterated-GGUF) (180B MoE), 4 người dùng cùng lúc được | `qwen3.8-flash-next` | 1M | ✅ Khoảng 105 tok/s |
| `02_serve` | [Qwen 3.8 27B bản không kiểm duyệt](https://huggingface.co/JonathanColetti/Qwen3.8-27B-Uncensored-GGUF) Q8, xem được ảnh; dùng được cả A100 | `qwen3.8-27b` | 512K | ✅ Khoảng 75 tok/s |
| `04_serve_glm_strata` | [GLM-5.3-Flash](https://huggingface.co/peasantsmith/GLM-5.3-Flash-Maya-GGUF) + plugin bỏ kiểm duyệt, mỗi lần chỉ xử lý một request, suy nghĩ rất dài | `glm-5.3-flash` | 512K | ✅ Khoảng 45 tok/s, đọc input dài chậm |
| `01_download_to_drive` | Công cụ cũ: lưu model vào Drive. Các notebook hiện tại đều tải trực tiếp từ Hugging Face nên không còn cần nữa | | | |

`05_bench_*.json`, `05_gpqa50_*.jsonl` là bản ghi kiểm thử (đo tốc độ, 50 câu GPQA lấy mẫu).

---

## 7. Câu hỏi thường gặp

- **Không xin được G4 (Service Unavailable)**: G4 thường xuyên kín chỗ, đợi vài phút rồi thử lại; mãi không được thì có thể dùng `02_serve` (A100 cũng chạy được).
- **Client báo 530 / không kết nối được**: máy chưa bật hoặc đã bị Colab thu hồi, hãy «Run all» lại.
- **Mở notebook báo "invalid authentication credentials"**: trình duyệt đăng nhập nhiều tài khoản Google, Colab dùng nhầm tài khoản. Dùng cửa sổ ẩn danh chỉ đăng nhập một tài khoản, hoặc dùng «File → Upload notebook».
- **Request tài liệu dài bị ngắt**: notebook đã tích hợp keep-alive, thường không bị ngắt; hãy bật «stream output» trong client.
- **Colab tối đa khoảng 24 giờ**, cũng có thể bị thu hồi sớm hơn, chỉ cần chạy lại (địa chỉ cố định và key không đổi).

---

## 8. Nâng cao (tùy chọn)

- Không muốn dùng Colab Secrets thì cũng có thể tạo `My Drive/models/secrets.json` trong Google Drive, ghi cùng ba mục đó (định dạng JSON); khi có cả hai thì Secrets được ưu tiên.
- Chat bằng dòng lệnh: `python3 chat.py` (đọc `.env` cùng thư mục).
- Các tham số có thể chỉnh nằm ở đầu bước 3 của mỗi notebook: độ dài context `CTX`, số request xử lý đồng thời `PARALLEL`, phiên bản lượng tử hóa `QUANT`…, bên cạnh đều có chú thích.

---

## Lưu ý và bảo mật

- Đây là các model cộng đồng đã bị gỡ bỏ cơ chế từ chối trả lời, output không qua bộ lọc an toàn, hãy tự tuân thủ pháp luật và giấy phép của model (dòng H3 chịu ràng buộc của MiniMax H3 Community License).
- Tunnel token có thể điều khiển tên miền của bạn trỏ tới đâu, key có thể gọi trực tiếp model của bạn: **đừng gửi cho người khác, đừng commit lên GitHub** (`.env`, `secrets.json` đã có trong `.gitignore`).
- Nếu token bị lộ: xóa tunnel này trên trang Tunnels của Cloudflare, tạo tunnel mới, rồi điền token mới vào Colab Secrets.

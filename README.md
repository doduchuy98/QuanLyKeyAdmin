# HiTV Admin 1.0.3 — Compact

Phiên bản dựa trên HiTV Admin 1.0.2 Fullscreen, giữ nguyên URL Apps Script và Bundle ID com.hitv.admin. iOS 15.4 trở lên. HTML đóng gói trong IPA, Swift URLSession gọi API, không dùng Vercel hay thanh địa chỉ Safari.

## Giao diện mới
- 4 thẻ thống kê trên cùng một hàng, thanh công cụ bằng icon và tab gọn.
- Mỗi thiết bị một hàng, tên dài tự rút gọn; chạm hàng để mở đầy đủ thông tin liên lạc, UUID, thời hạn và thao tác quản trị.
- Tìm kiếm tên/SĐT/email/UUID, lọc trạng thái bằng nút phễu, nhật ký, đổi KEY Admin, đăng xuất.
- Giữ nguyên cấp quyền, tạo KEY, gia hạn, khóa/mở khóa, từ chối, thu hồi và đặt lại bản ghi. Không thêm nút tạo thiết bị thủ công vì API hiện tại không hỗ trợ hành động đó.
- Kéo xuống hoặc nhấn icon làm mới để cập nhật dashboard mà không tải lại HTML và mất phiên đăng nhập.

## Build Codemagic
1. Giải nén ZIP. Thay source trong repo GitHub riêng tư; codemagic.yaml và project.yml phải nằm ở thư mục gốc.
2. Mở Codemagic, chọn repo, branch main (hoặc branch chứa mã mới) và cấu hình YAML.
3. Chọn workflow HiTV Admin v1.0.3 Compact - IPA chưa ký hoặc IPA ký Ad Hoc. Bản chưa ký cần ký hợp lệ trước khi cài; Ad Hoc cần chứng chỉ và provisioning profile có UDID thiết bị.
4. Start new build. Tải IPA tại Artifacts.
5. Mở app và đăng nhập KEY Admin hiện có. Không cần sửa Google Sheets hoặc Apps Script nếu API doPost hiện tại tương thích.

## API
URL giữ nguyên tại HiTVAdmin/AdminBridge.swift. KEY Admin không nằm trong source. Giao diện không chứa mock data; dữ liệu hiển thị được lấy từ API. Không ghi KEY/token vào log. Không gửi KEY cho người khác.

## Kiểm tra và giới hạn
Đã kiểm tra cú pháp Swift (parse, không phải Xcode build), JS, cấu trúc YAML, plist. Đã thử giao diện Chromium ở 320, 375, 414, 768 CSS px với bridge mô phỏng, gồm login, hiển thị 4 card một hàng, không tràn chiều ngang, tìm kiếm, lọc, chi tiết, nhật ký, mở cài đặt và logout. Không gọi API quản trị thật; chưa kiểm thử trên Codemagic hoặc iPhone. HTML thay đổi cần build IPA lại. Phiên admin lưu trong bộ nhớ, đăng nhập lại khi khởi động mới. Không có push APNs.

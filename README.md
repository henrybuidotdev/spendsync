# SpendSync

Ứng dụng theo dõi chi tiêu cho khách hàng ngân hàng Việt Nam, ưu tiên dùng trên điện thoại. Bạn kết nối Gmail bằng **mật khẩu ứng dụng của Google**. App chỉ đọc (qua IMAP) email do ngân hàng gửi tới, tách thông tin giao dịch rồi hiển thị trên web app (cài được như PWA) để bạn phân loại và xem tổng chi tiêu theo tháng.

Ngân hàng được hỗ trợ: **Vietcombank**, **CAKE by VPBank**, **VPBank NEO**.

Công nghệ: Laravel 13, Livewire 3 + Volt, Tailwind, SQLite, Pest, `webklex/php-imap`.

## Cài đặt

Cài xong, app chạy tại <http://localhost:8000> với tài khoản demo **demo@example.com / password** có sẵn dữ liệu mẫu.

**Dùng Docker** (không cần cài PHP hay Node):

```bash
git clone https://github.com/henrybuidotdev/spendsync.git && cd spendsync
docker compose -f compose.dev.yml up
```

Code được mount vào container nên sửa là thấy ngay. Bản Docker luôn dùng SQLite. Trên Linux, thêm `UID=$(id -u) GID=$(id -g)` trước lệnh để file tạo ra thuộc về user của bạn.

**Cài trực tiếp**: cần PHP 8.4+ (có `intl`, `mbstring`, `pdo_sqlite`, `sockets`), Composer và Node 20+. Trên macOS/Windows, [Laravel Herd](https://herd.laravel.com) có sẵn cả ba.

```bash
git clone https://github.com/henrybuidotdev/spendsync.git && cd spendsync
composer setup   # tạo .env, APP_KEY, database, dữ liệu demo, build asset
composer dev     # chạy web, queue, scheduler, log và Vite
```

`composer setup` chạy lại bao nhiêu lần cũng được: `APP_KEY` đã có sẽ được giữ nguyên.

## Kết nối Gmail

1. Bật Xác minh 2 bước cho tài khoản Google.
2. Tạo mật khẩu ứng dụng tại <https://myaccount.google.com/apppasswords>.
3. Đăng ký tài khoản trong app, rồi dán địa chỉ Gmail và mật khẩu ứng dụng ở trang `/connect`.

App sẽ đồng bộ email của 90 ngày gần nhất (đổi bằng `MAIL_SYNC_FIRST_SYNC_DAYS`), sau đó tự đồng bộ mỗi giờ. Email được đọc ở chế độ PEEK nên không bị đánh dấu đã đọc, di chuyển hay xóa. Muốn ngắt kết nối, xóa mật khẩu ứng dụng trong Google hoặc vào **Cài đặt → Gmail → Ngắt kết nối**.

## Deploy

`docker-compose.yml` gồm bốn service: `mysql`, `web` (cổng 8080, tự chạy migration khi khởi động), `worker` và `scheduler`. Dữ liệu MySQL nằm trong volume `mysql`.

1. Đặt biến môi trường:
   - `APP_KEY` (bắt buộc): tạo bằng `php artisan key:generate --show`.
   - `DB_PASSWORD` (bắt buộc): mật khẩu cho user MySQL của app.
   - `APP_URL`: địa chỉ HTTPS của app.
   - Muốn gửi email thật thì đặt thêm `MAIL_MAILER=smtp`, `MAIL_URL` và `MAIL_FROM_ADDRESS`.

   Biến nào không có trong khối `environment` của `docker-compose.yml` thì phải khai báo ở đó trước.
2. Chạy `docker compose up -d --build`, rồi cho reverse proxy (HTTPS) trỏ tới cổng 8080 của `web`.
3. Sao lưu định kỳ, rồi chép file ra ngoài server:

   ```bash
   docker compose exec -T mysql sh -c 'mysqldump --single-transaction --no-tablespaces -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE"' | gzip > backup.sql.gz
   ```

   Để khôi phục (hoặc nhập dữ liệu từ server cũ), tạm dừng `web`, `worker`, `scheduler` rồi chạy:

   ```bash
   gunzip -c backup.sql.gz | docker compose exec -T mysql sh -c 'mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE"'
   ```

MySQL chỉ mở cổng `3307` trên `127.0.0.1` của server (đổi bằng `DB_FORWARD_PORT`), nên muốn mở bằng Sequel Ace hay TablePlus thì kết nối qua SSH tới server, với MySQL host `127.0.0.1`, cổng `3307`.

> **Đừng đổi `APP_KEY`** khi đã có người dùng: mật khẩu Gmail được mã hóa bằng khóa này.

Không dùng Docker thì cần một dòng cron `* * * * * php artisan schedule:run` và một tiến trình `queue:work` chạy dưới supervisor.

## Lệnh Artisan

| Lệnh | Công dụng |
| --- | --- |
| `spendsync:sync {account?}` | Đồng bộ ngay tất cả tài khoản, hoặc một tài khoản. |
| `spendsync:reparse {--failed} {--bank=}` | Phân tích lại email đã lưu (giữ nguyên danh mục và ghi chú). |
| `spendsync:import-eml {user} {path}` | Nhập file `.eml` cho một người dùng rồi phân tích. |
| `spendsync:refresh-demo` | Dời ngày dữ liệu demo về hôm nay (tự chạy mỗi ngày). |
| `spendsync:parse-stats` | Thống kê tỉ lệ phân tích thành công theo ngân hàng. |

## Test

```bash
php artisan test
```

Test không gọi ra internet: `FakeMailboxClient` thay cho IMAP, và mỗi email mẫu trong `tests/Fixtures/emails/{BANK}/` được so với file `*.expected.json` cùng tên. Test trình duyệt cần cài trước `npx playwright install chromium`.

## Thêm ngân hàng mới

1. Khai báo ngân hàng và địa chỉ gửi trong `config/banks.php`.
2. Viết parser trong `app/Parsing/Banks/`, kế thừa `AbstractBankParser`. Helper `field()` đọc các dòng `Nhãn: giá trị`, còn `$this->transaction()` tự nhận diện số tiền, ngày và chiều tiền. Trả về `null` nếu email không phải giao dịch.
3. Thêm ít nhất 3 email giao dịch và 1 email không phải giao dịch (đã che thông tin cá nhân) vào `tests/Fixtures/emails/{BANK}/`, mỗi file kèm một file `.expected.json`.
4. Chạy `php artisan test --filter=fixture`, rồi `php artisan spendsync:reparse --bank={BANK}`.

## Bảo mật

- Mật khẩu ứng dụng Gmail được mã hóa trong database và không bao giờ xuất hiện trong log hay stack trace.
- Mọi dữ liệu đều tách biệt theo người dùng, có policy và test kiểm chứng.
- Người dùng có thể xóa toàn bộ dữ liệu hoặc xóa tài khoản trong **Cài đặt → Vùng nguy hiểm**.

## Hạn chế hiện tại

- Tiền chuyển giữa các tài khoản của chính bạn vẫn bị tính là chi tiêu.
- Mỗi người dùng chỉ kết nối được một tài khoản Gmail.
- PWA chưa hỗ trợ dùng offline.

## Giấy phép

[AGPL-3.0](LICENSE). Nếu bạn sửa đổi mã nguồn và vận hành nó như một dịch vụ cho người khác dùng, bạn phải công khai mã nguồn của bản đã sửa.

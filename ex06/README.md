# Ex06 - Bash Script vận hành tự động

Thư mục này là `/quickbite-project/` (hệ thống của Ex05: 4 backend + Gateway, DB ngoài `quickbite-db`). Script: [quickbite-integration-test.sh](quickbite-integration-test.sh).

## Cách dùng

```bash
cp .env.example .env                        # điền mật khẩu thật
./setup-db.sh                               # quickbite-net + quickbite-db + 4 database (tiền đề Session 4)
chmod +x quickbite-integration-test.sh
./quickbite-integration-test.sh run         # build, start, healthcheck, kiểm thử tích hợp
./quickbite-integration-test.sh clean       # docker compose down
```

## Luồng `run`

```mermaid
flowchart TB
  B["./gradlew bootJar cho 5 service"] --> U["docker compose up -d --build"]
  U --> P{"docker exec quickbite-db pg_isready<br/>mỗi 2s, tối đa 5 lần"}
  P -- "quá 10s" --> F
  P -- "accepting connections" --> W["sleep 5 (chờ Spring Boot)"]
  W --> C{"GET localhost:8080/api/v1/users/actuator/health"}
  C -- "200 OK" --> OK["In chữ xanh lá:<br/>CỔNG GATEWAY HOẠT ĐỘNG ỔN ĐỊNH.<br/>HỆ THỐNG LIÊN THÔNG THÀNH CÔNG!<br/>exit 0"]
  C -- "khác 200" --> F["In lỗi đỏ + 30 dòng log cuối<br/>(gateway, user / hoặc quickbite-db)<br/>docker compose down, exit 1"]
  classDef g fill:#f1f5f9,stroke:#475569,color:#0f172a
  class B,U,P,W,C,OK,F g
```

Chi tiết:

- Dockerfile chép jar đã build sẵn (Ex01), nên script chạy `./gradlew bootJar` cho mọi service trước `docker compose up -d --build`. Thiếu bước này thì clone mới sẽ build image thất bại.
- `pg_isready` chạy trong container DB độc lập `quickbite-db` với `-h 127.0.0.1` (kiểm tra qua TCP thật, không qua unix socket). Hết 5 lần (10 giây) thì báo lỗi đỏ kèm log của `quickbite-db`, dừng cụm và thoát mã 1.
- Sau `sleep 5`, JVM có thể chưa nghe cổng (Spring Boot + JPA trong lab cần khoảng 9-12 giây). Lúc đó docker-proxy nhận kết nối rồi đóng ngay (curl báo "empty reply", không phải "connection refused"), sau đó Gateway trả 5xx cho tới khi backend lên. Vì vậy curl dùng `--retry 12 --retry-delay 2 --retry-all-errors` để thử lại tối đa khoảng 24 giây; kết luận dựa trên mã HTTP cuối cùng.
- Mọi đường lỗi đều đi qua hàm `fail`: in đỏ, in 30 dòng log cuối của từng container liên quan, `docker compose down`, `exit 1`. `down` không xóa `quickbite-db` hay `quickbite-net` vì chúng nằm ngoài project Compose.

Biến có thể ghi đè khi chạy: `DB_CONTAINER`, `HEALTH_URL`, `HEALTH_RETRIES`.

## Kết quả

Chạy trong container Ubuntu 24.04 (Docker 29). Log cả 4 kịch bản: [run-output.txt](run-output.txt).

### 1. Chạy chuẩn

![integration_success](integration_success.png)

DB `accepting connections`, Gateway trả `HTTP 200` với `"status":"UP"`, dòng chữ xanh lá, `exit code: 0`.

### 2. Lỗi: đổi sai cổng user-service

Trong `.env` đổi `USER_SERVER_PORT=8081` thành `8089`. user-service nghe cổng 8089, còn Gateway vẫn định tuyến tới `quickbite-user:8081`:

![integration_failure](integration_failure.png)

Gateway trả `HTTP 500`; log đỏ của gateway ghi `Connection refused: quickbite-user/...:8081`, log của user-service cho thấy `Tomcat started on port 8089`. Script tự `docker compose down` (`docker compose ps` sau đó trống) và thoát mã 1.

### 3. Lỗi: DB không chạy

`docker stop quickbite-db` rồi chạy `run`: sau 5 lần `pg_isready` (10 giây) script in `[LỖI] PostgreSQL không sẵn sàng sau 10 giây` kèm log của `quickbite-db`, dừng cụm, exit 1.

### 4. clean

Sau một lần `run` thành công, `./quickbite-integration-test.sh clean` trả exit 0 và `docker compose ps` không còn container nào.

# SDL2 Cppcheck Configuration Kit — Zero Config

Chạy một lệnh duy nhất, không cần cấu hình gì thêm.

## Cách dùng

```bash
# Copy script vào project
cp run_cppcheck.sh ~/your-sdl2-project/
cd ~/your-sdl2-project

# Chạy — tự động tìm SDL2, detect platform, sinh report
./run_cppcheck.sh [thư_mục_source]

# Với KnightAdventure cụ thể:
./run_cppcheck.sh ./KnightAdventure
```

## Script tự động làm gì

1. Kiểm tra cppcheck đã cài chưa
2. Tìm SDL2 include path qua: pkg-config → dpkg → find → common paths → vendor
3. Detect platform (Linux / macOS)
4. Build và chạy lệnh cppcheck đầy đủ
5. In tổng hợp kết quả theo severity ngay trong terminal
6. Sinh HTML report nếu có cppcheck-htmlreport

## Yêu cầu

```bash
sudo apt install cppcheck libsdl2-dev   # Ubuntu/Debian
```

## Output

```
cppcheck-report/
├── result.txt   ← text, dùng để đọc trực tiếp
├── result.xml   ← xml, dùng để sinh dashboard
└── html/        ← HTML report (nếu có cppcheck-htmlreport)
    └── index.html
```

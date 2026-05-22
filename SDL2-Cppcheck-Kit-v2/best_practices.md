# SDL2 C++ Best Practices
> Tổng hợp từ phân tích thực tế bằng cppcheck trên các dự án SDL2.
> Mỗi mục liên kết với loại warning cppcheck tương ứng.

---

## 1. Quản lý tài nguyên SDL — Resource Lifecycle

### Nguyên tắc: mỗi Create phải có Destroy tương ứng

```cpp
// ❌ Sai — texture bị leak khi hàm return sớm
bool loadLevel(int id) {
    SDL_Texture* tex = SDL_CreateTextureFromSurface(renderer, surface);
    if (id > MAX_LEVEL) return false;   // leak: tex không bị destroy
    SDL_DestroyTexture(tex);
    return true;
}

// ✅ Đúng — dùng RAII hoặc đảm bảo destroy trên mọi path
bool loadLevel(int id) {
    SDL_Texture* tex = SDL_CreateTextureFromSurface(renderer, surface);
    if (id > MAX_LEVEL) {
        SDL_DestroyTexture(tex);        // destroy trước khi return
        return false;
    }
    SDL_DestroyTexture(tex);
    return true;
}
```

**Cặp Create/Destroy cần nhớ:**

| Tạo | Giải phóng |
|---|---|
| `SDL_CreateTexture` | `SDL_DestroyTexture` |
| `SDL_CreateRenderer` | `SDL_DestroyRenderer` |
| `SDL_CreateWindow` | `SDL_DestroyWindow` |
| `SDL_LoadBMP` / `IMG_Load` | `SDL_FreeSurface` |
| `TTF_OpenFont` | `TTF_CloseFont` |
| `Mix_LoadMUS` | `Mix_FreeMusic` |

---

## 2. Khởi tạo biến thành viên — Constructor Initialization

**Cppcheck warning:** `uninitMemberVar`

### Luôn khởi tạo trong initializer list, không phải constructor body

```cpp
// ❌ Sai — biến rác nếu đọc trước khi gán
class Enemy {
    SDL_Rect mHitBox;
    float mPosX, mPosY;
public:
    Enemy() {
        mHitBox = { 0, 0, 0, 0 };  // uninitMemberVar: mPosX, mPosY chưa khởi tạo
    }
};

// ✅ Đúng — initializer list, tất cả biến được khởi tạo trước body
class Enemy {
    SDL_Rect mHitBox;
    float mPosX, mPosY;
public:
    Enemy()
        : mHitBox{ 0, 0, 0, 0 }
        , mPosX(0.f)
        , mPosY(0.f)
    {}
};
```

**Lý do quan trọng hơn performance:** biến chưa khởi tạo chứa giá trị rác — collision check, render position, health point có thể sai ngay từ frame đầu tiên mà không crash.

---

## 3. Truyền tham số String — Pass by Const Reference

**Cppcheck warning:** `passedByValue`, `stlcstrParam`

```cpp
// ❌ Sai — copy string mỗi lần gọi (heap allocation)
bool loadTexture(string path) {
    return IMG_Load(path.c_str());  // thêm convert string→c_str→string
}

// ✅ Đúng — không copy, truyền trực tiếp
bool loadTexture(const string& path) {
    return IMG_Load(path.c_str());
}
```

Với project game load nhiều texture qua nhiều level, string copy tích lũy đáng kể.

---

## 4. Const Correctness — Getter phải là const

**Cppcheck warning:** `functionConst`

```cpp
// ❌ Sai — compiler không bảo vệ, không dùng được với const object
float getPosX() { return mPosX; }
SDL_Rect getHitbox() { return mHitBox; }

// ✅ Đúng — compiler enforce, rõ intent
float getPosX() const { return mPosX; }
SDL_Rect getHitbox() const { return mHitBox; }
```

**Quy tắc nhanh:** hàm nào không thay đổi state của object thì thêm `const`. Bao gồm toàn bộ getter, `running()`, `checkCollision()`.

---

## 5. Tránh Shadow Variable

**Cppcheck warning:** `shadowVariable`

```cpp
// Variables.h
int x1, x2, y;   // global

// Game.cpp
void trapCollision(...) {
    int x1, x2, y;   // ❌ shadow — che khuất global, dễ nhầm scope
    ...
}

// ✅ Đặt tên rõ ràng
void trapCollision(...) {
    int trapX1, trapX2, trapY;
    ...
}
```

---

## 6. Kiểm tra Null sau mỗi SDL call có thể thất bại

Cppcheck không bắt được lỗi này nếu thiếu SDL `.cfg` — nhưng đây là lỗi runtime phổ biến nhất:

```cpp
// ❌ Nguy hiểm — SDL_CreateTexture có thể trả null (GPU hết bộ nhớ, file không tồn tại...)
SDL_Texture* tex = SDL_CreateTextureFromSurface(renderer, surface);
SDL_RenderCopy(renderer, tex, NULL, NULL);  // crash nếu tex == null

// ✅ Luôn kiểm tra
SDL_Texture* tex = SDL_CreateTextureFromSurface(renderer, surface);
if (tex == nullptr) {
    SDL_Log("Lỗi tạo texture: %s", SDL_GetError());
    return false;
}
SDL_RenderCopy(renderer, tex, NULL, NULL);
```

---

## 7. Dọn dẹp theo thứ tự ngược lại khởi tạo

```cpp
// Khởi tạo theo thứ tự: SDL → Window → Renderer → Subsystems
SDL_Init(SDL_INIT_VIDEO);
SDL_Window* window = SDL_CreateWindow(...);
SDL_Renderer* renderer = SDL_CreateRenderer(window, ...);
IMG_Init(IMG_INIT_PNG);

// Dọn dẹp theo thứ tự NGƯỢC LẠI
IMG_Quit();
SDL_DestroyRenderer(renderer);
SDL_DestroyWindow(window);
SDL_Quit();
```

---

## Checklist nhanh trước khi commit

- [ ] Mọi `SDL_Create*` / `IMG_Load*` / `TTF_Open*` đều có destroy tương ứng
- [ ] Constructor khởi tạo tất cả member variable trong initializer list
- [ ] Getter đều có `const`
- [ ] Hàm nhận `std::string` dùng `const string&`
- [ ] Không có local variable trùng tên với global
- [ ] Kiểm tra null sau các SDL call có thể thất bại

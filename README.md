# QuickFramer

Put a clean white frame around your photos with the camera, lens and exposure printed underneath, straight from Finder's right-click menu or the command line.

- **Full resolution.** The photo is not resized or cropped. EXIF, GPS, XMP and the colour profile are kept, and the orientation is applied.
- **You choose what to print:** camera, lens, focal length, aperture, shutter speed, ISO and date taken. Your choice is remembered.
- **One photo, many photos or whole folders.** Results are JPEGs (quality 95) in a `framed` folder next to each photo. Nothing is overwritten.
- **No dependencies.** One small native binary that uses only macOS frameworks.

[한국어 설명은 아래에 있어요.](#한국어)

## Install

### Homebrew

```bash
brew install kimjj81/tap/quickframer
```

```bash
quickframer install-quick-action
```

### From source

Requires Xcode 15 or later (Swift 5.9) on macOS 13 or later.

```bash
git clone https://github.com/kimjj81/quickframer.git && cd quickframer
```

```bash
make install PREFIX=/usr/local && quickframer install-quick-action
```

## Finder Quick Action

`quickframer install-quick-action` puts `QuickFramer.workflow` in `~/Library/Services`.
Select photos or a folder in Finder, right-click, and choose **Quick Actions → Add EXIF Frame (QuickFramer)**.
A small window lets you tick what to print, with a preview from your first photo. When it's done, the results are selected in Finder.

If the item doesn't appear, turn it on in **System Settings → General → Login Items & Extensions → Finder**. On older macOS it's under **Extensions → Finder**.
`quickframer uninstall-quick-action` removes it.

## Command line

```bash
quickframer DSC0001.jpg DSC0002.jpg
```

```bash
quickframer --fields camera,lens,shutter,date ~/Pictures/trip
```

| Option | |
|---|---|
| `-f, --fields LIST` | what to print: `camera`, `lens`, `focal`, `aperture`, `shutter`, `iso`, `date`. Default: your last choice in the window, at first `camera,lens,focal,aperture,iso` |
| `-o, --output DIR` | write every result to DIR instead of `framed/` next to each photo |
| `--ask` | choose the fields in a window (the Quick Action uses this) |
| `--reveal` | select the results in Finder |

`quickframer fields` lists the fields and which are on.

### Layout

All sizes are fractions of the photo's short side: a 3.5% border on the top, left and right, and a 12% band at the bottom.
Camera and lens go on the first line in Helvetica Neue Medium, the rest on a grey second line, both right-aligned with the photo.
Well-known Sony model codes are printed by name (`ILCE-7M5` → `Sony α7 V`).
An edited copy named `name_.jpeg` that lost its EXIF borrows it from `name.jpg` in the same folder.

---

## 한국어

사진에 흰 테두리를 두르고, 아래에 카메라·렌즈·촬영 정보를 넣어 주는 macOS 도구예요. Finder에서 오른쪽 클릭 한 번이면 돼요.

- 사진은 **원본 해상도 그대로**예요. 자르거나 줄이지 않고, EXIF·GPS·XMP·색 프로필도 그대로 남아요.
- **넣을 정보를 고를 수 있어요.** 카메라, 렌즈, 초점거리, 조리개, 셔터 속도, ISO, 촬영 날짜. 고른 설정은 기억해요.
- 사진 한 장, 여러 장, 폴더째로 할 수 있어요. 결과는 사진 옆 `framed` 폴더에 JPEG로 저장되고, 있던 파일은 덮어쓰지 않아요.

```bash
brew install kimjj81/tap/quickframer
```

```bash
quickframer install-quick-action
```

설치한 뒤 Finder에서 사진이나 폴더를 고르고 **오른쪽 클릭 → 빠른 동작 → EXIF 프레임 넣기 (QuickFramer)** 를 누르세요. 넣을 정보를 고르는 창이 뜨고, 다 만들면 Finder에서 결과 파일이 선택돼요.
메뉴에 안 보이면 **시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램 → Finder** 에서 켜 주세요.

## License

MIT

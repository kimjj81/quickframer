# QuickFramer

YouTube-style 1280×720 thumbnails from your photos or video clips, from the command line or straight from Finder's right-click menu.

- **Images or videos, one or many.** For a video, QuickFramer picks the sharpest frame that shows a subject.
- **Finds the subject.** Apple's Vision framework locates animals (down to the eyes), faces, or the most eye-catching region. Crops keep it in frame and text goes around it.
- **Six layouts.** One run writes every layout that fits your input, so you can pick the best one or A/B test them.
- **No dependencies.** One small native binary that uses only macOS frameworks and the built-in Apple SD Gothic Neo font, which covers Korean and Latin.

[한국어 설명은 아래에 있어요.](#한국어)

## Layouts

| Template | Inputs | What it looks like |
|---|---|---|
| `hero` | 1+ | Subject on the right, big headline on a dark left column |
| `bubble` | 1+ | Full-bleed photo with a speech bubble (`--bubble`) and a headline |
| `bold` | 1+ | Full-bleed photo with the headline along the bottom |
| `split` | 2+ | First input ("before") and last input ("after") side by side |
| `phone` | 2+ | First input as a card, an arrow, then the last input on a phone screen |
| `grid` | 3+ | Collage of up to four inputs |

With several inputs, the **first** is treated as *before* and the **last** as *after*. The single-photo layouts use the last input.
A tall (portrait) photo in a wide slot is shown whole over a blurred copy of itself instead of being cropped to a sliver.

## Install

### Homebrew

```bash
brew install kimjj81/tap/quickframer
```

```bash
quickframer install-quick-action
```

### From source

Requires Xcode 15 or later (Swift 5.9) on macOS 13 or later. Eye-level framing for animals needs macOS 14.

```bash
git clone https://github.com/kimjj81/quickframer.git && cd quickframer
```

```bash
make install PREFIX=/usr/local && quickframer install-quick-action
```

## Finder Quick Action

`quickframer install-quick-action` puts `QuickFramer.workflow` in `~/Library/Services`.
Select one or more images or videos in Finder, right-click, and choose **Quick Actions → Make Thumbnails (QuickFramer)**.
A small window asks for the texts and remembers your last answers. The results are selected in Finder when they're ready.

If the item doesn't appear, turn it on in **System Settings → General → Login Items & Extensions → Finder**. On older macOS it's under **Extensions → Finder**.
`quickframer uninstall-quick-action` removes it.

## Command line

```bash
quickframer -t 'Just ask' -s 'One sentence to AI' -b 'NO EDITING APP' --bubble 'Make it an ad' before.jpg after.mov
```

Results go to `<first input>_thumbnails/` next to the first file, as `01_hero.jpg`, `02_bubble.jpg` and so on. Existing files are never overwritten: a new run writes `01_hero-2.jpg`.

| Option | |
|---|---|
| `-t, --title` | big headline; `\n` breaks the line |
| `-s, --sub` | small line above the headline |
| `-b, --badge` | red pill label |
| `--bubble` | speech-bubble text; turns on the `bubble` layout |
| `--before-label`, `--after-label` | labels for the first and last input (default BEFORE/AFTER, or 원본/완성 on a Korean system) |
| `--accent #RRGGBB`, `--badge-color #RRGGBB` | colours |
| `--font NAME` | PostScript name of the headline font |
| `--templates hero,split` | only these layouts |
| `--width 1920` | output width; height is 9/16 of it |
| `-o, --output DIR` | output folder |
| `--reveal` | select the results in Finder |
| `--ask` | ask for the texts in a window (the Quick Action uses this) |

`quickframer templates` lists the layouts.

---

## 한국어

사진이나 영상 클립으로 유튜브 썸네일(1280×720)을 만들어 주는 macOS 도구예요. Finder에서 파일을 골라 오른쪽 클릭 한 번이면 돼요.

- **사진·영상 한 개 또는 여러 개**를 넣을 수 있어요. 영상은 피사체가 보이는 가장 선명한 장면을 골라 써요.
- **피사체를 자동으로 찾아요.** 동물은 눈 위치까지, 사람은 얼굴을 찾고, 그 밖에는 눈에 띄는 영역을 찾아요. 피사체는 화면 안에 두고 글씨는 그 옆에 놓아요.
- **레이아웃 6종**을 한 번에 만들어서 고르거나 YouTube에서 A/B 테스트하기 좋아요.
- 다른 프로그램이 필요 없는 **네이티브 실행 파일 하나**예요.

```bash
brew install kimjj81/tap/quickframer
```

```bash
quickframer install-quick-action
```

설치한 뒤 Finder에서 사진이나 영상을 고르고 **오른쪽 클릭 → 빠른 동작 → 썸네일 만들기 (QuickFramer)** 를 누르면 돼요. 큰 글씨, 작은 글씨, 빨간 라벨, 말풍선 문구를 묻는 창이 뜨고, 다 만들면 Finder에서 결과 파일이 선택돼요.
메뉴에 안 보이면 **시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램 → Finder** 에서 켜 주세요.

여러 파일을 고르면 **처음 파일이 원본, 마지막 파일이 완성본**이 돼요.

## License

MIT

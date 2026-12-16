# Shahagch (Шахагч)

<img src="icon.png" width="96" alt="Shahagch icon">

"File is too large." Drop it here, pick 1, 2, 5 or 10 MB, get a copy that fits. Nothing is uploaded anywhere.

![Shahagch](screenshot.png)

- Images (JPEG, PNG, HEIC and others) come out as JPEG, keeping as many pixels as possible
- PDFs are first recompressed with their text intact. If that is not enough, pages become images and the app says so
- The original is never changed; the copy is saved next to it as `name-small`
- If it cannot get that small and stay readable, it tells you instead of producing mush
- macOS 13.4+, no dependencies, English and Mongolian

## Install

Built for Apple silicon and Intel. Not yet tested on an Intel Mac.

1. Download `Shahagch.zip` from [Releases](../../releases), unzip, move `Shahagch.app` to Applications.
2. The app is not notarized. After the first launch attempt open **System Settings → Privacy & Security** and click **Open Anyway**.

Or build it yourself: `./build.sh`

## Status

Early version. The compression is covered by `Shahagch --selftest`. Drag and drop in the window has not been tested by hand yet.

## Монголоор

Анкет, цахим үйлчилгээнд файл хэт том гэвэл энд чирээд 1, 2, 5, 10 MB-аас сонго. Жижиг хуулбар хажууд нь үүснэ, эх файл хэвээр үлдэнэ. Файл интернэт рүү илгээгдэхгүй.

## More small Mac tools

- [Mixi](https://github.com/4nand1/mixi): per-app volume
- [TextCrop](https://github.com/4nand1/textcrop): copy text from anywhere on screen
- [Usgeer](https://github.com/4nand1/usgeer): Mongolian amount in words
- [Bileg](https://github.com/4nand1/bileg): Mongolian lunar calendar

MIT

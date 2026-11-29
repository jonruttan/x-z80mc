# The panel as a picture, and the command line
# @weight 1

## keys

### a point on a key's cap is that key, and a point between caps is none

The keypad is as the card has it: 7 8 9 A on top, then 4 5 6 B, 1 2 3 C,
and 0 F E D at the bottom.

```x
(list (panel-key-at 420 50) (panel-key-at 580 50) (panel-key-at 420 190) (panel-key-at 580 190)
      (panel-key-at 474 96) (panel-key-at 460 50) (panel-key-at 100 100))
```
---
    (7 10 0 13 5 () ())

## the display

### a segment is lit where its bit is set

The byte 10 lights segment A, the top bar, of the first digit alone.

```x
(do (import gfx/canvas)
  (def p (panel-make))
  (def c (panel-draw! p (list 16 0 0 0 0 0 0 64) 0))
  (list (Canvas pixel c 50 72) (Canvas pixel c 50 126) (Canvas pixel c 52 154) (Canvas pixel c 100 154)))
```
---
    ((255 64 44 255) (52 18 16 255) (255 64 44 255) (52 18 16 255))

## settings

### the defaults are the card's own: 4 MHz, 9600 baud, keys held 300 ms

```x
(do (def s (z80mc-emulator-settings (Opts parse z80mc-options (list "ZMCV15.HEX"))))
  (list (Assoc get (lit rom) s) (Assoc get (lit hz) s) (Assoc get (lit baud) s) (Assoc get (lit hold) s)))
```
---
    ("ZMCV15.HEX" 4000000 9600 1200000)

### no firmware is an error that says what it is

```x
(Assoc get (lit error) (z80mc-emulator-settings (Opts parse z80mc-options (list "-z"))))
```
---
    "the firmware is needed: Intel HEX or 32768 bytes, as ZMCV15.HEX"

## main

### a file that is neither Intel HEX nor 32K is refused, status 1

```x
(z80mc-main (list "LICENSE"))
```
---
    1

## a card made from files

### a file's name is its path's last part in capitals, eight and three

```x
(list (card-name "sd/Z80MC_GO.HEX") (card-name "disk-a.bin") (card-name "README") (card-name "averylongname.text"))
```
---
    ("Z80MC_GOHEX" "DISK-A  BIN" "README     " "AVERYLONTEX")

### the image has a boot record, one FAT16 partition from block 63, and each file's entry, chain and bytes

Two files, of 5 bytes and of 3000, which is two clusters: the first is
cluster 2 and the second clusters 3 and 4.

```x
(do (def big (first (Bytes zeros 3000)))
  (ptr-set! (str->ptr big) 2999 119 1)
  (def card (card-make (list (list "A       TXT" "hello" 5) (list "B       BIN" big 3000))))
  (def img (first card))
  (def b (fn (_ at) (int& (ptr-ref (str->ptr img) at 1) 255)))
  (def w (fn (_ at) (+ (b at) (* 256 (b (+ at 1))))))
  (def fat (* 64 512))
  (def root (+ fat (* 128 512)))
  (def data (+ root (* 32 512)))
  (list (rest card) (w 510) (b 450) (w 454)
        (w (+ fat 4)) (w (+ fat 6)) (w (+ fat 8))
        (b root) (w (+ root 26)) (w (+ root 28)) (w (+ root 58)) (w (+ root 60))
        (b data) (b (+ data 2048 2999))))
```
---
    (33554432 43605 6 63 65535 4 65535 65 2 5 3 3000 104 119)

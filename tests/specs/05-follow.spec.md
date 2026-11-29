# Following the card's baud rate
@weight 1

z80mc/follow: the marks the port leaves on what it could not read, and the
judgment that the card is at another rate.

## the port's marks

### plain bytes pass

```z80mc
(write (follow-unmark 0 (list 97 62 32)))
```
---
    (0 (97 62 32) 0)

### 255 0 0 is a break, 255 0 X a byte dropped, 255 255 one byte 255

```z80mc
(write (list (follow-unmark 0 (list 97 255 0 0 98))
             (follow-unmark 0 (list 97 255 0 7 98))
             (follow-unmark 0 (list 97 255 255 98))))
```
---
    ((0 (97 98) 1) (0 (97 98) 0) (0 (97 255 98) 0))

### a mark that straddles two reads

```z80mc
(write (list (follow-unmark 0 (list 97 255)) (follow-unmark 1 (list 0)) (follow-unmark 2 (list 0 98))))
```
---
    ((1 (97) 0) (2 () 0) (0 (98) 1))

## the judgment

### a break moves at once

```z80mc
(write (follow-judge follow-tally (list 97) 1))
```
---
    ((0 . 0) . #t)

### text keeps the port where it is, and a full window starts the tally again

```z80mc
(write (list (follow-judge follow-tally (list 97 62 32) 0)
             (follow-judge follow-tally (list 72 97 114 100 32 82 101 115 101 116) 0)))
```
---
    (((3 . 0) . #f) ((2 . 0) . #f))

### a window mostly of high-bit bytes moves, across reads

```z80mc
(write (list (follow-judge follow-tally (list 248 224 254 128) 0)
             (follow-judge (pair 4 4) (list 248 13 224 192) 0)))
```
---
    (((4 . 4) . #f) ((0 . 0) . #t))

### half a window of high-bit bytes does not

```z80mc
(write (follow-judge follow-tally (list 248 65 224 66 254 67 128 68 13) 0))
```
---
    ((1 . 0) . #f)

## the rates

### the next rate comes to the front, the last one round to the first

```z80mc
(write (list follow-window (follow-next (list 9600 57600)) (follow-next (list 9600 19200 57600)) (follow-next (list 9600))))
```
---
    (8 (57600 9600) (19200 57600 9600) (9600))

# The machine: the port, the display, keys, the timer and the serial line
# @weight 1

No firmware is kept here. Each machine's ROM is a short program written
out in hex at 0000; the clock is 4 MHz and the serial line 9600 baud, so
a bit is 416 2/3 states.

## the display

### each write moves the column on and shows its segments there

`LD A,81; OUT (40),A; LD A,82; OUT (40),A; HALT`: the first write lands
in column 1 and the second in column 2, without the serial bit.

```x
(do (def m (spec-machine "3e81d3403e82d34076"))
  (machine-run! m 40)
  (machine-display m))
```
---
    (0 1 2 0 0 0 0 0)

### the port answers at 40 to 5F and nowhere else

A write to 60 leaves the display as it was, and a read of it answers FF,
there being no SIO board.

```x
(do (def m (spec-machine "3e85d3603e86d35fdb6076"))
  (machine-run! m 60)
  (list (machine-display m) (machine-reg m (lit a))))
```
---
    ((0 6 0 0 0 0 0 0) 255)

## keys

### a key reads low in its own column, and F high in every one

`OUT (40),A; IN A,(40); HALT` reads column 1: 99 with no key, bits 3 and 4
high and serial in idle; key 1 pulls bit 3 low, key 9 bit 4, and F raises
bit 5. Key 2, in another column, changes nothing.

```x
(List map
  (fn (_ k)
    (def m (spec-machine "d340db4076"))
    (unless (null? k) (machine-press! m k 100000))
    (machine-run! m 30)
    (machine-reg m (lit a)))
  (list () 1 9 15 2))
```
---
    (153 145 137 185 153)

### F and 0 held together reset the machine

```x
(do (def m (spec-machine "00000000000000000076"))
  (machine-run! m 30)
  (machine-press! m 15 100000)
  (def before (machine-tick m))
  (machine-press! m 0 100000)
  (list (< 0 before) (machine-tick m) (machine-key-down? m 15) (machine-key-down? m 0)))
```
---
    (#t 0 #t #t)

### a key that is not on the card is refused

```x
(guard (e (Err text e)) (machine-press! (spec-machine "76") 16 100))
```
---
    "a key is 0 to 15"

## the timer

### it sets its interrupt every 4096 states, and a write to the port clears it

`IM 1; EI; HALT`, and at 0038 `IN A,(40); LD B,A; OUT (40),A; IN A,(40); HALT`:
the first read has bit 6 set and the second, after the write, has not.

```x
(do (def m (spec-machine "ed56fb7600000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000db4047d340db4076"))
  (machine-run! m 4000)
  (def before (machine-reg m (lit pc)))
  (machine-run! m 4200)
  (list before (int& (machine-reg m (lit b)) 64) (int& (machine-reg m (lit a)) 64)))
```
---
    (4 64 0)

## serial out

### a frame the program times a bit at a time is a byte

A start bit, the bits of 41 low first, and a stop bit, each held 410
states: 7 short of a bit.

```x
(do (def m (spec-machine "3e00d340061e10fe3e80d340061e10fe3e00d340061e10fe3e00d340061e10fe3e00d340061e10fe3e00d340061e10fe3e00d340061e10fe3e80d340061e10fe3e00d340061e10fe3e80d340061e10fe76"))
  (machine-run! m 3000)
  (def early (machine-take! m))
  (machine-run! m 5000)
  (list early (machine-take! m)))
```
---
    (() (65))

## serial in

### a byte's start bit holds the interrupt line, and its bits follow a bit apart

`IM 1; EI; HALT`, and at 0038 a read of the port: the start bit reads low.

```x
(do (def m (spec-machine "ed56fb7600000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000db4076"))
  (machine-send! m (list 65))
  (machine-run! m 100)
  (def start (int& (machine-reg m (lit a)) 128))
  (machine-run! m 5000)
  (list start (machine-sending m)))
```
---
    (0 0)

## the compiled machine

### it is adopted, and sends the byte the pure one sends

```x
(do (def jit (machine-jit!))
  (def m (spec-machine "3e00d340061e10fe3e80d340061e10fe3e00d340061e10fe3e00d340061e10fe3e00d340061e10fe3e00d340061e10fe3e00d340061e10fe3e80d340061e10fe3e00d340061e10fe3e80d340061e10fe76"))
  (machine-run! m 5000)
  (list jit (machine-take! m)))
```
---
    (#t (65))

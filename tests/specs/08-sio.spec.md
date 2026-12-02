# The SIO board: banked RAM, the latch, the UART and the card
# @weight 1

Each machine is made with the SIO board, and its ROM is a short program
written out in hex.

## memory

### a write under the ROM goes to the bank selected, and latch bit 1 reads it

`LD A,5A; LD (0010),A; LD A,1; OUT (C1),A`. A reset selects bank 15.

```x
(do (def m (spec-sio-machine "3e5a3210003e01d3c1" ()))
  (machine-run! m 20)
  (def before (machine-read m 16))
  (machine-run! m 38)
  (list before (machine-read m 16) (machine-read m 16 15) (machine-read m 16 14) (machine-bank m)))
```
---
    (0 90 90 0 15)

### the bank is 15 less the four bits written to modem control

`LD A,1; OUT (CC),A` first: the store goes to bank 14.

```x
(do (def m (spec-sio-machine "3e01d3cc3e5a321000" ()))
  (machine-run! m 38)
  (list (machine-bank m) (machine-read m 16 14) (machine-read m 16 15)))
```
---
    (14 90 0)

### a reset maps the ROM again and keeps what the banks hold

```x
(do (def m (spec-sio-machine "3e5a3210003e01d3c1" ()))
  (machine-run! m 60)
  (machine-reset! m)
  (list (machine-read m 16) (machine-read m 16 15)))
```
---
    (0 90)

### with no SIO board there are no banks to read

```x
(guard (e (Err text e)) (machine-read (spec-machine "76") 16 3))
```
---
    "there is no SIO board, and so no banks"

## the UART

### the divisor reads back while line control's top bit is set, as the firmware's test for the board needs

`LD A,80; OUT (CB),A; LD A,2A; OUT (C8),A; IN A,(C8); HALT`.

```x
(do (def m (spec-sio-machine "3e80d3cb3e2ad3c8dbc876" ()))
  (machine-run! m 60)
  (list (machine-reg m (lit a)) (machine-take! m)))
```
---
    (42 ())

### a byte written to the data register is the console's, and what the bit-banged line sends is not

`LD A,41; OUT (C8),A; HALT`.

```x
(do (def m (spec-sio-machine "3e41d3c876" ()))
  (machine-run! m 40)
  (list (machine-take! m) (machine-take! m)))
```
---
    ((65) ())

### line status says when a byte is waiting, and reading the data register takes it

`IN A,(CD); LD B,A; IN A,(C8); LD C,A; IN A,(CD); HALT`, with a byte sent
in before the run.

```x
(do (def m (spec-sio-machine "dbcd47dbc84fdbcd76" ()))
  (machine-send! m (list 66))
  (machine-run! m 60)
  (list (machine-reg m (lit b)) (machine-reg m (lit c)) (machine-reg m (lit a)) (machine-sending m)))
```
---
    (97 66 96 0)

### bytes on the wire come a frame apart, and one not read in time is lost to the next

`LD B,0; DJNZ $` five times, some 16,600 states, then `IN A,(CD); LD B,A;
IN A,(C8); LD C,A; IN A,(CD); HALT`. At 9600 baud a frame is 4,166
states, so all three bytes are in before the first read: the UART holds
the last, and line status has bit 1 set until it is read.

```x
(do (def m (spec-sio-machine "060010fe10fe10fe10fe10fedbcd47dbc84fdbcd76" ()))
  (machine-send-wire! m (list 65 66 67))
  (machine-run! m 20000)
  (list (machine-reg m (lit b)) (machine-reg m (lit c)) (machine-reg m (lit a)) (machine-sending m)))
```
---
    (99 67 96 0)

### a patient sender loses nothing to the same slow reader

The program above, the bytes sent as a typist would send them: the first
is held, and the rest wait for it to be read.

```x
(do (def m (spec-sio-machine "060010fe10fe10fe10fe10fedbcd47dbc84fdbcd76" ()))
  (machine-send! m (list 65 66 67))
  (machine-run! m 20000)
  (list (machine-reg m (lit b)) (machine-reg m (lit c)) (machine-reg m (lit a)) (machine-sending m)))
```
---
    (97 65 96 2)

### bytes sent in several pieces, some while others wait, arrive in order

`LD HL,8000; LD B,5`, then five times: wait for line status bit 0,
`IN A,(C8)`, store it and step HL; `HALT`. A byte comes a character's
time, 4,166 states, after the one before is read. Two bytes are sent
before the run, one while the second waits, and two more while the third
waits.

```x
(do (def m (spec-sio-machine "2100800605dbcd0f30fbdbc8772310f576" ()))
  (machine-send! m (list 1 2))
  (machine-run! m 2000)
  (machine-send! m (list 3))
  (machine-run! m 6000)
  (machine-send! m (list 4 5))
  (machine-run! m 40000)
  (list (List map (fn (_ i) (machine-read m (+ 32768 i))) (list 0 1 2 3 4)) (machine-sending m)))
```
---
    ((1 2 3 4 5) 0)

### bytes put on the wire in several pieces arrive in order

The program above, the bytes put on the wire in the same pieces at the
same times: a frame is 4,166 states, so the first byte is in at 4,166 and
each piece is sent while bytes of the one before are still on the wire.
Each is read before the next is in.

```x
(do (def m (spec-sio-machine "2100800605dbcd0f30fbdbc8772310f576" ()))
  (machine-send-wire! m (list 1 2))
  (machine-run! m 2000)
  (machine-send-wire! m (list 3))
  (machine-run! m 6000)
  (machine-send-wire! m (list 4 5))
  (machine-run! m 40000)
  (list (List map (fn (_ i) (machine-read m (+ 32768 i))) (list 0 1 2 3 4)) (machine-sending m)))
```
---
    ((1 2 3 4 5) 0)

## the card

### CMD0 answers 01, and CMD17 the block: a zero, the start token, then its bytes

The program clocks eighteen bytes to the card with the firmware's own
routine, a bit at a time through ports CE, C5 and C0, and keeps what came
back during each at 8000 on: CMD0 and two more bytes, then CMD17 for
block 1 and four more. The card's second block starts 5A 4D.

```x
(do (def m (spec-sio-machine "3100903e01d3c0afd3c42131001100807e23cd1d0012137dfe4320f476c54f0608dbce17cb1117d3c5dbc010f4792fc1c9400000000095ffff5100000001ffffffffff" "5a4d"))
  (machine-run! m 40000)
  (List map (fn (_ i) (machine-read m (+ 32768 i))) (list 5 6 7 13 14 15 16 17)))
```
---
    (255 1 255 255 0 254 90 77)

### with no card in the slot every byte comes back FF

```x
(do (def m (spec-sio-machine "3100903e01d3c0afd3c42131001100807e23cd1d0012137dfe4320f476c54f0608dbce17cb1117d3c5dbc010f4792fc1c9400000000095ffff5100000001ffffffffff" ()))
  (machine-run! m 40000)
  (List map (fn (_ i) (machine-read m (+ 32768 i))) (list 6 14 15 16)))
```
---
    (255 255 255 255)

### a card whose image is not whole blocks is refused

```x
(guard (e (Err text e)) (machine-make (first (Bytes zeros 32768)) 4000000 9600 (pair (first (Bytes zeros 1000)) 1000)))
```
---
    "a card's image is a whole number of 512-byte blocks"

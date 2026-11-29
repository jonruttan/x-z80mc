; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## tests/harness.x -- what the spec harness adds to the dialect
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The bundle kit's generator writes tests/lib/harness.gen.x: the dialect
; bundle.xon declares, the bundle's lib/ on the import path, then this file.
;
; No spec opens a serial port or a socket.  spec-str makes a string of
; bytes for ring-put!, and spec-kept reads a ring's kept bytes back as a
; list.
;
; No firmware is kept here, so each spec's emulated card runs a program
; written out in hex: spec-machine puts it at the start of an otherwise
; empty ROM.
(import z80mc/base)
(import x/codec/bytes)
(import x/core/doors char->int int& int+ ptr-ref ptr-set! str->ptr str-byte-ref str-make)

(def spec-str
  (fn (_ bytes)
    (def out (str-make 64))
    (def p (str->ptr out))
    (let go ((l bytes) (i 0)) (unless (null? l) (do (ptr-set! p i (first l) 1) (go (rest l) (+ i 1)))))
    out))

(def spec-kept
  (fn (_ ring)
    (def kept (ring-kept ring))
    (let go ((i (- (rest kept) 1)) (acc ()))
      (if (< i 0) acc (go (- i 1) (pair (& (char->int (str-byte-ref (first kept) i)) 255) acc))))))

; A machine at 4 MHz and 9600 baud whose ROM starts with the bytes of the
; hex string CODE.
(def spec-machine
  (fn (_ code)
    (def rom (first (Bytes zeros 32768)))
    (def r (Bytes of-hex code))
    (let go ((i 0))
      (when (< i (List ref 2 r))
        (do (ptr-set! (str->ptr rom) i (ptr-ref (str->ptr (first r)) i 1) 1) (go (+ i 1)))))
    (machine-make rom 4000000 9600)))

; A machine as spec-machine makes, with the SIO board: no card when CARD
; is nil, or a card of two blocks whose second starts with the bytes of
; the hex string CARD.
(def spec-sio-machine
  (fn (_ code card)
    (def rom (first (Bytes zeros 32768)))
    (def r (Bytes of-hex code))
    (let go ((i 0))
      (when (< i (List ref 2 r))
        (do (ptr-set! (str->ptr rom) i (ptr-ref (str->ptr (first r)) i 1) 1) (go (+ i 1)))))
    (if (null? card) (machine-make rom 4000000 9600 #t)
      (do (def image (first (Bytes zeros 1024)))
          (def c (Bytes of-hex card))
          (let go ((i 0))
            (when (< i (List ref 2 c))
              (do (ptr-set! (str->ptr image) (+ 512 i) (ptr-ref (str->ptr (first c)) i 1) 1) (go (+ i 1)))))
          (machine-make rom 4000000 9600 (pair image 1024))))))

; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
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
(import z80mc/base)
(import x/core/doors char->int ptr-set! str->ptr str-byte-ref str-make)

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

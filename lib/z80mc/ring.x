; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
;
; ## z80mc/ring.x -- the output a newcomer is shown
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The last SIZE bytes the card sent, in one buffer written round and round.
; A ring is (BUFFER SIZE AT COUNT): AT a cell holding where the next byte
; goes, COUNT a cell holding how many are kept.

(module z80mc/ring)

(import x/core/doors char->int int% ptr-set! str->ptr str-byte-ref str-make)

(def %buf (fn (_ r) (first r)))
(def %size (fn (_ r) (first (rest r))))
(def %at (fn (_ r) (first (rest (rest r)))))
(def %count (fn (_ r) (first (rest (rest (rest r))))))

(def ring-make (fn (_ size) (list (str-make size) size (pair 0 ()) (pair 0 ()))))

(def ring-count (fn (_ r) (first (%count r))))

(def %grow!
  (fn (_ r n)
    (%set-first! (%count r) (if (> (+ (ring-count r) n) (%size r)) (%size r) (+ (ring-count r) n)))))

; The first n bytes of the string buf.
(def ring-put!
  (fn (_ r buf n)
    (def p (str->ptr (%buf r)))
    (def size (%size r))
    (let go ((i 0) (at (first (%at r))))
      (if (< i n)
        (do (ptr-set! p at (& (char->int (str-byte-ref buf i)) 255) 1)
            (go (+ i 1) (int% (+ at 1) size)))
        (%set-first! (%at r) at)))
    (%grow! r n)))

; What is kept, oldest first, as (STRING . COUNT).  The string is never
; empty, as a buffer cannot be: COUNT says how much of it is the answer.
(def ring-kept
  (fn (_ r)
    (def n (ring-count r))
    (def size (%size r))
    (def out (str-make (if (= n 0) 1 n)))
    (def p (str->ptr out))
    (def from (int% (+ (- (first (%at r)) n) size) size))
    (let go ((i 0))
      (when (< i n)
        (do (ptr-set! p i (& (char->int (str-byte-ref (%buf r) (int% (+ from i) size))) 255) 1)
            (go (+ i 1)))))
    (pair out n)))

(provide z80mc/ring ring-make ring-count ring-put! ring-kept)

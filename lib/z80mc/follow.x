; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
;
; ## z80mc/follow.x -- following the card's baud rate
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The card changes its own speed: a reset puts it back at its power-up
; rate, and its monitor can set another.  The bridge is told the rates the
; card uses and moves to the next when what it hears says it is at the
; wrong one.  Measured on the card through an FT232R, a listing of 352
; bytes each time:
;
;   card and port at one rate    0 breaks, no byte with its high bit set
;   card 9600, port 57600        46 breaks in 1113 bytes
;   card 57600, port 9600        no break; 296 of 317 bytes with the high bit
;
; So a break says the card is slower than the port, and a run of bytes most
; of which have the high bit says it is faster.  What the card prints is
; 7-bit text, so neither comes from a card at the port's own rate; a binary
; file sent from the card can look like the second.
;
; The port marks what it could not read (termios PARMRK): 255 0 0 is a
; break, 255 0 X a byte X that came with an error, 255 255 a data byte 255.
; follow-unmark takes the marks out.  Its state is how far into a mark the
; last read ended: 0 none, 1 after 255, 2 after 255 0.
;
; follow-judge keeps a tally, (SEEN . HIGH), over follow-window bytes: the
; monitor's prompt after a change of speed is 13 bytes, and a decision is
; made inside it.

(module z80mc/follow)

(def follow-window 8)

(def %back (fn (_ l) (let go ((l l) (out ())) (if (null? l) out (go (rest l) (pair (first l) out))))))

; Answers (STATE DATA BREAKS): the data bytes in order and how many breaks.
; A byte that came with an error is dropped.
(def follow-unmark
  (fn (_ state bytes)
    (let go ((l bytes) (s state) (acc ()) (breaks 0))
      (if (null? l)
        (list s (%back acc) breaks)
        (let ((b (first l)) (more (rest l)))
          (match
            ((= s 1) (match ((= b 255) (go more 0 (pair 255 acc) breaks))
                            ((= b 0) (go more 2 acc breaks))
                            (#t (go more 0 (pair b acc) breaks))))
            ((= s 2) (go more 0 acc (if (= b 0) (+ breaks 1) breaks)))
            ((= b 255) (go more 1 acc breaks))
            (#t (go more 0 (pair b acc) breaks))))))))

(def follow-tally (pair 0 0))

; Answers (TALLY . MOVE?): MOVE? when the port should go to the card's next
; rate, the tally then started again.
(def follow-judge
  (fn (_ tally data breaks)
    (if (> breaks 0)
      (pair follow-tally #t)
      (let go ((l data) (seen (first tally)) (high (rest tally)))
        (match
          ((>= seen follow-window)
            (if (> (* 2 high) seen) (pair follow-tally #t) (go l 0 0)))
          ((null? l) (pair (pair seen high) #f))
          (#t (go (rest l) (+ seen 1) (if (>= (first l) 128) (+ high 1) high))))))))

; The rates with the first moved to the end: the next is now the first.
(def follow-next
  (fn (_ rates)
    (if (null? rates) rates
      (%back (pair (first rates) (%back (rest rates)))))))

(provide z80mc/follow follow-window follow-unmark follow-tally follow-judge follow-next)

; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## z80mc/panel.x -- the front panel as a picture
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The card's front panel drawn on a canvas, 640 by 250: seven 7-segment
; digits with a lamp under each, and to their right the sixteen keys, C D
; E F at the top and 0 1 2 3 at the bottom, as the card has them.
;
; A segment byte's bits are D E F B A G C from bit 0 (z80mc/machine), and the
; lamps' byte has the leftmost lamp at bit 6.
;
; Everything is drawn once and kept: the panel with every segment and lamp
; dark and every key up, and each key's cap held down.  A frame is the
; panel copied, a bar filled for each segment and lamp lit, and a held cap
; copied over each key that is down.
(module z80mc/panel)

(import gfx/canvas)
(import gfx/shape)
(import gfx/font)
(import x/type/vector)
(import x/core/doors int& int* int+ int- int/ int< int<< int= int>> char->int str-byte-len str-byte-ref)

(def panel-width 640)
(def panel-height 250)

(def %back (list 22 24 30))
(def %glass (list 12 12 14))
(def %ink (list 196 198 206))
(def %dim (list 120 122 132))
(def %lit (list 255 64 44))
(def %dark (list 52 18 16))
(def %cap (list 58 60 70))
(def %held (list 168 170 184))

; --- The display -------------------------------------------------------------------------------

(def %digit-x (fn (_ c) (int+ 36 (int* c 48))))
(def %digit-y 70)
(def %lamp-y 152)

; Each segment's bar within a digit's cell, by its bit: X Y W H.
(def %bars
  (list (list 6 54 24 6)      ; D, the bottom
        (list 0 32 6 24)      ; E, lower left
        (list 0 4 6 24)       ; F, upper left
        (list 30 4 6 24)      ; B, upper right
        (list 6 0 24 6)       ; A, the top
        (list 6 27 24 6)      ; G, the middle
        (list 30 32 6 24)))   ; C, lower right

; The segments of BITS that are set, or all of them when ALL, filled in
; COLOUR at digit C.
(def %segments!
  (fn (_ canvas c bits all colour)
    ((fn (self bit bars)
       (unless (null? bars)
         (do (when (if all #t (not (int= (int& (int>> bits bit) 1) 0)))
               ((fn (_ b)
                  (Canvas fill! canvas (int+ (%digit-x c) (first b)) (int+ %digit-y (List ref 1 b))
                    (List ref 2 b) (List ref 3 b) colour))
                (first bars)))
             (self (int+ bit 1) (rest bars)))))
     0 %bars)))

(def %lamp! (fn (_ canvas c colour) (Canvas fill! canvas (int+ (%digit-x c) 10) %lamp-y 16 8 colour)))

; --- Lettering ------------------------------------------------------------------------------

(def %lines
  (fn (_ s x y scale)
    (def n (str-byte-len s))
    ((fn (self i acc)
       (if (int< i n)
         (self (int+ i 1)
           ((fn (fold strokes acc)
              (if (null? strokes) acc
                (fold (rest strokes)
                  (pair (pair #f
                          (List map
                            (fn (_ p)
                              (pair (int+ (int* x 256) (int* (int+ (int* i (Font advance)) (first p)) scale))
                                    (int+ (int* y 256) (int* (int- (Font cap) (rest p)) scale))))
                            (first strokes)))
                        acc))))
            (Font glyph (char->int (str-byte-ref s i))) acc))
         acc))
     0 ())))

(def %label!
  (fn (_ c s cx y scale colour)
    (def wide (int/ (int* (int- (int* (str-byte-len s) (Font advance)) 2) scale) 256))
    (Shape strokes! c (%lines s (int- cx (int/ wide 2)) y scale) 384 colour)))

; --- Keys ---------------------------------------------------------------------------------------

(def %cap-w 46)
(def %cap-h 38)
(def %key-names "0123456789ABCDEF")
; The keypad as the card has it, a row at a time from the top:
;   7 8 9 A
;   4 5 6 B
;   1 2 3 C
;   0 F E D
(def %layout "789A456B123C0FED")
; Key K's place in the layout: its row is the place over 4, its column the rest.
(def %slot (fn (_ k) (Str8 index-of (Str8 sub k 1 %key-names) %layout)))
(def %key-x (fn (_ k) (int+ 412 (int* (int& (%slot k) 3) 54))))
(def %key-y (fn (_ k) (int+ 44 (int* (int>> (%slot k) 2) 46))))

(def %cap!
  (fn (_ c k x y down)
    (Canvas fill! c x y %cap-w %cap-h (if down %held %cap))
    (%label! c (Str8 sub k 1 %key-names) (int+ x (int/ %cap-w 2)) (int+ y 11) 640 (if down %back %ink))))

; --- The panel: #(FRAME BASE CAPS) ------------------------------------------------------------

(def panel-make
  (fn (_)
    (Shape jit!)
    (Canvas jit!)
    (def base (Canvas fill! (Canvas make panel-width panel-height) 0 0 panel-width panel-height %back))
    (%label! base "Z80 MEMBERSHIP CARD" 196 18 512 %ink)
    (Canvas fill! base 24 54 352 122 %glass)
    ((fn (self c)
       (when (int< c 7)
         (do (%segments! base c 0 #t %dark)
             (%lamp! base c %dark)
             (self (int+ c 1)))))
     0)
    ((fn (self k) (when (int< k 16) (do (%cap! base k (%key-x k) (%key-y k) #f) (self (int+ k 1))))) 0)
    (Vector of (Canvas make panel-width panel-height) base
      (Vector build 16 (fn (_ k) (%cap! (Canvas make %cap-w %cap-h) k 0 0 #t))))))

; The frame for a display, eight segment bytes, and the keys held, KEYS a
; bit a key: the canvas, whose third element is the buffer a window shows.
(def panel-draw!
  (fn (_ p display keys)
    (def frame (Vector ref 0 p))
    (Canvas copy! frame 0 0 (Vector ref 1 p) 0 0 panel-width panel-height)
    ((fn (self c bytes)
       (when (int< c 7)
         (do (%segments! frame c (first bytes) #f %lit)
             (self (int+ c 1) (rest bytes)))))
     0 display)
    ((fn (self c)
       (when (int< c 7)
         (do (unless (int= (int& (int>> (List ref 7 display) (int- 6 c)) 1) 0) (%lamp! frame c %lit))
             (self (int+ c 1)))))
     0)
    ((fn (self k)
       (when (int< k 16)
         (do (unless (int= (int& (int>> keys k) 1) 0)
               (Canvas copy! frame (%key-x k) (%key-y k) (Vector ref k (Vector ref 2 p)) 0 0 %cap-w %cap-h))
             (self (int+ k 1)))))
     0)
    frame))

; The key whose cap is at X Y of the picture, or nil.
(def panel-key-at
  (fn (_ x y)
    ((fn (self k)
       (match ((int< 15 k) ())
              ((if (int< x (%key-x k)) #f
                 (if (int< x (int+ (%key-x k) %cap-w))
                   (if (int< y (%key-y k)) #f (int< y (int+ (%key-y k) %cap-h)))
                   #f))
                k)
              (#t (self (int+ k 1)))))
     0)))

(provide z80mc/panel panel-make panel-draw! panel-key-at panel-width panel-height)

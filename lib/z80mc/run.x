; # x-top -- the Z80 Membership Card on the network, on x-lang
;
; ## lib/z80mc/run.x -- the entry
;
; @description `x -l z80mc [-- OPTIONS]`.
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The module z80mc/run.  x.sh boots the dialect bundle.xon declares, arms the
; bundle's lib/ with import-path!, imports this module and then calls its
; main, which reads the options and starts the bridge.
(module z80mc/run)
(import z80mc/base)

(set! %lang-name "z80mc")

; The operands: what follows the "--" after the launcher's own options.
; x-os's launcher passes the engine's own flags ahead of them, with no
; "--" between; they are left out.
(def %engine-flag?
  (fn (_ a) (List any? (fn (_ f) (str=? a f)) (list "--batch" "--quiet" "--no-color"))))
(def %operands
  (fn (self l) (if (if (null? l) #f (%engine-flag? (first l))) (self (rest l)) l)))

(def main
  (fn (_)
    (Sys exit (z80mc-main (%operands (rest (Sys args (lit program))))))))

(provide z80mc/run main)

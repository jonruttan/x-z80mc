; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## z80mc/console.x -- the serial line on standard input and output
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; What the machine sends is written to standard output as it is.  What is
; read from standard input is sent in, but for Ctrl-P, which takes the
; byte after it as a command for the panel, the same from a terminal's
; keys and from a pipe:
;
;     0 to 9, a to f   press that key
;     Ctrl-R           reset the machine, as power on does but for RAM
;     q                quit
;     Ctrl-P           send a Ctrl-P
;
; Several presses read together are down together, as a chord.  A terminal
; is put in raw mode for the run, so every key goes to the machine as it
; is typed, Ctrl-C among them: Ctrl-P q is the way out.
(module z80mc/console)

(import x/sys/posix)
(import x/repl/term)
(import x/type/vector)
(import z80mc/machine machine-send! machine-send-wire! machine-take! machine-press! machine-reset!)
(import x/sys/file)
(import x/core/doors ptr-set! str->ptr str-make)

; A console: #(TOKEN PREFIX SEND): the terminal's saved state, or nil when
; standard input is no terminal; whether a Ctrl-P is waiting for its
; command; and how bytes go in: machine-send! as a patient typist, or
; machine-send-wire! at the line's rate when WIRE is given and true.
(def console-open
  (fn (_ . wire)
    ; x.sh keeps the caller's standard input on fd 3 while the boot stream
    ; holds fd 0; it is taken back.
    (guard (e ()) (when (>= (Sys dup2 3 0) 0) (Sys close 3)))
    (Vector of (if (Term tty? 0) (Term raw! 0) ()) #f
      (if (if (null? wire) #f (first wire)) machine-send-wire! machine-send!))))

(def console-close
  (fn (_ c)
    (unless (null? (Vector ref 0 c)) (Term restore! 0 (Vector ref 0 c)))))

(def console-terminal? (fn (_ c) (not (null? (Vector ref 0 c)))))

; BYTES written to FD as themselves: a buffer of that many bytes and a
; count, so neither a NUL nor a byte from 80 up is taken as text.  A write
; that takes only some of them is given the rest.
(def %write-bytes!
  (fn (self fd bytes)
    (def n (List length bytes))
    (def buf (str-make n))
    (def p (str->ptr buf))
    (let go ((l bytes) (i 0)) (unless (null? l) (do (ptr-set! p i (first l) 1) (go (rest l) (+ i 1)))))
    (def put (File write fd buf n))
    (when (if (> put 0) (< put n) #f) (self fd (List drop put bytes)))))

; What the machine has sent, written out: the bytes, oldest first.
(def console-drain!
  (fn (_ m)
    ((fn (_ out) (unless (null? out) (%write-bytes! 1 out)) out)
     (machine-take! m))))

; The command B after a Ctrl-P, the keys held for HOLD states: quit, or
; nil.
(def %command
  (fn (_ m c b hold)
    (def press (fn (_ k) (machine-press! m k hold)))
    (match
      ((= b 113) (lit quit))
      ((if (< b 48) #f (< b 58)) (do (press (- b 48)) ()))
      ((if (< b 97) #f (< b 103)) (do (press (- b 87)) ()))
      ((if (< b 65) #f (< b 71)) (do (press (- b 55)) ()))
      ((= b 18) (do (machine-reset! m) ()))
      ((= b 16) (do ((Vector ref 2 c) m (list 16)) ()))
      (#t ()))))

; BYTES as read, sent in or taken as commands: quit, or nil.
(def %take
  (fn (self m c bytes hold)
    (if (null? bytes) ()
      ((fn (_ b)
         (match
           ((Vector ref 1 c)
             (do (Vector set! 1 #f c)
                 ((fn (_ r) (if (null? r) (self m c (rest bytes) hold) r)) (%command m c b hold))))
           ((= b 16) (do (Vector set! 1 #t c) (self m c (rest bytes) hold)))
           (#t (do ((Vector ref 2 c) m (list b)) (self m c (rest bytes) hold)))))
       (first bytes)))))

; Standard input read if there is anything there: quit after Ctrl-P q, eof
; once it has ended, and #t otherwise.
(def console-feed!
  (fn (_ m c hold)
    (def ready (guard (e ()) (Sys poll (list (pair 0 (list (lit in)))) 0)))
    (if (null? ready) #t
      ((fn (_ bytes)
         (if (null? bytes) (lit eof)
           ((fn (_ r) (if (null? r) #t r)) (%take m c bytes hold))))
       (Sys fd-read 0 256)))))

(provide z80mc/console console-open console-close console-terminal? console-drain! console-feed!)
